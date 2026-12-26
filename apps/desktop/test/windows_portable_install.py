# Copyright (c) 2026 Sw1m813
# SPDX-License-Identifier: GPL-3.0-or-later
"""Run the built native helper against an isolated, disposable installation."""

import contextlib
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import time


def exercise(helper: Path, locked: bool) -> None:
    with tempfile.TemporaryDirectory(prefix="Sonara update ") as tmp:
        root = Path(tmp)
        stage = root / ".sonara-update-Abc123"
        payload = stage / "payload"
        for directory in (root, payload):
            (directory / "data/flutter_assets").mkdir(parents=True)
            version = "old" if directory == root else "new"
            (directory / "data/flutter_assets/test").write_text(version)
            (directory / "data/app.so").write_text(version)
            (directory / "data/icudtl.dat").write_text(version)
            (directory / "flutter_windows.dll").write_text(version)
        (root / "personal.txt").write_text("unchanged")
        (root / "data/personal.txt").write_text("unchanged")
        system = Path(os.environ["SystemRoot"]) / "System32"
        # A long-lived loopback ping stands in for the running player. Both
        # fixture programs exit immediately if relaunched without arguments.
        exe = root / "Sonara.exe"
        shutil.copyfile(system / "ping.exe", exe)
        shutil.copyfile(system / "where.exe", payload / "Sonara.exe")
        parent = subprocess.Popen(
            [exe, "-n", "60", "127.0.0.1"], stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
        try:
            with contextlib.ExitStack() as stack:
                if locked:
                    stack.enter_context((root / "data/app.so").open("rb"))
                child = subprocess.Popen([helper, str(parent.pid), stage.name])
                for _ in range(200):
                    if (stage / "ready").exists() or child.poll() is not None:
                        break
                    time.sleep(0.05)
                assert (stage / "ready").exists(), f"helper failed to start: {child.poll()}"
                assert parent.poll() is None
                assert (root / "flutter_windows.dll").read_text() == "old"
                parent.terminate()
                parent.wait(timeout=10)
                assert child.wait(timeout=30) == (2 if locked else 0)
        finally:
            if parent.poll() is None:
                parent.terminate()
                parent.wait(timeout=10)
        expected = "old" if locked else "new"
        for name in ("flutter_windows.dll", "data/app.so", "data/icudtl.dat", "data/flutter_assets/test"):
            assert (root / name).read_text() == expected, name
        assert exe.read_bytes() == (system / ("ping.exe" if locked else "where.exe")).read_bytes()
        assert (root / "personal.txt").read_text() == "unchanged"
        assert (root / "data/personal.txt").read_text() == "unchanged"
        assert not stage.exists()
        print(f"Verified Windows portable update, locked={locked}")
        # Allow the relaunched fixture to exit before its EXE is deleted.
        for _ in range(100):
            try:
                exe.unlink()
                break
            except PermissionError:
                time.sleep(0.05)


if __name__ == "__main__":
    for lock in (False, True):
        exercise(Path(sys.argv[1]).resolve(strict=True), lock)
