#!/usr/bin/env python3
"""Validate HearthCore TOC files and .pkgmeta packaging structure."""

import hashlib
from pathlib import Path
import xml.etree.ElementTree as ET
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

TOC_TARGETS = [
    ("HearthCore.toc", True),
    ("HearthCore_Minimap/HearthCore_Minimap.toc", False),
    ("HearthCore_Chat/HearthCore_Chat.toc", False),
    ("HearthCore_BiS/HearthCore_BiS.toc", False),
    ("HearthCore_BiS_Data/HearthCore_BiS_Data.toc", False),
    ("HearthCore_Export/HearthCore_Export.toc", False),
    ("HearthCore_Loot/HearthCore_Loot.toc", False),
    ("HearthCore_QoL/HearthCore_QoL.toc", False),
]

REQUIRED_HEADERS = ("Interface", "Title", "Notes", "Author", "Version", "IconTexture")


def validate_toc(rel_path: str, is_root: bool) -> list[str]:
    errors: list[str] = []
    full_path = os.path.join(ROOT, rel_path)
    if not os.path.isfile(full_path):
        return [f"Missing TOC file: {rel_path}"]

    toc_dir = os.path.dirname(full_path)
    if not is_root:
        folder_name = os.path.basename(toc_dir)
        expected_toc = f"{folder_name}.toc"
        if os.path.basename(full_path) != expected_toc:
            errors.append(f"{rel_path}: TOC filename must match folder ({expected_toc})")

    headers: dict[str, str] = {}
    with open(full_path, "r", encoding="utf-8") as handle:
        for line_no, raw_line in enumerate(handle, start=1):
            line = raw_line.strip()
            if not line or line.startswith("#") and not line.startswith("##"):
                continue
            if line.startswith("##"):
                match = re.match(r"^##\s*([^:]+):\s*(.*)$", line)
                if match:
                    headers[match.group(1).strip()] = match.group(2).strip()
                continue

            # File entry
            normalized = line.replace("\\", os.sep)
            file_path = os.path.join(toc_dir, normalized)
            if not os.path.isfile(file_path):
                errors.append(f"{rel_path}:{line_no}: Referenced file not found: {line}")

    for key in REQUIRED_HEADERS:
        if not headers.get(key):
            errors.append(f"{rel_path}: Missing required header '## {key}:'")

    iface = headers.get("Interface", "")
    iface_tokens = [tok.strip() for tok in iface.split(",") if tok.strip()]
    if "16001" not in iface_tokens:
        errors.append(f"{rel_path}: ## Interface must include 16001 (got '{iface}')")

    if is_root and headers.get("X-Curse-Project-ID") != "1870555":
        errors.append(
            f"{rel_path}: Expected ## X-Curse-Project-ID: 1870555 (got '{headers.get('X-Curse-Project-ID')}')"
        )

    return errors


def validate_pkgmeta() -> list[str]:
    errors: list[str] = []
    pkgmeta_path = os.path.join(ROOT, ".pkgmeta")
    if not os.path.isfile(pkgmeta_path):
        return ["Missing .pkgmeta"]

    with open(pkgmeta_path, "r", encoding="utf-8") as handle:
        content = handle.read()

    if "package-as: HearthCore" not in content:
        errors.append(".pkgmeta: Missing 'package-as: HearthCore'")

    in_move = False
    for raw_line in content.splitlines():
        if raw_line.strip() == "move-folders:":
            in_move = True
            continue
        if in_move:
            if not raw_line.startswith(" ") and raw_line.strip():
                in_move = False
                continue
            match = re.match(r"^\s+HearthCore/([^:]+):\s*(\S+)\s*$", raw_line)
            if match:
                src_folder = os.path.join(ROOT, match.group(1))
                if not os.path.isdir(src_folder):
                    errors.append(f".pkgmeta: move-folders source does not exist: {match.group(1)}")

    return errors


def package_files():
    root = Path(ROOT)
    yield root / "LICENSE"
    for rel, _ in TOC_TARGETS:
        toc = root / rel
        yield toc
        for line in toc.read_text(encoding="utf-8").splitlines():
            if line.strip() and not line.startswith("#"):
                yield toc.parent / line.strip().replace("\\", "/")
    for node in ET.parse(root / "Libs/embeds.xml").getroot():
        yield root / "Libs" / node.attrib["file"].replace("\\", "/")


def validate_libraries():
    root = Path(ROOT)
    expected = {}
    for line in (root / "scripts/libs.sha256").read_text().splitlines():
        digest, filename = line.split()
        expected[filename] = digest
    actual = {}
    for path in package_files():
        if not path.is_file() or root not in path.resolve().parents:
            return [f"Invalid package path {path}"]
        if path.suffix == ".lua" and path.is_relative_to(root / "Libs"):
            actual[path.relative_to(root).as_posix()] = hashlib.sha256(path.read_text(encoding="utf8").encode()).hexdigest()
    return [] if actual == expected else ["Library manifest mismatch. Review Libs and scripts/libs.sha256."]


def main() -> int:
    all_errors: list[str] = []
    for rel_path, is_root in TOC_TARGETS:
        all_errors.extend(validate_toc(rel_path, is_root))
    all_errors.extend(validate_pkgmeta())
    all_errors.extend(validate_libraries())

    if all_errors:
        for err in all_errors:
            print(f"ERROR: {err}", file=sys.stderr)
        return 1

    print("Validation passed: all TOC files, referenced scripts, and .pkgmeta targets are valid.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
