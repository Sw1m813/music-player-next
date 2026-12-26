// Copyright (c) 2026 Sw1m813
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:path/path.dart' as p;
import 'package:ypm_extensions_core/net/github_updates.dart';
import 'package:ypm_extensions_core/net/update_session.dart';

const _invalid = UpdateIntegrityException();
const _readOnly = InstallException(UpdatePhase.notWritable);

Future<ProcessResult> _run(String command, List<String> args) async {
  final result = await Process.run(command, args);
  if (result.exitCode != 0) {
    throw ProcessException(
      command,
      args,
      result.stderr as String,
      result.exitCode,
    );
  }
  return result;
}

Future<Map> _info(Directory app) async {
  final path = p.join(app.path, 'Contents', 'Info.plist');
  if (await FileSystemEntity.type(app.path, followLinks: false) !=
          FileSystemEntityType.directory ||
      await FileSystemEntity.type(path, followLinks: false) !=
          FileSystemEntityType.file) {
    throw _invalid;
  }
  final result = await _run('/usr/bin/plutil', [
    '-convert',
    'json',
    '-o',
    '-',
    path,
  ]);
  final info = jsonDecode(result.stdout as String);
  if (info is! Map ||
      info['CFBundleIdentifier'] != 'com.sw1m813.sonara' ||
      info['CFBundleExecutable'] != 'Sonara' ||
      info['CFBundleShortVersionString'] is! String) {
    throw _invalid;
  }
  return info;
}

/// Our DMGs contain a thin Mach-O. Check the header without requiring Xcode
/// command line tools on end-user machines.
Future<void> _validate(Directory app, String version, String? team) async {
  final info = await _info(app);
  if (info['CFBundleShortVersionString'] != version) throw _invalid;
  final binary = File(p.join(app.path, 'Contents', 'MacOS', 'Sonara'));
  if (await FileSystemEntity.type(binary.path, followLinks: false) !=
      FileSystemEntityType.file) {
    throw _invalid;
  }
  final fd = await binary.open();
  try {
    final header = ByteData.sublistView(await fd.read(8));
    final cpu = Abi.current() == Abi.macosArm64 ? 0x0100000c : 0x01000007;
    if (header.lengthInBytes != 8 ||
        header.getUint32(0, Endian.little) != 0xfeedfacf ||
        header.getUint32(4, Endian.little) != cpu) {
      throw _invalid;
    }
  } finally {
    await fd.close();
  }
  // Existing Developer ID installations must never be replaced by an ad-hoc
  // build, or by an application from a different development team.
  final verified = await Process.run('/usr/bin/codesign', [
    '--verify',
    '--deep',
    '--strict',
    if (team != null)
      '-R=anchor apple generic and certificate leaf[subject.OU] = "$team"',
    app.path,
  ]);
  if (verified.exitCode != 0) throw _invalid;
}

/// renamex_np(RENAME_SWAP) exchanges both bundle names in one filesystem
/// operation. The old bundle stays in our private staging directory until the
/// replacement has been accepted by Launch Services.
void _swap(Directory current, Directory staged) {
  final rename = DynamicLibrary.process()
      .lookupFunction<
        Int32 Function(Pointer<Utf8>, Pointer<Utf8>, Uint32),
        int Function(Pointer<Utf8>, Pointer<Utf8>, int)
      >('renamex_np');
  using((arena) {
    final a = current.path.toNativeUtf8(allocator: arena);
    final b = staged.path.toNativeUtf8(allocator: arena);
    if (rename(a, b, 0x00000002) != 0) throw _readOnly;
  });
}

Future<void> _launch(Directory app) async {
  await _run('/usr/bin/open', ['-n', app.path]);
}

Future<void> installMacDmg(
  File dmg, {
  required String version,
  required File executable,
  Future<void> Function(Directory) launch = _launch,
}) async {
  final current = executable.parent.parent.parent;
  if (!current.path.endsWith('.app') ||
      current.path.contains('/AppTranslocation/') ||
      executable.path != p.join(current.path, 'Contents', 'MacOS', 'Sonara')) {
    throw _readOnly;
  }
  final old = await _info(current);
  if (compareReleaseTags(
        version,
        old['CFBundleShortVersionString'] as String,
      ) <=
      0) {
    throw _invalid;
  }
  final signature = await _run('/usr/bin/codesign', ['-dv', current.path]);
  final text = signature.stderr as String;
  final team = RegExp(
    r'^TeamIdentifier=([A-Z0-9]{10})$',
    multiLine: true,
  ).firstMatch(text)?[1];
  if (team == null && !text.contains('Signature=adhoc')) throw _invalid;
  final Directory staging;
  try {
    staging = await current.parent.createTemp('.sonara-update-');
  } on FileSystemException {
    throw _readOnly;
  }

  final staged = Directory(p.join(staging.path, 'Sonara.app'));
  var keepBackup = false;
  try {
    // The volume is outside the download and staging trees. Never recursively
    // delete a mount point, even when macOS reports a busy disk on detach.
    final volume = await Directory.systemTemp.createTemp('sonara-dmg-');
    try {
      await _run('/usr/bin/hdiutil', [
        'attach',
        '-readonly',
        '-nobrowse',
        '-noautoopen',
        '-mountpoint',
        volume.path,
        dmg.path,
      ]);
      try {
        final source = Directory(p.join(volume.path, 'Sonara.app'));
        await _run('/usr/bin/ditto', [source.path, staged.path]);
      } finally {
        await _run('/usr/bin/hdiutil', ['detach', volume.path]);
      }
    } finally {
      try {
        if (await volume.exists()) await volume.delete();
      } on FileSystemException {
        // A busy volume can still be ejected in Finder.
      }
    }
    await _validate(staged, version, team);
    // A second instance may already have updated the same installation.
    if ((await _info(current))['CFBundleShortVersionString'] !=
        old['CFBundleShortVersionString']) {
      throw _invalid;
    }
    _swap(current, staged);
    keepBackup = true;
    try {
      await launch(current);
    } catch (_) {
      _swap(current, staged);
      keepBackup = false;
      rethrow;
    }
    keepBackup = false;
  } finally {
    if (!keepBackup) {
      try {
        await staging.delete(recursive: true);
      } on FileSystemException {
        // A successful swap must still be followed by exiting the old process.
      }
    }
  }
}
