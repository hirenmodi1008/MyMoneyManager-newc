/// Centralized Dart-side validation for generated restore artifact names.
///
/// This validates untrusted names before they are sent to platform adapters or
/// joined to a known directory. It is not a filesystem sandbox and does not
/// replace native no-follow, descriptor-relative, or atomic operations.
class RestoreGeneratedNameValidator {
  const RestoreGeneratedNameValidator._();

  static final RegExp _safeStem = RegExp(r'^[A-Za-z0-9_-]+$');

  static bool _matches(
    String value, {
    required String suffix,
    required int maximumStemLength,
  }) {
    if (maximumStemLength < 1) return false;
    if (!value.endsWith(suffix)) return false;
    final stem = value.substring(0, value.length - suffix.length);
    return stem.isNotEmpty &&
        stem.length <= maximumStemLength &&
        _safeStem.hasMatch(stem);
  }

  static bool isStageFileName(
    String value, {
    int maximumStemLength = 128,
  }) =>
      _matches(
        value,
        suffix: '.stage',
        maximumStemLength: maximumStemLength,
      );

  static bool isReadyFileName(
    String value, {
    int maximumStemLength = 128,
  }) =>
      _matches(
        value,
        suffix: '.ready',
        maximumStemLength: maximumStemLength,
      );

  static bool isTransactionJournalFileName(
    String value, {
    int maximumStemLength = 128,
  }) =>
      _matches(
        value,
        suffix: '.txn.jsonl',
        maximumStemLength: maximumStemLength,
      );

  static bool isExtractedReceiptsDirectoryName(
    String value, {
    int maximumStemLength = 80,
  }) =>
      _matches(
        value,
        suffix: '_receipts_extracted',
        maximumStemLength: maximumStemLength,
      );
}
