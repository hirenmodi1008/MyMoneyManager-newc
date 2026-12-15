import Foundation
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

enum InjectedFailure: Error, Equatable {
  case fileSync
  case directorySync
  case write
}

@main
struct RestoreJournalWriteCoordinatorTests {
  static func require(_ condition: @autoclosure () -> Bool, _ message: String) {
    if !condition() { fatalError(message) }
  }

  static func main() throws {
    try testShortWritesAndOrdering()
    try testEintrRetry()
    try testPartialWriteFailure()
    try testFileSyncFailure()
    try testDirectorySyncFailure()
    try testZeroWriteFailure()
    try testOversizedWriteFailure()
    try testEmptyPayloadSkipsSync()
    print("8 iOS journal write coordinator fault-injection tests passed")
  }

  static func testShortWritesAndOrdering() throws {
    let payload = Data("abcdef".utf8)
    var persisted = Data()
    var events: [String] = []
    try RestoreDurableJournalWriteCoordinator.append(
      payload,
      write: { pointer, count in
        let amount = min(2, count)
        persisted.append(pointer.assumingMemoryBound(to: UInt8.self), count: amount)
        events.append("write")
        return amount
      },
      syncFile: { events.append("file-sync") },
      syncParentDirectory: { events.append("directory-sync") }
    )
    require(persisted == payload, "short writes did not preserve the complete payload")
    require(
      events == ["write", "write", "write", "file-sync", "directory-sync"],
      "writes and durability syncs did not occur in the required order"
    )
  }

  static func testEintrRetry() throws {
    let payload = Data("retry".utf8)
    var persisted = Data()
    var attempts = 0
    try RestoreDurableJournalWriteCoordinator.append(
      payload,
      write: { pointer, count in
        attempts += 1
        if attempts == 1 { errno = EINTR; return -1 }
        persisted.append(pointer.assumingMemoryBound(to: UInt8.self), count: count)
        return count
      },
      syncFile: {},
      syncParentDirectory: {}
    )
    require(attempts == 2 && persisted == payload, "EINTR was not retried")
  }

  static func testPartialWriteFailure() {
    let payload = Data("abcdef".utf8)
    var persisted = Data()
    var syncs = 0
    do {
      try RestoreDurableJournalWriteCoordinator.append(
        payload,
        write: { pointer, count in
          if persisted.isEmpty {
            persisted.append(pointer.assumingMemoryBound(to: UInt8.self), count: 2)
            return 2
          }
          errno = EIO
          return -1
        },
        syncFile: { syncs += 1 },
        syncParentDirectory: { syncs += 1 }
      )
      fatalError("write failure was not propagated")
    } catch {}
    require(persisted == Data("ab".utf8), "partial bytes were unexpectedly discarded")
    require(syncs == 0, "sync ran after a partial write failure")
  }

  static func testFileSyncFailure() {
    var directorySyncs = 0
    do {
      try RestoreDurableJournalWriteCoordinator.append(
        Data("x".utf8),
        write: { _, count in count },
        syncFile: { throw InjectedFailure.fileSync },
        syncParentDirectory: { directorySyncs += 1 }
      )
      fatalError("file sync failure was not propagated")
    } catch {}
    require(directorySyncs == 0, "directory sync ran after file sync failure")
  }

  static func testDirectorySyncFailure() {
    var fileSyncs = 0
    do {
      try RestoreDurableJournalWriteCoordinator.append(
        Data("x".utf8),
        write: { _, count in count },
        syncFile: { fileSyncs += 1 },
        syncParentDirectory: { throw InjectedFailure.directorySync }
      )
      fatalError("directory sync failure was not propagated")
    } catch {}
    require(fileSyncs == 1, "file sync did not precede directory sync failure")
  }

  static func testZeroWriteFailure() {
    var syncs = 0
    do {
      try RestoreDurableJournalWriteCoordinator.append(
        Data("x".utf8),
        write: { _, _ in 0 },
        syncFile: { syncs += 1 },
        syncParentDirectory: { syncs += 1 }
      )
      fatalError("zero-byte write was not rejected")
    } catch {}
    require(syncs == 0, "sync ran after zero-byte write")
  }
  static func testOversizedWriteFailure() {
    var syncs = 0
    do {
      try RestoreDurableJournalWriteCoordinator.append(
        Data("x".utf8),
        write: { _, count in count + 1 },
        syncFile: { syncs += 1 },
        syncParentDirectory: { syncs += 1 }
      )
      fatalError("oversized write result was not rejected")
    } catch {}
    require(syncs == 0, "sync ran after an impossible oversized write result")
  }

  static func testEmptyPayloadSkipsSync() throws {
    var writes = 0
    var syncs = 0
    try RestoreDurableJournalWriteCoordinator.append(
      Data(),
      write: { _, _ in writes += 1; return 0 },
      syncFile: { syncs += 1 },
      syncParentDirectory: { syncs += 1 }
    )
    require(writes == 0, "empty payload attempted a write")
    require(syncs == 0, "empty payload unexpectedly synced file or directory")
  }

}
