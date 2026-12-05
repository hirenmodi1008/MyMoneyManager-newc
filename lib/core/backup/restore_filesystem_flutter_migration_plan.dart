/// Auditable Flutter-first migration inventory for restore filesystem calls.
///
/// This is descriptive policy, not an execution adapter. A capability is
/// considered migrated only when Dart can provide the same safety guarantees
/// and the replacement has been verified on supported Android and iOS
/// runtimes. The existing platform implementations remain in place until
/// each replacement is proven equivalent.
enum RestoreFilesystemMigrationDisposition {
  flutterImplemented,
  nativeRequiredUntilEquivalentFlutterApiExists,
  retired,
}

class RestoreFilesystemMigrationItem {
  const RestoreFilesystemMigrationItem({
    required this.operation,
    required this.disposition,
    required this.reason,
  });

  final String operation;
  final RestoreFilesystemMigrationDisposition disposition;
  final String reason;
}

class RestoreFilesystemFlutterMigrationPlan {
  const RestoreFilesystemFlutterMigrationPlan._();

  static const items = <RestoreFilesystemMigrationItem>[
    RestoreFilesystemMigrationItem(
      operation: 'copyAndHashVerifiedStagedFile',
      disposition: RestoreFilesystemMigrationDisposition.flutterImplemented,
      reason:
          'Dart hashes the exact source stream copied into an exclusive staging file. Only the adapter can issue the immutable receipt, and consumers must revalidate it while obtaining the same open handle used for the hash. This prevents callers from manufacturing receipts for arbitrary paths or caller-selected digests. Dart path-check/open races and lack of portable O_NOFOLLOW remain.',
    ),
    RestoreFilesystemMigrationItem(
      operation: 'validateGeneratedRestoreArtifactName',
      disposition: RestoreFilesystemMigrationDisposition.flutterImplemented,
      reason:
          'Centralized Dart validation rejects unsafe generated staging, ready, journal, and extraction-directory names before filesystem calls.',
    ),
    RestoreFilesystemMigrationItem(
      operation: 'getRestoreStagingDirectory',
      disposition: RestoreFilesystemMigrationDisposition
          .nativeRequiredUntilEquivalentFlutterApiExists,
      reason:
          'The private app staging root must be selected and validated by the platform.',
    ),
    RestoreFilesystemMigrationItem(
      operation: 'inspectStagedPromotion',
      disposition: RestoreFilesystemMigrationDisposition
          .nativeRequiredUntilEquivalentFlutterApiExists,
      reason:
          'No portable Dart API currently supplies the required no-follow filesystem-entry inspection.',
    ),
    RestoreFilesystemMigrationItem(
      operation: 'promoteStagedFileNoReplace',
      disposition: RestoreFilesystemMigrationDisposition
          .nativeRequiredUntilEquivalentFlutterApiExists,
      reason:
          'A verified atomic no-replace operation is required; ordinary rename semantics are not a substitute.',
    ),
    RestoreFilesystemMigrationItem(
      operation: 'syncStagedFile',
      disposition: RestoreFilesystemMigrationDisposition
          .nativeRequiredUntilEquivalentFlutterApiExists,
      reason:
          'File and parent-directory durability guarantees must both be preserved.',
    ),
    RestoreFilesystemMigrationItem(
      operation: 'syncExtractedReceiptTree',
      disposition: RestoreFilesystemMigrationDisposition
          .nativeRequiredUntilEquivalentFlutterApiExists,
      reason:
          'Safe no-follow traversal and durable sync of every file and directory are required.',
    ),
    RestoreFilesystemMigrationItem(
      operation: 'getRestoreFilesystemCapabilities',
      disposition: RestoreFilesystemMigrationDisposition
          .nativeRequiredUntilEquivalentFlutterApiExists,
      reason:
          'Capabilities must describe verified platform guarantees, not assumptions based on Dart APIs.',
    ),
    RestoreFilesystemMigrationItem(
      operation: 'acquireProfileReceiptsTransactionLock',
      disposition: RestoreFilesystemMigrationDisposition
          .nativeRequiredUntilEquivalentFlutterApiExists,
      reason:
          'A cross-process lock must remain held across the complete transaction.',
    ),
    RestoreFilesystemMigrationItem(
      operation: 'releaseProfileReceiptsTransactionLock',
      disposition: RestoreFilesystemMigrationDisposition
          .nativeRequiredUntilEquivalentFlutterApiExists,
      reason:
          'The matching OS lock handle must be released safely and exactly once.',
    ),
    RestoreFilesystemMigrationItem(
      operation: 'createDurableTransactionJournal',
      disposition: RestoreFilesystemMigrationDisposition
          .nativeRequiredUntilEquivalentFlutterApiExists,
      reason:
          'Exclusive creation, file sync, and parent-directory sync are required.',
    ),
    RestoreFilesystemMigrationItem(
      operation: 'appendDurableTransactionJournal',
      disposition: RestoreFilesystemMigrationDisposition
          .nativeRequiredUntilEquivalentFlutterApiExists,
      reason:
          'Cross-process serialization, append-only behavior, and durable sync are required.',
    ),
    RestoreFilesystemMigrationItem(
      operation: 'readDurableTransactionJournal',
      disposition: RestoreFilesystemMigrationDisposition
          .nativeRequiredUntilEquivalentFlutterApiExists,
      reason:
          'No-follow bounded reads and serialization with writers must be retained.',
    ),
    RestoreFilesystemMigrationItem(
      operation: 'inspectAndroidDocumentsDirectoryParity',
      disposition: RestoreFilesystemMigrationDisposition.retired,
      reason:
          'The Flutter parity probe no longer invokes this platform operation.',
    ),
  ];

  static List<RestoreFilesystemMigrationItem> get pendingNativeOperations =>
      List.unmodifiable(items.where(
        (item) =>
            item.disposition ==
            RestoreFilesystemMigrationDisposition
                .nativeRequiredUntilEquivalentFlutterApiExists,
      ));

  static List<RestoreFilesystemMigrationItem>
      get flutterImplementedOperations => List.unmodifiable(items.where(
            (item) =>
                item.disposition ==
                RestoreFilesystemMigrationDisposition.flutterImplemented,
          ));

  static List<RestoreFilesystemMigrationItem> get retiredOperations =>
      List.unmodifiable(items.where(
        (item) =>
            item.disposition == RestoreFilesystemMigrationDisposition.retired,
      ));

  /// A migration inventory can never authorize a filesystem transaction.
  static const bool mayExecuteReceiptsDirectoryTransaction = false;
}
