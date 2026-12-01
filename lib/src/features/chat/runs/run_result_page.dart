import 'package:material_ui/material_ui.dart';

import '../../../network/api.dart';
import 'run_timeline.dart';

class RunResultPage extends StatefulWidget {
  const RunResultPage({
    super.key,
    required this.api,
    required this.sessionId,
    required this.runId,
    required this.title,
    this.piSessionId,
    this.summary,
    this.onOpenSession,
  });

  final MuseApi api;
  final String sessionId;
  final String runId;
  final String title;
  final String? piSessionId;
  final String? summary;
  final VoidCallback? onOpenSession;

  @override
  State<RunResultPage> createState() => _RunResultPageState();
}

class _RunResultPageState extends State<RunResultPage> {
  late Future<Json> _result = _load();

  Future<Json> _load() async {
    final query = {'sessionId': widget.sessionId};
    Future<void> verifySession() async {
      if (widget.piSessionId == null) return;
      final session = await widget.api.get('/api/conversation', query: query);
      if (session['piSessionId'] != widget.piSessionId) {
        throw const ApiException(404);
      }
    }

    await verifySession();
    final result = await widget.api.get(
      '/api/runs/status',
      query: {...query, 'runId': widget.runId},
    );
    await verifySession();
    return result;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('执行详情')),
    body: FutureBuilder(
      future: _result,
      builder: (context, snapshot) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(widget.title, style: Theme.of(context).textTheme.titleLarge),
          if (widget.summary case final String summary) Text(summary),
          if (snapshot.connectionState != ConnectionState.done)
            const LinearProgressIndicator()
          else if (snapshot.error case ApiException(status: 404))
            const Text('原执行记录已不可用')
          else if (snapshot.hasError)
            TextButton(
              onPressed: () => setState(() => _result = _load()),
              child: const Text('读取失败，点此重试'),
            )
          else if (snapshot.data case final data?) ...[
            if (data['status'] case {'label': final String label}) Text(label),
            if (data['result'] case final String result) SelectableText(result),
            if (data['status'] case final Json run)
              ...buildRunTimeline(
                context,
                [run],
                stepsOf: (run) => (run['steps'] as List? ?? const [])
                    .whereType<Json>()
                    .toList(),
              ),
          ],
          if (widget.onOpenSession case final action?)
            TextButton(onPressed: action, child: const Text('打开所属会话')),
        ],
      ),
    ),
  );
}
