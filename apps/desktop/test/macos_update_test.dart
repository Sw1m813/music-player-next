// Copyright (c) 2026 Sw1m813
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sonara/update/macos_install.dart';
import 'package:ypm_extensions_core/net/github_updates.dart';

Future<void> _run(String command, List<String> args) async {
  final result = await Process.run(command, args);
  if (result.exitCode != 0) fail('$command failed: ${result.stderr}');
}

Future<File> _makeApp(Directory app, String version) async {
  final contents = Directory(p.join(app.path, 'Contents'));
  final file = File(p.join(contents.path, 'MacOS', 'Sonara'));
  file.parent.createSync(recursive: true);
  File(p.join(contents.path, 'Info.plist')).writeAsStringSync('''
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
  <key>CFBundleExecutable</key><string>Sonara</string>
  <key>CFBundleIdentifier</key><string>com.sw1m813.sonara</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$version</string>
</dict></plist>
''');
  final source = File(p.join(app.parent.parent.path, 'main.c'))
    ..writeAsStringSync('int main(void) { return 0; }');
  await _run('/usr/bin/clang', [source.path, '-o', file.path]);
  await _run('/usr/bin/codesign', ['--force', '--sign', '-', app.path]);
  return file;
}

void main() {
  test(
    'signed DMG replaces the current bundle and rolls back on launch failure',
    () async {
      final tmp = Directory.systemTemp.createTempSync('sonara-test-');
      addTearDown(() => tmp.deleteSync(recursive: true));
      final app = Directory(p.join(tmp.path, 'Applications', 'My Sonara.app'));
      final exe = await _makeApp(app, '1.7.2');
      final volume = Directory(p.join(tmp.path, 'disk'));
      await _makeApp(Directory(p.join(volume.path, 'Sonara.app')), '1.7.3');
      final dmg = File(p.join(tmp.path, 'update.dmg'));
      await _run('/usr/bin/hdiutil', [
        'create',
        '-quiet',
        '-srcfolder',
        volume.path,
        '-format',
        'UDZO',
        dmg.path,
      ]);
      final info = File(p.join(app.path, 'Contents', 'Info.plist'));
      Future<void> check(String version) async {
        expect(info.readAsStringSync(), contains('<string>$version</string>'));
        await _run('/usr/bin/codesign', [
          '--verify',
          '--deep',
          '--strict',
          app.path,
        ]);
      }

      await expectLater(
        installMacDmg(
          dmg,
          version: '1.7.4',
          executable: exe,
          launch: (_) async => fail('wrong version launched'),
        ),
        throwsA(isA<UpdateIntegrityException>()),
      );
      await check('1.7.2');
      await expectLater(
        installMacDmg(
          dmg,
          version: '1.7.3',
          executable: exe,
          launch: (installed) async {
            expect(installed.path, app.path);
            await check('1.7.3');
            throw StateError('launch failed');
          },
        ),
        throwsStateError,
      );
      await check('1.7.2');
      await installMacDmg(
        dmg,
        version: '1.7.3',
        executable: exe,
        launch: (_) => check('1.7.3'),
      );
      await check('1.7.3');
      expect(app.parent.listSync(), hasLength(1));
    },
    skip: !Platform.isMacOS,
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
