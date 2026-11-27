// package:flutter/material.dart is deprecated in Flutter 3.50 in
// favour of package:material_ui, which does not exist in this SDK.
// Every screen in this app uses material.dart.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../app.dart';
import '../l10n/strings.dart';
import '../models/goal.dart';
import '../providers/goals_provider.dart';

String _statusLabel(GoalStatus status) {
  switch (status) {
    case GoalStatus.active:
      return AppStrings.t('statusActive');
    case GoalStatus.paused:
      return AppStrings.t('statusPaused');
    case GoalStatus.done:
      return AppStrings.t('statusDone');
  }
}

Color _statusColor(GoalStatus status) {
  switch (status) {
    case GoalStatus.active:
      return AppColors.statusGreen;
    case GoalStatus.paused:
      return AppColors.statusAmber;
    case GoalStatus.done:
      return AppColors.statusGrey;
  }
}

class GoalsScreen extends StatelessWidget {
  const GoalsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<GoalsProvider>();
    return Scaffold(
      appBar: AppBar(title: Text(AppStrings.t('goalsTitle'))),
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
                ...GoalStatus.values.map(
                  (s) => _filterChip(context, provider, s, _statusLabel(s)),
                ),
              ],
            ),
          ),
          Expanded(child: _buildBody(context, provider)),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _showEditDialog(context, provider, null),
        tooltip: AppStrings.t('addGoal'),
        child: const Icon(Icons.add),
      ),
    );
  }

  Widget _filterChip(
    BuildContext context,
    GoalsProvider provider,
    GoalStatus? status,
    String label,
  ) {
    final selected = provider.statusFilter == status;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => provider.setStatusFilter(status),
      ),
    );
  }

  Widget _buildBody(BuildContext context, GoalsProvider provider) {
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
    if (provider.goals.isEmpty) {
      return Center(child: Text(AppStrings.t('goalsEmpty')));
    }
    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: provider.goals.length,
      itemBuilder: (context, index) {
        final goal = provider.goals[index];
        return Card(
          child: ListTile(
            title: Text(goal.title),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (goal.description.isNotEmpty)
                  Text(
                    goal.description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                const SizedBox(height: 8),
                LinearProgressIndicator(
                  value: goal.progressPercent / 100,
                ),
                const SizedBox(height: 4),
                Text(
                  '${AppStrings.t('progress')}: '
                  '${goal.progressPercent.toStringAsFixed(0)}% - '
                  '${_statusLabel(goal.status)}',
                  style: const TextStyle(color: AppColors.mutedText),
                ),
              ],
            ),
            trailing: Icon(
              Icons.circle,
              size: 12,
              color: _statusColor(goal.status),
            ),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => GoalDetailScreen(goalId: goal.id),
                ),
              );
            },
          ),
        );
      },
    );
  }

  Future<void> _showEditDialog(
    BuildContext context,
    GoalsProvider provider,
    Goal? goal,
  ) async {
    await showGoalEditDialog(context, provider, goal);
  }
}

/// Detail view for one goal: milestones with checkboxes, notes, and
/// edit/delete actions. Reads the goal fresh from the provider so
/// milestone toggles stay in sync with the list.
class GoalDetailScreen extends StatelessWidget {
  final String goalId;

  const GoalDetailScreen({super.key, required this.goalId});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<GoalsProvider>();
    Goal? goal;
    for (final g in provider.goals) {
      if (g.id == goalId) goal = g;
    }
    if (goal == null) {
      return Scaffold(
        appBar: AppBar(title: Text(AppStrings.t('goalsTitle'))),
        body: Center(child: Text(AppStrings.t('goalsEmpty'))),
      );
    }
    final current = goal;
    return Scaffold(
      appBar: AppBar(
        title: Text(current.title),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => _showEditDialog(context, provider, current),
            tooltip: AppStrings.t('edit'),
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline),
            onPressed: () => _confirmDelete(context, provider, current),
            tooltip: AppStrings.t('delete'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (current.description.isNotEmpty) Text(current.description),
          const SizedBox(height: 16),
          LinearProgressIndicator(value: current.progressPercent / 100),
          const SizedBox(height: 8),
          Text(
            '${AppStrings.t('progress')}: '
            '${current.progressPercent.toStringAsFixed(0)}% '
            '(${current.completedMilestones}/${current.milestones.length})',
          ),
          const SizedBox(height: 8),
          Text(
            '${AppStrings.t('goalStatus')}: ${_statusLabel(current.status)}',
            style: const TextStyle(color: AppColors.mutedText),
          ),
          if (current.notes.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(
              AppStrings.t('notes'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(current.notes),
          ],
          const SizedBox(height: 24),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                AppStrings.t('milestones'),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              TextButton.icon(
                onPressed: () => _showAddMilestone(context, provider, current),
                icon: const Icon(Icons.add),
                label: Text(AppStrings.t('addMilestone')),
              ),
            ],
          ),
          Text(
            AppStrings.t('tapToToggle'),
            style: const TextStyle(color: AppColors.mutedText),
          ),
          const SizedBox(height: 8),
          if (current.milestones.isEmpty)
            Text(AppStrings.t('noMilestones'))
          else
            ...current.milestones.map(
              (m) => CheckboxListTile(
                value: m.done,
                title: Text(
                  m.title,
                  style: m.done
                      ? const TextStyle(decoration: TextDecoration.lineThrough)
                      : null,
                ),
                onChanged: (_) =>
                    provider.toggleMilestone(current, m.id),
                secondary: IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () =>
                      provider.removeMilestone(current, m.id),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _showAddMilestone(
    BuildContext context,
    GoalsProvider provider,
    Goal goal,
  ) async {
    final controller = TextEditingController();
    final added = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(AppStrings.t('addMilestone')),
        content: TextField(
          controller: controller,
          decoration: InputDecoration(
            hintText: AppStrings.t('milestoneHint'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(AppStrings.t('cancel')),
          ),
          FilledButton(
            onPressed: () async {
              await provider.addMilestone(goal, controller.text);
              if (context.mounted) Navigator.of(context).pop(true);
            },
            child: Text(AppStrings.t('add')),
          ),
        ],
      ),
    );
    controller.dispose();
    if (added == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppStrings.t('goalSaved'))),
      );
    }
  }

  Future<void> _confirmDelete(
    BuildContext context,
    GoalsProvider provider,
    Goal goal,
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
      await provider.remove(goal.id);
      if (context.mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppStrings.t('goalDeleted'))),
        );
      }
    }
  }

  Future<void> _showEditDialog(
    BuildContext context,
    GoalsProvider provider,
    Goal goal,
  ) async {
    await showGoalEditDialog(context, provider, goal);
  }
}

/// Shared add/edit dialog for goals, used by the list and detail screens.
Future<void> showGoalEditDialog(
  BuildContext context,
  GoalsProvider provider,
  Goal? goal,
) async {
  final titleController = TextEditingController(text: goal?.title ?? '');
  final descController = TextEditingController(text: goal?.description ?? '');
  final notesController = TextEditingController(text: goal?.notes ?? '');
  var status = goal?.status ?? GoalStatus.active;
  final saved = await showDialog<bool>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: Text(AppStrings.t(goal == null ? 'addGoal' : 'editGoal')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: titleController,
                decoration: InputDecoration(
                  labelText: AppStrings.t('title'),
                  hintText: AppStrings.t('goalTitleHint'),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: descController,
                maxLines: 3,
                decoration: InputDecoration(
                  labelText: AppStrings.t('description'),
                  hintText: AppStrings.t('goalDescHint'),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: notesController,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: AppStrings.t('notes'),
                ),
              ),
              const SizedBox(height: 12),
              Text(AppStrings.t('goalStatus')),
              const SizedBox(height: 8),
              SegmentedButton<GoalStatus>(
                segments: GoalStatus.values
                    .map(
                      (s) => ButtonSegment(
                        value: s,
                        label: Text(_statusLabel(s)),
                      ),
                    )
                    .toList(),
                selected: {status},
                onSelectionChanged: (selected) =>
                    setState(() => status = selected.first),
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
              if (goal == null) {
                await provider.add(
                  title: titleController.text,
                  description: descController.text,
                  notes: notesController.text,
                );
              } else {
                await provider.edit(
                  goal,
                  title: titleController.text,
                  description: descController.text,
                  notes: notesController.text,
                  status: status,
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
  descController.dispose();
  notesController.dispose();
  if (saved == true && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(AppStrings.t('goalSaved'))),
    );
  }
}
