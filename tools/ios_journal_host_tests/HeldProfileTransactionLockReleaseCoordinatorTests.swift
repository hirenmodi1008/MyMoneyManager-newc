import Foundation

enum InjectedHeldLockReleaseFailure: Error {
  case unlock
  case close
}

@main
struct HeldProfileTransactionLockReleaseCoordinatorTests {
  static func require(_ condition: @autoclosure () -> Bool, _ message: String) {
    if !condition() { fatalError(message) }
  }

  static func main() throws {
    try testSuccessfulReleaseOrdering()
    testUnlockFailureRetainsOwnership()
    testCloseFailureRetainsOwnershipWithoutRetry()
    print("3 iOS held-lock release fault-injection tests passed")
  }

  static func testSuccessfulReleaseOrdering() throws {
    var events: [String] = []
    try RestoreHeldProfileTransactionLockReleaseCoordinator.release(
      unlock: { events.append("unlock") },
      close: { events.append("close") },
      removeOwnership: { events.append("remove") }
    )
    require(events == ["unlock", "close", "remove"], "successful release ordering is incorrect")
  }

  static func testUnlockFailureRetainsOwnership() {
    var closeCalls = 0
    var removeCalls = 0
    do {
      try RestoreHeldProfileTransactionLockReleaseCoordinator.release(
        unlock: { throw InjectedHeldLockReleaseFailure.unlock },
        close: { closeCalls += 1 },
        removeOwnership: { removeCalls += 1 }
      )
      fatalError("unlock failure was not propagated")
    } catch {}
    require(closeCalls == 0, "close ran after unlock failure")
    require(removeCalls == 0, "ownership was removed after unlock failure")
  }

  static func testCloseFailureRetainsOwnershipWithoutRetry() {
    var closeCalls = 0
    var removeCalls = 0
    do {
      try RestoreHeldProfileTransactionLockReleaseCoordinator.release(
        unlock: {},
        close: {
          closeCalls += 1
          throw InjectedHeldLockReleaseFailure.close
        },
        removeOwnership: { removeCalls += 1 }
      )
      fatalError("close failure was not propagated")
    } catch {}
    require(closeCalls == 1, "close was retried after an ambiguous failure")
    require(removeCalls == 0, "ownership was removed after close failure")
  }
}
