// Copyright (c) 2026 Sw1m813
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:ffi';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:ypm_extensions_core/net/github_updates.dart';
import 'package:ypm_extensions_core/net/update_session.dart';

const _bytes = [1, 2, 3];
final _hash = sha256.convert(_bytes).toString();

Map<String, dynamic> _release(String v, List<String> suffixes) => {
  'draft': false,
  'prerelease': false,
  'tag_name': 'v$v',
  'assets': [
    for (final suffix in suffixes)
      <String, dynamic>{
        'name': 'Sonara-$v-$suffix',
        'state': 'uploaded',
        'size': _bytes.length,
        'digest': 'sha256:$_hash',
        'browser_download_url': 'https://other.invalid/app',
      },
  ],
};

ReleaseCheck _select(
  List<dynamic> list, [
  Abi abi = Abi.macosArm64,
  bool installed = false,
]) => selectRelease(
  list,
  currentTag: 'v1.7.3',
  target: updateTarget(abi, windowsInstalled: installed),
);

final _match = _select([
  _release('1.7.4', ['macos-arm64.dmg']),
]);

class _Client extends GitHubUpdates {
  _Client() : super(currentTag: 'v1.7.3');

  int checks = 0;
  int downloads = 0;
  bool badHash = false;
  bool cancelled = false;
  Completer<void>? hold;
  ReleaseCheck result = _match;

  @override
  Future<ReleaseCheck> check(UpdateTarget? target) async {
    checks++;
    return result;
  }

  @override
  Future<File> download(
    ReleaseUpdate update,
    Directory directory,
    void Function(double) onProgress,
  ) async {
    downloads++;
    onProgress(0.5);
    await hold?.future;
    if (badHash) throw const UpdateIntegrityException();
    return File(p.join(directory.path, update.name)).writeAsBytes(_bytes);
  }

  @override
  void cancel() => cancelled = true;
}

void main() {
  test('matches platform and ABI, pins URLs and preserves Windows install type', () {
    final assets = {
      Abi.macosArm64: 'macos-arm64.dmg',
      Abi.macosX64: 'macos-x64.dmg',
      Abi.androidArm64: 'android-arm64.apk',
      Abi.androidArm: 'android-arm.apk',
      Abi.androidX64: 'android-x64.apk',
      Abi.windowsArm64: 'windows-arm64-portable.zip',
      Abi.windowsX64: 'windows-x64-setup.exe',
      Abi.linuxX64: 'linux-x64.tar.gz',
      Abi.linuxArm64: 'linux-arm64.tar.gz',
    };
    final list = [
      _release('1.8.0', ['windows-arm64-setup.exe', ...assets.values]),
    ];
    for (final entry in assets.entries) {
      final result = _select(list, entry.key);
      expect(
        result.update!.url.toString(),
        'https://github.com/Sw1m813/Sonara/releases/download/v1.8.0/Sonara-1.8.0-${entry.value}',
      );
    }
    expect(
      _select(list, Abi.windowsArm64, true).update!.format,
      UpdatePackage.setup,
    );
    expect(
      _select(
        [
          _release('1.8.0', ['windows-arm64-portable.zip']),
        ],
        Abi.windowsArm64,
        true,
      ).update,
      isNull,
    );
    expect(_select(list, Abi.iosArm64).update, isNull);
  });

  test(
    'newer release for another device does not hide a matching stable release',
    () {
      final list = [
        _release('2.0.0', ['android-arm64.apk']),
        _release('1.9.9', ['macos-arm64.dmg']),
        _release('1.10.0', ['macos-arm64.dmg']),
        _release('1.7.3', ['macos-arm64.dmg']),
      ];
      expect(_select(list).update!.tag, 'v1.10.0');
      expect(_select(list.reversed.toList()).update!.tag, 'v1.10.0');
      expect(_select(list, Abi.windowsX64), (
        update: null,
        hasNewerRelease: true,
      ));
      expect(_select(list.sublist(3)), (update: null, hasNewerRelease: false));
    },
  );

  test('no draft, prerelease, downgrade, unverified or lookalike packages', () {
    const mac = ['macos-arm64.dmg'];
    for (final release in [
      _release('2.0.0', mac)..['draft'] = true,
      _release('2.0.0', mac)..['prerelease'] = true,
      _release('2.0.0-rc.1', mac),
      _release('2.0.0/../main', mac),
      _release('1.7.2', mac),
      _release('1.7.3', mac),
      _release('2.0.0', [
        'macos-x64.dmg',
        'macos-arm64.dmg.sha256',
        'macos-arm64.dmg.zip',
      ]),
      _release('2.0.0', mac)..['assets'][0]['state'] = 'starter',
      _release('2.0.0', mac)..['assets'][0]['size'] = 0,
      _release('2.0.0', mac)..['assets'][0]['digest'] = null,
      _release('2.0.0', [...mac, 'macos-arm64.dmg.sha256'])
        ..['assets'][0]['digest'] = 'sha256:bad',
    ]) {
      expect(_select([null, release]).update, isNull, reason: '$release');
    }
    expect(
      _select([
        _release('2.0.0', ['android-x64.apk', 'other.apk']),
      ], Abi.androidArm64).update,
      isNull,
    );
  });

  test('only an exact .sha256 sidecar can stand in for a missing digest', () {
    final r = _release('2.0.0', ['macos-arm64.dmg', 'macos-arm64.dmg.sha256'])
      ..['assets'][0]['digest'] = null;
    final update = _select([r]).update!;
    expect(update.sha256Hex, isNull);
    expect(parseUpdateChecksum('$_hash  ${update.name}\n', update.name), _hash);
    expect(
      parseUpdateChecksum(
        '${_hash.toUpperCase()} *${update.name}',
        update.name,
      ),
      _hash,
    );
    for (final text in ['$_hash  other.dmg', 'not a hash', '$_hash\n$_hash']) {
      expect(
        () => parseUpdateChecksum(text, update.name),
        throwsA(isA<UpdateIntegrityException>()),
      );
    }
  });

  late Directory dir;
  setUp(
    () async => dir = await Directory.systemTemp.createTemp('sonara-test-'),
  );
  tearDown(() async => dir.delete(recursive: true));

  test('bad hash, short and long bodies, disconnects and cancellation leave no file', () async {
    for (final chunks in [
      Stream.value([1, 2]),
      Stream.value([1, 2, 3, 4]),
      Stream.value([3, 2, 1]),
      Stream<List<int>>.error(const SocketException('interrupted')),
      Stream.fromIterable([
        [1],
        [2, 3],
      ]),
    ]) {
      var cancel = false;
      await expectLater(
        saveVerifiedUpdate(
          bytes: chunks,
          directory: dir,
          update: _match.update!,
          expectedHash: _hash,
          cancelled: () => cancel,
          onProgress: (d) {
            if (d < 0.5) cancel = true;
          },
        ),
        throwsA(anything),
      );
      expect(dir.listSync(), isEmpty);
    }
    final progress = <double>[];
    final file = await saveVerifiedUpdate(
      bytes: Stream.fromIterable([
        [1],
        [2, 3],
      ]),
      directory: dir,
      update: _match.update!,
      expectedHash: _hash,
      cancelled: () => false,
      onProgress: progress.add,
    );
    expect(await file.readAsBytes(), _bytes);
    expect(p.basename(file.path), _match.update!.name);
    expect(progress, [1 / 3, 1.0]);
    expect(dir.listSync(), hasLength(1));
  });

  group('update session', () {
    late _Client client;
    late UpdateSession session;
    late int installs, restarts;
    late List<String> announcements;
    late InstallResult outcome;

    UpdateSession makeSession() => UpdateSession(
      target: updateTarget(Abi.macosArm64),
      client: () => client,
      preferences: File(p.join(dir.path, 'prefs.json')),
      cache: Directory(p.join(dir.path, 'updates')),
      onChanged: () {},
      onError: (_) {},
      onAvailable: announcements.add,
      install: (update, file) async {
        installs++;
        expect(await file.readAsBytes(), _bytes);
        return outcome;
      },
      onRestart: () async {
        restarts++;
      },
    );

    setUp(() {
      installs = restarts = 0;
      announcements = [];
      outcome = InstallResult.restart;
      client = _Client();
      session = makeSession();
    });
    tearDown(() => session.dispose());

    test('background check only announces once, skip persists and manual retry works', () async {
      await session.check();
      await session.check();
      expect(announcements, ['v1.7.4']);
      expect(client.downloads, 0);
      await session.skip();
      session.dispose();
      session = makeSession();
      await session.start(schedule: false);
      await session.check();
      expect(session.available, isNull);
      await session.setAutoCheck(false);
      final checks = client.checks;
      await session.check();
      expect(client.checks, checks);
      await session.check(manual: true);
      expect(session.available?.tag, 'v1.7.4');
      await session.downloadAndInstall();
      expect((installs, restarts), (1, 1));
      expect(session.cache.listSync(), isEmpty);
    });

    test(
      'one download at a time, no installer on cancellation or hash failure',
      () async {
        await session.check();
        client.hold = Completer<void>();
        final active = session.downloadAndInstall();
        while (client.downloads == 0) {
          await Future<void>.delayed(const Duration(milliseconds: 1));
        }
        expect(session.percent, 50);
        await session.downloadAndInstall();
        await session.check(manual: true);
        expect((client.downloads, client.checks), (1, 1));
        session.cancel();
        client.hold!.complete();
        await active;
        expect(client.cancelled, isTrue);
        expect(session.phase, UpdatePhase.ready);
        client.badHash = true;
        await session.downloadAndInstall();
        expect(session.phase, UpdatePhase.integrityFailed);
        expect((installs, restarts), (0, 0));
        expect(session.cache.listSync(), isEmpty);
      },
    );

    test('external installer retains the package, no premature exit', () async {
      outcome = InstallResult.external;
      await session.check();
      await session.downloadAndInstall();
      expect((installs, restarts), (1, 0));
      expect(session.phase, UpdatePhase.opened);
      expect(
        session.cache.listSync(recursive: true).whereType<File>(),
        hasLength(1),
      );
      client.result = (update: null, hasNewerRelease: true);
      await session.check(manual: true);
      expect(session.phase, UpdatePhase.noPackage);
      expect(session.available, isNull);
    });
  });
}
