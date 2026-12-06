import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';

import '../data/trackwallet_pdf_review_store.dart';
import '../data/trackwallet_pdf_text_extractor.dart';
import '../data/trackwallet_pdf_candidate_analyzer.dart';

class TrackWalletPdfPreviewScreen extends StatefulWidget {
  const TrackWalletPdfPreviewScreen({super.key});
  @override
  State<TrackWalletPdfPreviewScreen> createState() =>
      _TrackWalletPdfPreviewScreenState();
}

class _TrackWalletPdfPreviewScreenState
    extends State<TrackWalletPdfPreviewScreen> {
  TrackWalletPdfTextResult? _result;
  String? _fileName;
  String? _error;
  TrackWalletPdfCandidateReport? _candidateReport;
  final Set<int> _reviewedLineNumbers = <int>{};
  final Set<int> _excludedLineNumbers = <int>{};
  final TrackWalletPdfReviewStore _reviewStore = TrackWalletPdfReviewStore();
  String? _reviewFingerprint;
  bool _savingReview = false;
  bool _loading = false;

  Future<void> _selectPdf() async {
    setState(() {
      _loading = true;
      _error = null;
      _result = null;
      _fileName = null;
      _candidateReport = null;
      _reviewedLineNumbers.clear();
      _excludedLineNumbers.clear();
    });
    try {
      final selection = await FilePicker.platform.pickFiles(
        dialogTitle: 'Select TrackWallet PDF report',
        type: FileType.custom,
        allowedExtensions: const ['pdf'],
        allowMultiple: false,
        withData: false,
      );
      if (selection == null || selection.files.isEmpty) {
        if (mounted) setState(() => _loading = false);
        return;
      }
      final file = selection.files.single;
      final path = file.path;
      if (path == null || path.isEmpty) {
        throw StateError(
            'The selected PDF path is unavailable on this device.');
      }
      final selectedFile = File(path);
      final fileSize = await selectedFile.length();
      if (fileSize <= 0 ||
          fileSize > TrackWalletPdfTextExtractor.maxFileBytes) {
        throw const FormatException('PDF must be between 1 byte and 20 MB.');
      }
      final pdfBytes = await selectedFile.readAsBytes();
      if (pdfBytes.length != fileSize ||
          pdfBytes.length > TrackWalletPdfTextExtractor.maxFileBytes) {
        throw const FormatException(
            'PDF changed while being read or exceeds the 20 MB limit.');
      }
      final fingerprint = await _reviewStore.fingerprint(pdfBytes);
      final savedReview = await _reviewStore.load(fingerprint);
      final result =
          await const TrackWalletPdfTextExtractor().extractPath(path);
      final candidateReport =
          const TrackWalletPdfCandidateAnalyzer().analyze(result.text);
      if (!mounted) return;
      setState(() {
        _result = result;
        _fileName = file.name;
        _candidateReport = candidateReport;
        _reviewFingerprint = fingerprint;
        _reviewedLineNumbers
          ..clear()
          ..addAll(savedReview.reviewed);
        _excludedLineNumbers
          ..clear()
          ..addAll(savedReview.excluded);
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'PDF text extraction failed: $error';
      });
    }
  }

  Future<void> _copyText() async {
    final text = _result?.text;
    if (text == null) return;
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Extracted text copied.')),
    );
  }

  Future<void> _persistReviewDecision(int lineNumber,
      {required bool exclude}) async {
    final fingerprint = _reviewFingerprint;
    if (fingerprint == null || _savingReview) return;
    final reviewed = Set<int>.from(_reviewedLineNumbers);
    final excluded = Set<int>.from(_excludedLineNumbers);
    final target = exclude ? excluded : reviewed;
    final opposite = exclude ? reviewed : excluded;
    opposite.remove(lineNumber);
    if (!target.add(lineNumber)) target.remove(lineNumber);

    setState(() => _savingReview = true);
    try {
      await _reviewStore.save(
        fingerprint,
        reviewed: reviewed,
        excluded: excluded,
      );
      if (!mounted) return;
      setState(() {
        _reviewedLineNumbers
          ..clear()
          ..addAll(reviewed);
        _excludedLineNumbers
          ..clear()
          ..addAll(excluded);
        _savingReview = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _savingReview = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save review status: $error')),
      );
    }
  }

  Future<void> _showReviewHistory(BuildContext context) async {
    await showDialog<void>(
      context: context,
      builder: (_) => TrackWalletPdfReviewHistoryDialog(
        store: _reviewStore,
        onDeleted: (fingerprint) {
          if (_reviewFingerprint == fingerprint && mounted) {
            setState(() {
              _reviewedLineNumbers.clear();
              _excludedLineNumbers.clear();
            });
          }
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    return Scaffold(
      appBar: AppBar(
        title: const Text('TrackWallet PDF preview'),
        actions: [
          IconButton(
            tooltip: 'PDF review history',
            icon: const Icon(Icons.history),
            onPressed: () => _showReviewHistory(context),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
              'Choose a PDF report to extract selectable text locally on this device. The PDF is not uploaded.'),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _loading ? null : _selectPdf,
            icon: const Icon(Icons.picture_as_pdf),
            label: Text(_loading ? 'Reading PDF…' : 'Select PDF report'),
          ),
          if (_loading) ...[
            const SizedBox(height: 16),
            const LinearProgressIndicator(),
          ],
          if (_error != null) ...[
            const SizedBox(height: 16),
            Text(_error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ],
          if (result != null) ...[
            if (_candidateReport != null) ...[
              const SizedBox(height: 16),
              Text('Possible transaction lines',
                  style: Theme.of(context).textTheme.titleMedium),
              Text(
                '${_candidateReport!.candidates.length} possible rows • '
                '${_reviewedLineNumbers.length} reviewed • '
                '${_excludedLineNumbers.length} excluded',
              ),
              const Text(
                  'Review status is saved securely on this device for this exact PDF. It is not imported or cloud-synced.'),
              if (_savingReview) const LinearProgressIndicator(),
              if (_candidateReport!.candidates.isEmpty)
                const Text(
                    'No same-line date and amount candidates were detected. The PDF may use a different layout or wrapped rows.'),
              ..._candidateReport!.candidates.map((candidate) {
                final reviewed =
                    _reviewedLineNumbers.contains(candidate.lineNumber);
                final excluded =
                    _excludedLineNumbers.contains(candidate.lineNumber);
                final ambiguous = candidate.amounts.length > 1;
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                                child: Text(
                                    'Line ${candidate.lineNumber} • Date: ${candidate.dateText}')),
                            if (reviewed)
                              const Chip(label: Text('Reviewed'))
                            else if (excluded)
                              const Chip(label: Text('Excluded'))
                            else
                              const Chip(label: Text('Needs review')),
                          ],
                        ),
                        if (ambiguous)
                          const Text(
                            'Ambiguous: multiple possible amounts on this line. Do not choose one automatically.',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                        Text(
                            'Possible amount(s): ${candidate.amounts.map((amount) => '${amount.raw} (${amount.normalizedValue})').join(', ')}'),
                        const SizedBox(height: 6),
                        SelectableText(candidate.text),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          children: [
                            OutlinedButton(
                              onPressed: _savingReview
                                  ? null
                                  : () => _persistReviewDecision(
                                      candidate.lineNumber,
                                      exclude: false),
                              child: Text(
                                  reviewed ? 'Undo reviewed' : 'Mark reviewed'),
                            ),
                            TextButton(
                              onPressed: _savingReview
                                  ? null
                                  : () => _persistReviewDecision(
                                      candidate.lineNumber,
                                      exclude: true),
                              child: Text(
                                  excluded ? 'Undo exclude' : 'Exclude line'),
                            ),
                          ],
                        ),
                        const Text('Review-only. This line is not imported.'),
                      ],
                    ),
                  ),
                );
              }),
              if (_candidateReport!.unmatched.isNotEmpty)
                ExpansionTile(
                  title: Text(
                      'Unmatched lines (${_candidateReport!.unmatched.length})'),
                  subtitle: const Text(
                      'Lines that did not meet the date and amount checks'),
                  children: _candidateReport!.unmatched
                      .map((line) => ListTile(
                            dense: true,
                            title:
                                Text('Line ${line.lineNumber}: ${line.reason}'),
                            subtitle: SelectableText(line.text),
                          ))
                      .toList(),
                ),
            ],
            const SizedBox(height: 12),
            Text(_fileName ?? 'Selected PDF',
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 6),
            Text(
                '${result.pageCount} pages • ${result.characterCount} characters${result.title == null ? '' : ' • ${result.title}'}'),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _copyText,
              icon: const Icon(Icons.copy),
              label: const Text('Copy extracted text'),
            ),
            const SizedBox(height: 12),
            SelectableText(result.text),
          ],
          const SizedBox(height: 20),
          const Card(
            child: Padding(
              padding: EdgeInsets.all(12),
              child: Text(
                'Important: this milestone extracts text only. It does not create transactions from PDF content. The exact TrackWallet PDF layout has not yet been validated with a real export. Scanned PDFs need OCR, which is not included here. Review extracted text carefully.',
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class TrackWalletPdfReviewHistoryDialog extends StatefulWidget {
  const TrackWalletPdfReviewHistoryDialog({
    super.key,
    required this.store,
    required this.onDeleted,
  });

  final TrackWalletPdfReviewStore store;
  final ValueChanged<String> onDeleted;

  @override
  State<TrackWalletPdfReviewHistoryDialog> createState() =>
      _TrackWalletPdfReviewHistoryDialogState();
}

class _TrackWalletPdfReviewHistoryDialogState
    extends State<TrackWalletPdfReviewHistoryDialog> {
  late Future<List<TrackWalletPdfReviewHistoryEntry>> _history;
  final TextEditingController _searchController = TextEditingController();
  String _statusFilter = 'all';
  String _sortOrder = 'newest';
  String _searchQuery = '';
  int _currentPage = 0;
  static const int _pageSize = 25;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    _history = widget.store.listHistory();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<TrackWalletPdfReviewHistoryEntry> _visibleEntries(
    List<TrackWalletPdfReviewHistoryEntry> source,
  ) {
    final query = _searchQuery.trim().toLowerCase();
    final filtered = source.where((entry) {
      final matchesQuery =
          query.isEmpty || entry.fingerprint.toLowerCase().contains(query);
      final matchesStatus = switch (_statusFilter) {
        'reviewed' => entry.reviewedCount > 0,
        'excluded' => entry.excludedCount > 0,
        'empty' => entry.reviewedCount == 0 && entry.excludedCount == 0,
        _ => true,
      };
      return matchesQuery && matchesStatus;
    }).toList();

    filtered.sort((a, b) {
      switch (_sortOrder) {
        case 'oldest':
          return (a.updatedAt?.millisecondsSinceEpoch ?? 0)
              .compareTo(b.updatedAt?.millisecondsSinceEpoch ?? 0);
        case 'reviewed':
          return b.reviewedCount.compareTo(a.reviewedCount);
        case 'excluded':
          return b.excludedCount.compareTo(a.excludedCount);
        default:
          return (b.updatedAt?.millisecondsSinceEpoch ?? 0)
              .compareTo(a.updatedAt?.millisecondsSinceEpoch ?? 0);
      }
    });
    return filtered;
  }

  Widget _filterChip(String label, String value) {
    return ChoiceChip(
      label: Text(label),
      selected: _statusFilter == value,
      onSelected: (_) => setState(() {
        _statusFilter = value;
        _currentPage = 0;
      }),
    );
  }

  Future<void> _deleteEntry(TrackWalletPdfReviewHistoryEntry entry) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete review history?'),
        content: Text(
          'Delete saved review decisions for PDF ${entry.fingerprint.substring(0, 12)}…? '
          'This cannot be undone. The PDF file itself will not be deleted.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await widget.store.deleteHistoryEntry(entry.fingerprint);
      if (!mounted) return;
      widget.onDeleted(entry.fingerprint);
      setState(_reload);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('PDF review history deleted.')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not delete review history: $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('PDF review history'),
      content: SizedBox(
        width: 440,
        child: FutureBuilder<List<TrackWalletPdfReviewHistoryEntry>>(
          future: _history,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const SizedBox(
                height: 100,
                child: Center(child: CircularProgressIndicator()),
              );
            }
            if (snapshot.hasError) {
              return Text('Could not load review history: ${snapshot.error}');
            }
            final entries =
                snapshot.data ?? const <TrackWalletPdfReviewHistoryEntry>[];
            if (entries.isEmpty) {
              return const Text('No saved PDF review history yet.');
            }
            final visibleEntries = _visibleEntries(entries);
            final pageCount = (visibleEntries.length / _pageSize).ceil();
            final safePage =
                pageCount == 0 ? 0 : _currentPage.clamp(0, pageCount - 1);
            final startIndex = safePage * _pageSize;
            final pageEntries = visibleEntries
                .skip(startIndex)
                .take(_pageSize)
                .toList(growable: false);
            return SizedBox(
              width: 440,
              height: 540,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: _searchController,
                    decoration: InputDecoration(
                      labelText: 'Search by PDF fingerprint',
                      hintText: 'Enter part of the fingerprint',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: _searchQuery.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Clear search',
                              icon: const Icon(Icons.clear),
                              onPressed: () {
                                _searchController.clear();
                                setState(() {
                                  _searchQuery = '';
                                  _currentPage = 0;
                                });
                              },
                            ),
                    ),
                    onChanged: (value) => setState(() {
                      _searchQuery = value;
                      _currentPage = 0;
                    }),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      _filterChip('All', 'all'),
                      _filterChip('Reviewed', 'reviewed'),
                      _filterChip('Excluded', 'excluded'),
                      _filterChip('No decisions', 'empty'),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Text('Sort by'),
                      const SizedBox(width: 12),
                      Expanded(
                        child: DropdownButton<String>(
                          isExpanded: true,
                          value: _sortOrder,
                          items: const [
                            DropdownMenuItem(
                                value: 'newest', child: Text('Newest first')),
                            DropdownMenuItem(
                                value: 'oldest', child: Text('Oldest first')),
                            DropdownMenuItem(
                                value: 'reviewed',
                                child: Text('Most reviewed')),
                            DropdownMenuItem(
                                value: 'excluded',
                                child: Text('Most excluded')),
                          ],
                          onChanged: (value) {
                            if (value != null)
                              setState(() {
                                _sortOrder = value;
                                _currentPage = 0;
                              });
                          },
                        ),
                      ),
                    ],
                  ),
                  Text('${visibleEntries.length} of ${entries.length} records'),
                  const Divider(),
                  Expanded(
                    child: visibleEntries.isEmpty
                        ? const Center(
                            child: Text('No records match these filters.'))
                        : ListView.separated(
                            shrinkWrap: true,
                            itemCount: pageEntries.length,
                            separatorBuilder: (_, __) =>
                                const Divider(height: 1),
                            itemBuilder: (context, index) {
                              final entry = pageEntries[index];
                              final dateLabel = entry.updatedAt == null
                                  ? 'Saved date unavailable'
                                  : entry.updatedAt!
                                      .toLocal()
                                      .toString()
                                      .substring(0, 16);
                              return ListTile(
                                contentPadding: EdgeInsets.zero,
                                title: Text(
                                    'PDF ${entry.fingerprint.substring(0, 12)}…'),
                                subtitle: Text(
                                  '$dateLabel\\n'
                                  '${entry.reviewedCount} reviewed • ${entry.excludedCount} excluded',
                                ),
                                isThreeLine: true,
                                trailing: IconButton(
                                  tooltip: 'Delete this history record',
                                  icon: const Icon(Icons.delete_outline),
                                  onPressed: () => _deleteEntry(entry),
                                ),
                              );
                            },
                          ),
                  ),
                  if (pageCount > 1) ...[
                    const Divider(),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Page ${safePage + 1} of $pageCount'),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'Previous page',
                              onPressed: safePage == 0
                                  ? null
                                  : () => setState(
                                      () => _currentPage = safePage - 1),
                              icon: const Icon(Icons.chevron_left),
                            ),
                            IconButton(
                              tooltip: 'Next page',
                              onPressed: safePage >= pageCount - 1
                                  ? null
                                  : () => setState(
                                      () => _currentPage = safePage + 1),
                              icon: const Icon(Icons.chevron_right),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
      ],
    );
  }
}
