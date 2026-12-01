import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../network/api.dart';
import '../../../shared/workspace_events.dart';
import '../chat_controller.dart';
import 'execution_display.dart';
import 'run_result_page.dart';

class SessionSchedulesTab extends StatefulWidget {
  const SessionSchedulesTab({
    super.key,
    required this.chat,
    this.sessionId,
    this.onOpenAgenda,
    this.onOpenSession,
  });

  final ChatController chat;
  final String? sessionId;
  final ValueChanged<String>? onOpenAgenda;
  final ValueChanged<String>? onOpenSession;

  @override
  State<SessionSchedulesTab> createState() => SessionSchedulesTabState();
}

class SessionSchedulesTabState extends State<SessionSchedulesTab>
    with AutomaticKeepAliveClientMixin {
  List<Json> _jobs = const [];
  bool _loading = false;
  bool _failed = false;
  bool _loaded = false;
  bool _wasSynced = false;
  int _request = 0;
  StreamSubscription<WorkspaceEvent>? _events;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    widget.chat.addListener(_onChange);
    _events = widget.chat.workspaceEvents.listen((event) {
      if (event.name == 'schedules_updated' ||
          (widget.sessionId == null &&
              (event.name == 'agenda_updated' ||
                  event.name == 'subagent_updated'))) {
        unawaited(_load());
      }
    });
    _onChange();
  }

  @override
  void dispose() {
    widget.chat.removeListener(_onChange);
    unawaited(_events?.cancel());
    super.dispose();
  }

  void _onChange() {
    if (!widget.chat.synchronized) {
      if (_wasSynced) {
        _request++;
        setState(() {
          _wasSynced = false;
          _loading = false;
        });
      }
      return;
    }
    if (_wasSynced) return;
    _wasSynced = true;
    unawaited(_load());
  }

  Future<void> _load() async {
    if (!widget.chat.synchronized) return;
    final request = ++_request;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final result = await widget.chat.readExecution(
        widget.sessionId == null ? '/api/schedules' : '/api/jobs',
        query: {'sessionId': ?widget.sessionId},
      );
      if (!mounted || request != _request) return;
      setState(() {
        _jobs = [
          ...((result['jobs'] as List? ?? const []).cast<Json>()),
          ...((result['managed'] as List? ?? const []).cast<Json>()),
        ];
        _loaded = true;
      });
    } catch (_) {
      if (mounted && request == _request) setState(() => _failed = true);
    } finally {
      if (mounted && request == _request) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return ListenableBuilder(
      listenable: widget.chat,
      builder: (context, _) {
        if (!widget.chat.synchronized) {
          return const Center(child: Text('会话状态待同步'));
        }
        final hasItems = _jobs.isNotEmpty;
        return RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: [
              if (_loading) const LinearProgressIndicator(),
              if (_failed && !hasItems)
                TextButton(onPressed: _load, child: const Text('读取失败，点此重试'))
              else if (_loaded && !hasItems && !_loading)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 36,
                    horizontal: 12,
                  ),
                  child: Column(
                    children: [
                      Icon(
                        Icons.schedule_outlined,
                        size: 36,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        '暂无定时任务',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '在聊天中让助手设置的一次性或每日定时任务都会归集在这里。',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              for (final job in _jobs) _buildJobCard(job),
              if (_failed && hasItems)
                TextButton(onPressed: _load, child: const Text('刷新失败，点此重试')),
            ],
          ),
        );
      },
    );
  }

  Future<void> _editUserJob(Json job) async {
    var prompt = job['prompt'] as String;
    var time = job['at'] as String;
    final updates = await showDialog<Json>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('编辑定时任务'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                initialValue: prompt,
                maxLength: 2000,
                onChanged: (value) => prompt = value,
                decoration: const InputDecoration(labelText: '任务内容'),
              ),
              TextFormField(
                initialValue: time,
                onChanged: (value) => time = value,
                decoration: InputDecoration(
                  labelText: job['daily'] == true
                      ? '每日时刻（HH:mm）'
                      : '执行时刻（带时区的 ISO 8601）',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, <String, dynamic>{
              'prompt': prompt,
              'at': time,
            }),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    if (!mounted || updates == null) return;
    try {
      await widget.chat.api.patch(
        '/api/jobs/${Uri.encodeComponent(job['id'] as String)}',
        updates,
      );
      if (mounted) await _load();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('修改失败，请检查任务内容和时间')));
      }
    }
  }

  Widget _buildJobCard(Json job) {
    final title =
        executionText(job['title']) ?? executionText(job['prompt']) ?? '定时任务';
    final status = executionText(job['status']);
    if (job['source'] == 'system') {
      final lastRun = job['lastRun'] as Json?;
      final lastRunAt = _formatScheduleTime(lastRun?['at']);
      final runStatus = executionText(lastRun?['status']);
      return _ScheduleItemCard(
        title: title,
        status: null,
        subtitle: job['enabled'] == true ? '系统 · 只读 · 已启用' : '系统 · 只读 · 已停用',
        detail: [
          ?executionText(job['description']),
          if (lastRunAt != null)
            '最近执行 $lastRunAt · ${_scheduleStatusLabel(runStatus == 'completed' ? 'succeeded' : runStatus)}',
        ].join('\n'),
      );
    }
    if (job['source'] == 'agenda') {
      final itemId = job['itemId'] as String;
      final when = _formatScheduleTime(job['fireAt']);
      return _ScheduleItemCard(
        title: title,
        status: switch (status) {
          'pending' => 'scheduled',
          'triggered' => 'succeeded',
          _ => 'cancelled',
        },
        subtitle: '来自日程 · $when',
        action: job['access'] == 'open_source' && widget.onOpenAgenda != null
            ? TextButton(
                onPressed: () => widget.onOpenAgenda!(itemId),
                child: const Text('打开日程'),
              )
            : null,
      );
    }
    final at = executionText(job['at']);
    final daily = job['daily'] == true;
    final nextRunAt = _formatScheduleTime(job['nextRunAt']);
    final scheduleParts = <String>[
      if (at != null) daily ? '每天 $at' : '单次 ${_formatScheduleTime(at) ?? at}',
      if ((status == 'scheduled' || status == 'queued') && nextRunAt != null)
        '下次 $nextRunAt',
    ];
    final error = executionText(job['error']);
    final lastResult = executionText(job['lastResult']);
    return _ScheduleItemCard(
      title: title,
      status: status,
      subtitle: ['用户创建', ...scheduleParts].join(' · '),
      detail: error ?? lastResult,
      detailIsError: error != null,
      action: Wrap(
        children: [
          if (job['access'] == 'editable')
            TextButton(
              onPressed: () => _editUserJob(job),
              child: const Text('编辑'),
            ),
          if ((job['originSessionId'], job['lastRunId']) case (
            final String sessionId,
            final String runId,
          ))
            TextButton(
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (_) => RunResultPage(
                    api: widget.chat.api,
                    sessionId: sessionId,
                    runId: runId,
                    title: title,
                    summary: error,
                    onOpenSession: widget.onOpenSession == null
                        ? null
                        : () => widget.onOpenSession!(sessionId),
                  ),
                ),
              ),
              child: const Text('查看最近执行'),
            ),
          if (widget.onOpenSession != null && job['originSessionId'] is String)
            TextButton(
              onPressed: () =>
                  widget.onOpenSession!(job['originSessionId'] as String),
              child: const Text('打开所属会话'),
            ),
        ],
      ),
    );
  }
}

class _ScheduleItemCard extends StatelessWidget {
  const _ScheduleItemCard({
    required this.title,
    required this.status,
    this.subtitle,
    this.detail,
    this.detailIsError = false,
    this.action,
  });

  final String title;
  final String? status;
  final String? subtitle;
  final String? detail;
  final bool detailIsError;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final statusLabel = _scheduleStatusLabel(status);
    final badgeBg = switch (status) {
      'running' || 'scheduled' || 'queued' => colors.primaryContainer,
      'failed' => colors.errorContainer,
      _ => colors.surfaceContainerHighest,
    };
    final badgeFg = switch (status) {
      'running' || 'scheduled' || 'queued' => colors.onPrimaryContainer,
      'failed' => colors.onErrorContainer,
      _ => colors.onSurfaceVariant,
    };
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(
              Icons.schedule_outlined,
              size: 18,
              color: colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    if (status != null) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: badgeBg,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          statusLabel,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: badgeFg,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    subtitle!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
                if (detail != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    detail!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: detailIsError
                          ? colors.error
                          : colors.onSurfaceVariant,
                    ),
                  ),
                ],
                ?action,
              ],
            ),
          ),
        ],
      ),
    );
  }
}

String _scheduleStatusLabel(Object? status) => switch (status) {
  'scheduled' => '已排期',
  'running' => '执行中',
  'paused' => '已暂停',
  'succeeded' => '已完成',
  'failed' => '失败',
  'cancelled' => '已取消',
  'queued' => '排队中',
  _ => executionStatus(status),
};

String? _formatScheduleTime(Object? raw) {
  if (raw is! String || raw.isEmpty) return null;
  final parsed = DateTime.tryParse(raw)?.toLocal();
  if (parsed == null) return raw;
  String two(int value) => value.toString().padLeft(2, '0');
  return '${two(parsed.month)}-${two(parsed.day)} '
      '${two(parsed.hour)}:${two(parsed.minute)}';
}
