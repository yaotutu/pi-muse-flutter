import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:flutter_test/flutter_test.dart';

Iterable<String> violations(String path, String source) sync* {
  final from = Uri(path: path);
  final layer = from.pathSegments[2];
  final parsed = parseString(
    content: source,
    path: path,
    throwIfDiagnostics: false,
  );
  for (final directive
      in parsed.unit.directives.whereType<NamespaceDirective>()) {
    for (final literal in [
      directive.uri,
      ...directive.configurations.map((configuration) => configuration.uri),
    ]) {
      final value = literal.stringValue;
      if (value == null) continue;
      final uri = Uri.parse(value);
      final target =
          uri.scheme == 'package' && uri.pathSegments.first == 'pi_muse_flutter'
          ? Uri(path: 'lib/${uri.pathSegments.skip(1).join('/')}')
          : from.resolveUri(uri);
      final segments = target.pathSegments;
      if (segments.length < 4 || segments[0] != 'lib' || segments[1] != 'src') {
        continue;
      }
      final targetLayer = segments[2];
      final rule = switch ((layer, targetLayer)) {
        ('features', 'app') => 'feature-to-app',
        ('shared' || 'network', 'app' || 'features') => 'foundation-to-feature',
        _ => null,
      };
      if (rule == null) continue;
      final line = parsed.lineInfo.getLocation(literal.offset).lineNumber;
      yield '$rule at $path:$line -> ${target.path}';
    }
  }
}

void main() {
  test(
    'production imports and exports respect client dependency direction',
    () {
      final failures = [
        for (final file in Directory(
          'lib/src',
        ).listSync(recursive: true).whereType<File>())
          if (file.path.endsWith('.dart'))
            ...violations(file.path, file.readAsStringSync()),
      ];
      expect(failures, isEmpty, reason: failures.join('\n'));
    },
  );

  test('checks same-line and conditional imports but ignores comments', () {
    const path = 'lib/src/features/demo/demo.dart';
    expect(
      violations(
        path,
        "import '../../network/api.dart'; import '../../app/page.dart';",
      ),
      ['feature-to-app at $path:1 -> lib/src/app/page.dart'],
    );
    expect(
      violations(
        path,
        "import '../../network/api.dart'\n if (dart.library.io) '../../app/page.dart';",
      ),
      ['feature-to-app at $path:2 -> lib/src/app/page.dart'],
    );
    expect(violations(path, "/* import '../../app/page.dart'; */"), isEmpty);
  });

  test('the dependency check rejects reverse imports with their locations', () {
    expect(
      violations(
        'lib/src/features/demo/demo.dart',
        "import '../../network/api.dart';",
      ),
      isEmpty,
    );
    expect(
      violations(
        'lib/src/features/demo/demo.dart',
        "\nimport '../../app/page.dart';",
      ),
      [
        'feature-to-app at lib/src/features/demo/demo.dart:2 -> lib/src/app/page.dart',
      ],
    );
    expect(
      violations(
        'lib/src/shared/demo.dart',
        "export 'package:pi_muse_flutter/src/features/demo/demo.dart';",
      ),
      [
        'foundation-to-feature at lib/src/shared/demo.dart:1 -> lib/src/features/demo/demo.dart',
      ],
    );
  });
}
