// Copyright (c) 2026 Sw1m813
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:sonara/data.dart';
import 'package:sonara/extensions/folder_library.dart';
import 'package:sonara/music/models.dart' as m;
import 'package:sonara/music/source.dart';
import 'package:sonara/plugin/plugin_source.dart';
import 'package:sonara/state.dart';
import 'package:sonara/updater.dart';
import 'package:sonara/version.dart' show appVersion;
import 'package:ypm_extensions_core/ypm_extensions_core.dart';

class _LyricsProvider extends Source {
  @override
  m.SourceInfo get info =>
      const m.SourceInfo(id: 'plugin.lrc', name: 'Lyrics Plus');

  @override
  Set<String> get ops => const {Op.search, Op.lyrics};

  @override
  Future<m.SearchResult> search(
    String query,
    m.SearchKind kind, {
    int offset = 0,
  }) async => const m.SearchResult(
    tracks: [
      m.Track(
        id: 'lrc-99',
        name: 'Starlight',
        source: 'plugin.lrc',
        artists: [m.Artist(id: 'a1', name: 'Muse')],
        album: m.Album(id: 'al1', name: 'Black Holes'),
        duration: 240000,
      ),
    ],
  );

  @override
  Future<m.Lyrics> lyrics(String id) async =>
      const m.Lyrics(lrc: '[00:01.00]Hold you in my arms');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'Phase A: ConnectController interpolation timer is strictly on-demand',
    () async {
      final app = AppState();
      try {
        await app.connect.init();
        await app.connect.setPort(0);
        await app.connect.startService();
        expect(app.connect.isInterpTimerRunning, isFalse);

        app.connect.attachProgressUi();
        expect(app.connect.isInterpTimerRunning, isTrue);

        app.connect.setAppBackgrounded(true);
        expect(app.connect.isInterpTimerRunning, isFalse);
        expect(app.connect.isDiscoveryLowPower, isTrue);

        app.connect.setAppBackgrounded(false);
        expect(app.connect.isInterpTimerRunning, isTrue);

        app.connect.detachProgressUi();
        expect(app.connect.isInterpTimerRunning, isFalse);
        await app.connect.stopService();
      } finally {
        app.dispose();
      }
    },
  );

  test('Phase C: AudioStream expiresAt & expiresIn parsing and v3.2 followedArtists op', () {
    expect(PluginSource.knownOps.contains(Op.followedArtists), isTrue);
    expect(PluginSource.knownOps.contains(Op.library), isTrue);

    final now = DateTime.now().millisecondsSinceEpoch;
    final fromMs = m.AudioStream.fromJson({
      'url': 'https://example.com/a.flac',
      'type': 'flac',
      'expiresAt': now + 60000,
    });
    expect(fromMs.isExpiredAt(now), isFalse);
    expect(fromMs.isExpiredAt(now + 50000), isTrue);

    final fromSec = m.AudioStream.fromJson({
      'url': 'https://example.com/b.mp3',
      'type': 'mp3',
      'expiresAt': (now ~/ 1000) + 120,
    });
    expect(fromSec.expiresAt, greaterThan(100000000000));
    expect(fromSec.isExpiredAt(now), isFalse);

    final fromRel = m.AudioStream.fromJson({
      'url': 'https://example.com/c.mp3',
      'type': 'mp3',
      'expiresIn': 5,
    });
    expect(fromRel.isExpiredAt(now), isTrue);
  });

  test('Phase C: AppState tracks standalone lyrics plugin selection', () {
    final app = AppState();
    try {
      app.sources.add(_LyricsProvider());
      expect(app.lyricsCapablePlugins.map((s) => s.id), contains('plugin.lrc'));
      app.setLyricsSourceId('plugin.lrc');
      expect(app.lyricsSourceId, 'plugin.lrc');
      app.setLyricsSourceId('');
      expect(app.lyricsSourceId, '');
    } finally {
      app.dispose();
    }
  });

  test(
    'Bonus: groupTracksByTopLevelFolder groups POSIX Android paths cleanly',
    () {
      Track localTrack(String path, String title, {String cover = ''}) => Track(
        title: title,
        artist: 'Artist',
        album: 'Album',
        cover: cover,
        seconds: 200,
        ref: m.Track(id: path, name: title, source: 'local'),
      );

      final tracks = [
        localTrack(
          '/storage/emulated/0/Music/OST/Disc1/01.flac',
          'Track 1',
          cover: 'c1',
        ),
        localTrack('/storage/emulated/0/Music/OST/Disc2/02.flac', 'Track 2'),
        localTrack('/storage/emulated/0/Music/Pop/01.mp3', 'Pop Song'),
        localTrack('/storage/emulated/0/Music/single.mp3', 'Single'),
      ];

      final groups = groupTracksByTopLevelFolder(tracks, const [
        '/storage/emulated/0/Music',
      ]);
      expect(groups.map((g) => g.name).toList(), ['Music', 'OST', 'Pop']);
      final ost = groups.firstWhere((g) => g.name == 'OST');
      expect(ost.tracks.length, 2);
      expect(ost.cover, 'c1');
    },
  );

  test(
    'Bonus: compareReleaseTags handles stable and rc prerelease ordering',
    () {
      expect(compareReleaseTags('v1.1.0', 'v1.1.0-rc.1'), greaterThan(0));
      expect(compareReleaseTags('v1.1.0-rc.2', 'v1.1.0-rc.1'), greaterThan(0));
      expect(compareReleaseTags('v1.1.0-rc.1', 'v1.0.0-rc.3'), greaterThan(0));
      expect(compareReleaseTags('v1.1.0-rc.1', 'v1.1.0-rc.1'), 0);
      expect(compareReleaseTags('v1.0.0-rc.3', 'v1.1.0-rc.1'), lessThan(0));
    },
  );

  test('RC2: Android volume key only intercepts remote when peer is active output and local is paused', () async {
    final app = AppState();
    try {
      await app.connect.init();
      const peer = PairedDeviceRecord(
        deviceId: 'pc-1',
        deviceName: 'My PC',
        hosts: ['192.168.1.10'],
        port: 37421,
        fingerprintSha256: 'abc',
        token: 'tok',
        pairedAtMs: 1,
      );

      // Connected in background with NO active remote playback -> MUST keep local volume keys.
      app.connect.debugSetClientConnection(true, peer);
      expect(app.connect.isControllingRemote, isFalse);
      expect(app.connect.shouldInterceptAndroidVolume, isFalse);

      // Remote starts playing while phone is paused -> phone becomes remote controller & intercepts volume.
      final now = DateTime.now().millisecondsSinceEpoch;
      final remotePlaySnap = PlaybackSnapshot(
        originDeviceId: peer.deviceId,
        revision: 1,
        timestampMs: now,
        playing: true,
        positionMs: 10000,
        positionCapturedAtMs: now,
        durationMs: 200000,
        volume: 0.4,
        muted: false,
        shuffle: false,
        repeatMode: ConnectRepeatMode.off,
        currentTrack: const ConnectTrackRef(
          title: 'Remote Song',
          artist: 'Artist',
          durationMs: 200000,
        ),
      );
      await app.connect.debugReceiveMessage(
        ConnectMessage(
          type: ConnectMessageType.stateUpdate,
          id: 'st-1',
          payload: {'snapshot': remotePlaySnap.toJson()},
        ),
        fromPeer: peer,
      );
      expect(app.connect.isControllingRemote, isTrue);
      expect(app.connect.shouldShowRemotePlayer, isTrue);
      expect(app.connect.shouldInterceptAndroidVolume, isTrue);

      // Selecting a track while controlling remote MUST NOT start local playback.
      app.playTrack(
        const Track(
          title: 'Picked On Phone',
          artist: 'Artist',
          album: 'Album',
          cover: '',
          seconds: 180,
        ),
      );
      expect(app.playing, isFalse);
      expect(app.connect.remoteTrack?.title, 'Picked On Phone');

      // Switching back to this device immediately releases Android hardware volume keys.
      app.connect.switchOutputToThisDevice();
      expect(app.connect.isControllingRemote, isFalse);
      expect(app.connect.shouldInterceptAndroidVolume, isFalse);

      // Even if remote is connected again and sends a stale playing snapshot while local is playing,
      // local playback stays active and hardware volume stays local.
      app.update(() => app.playing = true);
      final staleSnap = remotePlaySnap.copyWith(
        revision: 2,
        timestampMs: now - 5000,
      );
      await app.connect.debugReceiveMessage(
        ConnectMessage(
          type: ConnectMessageType.stateUpdate,
          id: 'st-2',
          payload: {'snapshot': staleSnap.toJson()},
        ),
        fromPeer: peer,
      );
      expect(app.connect.isControllingRemote, isFalse);
      expect(app.connect.shouldInterceptAndroidVolume, isFalse);
    } finally {
      app.dispose();
    }
  });

  test('RC2: Android defaults to dark theme parity and tracks v1.1.0-rc.3', () {
    final app = AppState();
    try {
      expect(app.themeMode, 'dark');
      expect(app.isDark, isTrue);
      expect(forkReleaseTag, 'v$appVersion');
    } finally {
      app.dispose();
    }
  });

  test('RC3: shuffle handoff preserves exact queue order, track index, and zero-duration seek', () async {
    final app = AppState();
    try {
      app.sources.add(_LyricsProvider());
      await app.connect.init();
      const peer = PairedDeviceRecord(
        deviceId: 'pc-shuf',
        deviceName: 'Shuffle PC',
        hosts: ['192.168.1.50'],
        port: 37421,
        fingerprintSha256: 'fp1',
        token: 'tok',
        pairedAtMs: 1,
      );
      final queue = [
        for (var i = 0; i < 5; i++)
          ConnectTrackRef(
            sourceId: 'plugin.lrc',
            trackId: 't-$i',
            title: 'Song $i',
            artist: 'Artist $i',
            durationMs: i == 2 ? 0 : 180000,
          ),
      ];
      final now = DateTime.now().millisecondsSinceEpoch;
      final req = HandoffRequestPayload(
        handoffId: 'ho-shuf-1',
        snapshot: PlaybackSnapshot(
          originDeviceId: peer.deviceId,
          revision: 12,
          timestampMs: now,
          playing: true,
          positionMs: 42000,
          positionCapturedAtMs: now,
          durationMs: 180000,
          volume: 0.7,
          muted: false,
          shuffle: true,
          repeatMode: ConnectRepeatMode.all,
          currentTrack: queue[2],
          queueIndex: 2,
          queueVersion: 3,
          queueTotal: queue.length,
          queue: queue,
        ),
      );
      await app.connect.debugReceiveMessage(
        ConnectMessage(
          type: ConnectMessageType.handoffRequest,
          id: req.handoffId,
          payload: req.toJson(),
        ),
        fromPeer: peer,
      );
      expect(app.shuffle, isTrue);
      expect(app.repeatMode, LoopMode.all);
      expect(app.index, 2);
      expect(app.track.title, 'Song 2');
      expect(app.queue.map((t) => t.title).toList(), [
        'Song 0',
        'Song 1',
        'Song 2',
        'Song 3',
        'Song 4',
      ]);
      expect(app.position, closeTo(42.0, 1.5));
    } finally {
      app.dispose();
    }
  });

  test('RC3: helloAck resets restarted peer revision, stateUpdate preserves cached queue, and keys stay remote', () async {
    final app = AppState();
    try {
      await app.connect.init();
      const peer = PairedDeviceRecord(
        deviceId: 'pc-2',
        deviceName: 'PC 2',
        hosts: ['192.168.1.60'],
        port: 37421,
        fingerprintSha256: 'fp2',
        token: 'tok',
        pairedAtMs: 1,
      );
      app.connect.debugSetClientConnection(true, peer);
      final now = DateTime.now().millisecondsSinceEpoch;
      final cachedQueue = const [
        ConnectTrackRef(title: 'Q0', artist: 'A', durationMs: 180000),
        ConnectTrackRef(title: 'Q1', artist: 'B', durationMs: 180000),
      ];
      await app.connect.debugReceiveMessage(
        ConnectMessage(
          type: ConnectMessageType.stateUpdate,
          id: 'su-50',
          payload: {
            'snapshot': PlaybackSnapshot(
              originDeviceId: peer.deviceId,
              revision: 50,
              timestampMs: now,
              playing: true,
              positionMs: 1000,
              positionCapturedAtMs: now,
              durationMs: 180000,
              volume: 0.5,
              muted: false,
              shuffle: true,
              repeatMode: ConnectRepeatMode.off,
              currentTrack: cachedQueue[0],
              queueIndex: 0,
              queueVersion: 7,
              queueTotal: 2,
              queue: cachedQueue,
            ).toJson(),
          },
        ),
        fromPeer: peer,
      );
      expect(app.connect.remoteQueue.length, 2);

      // Subsequent stateUpdate without queue keeps cached queue for same queueVersion
      await app.connect.debugReceiveMessage(
        ConnectMessage(
          type: ConnectMessageType.stateUpdate,
          id: 'su-51',
          payload: {
            'snapshot': PlaybackSnapshot(
              originDeviceId: peer.deviceId,
              revision: 51,
              timestampMs: now + 1000,
              playing: true,
              positionMs: 2000,
              positionCapturedAtMs: now + 1000,
              durationMs: 180000,
              volume: 0.5,
              muted: false,
              shuffle: true,
              repeatMode: ConnectRepeatMode.off,
              currentTrack: cachedQueue[0],
              queueIndex: 0,
              queueVersion: 7,
              queueTotal: 2,
            ).toJson(),
          },
        ),
        fromPeer: peer,
      );
      expect(app.connect.remoteQueue.length, 2);

      // Spacebar / media keys while controlling remote must NOT touch local playback
      app.togglePlay();
      app.next();
      app.prev();
      expect(app.playing, isFalse);
      expect(app.connect.isControllingRemote, isTrue);

      // Restarted peer sending helloAck with revision=1 MUST be accepted
      await app.connect.debugReceiveMessage(
        ConnectMessage(
          type: ConnectMessageType.helloAck,
          id: 'ack-1',
          payload: {
            'snapshot': PlaybackSnapshot(
              originDeviceId: peer.deviceId,
              revision: 1,
              timestampMs: now + 2000,
              playing: true,
              positionMs: 3000,
              positionCapturedAtMs: now + 2000,
              durationMs: 180000,
              volume: 0.8,
              muted: false,
              shuffle: false,
              repeatMode: ConnectRepeatMode.off,
              currentTrack: cachedQueue[1],
              queueIndex: 1,
              queueVersion: 1,
              queueTotal: 2,
            ).toJson(),
          },
        ),
        fromPeer: peer,
      );
      expect(app.connect.remoteTrack?.title, 'Q1');
      expect(app.connect.remoteSnapshot?.revision, 1);

      // playListOnRemote with shuffled=true keeps selected track aligned with queue[0]
      final tracks = [
        for (var i = 0; i < 4; i++)
          Track(
            title: 'R$i',
            artist: 'Art',
            album: 'Alb',
            cover: '',
            seconds: 180,
          ),
      ];
      await app.connect.playListOnRemote(tracks, start: 2, shuffled: true);
      expect(app.playing, isFalse);
      expect(app.connect.remoteShuffle, isTrue);
      expect(app.connect.remoteQueueIndex, 0);
      expect(
        app.connect.remoteTrack?.title,
        app.connect.remoteQueue.first.title,
      );
    } finally {
      app.dispose();
    }
  });
}
