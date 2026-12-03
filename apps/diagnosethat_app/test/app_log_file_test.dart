import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:diagnosethat/logging/app_log_file.dart';
import 'package:diagnosethat/logging/app_logger.dart';

void main() {
  late Directory dir;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('diagnosethat_app_log_test');
  });

  tearDown(() {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  test('AppLogger appends structured JSON lines to a daily file', () {
    final file = AppLogFile(dir);
    final logger = AppLogger(file: file);

    logger.info('Test', 'first');
    logger.error('Test', 'second "quoted"');
    file.close();

    final files = dir.listSync().whereType<File>().toList();
    expect(files, hasLength(1));
    expect(
      files.single.uri.pathSegments.last,
      matches(RegExp(r'^diagnosethat-app-\d{4}-\d{2}-\d{2}\.jsonl$')),
    );

    // One UTF-8 byte order mark at the start, none before later lines.
    final bytes = files.single.readAsBytesSync();
    expect(bytes.take(3), [0xEF, 0xBB, 0xBF]);
    final entries = const LineSplitter()
        .convert(utf8.decode(bytes.sublist(3)))
        .map((l) => jsonDecode(l) as Map<String, dynamic>)
        .toList();
    expect(entries.map((e) => e['level']), ['info', 'error']);
    expect(entries.last['component'], 'Test');
    expect(entries.last['message'], 'second "quoted"');
    expect(DateTime.tryParse(entries.first['timestamp'] as String), isNotNull);
  });

  test('localized text is stored as UTF-8 after the byte order mark', () {
    final file = AppLogFile(dir);
    AppLogger(file: file).warn('Test', 'Odmowa dostępu — Erişim engellendi');
    file.close();

    final text = utf8.decode(
      dir.listSync().whereType<File>().single.readAsBytesSync().sublist(3),
    );
    expect(
      (jsonDecode(text.trim()) as Map<String, dynamic>)['message'],
      'Odmowa dostępu — Erişim engellendi',
    );
  });

  test('pruneOldFiles removes only expired daily files', () {
    final now = DateTime.utc(2026, 10, 13);
    File('${dir.path}/diagnosethat-app-2026-09-01.jsonl').writeAsStringSync('{}\n');
    File('${dir.path}/diagnosethat-app-2026-10-12.jsonl').writeAsStringSync('{}\n');
    File('${dir.path}/notes.txt').writeAsStringSync('keep');

    AppLogFile(dir).pruneOldFiles(now: now);

    final names = dir
        .listSync()
        .map((e) => e.uri.pathSegments.last)
        .toList()
      ..sort();
    expect(names, ['diagnosethat-app-2026-10-12.jsonl', 'notes.txt']);
  });
}
