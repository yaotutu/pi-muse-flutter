import '../../shared/workspace_events.dart';
import '../../network/api.dart';

bool isHealthRefreshEvent(WorkspaceEvent event) =>
    event.name == 'health_updated' || event.name == 'ready';

const healthUncertainMessage = '操作结果未确认。请检查服务端当前记录，再决定是否重试。';

enum HealthWrite { saved, uncertain }

bool isHealthRecordConflict(Object error) =>
    error is ApiException &&
    error.status == 409 &&
    error.code == 'HEALTH_RECORD_CONFLICT';

enum HealthKind {
  body('身体'),
  diet('饮食'),
  exercise('运动'),
  sleep('睡眠'),
  water('饮水'),
  medication('用药'),
  symptom('症状'),
  chronic('慢性状况');

  const HealthKind(this.label);
  final String label;
}

class HealthRecord {
  HealthRecord.fromJson(Json json)
    : id = json['id'] as String,
      version = json['version'] as int,
      kind = HealthKind.values.byName(json['kind'] as String),
      title = json['title'] as String,
      occurredAt = DateTime.parse(json['occurredAt'] as String),
      details = Map.unmodifiable(json['details'] as Json);

  final String id;
  final int version;
  final HealthKind kind;
  final String title;
  final DateTime occurredAt;
  final Json details;
}

/// 健康数据由服务端保存。客户端不持久化档案和记录。
class HealthClient {
  HealthClient(this._api);

  final MuseApi _api;
  static const _profile = '/api/health/profile';
  static const _records = '/api/health/records';
  String _record(String id) => '$_records/${Uri.encodeComponent(id)}';

  Future<Json> profile() => _api.get(_profile);
  Future<Json> updateProfile(Json changes) => _api.patch(_profile, changes);

  Future<List<HealthRecord>> records(
    HealthKind? kind, {
    String? from,
    String? to,
  }) async {
    final json = await _api.get(
      _records,
      query: {if (kind != null) 'kind': kind.name, 'from': ?from, 'to': ?to},
    );
    return (json['records'] as List)
        .map((entry) => HealthRecord.fromJson(entry as Json))
        .toList(growable: false);
  }

  Future<HealthRecord> record(String id) async =>
      HealthRecord.fromJson(await _api.get(_record(id)));

  Future<HealthRecord> saveRecord({
    HealthRecord? original,
    required HealthKind kind,
    required String title,
    required DateTime occurredAt,
    required Json details,
  }) async {
    final body = <String, dynamic>{
      if (original == null) 'kind': kind.name,
      if (original != null) 'expectedVersion': original.version,
      'title': title,
      'occurredAt': occurredAt.toUtc().toIso8601String(),
      'details': details,
    };
    return HealthRecord.fromJson(
      original == null
          ? await _api.post(_records, body)
          : await _api.patch(_record(original.id), body),
    );
  }

  Future<void> deleteRecord(String id) => _api.deleteNoContent(_record(id));
}
