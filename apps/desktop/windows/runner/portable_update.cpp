// Copyright (c) 2026 Sw1m813
// SPDX-License-Identifier: GPL-3.0-or-later

// A portable bundle cannot replace its own loaded DLLs on Windows. The app
// starts a private copy of this helper and waits for "ready" before exiting.
#include <windows.h>
#include <shellapi.h>

#include <filesystem>
#include <fstream>
#include <iterator>
#include <string>
#include <system_error>
#include <vector>

namespace fs = std::filesystem;

namespace {
bool IsLink(const fs::path& path) {
  const DWORD attrs = GetFileAttributesW(path.c_str());
  return attrs != INVALID_FILE_ATTRIBUTES && (attrs & FILE_ATTRIBUTE_REPARSE_POINT);
}

bool Launch(const fs::path& exe) {
  STARTUPINFOW startup{};
  startup.cb = sizeof(startup);
  PROCESS_INFORMATION process{};
  const auto dir = exe.parent_path();
  if (!CreateProcessW(exe.c_str(), nullptr, nullptr, nullptr, FALSE, 0,
                      nullptr, dir.c_str(), &startup, &process)) {
    return false;
  }
  CloseHandle(process.hThread);
  CloseHandle(process.hProcess);
  return true;
}

bool Allowed(const fs::path& name) {
  if (!name.has_parent_path()) {
    return name == L"Sonara.exe" || name == L"SonaraUpdater.exe" ||
           _wcsicmp(name.extension().c_str(), L".dll") == 0;
  }
  return name == L"data/app.so" || name == L"data/icudtl.dat" ||
         name == L"data/flutter_assets";
}

struct Change {
  fs::path name;
  bool saved = false;
  bool installed = false;
};

int Install(DWORD pid, const std::wstring& stage_name) {
  constexpr wchar_t prefix[] = L".sonara-update-";
  if (stage_name.rfind(prefix, 0) != 0 ||
      stage_name.find_first_not_of(L"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_",
                                   std::size(prefix) - 1) != std::wstring::npos ||
      stage_name.size() < std::size(prefix)) {
    return 1;
  }
  HANDLE parent = OpenProcess(SYNCHRONIZE | PROCESS_QUERY_LIMITED_INFORMATION,
                              FALSE, pid);
  if (!parent) return 1;
  std::wstring image(32768, L'\0');
  auto size = static_cast<DWORD>(image.size());
  if (!QueryFullProcessImageNameW(parent, 0, image.data(), &size)) return 1;
  image.resize(size);
  const fs::path exe(image);
  if (exe.filename() != L"Sonara.exe") return 1;
  const auto root = exe.parent_path();
  const auto stage = root / stage_name;
  const auto payload = stage / L"payload";
  const auto backup = stage / L"backup";
  if (IsLink(stage) || IsLink(payload) || IsLink(root / L"data") ||
      IsLink(payload / L"data") || !fs::is_regular_file(payload / L"Sonara.exe") ||
      !fs::is_regular_file(payload / L"data/app.so") ||
      !fs::is_directory(payload / L"data/flutter_assets") ||
      !fs::create_directory(backup)) {
    return 1;
  }

  std::vector<Change> changes;
  for (const auto& dir : {payload, payload / L"data"}) {
    for (const auto& entry : fs::directory_iterator(dir)) {
      const auto name = entry.path().lexically_relative(payload);
      if (name == L"data") continue;
      if (!Allowed(name) || IsLink(entry.path()) || IsLink(root / name) ||
          entry.is_directory() != (name == L"data/flutter_assets") ||
          (fs::exists(root / name) &&
           fs::is_directory(root / name) != entry.is_directory())) {
        return 1;
      }
      changes.push_back({name});
    }
  }
  fs::create_directory(backup / L"data");
  if (!(std::ofstream(stage / L"ready") << "ready")) return 1;
  const auto waited = WaitForSingleObject(parent, 120000);
  CloseHandle(parent);
  if (waited != WAIT_OBJECT_0) return 1;

  std::error_code ec;
  try {
    for (auto& change : changes) {
      const auto target = root / change.name;
      if (fs::exists(target)) {
        fs::rename(target, backup / change.name);
        change.saved = true;
      }
      fs::rename(payload / change.name, target);
      change.installed = true;
    }
    if (Launch(exe)) {
      fs::remove_all(stage, ec);
      return 0;
    }
  } catch (const fs::filesystem_error&) {
    // A scanner or another process may still have the file open.
  }

  // Undo the operations in reverse order. Retain the backup if rollback
  // itself is interrupted, and never delete the user's installation folder.
  for (auto it = changes.rbegin(); it != changes.rend(); ++it) {
    if (it->installed) fs::rename(root / it->name, payload / it->name);
    if (it->saved) fs::rename(backup / it->name, root / it->name);
  }
  fs::remove_all(stage, ec);
  Launch(exe);
  return 2;
}
}  // namespace

int WINAPI wWinMain(HINSTANCE, HINSTANCE, PWSTR, int) {
  int count = 0;
  auto args = CommandLineToArgvW(GetCommandLineW(), &count);
  if (!args || count != 3) return 1;
  try {
    const auto pid = std::stoul(args[1]);
    const std::wstring stage(args[2]);
    LocalFree(args);
    return Install(pid, stage);
  } catch (const std::exception&) {
    return 1;
  }
}
