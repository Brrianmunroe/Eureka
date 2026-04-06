#!/usr/bin/env python3
"""
Copy Eureka icon SVGs from Eureka/Icons into Assets.xcassets imagesets.

Navigation arrows and dropdown chevrons use Filled=No; other icons use Filled=Yes.
Run from repo root:  python3 scripts/sync_icon_assets.py
"""
from __future__ import annotations

import json
import shutil
import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
EUREKA = REPO_ROOT / "Eureka"
ICONS_DIR = EUREKA / "Icons"
ASSETS_DIR = EUREKA / "Assets.xcassets"

FILLED_YES = ", Filled=Yes.svg"
FILLED_NO = ", Filled=No.svg"


def imageset_contents_json() -> dict:
    return {
        "images": [{"filename": "icon.svg", "idiom": "universal"}],
        "info": {"author": "xcode", "version": 1},
        "properties": {"preserves-vector-representation": True},
    }


def sync() -> int:
    if not ICONS_DIR.is_dir():
        print(f"Missing icons folder: {ICONS_DIR}", file=sys.stderr)
        return 1

    pairs: list[tuple[str, str]] = []
    for state in ("Default", "Pressed", "Disabled"):
        pairs += [
            (f"EurekaIconMenu{state}", f"Type=Menu, State={state}, Size=md{FILLED_YES}"),
            (
                f"EurekaIconChevronRight{state}",
                f"Type=Chevron-Right, State={state}, Size=md{FILLED_YES}",
            ),
            (f"EurekaIconArrowLeft{state}", f"Type=Arrow-Left, State={state}, Size=md{FILLED_NO}"),
            (
                f"EurekaIconArrowRight{state}",
                f"Type=Arrow-Right, State={state}, Size=md{FILLED_NO}",
            ),
            (
                f"EurekaIconChevronDown{state}",
                f"Type=Chevron-Down, State={state}, Size=md{FILLED_NO}",
            ),
            (f"EurekaIconCancel{state}", f"Type=Cancel, State={state}, Size=md{FILLED_YES}"),
            (f"EurekaIconSearch{state}Sm", f"Type=Search, State={state}, Size=sm{FILLED_YES}"),
            (f"EurekaIconSearch{state}Md", f"Type=Search, State={state}, Size=md{FILLED_YES}"),
            (f"EurekaIconCalendar{state}Sm", f"Type=Calendar, State={state}, Size=sm{FILLED_YES}"),
            (f"EurekaIconCalendar{state}Md", f"Type=Calendar, State={state}, Size=md{FILLED_YES}"),
        ]

    errors = 0
    for imageset_name, source_name in pairs:
        src = ICONS_DIR / source_name
        if not src.is_file():
            print(f"Missing source: {src.relative_to(REPO_ROOT)}", file=sys.stderr)
            errors += 1
            continue
        dest_dir = ASSETS_DIR / f"{imageset_name}.imageset"
        dest_dir.mkdir(parents=True, exist_ok=True)
        contents_path = dest_dir / "Contents.json"
        if not contents_path.is_file():
            contents_path.write_text(json.dumps(imageset_contents_json(), indent=2))
        shutil.copy2(src, dest_dir / "icon.svg")

    if errors:
        print(f"Failed with {errors} missing file(s).", file=sys.stderr)
        return 1
    print(f"Synced {len(pairs)} imagesets (arrows/chevron-down Filled=No, others Filled=Yes).")
    return 0


if __name__ == "__main__":
    raise SystemExit(sync())
