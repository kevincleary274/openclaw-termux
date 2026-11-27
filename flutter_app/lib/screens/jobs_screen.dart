// package:flutter/material.dart is deprecated in Flutter 3.50 in
// favour of package:material_ui, which does not exist in this SDK.
// Every screen in this app uses material.dart.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../app.dart';
import '../l10n/strings.dart';
import '../models/scheduled_job.dart';
import '../providers/jobs_provider.dart';
import '../services/scheduler/scheduled_jobs_service.dart';

String _formatDateTime(DateTime date) {
  final day = date.day.toString().padLeft(2, '0');
  final month = date.month.toString().padLeft(2, '0');
  final hour = date.hour.toString().padLeft(2, '0');
  final minute = date.minute.toString().padLeft(2, '0');
  return '$day/$month/${date.year} $hour:$minute';
}

String _kindLabel(ScheduledJobKind kind) {
  switch (kind) {
    case ScheduledJobKind.notification:
      return AppStrings.t('kindNotification');
    case ScheduledJobKind.gatewayCommand:
      return AppStrings.t('kindGatewayCommand');
    case ScheduledJobKind.workflowNote:
      return AppStrings.t('kindWorkflowNote');
  }
}

IconData _kindIcon(ScheduledJobKind kind) {
  switch (kind) {
    case ScheduledJobKind.notification:
      return Icons.notifications_outlined;
    case ScheduledJobKind.gatewayCommand:
      return Icons.terminal;
    case ScheduledJobKind.workflowNote:
      return Icons.note_add_outlined;
  }
}

class JobsScreen extends StatelessWidget {
  const JobsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<JobsProvider>();
    return Scaffold(
      appBar: AppBar(title: Text(AppStrings.t('jobsTitle'))),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.info_outline, color: AppColors.statusAmber),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            AppStrings.t('jobLimitsTitle'),
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          const SizedBox(height: 4),
                          Text(AppStrings.t('jobLimitsBody')),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(child: _buildBody(context, provider)),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _showEditDialog(context, provider, null),
        tooltip: AppStrings.t('addJob'),
        child: const Icon(Icons.add),
      ),
    );
  }

  Widget _buildBody(BuildContext context, JobsProvider provider) {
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
    if (provider.jobs.isEmpty) {
      return Center(child: Text(AppStrings.t('jobsEmpty')));
    }
    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: provider.jobs.length,
      itemBuilder: (context, index) {
        final job = provider.jobs[index];
        final next = job.nextRunAt;
        final last = job.lastRunAt;
        return Card(
          child: ListTile(
            leading: Icon(_kindIcon(job.kind)),
            title: Text(job.name),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${_kindLabel(job.kind)} - '
                  '${job.isPeriodic ? AppStrings.t('periodic') : AppStrings.t('oneOff')}',
                  style: const TextStyle(color: AppColors.mutedText),
                ),
                Text(
                  '${AppStrings.t('nextRun')}: '
                  '${next == null ? AppStrings.t('never') : _formatDateTime(next)}',
                  style: const TextStyle(color: AppColors.mutedText),
                ),
                Text(
                  '${AppStrings.t('lastRun')}: '
                  '${last == null ? AppStrings.t('never') : _formatDateTime(last)}',
                  style: const TextStyle(color: AppColors.mutedText),
                ),
              ],
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Switch(
                  value: job.enabled,
                  onChanged: (value) => provider.setEnabled(job, value),
                ),
                IconButton(
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => _confirmDelete(context, provider, job),
                ),
              ],
            ),
            onTap: () => _showEditDialog(context, provider, job),
          ),
        );
      },
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    JobsProvider provider,
    ScheduledJob job,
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
      await provider.remove(job.id);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppStrings.t('jobDeleted'))),
        );
      }
    }
  }

  Future<void> _showEditDialog(
    BuildContext context,
    JobsProvider provider,
    ScheduledJob? job,
  ) async {
    final nameController = TextEditingController(text: job?.name ?? '');
    final titleController = TextEditingController(text: job?.title ?? '');
    final bodyController = TextEditingController(text: job?.body ?? '');
    final payloadController =
        TextEditingController(text: job?.payload ?? '');
    final intervalController = TextEditingController(
      text: job?.interval == null ? '60' : '${job!.interval!.inMinutes}',
    );
    var kind = job?.kind ?? ScheduledJobKind.notification;
    var isPeriodic = job?.isPeriodic ?? false;
    var runAt = job?.runAt ?? DateTime.now().add(const Duration(hours: 1));
    var errorKey = '';

    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: Text(AppStrings.t(job == null ? 'addJob' : 'editJob')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: nameController,
                  decoration: InputDecoration(
                    labelText: AppStrings.t('title'),
                    hintText: AppStrings.t('jobNameHint'),
                  ),
                ),
                const SizedBox(height: 12),
                Text(AppStrings.t('jobKind')),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: ScheduledJobKind.values
                      .map(
                        (k) => ChoiceChip(
                          label: Text(_kindLabel(k)),
                          selected: kind == k,
                          onSelected: (_) => setState(() => kind = k),
                        ),
                      )
                      .toList(),
                ),
                const SizedBox(height: 12),
                SegmentedButton<bool>(
                  segments: [
                    ButtonSegment(
                      value: false,
                      label: Text(AppStrings.t('oneOff')),
                    ),
                    ButtonSegment(
                      value: true,
                      label: Text(AppStrings.t('periodic')),
                    ),
                  ],
                  selected: {isPeriodic},
                  onSelectionChanged: (selected) =>
                      setState(() => isPeriodic = selected.first),
                ),
                const SizedBox(height: 12),
                if (isPeriodic)
                  TextField(
                    controller: intervalController,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: AppStrings.t('intervalMinutes'),
                    ),
                  )
                else
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(AppStrings.t('runAt')),
                    subtitle: Text(_formatDateTime(runAt)),
                    trailing: const Icon(Icons.calendar_today_outlined),
                    onTap: () async {
                      final picked = await _pickDateTime(context, runAt);
                      if (picked != null) {
                        setState(() => runAt = picked);
                      }
                    },
                  ),
                const SizedBox(height: 12),
                if (kind == ScheduledJobKind.notification) ...[
                  TextField(
                    controller: titleController,
                    decoration: InputDecoration(
                      labelText: AppStrings.t('title'),
                      hintText: AppStrings.t('notificationTitleHint'),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: bodyController,
                    maxLines: 2,
                    decoration: InputDecoration(
                      labelText: AppStrings.t('content'),
                      hintText: AppStrings.t('notificationBodyHint'),
                    ),
                  ),
                ] else
                  TextField(
                    controller: payloadController,
                    maxLines: 2,
                    decoration: InputDecoration(
                      labelText: AppStrings.t('content'),
                      hintText: AppStrings.t('payloadHint'),
                    ),
                  ),
                if (errorKey.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    AppStrings.t(errorKey),
                    style: const TextStyle(color: AppColors.statusRed),
                  ),
                ],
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
                try {
                  final intervalMinutes =
                      int.tryParse(intervalController.text) ?? 0;
                  if (job == null) {
                    await provider.create(
                      name: nameController.text,
                      kind: kind,
                      title: titleController.text,
                      body: bodyController.text,
                      payload: payloadController.text,
                      isPeriodic: isPeriodic,
                      interval: isPeriodic
                          ? Duration(minutes: intervalMinutes)
                          : null,
                      runAt: isPeriodic ? null : runAt,
                    );
                  } else {
                    await provider.update(
                      job.copyWith(
                        name: nameController.text.trim(),
                        kind: kind,
                        title: titleController.text.trim(),
                        body: bodyController.text.trim(),
                        payload: payloadController.text.trim(),
                        isPeriodic: isPeriodic,
                        interval: isPeriodic
                            ? Duration(minutes: intervalMinutes)
                            : null,
                        clearInterval: !isPeriodic,
                        runAt: isPeriodic ? null : runAt,
                        clearRunAt: isPeriodic,
                      ),
                    );
                  }
                  if (context.mounted) Navigator.of(context).pop(true);
                } on JobValidationError catch (e) {
                  setState(() => errorKey = e.messageKey);
                }
              },
              child: Text(AppStrings.t('save')),
            ),
          ],
        ),
      ),
    );
    nameController.dispose();
    titleController.dispose();
    bodyController.dispose();
    payloadController.dispose();
    intervalController.dispose();
    if (saved == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppStrings.t('jobSaved'))),
      );
    }
  }

  Future<DateTime?> _pickDateTime(
    BuildContext context,
    DateTime initial,
  ) async {
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (date == null || !context.mounted) return null;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (time == null) return null;
    return DateTime(date.year, date.month, date.day, time.hour, time.minute);
  }
}
