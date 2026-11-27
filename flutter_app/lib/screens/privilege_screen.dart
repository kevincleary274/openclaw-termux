// ignore_for_file: deprecated_member_use
// (Flutter 3.50 deprecates package:flutter/material.dart itself; every
// screen in this app reports the same info. Suppressed here so this new
// file adds zero analyze issues; remove when the app migrates.)

// Settings-style screen for the privilege paths.
//
// Shows each path (Shizuku, ADB, Root, Accessibility, Notification
// listener, All-files access, App control, Share, Clipboard) with its
// status, an opt-in toggle (default off), and a plain-language
// explanation of what enabling it exposes.
//
// This screen also owns the approval dialog: it sets the provider's
// approval handler to a dialog, so caution-rated actions ask the user
// here. Until this screen has run once, no approval handler is set and
// caution actions are denied (fail closed).

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app.dart';
import '../providers/privilege_provider.dart';
import '../services/privilege/danger_check.dart';
import '../services/privilege/privilege_service.dart';
import '../services/privilege/privilege_types.dart';

class PrivilegeScreen extends StatefulWidget {
  const PrivilegeScreen({super.key});

  @override
  State<PrivilegeScreen> createState() => _PrivilegeScreenState();
}

class _PrivilegeScreenState extends State<PrivilegeScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final provider =
          Provider.of<PrivilegeProvider>(context, listen: false);
      provider.approvalHandler = (request) => showApprovalDialog(
            context,
            request,
          );
      provider.refresh();
    });
  }

  @override
  void dispose() {
    // The dialog belongs to this screen; clear the handler so no dialog
    // is attempted after the screen is gone.
    try {
      Provider.of<PrivilegeProvider>(context, listen: false).approvalHandler =
          null;
    } catch (_) {
      // Provider already disposed; nothing to clear.
    }
    super.dispose();
  }

  /// Approval dialog for one privileged action. Returns true only when
  /// the user taps Allow. A Blocked rating can never reach this dialog
  /// (blocked commands never ask); if it ever does, it is denied.
  static Future<bool> showApprovalDialog(
    BuildContext context,
    PrivilegeApprovalRequest request,
  ) async {
    if (request.rating == DangerRating.blocked) return false;
    if (!context.mounted) return false;
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Allow this privileged action?'),
          content: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (request.description != null) ...[
                  Text(request.description!),
                  const SizedBox(height: 12),
                ],
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Theme.of(dialogContext)
                        .colorScheme
                        .surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    request.command,
                    style: const TextStyle(fontFamily: 'monospace'),
                  ),
                ),
                const SizedBox(height: 12),
                Text('Level: ${request.level.label}'),
                const SizedBox(height: 4),
                Text('Why this needs approval: ${request.reason}'),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Deny'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Allow'),
            ),
          ],
        );
      },
    );
    return result ?? false;
  }

  IconData _iconFor(PrivilegePath path) {
    switch (path) {
      case PrivilegePath.shizuku:
        return Icons.security;
      case PrivilegePath.adb:
        return Icons.developer_mode;
      case PrivilegePath.root:
        return Icons.admin_panel_settings;
      case PrivilegePath.accessibility:
        return Icons.accessibility_new;
      case PrivilegePath.notifications:
        return Icons.notifications_active;
      case PrivilegePath.allFiles:
        return Icons.folder_open;
      case PrivilegePath.appControl:
        return Icons.apps;
      case PrivilegePath.share:
        return Icons.share;
      case PrivilegePath.clipboard:
        return Icons.content_paste;
    }
  }

  Color _statusColor(PrivilegePathState state) {
    if (state.status == 'Check failed') return AppColors.statusRed;
    if (state.available) return AppColors.statusGreen;
    return AppColors.statusAmber;
  }

  Future<void> _openStorageFolders(
    BuildContext context,
    PrivilegeProvider provider,
  ) async {
    final controller = TextEditingController();
    var roots = await provider.approvedStorageRoots();
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (builderContext, setDialogState) {
            return AlertDialog(
              title: const Text('Approved folders'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'The agent can only read, write or delete inside '
                      'these folders. System folders can never be added, '
                      'and deletes never follow symlinks.',
                    ),
                    const SizedBox(height: 12),
                    if (roots.isEmpty)
                      const Text('No folders approved yet.')
                    else
                      ...roots.map(
                        (root) => ListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: Text(root),
                          trailing: IconButton(
                            icon: const Icon(Icons.delete_outline),
                            tooltip: 'Remove folder',
                            onPressed: () async {
                              await provider.removeStorageRoot(root);
                              roots =
                                  await provider.approvedStorageRoots();
                              setDialogState(() {});
                            },
                          ),
                        ),
                      ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: controller,
                      decoration: const InputDecoration(
                        labelText: 'Folder path',
                        hintText: '/storage/emulated/0/Documents',
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('Close'),
                ),
                FilledButton(
                  onPressed: () async {
                    final path = controller.text.trim();
                    if (path.isEmpty) return;
                    try {
                      await provider.addStorageRoot(path);
                      roots = await provider.approvedStorageRoots();
                      controller.clear();
                      setDialogState(() {});
                    } catch (e) {
                      if (builderContext.mounted) {
                        ScaffoldMessenger.of(builderContext).showSnackBar(
                          SnackBar(content: Text(e.toString())),
                        );
                      }
                    }
                  },
                  child: const Text('Add folder'),
                ),
              ],
            );
          },
        );
      },
    );
    controller.dispose();
  }

  void _showRootingInfo(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('About rooting'),
          content: const SingleChildScrollView(
            child: Text(
              'Root is optional. Shizuku covers most agent needs without '
              'root.\n\n'
              'Rooting this phone (OnePlus 10R 5G) means unlocking the '
              'bootloader, which WIPES ALL DATA, then patching the stock '
              'boot image with Magisk. It can void the warranty and can '
              'break banking apps and OTA updates.\n\n'
              'Full steps, risks and unrooting are in the project guide '
              'docs/ROOTING-ONEPLUS-10R.md. Never run a rooting tool you '
              'did not check first.',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Close'),
            ),
          ],
        );
      },
    );
  }

  List<Widget> _actionButtons(
    BuildContext context,
    PrivilegeProvider provider,
    PrivilegePath path,
  ) {
    switch (path) {
      case PrivilegePath.shizuku:
        return [
          OutlinedButton(
            onPressed: () async {
              await provider.openShizukuApp();
            },
            child: const Text('Open Shizuku app'),
          ),
          const SizedBox(width: 8),
          FilledButton(
            onPressed: () async {
              final granted = await provider.requestShizukuPermission();
              if (context.mounted && !granted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'Shizuku permission was not granted. Start the '
                      'Shizuku server first.',
                    ),
                  ),
                );
              }
            },
            child: const Text('Request permission'),
          ),
        ];
      case PrivilegePath.adb:
        return [
          OutlinedButton(
            onPressed: () async {
              await provider.openDeveloperSettings();
            },
            child: const Text('Open developer settings'),
          ),
        ];
      case PrivilegePath.root:
        return [
          OutlinedButton(
            onPressed: () => _showRootingInfo(context),
            child: const Text('About rooting'),
          ),
        ];
      case PrivilegePath.accessibility:
        return [
          OutlinedButton(
            onPressed: () async {
              await provider.openAccessibilitySettings();
            },
            child: const Text('Open accessibility settings'),
          ),
        ];
      case PrivilegePath.notifications:
        return [
          OutlinedButton(
            onPressed: () async {
              await provider.openNotificationSettings();
            },
            child: const Text('Open notification settings'),
          ),
        ];
      case PrivilegePath.allFiles:
        return [
          OutlinedButton(
            onPressed: () => _openStorageFolders(context, provider),
            child: const Text('Manage folders'),
          ),
          const SizedBox(width: 8),
          FilledButton(
            onPressed: () async {
              final granted = await provider.requestAllFilesAccess();
              if (context.mounted && !granted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'All-files access was not granted. Grant it in '
                      'Android Settings.',
                    ),
                  ),
                );
              }
            },
            child: const Text('Request access'),
          ),
        ];
      case PrivilegePath.appControl:
      case PrivilegePath.share:
      case PrivilegePath.clipboard:
        return [];
    }
  }

  Widget _buildPathCard(
    BuildContext context,
    PrivilegeProvider provider,
    PrivilegePath path,
  ) {
    final state = provider.stateFor(path);
    final theme = Theme.of(context);
    final actions = _actionButtons(context, provider, path);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(_iconFor(path), color: theme.colorScheme.primary),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    path.title,
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: _statusColor(state).withAlpha(30),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    state.status,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: _statusColor(state),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              path.explanation,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: AppColors.mutedText,
              ),
            ),
            if (state.detail != null) ...[
              const SizedBox(height: 8),
              Text(
                state.detail!,
                style: theme.textTheme.bodySmall,
              ),
            ],
            const SizedBox(height: 8),
            Row(
              children: [
                const Expanded(
                  child: Text('Allow the agent to use this'),
                ),
                Switch(
                  value: state.enabled,
                  onChanged: (value) async {
                    await provider.setOptedIn(path, value);
                  },
                ),
              ],
            ),
            if (actions.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: actions,
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Privilege and access'),
        actions: [
          Consumer<PrivilegeProvider>(
            builder: (context, provider, _) {
              return IconButton(
                icon: provider.isRefreshing
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.refresh),
                tooltip: 'Refresh status',
                onPressed:
                    provider.isRefreshing ? null : () => provider.refresh(),
              );
            },
          ),
        ],
      ),
      body: Consumer<PrivilegeProvider>(
        builder: (context, provider, _) {
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.shield_outlined,
                            color: theme.colorScheme.primary,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'Current level: ${provider.level.label}',
                              style: theme.textTheme.titleMedium,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        provider.level.description,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: AppColors.mutedText,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    'Safety rules: every privileged action is checked '
                    'against a danger blocklist first, and risky actions '
                    'ask you before they run. Blocked commands (wiping the '
                    'filesystem, writing to raw disks, piping downloads '
                    'into a shell) never run, even with root. Everything '
                    'on this screen is opt-in, default off, and reversible.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: AppColors.mutedText,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              for (final path in PrivilegePath.values)
                _buildPathCard(context, provider, path),
            ],
          );
        },
      ),
    );
  }
}
