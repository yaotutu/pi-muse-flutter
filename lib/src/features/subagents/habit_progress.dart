import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../network/api.dart';

class HabitProgress extends StatefulWidget {
  const HabitProgress({
    super.key,
    required this.api,
    required this.path,
    required this.reload,
  });

  final MuseApi api;
  final String path;
  final Future<bool> Function() reload;

  @override
  State<HabitProgress> createState() => _HabitProgressState();
}

class _HabitProgressState extends State<HabitProgress> {
  final _overviewState = ValueNotifier<Json?>(null);
  Json? get _overview => _overviewState.value;
  bool _busy = false;
  String? _error;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    _poll?.cancel();
    _overviewState.dispose();
    super.dispose();
  }

  Future<void> _refresh({
    bool reconcile = false,
    bool afterWrite = false,
  }) async {
    if (_busy) return;
    _poll?.cancel();
    final previous = _overview?['lastRunAt'];
    final wasRunning = _overview?['running'] == true;
    setState(() => _busy = true);
    try {
      final next = await widget.api.get(widget.path);
      if (!mounted) return;
      _overviewState.value = next;
      final running = next['running'] == true;
      _error = reconcile && !running && next['lastRunAt'] == previous
          ? '未确认归纳结果，请核对待处理数量后重试。'
          : null;
      if (running) {
        _poll = Timer(const Duration(seconds: 2), _refresh);
      } else if (afterWrite ||
          wasRunning ||
          (previous != null && previous != next['lastRunAt'])) {
        await widget.reload();
      }
    } catch (_) {
      _error = '无法读取归纳进度，请刷新。';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _consolidate() async {
    if (_busy ||
        _error != null ||
        _overview?['running'] == true ||
        (_overview?['unconsolidatedCount'] as int? ?? 0) == 0) {
      return;
    }
    setState(() => _busy = true);
    var reconcile = false;
    try {
      // POST 的快照可能仍标记为 running，完成状态以 GET 为准。
      await widget.api.post('${widget.path}/consolidate', {});
    } catch (error) {
      reconcile =
          error is! ApiException ||
          error.writeOutcomeUnknown ||
          error.code != 'BUSY';
    } finally {
      if (mounted) {
        _busy = false;
        await _refresh(reconcile: reconcile, afterWrite: true);
      }
    }
  }

  void _openPreview() {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => ValueListenableBuilder<Json?>(
        valueListenable: _overviewState,
        builder: (context, overview, _) => _PendingFeedbackDialog(
          count: overview?['unconsolidatedCount'] as int? ?? 0,
          samples: (overview?['pendingSignals'] as List? ?? const [])
              .cast<Json>(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final overview = _overview;
    final count = overview?['unconsolidatedCount'] as int?;
    final running = overview?['running'] == true;
    final lastStatus = switch (overview?['lastRunStatus']) {
      'succeeded' => '成功',
      'failed' => '失败',
      'skipped' => '已跳过',
      'cancelled' => '已取消',
      _ => null,
    };
    final timestamp = DateTime.tryParse(
      overview?['lastRunAt'] as String? ?? '',
    )?.toLocal();
    final l10n = MaterialLocalizations.of(context);
    final time = timestamp == null
        ? ''
        : ' · ${l10n.formatShortDate(timestamp)} ${l10n.formatTimeOfDay(TimeOfDay.fromDateTime(timestamp))}';
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (count != null)
            TextButton.icon(
              onPressed: _openPreview,
              icon: const Icon(Icons.preview_outlined),
              label: Text('待归纳反馈 $count 条'),
            ),
          if (overview != null)
            Text(lastStatus == null ? '暂无归纳记录' : '最近归纳：$lastStatus$time'),
          if (running) const Text('正在归纳…'),
          if (_error case final message?) Text(message),
          Wrap(
            spacing: 8,
            children: [
              FilledButton.tonal(
                onPressed:
                    _busy ||
                        running ||
                        _error != null ||
                        count == null ||
                        count == 0
                    ? null
                    : _consolidate,
                child: Text(_busy && !running ? '处理中…' : '立即归纳'),
              ),
              TextButton(
                onPressed: _busy ? null : _refresh,
                child: const Text('刷新进度'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PendingFeedbackDialog extends StatelessWidget {
  const _PendingFeedbackDialog({required this.count, required this.samples});

  final int count;
  final List<Json> samples;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('待归纳反馈'),
    scrollable: true,
    content: SizedBox(
      width: 480,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (count == 0)
            const Text('暂无待归纳反馈')
          else
            Text('已展示 ${samples.length} 条，共 $count 条'),
          for (final sample in samples) ...[
            const Divider(height: 24),
            _FeedbackSample(sample: sample),
          ],
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('关闭'),
      ),
    ],
  );
}

class _FeedbackSample extends StatelessWidget {
  const _FeedbackSample({required this.sample});

  final Json sample;

  @override
  Widget build(BuildContext context) {
    final comments = (sample['comments'] as List).cast<String>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SelectableText(sample['summary'] as String),
        Wrap(
          spacing: 12,
          children: [
            if (sample['reaction'] == 'like') const Text('已点赞'),
            if (sample['reaction'] == 'dislike') const Text('已点踩'),
            if (sample['saved'] == true) const Text('已收藏'),
          ],
        ),
        if (comments.isNotEmpty) ...[
          const SizedBox(height: 8),
          const Text('评论'),
          for (final comment in comments)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: SelectableText(comment),
            ),
        ],
        if (sample['commentsTruncated'] == true) const Text('部分评论内容已省略'),
      ],
    );
  }
}
