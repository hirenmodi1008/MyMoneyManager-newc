import Foundation

enum PromotionFailure: Error, Equatable {
  case open, rename, directorySync
}

final class FakePromotionOperations: RestoreStagedPromotionOperations {
  var sourceExists = true
  var destinationExists = false
  var sourceIdentity = RestorePromotionFileIdentity(device: 1, inode: 10)
  var openedIdentity = RestorePromotionFileIdentity(device: 1, inode: 10)
  var destinationIdentity = RestorePromotionFileIdentity(device: 1, inode: 10)
  var fail: PromotionFailure?
  var changeSourceOnSecondInspection = false
  var inspections = 0
  var events: [String] = []

  init(fail: PromotionFailure? = nil,
       openedIdentity: RestorePromotionFileIdentity = RestorePromotionFileIdentity(device: 1, inode: 10),
       destinationIdentity: RestorePromotionFileIdentity = RestorePromotionFileIdentity(device: 1, inode: 10),
       changeSourceOnSecondInspection: Bool = false,
       destinationExists: Bool = false) {
    self.fail = fail
    self.openedIdentity = openedIdentity
    self.destinationIdentity = destinationIdentity
    self.changeSourceOnSecondInspection = changeSourceOnSecondInspection
    self.destinationExists = destinationExists
  }

  func inspectRegularFile(_ path: String) throws -> RestorePromotionFileIdentity {
    inspections += 1
    events.append("inspect:\(path)")
    if path == "source" {
      guard sourceExists else { throw NSError(domain: "fake", code: 1) }
      if changeSourceOnSecondInspection && inspections == 2 {
        return RestorePromotionFileIdentity(device: 1, inode: 99)
      }
      return sourceIdentity
    }
    guard destinationExists else { throw NSError(domain: "fake", code: 2) }
    return destinationIdentity
  }

  mutating func assertPathAbsent(_ path: String) throws {
    events.append("absent:\(path)")
    if destinationExists { throw NSError(domain: "fake", code: 3) }
  }

  mutating func openAndSyncRegularFile(_ path: String) throws -> RestorePromotionFileIdentity {
    events.append("open-sync:\(path)")
    if fail == .open { throw NSError(domain: "fake", code: 4) }
    return openedIdentity
  }

  mutating func renameExclusive(_ source: String, _ destination: String) throws {
    events.append("rename-exclusive")
    if fail == .rename { throw PromotionFailure.rename }
    sourceExists = false
    destinationExists = true
    destinationIdentity = sourceIdentity
  }

  mutating func syncDirectory(_ path: String) throws {
    events.append("sync-directory")
    if fail == .directorySync { throw PromotionFailure.directorySync }
  }
}

@main
struct RestoreStagedPromotionCoordinatorTests {
  static func require(_ value: Bool, _ message: String) {
    if !value { fatalError(message) }
  }

  static func main() throws {
    try testSuccessUsesProductionCoordinator()
    try testOpenFailureDoesNotRename()
    try testOpenedIdentityMismatchDoesNotRename()
    try testSourceIdentityChangeDoesNotRename()
    try testExclusiveRenameFailurePreservesSource()
    try testDestinationIdentityMismatchFailsClosed()
    try testDirectorySyncFailureKeepsPromotedDestination()
    try testExistingDestinationIsNeverOverwritten()
    print("8 iOS production staged-promotion fault-injection tests passed")
  }

  static func testSuccessUsesProductionCoordinator() throws {
    var ops = FakePromotionOperations()
    try RestoreStagedPromotionCoordinator.promote(
      source: "source", destination: "destination", directory: "directory", operations: ops
    )
    require(!ops.sourceExists && ops.destinationExists, "successful rename did not move source")
    require(ops.events == [
      "inspect:source", "absent:destination", "open-sync:source",
      "inspect:source", "rename-exclusive", "inspect:destination", "sync-directory"
    ], "production promotion order changed")
  }

  static func testOpenFailureDoesNotRename() {
    var ops = FakePromotionOperations(fail: .open)
    do {
      try RestoreStagedPromotionCoordinator.promote(
        source: "source", destination: "destination", directory: "directory", operations: ops
      )
      fatalError("open failure was not propagated")
    } catch {}
    require(ops.sourceExists && !ops.destinationExists, "open failure changed filesystem state")
  }

  static func testOpenedIdentityMismatchDoesNotRename() {
    var ops = FakePromotionOperations(
      openedIdentity: RestorePromotionFileIdentity(device: 1, inode: 88)
    )
    do {
      try RestoreStagedPromotionCoordinator.promote(
        source: "source", destination: "destination", directory: "directory", operations: ops
      )
      fatalError("identity mismatch was not rejected")
    } catch {}
    require(ops.sourceExists && !ops.destinationExists, "identity mismatch changed filesystem state")
  }

  static func testSourceIdentityChangeDoesNotRename() {
    var ops = FakePromotionOperations(changeSourceOnSecondInspection: true)
    do {
      try RestoreStagedPromotionCoordinator.promote(
        source: "source", destination: "destination", directory: "directory", operations: ops
      )
      fatalError("source identity change was not rejected")
    } catch {}
    require(ops.sourceExists && !ops.destinationExists, "source identity change renamed the file")
  }

  static func testExclusiveRenameFailurePreservesSource() {
    var ops = FakePromotionOperations(fail: .rename)
    do {
      try RestoreStagedPromotionCoordinator.promote(
        source: "source", destination: "destination", directory: "directory", operations: ops
      )
      fatalError("rename failure was not propagated")
    } catch {}
    require(ops.sourceExists && !ops.destinationExists, "failed exclusive rename changed paths")
  }

  static func testDestinationIdentityMismatchFailsClosed() {
    var ops = FakePromotionOperations(
      destinationIdentity: RestorePromotionFileIdentity(device: 1, inode: 77)
    )
    do {
      try RestoreStagedPromotionCoordinator.promote(
        source: "source", destination: "destination", directory: "directory", operations: ops
      )
      fatalError("destination identity mismatch was not rejected")
    } catch {}
    require(!ops.sourceExists && ops.destinationExists, "destination mismatch should not fake rollback")
    require(!ops.events.contains("sync-directory"), "directory sync ran after identity mismatch")
  }

  static func testDirectorySyncFailureKeepsPromotedDestination() {
    var ops = FakePromotionOperations(fail: .directorySync)
    do {
      try RestoreStagedPromotionCoordinator.promote(
        source: "source", destination: "destination", directory: "directory", operations: ops
      )
      fatalError("directory sync failure was not propagated")
    } catch {}
    require(!ops.sourceExists && ops.destinationExists, "sync failure attempted unsafe rename rollback")
  }

  static func testExistingDestinationIsNeverOverwritten() {
    var ops = FakePromotionOperations(destinationExists: true)
    do {
      try RestoreStagedPromotionCoordinator.promote(
        source: "source", destination: "destination", directory: "directory", operations: ops
      )
      fatalError("existing destination was not rejected")
    } catch {}
    require(ops.sourceExists && ops.destinationExists, "existing destination was overwritten")
  }
}
