#!/usr/bin/env python3
"""Validate basic Flutter Clean Architecture boundaries.

Usage:
    python validate_structure.py /path/to/flutter/project
"""

from __future__ import annotations

import re
import sys
from pathlib import Path

FORBIDDEN_DOMAIN_IMPORTS = (
    "package:flutter/",
    "package:flutter_riverpod/",
    "package:riverpod",
    "package:dio/",
    "package:http/",
    "package:shared_preferences/",
    "package:hive/",
    "package:sqflite/",
    "dart:io",
)

DIRECT_IO_PATTERNS = (
    r"\bDio\s*\(",
    r"\bhttp\.(get|post|put|patch|delete)\s*\(",
    r"\bSharedPreferences\b",
    r"\bFile\s*\(",
)


def dart_files(path: Path) -> list[Path]:
    return [p for p in path.rglob("*.dart") if not p.name.endswith((".g.dart", ".freezed.dart"))]


def main() -> int:
    root = Path(sys.argv[1] if len(sys.argv) > 1 else ".").resolve()
    lib = root / "lib"

    if not (root / "pubspec.yaml").is_file() or not lib.is_dir():
        print(f"ERROR: {root} is not a Flutter project root.")
        return 2

    errors: list[str] = []

    for path in dart_files(lib):
        text = path.read_text(encoding="utf-8")
        normalized = path.as_posix()

        if "/domain/" in normalized:
            for forbidden in FORBIDDEN_DOMAIN_IMPORTS:
                if forbidden in text:
                    errors.append(f"{path.relative_to(root)}: domain imports {forbidden}")

        if "/presentation/" in normalized:
            for pattern in DIRECT_IO_PATTERNS:
                if re.search(pattern, text):
                    errors.append(
                        f"{path.relative_to(root)}: presentation appears to access infrastructure directly ({pattern})"
                    )

    empty_dirs = [
        path.relative_to(root)
        for path in lib.rglob("*")
        if path.is_dir() and not any(path.iterdir())
    ]
    for path in empty_dirs:
        errors.append(f"{path}: empty directory")

    if errors:
        print("Architecture validation failed:")
        for error in errors:
            print(f"- {error}")
        return 1

    print("Architecture validation passed.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
