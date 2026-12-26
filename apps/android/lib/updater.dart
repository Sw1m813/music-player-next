// Copyright (c) 2026 Sw1m813
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:ypm_extensions_core/net/github_updates.dart';
import 'package:ypm_extensions_core/net/update_session.dart';

import 'l10n/l10n.dart';
import 'net/proxy.dart';
import 'state.dart';
import 'system.dart';
import 'ui/misc.dart' show showToast;
import 'version.dart';

export 'package:ypm_extensions_core/net/github_updates.dart'
    show compareReleaseTags, appcastFileName;

const forkReleaseTag = 'v$appVersion';

class Updater extends ChangeNotifier {
  Updater._();
  static final instance = Updater._();

  static const repoPage = repositoryPage;

  late final session = UpdateSession(
    target: updateTarget(Abi.current()),
    client: () => GitHubUpdates(
      currentTag: forkReleaseTag,
      findProxy: systemProxy(refresh: true)?.findProxy,
    ),
    preferences: File(p.join(AppState.supportDir(), 'updater.json')),
    cache: Directory(
      p.join(
        AppState.androidCacheDir ?? AppState.resolvedCacheRoot(),
        'updates',
      ),
    ),
    onChanged: notifyListeners,
    onAvailable: _announce,
    onError: (error) => debugPrint('updater: ${error.runtimeType}'),
    install: _install,
  );

  Future<void> start() => session.start();
  Future<void> check() => session.check(manual: true);
  Future<void> setAutoCheck(bool value) => session.setAutoCheck(value);

  static Future<InstallResult> _install(ReleaseUpdate update, File file) async {
    if (update.format != UpdatePackage.apk || !Platform.isAndroid) {
      throw const UpdateIntegrityException();
    }
    const channel = MethodChannel('yesplaymusic/window');
    final status = await channel.invokeMethod<String>('installApk', {
      'path': file.path,
      'version': update.version,
    });
    return switch (status) {
      'opened' => InstallResult.external,
      'permission' => throw const InstallException(
        UpdatePhase.permissionRequired,
      ),
      'invalid' => throw const UpdateIntegrityException(),
      _ => throw const InstallException(UpdatePhase.installFailed),
    };
  }

  bool get autoCheck => session.autoCheck;
  bool get downloading => session.phase == UpdatePhase.downloading;
  bool get showReleases => const {
    UpdatePhase.noPackage,
    UpdatePhase.checkFailed,
    UpdatePhase.downloadFailed,
    UpdatePhase.installFailed,
    UpdatePhase.notWritable,
  }.contains(session.phase);
  bool get checking => session.phase == UpdatePhase.checking;
  bool get canRestart => switch (session.available?.format) {
    UpdatePackage.dmg || UpdatePackage.portable || UpdatePackage.tarGz => true,
    _ => false,
  };

  String statusText(AppLocalizations l) => switch (session.phase) {
    UpdatePhase.idle => '',
    UpdatePhase.checking => l.aboutChecking,
    UpdatePhase.current => l.updaterUpToDate,
    UpdatePhase.noPackage => l.updaterNoPackage,
    UpdatePhase.ready => l.updaterNewVersion(session.available!.tag),
    UpdatePhase.downloading => l.updaterDownloading(
      NumberFormat.percentPattern(l.localeName).format(session.percent / 100),
    ),
    UpdatePhase.installing => l.updaterInstalling,
    UpdatePhase.opened => l.updaterOpened,
    UpdatePhase.checkFailed => l.updaterCheckFailed,
    UpdatePhase.downloadFailed => l.updaterDownloadFailed,
    UpdatePhase.integrityFailed => l.updaterIntegrityFailed,
    UpdatePhase.installFailed => l.updaterInstallFailed,
    UpdatePhase.notWritable => l.updaterNotWritable,
    UpdatePhase.permissionRequired => l.updaterPermissionRequired,
  };

  void openDownload() => openExternal(session.available?.page ?? releasesPage);

  void _announce(String tag) => showToast(
    '${L.updaterNewVersion(tag)} · ${L.navSettings} → ${L.settingsAbout}',
  );

  @override
  void dispose() {
    session.dispose();
    super.dispose();
  }
}
