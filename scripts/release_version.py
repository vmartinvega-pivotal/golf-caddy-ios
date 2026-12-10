#!/usr/bin/env python3
"""Read the actual XcodeGen build version (not the documentation)."""
import plistlib
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]

if __name__ == "__main__":
    try:
        matches = re.findall(r'^\s*CURRENT_PROJECT_VERSION:\s*"?([1-9][0-9]*)"?\s*$', (ROOT / "project.yml").read_text(encoding="utf-8"), re.MULTILINE)
        if len(matches) != 1:
            raise ValueError("project.yml: se esperaba un único CURRENT_PROJECT_VERSION válido")
        with (ROOT / "GolfCaddy/Resources/Info.plist").open("rb") as f:
            if plistlib.load(f).get("CFBundleVersion") != "$(CURRENT_PROJECT_VERSION)":
                raise ValueError("Info.plist no usa CURRENT_PROJECT_VERSION")
        print("v" + matches[0])
    except (ValueError, OSError, plistlib.InvalidFileException) as exc:
        sys.exit(f"ERROR: {exc}")
