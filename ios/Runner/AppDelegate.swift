import Flutter
import UIKit
import UserNotifications
import Darwin
import Foundation


// BEGIN RESTORE JOURNAL WRITE COORDINATOR
// Injectable journal append coordinator. Production supplies Darwin operations;
// host tests can inject short writes and sync failures.
struct RestoreDurableJournalWriteCoordinator {
  static func append(
    _ data: Data,
    write: (UnsafeRawPointer, Int) -> Int,
    syncFile: () throws -> Void,
    syncParentDirectory: () throws -> Void
  ) throws {
    guard !data.isEmpty else { return }
    try data.withUnsafeBytes { raw in
      guard let base = raw.baseAddress else { return }
      var offset = 0
      while offset < data.count {
        let written = write(base.advanced(by: offset), data.count - offset)
        if written < 0 {
          if errno == EINTR { continue }
          throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
        if written == 0 || written > data.count - offset {
          throw POSIXError(.EIO)
        }
        offset += written
      }
    }
    try syncFile()
    try syncParentDirectory()
  }
}
// END RESTORE JOURNAL WRITE COORDINATOR

// BEGIN RESTORE STAGED PROMOTION COORDINATOR
struct RestorePromotionFileIdentity: Equatable {
  let device: UInt64
  let inode: UInt64
}

protocol RestoreStagedPromotionOperations {
  func inspectRegularFile(_ path: String) throws -> RestorePromotionFileIdentity
  func assertPathAbsent(_ path: String) throws
  func openAndSyncRegularFile(_ path: String) throws -> RestorePromotionFileIdentity
  func renameExclusive(_ source: String, _ destination: String) throws
  func syncDirectory(_ path: String) throws
}

struct RestoreStagedPromotionCoordinator {
  static func promote(
    source: String,
    destination: String,
    directory: String,
    operations: RestoreStagedPromotionOperations
  ) throws {
    let inspectedSource = try operations.inspectRegularFile(source)
    try operations.assertPathAbsent(destination)
    let openedSource = try operations.openAndSyncRegularFile(source)
    guard openedSource == inspectedSource else {
      throw NSError(domain: "RestoreFilesystem", code: 35, userInfo: [
        NSLocalizedDescriptionKey: "Opened staged source changed identity"
      ])
    }
    let currentSource = try operations.inspectRegularFile(source)
    guard currentSource == openedSource else {
      throw NSError(domain: "RestoreFilesystem", code: 36, userInfo: [
        NSLocalizedDescriptionKey: "Staged source changed before exclusive rename"
      ])
    }
    try operations.renameExclusive(source, destination)
    let promotedDestination = try operations.inspectRegularFile(destination)
    guard promotedDestination == openedSource else {
      throw NSError(domain: "RestoreFilesystem", code: 37, userInfo: [
        NSLocalizedDescriptionKey: "Promoted destination does not match staged source"
      ])
    }
    try operations.syncDirectory(directory)
  }
}
// END RESTORE STAGED PROMOTION COORDINATOR

// BEGIN HELD PROFILE TRANSACTION LOCK RELEASE COORDINATOR
// Preserve the in-process ownership record unless both unlock and close succeed.
// A failed close is never retried because descriptor state may be ambiguous.
struct RestoreHeldProfileTransactionLockReleaseCoordinator {
  static func release(
    unlock: () throws -> Void,
    close: () throws -> Void,
    removeOwnership: () -> Void
  ) throws {
    try unlock()
    try close()
    removeOwnership()
  }
}
// END HELD PROFILE TRANSACTION LOCK RELEASE COORDINATOR

// BEGIN HELD PROFILE TRANSACTION LOCK ACQUISITION LIFECYCLE
// Tracks uncertain cleanup without retrying a close whose result was ambiguous.
struct RestoreHeldProfileTransactionLockLifecycle {
  struct State {
    var lockHeld: Bool
    var closeAttempted: Bool
    var descriptorClosed: Bool
  }

  static func cleanupFailedAcquisition(
    lockWasAcquired: Bool,
    unlock: () throws -> Void,
    close: () throws -> Void
  ) -> State {
    var state = State(
      lockHeld: lockWasAcquired,
      closeAttempted: false,
      descriptorClosed: false
    )
    if state.lockHeld {
      do {
        try unlock()
        state.lockHeld = false
      } catch {
        return state
      }
    }
    state.closeAttempted = true
    do {
      try close()
      state.descriptorClosed = true
    } catch {
      // Keep the descriptor state unknown. Never retry close.
    }
    return state
  }

  static func release(
    state: inout State,
    unlock: () throws -> Void,
    close: () throws -> Void,
    removeOwnership: () -> Void
  ) throws {
    if state.lockHeld {
      try unlock()
      state.lockHeld = false
    }
    if state.closeAttempted && !state.descriptorClosed {
      throw NSError(domain: "RestoreFilesystem", code: 62, userInfo: [
        NSLocalizedDescriptionKey: "Previous descriptor close failed; ownership retained for manual review"
      ])
    }
    if !state.descriptorClosed {
      state.closeAttempted = true
      try close()
      state.descriptorClosed = true
    }
    removeOwnership()
  }
}
// END HELD PROFILE TRANSACTION LOCK ACQUISITION LIFECYCLE


// BEGIN RESTORE RECEIPTS DIRECTORY TRANSACTION COORDINATOR
// Platform-neutral transaction semantics. Darwin performs the filesystem work;
// host tests inject failures without mutating app data.
struct RestoreReceiptsDirectoryIdentity: Equatable {
  let device: UInt64
  let inode: UInt64
}

enum RestoreReceiptsDirectoryEntryKind: Equatable {
  case missing
  case directory
  case unsafe
}

struct RestoreReceiptsDirectoryEntry {
  let kind: RestoreReceiptsDirectoryEntryKind
  let identity: RestoreReceiptsDirectoryIdentity?

  var isValidDirectory: Bool {
    kind == .directory && identity != nil
  }

  var isValidMissing: Bool {
    kind == .missing && identity == nil
  }
}

struct RestoreReceiptsDirectoryInspection {
  let canonical: RestoreReceiptsDirectoryEntry
  let original: RestoreReceiptsDirectoryEntry
  let selected: RestoreReceiptsDirectoryEntry
  let canonicalParent: RestoreReceiptsDirectoryIdentity
  let stagingParent: RestoreReceiptsDirectoryIdentity
  let sameFilesystem: Bool
  let descriptorRelativeNoFollow: Bool
  let descriptorsRevalidated: Bool
  let allTreesSafe: Bool
}

enum RestoreReceiptsDirectoryJournalPhase: Equatable {
  case installIntent
  case installComplete
  case manualReview
}

struct RestoreReceiptsDirectoryJournalTransition {
  let phase: RestoreReceiptsDirectoryJournalPhase
  let expectedPreviousSnapshot: String
  let nextSnapshot: String
}

struct RestoreReceiptsDirectoryTransactionBinding {
  let profileId: String
  let transactionId: String
  let journalFileName: String
  let originalName: String
  let selectedName: String
  let intent: RestoreReceiptsDirectoryJournalTransition
  let complete: RestoreReceiptsDirectoryJournalTransition
  let manualBeforeIntent: RestoreReceiptsDirectoryJournalTransition
  let manualAfterIntent: RestoreReceiptsDirectoryJournalTransition

  var isValid: Bool {
    let uuidPattern = "^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$"
    let namePattern = "^[A-Za-z0-9_-]{1,120}$"
    let journalPattern = "^[A-Za-z0-9_-]{1,120}\\.txn\\.jsonl$"
    func matches(_ value: String, _ pattern: String) -> Bool {
      value.range(of: pattern, options: .regularExpression) != nil
    }
    func validTransition(_ value: RestoreReceiptsDirectoryJournalTransition,
                         _ phase: RestoreReceiptsDirectoryJournalPhase) -> Bool {
      value.phase == phase &&
        !value.expectedPreviousSnapshot.isEmpty &&
        !value.nextSnapshot.isEmpty &&
        value.expectedPreviousSnapshot.count <= 16 * 1024 &&
        value.nextSnapshot.count <= 16 * 1024 &&
        !value.expectedPreviousSnapshot.contains("\n") &&
        !value.nextSnapshot.contains("\n") &&
        !value.expectedPreviousSnapshot.contains("\r") &&
        !value.nextSnapshot.contains("\r") &&
        value.expectedPreviousSnapshot != value.nextSnapshot
    }
    return matches(profileId, uuidPattern) &&
      matches(transactionId, namePattern) &&
      matches(journalFileName, journalPattern) &&
      matches(originalName, namePattern) &&
      matches(selectedName, namePattern) &&
      transactionId != profileId &&
      originalName != profileId && selectedName != profileId &&
      transactionId != originalName && transactionId != selectedName &&
      originalName != selectedName &&
      validTransition(intent, .installIntent) &&
      validTransition(complete, .installComplete) &&
      validTransition(manualBeforeIntent, .manualReview) &&
      validTransition(manualAfterIntent, .manualReview) &&
      manualBeforeIntent.expectedPreviousSnapshot == intent.expectedPreviousSnapshot &&
      complete.expectedPreviousSnapshot == intent.nextSnapshot &&
      manualAfterIntent.expectedPreviousSnapshot == intent.nextSnapshot &&
      manualBeforeIntent.nextSnapshot != intent.nextSnapshot &&
      manualAfterIntent.nextSnapshot != complete.nextSnapshot &&
      manualBeforeIntent.nextSnapshot != complete.nextSnapshot &&
      manualBeforeIntent.nextSnapshot != manualAfterIntent.nextSnapshot &&
      manualAfterIntent.nextSnapshot != intent.expectedPreviousSnapshot
  }
}

protocol RestoreReceiptsDirectoryTransactionOperations {
  func verifyCallerHeldProfileLock(_ binding: RestoreReceiptsDirectoryTransactionBinding) throws
  func inspect(_ binding: RestoreReceiptsDirectoryTransactionBinding) throws -> RestoreReceiptsDirectoryInspection
  func appendDurableJournal(_ transition: RestoreReceiptsDirectoryJournalTransition) throws
  func renameCanonicalToOriginal(
    _ binding: RestoreReceiptsDirectoryTransactionBinding,
    _ inspectedState: RestoreReceiptsDirectoryInspection
  ) throws
  func renameSelectedToCanonical(
    _ binding: RestoreReceiptsDirectoryTransactionBinding,
    _ inspectedState: RestoreReceiptsDirectoryInspection
  ) throws
  func syncAffectedParents(
    _ binding: RestoreReceiptsDirectoryTransactionBinding,
    bothParents: Bool
  ) throws
}

enum RestoreReceiptsDirectoryTransactionStatus: Equatable {
  case installed
  case rejectedBeforeMutation
  case stoppedForManualReview
  case lockUnavailable
}

enum RestoreReceiptsDirectoryLockDisposition: Equatable {
  case callerMayRelease
  case callerMustRetain
}

enum RestoreReceiptsDirectoryTransactionPhase: Equatable {
  case notStarted
  case installIntent
  case installComplete
}

struct RestoreReceiptsDirectoryTransactionResult {
  let status: RestoreReceiptsDirectoryTransactionStatus
  let errorCode: Int
  let lastPhase: RestoreReceiptsDirectoryTransactionPhase
  let mutationStarted: Bool
  let lockDisposition: RestoreReceiptsDirectoryLockDisposition
}

struct RestoreReceiptsDirectoryTransactionCoordinator {
  private func failureCode(_ error: Error) -> Int {
    if let value = error as? RestoreReceiptsDirectoryTransactionFailure {
      return value.code
    }
    if let value = error as? POSIXError {
      return Int(value.code.rawValue)
    }
    return Int(EIO)
  }

  private func validPreflight(_ value: RestoreReceiptsDirectoryInspection) -> Bool {
    guard value.canonical.isValidDirectory,
          value.original.isValidMissing,
          value.selected.isValidDirectory,
          let canonical = value.canonical.identity,
          let selected = value.selected.identity else { return false }
    return value.sameFilesystem &&
      value.canonicalParent.device == value.stagingParent.device &&
      value.descriptorRelativeNoFollow &&
      value.descriptorsRevalidated &&
      value.allTreesSafe &&
      canonical != selected
  }

  private func validAfterPreserve(
    _ value: RestoreReceiptsDirectoryInspection,
    _ old: RestoreReceiptsDirectoryIdentity,
    _ selected: RestoreReceiptsDirectoryIdentity,
    _ canonicalParent: RestoreReceiptsDirectoryIdentity,
    _ stagingParent: RestoreReceiptsDirectoryIdentity
  ) -> Bool {
    return value.canonical.isValidMissing &&
      value.original.isValidDirectory &&
      value.original.identity == old &&
      value.selected.isValidDirectory &&
      value.selected.identity == selected &&
      value.canonicalParent == canonicalParent &&
      value.stagingParent == stagingParent &&
      value.sameFilesystem &&
      value.canonicalParent.device == value.stagingParent.device &&
      value.descriptorRelativeNoFollow &&
      value.descriptorsRevalidated &&
      value.allTreesSafe
  }

  private func validAfterPromote(
    _ value: RestoreReceiptsDirectoryInspection,
    _ old: RestoreReceiptsDirectoryIdentity,
    _ selected: RestoreReceiptsDirectoryIdentity,
    _ canonicalParent: RestoreReceiptsDirectoryIdentity,
    _ stagingParent: RestoreReceiptsDirectoryIdentity
  ) -> Bool {
    return value.canonical.isValidDirectory &&
      value.canonical.identity == selected &&
      value.original.isValidDirectory &&
      value.original.identity == old &&
      value.selected.isValidMissing &&
      value.canonicalParent == canonicalParent &&
      value.stagingParent == stagingParent &&
      value.sameFilesystem &&
      value.canonicalParent.device == value.stagingParent.device &&
      value.descriptorRelativeNoFollow &&
      value.descriptorsRevalidated &&
      value.allTreesSafe
  }

  private func stop(
    _ operations: RestoreReceiptsDirectoryTransactionOperations,
    _ binding: RestoreReceiptsDirectoryTransactionBinding,
    _ errorCode: Int,
    _ phase: RestoreReceiptsDirectoryTransactionPhase,
    _ mutationStarted: Bool,
    _ manualAppendIsSafe: Bool = true
  ) -> RestoreReceiptsDirectoryTransactionResult {
    guard manualAppendIsSafe else {
      return RestoreReceiptsDirectoryTransactionResult(
        status: .stoppedForManualReview,
        errorCode: errorCode,
        lastPhase: phase,
        mutationStarted: mutationStarted,
        lockDisposition: .callerMustRetain
      )
    }
    let transition = phase == .notStarted
      ? binding.manualBeforeIntent
      : binding.manualAfterIntent
    do {
      try operations.appendDurableJournal(transition)
      return RestoreReceiptsDirectoryTransactionResult(
        status: .stoppedForManualReview,
        errorCode: errorCode,
        lastPhase: phase,
        mutationStarted: mutationStarted,
        lockDisposition: .callerMayRelease
      )
    } catch {
      return RestoreReceiptsDirectoryTransactionResult(
        status: .stoppedForManualReview,
        errorCode: failureCode(error),
        lastPhase: phase,
        mutationStarted: mutationStarted,
        lockDisposition: .callerMustRetain
      )
    }
  }

  func run(
    _ operations: RestoreReceiptsDirectoryTransactionOperations,
    _ binding: RestoreReceiptsDirectoryTransactionBinding
  ) -> RestoreReceiptsDirectoryTransactionResult {
    guard binding.isValid else {
      return RestoreReceiptsDirectoryTransactionResult(
        status: .rejectedBeforeMutation,
        errorCode: 22, // EINVAL
        lastPhase: .notStarted,
        mutationStarted: false,
        lockDisposition: .callerMustRetain
      )
    }
    do {
      try operations.verifyCallerHeldProfileLock(binding)
    } catch {
      return RestoreReceiptsDirectoryTransactionResult(
        status: .lockUnavailable,
        errorCode: failureCode(error),
        lastPhase: .notStarted,
        mutationStarted: false,
        lockDisposition: .callerMustRetain
      )
    }

    let before: RestoreReceiptsDirectoryInspection
    do {
      before = try operations.inspect(binding)
      guard validPreflight(before),
            let old = before.canonical.identity,
            let selected = before.selected.identity else {
        return stop(operations, binding, 22, .notStarted, false)
      }
      let canonicalParent = before.canonicalParent
      let stagingParent = before.stagingParent
      do {
        try operations.appendDurableJournal(binding.intent)
      } catch {
        return stop(operations, binding, failureCode(error), .installIntent, false, false)
      }

      do {
        try operations.renameCanonicalToOriginal(binding, before)
      } catch {
        return stop(operations, binding, failureCode(error), .installIntent, true)
      }
      do {
        try operations.syncAffectedParents(binding, bothParents: false)
      } catch {
        return stop(operations, binding, failureCode(error), .installIntent, true)
      }

      let preserved: RestoreReceiptsDirectoryInspection
      do {
        preserved = try operations.inspect(binding)
      } catch {
        return stop(operations, binding, failureCode(error), .installIntent, true)
      }
      guard validAfterPreserve(
        preserved, old, selected, canonicalParent, stagingParent
      ) else {
        return stop(operations, binding, Int(ESTALE), .installIntent, true) // ESTALE
      }

      do {
        try operations.renameSelectedToCanonical(binding, preserved)
      } catch {
        return stop(operations, binding, failureCode(error), .installIntent, true)
      }
      do {
        try operations.syncAffectedParents(binding, bothParents: true)
      } catch {
        return stop(operations, binding, failureCode(error), .installIntent, true)
      }

      let installed: RestoreReceiptsDirectoryInspection
      do {
        installed = try operations.inspect(binding)
      } catch {
        return stop(operations, binding, failureCode(error), .installIntent, true)
      }
      guard validAfterPromote(
        installed, old, selected, canonicalParent, stagingParent
      ) else {
        return stop(operations, binding, Int(ESTALE), .installIntent, true)
      }
      do {
        try operations.appendDurableJournal(binding.complete)
      } catch {
        return stop(operations, binding, failureCode(error), .installIntent, true, false)
      }

      return RestoreReceiptsDirectoryTransactionResult(
        status: .installed,
        errorCode: 0,
        lastPhase: .installComplete,
        mutationStarted: true,
        lockDisposition: .callerMayRelease
      )
    } catch {
      return stop(operations, binding, failureCode(error), .notStarted, false)
    }
  }
}

struct RestoreReceiptsDirectoryTransactionFailure: Error {
  let code: Int
}
// END RESTORE RECEIPTS DIRECTORY TRANSACTION COORDINATOR


private struct DarwinRestoreStagedPromotionOperations: RestoreStagedPromotionOperations {
  func inspectRegularFile(_ path: String) throws -> RestorePromotionFileIdentity {
    var info = stat()
    guard lstat(path, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG else {
      throw NSError(domain: "RestoreFilesystem", code: 3, userInfo: [
        NSLocalizedDescriptionKey: "Staged path must be a regular non-symlink file"
      ])
    }
    return RestorePromotionFileIdentity(device: UInt64(info.st_dev), inode: UInt64(info.st_ino))
  }

  func assertPathAbsent(_ path: String) throws {
    var info = stat()
    guard lstat(path, &info) != 0 && errno == ENOENT else {
      throw NSError(domain: "RestoreFilesystem", code: 4, userInfo: [
        NSLocalizedDescriptionKey: "Destination already exists or cannot be inspected"
      ])
    }
  }

  func openAndSyncRegularFile(_ path: String) throws -> RestorePromotionFileIdentity {
    let fd = open(path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK)
    guard fd >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
    defer { close(fd) }
    var info = stat()
    guard fstat(fd, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG else {
      throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
    }
    guard fsync(fd) == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
    return RestorePromotionFileIdentity(device: UInt64(info.st_dev), inode: UInt64(info.st_ino))
  }

  func renameExclusive(_ source: String, _ destination: String) throws {
    let result = source.withCString { sourcePath in
      destination.withCString { destinationPath in
        renamex_np(sourcePath, destinationPath, UInt32(RENAME_EXCL))
      }
    }
    guard result == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
  }

  func syncDirectory(_ path: String) throws {
    let fd = open(path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW)
    guard fd >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
    defer { close(fd) }
    guard fsync(fd) == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
  }
}

private final class DarwinRestoreReceiptsDirectoryOperations: RestoreReceiptsDirectoryTransactionOperations {
  private struct ParentHandles {
    let documentsRoot: Int32
    let applicationSupportRoot: Int32
    let canonical: Int32
    let staging: Int32
    let canonicalIdentity: RestoreReceiptsDirectoryIdentity
    let stagingIdentity: RestoreReceiptsDirectoryIdentity
  }

  private struct TreeBudget {
    var entries = 0
    var totalBytes: Int64 = 0
  }

  private let documentsRootPath: String
  private let applicationSupportRootPath: String
  private let profileId: String
  private let heldLockDescriptor: Int32
  private let journalAppend: (RestoreReceiptsDirectoryJournalTransition) throws -> Void
  private var expectedCanonicalParent: RestoreReceiptsDirectoryIdentity?
  private var expectedStagingParent: RestoreReceiptsDirectoryIdentity?

  init(
    documentsRootPath: String,
    applicationSupportRootPath: String,
    profileId: String,
    heldLockDescriptor: Int32,
    journalAppend: @escaping (RestoreReceiptsDirectoryJournalTransition) throws -> Void
  ) {
    self.documentsRootPath = documentsRootPath
    self.applicationSupportRootPath = applicationSupportRootPath
    self.profileId = profileId
    self.heldLockDescriptor = heldLockDescriptor
    self.journalAppend = journalAppend
  }

  private func fail(_ code: Int32) -> POSIXError {
    POSIXError(POSIXErrorCode(rawValue: code) ?? .EIO)
  }

  private func identity(_ info: stat) -> RestoreReceiptsDirectoryIdentity {
    RestoreReceiptsDirectoryIdentity(
      device: UInt64(info.st_dev),
      inode: UInt64(info.st_ino)
    )
  }

  private func openDirectoryAt(_ parent: Int32, _ name: String) -> Int32 {
    name.withCString {
      openat(parent, $0, O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW)
    }
  }

  private func statAt(_ parent: Int32, _ name: String, _ output: inout stat) -> Int32 {
    name.withCString {
      fstatat(parent, $0, &output, AT_SYMLINK_NOFOLLOW)
    }
  }

  private func withParents<T>(_ body: (ParentHandles) throws -> T) throws -> T {
    guard documentsRootPath.hasPrefix("/"),
          applicationSupportRootPath.hasPrefix("/") else {
      throw fail(EINVAL)
    }
    let documentsFD = open(
      documentsRootPath,
      O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW
    )
    guard documentsFD >= 0 else { throw fail(errno) }
    defer { Darwin.close(documentsFD) }

    let supportFD = open(
      applicationSupportRootPath,
      O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW
    )
    guard supportFD >= 0 else { throw fail(errno) }
    defer { Darwin.close(supportFD) }

    let canonicalFD = openDirectoryAt(documentsFD, "private_receipts")
    guard canonicalFD >= 0 else { throw fail(errno) }
    defer { Darwin.close(canonicalFD) }

    let stagingFD = openDirectoryAt(supportFD, "RestoreStaging")
    guard stagingFD >= 0 else { throw fail(errno) }
    defer { Darwin.close(stagingFD) }

    var canonicalInfo = stat()
    var stagingInfo = stat()
    guard fstat(canonicalFD, &canonicalInfo) == 0 else { throw fail(errno) }
    guard fstat(stagingFD, &stagingInfo) == 0 else { throw fail(errno) }
    guard (canonicalInfo.st_mode & S_IFMT) == S_IFDIR,
          (stagingInfo.st_mode & S_IFMT) == S_IFDIR else {
      throw fail(ENOTDIR)
    }

    let handles = ParentHandles(
      documentsRoot: documentsFD,
      applicationSupportRoot: supportFD,
      canonical: canonicalFD,
      staging: stagingFD,
      canonicalIdentity: identity(canonicalInfo),
      stagingIdentity: identity(stagingInfo)
    )
    try validateParentEdges(handles)
    return try body(handles)
  }

  private func validateParentEdges(_ handles: ParentHandles) throws {
    var canonicalEdge = stat()
    var stagingEdge = stat()
    guard statAt(handles.documentsRoot, "private_receipts", &canonicalEdge) == 0 else {
      throw fail(errno)
    }
    guard statAt(handles.applicationSupportRoot, "RestoreStaging", &stagingEdge) == 0 else {
      throw fail(errno)
    }
    guard (canonicalEdge.st_mode & S_IFMT) == S_IFDIR,
          (stagingEdge.st_mode & S_IFMT) == S_IFDIR,
          identity(canonicalEdge) == handles.canonicalIdentity,
          identity(stagingEdge) == handles.stagingIdentity else {
      throw fail(ESTALE)
    }
  }

  private func verifyHeldLock(_ handles: ParentHandles) throws {
    var heldInfo = stat()
    guard fstat(heldLockDescriptor, &heldInfo) == 0 else { throw fail(errno) }
    guard (heldInfo.st_mode & S_IFMT) == S_IFREG else { throw fail(EINVAL) }

    let lockName = "profile_\(profileId).transaction.lock"
    var namedInfo = stat()
    guard statAt(handles.staging, lockName, &namedInfo) == 0 else { throw fail(errno) }
    guard (namedInfo.st_mode & S_IFMT) == S_IFREG,
          identity(namedInfo) == identity(heldInfo) else {
      throw fail(ESTALE)
    }
    try validateParentEdges(handles)
  }

  private func inspectTree(
    _ directoryFD: Int32,
    depth: Int,
    budget: inout TreeBudget
  ) throws {
    guard depth <= 32 else { throw fail(ELOOP) }
    let duplicateFD = dup(directoryFD)
    guard duplicateFD >= 0 else { throw fail(errno) }
    guard let stream = fdopendir(duplicateFD) else {
      let saved = errno
      Darwin.close(duplicateFD)
      throw fail(saved)
    }
    defer { closedir(stream) }

    while true {
      errno = 0
      guard let entry = readdir(stream) else {
        if errno == 0 { break }
        throw fail(errno)
      }
      let name = withUnsafePointer(to: &entry.pointee.d_name) { pointer in
        pointer.withMemoryRebound(to: CChar.self, capacity: 256) {
          String(cString: $0)
        }
      }
      if name == "." || name == ".." { continue }
      guard !name.isEmpty && !name.contains("/") else { throw fail(EINVAL) }

      var before = stat()
      guard statAt(directoryFD, name, &before) == 0 else { throw fail(errno) }
      let kind = before.st_mode & S_IFMT
      budget.entries += 1
      guard budget.entries <= 10000 else { throw fail(EFBIG) }

      if kind == S_IFREG {
        guard before.st_size >= 0 else { throw fail(EINVAL) }
        budget.totalBytes += Int64(before.st_size)
        guard budget.totalBytes <= 2 * 1024 * 1024 * 1024 else {
          throw fail(EFBIG)
        }
        let childFD = name.withCString {
          openat(directoryFD, $0, O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK)
        }
        guard childFD >= 0 else { throw fail(errno) }
        var opened = stat()
        let statResult = fstat(childFD, &opened)
        let statError = statResult == 0 ? 0 : errno
        let closeResult = Darwin.close(childFD)
        let closeError = closeResult == 0 ? 0 : errno
        guard statResult == 0 else { throw fail(statError) }
        guard closeResult == 0 else { throw fail(closeError) }
        guard (opened.st_mode & S_IFMT) == S_IFREG,
              identity(opened) == identity(before) else {
          throw fail(ESTALE)
        }
      } else if kind == S_IFDIR {
        let childFD = openDirectoryAt(directoryFD, name)
        guard childFD >= 0 else { throw fail(errno) }
        var opened = stat()
        guard fstat(childFD, &opened) == 0 else {
          let saved = errno
          Darwin.close(childFD)
          throw fail(saved)
        }
        guard (opened.st_mode & S_IFMT) == S_IFDIR,
              identity(opened) == identity(before) else {
          Darwin.close(childFD)
          throw fail(ESTALE)
        }
        do {
          try inspectTree(childFD, depth: depth + 1, budget: &budget)
        } catch {
          _ = Darwin.close(childFD)
          throw error
        }
        guard Darwin.close(childFD) == 0 else { throw fail(errno) }
        var after = stat()
        guard statAt(directoryFD, name, &after) == 0,
              identity(after) == identity(opened),
              (after.st_mode & S_IFMT) == S_IFDIR else {
          throw fail(ESTALE)
        }
      } else {
        throw fail(EINVAL)
      }
    }
  }

  private func inspectEntry(
    _ parentFD: Int32,
    _ name: String
  ) throws -> RestoreReceiptsDirectoryEntry {
    var before = stat()
    if statAt(parentFD, name, &before) != 0 {
      if errno == ENOENT {
        return RestoreReceiptsDirectoryEntry(kind: .missing, identity: nil)
      }
      throw fail(errno)
    }
    guard (before.st_mode & S_IFMT) == S_IFDIR else {
      return RestoreReceiptsDirectoryEntry(kind: .unsafe, identity: nil)
    }
    let directoryFD = openDirectoryAt(parentFD, name)
    guard directoryFD >= 0 else { throw fail(errno) }
    defer { Darwin.close(directoryFD) }
    var opened = stat()
    guard fstat(directoryFD, &opened) == 0 else { throw fail(errno) }
    guard (opened.st_mode & S_IFMT) == S_IFDIR,
          identity(opened) == identity(before) else {
      throw fail(ESTALE)
    }
    var budget = TreeBudget()
    try inspectTree(directoryFD, depth: 0, budget: &budget)
    var after = stat()
    guard statAt(parentFD, name, &after) == 0,
          (after.st_mode & S_IFMT) == S_IFDIR,
          identity(after) == identity(opened) else {
      throw fail(ESTALE)
    }
    return RestoreReceiptsDirectoryEntry(kind: .directory, identity: identity(opened))
  }

  private func sameEntry(
    _ left: RestoreReceiptsDirectoryEntry,
    _ right: RestoreReceiptsDirectoryEntry
  ) -> Bool {
    left.kind == right.kind && left.identity == right.identity
  }

  private func inspectEntries(
    _ handles: ParentHandles,
    originalName: String,
    selectedName: String
  ) throws -> (RestoreReceiptsDirectoryEntry, RestoreReceiptsDirectoryEntry, RestoreReceiptsDirectoryEntry) {
    let canonical = try inspectEntry(handles.canonical, profileId)
    let original = try inspectEntry(handles.canonical, originalName)
    let selected = try inspectEntry(handles.staging, selectedName)
    return (canonical, original, selected)
  }

  func verifyCallerHeldProfileLock(
    _ binding: RestoreReceiptsDirectoryTransactionBinding
  ) throws {
    try withParents { handles in
      try verifyHeldLock(handles)
    }
  }

  func inspect(
    _ binding: RestoreReceiptsDirectoryTransactionBinding
  ) throws -> RestoreReceiptsDirectoryInspection {
    return try withParents { handles in
      try verifyHeldLock(handles)
      let first = try inspectEntries(
        handles, originalName: binding.originalName,
        selectedName: binding.selectedName
      )
      let second = try inspectEntries(
        handles, originalName: binding.originalName,
        selectedName: binding.selectedName
      )
      guard sameEntry(first.0, second.0) &&
            sameEntry(first.1, second.1) &&
            sameEntry(first.2, second.2) else {
        throw fail(ESTALE)
      }
      try validateParentEdges(handles)
      try verifyHeldLock(handles)
      if expectedCanonicalParent == nil {
        expectedCanonicalParent = handles.canonicalIdentity
        expectedStagingParent = handles.stagingIdentity
      } else if expectedCanonicalParent != handles.canonicalIdentity ||
                expectedStagingParent != handles.stagingIdentity {
        throw fail(ESTALE)
      }
      return RestoreReceiptsDirectoryInspection(
        canonical: second.0,
        original: second.1,
        selected: second.2,
        canonicalParent: handles.canonicalIdentity,
        stagingParent: handles.stagingIdentity,
        sameFilesystem: handles.canonicalIdentity.device == handles.stagingIdentity.device,
        descriptorRelativeNoFollow: true,
        descriptorsRevalidated: true,
        allTreesSafe: second.0.kind != .unsafe &&
          second.1.kind != .unsafe && second.2.kind != .unsafe
      )
    }
  }

  func appendDurableJournal(
    _ transition: RestoreReceiptsDirectoryJournalTransition
  ) throws {
    try journalAppend(transition)
  }

  func renameCanonicalToOriginal(
    _ binding: RestoreReceiptsDirectoryTransactionBinding,
    _ inspectedState: RestoreReceiptsDirectoryInspection
  ) throws {
    guard let source = inspectedState.canonical.identity else { throw fail(ESTALE) }
    try rename(
      binding,
      sourceParentIsStaging: false,
      sourceName: binding.profileId,
      destinationName: binding.originalName,
      expectedSource: source,
      expectedState: inspectedState
    )
  }

  func renameSelectedToCanonical(
    _ binding: RestoreReceiptsDirectoryTransactionBinding,
    _ inspectedState: RestoreReceiptsDirectoryInspection
  ) throws {
    guard let source = inspectedState.selected.identity else { throw fail(ESTALE) }
    try rename(
      binding,
      sourceParentIsStaging: true,
      sourceName: binding.selectedName,
      destinationName: binding.profileId,
      expectedSource: source,
      expectedState: inspectedState
    )
  }

  private func rename(
    _ binding: RestoreReceiptsDirectoryTransactionBinding,
    sourceParentIsStaging: Bool,
    sourceName: String,
    destinationName: String,
    expectedSource: RestoreReceiptsDirectoryIdentity,
    expectedState: RestoreReceiptsDirectoryInspection
  ) throws {
    try withParents { handles in
      try verifyHeldLock(handles)
      guard handles.canonicalIdentity == expectedState.canonicalParent,
            handles.stagingIdentity == expectedState.stagingParent,
            handles.canonicalIdentity == expectedCanonicalParent,
            handles.stagingIdentity == expectedStagingParent,
            handles.canonicalIdentity.device == handles.stagingIdentity.device else {
        throw fail(ESTALE)
      }
      let sourceParent = sourceParentIsStaging ? handles.staging : handles.canonical
      let destinationParent = handles.canonical

      // Re-run the complete no-follow tree inspection immediately before
      // rename, not just a top-level inode check. The coordinator's earlier
      // inspection remains the identity authority; this closes the gap where
      // entries inside the same directory inode could change between phases.
      let freshSource = try inspectEntry(sourceParent, sourceName)
      guard freshSource.isValidDirectory,
            freshSource.identity == expectedSource else {
        throw fail(ESTALE)
      }
      var sourceInfo = stat()
      guard statAt(sourceParent, sourceName, &sourceInfo) == 0 else { throw fail(errno) }
      guard (sourceInfo.st_mode & S_IFMT) == S_IFDIR,
            identity(sourceInfo) == expectedSource else {
        throw fail(ESTALE)
      }
      var destinationInfo = stat()
      if statAt(destinationParent, destinationName, &destinationInfo) == 0 {
        throw fail(EEXIST)
      }
      guard errno == ENOENT else { throw fail(errno) }
      try validateParentEdges(handles)
      try verifyHeldLock(handles)

      let renameResult = sourceName.withCString { sourceCString in
        destinationName.withCString { destinationCString in
          renameatx_np(sourceParent, sourceCString, destinationParent,
                       destinationCString, UInt32(RENAME_EXCL))
        }
      }
      guard renameResult == 0 else { throw fail(errno) }
      guard fsync(sourceParent) == 0 else { throw fail(errno) }
      if destinationParent != sourceParent {
        guard fsync(destinationParent) == 0 else { throw fail(errno) }
      }
      var promoted = stat()
      guard statAt(destinationParent, destinationName, &promoted) == 0,
            (promoted.st_mode & S_IFMT) == S_IFDIR,
            identity(promoted) == expectedSource else {
        throw fail(ESTALE)
      }
      var sourceAfter = stat()
      guard statAt(sourceParent, sourceName, &sourceAfter) != 0 && errno == ENOENT else {
        throw fail(ESTALE)
      }
      try validateParentEdges(handles)
    }
  }

  func syncAffectedParents(
    _ binding: RestoreReceiptsDirectoryTransactionBinding,
    bothParents: Bool
  ) throws {
    try withParents { handles in
      try verifyHeldLock(handles)
      guard handles.canonicalIdentity == expectedCanonicalParent,
            handles.stagingIdentity == expectedStagingParent else {
        throw fail(ESTALE)
      }
      guard fsync(handles.canonical) == 0 else { throw fail(errno) }
      guard fsync(handles.staging) == 0 else { throw fail(errno) }
      try validateParentEdges(handles)
    }
  }
}

@main
@objc class AppDelegate: FlutterAppDelegate {
  private final class HeldProfileReceiptsLock {
    let profileId: String
    let fileDescriptor: Int32
    var lifecycle: RestoreHeldProfileTransactionLockLifecycle.State

    init(profileId: String, fileDescriptor: Int32, lifecycle: RestoreHeldProfileTransactionLockLifecycle.State) {
      self.profileId = profileId
      self.fileDescriptor = fileDescriptor
      self.lifecycle = lifecycle
    }
  }

  private var heldProfileReceiptsLocks: [String: HeldProfileReceiptsLock] = [:]
  private let heldProfileReceiptsLocksGuard = NSLock()

  private func validateProfileTransactionIdentifiers(
    profileId: String,
    transactionId: String
  ) throws {
    let profilePattern = "^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$"
    let transactionPattern = "^[A-Za-z0-9_-]{1,120}$"
    guard profileId.range(of: profilePattern, options: .regularExpression) != nil else {
      throw NSError(domain: "RestoreFilesystem", code: 50, userInfo: [
        NSLocalizedDescriptionKey: "Invalid canonical profile identifier"
      ])
    }
    guard transactionId.range(of: transactionPattern, options: .regularExpression) != nil else {
      throw NSError(domain: "RestoreFilesystem", code: 51, userInfo: [
        NSLocalizedDescriptionKey: "Invalid generated transaction identifier"
      ])
    }
  }

  private func retainFailedProfileLockCleanup(
    profileId: String,
    transactionId: String,
    fileDescriptor: Int32,
    lockWasAcquired: Bool,
    originalError: Error
  ) throws -> Never {
    let state = RestoreHeldProfileTransactionLockLifecycle.cleanupFailedAcquisition(
      lockWasAcquired: lockWasAcquired,
      unlock: {
        guard flock(fileDescriptor, LOCK_UN) == 0 else {
          let code = errno
          throw POSIXError(POSIXErrorCode(rawValue: code) ?? .EIO)
        }
      },
      close: {
        guard Darwin.close(fileDescriptor) == 0 else {
          let code = errno
          throw POSIXError(POSIXErrorCode(rawValue: code) ?? .EIO)
        }
      }
    )
    if !state.descriptorClosed {
      heldProfileReceiptsLocks[transactionId] = HeldProfileReceiptsLock(
        profileId: profileId,
        fileDescriptor: fileDescriptor,
        lifecycle: state
      )
    }
    throw originalError
  }

  private func acquireProfileReceiptsTransactionLock(
    profileId: String,
    transactionId: String
  ) throws -> Bool {
    try validateProfileTransactionIdentifiers(
      profileId: profileId,
      transactionId: transactionId
    )

    heldProfileReceiptsLocksGuard.lock()
    defer { heldProfileReceiptsLocksGuard.unlock() }
    guard heldProfileReceiptsLocks[transactionId] == nil else {
      throw NSError(domain: "RestoreFilesystem", code: 52, userInfo: [
        NSLocalizedDescriptionKey: "Transaction lock is already held in this process"
      ])
    }

    let directory = try restoreStagingDirectory()
    let lockURL = directory.appendingPathComponent(
      "profile_" + profileId + ".transaction.lock",
      isDirectory: false
    )
    let fd = open(
      lockURL.path,
      O_CREAT | O_RDWR | O_NOFOLLOW,
      mode_t(S_IRUSR | S_IWUSR)
    )
    guard fd >= 0 else {
      throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
    }

    var openedLockInfo = stat()
    guard fstat(fd, &openedLockInfo) == 0 else {
      let error = POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
      try retainFailedProfileLockCleanup(
        profileId: profileId, transactionId: transactionId,
        fileDescriptor: fd, lockWasAcquired: false, originalError: error
      )
    }
    guard (openedLockInfo.st_mode & S_IFMT) == S_IFREG else {
      try retainFailedProfileLockCleanup(
        profileId: profileId, transactionId: transactionId,
        fileDescriptor: fd, lockWasAcquired: false, originalError: POSIXError(.EINVAL)
      )
    }
    var currentLockPathInfo = stat()
    guard lstat(lockURL.path, &currentLockPathInfo) == 0,
          (currentLockPathInfo.st_mode & S_IFMT) == S_IFREG,
          currentLockPathInfo.st_dev == openedLockInfo.st_dev,
          currentLockPathInfo.st_ino == openedLockInfo.st_ino else {
      let error = NSError(domain: "RestoreFilesystem", code: 58, userInfo: [
        NSLocalizedDescriptionKey: "Profile transaction lock path changed identity"
      ])
      try retainFailedProfileLockCleanup(
        profileId: profileId, transactionId: transactionId,
        fileDescriptor: fd, lockWasAcquired: false, originalError: error
      )
    }

    guard flock(fd, LOCK_EX | LOCK_NB) == 0 else {
      let error = POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
      try retainFailedProfileLockCleanup(
        profileId: profileId, transactionId: transactionId,
        fileDescriptor: fd, lockWasAcquired: false, originalError: error
      )
    }
    var lockedPathInfo = stat()
    guard lstat(lockURL.path, &lockedPathInfo) == 0,
          (lockedPathInfo.st_mode & S_IFMT) == S_IFREG,
          lockedPathInfo.st_dev == openedLockInfo.st_dev,
          lockedPathInfo.st_ino == openedLockInfo.st_ino else {
      let error = NSError(domain: "RestoreFilesystem", code: 59, userInfo: [
        NSLocalizedDescriptionKey: "Profile transaction lock path changed while acquiring lock"
      ])
      try retainFailedProfileLockCleanup(
        profileId: profileId, transactionId: transactionId,
        fileDescriptor: fd, lockWasAcquired: true, originalError: error
      )
    }

    do {
      try syncDirectory(directory)
      heldProfileReceiptsLocks[transactionId] = HeldProfileReceiptsLock(
        profileId: profileId,
        fileDescriptor: fd,
        lifecycle: .init(lockHeld: true, closeAttempted: false, descriptorClosed: false)
      )
      return true
    } catch {
      try retainFailedProfileLockCleanup(
        profileId: profileId, transactionId: transactionId,
        fileDescriptor: fd, lockWasAcquired: true, originalError: error
      )
    }
  }

  private func releaseProfileReceiptsTransactionLock(
    profileId: String,
    transactionId: String
  ) throws -> Bool {
    try validateProfileTransactionIdentifiers(
      profileId: profileId,
      transactionId: transactionId
    )

    heldProfileReceiptsLocksGuard.lock()
    defer { heldProfileReceiptsLocksGuard.unlock() }
    guard let held = heldProfileReceiptsLocks[transactionId],
          held.profileId == profileId else {
      throw NSError(domain: "RestoreFilesystem", code: 53, userInfo: [
        NSLocalizedDescriptionKey: "Matching profile transaction lock is not held"
      ])
    }

    try RestoreHeldProfileTransactionLockLifecycle.release(
      state: &held.lifecycle,
      unlock: {
        guard flock(held.fileDescriptor, LOCK_UN) == 0 else {
          let errorCode = errno
          throw POSIXError(POSIXErrorCode(rawValue: errorCode) ?? .EIO)
        }
      },
      close: {
        guard Darwin.close(held.fileDescriptor) == 0 else {
          let errorCode = errno
          throw POSIXError(POSIXErrorCode(rawValue: errorCode) ?? .EIO)
        }
      },
      removeOwnership: {
        heldProfileReceiptsLocks.removeValue(forKey: transactionId)
      }
    )
    return true
  }

  private func validateReceiptsTransactionJournalTransitions(
    profileId: String,
    intentPrevious: String,
    intentNext: String,
    completeNext: String,
    manualBeforeNext: String,
    manualAfterNext: String
  ) throws {
    let expectedKeys: Set<String> = [
      "v", "profile_id", "marker_path", "marker_sha256", "choice",
      "phase", "completed_operations", "in_flight_operation", "last_error_code"
    ]
    func decode(_ snapshot: String) throws -> [String: Any] {
      guard let data = snapshot.data(using: .utf8),
            let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
            Set(object.keys) == expectedKeys,
            object.count == 9,
            object["v"] as? Int == 1,
            object["profile_id"] as? String == profileId,
            let markerPath = object["marker_path"] as? String,
            markerPath.hasPrefix("/"),
            let markerDigest = object["marker_sha256"] as? String,
            markerDigest.range(of: "^[0-9a-f]{64}$", options: .regularExpression) != nil,
            let choice = object["choice"] as? String, !choice.isEmpty,
            let phase = object["phase"] as? String, !phase.isEmpty,
            let completed = object["completed_operations"] as? [String] else {
        throw NSError(domain: "RestoreFilesystem", code: 64, userInfo: [
          NSLocalizedDescriptionKey: "Transaction journal snapshot schema is invalid"
        ])
      }
      return object
    }
    func isNull(_ value: Any?) -> Bool {
      value == nil || value is NSNull
    }
    func validError(_ value: Any?) -> Bool {
      guard let string = value as? String else { return false }
      return string.range(of: "^[A-Z0-9_]{1,64}$", options: .regularExpression) != nil
    }

    let previous = try decode(intentPrevious)
    let intent = try decode(intentNext)
    let complete = try decode(completeNext)
    let manualBefore = try decode(manualBeforeNext)
    let manualAfter = try decode(manualAfterNext)
    let sharedKeys = ["profile_id", "marker_path", "marker_sha256", "choice"]
    for candidate in [intent, complete, manualBefore, manualAfter] {
      for key in sharedKeys {
        guard let left = previous[key] as? String,
              let right = candidate[key] as? String,
              left == right else {
          throw NSError(domain: "RestoreFilesystem", code: 65, userInfo: [
            NSLocalizedDescriptionKey: "Transaction journal identity changed"
          ])
        }
      }
    }

    let preserved = ["preserveLiveDatabase", "preserveLiveReceipts"]
    guard previous["phase"] as? String == "liveReceiptsPreserved",
          previous["completed_operations"] as? [String] == preserved,
          isNull(previous["in_flight_operation"]),
          isNull(previous["last_error_code"]) else {
      throw NSError(domain: "RestoreFilesystem", code: 66, userInfo: [
        NSLocalizedDescriptionKey: "Journal is not at the live-preservation boundary"
      ])
    }
    guard intent["phase"] as? String == "liveReceiptsPreserved",
          intent["completed_operations"] as? [String] == preserved,
          intent["in_flight_operation"] as? String == "installSelectedReceipts",
          isNull(intent["last_error_code"]) else {
      throw NSError(domain: "RestoreFilesystem", code: 67, userInfo: [
        NSLocalizedDescriptionKey: "Selected-receipts write-ahead intent is invalid"
      ])
    }
    guard complete["phase"] as? String == "selectedReceiptsInstalled",
          complete["completed_operations"] as? [String] ==
            preserved + ["installSelectedReceipts"],
          isNull(complete["in_flight_operation"]),
          isNull(complete["last_error_code"]) else {
      throw NSError(domain: "RestoreFilesystem", code: 68, userInfo: [
        NSLocalizedDescriptionKey: "Selected-receipts completion snapshot is invalid"
      ])
    }
    guard manualBefore["phase"] as? String == "manualRecoveryRequired",
          manualBefore["completed_operations"] as? [String] == preserved,
          isNull(manualBefore["in_flight_operation"]),
          validError(manualBefore["last_error_code"]) else {
      throw NSError(domain: "RestoreFilesystem", code: 69, userInfo: [
        NSLocalizedDescriptionKey: "Pre-intent manual-recovery snapshot is invalid"
      ])
    }
    guard manualAfter["phase"] as? String == "manualRecoveryRequired",
          manualAfter["completed_operations"] as? [String] == preserved,
          manualAfter["in_flight_operation"] as? String == "installSelectedReceipts",
          validError(manualAfter["last_error_code"]) else {
      throw NSError(domain: "RestoreFilesystem", code: 70, userInfo: [
        NSLocalizedDescriptionKey: "Post-intent manual-recovery snapshot is invalid"
      ])
    }
  }

  /**
   * Private synchronous C/O/S transaction entry point. It deliberately is
   * not registered on Flutter MethodChannel. The held profile lock remains
   * owned by AppDelegate; callers may release it only after inspecting the
   * returned lockDisposition.
   */
  private func runReceiptsDirectoryTransactionWithHeldLock(
    profileId: String,
    transactionId: String,
    journalFileName: String,
    originalName: String,
    selectedName: String,
    intentPrevious: String,
    intentNext: String,
    completePrevious: String,
    completeNext: String,
    manualBeforePrevious: String,
    manualBeforeNext: String,
    manualAfterPrevious: String,
    manualAfterNext: String
  ) throws -> [String: Any] {
    try validateProfileTransactionIdentifiers(
      profileId: profileId, transactionId: transactionId
    )
    try validateReceiptsTransactionJournalTransitions(
      profileId: profileId,
      intentPrevious: intentPrevious,
      intentNext: intentNext,
      completeNext: completeNext,
      manualBeforeNext: manualBeforeNext,
      manualAfterNext: manualAfterNext
    )
    let binding = RestoreReceiptsDirectoryTransactionBinding(
      profileId: profileId,
      transactionId: transactionId,
      journalFileName: journalFileName,
      originalName: originalName,
      selectedName: selectedName,
      intent: .init(
        phase: .installIntent,
        expectedPreviousSnapshot: intentPrevious,
        nextSnapshot: intentNext
      ),
      complete: .init(
        phase: .installComplete,
        expectedPreviousSnapshot: completePrevious,
        nextSnapshot: completeNext
      ),
      manualBeforeIntent: .init(
        phase: .manualReview,
        expectedPreviousSnapshot: manualBeforePrevious,
        nextSnapshot: manualBeforeNext
      ),
      manualAfterIntent: .init(
        phase: .manualReview,
        expectedPreviousSnapshot: manualAfterPrevious,
        nextSnapshot: manualAfterNext
      )
    )
    guard binding.isValid else {
      throw NSError(domain: "RestoreFilesystem", code: 71, userInfo: [
        NSLocalizedDescriptionKey: "C/O/S transaction binding is invalid"
      ])
    }

    heldProfileReceiptsLocksGuard.lock()
    defer { heldProfileReceiptsLocksGuard.unlock() }
    guard let held = heldProfileReceiptsLocks[transactionId],
          held.profileId == profileId,
          held.lifecycle.lockHeld,
          !held.lifecycle.closeAttempted,
          !held.lifecycle.descriptorClosed else {
      throw NSError(domain: "RestoreFilesystem", code: 72, userInfo: [
        NSLocalizedDescriptionKey: "Exact caller-held profile lock is unavailable"
      ])
    }

    let documents = try FileManager.default.url(
      for: .documentDirectory,
      in: .userDomainMask,
      appropriateFor: nil,
      create: false
    )
    let applicationSupport = try FileManager.default.url(
      for: .applicationSupportDirectory,
      in: .userDomainMask,
      appropriateFor: nil,
      create: true
    )
    _ = try restoreStagingDirectory()
    let operations = DarwinRestoreReceiptsDirectoryOperations(
      documentsRootPath: documents.standardizedFileURL.path,
      applicationSupportRootPath: applicationSupport.standardizedFileURL.path,
      profileId: profileId,
      heldLockDescriptor: held.fileDescriptor,
      journalAppend: { transition in
        let appended = try self.appendDurableJournal(
          journalFileName,
          transition.expectedPreviousSnapshot,
          transition.nextSnapshot + "\n"
        )
        guard appended else {
          throw RestoreReceiptsDirectoryTransactionFailure(code: 5)
        }
      }
    )
    let outcome = RestoreReceiptsDirectoryTransactionCoordinator().run(
      operations, binding
    )
    let status: String
    switch outcome.status {
    case .installed: status = "installed"
    case .rejectedBeforeMutation: status = "rejectedBeforeMutation"
    case .stoppedForManualReview: status = "stoppedForManualReview"
    case .lockUnavailable: status = "lockUnavailable"
    }
    let phase: String
    switch outcome.lastPhase {
    case .notStarted: phase = "notStarted"
    case .installIntent: phase = "installIntent"
    case .installComplete: phase = "installComplete"
    }
    let lockDisposition: String
    switch outcome.lockDisposition {
    case .callerMayRelease: lockDisposition = "callerMayRelease"
    case .callerMustRetain: lockDisposition = "callerMustRetain"
    }
    return [
      "status": status,
      "errorCode": outcome.errorCode,
      "lastPhase": phase,
      "mutationStarted": outcome.mutationStarted,
      "lockDisposition": lockDisposition
    ]
  }

  private func restoreStagingDirectory() throws -> URL {
    let base = try FileManager.default.url(
      for: .applicationSupportDirectory,
      in: .userDomainMask,
      appropriateFor: nil,
      create: true
    )
    let directory = base.appendingPathComponent("RestoreStaging", isDirectory: true)
    if !FileManager.default.fileExists(atPath: directory.path) {
      try FileManager.default.createDirectory(
        at: directory,
        withIntermediateDirectories: false,
        attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication]
      )
    }
    let values = try directory.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
    guard values.isDirectory == true, values.isSymbolicLink != true else {
      throw NSError(domain: "RestoreFilesystem", code: 1, userInfo: [
        NSLocalizedDescriptionKey: "Invalid private restore staging directory"
      ])
    }
    return directory.standardizedFileURL
  }

  private func validChild(_ name: String, suffix: String, in directory: URL) throws -> URL {
    let pattern = "^[A-Za-z0-9_-]{1,120}" + NSRegularExpression.escapedPattern(for: suffix) + "$"
    guard name.range(of: pattern, options: .regularExpression) != nil else {
      throw NSError(domain: "RestoreFilesystem", code: 2, userInfo: [
        NSLocalizedDescriptionKey: "Invalid generated staging filename"
      ])
    }
    return directory.appendingPathComponent(name, isDirectory: false)
  }

  private func syncDirectory(_ directory: URL) throws {
    let fd = open(directory.path, O_RDONLY)
    guard fd >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
    defer { close(fd) }
    guard fsync(fd) == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
  }

  private func entryFacts(_ url: URL) -> (exists: Bool, regular: Bool) {
    var info = stat()
    if lstat(url.path, &info) == 0 {
      return (true, (info.st_mode & S_IFMT) == S_IFREG)
    }
    if errno == ENOENT {
      return (false, false)
    }
    return (true, false)
  }

  private func inspectStagedPromotion(_ sourceName: String, _ destinationName: String) throws -> [String: Bool] {
    let directory = try restoreStagingDirectory()
    let source = try validChild(sourceName, suffix: ".stage", in: directory)
    let destination = try validChild(destinationName, suffix: ".ready", in: directory)
    let sourceFacts = entryFacts(source)
    let destinationFacts = entryFacts(destination)
    return [
      "sourceExists": sourceFacts.exists,
      "sourceRegular": sourceFacts.regular,
      "destinationExists": destinationFacts.exists,
      "destinationRegular": destinationFacts.regular
    ]
  }

  private func promoteStagedFile(_ sourceName: String, _ destinationName: String) throws -> Bool {
    let directory = try restoreStagingDirectory()
    let source = try validChild(sourceName, suffix: ".stage", in: directory)
    let destination = try validChild(destinationName, suffix: ".ready", in: directory)
    try RestoreStagedPromotionCoordinator.promote(
      source: source.path,
      destination: destination.path,
      directory: directory.path,
      operations: DarwinRestoreStagedPromotionOperations()
    )
    return true
  }


  private func validJournalName(_ name: String) -> Bool {
    return name.range(of: "^[A-Za-z0-9_-]{1,120}\\.txn\\.jsonl$", options: .regularExpression) != nil
  }

  private func withJournalLock<T>(_ name: String, _ body: (URL) throws -> T) throws -> T {
    let directory = try restoreStagingDirectory()
    guard validJournalName(name) else {
      throw NSError(domain: "RestoreFilesystem", code: 20, userInfo: [
        NSLocalizedDescriptionKey: "Invalid transaction journal filename"
      ])
    }
    let lockURL = directory.appendingPathComponent("restore-journal.lock")
    let lockFD = open(lockURL.path, O_CREAT | O_RDWR | O_NOFOLLOW, mode_t(S_IRUSR | S_IWUSR))
    guard lockFD >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
    defer { close(lockFD) }

    var openedLockInfo = stat()
    guard fstat(lockFD, &openedLockInfo) == 0 else {
      throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
    }
    guard (openedLockInfo.st_mode & S_IFMT) == S_IFREG else {
      throw NSError(domain: "RestoreFilesystem", code: 24, userInfo: [
        NSLocalizedDescriptionKey: "Transaction journal lock is not a regular file"
      ])
    }
    // Match the opened descriptor to the current path entry, including when
    // O_CREAT created the lock for the first time.
    var currentPathInfo = stat()
    guard lstat(lockURL.path, &currentPathInfo) == 0,
          (currentPathInfo.st_mode & S_IFMT) == S_IFREG,
          currentPathInfo.st_dev == openedLockInfo.st_dev,
          currentPathInfo.st_ino == openedLockInfo.st_ino else {
      throw NSError(domain: "RestoreFilesystem", code: 56, userInfo: [
        NSLocalizedDescriptionKey: "Transaction journal lock path changed identity"
      ])
    }

    guard flock(lockFD, LOCK_EX) == 0 else {
      throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
    }
    defer { _ = flock(lockFD, LOCK_UN) }
    var lockedPathInfo = stat()
    guard lstat(lockURL.path, &lockedPathInfo) == 0,
          (lockedPathInfo.st_mode & S_IFMT) == S_IFREG,
          lockedPathInfo.st_dev == openedLockInfo.st_dev,
          lockedPathInfo.st_ino == openedLockInfo.st_ino else {
      throw NSError(domain: "RestoreFilesystem", code: 57, userInfo: [
        NSLocalizedDescriptionKey: "Transaction journal lock path changed while acquiring lock"
      ])
    }
    let journalURL = directory.appendingPathComponent(name)
    return try body(journalURL)
  }

  private func appendDurablyJournalBytes(_ data: Data, to fd: Int32, in directory: URL) throws {
    try RestoreDurableJournalWriteCoordinator.append(
      data,
      write: { pointer, count in Darwin.write(fd, pointer, count) },
      syncFile: {
        guard fsync(fd) == 0 else {
          throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
      },
      syncParentDirectory: {
        try syncDirectory(directory)
      }
    )
  }

  private func syncStagedFile(_ name: String) throws -> Bool {
    guard name.range(of: "^[A-Za-z0-9_-]{1,120}\\.stage$", options: .regularExpression) != nil else {
      throw NSError(domain: "RestoreFilesystem", code: 31, userInfo: [
        NSLocalizedDescriptionKey: "Invalid staged filename"
      ])
    }
    let directory = try restoreStagingDirectory()
    let url = directory.appendingPathComponent(name, isDirectory: false)
    var info = stat()
    guard lstat(url.path, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG else {
      throw NSError(domain: "RestoreFilesystem", code: 32, userInfo: [
        NSLocalizedDescriptionKey: "Staged file is missing or unsafe"
      ])
    }
    let fd = open(url.path, O_RDONLY | O_NOFOLLOW)
    guard fd >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
    defer { close(fd) }
    var openedInfo = stat()
    guard fstat(fd, &openedInfo) == 0,
          (openedInfo.st_mode & S_IFMT) == S_IFREG,
          openedInfo.st_dev == info.st_dev,
          openedInfo.st_ino == info.st_ino else {
      throw NSError(domain: "RestoreFilesystem", code: 60, userInfo: [
        NSLocalizedDescriptionKey: "Opened staged file changed identity before sync"
      ])
    }
    guard fsync(fd) == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
    try syncDirectory(directory)
    return true
  }

  private func syncReceiptTreeEntry(
    _ url: URL,
    fileCount: inout Int,
    directoryCount: inout Int,
    totalBytes: inout Int64
  ) throws {
    var info = stat()
    guard lstat(url.path, &info) == 0 else {
      throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
    }
    let kind = info.st_mode & S_IFMT
    if kind == S_IFREG {
      fileCount += 1
      totalBytes += Int64(info.st_size)
      guard fileCount <= 10000 && totalBytes <= 2 * 1024 * 1024 * 1024 else {
        throw NSError(domain: "RestoreFilesystem", code: 41, userInfo: [
          NSLocalizedDescriptionKey: "Extracted receipt tree exceeds native sync limits"
        ])
      }
      let fd = open(url.path, O_RDONLY | O_NOFOLLOW)
      guard fd >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
      defer { close(fd) }
      var openedInfo = stat()
      guard fstat(fd, &openedInfo) == 0,
            (openedInfo.st_mode & S_IFMT) == S_IFREG,
            openedInfo.st_dev == info.st_dev,
            openedInfo.st_ino == info.st_ino else {
        throw NSError(domain: "RestoreFilesystem", code: 45, userInfo: [
          NSLocalizedDescriptionKey: "Receipt file changed identity before sync"
        ])
      }
      guard fsync(fd) == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
      return
    }
    if kind == S_IFDIR {
      directoryCount += 1
      let children = try FileManager.default.contentsOfDirectory(
        at: url,
        includingPropertiesForKeys: nil,
        options: []
      )
      for child in children {
        try syncReceiptTreeEntry(
          child,
          fileCount: &fileCount,
          directoryCount: &directoryCount,
          totalBytes: &totalBytes
        )
      }
      let fd = open(url.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW)
      guard fd >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
      defer { close(fd) }
      var openedInfo = stat()
      guard fstat(fd, &openedInfo) == 0,
            (openedInfo.st_mode & S_IFMT) == S_IFDIR,
            openedInfo.st_dev == info.st_dev,
            openedInfo.st_ino == info.st_ino else {
        throw NSError(domain: "RestoreFilesystem", code: 46, userInfo: [
          NSLocalizedDescriptionKey: "Receipt directory changed identity before sync"
        ])
      }
      guard fsync(fd) == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
      return
    }
    throw NSError(domain: "RestoreFilesystem", code: 42, userInfo: [
      NSLocalizedDescriptionKey: "Extracted receipt tree contains a symlink or special entry"
    ])
  }

  private func syncExtractedReceiptTree(_ name: String) throws -> [String: Any] {
    guard name.range(
      of: "^[A-Za-z0-9_-]{1,80}_receipts_extracted$",
      options: .regularExpression
    ) != nil else {
      throw NSError(domain: "RestoreFilesystem", code: 40, userInfo: [
        NSLocalizedDescriptionKey: "Invalid extracted receipt directory name"
      ])
    }
    let staging = try restoreStagingDirectory()
    let tree = staging.appendingPathComponent(name, isDirectory: true)
    var rootInfo = stat()
    guard lstat(tree.path, &rootInfo) == 0,
          (rootInfo.st_mode & S_IFMT) == S_IFDIR else {
      throw NSError(domain: "RestoreFilesystem", code: 43, userInfo: [
        NSLocalizedDescriptionKey: "Extracted receipt root is not a real directory"
      ])
    }
    var fileCount = 0
    var directoryCount = 0
    var totalBytes: Int64 = 0
    try syncReceiptTreeEntry(
      tree,
      fileCount: &fileCount,
      directoryCount: &directoryCount,
      totalBytes: &totalBytes
    )
    try syncDirectory(staging)
    return [
      "fileCount": fileCount,
      "directoryCount": directoryCount,
      "totalBytes": totalBytes
    ]
  }

  private func createDurableJournal(_ name: String, _ contents: String) throws -> Bool {
    return try withJournalLock(name) { url in
      guard contents.hasSuffix("\n"),
            let data = contents.data(using: .utf8),
            !data.isEmpty, data.count <= 16 * 1024 else {
        throw NSError(domain: "RestoreFilesystem", code: 21, userInfo: [
          NSLocalizedDescriptionKey: "Invalid initial transaction journal snapshot"
        ])
      }
      let fd = open(url.path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW, mode_t(S_IRUSR | S_IWUSR))
      guard fd >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
      defer { close(fd) }
      try appendDurablyJournalBytes(data, to: fd, in: try restoreStagingDirectory())
      return true
    }
  }

  private func appendDurableJournal(_ name: String, _ expectedPreviousSnapshot: String, _ contents: String) throws -> Bool {
    return try withJournalLock(name) { url in
      var info = stat()
      guard lstat(url.path, &info) == 0,
            (info.st_mode & S_IFMT) == S_IFREG,
            contents.hasSuffix("\n"),
            let data = contents.data(using: .utf8),
            !data.isEmpty, data.count <= 16 * 1024 else {
        throw NSError(domain: "RestoreFilesystem", code: 22, userInfo: [
          NSLocalizedDescriptionKey: "Transaction journal is missing, unsafe, or snapshot invalid"
        ])
      }
      let readFD = open(url.path, O_RDONLY | O_NOFOLLOW)
      guard readFD >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
      defer { close(readFD) }
      var openedReadInfo = stat()
      guard fstat(readFD, &openedReadInfo) == 0,
            (openedReadInfo.st_mode & S_IFMT) == S_IFREG,
            openedReadInfo.st_dev == info.st_dev,
            openedReadInfo.st_ino == info.st_ino else {
        throw NSError(domain: "RestoreFilesystem", code: 33, userInfo: [
          NSLocalizedDescriptionKey: "Opened transaction journal changed identity before read"
        ])
      }
      var existing = Data()
      var readBuffer = [UInt8](repeating: 0, count: 64 * 1024)
      while true {
        let count = readBuffer.withUnsafeMutableBytes { rawBuffer in
          Darwin.read(readFD, rawBuffer.baseAddress, rawBuffer.count)
        }
        if count < 0 {
          if errno == EINTR { continue }
          throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
        if count == 0 { break }
        readBuffer.withUnsafeBufferPointer { bufferPointer in
          if let base = bufferPointer.baseAddress { existing.append(base, count: count) }
        }
        if existing.count > 1024 * 1024 {
          throw NSError(domain: "RestoreFilesystem", code: 28, userInfo: [
            NSLocalizedDescriptionKey: "Transaction journal exceeds 1 MiB"
          ])
        }
      }
      guard let existingText = String(data: existing, encoding: .utf8),
            existingText.hasSuffix("\n"),
            String(existingText.dropLast().split(separator: "\n").last ?? "") == expectedPreviousSnapshot else {
        throw NSError(domain: "RestoreFilesystem", code: 29, userInfo: [
          NSLocalizedDescriptionKey: "Transaction journal changed before append"
        ])
      }
      let fd = open(url.path, O_WRONLY | O_APPEND | O_NOFOLLOW)
      guard fd >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
      defer { close(fd) }
      var openedInfo = stat()
      guard fstat(fd, &openedInfo) == 0,
            (openedInfo.st_mode & S_IFMT) == S_IFREG,
            openedInfo.st_dev == info.st_dev,
            openedInfo.st_ino == info.st_ino else {
        throw NSError(domain: "RestoreFilesystem", code: 30, userInfo: [
          NSLocalizedDescriptionKey: "Opened transaction journal changed identity"
        ])
      }
      try appendDurablyJournalBytes(data, to: fd, in: try restoreStagingDirectory())
      return true
    }
  }

  private func readDurableJournal(_ name: String) throws -> FlutterStandardTypedData {
    return try withJournalLock(name) { url in
      var info = stat()
      guard lstat(url.path, &info) == 0,
            (info.st_mode & S_IFMT) == S_IFREG,
            info.st_size <= 1024 * 1024 else {
        throw NSError(domain: "RestoreFilesystem", code: 23, userInfo: [
          NSLocalizedDescriptionKey: "Transaction journal is missing, unsafe, or exceeds 1 MiB"
        ])
      }
      let fd = open(url.path, O_RDONLY | O_NOFOLLOW)
      guard fd >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
      defer { close(fd) }
      var openedInfo = stat()
      guard fstat(fd, &openedInfo) == 0,
            (openedInfo.st_mode & S_IFMT) == S_IFREG,
            openedInfo.st_dev == info.st_dev,
            openedInfo.st_ino == info.st_ino else {
        throw NSError(domain: "RestoreFilesystem", code: 34, userInfo: [
          NSLocalizedDescriptionKey: "Opened transaction journal changed identity before read"
        ])
      }
      var data = Data()
      var buffer = [UInt8](repeating: 0, count: 64 * 1024)
      while true {
        let count = buffer.withUnsafeMutableBytes { rawBuffer in
          Darwin.read(fd, rawBuffer.baseAddress, rawBuffer.count)
        }
        if count < 0 {
          if errno == EINTR { continue }
          throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
        if count == 0 { break }
        buffer.withUnsafeBufferPointer { bufferPointer in
          if let base = bufferPointer.baseAddress { data.append(base, count: count) }
        }
        if data.count > 1024 * 1024 {
          throw NSError(domain: "RestoreFilesystem", code: 24, userInfo: [
            NSLocalizedDescriptionKey: "Transaction journal exceeds 1 MiB"
          ])
        }
      }
      return FlutterStandardTypedData(bytes: data)
    }
  }

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    UNUserNotificationCenter.current().delegate = self
    GeneratedPluginRegistrant.register(with: self)

    if let controller = window?.rootViewController as? FlutterViewController {
      let channel = FlutterMethodChannel(
        name: "com.hirenmodi1008/money_manager/restore_fs",
        binaryMessenger: controller.binaryMessenger
      )
      channel.setMethodCallHandler { [weak self] call, result in
        guard let self = self else {
          result(FlutterError(code: "RESTORE_FS_UNAVAILABLE", message: "Native handler unavailable", details: nil))
          return
        }
        do {
          switch call.method {
          case "getRestoreStagingDirectory":
            result(try self.restoreStagingDirectory().path)
          case "acquireProfileReceiptsTransactionLock":
            guard let args = call.arguments as? [String: Any],
                  let profileId = args["profileId"] as? String,
                  let transactionId = args["transactionId"] as? String else {
              throw NSError(domain: "RestoreFilesystem", code: 54, userInfo: [
                NSLocalizedDescriptionKey: "Missing profile transaction lock arguments"
              ])
            }
            result(try self.acquireProfileReceiptsTransactionLock(
              profileId: profileId,
              transactionId: transactionId
            ))
          case "releaseProfileReceiptsTransactionLock":
            guard let args = call.arguments as? [String: Any],
                  let profileId = args["profileId"] as? String,
                  let transactionId = args["transactionId"] as? String else {
              throw NSError(domain: "RestoreFilesystem", code: 55, userInfo: [
                NSLocalizedDescriptionKey: "Missing profile transaction lock arguments"
              ])
            }
            result(try self.releaseProfileReceiptsTransactionLock(
              profileId: profileId,
              transactionId: transactionId
            ))
          case "createDurableTransactionJournal":
            guard let args = call.arguments as? [String: Any],
                  let name = args["name"] as? String,
                  let contents = args["contents"] as? String else {
              throw NSError(domain: "RestoreFilesystem", code: 25, userInfo: [
                NSLocalizedDescriptionKey: "Missing journal arguments"
              ])
            }
            result(try self.createDurableJournal(name, contents))
          case "appendDurableTransactionJournal":
            guard let args = call.arguments as? [String: Any],
                  let name = args["name"] as? String,
                  let previous = args["expectedPreviousSnapshot"] as? String,
                  let contents = args["contents"] as? String else {
              throw NSError(domain: "RestoreFilesystem", code: 26, userInfo: [
                NSLocalizedDescriptionKey: "Missing journal arguments"
              ])
            }
            result(try self.appendDurableJournal(name, previous, contents))
          case "readDurableTransactionJournal":
            guard let args = call.arguments as? [String: Any],
                  let name = args["name"] as? String else {
              throw NSError(domain: "RestoreFilesystem", code: 27, userInfo: [
                NSLocalizedDescriptionKey: "Missing journal name"
              ])
            }
            result(try self.readDurableJournal(name))
          case "syncStagedFile":
            guard let args = call.arguments as? [String: Any],
                  let name = args["name"] as? String else {
              throw NSError(domain: "RestoreFilesystem", code: 33, userInfo: [
                NSLocalizedDescriptionKey: "Missing staged filename"
              ])
            }
            result(try self.syncStagedFile(name))
          case "syncExtractedReceiptTree":
            guard let args = call.arguments as? [String: Any],
                  let name = args["name"] as? String else {
              throw NSError(domain: "RestoreFilesystem", code: 44, userInfo: [
                NSLocalizedDescriptionKey: "Missing extracted receipt directory name"
              ])
            }
            result(try self.syncExtractedReceiptTree(name))
          case "inspectStagedPromotion":
            guard let args = call.arguments as? [String: Any],
                  let source = args["sourceName"] as? String,
                  let destination = args["destinationName"] as? String else {
              throw NSError(domain: "RestoreFilesystem", code: 6, userInfo: [
                NSLocalizedDescriptionKey: "Missing staging filename arguments"
              ])
            }
            result(try self.inspectStagedPromotion(source, destination))
          case "promoteStagedFileNoReplace":
            guard let args = call.arguments as? [String: Any],
                  let source = args["sourceName"] as? String,
                  let destination = args["destinationName"] as? String else {
              throw NSError(domain: "RestoreFilesystem", code: 5, userInfo: [
                NSLocalizedDescriptionKey: "Missing staging filename arguments"
              ])
            }
            result(try self.promoteStagedFile(source, destination))
          case "getRestoreFilesystemCapabilities":
            result([
              "platform": "ios",
              "platformVersion": UIDevice.current.systemVersion,
              "nativeBridgeAvailable": true,
              "atomicNoReplaceRename": true,
              "durableFileSync": true,
              "durableDirectorySync": true,
              "nativeExclusiveLock": true
            ])
          default:
            result(FlutterMethodNotImplemented)
          }
        } catch {
          result(FlutterError(code: "RESTORE_FS_OPERATION_FAILED", message: error.localizedDescription, details: nil))
        }
      }
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
}
