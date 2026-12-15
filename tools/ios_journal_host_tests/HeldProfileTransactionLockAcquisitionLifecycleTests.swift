import Foundation

enum InjectedAcquisitionCleanupFailure: Error {
  case unlock
  case close
}

@main
struct HeldProfileTransactionLockAcquisitionLifecycleTests {
  static func require(_ value: @autoclosure () -> Bool, _ message: String) {
    if !value() { fatalError(message) }
  }

  static func main() throws {
    try testUnlockFailureRetainsLockAndDescriptor()
    try testCloseFailureRetainsDescriptorAndNeverRetries()
    try testSuccessfulCleanupClosesDescriptor()
    try testReleaseResumesOnlySafeRemainingCleanup()
    print("4 iOS acquisition cleanup lifecycle fault-injection tests passed")
  }

  static func testUnlockFailureRetainsLockAndDescriptor() throws {
    var closes = 0
    let state = RestoreHeldProfileTransactionLockLifecycle.cleanupFailedAcquisition(
      lockWasAcquired: true,
      unlock: { throw InjectedAcquisitionCleanupFailure.unlock },
      close: { closes += 1 }
    )
    require(state.lockHeld && !state.closeAttempted && !state.descriptorClosed,
            "unlock failure did not retain both lock and descriptor")
    require(closes == 0, "descriptor closed after unlock failure")
  }

  static func testCloseFailureRetainsDescriptorAndNeverRetries() throws {
    var closes = 0
    var state = RestoreHeldProfileTransactionLockLifecycle.cleanupFailedAcquisition(
      lockWasAcquired: false,
      unlock: {},
      close: {
        closes += 1
        throw InjectedAcquisitionCleanupFailure.close
      }
    )
    require(!state.lockHeld && state.closeAttempted && !state.descriptorClosed,
            "close failure state was not retained")
    do {
      try RestoreHeldProfileTransactionLockLifecycle.release(
        state: &state, unlock: {}, close: { closes += 1 }, removeOwnership: {}
      )
      fatalError("ambiguous close state was released")
    } catch {}
    require(closes == 1, "ambiguous close was retried")
  }

  static func testSuccessfulCleanupClosesDescriptor() throws {
    var unlocks = 0
    var closes = 0
    let state = RestoreHeldProfileTransactionLockLifecycle.cleanupFailedAcquisition(
      lockWasAcquired: true,
      unlock: { unlocks += 1 },
      close: { closes += 1 }
    )
    require(unlocks == 1 && closes == 1, "cleanup operations did not run once")
    require(!state.lockHeld && state.closeAttempted && state.descriptorClosed,
            "successful cleanup state is incorrect")
  }

  static func testReleaseResumesOnlySafeRemainingCleanup() throws {
    var unlocks = 0
    var closes = 0
    var removals = 0
    var state = RestoreHeldProfileTransactionLockLifecycle.cleanupFailedAcquisition(
      lockWasAcquired: true,
      unlock: { throw InjectedAcquisitionCleanupFailure.unlock },
      close: { closes += 1 }
    )
    try RestoreHeldProfileTransactionLockLifecycle.release(
      state: &state,
      unlock: { unlocks += 1 },
      close: { closes += 1 },
      removeOwnership: { removals += 1 }
    )
    require(unlocks == 1 && closes == 1 && removals == 1,
            "safe retry did not release, close and remove in order")
  }
}
