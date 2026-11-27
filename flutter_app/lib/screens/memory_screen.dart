import 'dart:io';

// package:flutter/material.dart is deprecated in Flutter 3.50 in
// favour of package:material_ui, which does not exist in this SDK.
// Every screen in this app uses material.dart.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import '../app.dart';
import '../l10n/strings.dart';
import '../models/memory_entry.dart';
import '../providers/memory_provider.dart';

String _formatDate(DateTime date) {
  final day = date.day.toString().padLeft(2, '0');
  final month = date.month.toString().padLeft(2, '0');
  return '$day/$month/${date.year}';
}

String _categoryLabel(MemoryCategory category) {
  switch (category) {
    case MemoryCategory.fact:
      return AppStrings.t('categoryFact');
    case MemoryCategory.preference:
      return AppStrings.t('categoryPreference');
    case MemoryCategory.note:
      return AppStrings.t('categoryNote');
    case MemoryCategory.other:
      return AppStrings.t('categoryOther');
  }
}

class MemoryScreen extends StatelessWidget {
  const MemoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<MemoryProvider>();
    return Scaffold(
      appBar: AppBar(
        title: Text(AppStrings.t('memoryTitle')),
        actions: [
          PopupMenuButton<String>(
            onSelected: (value) {
              if (value == 'export') {
                _showExportDialog(context, provider);
              } else if (value == 'import') {
                _showImportDialog(context, provider);
              } else if (value == 'wipe') {
                _confirmWipe(context, provider);
              }
            },
            itemBuilder: (context) => [
              PopupMenuItem(
                value: 'export',
                child: Text(AppStrings.t('export')),
              ),
              PopupMenuItem(
                value: 'import',
                child: Text(AppStrings.t('import')),
              ),
              PopupMenuItem(
                value: 'wipe',
                child: Text(AppStrings.t('deleteAllMemory')),
              ),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: TextField(
              decoration: InputDecoration(
                hintText: AppStrings.t('searchHint'),
                prefixIcon: const Icon(Icons.search),
              ),
              onChanged: (value) => provider.setQuery(value),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                _filterChip(context, provider, null, AppStrings.t('all')),
                ...MemoryCategory.values.map(
                  (c) => _filterChip(context, provider, c, _categoryLabel(c)),
                ),
              ],
            ),
          ),
          Expanded(child: _buildBody(context, provider)),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _showEditDialog(context, provider, null),
        tooltip: AppStrings.t('addMemory'),
        child: const Icon(Icons.add),
      ),
    );
  }

  Widget _filterChip(
    BuildContext context,
    MemoryProvider provider,
    MemoryCategory? category,
    String label,
  ) {
    final selected = provider.categoryFilter == category;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => provider.setCategoryFilter(category),
      ),
    );
  }

  Widget _buildBody(BuildContext context, MemoryProvider provider) {
    if (provider.loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (provider.error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('${AppStrings.t('error')}: ${provider.error}'),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: provider.refresh,
              child: Text(AppStrings.t('retry')),
            ),
          ],
        ),
      );
    }
    if (provider.entries.isEmpty) {
      return Center(child: Text(AppStrings.t('memoryEmpty')));
    }
    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: provider.entries.length,
      itemBuilder: (context, index) {
        final entry = provider.entries[index];
        return Card(
          child: ListTile(
            title: Text(entry.title),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.content,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Text(
                  '${_categoryLabel(entry.category)} - '
                  '${_formatDate(entry.updatedAt)}',
                  style: const TextStyle(color: AppColors.mutedText),
                ),
              ],
            ),
            trailing: IconButton(
              icon: const Icon(Icons.delete_outline),
              onPressed: () => _confirmDelete(context, provider, entry),
            ),
            onTap: () => _showEditDialog(context, provider, entry),
          ),
        );
      },
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    MemoryProvider provider,
    MemoryEntry entry,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(AppStrings.t('deleteConfirmTitle')),
        content: Text(AppStrings.t('deleteConfirm')),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(AppStrings.t('no')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(AppStrings.t('yes')),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) {
      await provider.remove(entry.id);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppStrings.t('memoryDeleted'))),
        );
      }
    }
  }

  Future<void> _confirmWipe(
    BuildContext context,
    MemoryProvider provider,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(AppStrings.t('deleteAllMemory')),
        content: Text(AppStrings.t('deleteAllConfirm')),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(AppStrings.t('no')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(AppStrings.t('yes')),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) {
      await provider.wipeAll();
    }
  }

  Future<void> _showExportDialog(
    BuildContext context,
    MemoryProvider provider,
  ) async {
    final json = await provider.exportJson();
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(AppStrings.t('export')),
        content: SingleChildScrollView(child: SelectableText(json)),
        actions: [
          TextButton(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: json));
              Navigator.of(context).pop();
            },
            child: Text(AppStrings.t('copy')),
          ),
          TextButton(
            onPressed: () async {
              Navigator.of(context).pop();
              await _shareExport(context, json);
            },
            child: Text(AppStrings.t('share')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(AppStrings.t('close')),
          ),
        ],
      ),
    );
  }

  /// Writes the exported JSON to a temp file and opens the system share
  /// sheet. The temp file lives in the app cache directory, not shared
  /// storage, and is cleaned up by the OS.
  Future<void> _shareExport(BuildContext context, String json) async {
    try {
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/openclaw-memory-export.json');
      await file.writeAsString(json);
      await SharePlus.instance.share(
        ShareParams(files: [XFile(file.path)]),
      );
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppStrings.t('exportFailed'))),
        );
      }
    }
  }

  Future<void> _showImportDialog(
    BuildContext context,
    MemoryProvider provider,
  ) async {
    final controller = TextEditingController();
    final imported = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(AppStrings.t('import')),
        content: TextField(
          controller: controller,
          maxLines: 8,
          decoration: InputDecoration(
            hintText: AppStrings.t('content'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(AppStrings.t('cancel')),
          ),
          FilledButton(
            onPressed: () async {
              try {
                await provider.importJson(controller.text);
                if (context.mounted) Navigator.of(context).pop(true);
              } catch (_) {
                if (context.mounted) Navigator.of(context).pop(false);
              }
            },
            child: Text(AppStrings.t('import')),
          ),
        ],
      ),
    );
    controller.dispose();
    if (imported == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppStrings.t('importDone'))),
      );
    } else if (imported == false && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppStrings.t('importFailed'))),
      );
    }
  }

  Future<void> _showEditDialog(
    BuildContext context,
    MemoryProvider provider,
    MemoryEntry? entry,
  ) async {
    final titleController = TextEditingController(text: entry?.title ?? '');
    final contentController =
        TextEditingController(text: entry?.content ?? '');
    var category = entry?.category ?? MemoryCategory.note;
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: Text(
            AppStrings.t(entry == null ? 'addMemory' : 'editMemory'),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: titleController,
                  decoration: InputDecoration(
                    labelText: AppStrings.t('title'),
                    hintText: AppStrings.t('memoryTitleHint'),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: contentController,
                  maxLines: 4,
                  decoration: InputDecoration(
                    labelText: AppStrings.t('content'),
                    hintText: AppStrings.t('memoryContentHint'),
                  ),
                ),
                const SizedBox(height: 12),
                Text(AppStrings.t('category')),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: MemoryCategory.values
                      .map(
                        (c) => ChoiceChip(
                          label: Text(_categoryLabel(c)),
                          selected: category == c,
                          onSelected: (_) =>
                              setState(() => category = c),
                        ),
                      )
                      .toList(),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(AppStrings.t('cancel')),
            ),
            FilledButton(
              onPressed: () async {
                if (entry == null) {
                  await provider.add(
                    title: titleController.text,
                    content: contentController.text,
                    category: category,
                  );
                } else {
                  await provider.edit(
                    entry,
                    title: titleController.text,
                    content: contentController.text,
                    category: category,
                  );
                }
                if (context.mounted) Navigator.of(context).pop(true);
              },
              child: Text(AppStrings.t('save')),
            ),
          ],
        ),
      ),
    );
    titleController.dispose();
    contentController.dispose();
    if (saved == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppStrings.t('memorySaved'))),
      );
    }
  }
}
