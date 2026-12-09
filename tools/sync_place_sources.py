#!/usr/bin/env python3
"""Embed the canonical Luau source files into the Roblox XML place file."""

from __future__ import annotations

import argparse
import sys
import xml.etree.ElementTree as ET
from pathlib import Path


SCRIPT_MAP = {
    "Config": ("src/Config.lua", "ModuleScript"),
    "Style": ("src/Style.lua", "ModuleScript"),
    "HotelServer": ("src/HotelServer.server.lua", "Script"),
    "HotelClient": ("src/HotelClient.client.lua", "LocalScript"),
    "MotelAtmosphere": ("src/MotelAtmosphere.server.lua", "Script"),
}


def read_sources(repo_root: Path) -> dict[str, tuple[str, str]]:
    sources: dict[str, tuple[str, str]] = {}
    for instance_name, (relative_path, expected_class) in SCRIPT_MAP.items():
        path = repo_root / relative_path
        if not path.is_file():
            raise FileNotFoundError(f"Missing source file: {path}")
        sources[instance_name] = (path.read_text(encoding="utf-8"), expected_class)
    return sources


def item_name(item: ET.Element) -> str | None:
    properties = item.find("Properties")
    if properties is None:
        return None
    name = properties.find("string[@name='Name']")
    return name.text if name is not None else None


def sync_place(input_path: Path, output_path: Path, repo_root: Path) -> None:
    sources = read_sources(repo_root)

    # Register the namespaces used by Roblox XML place files.
    ET.register_namespace("xsi", "http://www.w3.org/2001/XMLSchema-instance")
    ET.register_namespace("xmime", "http://www.w3.org/2005/05/xmlmime")

    tree = ET.parse(input_path)
    root = tree.getroot()
    original_instance_count = sum(1 for _ in root.iter("Item"))
    found: dict[str, int] = {name: 0 for name in sources}

    for item in root.iter("Item"):
        name = item_name(item)
        if name not in sources:
            continue

        text, expected_class = sources[name]
        actual_class = item.attrib.get("class")
        if actual_class != expected_class:
            raise ValueError(
                f"{name}: expected Roblox class {expected_class}, got {actual_class}"
            )

        properties = item.find("Properties")
        assert properties is not None
        source = properties.find("ProtectedString[@name='Source']")
        if source is None:
            raise ValueError(f"{name}: ProtectedString Source property is missing")

        source.text = text
        found[name] += 1

    missing = [name for name, count in found.items() if count == 0]
    duplicates = [name for name, count in found.items() if count > 1]
    if missing or duplicates:
        raise ValueError(f"Script mapping mismatch; missing={missing}, duplicates={duplicates}")

    output_path.parent.mkdir(parents=True, exist_ok=True)
    tree.write(output_path, encoding="utf-8", xml_declaration=False)

    # Re-open the output and verify every embedded source and instance count.
    verified_root = ET.parse(output_path).getroot()
    verified_count = sum(1 for _ in verified_root.iter("Item"))
    if verified_count != original_instance_count:
        raise RuntimeError(
            f"Instance count changed: {original_instance_count} -> {verified_count}"
        )

    verified: dict[str, str] = {}
    for item in verified_root.iter("Item"):
        name = item_name(item)
        if name in sources:
            properties = item.find("Properties")
            source = properties.find("ProtectedString[@name='Source']") if properties is not None else None
            if source is None:
                raise RuntimeError(f"{name}: Source missing after serialization")
            verified[name] = source.text or ""

    for name, (expected, _) in sources.items():
        if verified.get(name) != expected:
            raise RuntimeError(f"{name}: embedded source did not survive XML round-trip")

    print(f"Built {output_path}")
    print(f"Updated {len(sources)} scripts; preserved {verified_count} instances.")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--input", type=Path, default=Path("motella-xml.rbxlx"))
    parser.add_argument("--output", type=Path, default=Path("build/Motella.rbxlx"))
    parser.add_argument("--repo-root", type=Path, default=Path("."))
    args = parser.parse_args()

    try:
        sync_place(args.input, args.output, args.repo_root)
    except Exception as exc:  # Keep CI failures readable.
        print(f"Place sync failed: {exc}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
