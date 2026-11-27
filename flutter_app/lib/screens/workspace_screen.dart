// package:flutter/material.dart is deprecated in Flutter 3.50 in
// favour of package:material_ui, which does not exist in this SDK.
// Every screen in this app uses material.dart.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import '../app.dart';
import '../l10n/strings.dart';
import '../models/workspace_doc.dart';
import '../providers/workspace_provider.dart';

String _formatDate(DateTime date) {
  final day = date.day.toString().padLeft(2, '0');
  final month = date.month.toString().padLeft(2, '0');
  return '$day/$month/${date.year}';
}

String _templateLabel(WorkspaceTemplate template) {
  switch (template) {
    case WorkspaceTemplate.note:
      return AppStrings.t('templateNote');
    case WorkspaceTemplate.plan:
      return AppStrings.t('templatePlan');
    case WorkspaceTemplate.checklist:
      return AppStrings.t('templateChecklist');
    case WorkspaceTemplate.blank:
      return AppStrings.t('templateBlank');
  }
}

class WorkspaceScreen extends StatelessWidget {
  const WorkspaceScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<WorkspaceProvider>();
    return Scaffold(
      appBar: AppBar(title: Text(AppStrings.t('workspaceTitle'))),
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
          Expanded(child: _buildBody(context, provider)),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _showCreateDialog(context, provider),
        tooltip: AppStrings.t('addDoc'),
        child: const Icon(Icons.add),
      ),
    );
  }

  Widget _buildBody(BuildContext context, WorkspaceProvider provider) {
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
    if (provider.docs.isEmpty) {
      return Center(child: Text(AppStrings.t('workspaceEmpty')));
    }
    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: provider.docs.length,
      itemBuilder: (context, index) {
        final doc = provider.docs[index];
        return Card(
          child: ListTile(
            leading: const Icon(Icons.description_outlined),
            title: Text(doc.title),
            subtitle: Text(
              '${AppStrings.t('updated')}: ${_formatDate(doc.updatedAt)}',
              style: const TextStyle(color: AppColors.mutedText),
            ),
            trailing: IconButton(
              icon: const Icon(Icons.delete_outline),
              onPressed: () => _confirmDelete(context, provider, doc),
            ),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => WorkspaceEditorScreen(docId: doc.id),
                ),
              );
            },
          ),
        );
      },
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    WorkspaceProvider provider,
    WorkspaceDoc doc,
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
      await provider.remove(doc.id);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppStrings.t('docDeleted'))),
        );
      }
    }
  }

  Future<void> _showCreateDialog(
    BuildContext context,
    WorkspaceProvider provider,
  ) async {
    final titleController = TextEditingController();
    var template = WorkspaceTemplate.blank;
    final created = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: Text(AppStrings.t('addDoc')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: titleController,
                decoration: InputDecoration(
                  labelText: AppStrings.t('title'),
                  hintText: AppStrings.t('docTitleHint'),
                ),
              ),
              const SizedBox(height: 16),
              Text(AppStrings.t('templates')),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: WorkspaceTemplate.values
                    .map(
                      (t) => ChoiceChip(
                        label: Text(_templateLabel(t)),
                        selected: template == t,
                        onSelected: (_) => setState(() => template = t),
                      ),
                    )
                    .toList(),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(AppStrings.t('cancel')),
            ),
            FilledButton(
              onPressed: () async {
                if (titleController.text.trim().isEmpty) return;
                await provider.create(
                  title: titleController.text,
                  template: template,
                );
                if (context.mounted) Navigator.of(context).pop(true);
              },
              child: Text(AppStrings.t('add')),
            ),
          ],
        ),
      ),
    );
    titleController.dispose();
    if (created == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppStrings.t('docSaved'))),
      );
    }
  }
}

/// Markdown editor for one workspace document. Saves on the save button;
/// export writes a copy and opens the system share sheet.
class WorkspaceEditorScreen extends StatefulWidget {
  final String docId;

  const WorkspaceEditorScreen({super.key, required this.docId});

  @override
  State<WorkspaceEditorScreen> createState() => _WorkspaceEditorScreenState();
}

class _WorkspaceEditorScreenState extends State<WorkspaceEditorScreen> {
  final _titleController = TextEditingController();
  final _contentController = TextEditingController();
  WorkspaceDoc? _doc;
  bool _loaded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loaded) return;
    final provider = context.read<WorkspaceProvider>();
    for (final doc in provider.docs) {
      if (doc.id == widget.docId) {
        _doc = doc;
        _titleController.text = doc.title;
        _contentController.text = doc.content;
        break;
      }
    }
    _loaded = true;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _contentController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final doc = _doc;
    if (doc == null) return;
    final provider = context.read<WorkspaceProvider>();
    await provider.update(
      doc,
      title: _titleController.text,
      content: _contentController.text,
    );
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppStrings.t('docSaved'))),
      );
    }
  }

  Future<void> _export() async {
    final doc = _doc;
    if (doc == null) return;
    final provider = context.read<WorkspaceProvider>();
    final file = await provider.exportDoc(
      doc.copyWith(
        title: _titleController.text,
        content: _contentController.text,
      ),
    );
    if (!mounted) return;
    // Open the system share sheet. The file is already written, so if
    // the share fails the user still gets the path as a fallback.
    try {
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path)],
          text: _titleController.text,
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${AppStrings.t('exportPath')} ${file.path}',
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final doc = _doc;
    if (doc == null) {
      return Scaffold(
        appBar: AppBar(title: Text(AppStrings.t('workspaceTitle'))),
        body: Center(child: Text(AppStrings.t('workspaceEmpty'))),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(AppStrings.t('editDoc')),
        actions: [
          IconButton(
            icon: const Icon(Icons.copy_outlined),
            onPressed: () {
              Clipboard.setData(
                ClipboardData(text: _contentController.text),
              );
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(AppStrings.t('copied'))),
              );
            },
            tooltip: AppStrings.t('copy'),
          ),
          IconButton(
            icon: const Icon(Icons.file_download_outlined),
            onPressed: _export,
            tooltip: AppStrings.t('export'),
          ),
          IconButton(
            icon: const Icon(Icons.save_outlined),
            onPressed: _save,
            tooltip: AppStrings.t('save'),
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            TextField(
              controller: _titleController,
              decoration: InputDecoration(
                labelText: AppStrings.t('title'),
                hintText: AppStrings.t('docTitleHint'),
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: TextField(
                controller: _contentController,
                maxLines: null,
                expands: true,
                textAlignVertical: TextAlignVertical.top,
                decoration: InputDecoration(
                  hintText: AppStrings.t('docContentHint'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
