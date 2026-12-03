import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:diagnosethat/logging/app_logger.dart';
import 'package:diagnosethat/platform/notification_shortcut.dart';

void main() {
  late Directory appData;
  late File shortcut;

  setUp(() {
    appData = Directory.systemTemp.createTempSync('diagnosethat_shortcut_test');
    shortcut = File(
      '${appData.path}\\Microsoft\\Windows\\Start Menu\\Programs\\$kNotificationAppName.lnk',
    )..createSync(recursive: true);
  });

  tearDown(() => appData.deleteSync(recursive: true));

  bool run(String? target) => removeStaleNotificationShortcut(
        logger: AppLogger(),
        appData: appData.path,
        currentExecutable: r'C:\Program Files\diagnosethat\diagnosethat.exe',
        readTarget: (_) => target,
      );

  test('removes a shortcut that points to another diagnosethat.exe', () {
    expect(run(r'C:\dev\old-build\diagnosethat.exe'), isTrue);
    expect(shortcut.existsSync(), isFalse);
  });

  test('removes a shortcut whose target cannot be read', () {
    expect(run(null), isTrue);
    expect(shortcut.existsSync(), isFalse);
  });

  test('keeps a shortcut that already points to this executable', () {
    expect(run(r'c:\program files\diagnosethat\diagnosethat.exe'), isFalse);
    expect(shortcut.existsSync(), isTrue);
  });

  test('outside a Store package there is no package app id', () {
    // flutter test runs unpackaged; the Store build gets
    // "<PackageFamilyName>!diagnosethat" from Windows instead.
    expect(packagedAppUserModelId(), isNull);
  });
}
