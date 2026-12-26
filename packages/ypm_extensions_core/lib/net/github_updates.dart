// Copyright (c) 2026 Sw1m813
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:convert';
import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import 'updater_helpers.dart' show githubReleaseAssetUrl;

const sonaraRepository = 'Sw1m813/Sonara';
const repositoryPage = 'https://github.com/$sonaraRepository';
const releasesPage = '$repositoryPage/releases';

/// Compares two semantic release tags (supports `v` prefix and `-rc.N` / `-beta.N` prereleases).
/// Positive if [a] is newer than [b], 0 if equal, negative if older.
int compareReleaseTags(String a, String b) {
  ({List<int> core, String pre, int preNum}) parse(String raw) {
    final s = raw.trim().replaceFirst(RegExp(r'^v'), '');
    final dash = s.indexOf('-');
    final corePart = dash >= 0 ? s.substring(0, dash) : s;
    final prePart = dash >= 0 ? s.substring(dash + 1) : '';
    final core = [
      for (final seg in corePart.split('.')) int.tryParse(seg) ?? 0,
    ];
    while (core.length < 3) {
      core.add(0);
    }
    final m = RegExp(r'^([a-zA-Z]+)\.?(\d+)?').firstMatch(prePart);
    return (
      core: core.take(3).toList(),
      pre: (m?.group(1) ?? '').toLowerCase(),
      preNum: int.tryParse(m?.group(2) ?? '') ?? 0,
    );
  }

  final pa = parse(a);
  final pb = parse(b);
  for (var i = 0; i < 3; i++) {
    final d = pa.core[i] - pb.core[i];
    if (d != 0) return d;
  }
  if (pa.pre.isEmpty && pb.pre.isEmpty) return 0;
  if (pa.pre.isEmpty) return 1; // stable > prerelease
  if (pb.pre.isEmpty) return -1;
  final c = pa.pre.compareTo(pb.pre);
  if (c != 0) return c;
  return pa.preNum - pb.preNum;
}

/// Intel and Windows ARM64 use separate feeds; Apple Silicon and Windows x64
/// keep the existing feed URLs for compatibility with already installed apps.
String appcastFileName(Abi abi) => switch (abi) {
  Abi.macosX64 => 'appcast-macos-x64.xml',
  Abi.macosArm64 => 'appcast-macos.xml',
  Abi.windowsArm64 => 'appcast-windows-arm64.xml',
  _ => 'appcast-windows.xml',
};

/// A package is eligible only for the ABI of the running build. In particular,
/// an x64 app under emulation must not silently change its architecture.
enum UpdatePackage { dmg, setup, portable, apk, tarGz }

typedef UpdateTarget = ({String platform, List<UpdatePackage> formats});

UpdateTarget? updateTarget(Abi abi, {bool windowsInstalled = false}) {
  final formats = windowsInstalled
      ? [UpdatePackage.setup]
      : [UpdatePackage.portable, UpdatePackage.setup];
  return switch (abi) {
    Abi.macosArm64 => (platform: 'macos-arm64', formats: [UpdatePackage.dmg]),
    Abi.macosX64 => (platform: 'macos-x64', formats: [UpdatePackage.dmg]),
    Abi.windowsArm64 => (platform: 'windows-arm64', formats: formats),
    Abi.windowsX64 => (platform: 'windows-x64', formats: formats),
    Abi.androidArm64 => (
      platform: 'android-arm64',
      formats: [UpdatePackage.apk],
    ),
    Abi.androidArm => (platform: 'android-arm', formats: [UpdatePackage.apk]),
    Abi.androidX64 => (platform: 'android-x64', formats: [UpdatePackage.apk]),
    Abi.linuxX64 => (platform: 'linux-x64', formats: [UpdatePackage.tarGz]),
    Abi.linuxArm64 => (platform: 'linux-arm64', formats: [UpdatePackage.tarGz]),
    _ => null,
  };
}

class ReleaseUpdate {
  const ReleaseUpdate._(
    this.tag,
    this.name,
    this.format,
    this.size,
    this.sha256Hex,
  );
  final String tag;
  final String name;
  final UpdatePackage format;
  final int size;
  // Null only for older GitHub assets with an accompanying .sha256 file.
  final String? sha256Hex;

  String get version => tag.replaceFirst(RegExp('^v'), '');
  Uri get url => Uri.parse(githubReleaseAssetUrl(sonaraRepository, tag, name));
  String get page => '$releasesPage/tag/$tag';
}

class UpdateIntegrityException implements Exception {
  const UpdateIntegrityException();
}

class UpdateCancelled implements Exception {
  const UpdateCancelled();
}

final _stableTag = RegExp(
  r'^v?(0|[1-9]\d{0,8})\.(0|[1-9]\d{0,8})\.(0|[1-9]\d{0,8})$',
);
final _digest = RegExp(r'^sha256:([a-fA-F0-9]{64})$');

typedef ReleaseCheck = ({ReleaseUpdate? update, bool hasNewerRelease});

/// Releases are ordered by publication date on GitHub, not by version or
/// platform. A newer Android-only release must not hide a desktop update.
ReleaseCheck selectRelease(
  Iterable<dynamic> releases, {
  required String currentTag,
  required UpdateTarget? target,
}) {
  ReleaseUpdate? best;
  var hasNewerRelease = false;
  for (final item in releases) {
    if (item is! Map || item['draft'] != false || item['prerelease'] != false)
      continue;
    final tag = item['tag_name'];
    if (tag is! String ||
        !_stableTag.hasMatch(tag) ||
        compareReleaseTags(tag, best?.tag ?? currentTag) <= 0)
      continue;
    hasNewerRelease = true;
    final assets = item['assets'];
    if (assets is! List || target == null) continue;
    final version = tag.replaceFirst(RegExp('^v'), '');
    final prefix = 'Sonara-$version-${target.platform}';
    final uploaded = {
      for (final asset in assets.whereType<Map>())
        if (asset['state'] == 'uploaded') asset['name']: asset,
    };
    for (final format in target.formats) {
      final suffix = switch (format) {
        UpdatePackage.dmg => '.dmg',
        UpdatePackage.setup => '-setup.exe',
        UpdatePackage.portable => '-portable.zip',
        UpdatePackage.apk => '.apk',
        UpdatePackage.tarGz => '.tar.gz',
      };
      final name = '$prefix$suffix';
      final asset = uploaded[name];
      final size = asset?['size'];
      if (asset == null ||
          size is! int ||
          size <= 0 ||
          size > 1024 * 1024 * 1024)
        continue;
      final digest = asset['digest'];
      final hex = digest is String
          ? _digest.firstMatch(digest)?.group(1)?.toLowerCase()
          : null;
      if (hex == null &&
          (digest != null || !uploaded.containsKey('$name.sha256')))
        continue;
      // Construct the URL from the pinned repo, tag and known file name. Never
      // run a URL from a release description, redirect header or mirror.
      best = ReleaseUpdate._(tag, name, format, size, hex);
      break;
    }
  }
  return (update: best, hasNewerRelease: hasNewerRelease);
}

String parseUpdateChecksum(String text, String fileName) {
  final match = RegExp(r'^([0-9a-fA-F]{64})(?:[ \t]+\*?([^\r\n]+))?$')
      .firstMatch(text.trim());
  if (match == null || (match[2] != null && match[2] != fileName)) {
    throw const UpdateIntegrityException();
  }
  return match[1]!.toLowerCase();
}

/// The final name only appears after verifying the file actually written to
/// disk. [directory] is a private, per-attempt temporary directory.
Future<File> saveVerifiedUpdate({
  required Stream<List<int>> bytes,
  required Directory directory,
  required ReleaseUpdate update,
  required String expectedHash,
  required bool Function() cancelled,
  required void Function(double) onProgress,
}) async {
  final file = File(p.join(directory.path, update.name));
  final part = File('${file.path}.part');
  var received = 0;
  void checkCancelled() {
    if (cancelled()) throw const UpdateCancelled();
  }

  try {
    checkCancelled();
    final sink = part.openWrite();
    try {
      await sink.addStream(
        bytes.map((chunk) {
          checkCancelled();
          received += chunk.length;
          if (received > update.size) throw const UpdateIntegrityException();
          onProgress(received / update.size);
          return chunk;
        }),
      );
    } finally {
      await sink.close();
    }
    checkCancelled();
    if (received != update.size ||
        await part.length() != update.size ||
        (await sha256.bind(part.openRead()).single).toString() !=
            expectedHash) {
      throw const UpdateIntegrityException();
    }
    checkCancelled();
    return await part.rename(file.path);
  } finally {
    if (await part.exists()) await part.delete();
  }
}

class GitHubUpdates {
  GitHubUpdates({required this.currentTag, this.findProxy});
  final String currentTag;
  final String Function(Uri)? findProxy;
  HttpClient? _active;
  bool _cancelled = false;
  static const _timeout = Duration(seconds: 30);

  void cancel() {
    _cancelled = true;
    _active?.close(force: true);
  }

  Future<T> _withClient<T>(Future<T> Function(HttpClient) action) async {
    if (_active != null) throw StateError('Update already in progress');
    _cancelled = false;
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15)
      ..userAgent = 'Sonara/$currentTag';
    _active = client;
    if (findProxy != null) client.findProxy = findProxy!;
    try {
      return await action(client);
    } finally {
      client.close(force: true);
      _active = null;
    }
  }

  Future<HttpClientResponse> _get(HttpClient client, Uri uri) async {
    for (var hop = 0; hop <= 5; hop++) {
      if (_cancelled) throw const UpdateCancelled();
      if (uri.scheme != 'https' ||
          uri.port != 443 ||
          uri.userInfo.isNotEmpty ||
          !const {
            'api.github.com',
            'github.com',
            'release-assets.githubusercontent.com',
            'objects.githubusercontent.com',
          }.contains(uri.host)) {
        throw const HttpException('Unexpected update host');
      }
      final request = await client.getUrl(uri).timeout(_timeout);
      request.followRedirects = false;
      if (uri.host == 'api.github.com') {
        request.headers.set('Accept', 'application/vnd.github+json');
      }
      final response = await request.close().timeout(_timeout);
      if (response.statusCode == HttpStatus.ok) return response;
      final location = response.headers.value(HttpHeaders.locationHeader);
      if (!response.isRedirect || location == null) {
        throw HttpException('GitHub HTTP ${response.statusCode}');
      }
      uri = uri.resolve(location);
      await response.drain<void>().timeout(_timeout);
    }
    throw const HttpException('Too many update redirects');
  }

  Future<String> _text(HttpClient client, Uri uri, int limit) async {
    final response = await _get(client, uri);
    var size = 0;
    return response
        .map((chunk) {
          size += chunk.length;
          if (size > limit)
            throw const FormatException('Update metadata too large');
          return chunk;
        })
        .transform(utf8.decoder)
        .join()
        .timeout(_timeout);
  }

  Future<ReleaseCheck> check(UpdateTarget? target) => _withClient((
    client,
  ) async {
    const pageSize = 50;
    ReleaseUpdate? best;
    var newer = false;
    for (var page = 1; page <= 5; page++) {
      final uri = Uri.https(
        'api.github.com',
        '/repos/$sonaraRepository/releases',
        {'per_page': '$pageSize', 'page': '$page'},
      );
      final releases = jsonDecode(await _text(client, uri, 8 * 1024 * 1024));
      if (releases is! List)
        throw const FormatException('Invalid GitHub response');
      final result = selectRelease(
        releases,
        currentTag: best?.tag ?? currentTag,
        target: target,
      );
      best = result.update ?? best;
      newer = newer || result.hasNewerRelease;
      if (releases.length < pageSize) break;
    }
    return (update: best, hasNewerRelease: newer);
  });

  Future<File> download(
    ReleaseUpdate update,
    Directory directory,
    void Function(double) onProgress,
  ) => _withClient((client) async {
    final hash =
        update.sha256Hex ??
        parseUpdateChecksum(
          await _text(client, Uri.parse('${update.url}.sha256'), 512),
          update.name,
        );
    final response = await _get(client, update.url);
    if (response.contentLength >= 0 && response.contentLength != update.size) {
      throw const UpdateIntegrityException();
    }
    return saveVerifiedUpdate(
      bytes: response.timeout(_timeout),
      directory: directory,
      update: update,
      expectedHash: hash,
      cancelled: () => _cancelled,
      onProgress: onProgress,
    );
  });
}
