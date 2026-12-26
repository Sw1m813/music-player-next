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
        // No Connect modal open -> 500ms interpolation timer must NOT run.
        expect(app.connect.isInterpTimerRunning, isFalse);

        app.connect.attachProgressUi();
        expect(app.connect.isInterpTimerRunning, isTrue);

        // Backgrounding pauses interpolation and enables discovery low-power backoff.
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
    'Bonus: groupTracksByTopLevelFolder groups Windows and POSIX paths cleanly',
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
        localTrack(r'D:\Music\Jazz\Album1\01.flac', 'Take Five', cover: 'c1'),
        localTrack(r'D:\Music\Jazz\Album2\02.flac', 'So What'),
        localTrack(r'D:\Music\Rock\01.mp3', 'Bohemian'),
        localTrack(r'D:\Music\loose.mp3', 'Loose Song'),
        const Track(
          title: 'Remote',
          artist: 'A',
          album: 'B',
          cover: '',
          seconds: 180,
          ref: m.Track(id: 'r1', name: 'Remote', source: 'plugin.demo'),
        ),
      ];

      final groups = groupTracksByTopLevelFolder(tracks, const [r'D:\Music']);
      expect(groups.map((g) => g.name).toList(), ['Jazz', 'Music', 'Rock']);
      final jazz = groups.firstWhere((g) => g.name == 'Jazz');
      expect(jazz.tracks.length, 2);
      expect(jazz.cover, 'c1');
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

  test('RC2: Spotify Connect single active output intercepts playTrack and releases on switch back', () async {
    final app = AppState();
    try {
      await app.connect.init();
      const peer = PairedDeviceRecord(
        deviceId: 'phone-1',
        deviceName: 'My Phone',
        hosts: ['192.168.1.20'],
        port: 37421,
        fingerprintSha256: 'def',
        token: 'tok',
        pairedAtMs: 1,
      );

      app.connect.debugSetClientConnection(true, peer);
      expect(app.connect.isControllingRemote, isFalse);

      final now = DateTime.now().millisecondsSinceEpoch;
      final remotePlaySnap = PlaybackSnapshot(
        originDeviceId: peer.deviceId,
        revision: 1,
        timestampMs: now,
        playing: true,
        positionMs: 5000,
        positionCapturedAtMs: now,
        durationMs: 210000,
        volume: 0.6,
        muted: false,
        shuffle: false,
        repeatMode: ConnectRepeatMode.off,
        currentTrack: const ConnectTrackRef(
          title: 'Phone Song',
          artist: 'Artist',
          durationMs: 210000,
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

      app.playTrack(
        const Track(
          title: 'Picked On PC',
          artist: 'Artist',
          album: 'Album',
          cover: '',
          seconds: 190,
        ),
      );
      expect(app.playing, isFalse);
      expect(app.connect.remoteTrack?.title, 'Picked On PC');

      app.connect.switchOutputToThisDevice();
      expect(app.connect.isControllingRemote, isFalse);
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
        deviceId: 'phone-shuf',
        deviceName: 'Shuffle Phone',
        hosts: ['192.168.1.51'],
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
        deviceId: 'phone-2',
        deviceName: 'Phone 2',
        hosts: ['192.168.1.61'],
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

      app.togglePlay();
      app.next();
      app.prev();
      expect(app.playing, isFalse);
      expect(app.connect.isControllingRemote, isTrue);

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
