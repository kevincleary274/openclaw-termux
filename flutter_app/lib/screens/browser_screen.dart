// The whole project imports package:flutter/material.dart, which Flutter
// 3.50 deprecates project-wide (31 pre-existing infos) in favour of
// package:material_ui, a package this app does not depend on. This file
// follows the existing codebase convention until the project migrates,
// and the ignore below keeps the scoped analyze at zero new issues.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../app.dart';
import '../models/browser_step.dart';
import '../providers/browser_provider.dart';
import '../services/browser_control/domain_verifier.dart';

/// Full browser UI: address bar with a security indicator, multi-tab bar,
/// navigation toolbar, WebView, agent panel, and saved-logins entry point.
///
/// Follows the app's Material 3 style via [AppColors] and the ambient
/// theme built in lib/app.dart.
class BrowserScreen extends StatefulWidget {
  const BrowserScreen({super.key});

  @override
  State<BrowserScreen> createState() => _BrowserScreenState();
}

class _BrowserScreenState extends State<BrowserScreen> {
  final TextEditingController _urlController = TextEditingController();
  final FocusNode _urlFocusNode = FocusNode();
  final TextEditingController _goalController = TextEditingController();
  bool _showAgentPanel = false;
  String? _lastSyncedUrl;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<BrowserProvider>().init();
    });
  }

  @override
  void dispose() {
    _urlController.dispose();
    _urlFocusNode.dispose();
    _goalController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<BrowserProvider>();
    final currentUrl = provider.currentUrl;
    if (!_urlFocusNode.hasFocus && _lastSyncedUrl != currentUrl) {
      _lastSyncedUrl = currentUrl;
      _urlController.text = currentUrl;
      _urlController.selection = TextSelection.collapsed(
        offset: _urlController.text.length,
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Browser'),
        actions: [
          IconButton(
            icon: const Icon(Icons.key),
            tooltip: 'Fill saved login',
            onPressed: provider.isInitialized && !provider.isAgentRunning
                ? () => context.read<BrowserProvider>().fillSavedLogin()
                : null,
          ),
          IconButton(
            icon: const Icon(Icons.manage_accounts),
            tooltip: 'Saved logins',
            onPressed: () => _showSavedLogins(context),
          ),
          IconButton(
            icon: Icon(
              _showAgentPanel
                  ? Icons.smart_toy
                  : Icons.smart_toy_outlined,
            ),
            tooltip: 'Agent panel',
            onPressed: () {
              setState(() => _showAgentPanel = !_showAgentPanel);
            },
          ),
        ],
      ),
      body: Column(
        children: [
          _buildAddressBar(context, provider),
          _buildTabBar(context, provider),
          _buildToolbar(context, provider),
          if (provider.blockedMessage != null)
            _buildBanner(
              context,
              provider.blockedMessage!,
              AppColors.statusAmber,
              Icons.block,
              () => context.read<BrowserProvider>().clearBlockedMessage(),
            ),
          if (provider.errorMessage != null)
            _buildBanner(
              context,
              provider.errorMessage!,
              AppColors.statusRed,
              Icons.error_outline,
              () => context.read<BrowserProvider>().clearErrorMessage(),
            ),
          if (provider.lastDownloadPath != null)
            _buildBanner(
              context,
              'Download saved: ${provider.lastDownloadPath!}',
              AppColors.statusGreen,
              Icons.download_done,
              () => context.read<BrowserProvider>().clearLastDownload(),
            ),
          if (provider.isLoading) const LinearProgressIndicator(),
          Expanded(child: _buildWebView(provider)),
          if (_showAgentPanel) _buildAgentPanel(context, provider),
        ],
      ),
    );
  }

  Widget _buildAddressBar(BuildContext context, BrowserProvider provider) {
    final verdict = provider.currentVerdict;
    final safety = verdict?.safety ?? DomainSafety.safe;
    final IconData icon;
    final Color color;
    switch (safety) {
      case DomainSafety.safe:
        icon = Icons.lock;
        color = AppColors.statusGreen;
      case DomainSafety.warn:
        icon = Icons.warning_amber;
        color = AppColors.statusAmber;
      case DomainSafety.blocked:
        icon = Icons.block;
        color = AppColors.statusRed;
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Row(
        children: [
          Tooltip(
            message: verdict?.reason ?? 'Secure connection',
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _urlController,
              focusNode: _urlFocusNode,
              decoration: InputDecoration(
                hintText: 'Search or enter a URL',
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                suffixIcon: IconButton(
                  icon: const Icon(Icons.close, size: 18),
                  tooltip: 'Clear',
                  onPressed: () {
                    _urlController.clear();
                    _urlFocusNode.requestFocus();
                  },
                ),
              ),
              textInputAction: TextInputAction.go,
              onSubmitted: (value) {
                _urlFocusNode.unfocus();
                context.read<BrowserProvider>().navigateTo(value);
              },
            ),
          ),
          const SizedBox(width: 8),
          FilledButton(
            onPressed: () {
              _urlFocusNode.unfocus();
              context
                  .read<BrowserProvider>()
                  .navigateTo(_urlController.text);
            },
            child: const Text('Go'),
          ),
        ],
      ),
    );
  }

  Widget _buildTabBar(BuildContext context, BrowserProvider provider) {
    return SizedBox(
      height: 44,
      child: Row(
        children: [
          Expanded(
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              itemCount: provider.tabs.length,
              itemBuilder: (context, index) {
                final tab = provider.tabs[index];
                final selected = tab.id == provider.activeTabId;
                final label = tab.title.isNotEmpty
                    ? tab.title
                    : tab.displayHost;
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: InputChip(
                    label: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 140),
                      child: Text(
                        label,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    selected: selected,
                    onPressed: selected
                        ? null
                        : () => context
                            .read<BrowserProvider>()
                            .switchTab(tab.id),
                    onDeleted: () => context
                        .read<BrowserProvider>()
                        .closeTab(tab.id),
                  ),
                );
              },
            ),
          ),
          IconButton(
            icon: const Icon(Icons.add),
            tooltip: 'New tab',
            onPressed: () => context.read<BrowserProvider>().newTab(),
          ),
        ],
      ),
    );
  }

  Widget _buildToolbar(BuildContext context, BrowserProvider provider) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back),
            tooltip: 'Back',
            onPressed: provider.isInitialized
                ? () => context.read<BrowserProvider>().goBack()
                : null,
          ),
          IconButton(
            icon: const Icon(Icons.arrow_forward),
            tooltip: 'Forward',
            onPressed: provider.isInitialized
                ? () => context.read<BrowserProvider>().goForward()
                : null,
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Reload',
            onPressed: provider.isInitialized
                ? () => context.read<BrowserProvider>().reload()
                : null,
          ),
          const Spacer(),
          Text(
            '${provider.tabs.length} tab${provider.tabs.length == 1 ? '' : 's'}',
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(width: 12),
        ],
      ),
    );
  }

  Widget _buildBanner(
    BuildContext context,
    String message,
    Color color,
    IconData icon,
    VoidCallback onDismiss,
  ) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: color.withAlpha(30),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color.withAlpha(120)),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: [
              Icon(icon, color: color, size: 20),
              const SizedBox(width: 8),
              Expanded(child: Text(message)),
              IconButton(
                icon: const Icon(Icons.close, size: 18),
                tooltip: 'Dismiss',
                onPressed: onDismiss,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildWebView(BrowserProvider provider) {
    final controller = provider.engine.controller;
    if (!provider.isInitialized || controller == null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 16),
            Text(
              provider.errorMessage ?? 'Starting browser...',
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    }
    return WebViewWidget(controller: controller);
  }

  Widget _buildAgentPanel(BuildContext context, BrowserProvider provider) {
    final result = provider.lastPlanResult;
    final pending = provider.pendingApproval;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(
            color: Theme.of(context).colorScheme.outline,
          ),
        ),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 320),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Agent',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _goalController,
                      decoration: const InputDecoration(
                        hintText: 'Goal, e.g. go to example.com',
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                      ),
                      textInputAction: TextInputAction.go,
                      onSubmitted: (_) => _runGoal(context),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed:
                        provider.isAgentRunning || !provider.isInitialized
                            ? null
                            : () => _runGoal(context),
                    child: const Text('Run'),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: provider.isAgentRunning
                        ? () =>
                            context.read<BrowserProvider>().stopAgent()
                        : null,
                    child: const Text('Stop'),
                  ),
                ],
              ),
              if (provider.isAgentRunning) ...[
                const SizedBox(height: 8),
                const LinearProgressIndicator(),
                const SizedBox(height: 4),
                const Text('Agent is running...'),
              ],
              if (pending != null) ...[
                const SizedBox(height: 12),
                _buildApprovalCard(context, provider, pending),
              ],
              if (result != null) ...[
                const SizedBox(height: 12),
                Text(
                  result.summary,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: 8),
                ...result.results.map(_buildStepResultRow),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildApprovalCard(
    BuildContext context,
    BrowserProvider provider,
    PendingApproval pending,
  ) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Row(
              children: [
                Icon(Icons.shield, color: AppColors.statusAmber),
                SizedBox(width: 8),
                Text(
                  'Approval needed',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(pending.step.label),
            const SizedBox(height: 4),
            Text(
              pending.reason,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => context
                      .read<BrowserProvider>()
                      .resolvePendingApproval(false),
                  child: const Text('Reject'),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: () => context
                      .read<BrowserProvider>()
                      .resolvePendingApproval(true),
                  child: const Text('Approve'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStepResultRow(BrowserStepResult result) {
    final IconData icon;
    final Color color;
    switch (result.status) {
      case BrowserStepStatus.completed:
        icon = Icons.check_circle;
        color = AppColors.statusGreen;
      case BrowserStepStatus.refused:
        icon = Icons.block;
        color = AppColors.statusAmber;
      case BrowserStepStatus.failed:
        icon = Icons.error;
        color = AppColors.statusRed;
      case BrowserStepStatus.skipped:
        icon = Icons.skip_next;
        color = AppColors.statusGrey;
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '${result.stepIndex + 1}. ${result.message}',
            ),
          ),
        ],
      ),
    );
  }

  void _runGoal(BuildContext context) {
    final goal = _goalController.text.trim();
    if (goal.isEmpty) return;
    FocusScope.of(context).unfocus();
    context.read<BrowserProvider>().runGoal(goal);
  }

  Future<void> _showSavedLogins(BuildContext context) async {
    final provider = context.read<BrowserProvider>();
    final domains = await provider.savedLoginDomains();
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Saved logins'),
          content: SizedBox(
            width: double.maxFinite,
            child: domains.isEmpty
                ? const Text(
                    'No saved logins yet. Save one for the current page '
                    'from the button below.',
                  )
                : ListView.builder(
                    shrinkWrap: true,
                    itemCount: domains.length,
                    itemBuilder: (itemContext, index) {
                      final domain = domains[index];
                      return ListTile(
                        leading: const Icon(Icons.key),
                        title: Text(domain),
                        trailing: IconButton(
                          icon: const Icon(Icons.delete),
                          tooltip: 'Delete login',
                          onPressed: () async {
                            await provider.deleteSavedLogin(domain);
                            if (!dialogContext.mounted) return;
                            Navigator.of(dialogContext).pop();
                            if (context.mounted) _showSavedLogins(context);
                          },
                        ),
                      );
                    },
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Close'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.of(dialogContext).pop();
                _showSaveLoginDialog(context);
              },
              child: const Text('Save for this page'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _showSaveLoginDialog(BuildContext context) async {
    final provider = context.read<BrowserProvider>();
    final usernameController = TextEditingController();
    final passwordController = TextEditingController();
    var saveError = '';
    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Save login'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Saved under the current page domain in secure '
                    'storage. Card numbers are never saved.',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: usernameController,
                    decoration: const InputDecoration(
                      labelText: 'Username or email',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: passwordController,
                    decoration: const InputDecoration(
                      labelText: 'Password',
                    ),
                    obscureText: true,
                  ),
                  if (saveError.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(
                      saveError,
                      style: const TextStyle(color: AppColors.statusRed),
                    ),
                  ],
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () async {
                    try {
                      await provider.saveLoginForCurrentPage(
                        username: usernameController.text,
                        password: passwordController.text,
                      );
                      if (dialogContext.mounted) {
                        Navigator.of(dialogContext).pop();
                      }
                    } on ArgumentError catch (e) {
                      setDialogState(() {
                        saveError = e.message.toString();
                      });
                    }
                  },
                  child: const Text('Save'),
                ),
              ],
            );
          },
        );
      },
    );
    usernameController.dispose();
    passwordController.dispose();
  }
}
