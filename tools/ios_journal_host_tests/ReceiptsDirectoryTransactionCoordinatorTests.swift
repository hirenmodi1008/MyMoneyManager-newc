import Foundation

@main
struct RestoreReceiptsDirectoryTransactionCoordinatorTests {
  static func require(_ condition: @autoclosure () -> Bool, _ message: String) {
    if !condition() { fatalError(message) }
  }

  static let original = RestoreReceiptsDirectoryIdentity(device: 7, inode: 101)
  static let selected = RestoreReceiptsDirectoryIdentity(device: 7, inode: 202)
  static let canonicalParent = RestoreReceiptsDirectoryIdentity(device: 7, inode: 11)
  static let stagingParent = RestoreReceiptsDirectoryIdentity(device: 7, inode: 22)

  static func directory(_ identity: RestoreReceiptsDirectoryIdentity) -> RestoreReceiptsDirectoryEntry {
    RestoreReceiptsDirectoryEntry(kind: .directory, identity: identity)
  }

  static var missing: RestoreReceiptsDirectoryEntry {
    RestoreReceiptsDirectoryEntry(kind: .missing, identity: nil)
  }

  static func inspection(
    _ state: Int,
    canonicalParent: RestoreReceiptsDirectoryIdentity? = nil,
    stagingParent: RestoreReceiptsDirectoryIdentity? = nil,
    treeSafe: Bool = true
  ) -> RestoreReceiptsDirectoryInspection {
    switch state {
    case 0:
      return RestoreReceiptsDirectoryInspection(
        canonical: directory(original), original: missing, selected: directory(selected),
        canonicalParent: canonicalParent ?? Self.canonicalParent,
        stagingParent: stagingParent ?? Self.stagingParent,
        sameFilesystem: true, descriptorRelativeNoFollow: true,
        descriptorsRevalidated: true, allTreesSafe: treeSafe
      )
    case 1:
      return RestoreReceiptsDirectoryInspection(
        canonical: missing, original: directory(original), selected: directory(selected),
        canonicalParent: canonicalParent, stagingParent: stagingParent,
        sameFilesystem: true, descriptorRelativeNoFollow: true,
        descriptorsRevalidated: true, allTreesSafe: treeSafe
      )
    default:
      return RestoreReceiptsDirectoryInspection(
        canonical: directory(selected), original: directory(original), selected: missing,
        canonicalParent: canonicalParent, stagingParent: stagingParent,
        sameFilesystem: true, descriptorRelativeNoFollow: true,
        descriptorsRevalidated: true, allTreesSafe: treeSafe
      )
    }
  }

  static func binding() -> RestoreReceiptsDirectoryTransactionBinding {
    RestoreReceiptsDirectoryTransactionBinding(
      profileId: "123e4567-e89b-42d3-a456-426614174000",
      transactionId: "txn_210",
      journalFileName: "restore_210.txn.jsonl",
      originalName: "original_210",
      selectedName: "selected_210",
      intent: .init(phase: .installIntent, expectedPreviousSnapshot: "snapshot5", nextSnapshot: "snapshot6"),
      complete: .init(phase: .installComplete, expectedPreviousSnapshot: "snapshot6", nextSnapshot: "snapshot7"),
      manualBeforeIntent: .init(phase: .manualReview, expectedPreviousSnapshot: "snapshot5", nextSnapshot: "manual5"),
      manualAfterIntent: .init(phase: .manualReview, expectedPreviousSnapshot: "snapshot6", nextSnapshot: "manual6")
    )
  }

  final class FakeOperations: RestoreReceiptsDirectoryTransactionOperations {
    var inspectionStates: [RestoreReceiptsDirectoryInspection]
    var inspectionCalls = 0
    var events: [String] = []
    var journalPhases: [RestoreReceiptsDirectoryJournalPhase] = []
    var failAt: String?

    init(_ states: [RestoreReceiptsDirectoryInspection], failAt: String? = nil) {
      inspectionStates = states
      self.failAt = failAt
    }

    func maybeFail(_ point: String) throws {
      if failAt == point { throw RestoreReceiptsDirectoryTransactionFailure(code: 5) }
    }

    func verifyCallerHeldProfileLock(_ binding: RestoreReceiptsDirectoryTransactionBinding) throws {
      events.append("verify")
      try maybeFail("verify")
    }

    func inspect(_ binding: RestoreReceiptsDirectoryTransactionBinding) throws -> RestoreReceiptsDirectoryInspection {
      inspectionCalls += 1
      events.append("inspect_\(inspectionCalls)")
      try maybeFail("inspect_\(inspectionCalls)")
      guard !inspectionStates.isEmpty else {
        throw RestoreReceiptsDirectoryTransactionFailure(code: 5)
      }
      return inspectionStates.removeFirst()
    }

    func appendDurableJournal(_ transition: RestoreReceiptsDirectoryJournalTransition) throws {
      events.append("append_\(transition.phase)")
      try maybeFail("append_\(transition.phase)")
      journalPhases.append(transition.phase)
    }

    func renameCanonicalToOriginal(
      _ binding: RestoreReceiptsDirectoryTransactionBinding,
      _ inspectedState: RestoreReceiptsDirectoryInspection
    ) throws {
      events.append("rename_C_to_O")
      try maybeFail("rename_C_to_O")
      RestoreReceiptsDirectoryTransactionCoordinatorTests.require(inspectedState.canonical.identity == RestoreReceiptsDirectoryTransactionCoordinatorTests.original, "preserve step did not receive C identity")
    }

    func renameSelectedToCanonical(
      _ binding: RestoreReceiptsDirectoryTransactionBinding,
      _ inspectedState: RestoreReceiptsDirectoryInspection
    ) throws {
      events.append("rename_S_to_C")
      try maybeFail("rename_S_to_C")
      RestoreReceiptsDirectoryTransactionCoordinatorTests.require(inspectedState.selected.identity == RestoreReceiptsDirectoryTransactionCoordinatorTests.selected, "promote step did not receive S identity")
    }

    func syncAffectedParents(
      _ binding: RestoreReceiptsDirectoryTransactionBinding,
      bothParents: Bool
    ) throws {
      let count = events.filter { $0.hasPrefix("sync_") }.count + 1
      events.append("sync_\(count)_\(bothParents)")
      try maybeFail("sync_\(count)")
    }
  }

  static func fake(_ failAt: String? = nil) -> FakeOperations {
    FakeOperations([inspection(0), inspection(1), inspection(2)], failAt: failAt)
  }

  static func main() {
    testSuccess()
    testRejectsInvalidBinding()
    testLockFailureRetainsOwnership()
    testPreflightFailureRecordsManualReview()
    testIntentAppendFailureRetainsOwnership()
    testRenameFailureRecordsPostIntentManualReview()
    testInspectionIdentityChangeStopsSecondRename()
    testCompletionAppendFailureRetainsOwnership()
    testManualReviewAppendFailureRetainsOwnership()
    print("9 iOS C/O/S coordinator host tests passed")
  }

  static func testSuccess() {
    let operations = fake()
    let result = RestoreReceiptsDirectoryTransactionCoordinator().run(operations, binding())
    require(result.status == .installed, "valid transaction did not install")
    require(result.lockDisposition == .callerMayRelease, "success did not permit caller release")
    require(result.lastPhase == .installComplete && result.mutationStarted, "success phase/state incorrect")
    require(operations.journalPhases.count == 2 &&
      operations.journalPhases[0] == .installIntent &&
      operations.journalPhases[1] == .installComplete, "journal transitions out of order")
    require(operations.events.contains("rename_C_to_O") &&
      operations.events.contains("rename_S_to_C"), "both directory moves were not executed")
  }

  static func testRejectsInvalidBinding() {
    var value = binding()
    value = RestoreReceiptsDirectoryTransactionBinding(
      profileId: value.profileId, transactionId: value.transactionId,
      journalFileName: value.journalFileName, originalName: value.selectedName,
      selectedName: value.selectedName, intent: value.intent, complete: value.complete,
      manualBeforeIntent: value.manualBeforeIntent, manualAfterIntent: value.manualAfterIntent
    )
    let operations = fake()
    let result = RestoreReceiptsDirectoryTransactionCoordinator().run(operations, value)
    require(result.status == .rejectedBeforeMutation, "colliding names were accepted")
    require(operations.events.isEmpty, "invalid binding reached operations")
  }

  static func testLockFailureRetainsOwnership() {
    let operations = fake("verify")
    let result = RestoreReceiptsDirectoryTransactionCoordinator().run(operations, binding())
    require(result.status == .lockUnavailable, "lock failure was misclassified")
    require(result.lockDisposition == .callerMustRetain, "lock failure allowed release")
    require(operations.journalPhases.isEmpty, "journal was touched without a verified lock")
  }

  static func testPreflightFailureRecordsManualReview() {
    let states = [inspection(0, treeSafe: false)]
    let operations = FakeOperations(states)
    let result = RestoreReceiptsDirectoryTransactionCoordinator().run(operations, binding())
    require(result.status == .stoppedForManualReview, "unsafe preflight was not stopped")
    require(result.lockDisposition == .callerMayRelease, "durable pre-intent manual review did not permit release")
    require(operations.journalPhases == [.manualReview], "pre-intent manual marker missing")
    require(!result.mutationStarted, "preflight failure marked a mutation")
  }

  static func testIntentAppendFailureRetainsOwnership() {
    let operations = fake("append_installIntent")
    let result = RestoreReceiptsDirectoryTransactionCoordinator().run(operations, binding())
    require(result.status == .stoppedForManualReview, "intent append failure was not stopped")
    require(result.lockDisposition == .callerMustRetain, "ambiguous intent append allowed release")
    require(!result.mutationStarted, "intent append failure reported mutation")
    require(!operations.events.contains("rename_C_to_O"), "rename ran after failed intent append")
  }

  static func testRenameFailureRecordsPostIntentManualReview() {
    let operations = fake("rename_C_to_O")
    let result = RestoreReceiptsDirectoryTransactionCoordinator().run(operations, binding())
    require(result.status == .stoppedForManualReview, "rename failure was not stopped")
    require(result.lockDisposition == .callerMayRelease, "durable post-intent manual marker did not permit release")
    require(result.mutationStarted, "failed rename was not treated as mutation-uncertain")
    require(operations.journalPhases == [.installIntent, .manualReview], "post-intent manual marker missing")
  }

  static func testInspectionIdentityChangeStopsSecondRename() {
    let states = [
      inspection(0),
      inspection(1, canonicalParent: RestoreReceiptsDirectoryIdentity(device: 7, inode: 999))
    ]
    let operations = FakeOperations(states)
    let result = RestoreReceiptsDirectoryTransactionCoordinator().run(operations, binding())
    require(result.status == .stoppedForManualReview, "parent substitution was not stopped")
    require(result.lockDisposition == .callerMayRelease, "manual marker not recorded")
    require(!operations.events.contains("rename_S_to_C"), "second rename ran after identity mismatch")
    require(operations.journalPhases == [.installIntent, .manualReview], "identity mismatch did not get manual marker")
  }

  static func testCompletionAppendFailureRetainsOwnership() {
    let operations = fake("append_installComplete")
    let result = RestoreReceiptsDirectoryTransactionCoordinator().run(operations, binding())
    require(result.status == .stoppedForManualReview, "completion append failure was not stopped")
    require(result.lockDisposition == .callerMustRetain, "ambiguous completion append allowed release")
    require(result.mutationStarted, "completion append failure lost mutation state")
    require(operations.journalPhases == [.installIntent], "unexpected journal fallback after ambiguous completion")
  }

  static func testManualReviewAppendFailureRetainsOwnership() {
    let operations = fake("rename_C_to_O")
    // Fail both the first rename and the subsequent manual-review marker.
    operations.failAt = "append_manualReview"
    // Trigger a preflight stop instead, then fail its manual marker.
    operations.inspectionStates = [inspection(0, treeSafe: false)]
    let result = RestoreReceiptsDirectoryTransactionCoordinator().run(operations, binding())
    require(result.status == .stoppedForManualReview, "manual-marker failure was not stopped")
    require(result.lockDisposition == .callerMustRetain, "failed manual marker allowed release")
  }
}
