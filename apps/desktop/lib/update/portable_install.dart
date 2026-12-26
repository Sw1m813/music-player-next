// Copyright (c) 2026 Sw1m813
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:archive/archive_io.dart';
import 'package:ffi/ffi.dart';
import 'package:path/path.dart' as p;
import 'package:ypm_extensions_core/net/github_updates.dart';
import 'package:ypm_extensions_core/net/update_session.dart';

const _invalid = UpdateIntegrityException();
const _readOnly = InstallException(UpdatePhase.notWritable);
const _limit = 512 * 1024 * 1024;

/// Inno Setup handles elevation, previous install location and confirmation.
/// Use the Windows shell API with a file path, never a command line.
void openWindowsSetup(File setup) {
  final execute = DynamicLibrary.open('shell32.dll')
      .lookupFunction<
        IntPtr Function(
          IntPtr,
          Pointer<Utf16>,
          Pointer<Utf16>,
          Pointer<Utf16>,
          Pointer<Utf16>,
          Int32,
        ),
        int Function(
          int,
          Pointer<Utf16>,
          Pointer<Utf16>,
          Pointer<Utf16>,
          Pointer<Utf16>,
          int,
        )
      >('ShellExecuteW');
  using((arena) {
    final path = setup.absolute.path.toNativeUtf16(allocator: arena);
    if (execute(0, nullptr, path, nullptr, nullptr, 1) <= 32) {
      throw const InstallException(UpdatePhase.installFailed);
    }
  });
}

bool _rightMachine(File binary, Abi abi) {
  final file = binary.openSync();
  try {
    final first = ByteData.sublistView(file.readSync(64));
    if (first.lengthInBytes < 64) return false;
    if (abi == Abi.windowsArm64 || abi == Abi.windowsX64) {
      if (first.getUint16(0) != 0x4d5a) return false;
      file.setPositionSync(first.getUint32(60, Endian.little));
      final pe = ByteData.sublistView(file.readSync(6));
      return pe.lengthInBytes == 6 &&
          pe.getUint32(0) == 0x50450000 &&
          pe.getUint16(4, Endian.little) ==
              (abi == Abi.windowsArm64 ? 0xaa64 : 0x8664);
    }
    return first.getUint32(0) == 0x7f454c46 &&
        first.getUint8(4) == 2 &&
        first.getUint16(18, Endian.little) ==
            (abi == Abi.linuxArm64 ? 183 : 62);
  } finally {
    file.closeSync();
  }
}

bool _allowed(String name, bool windows) {
  if (name.startsWith('data/flutter_assets/') || name == 'data/icudtl.dat') {
    return true;
  }
  if (windows) {
    return name == 'data/app.so' ||
        name == 'Sonara.exe' ||
        name == 'SonaraUpdater.exe' ||
        RegExp(r'^[\w.-]+\.dll$', caseSensitive: false).hasMatch(name);
  }
  return name == 'sonara' ||
      name == 'sonara-web-sign-in' ||
      name == 'data/sonara.png' ||
      RegExp(r'^lib/[\w.+-]+\.so(?:\.\d+)*$').hasMatch(name);
}

/// Extract only a Sonara bundle into a fresh private directory. No links,
/// alternate streams, absolute paths, case aliases or arbitrary sibling files.
void extractPortable(File package, Directory payload, Abi abi) {
  final windows = abi == Abi.windowsArm64 || abi == Abi.windowsX64;
  final input = InputFileStream(package.path);
  InputFileStream? tar;
  try {
    final Archive archive;
    if (windows) {
      archive = ZipDecoder().decodeStream(input, verify: true);
    } else {
      final path = p.join(payload.parent.path, 'package.tar');
      final output = OutputFileStream(path);
      try {
        GZipDecoder().decodeStream(
          input,
          output,
          verify: true,
          maxOutputSize: _limit,
        );
      } finally {
        output.closeSync();
      }
      tar = InputFileStream(path);
      archive = TarDecoder().decodeStream(tar, verify: true);
    }
    if (archive.length > 20000) throw _invalid;
    final paths = <String>{};
    var total = 0;
    for (final entry in archive) {
      if (entry.isSymbolicLink || entry.isHardLink) throw _invalid;
      if (entry.isDirectory) continue;
      var name = entry.name
          .replaceAll('\\', '/')
          .replaceFirst(RegExp(r'^\./'), '');
      if (!windows) {
        name = name.replaceFirst(RegExp(r'^(?:bundle|Sonara)/'), '');
      }
      final parts = name.split('/');
      if (!_allowed(name, windows) ||
          !paths.add(windows ? name.toLowerCase() : name) ||
          parts.any(
            (s) =>
                s.isEmpty ||
                s.endsWith('.') ||
                s.endsWith(' ') ||
                s.contains(':') ||
                s.contains('\x00') ||
                (windows &&
                    RegExp(
                      r'^(con|prn|aux|nul|com\d|lpt\d)(\.|$)',
                      caseSensitive: false,
                    ).hasMatch(s)),
          )) {
        throw _invalid;
      }
      total += entry.size;
      if (entry.size < 0 || total > _limit) throw _invalid;
      final file = File(p.joinAll([payload.path, ...parts]));
      file.parent.createSync(recursive: true);
      final output = OutputFileStream(file.path);
      try {
        entry.writeContent(output);
      } finally {
        output.closeSync();
      }
      if (file.lengthSync() != entry.size) throw _invalid;
      if (windows && !name.contains('/') && !_rightMachine(file, abi)) {
        throw _invalid;
      }
      if (!windows && !name.contains('/')) {
        if (!_rightMachine(file, abi)) throw _invalid;
        if (Process.runSync('/bin/chmod', ['755', file.path]).exitCode != 0) {
          throw _readOnly;
        }
      }
    }
    final required = windows
        ? [
            'sonara.exe',
            'flutter_windows.dll',
            'libmpv-2.dll',
            'winsparkle.dll',
            'ypm_qjs.dll',
            'data/app.so',
          ]
        : ['sonara', 'lib/libapp.so', 'lib/libflutter_linux_gtk.so'];
    if (!paths.containsAll([...required, 'data/icudtl.dat']) ||
        !paths.any((name) => name.startsWith('data/flutter_assets/'))) {
      throw _invalid;
    }
  } on ArchiveException {
    throw _invalid;
  } finally {
    tar?.closeSync();
    input.closeSync();
  }
}

Future<void> _waitForWindowsHelper(
  File package,
  Directory stage,
  Directory root,
) async {
  // The helper must be outside the installation while it replaces the locked
  // EXE and DLLs. It opens a handle to this PID before authorizing our exit.
  final helper = await File(p.join(root.path, 'SonaraUpdater.exe'))
      .copy(p.join(package.parent.path, 'SonaraUpdater.exe'));
  await Process.start(
    helper.path,
    ['$pid', p.basename(stage.path)],
    workingDirectory: helper.parent.path,
    mode: ProcessStartMode.detached,
  );
  final ready = File(p.join(stage.path, 'ready'));
  for (var i = 0; i < 100; i++) {
    if (await ready.exists()) return;
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
  throw const InstallException(UpdatePhase.installFailed);
}

/// Linux allows a running executable to be renamed. Replace only bundle-owned
/// files, preserving unrelated files even in a shared extraction directory.
Future<void> applyLinuxBundle(
  Directory root,
  Directory stage,
  Future<void> Function(File) launch,
) async {
  final payload = Directory(p.join(stage.path, 'payload'));
  final backup = Directory(p.join(stage.path, 'backup'));
  final moved = <(File, File?)>[];
  try {
    await for (final entry in payload.list(
      recursive: true,
      followLinks: false,
    )) {
      if (entry is! File) continue;
      final relative = p.relative(entry.path, from: payload.path);
      final target = File(p.join(root.path, relative));
      for (var dir = target.parent; dir.path != root.path; dir = dir.parent) {
        if (await FileSystemEntity.isLink(dir.path)) throw _readOnly;
      }
      await target.parent.create(recursive: true);
      File? previous;
      final type = await FileSystemEntity.type(target.path, followLinks: false);
      if (type != FileSystemEntityType.notFound) {
        if (type != FileSystemEntityType.file) throw _readOnly;
        previous = File(p.join(backup.path, relative));
        await previous.parent.create(recursive: true);
        await target.rename(previous.path);
      }
      moved.add((target, previous));
      await entry.rename(target.path);
    }
    await launch(File(p.join(root.path, 'sonara')));
  } catch (_) {
    for (final (target, previous) in moved.reversed) {
      if (previous != null) {
        await previous.rename(target.path);
      } else if (await target.exists()) {
        await target.delete();
      }
    }
    rethrow;
  }
}

Future<InstallResult> installPortable(File package, File executable) async {
  final root = executable.parent;
  final windows = Platform.isWindows;
  if (p.basename(executable.path) != (windows ? 'Sonara.exe' : 'sonara') ||
      !await File(p.join(root.path, 'data', 'icudtl.dat')).exists()) {
    throw _readOnly;
  }
  final Directory stage;
  try {
    stage = await root.createTemp('.sonara-update-');
  } on FileSystemException {
    throw _readOnly;
  }
  var handedOff = false;
  var launched = false;
  try {
    final payload = await Directory(p.join(stage.path, 'payload')).create();
    await Isolate.run(() => extractPortable(package, payload, Abi.current()));
    if (windows) {
      await _waitForWindowsHelper(package, stage, root);
      handedOff = true;
      return InstallResult.externalRestart;
    }
    await applyLinuxBundle(root, stage, (file) async {
      await Process.start(
        file.path,
        const [],
        workingDirectory: root.path,
        mode: ProcessStartMode.detached,
      );
    });
    launched = true;
    return InstallResult.restart;
  } finally {
    // A surviving backup after an interrupted rollback must not be deleted.
    if (!handedOff) {
      try {
        final backup = Directory(p.join(stage.path, 'backup'));
        if (launched ||
            !await backup.exists() ||
            !await backup.list(recursive: true).any((e) => e is File)) {
          await stage.delete(recursive: true);
        }
      } on FileSystemException {
        // Cleanup must not prevent exit after a successful relaunch.
      }
    }
  }
}
