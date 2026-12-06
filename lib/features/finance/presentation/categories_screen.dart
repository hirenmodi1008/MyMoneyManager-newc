import 'package:flutter/material.dart';

import '../../../core/profiles/profile_access_scope.dart';
import '../../../core/profiles/profile_id.dart';
import '../data/finance_repositories.dart';
import '../../../core/localization/app_strings.dart';

class CategoriesScreen extends StatefulWidget {
  const CategoriesScreen({super.key});
  @override
  State<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends State<CategoriesScreen> {
  bool _loading = true;
  String? _error;
  List<Map<String, Object?>> _categories = [];
  String _filter = 'all';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loading) _load();
  }

  Future<void> _load() async {
    try {
      final scope = ProfileAccessScope.of(context);
      final pid = scope.databaseSession.activeProfileId;
      final db = scope.databaseSession.activeDatabaseHandle;
      if (pid == null || db == null)
        throw StateError('Unlock a profile to manage categories.');
      final rows =
          await CategoryRepository(pid, db).listAll(includeArchived: true);
      if (!mounted) return;
      setState(() {
        _categories = rows;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (mounted)
        setState(() {
          _loading = false;
          _error = e.toString();
        });
    }
  }

  Future<void> _refresh() async {
    if (!mounted) return;
    setState(() => _loading = true);
    await _load();
  }

  Future<void> _create({Map<String, Object?>? parent}) async {
    final name = TextEditingController();
    String kind = parent?['kind'] as String? ?? 'expense';
    final isSub = parent != null;
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
            builder: (ctx, update) => AlertDialog(
                  title:
                      Text(ctx.tr(isSub ? 'Add subcategory' : 'Add category')),
                  content: Column(mainAxisSize: MainAxisSize.min, children: [
                    if (!isSub)
                      DropdownButtonFormField<String>(
                        value: kind,
                        decoration:
                            InputDecoration(labelText: ctx.tr('Category type')),
                        items: [
                          DropdownMenuItem(
                              value: 'income', child: Text(ctx.tr('Income'))),
                          DropdownMenuItem(
                              value: 'expense', child: Text(ctx.tr('Expense'))),
                        ],
                        onChanged: (v) {
                          if (v != null) update(() => kind = v);
                        },
                      )
                    else
                      ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(ctx.tr('Type')),
                          subtitle: Text(kind.toUpperCase()),
                          leading: const Icon(Icons.account_tree_outlined)),
                    TextField(
                        controller: name,
                        autofocus: true,
                        decoration: InputDecoration(labelText: ctx.tr('Name'))),
                  ]),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: Text(ctx.tr('Cancel'))),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: Text(ctx.tr('Save'))),
                  ],
                )));
    if (ok == true && mounted) {
      if (name.text.trim().isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Enter a category name.')));
      } else {
        try {
          final scope = ProfileAccessScope.of(context);
          await CategoryRepository(scope.databaseSession.activeProfileId!,
                  scope.databaseSession.activeDatabaseHandle!)
              .create(CategoryRecord(
            id: ProfileId.generate().value,
            name: name.text.trim(),
            kind: kind,
            parentId: parent?['id'] as String?,
          ));
          await _refresh();
        } catch (e) {
          if (mounted)
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                content: Text('${context.tr('Could not save category:')} $e')));
        }
      }
    }
    name.dispose();
  }

  Future<void> _rename(Map<String, Object?> row) async {
    final name = TextEditingController(text: row['name'] as String);
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
              title: Text(ctx.tr('Rename category')),
              content: TextField(
                  controller: name,
                  autofocus: true,
                  decoration: InputDecoration(labelText: ctx.tr('Name'))),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: Text(ctx.tr('Cancel'))),
                FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: Text(ctx.tr('Save'))),
              ],
            ));
    if (ok == true && mounted) {
      try {
        final scope = ProfileAccessScope.of(context);
        await CategoryRepository(scope.databaseSession.activeProfileId!,
                scope.databaseSession.activeDatabaseHandle!)
            .rename(row['id'] as String, name.text);
        await _refresh();
      } catch (e) {
        if (mounted)
          ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('${context.tr('Rename failed:')} $e')));
      }
    }
    name.dispose();
  }

  Future<void> _archive(Map<String, Object?> row) async {
    final yes = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
              title: Text(ctx.tr('Archive category?')),
              content: Text(ctx.tr(
                  'Categories already used by active transactions cannot be archived. This keeps transaction history consistent.')),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: Text(ctx.tr('Cancel'))),
                FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: Text(ctx.tr('Archive'))),
              ],
            ));
    if (yes == true && mounted) {
      try {
        final scope = ProfileAccessScope.of(context);
        await CategoryRepository(scope.databaseSession.activeProfileId!,
                scope.databaseSession.activeDatabaseHandle!)
            .archive(row['id'] as String);
        await _refresh();
      } catch (e) {
        if (mounted)
          ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('${context.tr('Archive blocked:')} $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final visible = _categories
        .where((c) => _filter == 'all' || c['kind'] == _filter)
        .toList();
    final roots = visible.where((c) => c['parent_id'] == null).toList();
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('Categories')), actions: [
        IconButton(
            tooltip: context.tr('Refresh'),
            onPressed: _refresh,
            icon: const Icon(Icons.refresh)),
      ]),
      floatingActionButton: FloatingActionButton.extended(
          onPressed: () => _create(),
          icon: const Icon(Icons.add),
          label: Text(context.tr('Add category'))),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(_error!, textAlign: TextAlign.center)))
              : Column(children: [
                  Padding(
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
                      child: SegmentedButton<String>(
                        segments: [
                          ButtonSegment(
                              value: 'all', label: Text(context.tr('All'))),
                          ButtonSegment(
                              value: 'income',
                              label: Text(context.tr('Income'))),
                          ButtonSegment(
                              value: 'expense',
                              label: Text(context.tr('Expense'))),
                        ],
                        selected: {_filter},
                        onSelectionChanged: (v) =>
                            setState(() => _filter = v.first),
                      )),
                  Expanded(
                    child: roots.isEmpty
                        ? Center(
                            child: Text(context.tr(
                                'No categories yet. Add your first category.')))
                        : ListView(
                            padding: const EdgeInsets.fromLTRB(12, 4, 12, 96),
                            children: [
                                for (final root in roots)
                                  _categoryTree(context, root, visible),
                              ]),
                  ),
                ]),
    );
  }

  Widget _categoryTree(BuildContext context, Map<String, Object?> root,
      List<Map<String, Object?>> all) {
    final children = all.where((c) => c['parent_id'] == root['id']).toList();
    final archived = root['is_archived'] == 1;
    return Card(
      child: Column(children: [
        ListTile(
          leading: CircleAvatar(
              child: Icon(root['kind'] == 'income'
                  ? Icons.south_west
                  : Icons.north_east)),
          title: Text(root['name'] as String,
              style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(
              '${(root['kind'] as String).toUpperCase()} • ${children.length} subcategories${archived ? ' • Archived' : ''}'),
          trailing: PopupMenuButton<String>(
            onSelected: (v) {
              if (v == 'sub') _create(parent: root);
              if (v == 'rename') _rename(root);
              if (v == 'archive') _archive(root);
            },
            itemBuilder: (_) => [
              if (!archived)
                PopupMenuItem(
                    value: 'sub', child: Text(context.tr('Add subcategory'))),
              if (!archived)
                PopupMenuItem(
                    value: 'rename', child: Text(context.tr('Rename'))),
              if (!archived)
                PopupMenuItem(
                    value: 'archive', child: Text(context.tr('Archive'))),
            ],
          ),
        ),
        for (final child in children)
          ListTile(
            dense: true,
            contentPadding: const EdgeInsets.only(left: 64, right: 12),
            leading: const Icon(Icons.subdirectory_arrow_right, size: 18),
            title: Text(child['name'] as String),
            subtitle:
                child['is_archived'] == 1 ? Text(context.tr('Archived')) : null,
            trailing: PopupMenuButton<String>(
              onSelected: (v) {
                if (v == 'rename') _rename(child);
                if (v == 'archive') _archive(child);
              },
              itemBuilder: (_) => [
                if (child['is_archived'] != 1)
                  PopupMenuItem(
                      value: 'rename', child: Text(context.tr('Rename'))),
                if (child['is_archived'] != 1)
                  PopupMenuItem(
                      value: 'archive', child: Text(context.tr('Archive'))),
              ],
            ),
          ),
      ]),
    );
  }
}
