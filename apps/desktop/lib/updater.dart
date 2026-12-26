// Copyright (c) 2026 Sw1m813
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:ffi' show Abi;
import 'dart:io';
import 'dart:ui' show AppExitType;

import 'package:auto_updater/auto_updater.dart';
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
import 'update/macos_install.dart';
import 'update/portable_install.dart';
import 'version.dart';

export 'package:ypm_extensions_core/net/github_updates.dart'
    show compareReleaseTags, appcastFileName;

const forkReleaseTag = 'v$appVersion';

class Updater extends ChangeNotifier {
  Updater._();
  static final instance = Updater._();

  static const repoPage = repositoryPage;

  late final session = UpdateSession(
    target: updateTarget(
      Abi.current(),
      windowsInstalled:
          Platform.isWindows &&
          File(p.join(_executable.parent.path, 'unins000.exe')).existsSync(),
    ),
    client: () => GitHubUpdates(
      currentTag: forkReleaseTag,
      findProxy: systemProxy(refresh: true)?.findProxy,
    ),
    preferences: File(p.join(AppState.supportDir(), 'updater.json')),
    cache: Directory(p.join(AppState.supportDir(), 'updates')),
    onChanged: notifyListeners,
    onAvailable: _announce,
    onError: (error) => debugPrint('updater: ${error.runtimeType}'),
    install: _install,
    onRestart: () async {
      await ServicesBinding.instance.exitApplication(AppExitType.required);
    },
  );

  static File get _executable => File(Platform.resolvedExecutable);
  Future<void> Function()? _savePlayback;

  // Signed appcasts remain opt-in for distributions which publish them.
  bool get native =>
      const bool.fromEnvironment('YPM_SPARKLE') &&
      (Platform.isMacOS || Platform.isWindows);

  Future<void> start({Future<void> Function()? savePlayback}) async {
    _savePlayback = savePlayback;
    await session.start(schedule: !native);
    if (!native) return;
    await autoUpdater.setFeedURL(
      '$releasesPage/latest/download/${appcastFileName(Abi.current())}',
    );
    await autoUpdater.setScheduledCheckInterval(autoCheck ? 86400 : 0);
    if (autoCheck) await autoUpdater.checkForUpdates(inBackground: true);
  }

  Future<void> setAutoCheck(bool value) async {
    await session.setAutoCheck(value);
    if (native) await autoUpdater.setScheduledCheckInterval(value ? 86400 : 0);
  }

  Future<void> check() async {
    if (native) {
      await autoUpdater.checkForUpdates(inBackground: false);
    } else {
      await session.check(manual: true);
    }
  }

  Future<InstallResult> _install(ReleaseUpdate update, File file) async {
    await _savePlayback?.call().timeout(const Duration(seconds: 3));
    switch (update.format) {
      case UpdatePackage.dmg:
        await installMacDmg(
          file,
          version: update.version,
          executable: _executable,
        );
        return InstallResult.restart;
      case UpdatePackage.setup:
        openWindowsSetup(file);
        return InstallResult.external;
      case UpdatePackage.portable:
      case UpdatePackage.tarGz:
        return installPortable(file, _executable);
      case UpdatePackage.apk:
        throw const UpdateIntegrityException();
    }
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
