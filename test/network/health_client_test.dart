import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pi_muse_flutter/src/features/health/health_client.dart';
import 'package:pi_muse_flutter/src/network/api.dart';

const _records = '/api/health/records';

void main() {
  test('write outcomes distinguish only explicit rejections', () {
    for (final status in [400, 401, 404, 409, 422]) {
      expect(
        isWriteOutcomeUnknown(ApiException(status)),
        isFalse,
        reason: '$status',
      );
    }
    for (final status in [0, 302, 408, 500, 502]) {
      expect(
        isWriteOutcomeUnknown(ApiException(status)),
        isTrue,
        reason: '$status',
      );
    }
    expect(isWriteOutcomeUnknown(const FormatException()), isTrue);
  });

  test('create omits a version and edit sends the original version', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final writes = <(String, String, Json)>[];
    final occurredAt = DateTime.utc(2026, 11, 30);
    server.listen((request) async {
      final body = jsonDecode(await utf8.decoder.bind(request).join()) as Json;
      writes.add((request.method, request.uri.path, body));
      if (request.method == 'POST') {
        request.response.statusCode = HttpStatus.created;
        request.response.write(jsonEncode({...body, 'id': 'id', 'version': 4}));
      } else {
        request.response.statusCode = HttpStatus.conflict;
        request.response.write(jsonEncode({'code': 'HEALTH_RECORD_CONFLICT'}));
      }
      await request.response.close();
    });
    final api = MuseApi(
      Uri.parse('http://127.0.0.1:${server.port}'),
      token: 'test-token',
    );
    addTearDown(api.close);
    final client = HealthClient(api);
    final original = await client.saveRecord(
      kind: HealthKind.water,
      title: 'water',
      occurredAt: occurredAt,
      details: {'volumeMl': 300},
    );
    await expectLater(
      client.saveRecord(
        original: original,
        kind: original.kind,
        title: 'draft',
        occurredAt: occurredAt,
        details: {'volumeMl': 400},
      ),
      throwsA(predicate<Object>(isHealthRecordConflict)),
    );
    expect(writes.map((write) => (write.$1, write.$2)), [
      ('POST', _records),
      ('PATCH', '$_records/id'),
    ]);
    expect(writes[0].$3, {
      'kind': 'water',
      'title': 'water',
      'occurredAt': occurredAt.toIso8601String(),
      'details': {'volumeMl': 300},
    });
    expect(writes[1].$3, {
      'expectedVersion': 4,
      'title': 'draft',
      'occurredAt': occurredAt.toIso8601String(),
      'details': {'volumeMl': 400},
    });
  });

  test(
    'list query and 204 deletion use the authenticated HTTP transport',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final requests = <(String, Uri, String?)>[];
      server.listen((request) async {
        requests.add((
          request.method,
          request.uri,
          request.headers.value('authorization'),
        ));
        if (request.method == 'DELETE' || request.uri.path == '/empty') {
          request.response.statusCode = HttpStatus.noContent;
        } else {
          request.response.write(jsonEncode({'records': []}));
        }
        await request.response.close();
      });
      final api = MuseApi(
        Uri.parse('http://127.0.0.1:${server.port}'),
        token: 'test-token',
      );
      addTearDown(api.close);
      final client = HealthClient(api);
      expect(
        await client.records(
          HealthKind.water,
          from: '2026-11-01',
          to: '2026-12-01',
        ),
        isEmpty,
      );
      await expectLater(
        api.get('/empty'),
        throwsA(
          isA<ApiException>().having((error) => error.status, 'status', 502),
        ),
      );
      await client.deleteRecord('id');
      expect(requests.first.$1, 'GET');
      expect(requests.first.$2.queryParameters, {
        'kind': 'water',
        'from': '2026-11-01',
        'to': '2026-12-01',
      });
      expect(requests.last, (
        'DELETE',
        Uri.parse('$_records/id'),
        'Bearer test-token',
      ));
    },
  );
}
