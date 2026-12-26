// Copyright (c) 2026 Sw1m813
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:ffi' show Abi;
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sonara/update/portable_install.dart';
import 'package:ypm_extensions_core/net/github_updates.dart';

void main() {
  late Directory root, stage, payload;
  File at(Directory base, String name) => File(p.join(base.path, name));
  setUp(() {
    root = Directory.systemTemp.createTempSync('sonara-test-');
    stage = root.createTempSync('.sonara-update-');
    payload = Directory(p.join(stage.path, 'payload'))..createSync();
  });
  tearDown(() => root.deleteSync(recursive: true));

  test(
    'refuses traversal, symlinks, extra executables and duplicate paths',
    () {
      for (final entry in [
        ArchiveFile.bytes('data/flutter_assets/../../../escape', [0]),
        ArchiveFile.bytes(r'data\flutter_assets\..\..\escape', [0]),
        ArchiveFile.bytes('data/flutter_assets/evil:ads', [0]),
        ArchiveFile.bytes('data/flutter_assets/AUX.txt', [0]),
        ArchiveFile.bytes('rogue.exe', [0]),
        ArchiveFile.bytes('data/flutter_assets/link', [0])
          ..symbolicLink = '../../escape',
        ArchiveFile.bytes('data/flutter_assets/NAME', [2]),
      ]) {
        final entries = Archive()
          ..addFile(ArchiveFile.bytes('data/flutter_assets/name', [1]))
          ..addFile(entry);
        final package = at(root, 'update.zip')
          ..writeAsBytesSync(ZipEncoder().encode(entries));
        expect(
          () => extractPortable(package, payload, Abi.windowsArm64),
          throwsA(isA<UpdateIntegrityException>()),
          reason: entry.name,
        );
        expect(at(stage, 'escape').existsSync(), isFalse);
        expect(at(payload, 'escape').existsSync(), isFalse);
        expect(at(payload, 'rogue.exe').existsSync(), isFalse);
        expect(at(payload, 'data/flutter_assets/name').readAsBytesSync(), [1]);
      }
    },
  );

  test(
    'rejects a wrong-architecture executable before processing more files',
    () {
      final header = ByteData(70)
        ..setUint16(0, 0x4d5a)
        ..setUint32(60, 64, Endian.little)
        ..setUint32(64, 0x50450000)
        ..setUint16(68, 0x8664, Endian.little);
      final entries = Archive()
        ..addFile(ArchiveFile.bytes('Sonara.exe', header.buffer.asUint8List()))
        ..addFile(ArchiveFile.bytes('data/icudtl.dat', [0]));
      final package = at(root, 'update.zip')
        ..writeAsBytesSync(ZipEncoder().encode(entries));
      expect(
        () => extractPortable(package, payload, Abi.windowsArm64),
        throwsA(isA<UpdateIntegrityException>()),
      );
      expect(at(payload, 'data/icudtl.dat').existsSync(), isFalse);
    },
  );

  test(
    'Linux tarball checks ELF architecture and rolls back only its own files',
    () async {
      final header = ByteData(64)
        ..setUint32(0, 0x7f454c46)
        ..setUint8(4, 2)
        ..setUint16(18, 62, Endian.little);
      final entries = Archive()
        ..addFile(ArchiveFile.bytes('./sonara', header.buffer.asUint8List()));
      for (final name in [
        'data/icudtl.dat',
        'data/flutter_assets/foo',
        'lib/libapp.so',
        'lib/libflutter_linux_gtk.so',
      ]) {
        entries.addFile(ArchiveFile.bytes('./$name', [1, 2, 3]));
      }
      final package = at(root, 'update.tar.gz')
        ..writeAsBytesSync(gzip.encode(TarEncoder().encode(entries)));
      extractPortable(package, payload, Abi.linuxX64);
      at(root, 'sonara').writeAsStringSync('old');
      at(root, 'personal').writeAsStringSync('leave me alone');
      final original = at(root, 'data/icudtl.dat')..parent.createSync();
      original.writeAsStringSync('old-data');
      await expectLater(
        applyLinuxBundle(root, stage, (file) async {
          expect(file.readAsBytesSync(), header.buffer.asUint8List());
          throw StateError('launch failed');
        }),
        throwsStateError,
      );
      expect(at(root, 'sonara').readAsStringSync(), 'old');
      expect(original.readAsStringSync(), 'old-data');
      expect(at(root, 'personal').readAsStringSync(), 'leave me alone');
      expect(at(root, 'lib/libapp.so').existsSync(), isFalse);
      expect(
        () => extractPortable(package, payload, Abi.linuxArm64),
        throwsA(isA<UpdateIntegrityException>()),
      );
    },
    skip: Platform.isWindows,
  );

  final bundlePath = Platform.environment['SONARA_TEST_PACKAGE'];
  if (bundlePath != null) {
    test('actual native package can be staged by the running ABI', () {
      extractPortable(File(bundlePath), payload, Abi.current());
      expect(
        at(payload, Platform.isWindows ? 'Sonara.exe' : 'sonara').existsSync(),
        isTrue,
      );
      if (Platform.isWindows) {
        expect(at(payload, 'SonaraUpdater.exe').existsSync(), isTrue);
      }
    });
  }
}
