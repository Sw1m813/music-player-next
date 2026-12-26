#!/usr/bin/env python3
"""Reject a Windows bundle containing executables for the wrong architecture."""

import argparse
import json
import struct
from pathlib import Path

MACHINES = {"x64": 0x8664, "arm64": 0xAA64}
REQUIRED = {"sonara.exe", "sonaraupdater.exe", "flutter_windows.dll", "libmpv-2.dll", "winsparkle.dll", "ypm_qjs.dll"}


def pe_machine(path: Path) -> int:
    with path.open("rb") as binary:
        if binary.read(2) != b"MZ":
            raise ValueError(f"Not a PE executable: {path}")
        binary.seek(0x3C)
        offset = binary.read(4)
        if len(offset) != 4:
            raise ValueError(f"Truncated DOS header: {path}")
        binary.seek(struct.unpack("<I", offset)[0])
        header = binary.read(6)
        if len(header) != 6 or header[:4] != b"PE\0\0":
            raise ValueError(f"Invalid PE header: {path}")
        return struct.unpack("<H", header[4:])[0]


def verify_bundle(root: Path, arch: str) -> list[dict[str, str]]:
    binaries = sorted(p for p in root.rglob("*") if p.suffix.lower() in {".exe", ".dll"})
    missing = REQUIRED - {p.name.lower() for p in binaries}
    if missing:
        raise ValueError(f"Incomplete Windows bundle: missing {', '.join(sorted(missing))}")
    report = []
    for binary in binaries:
        machine = pe_machine(binary)
        if machine != MACHINES[arch]:
            raise ValueError(
                f"Wrong architecture: {binary.relative_to(root)} has PE machine "
                f"0x{machine:04x}; expected {arch} (0x{MACHINES[arch]:04x})"
            )
        report.append({"path": binary.relative_to(root).as_posix(), "architecture": arch})
    return report


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("arch", choices=MACHINES)
    parser.add_argument("bundle", type=Path)
    parser.add_argument("--report", type=Path)
    args = parser.parse_args()
    report = verify_bundle(args.bundle, args.arch)
    if args.report:
        args.report.parent.mkdir(parents=True, exist_ok=True)
        args.report.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    print(f"Verified {len(report)} native {args.arch} PE executables in {args.bundle}")


if __name__ == "__main__":
    main()
