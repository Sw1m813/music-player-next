// Copyright (c) 2026 Sw1m813
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'github_updates.dart';

enum UpdatePhase {
  idle,
  checking,
  current,
  noPackage,
  ready,
  downloading,
  installing,
  opened,
  checkFailed,
  downloadFailed,
  integrityFailed,
  installFailed,
  permissionRequired,
  notWritable,
}

/// External installers need the verified file until they finish reading it.
enum InstallResult { external, restart, externalRestart }

class InstallException implements Exception {
  const InstallException(this.reason);
  final UpdatePhase reason;
}

/// Non-UI state shared by Android and desktop. Only an explicit user action can
/// move from [UpdatePhase.ready] to downloading and installation.
class UpdateSession {
  UpdateSession({
    required this.target,
    required this.client,
    required this.preferences,
    required this.cache,
    required this.install,
    required this.onChanged,
    required this.onAvailable,
    required this.onError,
    this.onRestart,
  });

  final UpdateTarget? target;
  final GitHubUpdates Function() client;
  final File preferences;
  final Directory cache;
  final Future<InstallResult> Function(ReleaseUpdate, File) install;
  final void Function() onChanged;
  final void Function(String) onAvailable;
  final void Function(Object) onError;
  final Future<void> Function()? onRestart;

  bool autoCheck = true;
  String _skipped = '';
  String? _announced;
  UpdatePhase phase = UpdatePhase.idle;
  ReleaseUpdate? available;
  int percent = 0;
  bool get busy =>
      phase == UpdatePhase.checking ||
      phase == UpdatePhase.downloading ||
      phase == UpdatePhase.installing;
  Timer? _timer;
  GitHubUpdates? _download;
  bool _cancelled = false;
  bool _scheduled = true;

  Future<void> start({bool schedule = true}) async {
    _scheduled = schedule;
    try {
      final j = jsonDecode(await preferences.readAsString());
      if (j is Map) {
        if (j['autoCheck'] is bool) autoCheck = j['autoCheck'] as bool;
        if (j['skippedVersion'] is String)
          _skipped = j['skippedVersion'] as String;
      }
    } on FileSystemException {
      // New install or read-only preferences.
    } on FormatException catch (error) {
      onError(error);
    }
    onChanged();
    _schedule();
    unawaited(_cleanOldDownloads());
  }

  Future<void> _cleanOldDownloads() async {
    try {
      if (!await cache.exists()) return;
      final cutoff = DateTime.now().subtract(const Duration(days: 1));
      await for (final entity in cache.list(followLinks: false)) {
        if (entity is Directory &&
            p.basename(entity.path).startsWith('sonara-update-') &&
            (await entity.stat()).modified.isBefore(cutoff)) {
          await entity.delete(recursive: true);
        }
      }
    } on FileSystemException catch (error) {
      onError(error);
    }
  }

  void _schedule() {
    _timer?.cancel();
    if (!_scheduled || !autoCheck) return;
    _timer = Timer(const Duration(seconds: 30), () {
      unawaited(check());
      _timer = Timer.periodic(const Duration(days: 1), (_) => check());
    });
  }

  Future<void> _save() async {
    try {
      await preferences.parent.create(recursive: true);
      await preferences.writeAsString(
        jsonEncode({'autoCheck': autoCheck, 'skippedVersion': _skipped}),
        flush: true,
      );
    } on FileSystemException catch (error) {
      onError(error);
    }
  }

  Future<void> setAutoCheck(bool value) async {
    autoCheck = value;
    _schedule();
    onChanged();
    await _save();
  }

  Future<void> skip() async {
    if (busy || available == null) return;
    _skipped = available!.tag;
    available = null;
    _setPhase(UpdatePhase.idle);
    await _save();
  }

  void _setPhase(UpdatePhase value) {
    phase = value;
    onChanged();
  }

  Future<void> check({bool manual = false}) async {
    if (busy || (!manual && !autoCheck)) return;
    _setPhase(UpdatePhase.checking);
    try {
      final result = await client().check(target);
      final match = result.update;
      if (match == null) {
        available = null;
        _setPhase(
          result.hasNewerRelease ? UpdatePhase.noPackage : UpdatePhase.current,
        );
      } else if (!manual && match.tag == _skipped) {
        available = null;
        _setPhase(UpdatePhase.idle);
      } else {
        available = match;
        _setPhase(UpdatePhase.ready);
        if (!manual && autoCheck && _announced != match.tag) {
          onAvailable(match.tag);
        }
        _announced = match.tag;
      }
    } catch (error) {
      onError(error);
      _setPhase(UpdatePhase.checkFailed);
    }
  }

  void cancel() {
    if (phase != UpdatePhase.downloading) return;
    _cancelled = true;
    _download?.cancel();
  }

  Future<void> downloadAndInstall() async {
    final update = available;
    if (busy || update == null) return;
    _cancelled = false;
    percent = 0;
    _setPhase(UpdatePhase.downloading);
    Directory? attempt;
    InstallResult? outcome;
    var result = UpdatePhase.ready;
    try {
      await cache.create(recursive: true);
      attempt = await cache.createTemp('sonara-update-');
      if (_cancelled) return;
      final source = _download = client();
      final file = await source.download(update, attempt, (fraction) {
        final next = (fraction * 100).floor();
        if (percent == next || _cancelled) return;
        percent = next;
        onChanged();
      });
      if (_cancelled) return;
      _setPhase(UpdatePhase.installing);
      outcome = await install(update, file);
      result = UpdatePhase.opened;
    } catch (error) {
      if (!_cancelled) {
        onError(error);
        result = switch (error) {
          UpdateIntegrityException() => UpdatePhase.integrityFailed,
          InstallException(:final reason) => reason,
          _ =>
            phase == UpdatePhase.installing
                ? UpdatePhase.installFailed
                : UpdatePhase.downloadFailed,
        };
      }
    } finally {
      _download = null;
      if (attempt != null &&
          (outcome == null || outcome == InstallResult.restart)) {
        try {
          await attempt.delete(recursive: true);
        } on FileSystemException catch (error) {
          onError(error);
        }
      }
      if (outcome == InstallResult.restart ||
          outcome == InstallResult.externalRestart) {
        try {
          await onRestart!();
        } catch (error) {
          onError(error);
          result = UpdatePhase.installFailed;
        }
      }
      _setPhase(result);
    }
  }

  void dispose() {
    _timer?.cancel();
    cancel();
  }
}
