import 'package:material_ui/material_ui.dart';

import '../features/app-update/app_update.dart';
import '../features/app-update/app_update_sheet.dart';
import '../features/appearance/appearance.dart';
import '../features/appearance/appearance_page.dart';
import '../features/mcp/mcp_page.dart';
import '../features/memory/assistant_profile_page.dart';
import '../features/sms-sync/sms_sync.dart';
import '../features/sms-sync/sms_sync_page.dart';
import '../features/subagents/subagents_page.dart';
import '../features/subagents/subagents_client.dart';
import '../network/api.dart';
import 'adaptive_layout.dart';

enum SettingsSection {
  appearance,
  connection,
  mcp,
  subagents,
  assistant,
  smsSync,
  updates,
  schedules,
}

typedef _SettingsEntry = ({
  SettingsSection section,
  IconData icon,
  String label,
  WidgetBuilder builder,
  bool enabled,
});

class SettingsPage extends StatelessWidget {
  const SettingsPage({
    super.key,
    required this.layout,
    required this.selected,
    required this.onSelected,
    required this.api,
    required this.connectionExpired,
    required this.connectionUsesHttp,
    required this.connectionBuilder,
    required this.appearance,
    required this.updates,
    this.schedulesBuilder,
    this.onOpenBrowser,
  });

  final WorkspaceLayout layout;
  final SettingsSection selected;
  final ValueChanged<SettingsSection> onSelected;
  final MuseApi api;
  final bool connectionExpired;
  final bool connectionUsesHttp;
  final WidgetBuilder connectionBuilder;
  final AppearanceSettings appearance;
  final AppUpdateController? updates;
  final WidgetBuilder? schedulesBuilder;
  final VoidCallback? onOpenBrowser;

  List<_SettingsEntry> get _entries => [
    (
      section: SettingsSection.appearance,
      icon: Icons.palette_outlined,
      label: '外观',
      builder: (_) => AppearancePage(settings: appearance),
      enabled: true,
    ),
    (
      section: SettingsSection.connection,
      icon: Icons.dns_outlined,
      label: '服务器连接',
      builder: connectionBuilder,
      enabled: true,
    ),
    (
      section: SettingsSection.mcp,
      icon: Icons.extension_outlined,
      label: 'MCP 服务',
      builder: (_) => McpPage(api: api),
      enabled: !connectionExpired,
    ),
    (
      section: SettingsSection.subagents,
      icon: Icons.smart_toy_outlined,
      label: 'Subagent',
      builder: (_) => SubagentsPage(api: api),
      enabled: !connectionExpired,
    ),
    (
      section: SettingsSection.assistant,
      icon: Icons.psychology_outlined,
      label: '助手',
      builder: (_) => AssistantPage(api: api),
      enabled: !connectionExpired,
    ),
    if (SmsSync.supported)
      (
        section: SettingsSection.smsSync,
        icon: Icons.sms_outlined,
        label: '短信同步',
        builder: (_) => SmsSyncPage(
          connectionUsesHttp: connectionUsesHttp,
          onEnabled: () async {
            await SubagentsClient(api).setEnabled('sms', true);
          },
        ),
        enabled: true,
      ),
    if (schedulesBuilder case final build?)
      (
        section: SettingsSection.schedules,
        icon: Icons.schedule_outlined,
        label: '定时任务',
        builder: (context) => Scaffold(
          appBar: AppBar(title: const Text('定时任务')),
          body: SafeArea(top: false, child: build(context)),
        ),
        enabled: !connectionExpired,
      ),
    if (updates case final controller?)
      (
        section: SettingsSection.updates,
        icon: Icons.system_update_outlined,
        label: '应用更新',
        builder: (_) => AppUpdateSheet(controller: controller),
        enabled: true,
      ),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final split = layout.useSplitPane;
    final entries = _entries;
    final active = entries.firstWhere(
      (entry) => entry.section == selected && entry.enabled,
      orElse: () => entries.first,
    );
    final groups = {
      if (schedulesBuilder != null || onOpenBrowser != null)
        '工具': entries
            .where((entry) => entry.section == SettingsSection.schedules)
            .toList(),
      '设置': entries
          .where((entry) => entry.section != SettingsSection.schedules)
          .toList(),
    };
    final menuList = ListView(
      padding: EdgeInsets.fromLTRB(split ? 8 : 16, 8, split ? 8 : 16, 16),
      children: [
        for (final group in groups.entries) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
            child: Semantics(
              header: true,
              child: Text(
                group.key,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ),
          ),
          Material(
            color: split ? colors.surface : colors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(24),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (group.key == '工具' && onOpenBrowser != null)
                  ListTile(
                    leading: const Icon(Icons.language),
                    title: const Text('共享浏览器'),
                    onTap: onOpenBrowser,
                  ),
                for (final (index, entry) in group.value.indexed) ...[
                  if (!split && index > 0)
                    const Divider(height: 1, indent: 16, endIndent: 16),
                  ListTile(
                    shape: split ? const StadiumBorder() : null,
                    leading: Icon(entry.icon),
                    title: Text(entry.label),
                    subtitle: entry.enabled ? null : const Text('服务器连接已失效'),
                    enabled: entry.enabled,
                    selected: split && active.section == entry.section,
                    selectedColor: colors.onSecondaryContainer,
                    selectedTileColor: colors.secondaryContainer,
                    trailing: split || !entry.enabled
                        ? null
                        : const Icon(Icons.chevron_right),
                    onTap: !entry.enabled
                        ? null
                        : () {
                            if (split) {
                              onSelected(entry.section);
                            } else {
                              Navigator.of(context).push<void>(
                                MaterialPageRoute(builder: entry.builder),
                              );
                            }
                          },
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
      ],
    );

    final master = Scaffold(
      appBar: AppBar(automaticallyImplyLeading: false, title: const Text('更多')),
      body: SafeArea(
        top: false,
        child: split
            ? menuList
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: menuList,
                ),
              ),
      ),
    );

    return AdaptiveListDetail(
      split: split,
      masterWidth: layout.masterPaneWidth,
      master: master,
      detail: KeyedSubtree(
        key: ValueKey(active.section),
        child: Builder(builder: active.builder),
      ),
    );
  }
}
