// Copyright (c) 2026 Sw1m813
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:ffi' show Abi;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sonara/l10n/l10n.dart';
import 'package:sonara/pages/settings.dart';
import 'package:sonara/state.dart';
import 'package:sonara/updater.dart';
import 'package:ypm_extensions_core/net/github_updates.dart';
import 'package:ypm_extensions_core/net/update_session.dart';

import 'pages_smoke_test.dart' show appFor, prepareEnv;

void main() {
  setUpAll(prepareEnv);

  testWidgets('About offers the matching installer, cancellation and errors', (
    t,
  ) async {
    t.view.physicalSize = mobileLayout
        ? const Size(360, 780)
        : const Size(1240, 1000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final app = AppState();
    final session = Updater.instance.session;
    addTearDown(() {
      session.available = null;
      session.phase = UpdatePhase.idle;
      openSettings(app);
      app.dispose();
    });
    final check = selectRelease(
      [
        {
          'draft': false,
          'prerelease': false,
          'tag_name': 'v99.0.0',
          'assets': [
            {
              'name': 'Sonara-99.0.0-android-arm64.apk',
              'state': 'uploaded',
              'size': 24681012,
              'digest': 'sha256:${'a' * 64}',
            },
          ],
        },
      ],
      currentTag: forkReleaseTag,
      target: updateTarget(Abi.androidArm64),
    );
    session.available = check.update!;
    session.phase = UpdatePhase.ready;
    openSettings(app, SettingsTab.about);
    await t.pumpWidget(
      appFor(app, child: const SettingsPage(isWindows: false)),
    );
    for (var i = 0; i < 8; i++) {
      await t.pump(const Duration(milliseconds: 80));
    }
    expect(find.text(L.updaterInstall), findsOneWidget);
    expect(find.text(L.updaterNewVersion('v99.0.0')), findsOneWidget);
    expect(find.byKey(const ValueKey('release-badge')), findsOneWidget);
    expect(find.text(L.updaterSkip), findsOneWidget);
    expect(find.text(L.aboutAutoCheck), findsOneWidget);
    session.percent = 57;
    session.phase = UpdatePhase.downloading;
    session.onChanged();
    await t.pump();
    expect(find.text(L.actionCancel), findsOneWidget);
    expect(find.text(L.updaterDownloading('57%')), findsOneWidget);
    expect(find.byKey(const ValueKey('install-release')), findsNothing);
    session.phase = UpdatePhase.integrityFailed;
    session.onChanged();
    await t.pump();
    expect(find.text(L.updaterIntegrityFailed), findsOneWidget);
    expect(find.byKey(const ValueKey('install-release')), findsOneWidget);
    session.available = null;
    session.phase = UpdatePhase.current;
    session.onChanged();
    await t.pump();
    expect(find.byKey(const ValueKey('release-badge')), findsNothing);
    expect(find.text(L.updaterUpToDate), findsOneWidget);
    await t.pumpWidget(const SizedBox.shrink());
  });
}
