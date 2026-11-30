import '../../network/api.dart';

class BrowserClient {
  const BrowserClient(this.api);

  final MuseApi api;

  Future<({bool enabled, String? handoffReason})> status() async {
    final response = await api.get('/api/browser/status');
    final enabled = response['enabled'];
    final handoff = response['handoff'];
    if (enabled is! bool ||
        (handoff != null &&
            (handoff is! Json || handoff['reason'] is! String))) {
      throw const ApiException(502);
    }
    return (
      enabled: enabled && response['viewerPath'] == '/browser',
      handoffReason: handoff is Json ? handoff['reason'] as String : null,
    );
  }

  Future<Uri> launchUri() async {
    final response = await api.post('/api/browser/viewer-ticket');
    final raw = response['launchPath'];
    // 只把服务端的一次性票据交给系统浏览器，地址始终来自当前连接。
    final match = raw is String
        ? RegExp(r'^/browser/launch\?ticket=([A-Za-z0-9_-]+)$').firstMatch(raw)
        : null;
    if (match == null) throw const ApiException(502);
    return api.origin.replace(
      path: '/browser/launch',
      queryParameters: {'ticket': match[1]!},
    );
  }
}
