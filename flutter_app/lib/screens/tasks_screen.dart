// package:flutter/material.dart is deprecated in Flutter 3.50 in
// favour of package:material_ui, which does not exist in this SDK.
// Every screen in this app uses material.dart.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';
import '../app.dart';
import '../l10n/strings.dart';
import '../models/long_task.dart';
import '../providers/tasks_provider.dart';

String _statusLabel(LongTaskStatus status) {
  switch (status) {
    case LongTaskStatus.pending:
      return AppStrings.t('taskPending');
    case LongTaskStatus.running:
      return AppStrings.t('taskRunning');
    case LongTaskStatus.paused:
      return AppStrings.t('taskPaused');
    case LongTaskStatus.completed:
      return AppStrings.t('taskCompleted');
    case LongTaskStatus.failed:
      return AppStrings.t('taskFailed');
    case LongTaskStatus.cancelled:
      return AppStrings.t('taskCancelled');
  }
}

Color _statusColor(LongTaskStatus status) {
  switch (status) {
    case LongTaskStatus.pending:
      return AppColors.statusGrey;
    case LongTaskStatus.running:
      return AppColors.statusGreen;
    case LongTaskStatus.paused:
      return AppColors.statusAmber;
    case LongTaskStatus.completed:
      return AppColors.statusGreen;
    case LongTaskStatus.failed:
      return AppColors.statusRed;
    case LongTaskStatus.cancelled:
      return AppColors.statusGrey;
  }
}

String _stepKindLabel(TaskStepKind kind) {
  switch (kind) {
    case TaskStepKind.shell:
      return AppStrings.t('kindShell');
    case TaskStepKind.http:
      return AppStrings.t('kindHttp');
    case TaskStepKind.wait:
      return AppStrings.t('kindWait');
    case TaskStepKind.notification:
      return AppStrings.t('kindNotificationStep');
    case TaskStepKind.note:
      return AppStrings.t('kindNoteStep');
  }
}

IconData _stepKindIcon(TaskStepKind kind) {
  switch (kind) {
    case TaskStepKind.shell:
      return Icons.terminal;
    case TaskStepKind.http:
      return Icons.http;
    case TaskStepKind.wait:
      return Icons.timer_outlined;
    case TaskStepKind.notification:
      return Icons.notifications_outlined;
    case TaskStepKind.note:
      return Icons.note_outlined;
  }
}

class TasksScreen extends StatelessWidget {
  const TasksScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<TasksProvider>();
    return Scaffold(
      appBar: AppBar(title: Text(AppStrings.t('tasksTitle'))),
      body: _buildBody(context, provider),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _showCreateDialog(context, provider),
        tooltip: AppStrings.t('addTask'),
        child: const Icon(Icons.add),
      ),
    );
  }

  Widget _buildBody(BuildContext context, TasksProvider provider) {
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
    if (provider.tasks.isEmpty) {
      return Center(child: Text(AppStrings.t('tasksEmpty')));
    }
    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: provider.tasks.length,
      itemBuilder: (context, index) {
        final task = provider.tasks[index];
        return Card(
          child: ListTile(
            title: Text(task.name),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 8),
                LinearProgressIndicator(value: task.progressPercent / 100),
                const SizedBox(height: 4),
                Text(
                  '${_statusLabel(task.status)} - '
                  '${task.progressPercent.toStringAsFixed(0)}% - '
                  '${task.steps.length} ${AppStrings.t('steps').toLowerCase()}',
                  style: const TextStyle(color: AppColors.mutedText),
                ),
              ],
            ),
            trailing: Icon(
              Icons.circle,
              size: 12,
              color: _statusColor(task.status),
            ),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => TaskDetailScreen(taskId: task.id),
                ),
              );
            },
          ),
        );
      },
    );
  }

  Future<void> _showCreateDialog(
    BuildContext context,
    TasksProvider provider,
  ) async {
    final nameController = TextEditingController();
    final steps = <TaskStep>[];
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: Text(AppStrings.t('addTask')),
          content: SizedBox(
            width: double.maxFinite,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: nameController,
                    decoration: InputDecoration(
                      labelText: AppStrings.t('title'),
                      hintText: AppStrings.t('taskNameHint'),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        AppStrings.t('steps'),
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      TextButton.icon(
                        onPressed: () async {
                          final step =
                              await _showStepDialog(context, null);
                          if (step != null) {
                            setState(() => steps.add(step));
                          }
                        },
                        icon: const Icon(Icons.add),
                        label: Text(AppStrings.t('addStep')),
                      ),
                    ],
                  ),
                  if (steps.isEmpty)
                    Text(AppStrings.t('noSteps'))
                  else
                    ...steps.asMap().entries.map(
                          (entry) => ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(
                              _stepKindIcon(entry.value.kind),
                            ),
                            title: Text(entry.value.label),
                            subtitle: Text(
                              _stepKindLabel(entry.value.kind),
                            ),
                            trailing: IconButton(
                              icon: const Icon(Icons.close),
                              onPressed: () =>
                                  setState(() => steps.removeAt(entry.key)),
                            ),
                          ),
                        ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(AppStrings.t('cancel')),
            ),
            FilledButton(
              onPressed: () async {
                if (nameController.text.trim().isEmpty || steps.isEmpty) {
                  return;
                }
                await provider.createFromPlan(
                  TaskPlan(name: nameController.text, steps: steps),
                );
                if (context.mounted) Navigator.of(context).pop(true);
              },
              child: Text(AppStrings.t('save')),
            ),
          ],
        ),
      ),
    );
    nameController.dispose();
    if (saved == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppStrings.t('taskSaved'))),
      );
    }
  }

  Future<TaskStep?> _showStepDialog(
    BuildContext context,
    TaskStep? existing,
  ) async {
    final labelController = TextEditingController(text: existing?.label ?? '');
    final commandController =
        TextEditingController(text: existing?.command ?? '');
    final urlController = TextEditingController(text: existing?.url ?? '');
    final waitController = TextEditingController(
      text: existing == null ? '5' : '${existing.waitSeconds}',
    );
    final messageController =
        TextEditingController(text: existing?.message ?? '');
    var kind = existing?.kind ?? TaskStepKind.note;
    var method = existing?.method ?? 'GET';

    final step = await showDialog<TaskStep>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: Text(AppStrings.t('addStep')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: labelController,
                  decoration: InputDecoration(
                    labelText: AppStrings.t('title'),
                    hintText: AppStrings.t('stepLabelHint'),
                  ),
                ),
                const SizedBox(height: 12),
                Text(AppStrings.t('stepKind')),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: TaskStepKind.values
                      .map(
                        (k) => ChoiceChip(
                          label: Text(_stepKindLabel(k)),
                          selected: kind == k,
                          onSelected: (_) => setState(() => kind = k),
                        ),
                      )
                      .toList(),
                ),
                const SizedBox(height: 12),
                if (kind == TaskStepKind.shell)
                  TextField(
                    controller: commandController,
                    decoration: InputDecoration(
                      hintText: AppStrings.t('commandHint'),
                    ),
                  )
                else if (kind == TaskStepKind.http)
                  Column(
                    children: [
                      SegmentedButton<String>(
                        segments: const [
                          ButtonSegment(value: 'GET', label: Text('GET')),
                          ButtonSegment(value: 'POST', label: Text('POST')),
                        ],
                        selected: {method},
                        onSelectionChanged: (selected) =>
                            setState(() => method = selected.first),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: urlController,
                        decoration: InputDecoration(
                          hintText: AppStrings.t('urlHint'),
                        ),
                      ),
                    ],
                  )
                else if (kind == TaskStepKind.wait)
                  TextField(
                    controller: waitController,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: AppStrings.t('waitSecondsHint'),
                    ),
                  )
                else
                  TextField(
                    controller: messageController,
                    maxLines: 2,
                    decoration: InputDecoration(
                      hintText: AppStrings.t('messageHint'),
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(AppStrings.t('cancel')),
            ),
            FilledButton(
              onPressed: () {
                if (labelController.text.trim().isEmpty) return;
                Navigator.of(context).pop(
                  TaskStep(
                    id: existing?.id ?? const Uuid().v4(),
                    label: labelController.text.trim(),
                    kind: kind,
                    command: commandController.text.trim(),
                    url: urlController.text.trim(),
                    method: method,
                    waitSeconds: int.tryParse(waitController.text) ?? 0,
                    message: messageController.text.trim(),
                  ),
                );
              },
              child: Text(AppStrings.t('add')),
            ),
          ],
        ),
      ),
    );
    labelController.dispose();
    commandController.dispose();
    urlController.dispose();
    waitController.dispose();
    messageController.dispose();
    return step;
  }
}

/// Detail view for one task: steps with results, run log, and
/// start/pause/resume/cancel controls.
class TaskDetailScreen extends StatelessWidget {
  final String taskId;

  const TaskDetailScreen({super.key, required this.taskId});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<TasksProvider>();
    LongTask? task;
    for (final t in provider.tasks) {
      if (t.id == taskId) task = t;
    }
    if (task == null) {
      return Scaffold(
        appBar: AppBar(title: Text(AppStrings.t('tasksTitle'))),
        body: Center(child: Text(AppStrings.t('tasksEmpty'))),
      );
    }
    final current = task;
    return Scaffold(
      appBar: AppBar(
        title: Text(current.name),
        actions: [
          IconButton(
            icon: const Icon(Icons.delete_outline),
            onPressed: current.isActive
                ? null
                : () => _confirmDelete(context, provider, current),
            tooltip: AppStrings.t('delete'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          LinearProgressIndicator(value: current.progressPercent / 100),
          const SizedBox(height: 8),
          Text(
            '${_statusLabel(current.status)} - '
            '${current.progressPercent.toStringAsFixed(0)}%',
          ),
          if (current.errorMessage != null) ...[
            const SizedBox(height: 8),
            Text(
              '${AppStrings.t('error')}: ${current.errorMessage}',
              style: const TextStyle(color: AppColors.statusRed),
            ),
          ],
          const SizedBox(height: 16),
          _buildControls(context, provider, current),
          const SizedBox(height: 24),
          Text(
            AppStrings.t('steps'),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          if (current.steps.isEmpty)
            Text(AppStrings.t('noSteps'))
          else
            ...current.steps.asMap().entries.map(
                  (entry) => Card(
                    child: ListTile(
                      leading: Icon(
                        entry.value.done
                            ? Icons.check_circle
                            : _stepKindIcon(entry.value.kind),
                        color: entry.value.done
                            ? AppColors.statusGreen
                            : null,
                      ),
                      title: Text(entry.value.label),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(_stepKindLabel(entry.value.kind)),
                          if (entry.value.result != null)
                            Text(
                              '${AppStrings.t('stepResult')}: '
                              '${entry.value.result}',
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
          const SizedBox(height: 24),
          Text(
            AppStrings.t('taskLog'),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          if (current.log.isEmpty)
            Text(AppStrings.t('empty'))
          else
            ...current.log.map(
              (line) => Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  line,
                  style: const TextStyle(color: AppColors.mutedText),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildControls(
    BuildContext context,
    TasksProvider provider,
    LongTask task,
  ) {
    switch (task.status) {
      case LongTaskStatus.pending:
        return FilledButton.icon(
          onPressed: provider.isRunning
              ? null
              : () => provider.start(task.id),
          icon: const Icon(Icons.play_arrow),
          label: Text(AppStrings.t('start')),
        );
      case LongTaskStatus.running:
        return Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: provider.pause,
                icon: const Icon(Icons.pause),
                label: Text(AppStrings.t('pause')),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: provider.cancel,
                icon: const Icon(Icons.stop),
                label: Text(AppStrings.t('cancelTask')),
              ),
            ),
          ],
        );
      case LongTaskStatus.paused:
        return Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: provider.isRunning
                    ? null
                    : () => provider.resume(task.id),
                icon: const Icon(Icons.play_arrow),
                label: Text(AppStrings.t('resume')),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => provider.abandon(task.id),
                icon: const Icon(Icons.stop),
                label: Text(AppStrings.t('cancelTask')),
              ),
            ),
          ],
        );
      case LongTaskStatus.completed:
      case LongTaskStatus.failed:
      case LongTaskStatus.cancelled:
        return const SizedBox.shrink();
    }
  }

  Future<void> _confirmDelete(
    BuildContext context,
    TasksProvider provider,
    LongTask task,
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
      await provider.remove(task.id);
      if (context.mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppStrings.t('taskDeleted'))),
        );
      }
    }
  }
}
