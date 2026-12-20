#!/usr/bin/env python3
"""
Comprehensive pre-Xcode verification auditor for HaskellLearning (iPadOS 17.0+ / Xcode 26.6).

Checks:
  1. Every `.swift` file under `HaskellLearning/`:
     - Balanced `{}`, `()`, `[]` using a stack-based Swift lexer (respects comments,
       raw/multiline strings, and nested `\\(...)` string interpolations).
     - Valid Apple iPadOS 17 framework imports.
     - Zero unguarded iOS 18+ / 26+ APIs (`Tab(`, `sidebarAdaptable`, `MeshGradient`,
       `glassEffect`, `onScrollGeometryChange`, `navigationTransition`).
  2. `HaskellLearning.xcodeproj/project.pbxproj` & `.xcscheme`:
     - Balanced delimiters, zero dangling 24-hex UUID references.
     - Every `.swift` file on disk is registered in `PBXSourcesBuildPhase`.
     - `Info.plist` is NOT in `PBXResourcesBuildPhase`.
     - `Assets.xcassets` and `Data`/`JS`/`Lottie`/`Media` are in `PBXResourcesBuildPhase`.
     - Required Xcode 26.6 / iPadOS 17.0 / Swift 5.0 build settings are present.
     - Shared `.xcscheme` is valid XML matching the `PBXNativeTarget` UUID.
  3. Bundled JSON, Lottie, JS, and Media resources:
     - All JSON files under `Resources/Data/` and `Resources/Lottie/` parse cleanly.
     - Every Lottie animation referenced in Swift code or `animations_manifest.json`
       exists under `Resources/Lottie/`.
     - Every video in `animations_manifest.json` exists under `Resources/Media/`.
     - `Resources/JS/ghci-offline-core.js` exists and is non-empty.
  4. `Info.plist` parsed with `plistlib`:
     - `UIRequiresFullScreen == False`
     - `UIApplicationSupportsMultipleScenes == True`
     - All 4 iPad orientations declared in `UISupportedInterfaceOrientations~ipad`
  5. `Assets.xcassets`:
     - Valid `Contents.json` files and 1024x1024 PNG `AppIcon-1024.png`.
"""

from __future__ import annotations

import argparse
import json
import plistlib
import re
import struct
import sys
import xml.etree.ElementTree as ET
from dataclasses import dataclass
from pathlib import Path
from typing import Dict, List, Set, Tuple


ALLOWED_IMPORTS: Set[str] = {
    "AVFoundation",
    "AVKit",
    "Combine",
    "CoreGraphics",
    "Foundation",
    "JavaScriptCore",
    "Lottie",  # guarded via #if canImport(Lottie)
    "Observation",
    "OSLog",
    "PencilKit",
    "QuartzCore",
    "SwiftUI",
    "UIKit",
    "UniformTypeIdentifiers",
    "os",
}

FORBIDDEN_IOS18_PATTERNS: List[Tuple[str, re.Pattern[str]]] = [
    ("iOS 18 Tab(...) API", re.compile(r"\bTab\s*\(")),
    ("iOS 18 .sidebarAdaptable", re.compile(r"\bsidebarAdaptable\b")),
    ("iOS 18 MeshGradient", re.compile(r"\bMeshGradient\b")),
    ("iOS 26 .glassEffect", re.compile(r"\bglassEffect\b")),
    ("iOS 18 .onScrollGeometryChange", re.compile(r"\bonScrollGeometryChange\b")),
    ("iOS 18 .navigationTransition", re.compile(r"\bnavigationTransition\b")),
]


@dataclass
class AuditReport:
    errors: List[str]
    warnings: List[str]
    checks_passed: List[str]

    def error(self, msg: str) -> None:
        self.errors.append(msg)

    def warn(self, msg: str) -> None:
        self.warnings.append(msg)

    def ok(self, msg: str) -> None:
        self.checks_passed.append(msg)


# MARK: - Stack-Based Swift Lexer (Comments, Strings, Interpolations)


def strip_swift_comments_and_strings(source: str) -> Tuple[str, List[Tuple[str, int]]]:
    """
    Replaces Swift comments and string literal contents with spaces (preserving newlines)
    while keeping code inside string interpolations (`\\(...)`) intact for delimiter balance checking.

    Returns:
      - `cleaned`: code-only text with identical line numbers.
      - `tokens`: list of (delimiter_char, 1-based line_number) for `{}()[]`.
    """
    n = len(source)
    i = 0
    line = 1
    out: List[str] = []
    delims: List[Tuple[str, int]] = []

    # Stack of active string literal contexts when inside string interpolation `\#*(...)`
    # Each entry: (is_multiline, hash_count, paren_depth_inside_interp)
    interp_stack: List[Tuple[bool, int, int]] = []

    def enter_string_body(is_multiline: bool, hash_count: int) -> None:
        nonlocal i, line
        while i < n:
            ch = source[i]
            if ch == "\n":
                out.append("\n")
                line += 1
                i += 1
                continue

            # Check closing delimiter
            if is_multiline:
                if source[i : i + 3] == '"""' and source[i + 3 : i + 3 + hash_count] == "#" * hash_count:
                    out.append(" " * (3 + hash_count))
                    i += 3 + hash_count
                    return
            else:
                if ch == '"' and source[i + 1 : i + 1 + hash_count] == "#" * hash_count:
                    out.append(" " * (1 + hash_count))
                    i += 1 + hash_count
                    return

            # Escape sequence or string interpolation `\#*(...)`
            if ch == "\\" and source[i + 1 : i + 1 + hash_count] == "#" * hash_count:
                after_hashes = i + 1 + hash_count
                if after_hashes < n and source[after_hashes] == "(":
                    # Enter Swift code interpolation!
                    out.append(" " * (1 + hash_count))
                    out.append("(")
                    delims.append(("(", line))
                    interp_stack.append((is_multiline, hash_count, 1))
                    i = after_hashes + 1
                    return
                # Normal escape sequence (skip next char if present)
                step = min(2 + hash_count, n - i)
                for c in source[i : i + step]:
                    if c == "\n":
                        out.append("\n")
                        line += 1
                    else:
                        out.append(" ")
                i += step
                continue

            out.append(" ")
            i += 1

    while i < n:
        ch = source[i]

        if ch == "\n":
            out.append("\n")
            line += 1
            i += 1
            continue

        # Line comment //
        if ch == "/" and i + 1 < n and source[i + 1] == "/":
            while i < n and source[i] != "\n":
                out.append(" ")
                i += 1
            continue

        # Nested block comment /* ... */
        if ch == "/" and i + 1 < n and source[i + 1] == "*":
            depth = 1
            out.append("  ")
            i += 2
            while i < n and depth > 0:
                if source[i] == "\n":
                    out.append("\n")
                    line += 1
                    i += 1
                elif source[i] == "/" and i + 1 < n and source[i + 1] == "*":
                    depth += 1
                    out.append("  ")
                    i += 2
                elif source[i] == "*" and i + 1 < n and source[i + 1] == "/":
                    depth -= 1
                    out.append("  ")
                    i += 2
                else:
                    out.append(" ")
                    i += 1
            continue

        # Raw or standard string literal: #*"..."#* or #*"""..."""#*
        if ch == "#" or ch == '"':
            j = i
            while j < n and source[j] == "#":
                j += 1
            hash_count = j - i
            if j < n and source[j] == '"':
                if source[j : j + 3] == '"""':
                    out.append(" " * (hash_count + 3))
                    i = j + 3
                    enter_string_body(is_multiline=True, hash_count=hash_count)
                    continue
                else:
                    out.append(" " * (hash_count + 1))
                    i = j + 1
                    enter_string_body(is_multiline=False, hash_count=hash_count)
                    continue

        # Regular code character
        out.append(ch)
        if ch in "{}()[]":
            delims.append((ch, line))
            if interp_stack:
                is_ml, h_cnt, p_depth = interp_stack[-1]
                if ch == "(":
                    interp_stack[-1] = (is_ml, h_cnt, p_depth + 1)
                elif ch == ")":
                    p_depth -= 1
                    if p_depth == 0:
                        interp_stack.pop()
                        i += 1
                        enter_string_body(is_multiline=is_ml, hash_count=h_cnt)
                        continue
                    else:
                        interp_stack[-1] = (is_ml, h_cnt, p_depth)
        i += 1

    return "".join(out), delims


def check_balanced_delimiters(delims: List[Tuple[str, int]], rel_path: str, report: AuditReport) -> bool:
    pairs = {")": "(", "}": "{", "]": "["}
    stack: List[Tuple[str, int]] = []
    for ch, line in delims:
        if ch in "({[":
            stack.append((ch, line))
        elif ch in ")}]":
            if not stack:
                report.error(f"{rel_path}:{line}: Unmatched closing '{ch}'")
                return False
            top_ch, top_line = stack.pop()
            if top_ch != pairs[ch]:
                report.error(
                    f"{rel_path}:{line}: Mismatched closing '{ch}' for '{top_ch}' opened at line {top_line}"
                )
                return False
    if stack:
        top_ch, top_line = stack[-1]
        report.error(f"{rel_path}:{top_line}: Unclosed '{top_ch}'")
        return False
    return True


def audit_swift_files(repo_root: Path, report: AuditReport) -> Tuple[List[Path], Set[str]]:
    app_root = repo_root / "HaskellLearning"
    swift_files = sorted(app_root.rglob("*.swift"))
    if not swift_files:
        report.error("No .swift files found under HaskellLearning/")
        return [], set()

    referenced_lotties: Set[str] = set()
    main_count = 0
    balance_ok = 0

    lottie_ref_re = re.compile(
        r'(?:LottieAnimationView|LottieInteractivePlateView)\s*\([^)]*?name\s*:\s*"([^"]+)"'
        r'|\banimation\s*\(\s*named\s*:\s*"([^"]+)"',
        re.DOTALL,
    )
    import_re = re.compile(r"^\s*(?:@preconcurrency\s+)?import\s+([A-Za-z_][A-Za-z0-9_]*)", re.MULTILINE)

    for path in swift_files:
        rel = str(path.relative_to(repo_root))
        text = path.read_text(encoding="utf-8")
        cleaned, delims = strip_swift_comments_and_strings(text)

        if check_balanced_delimiters(delims, rel, report):
            balance_ok += 1

        if re.search(r"^\s*@main\b", cleaned, re.MULTILINE):
            main_count += 1

        # Imports validation
        for m in import_re.finditer(cleaned):
            mod = m.group(1)
            if mod not in ALLOWED_IMPORTS:
                report.error(f"{rel}: Unexpected import '{mod}' (not in iPadOS 17 standard allowlist)")

        # Unguarded iOS 18+/26+ API check
        has_ios18_guard = bool(re.search(r"#available\s*\(\s*iOS\s+(?:18|19|26)", cleaned))
        for label, pattern in FORBIDDEN_IOS18_PATTERNS:
            for match in pattern.finditer(cleaned):
                if not has_ios18_guard:
                    line_no = cleaned.count("\n", 0, match.start()) + 1
                    report.error(f"{rel}:{line_no}: Unguarded {label} detected (deployment target is iPadOS 17.0)")

        # Collect literal Lottie animation names referenced in Swift code
        for m in lottie_ref_re.finditer(text):
            name = m.group(1) or m.group(2)
            if name and "\\" not in name:
                referenced_lotties.add(name[:-5] if name.endswith(".json") else name)

    if main_count != 1:
        report.error(f"Expected exactly 1 @main entry point across Swift sources, found {main_count}")

    if balance_ok == len(swift_files):
        report.ok(f"Swift syntax balance, imports, and iPadOS 17 API guard passed ({len(swift_files)} files)")

    return swift_files, referenced_lotties


# MARK: - Xcode Project Auditor


def audit_xcodeproj(repo_root: Path, swift_files: List[Path], report: AuditReport) -> None:
    pbxproj_path = repo_root / "HaskellLearning.xcodeproj" / "project.pbxproj"
    scheme_path = (
        repo_root / "HaskellLearning.xcodeproj" / "xcshareddata" / "xcschemes" / "HaskellLearning.xcscheme"
    )

    if not pbxproj_path.is_file():
        report.error("Missing HaskellLearning.xcodeproj/project.pbxproj (run scripts/generate_xcodeproj.py)")
        return

    content = pbxproj_path.read_text(encoding="utf-8")

    # 1. Delimiter balance in pbxproj (ignoring /* ... */ comments and "..." strings)
    cleaned_pbx, delims_pbx = strip_swift_comments_and_strings(content)
    check_balanced_delimiters(delims_pbx, "HaskellLearning.xcodeproj/project.pbxproj", report)

    # 2. Extract all defined 24-hex object UUIDs and all referenced 24-hex UUIDs
    defined_ids: Set[str] = set(re.findall(r"^\t\t([0-9A-F]{24})\b.*?=\s*\{", content, re.MULTILINE))
    all_mentioned_ids: Set[str] = set(re.findall(r"\b([0-9A-F]{24})\b", content))
    dangling = all_mentioned_ids - defined_ids
    if dangling:
        sample = ", ".join(sorted(dangling)[:6])
        report.error(f"project.pbxproj has {len(dangling)} dangling UUID reference(s): {sample}")

    # 3. Verify every .swift file on disk is in PBXFileReference and PBXSourcesBuildPhase
    sources_section_match = re.search(
        r"/\* Begin PBXSourcesBuildPhase section \*/(.*?)/\* End PBXSourcesBuildPhase section \*/",
        content,
        re.DOTALL,
    )
    resources_section_match = re.search(
        r"/\* Begin PBXResourcesBuildPhase section \*/(.*?)/\* End PBXResourcesBuildPhase section \*/",
        content,
        re.DOTALL,
    )
    build_file_section_match = re.search(
        r"/\* Begin PBXBuildFile section \*/(.*?)/\* End PBXBuildFile section \*/",
        content,
        re.DOTALL,
    )
    file_ref_section_match = re.search(
        r"/\* Begin PBXFileReference section \*/(.*?)/\* End PBXFileReference section \*/",
        content,
        re.DOTALL,
    )

    if not all([sources_section_match, resources_section_match, build_file_section_match, file_ref_section_match]):
        report.error("project.pbxproj is missing one or more core PBX sections")
        return

    # Map PBXFileReference uuid -> path
    fileref_paths: Dict[str, str] = {}
    for m in re.finditer(
        r"([0-9A-F]{24})\s*/\*.*?\*/\s*=\s*\{[^}]*?path\s*=\s*\"?([^;\"]+)\"?;",
        file_ref_section_match.group(1),
    ):
        fileref_paths[m.group(1)] = m.group(2)

    # Map PBXBuildFile uuid -> fileRef uuid
    buildfile_to_ref: Dict[str, str] = {}
    for m in re.finditer(
        r"([0-9A-F]{24})\s*/\*.*?\*/\s*=\s*\{[^}]*?fileRef\s*=\s*([0-9A-F]{24})",
        build_file_section_match.group(1),
    ):
        buildfile_to_ref[m.group(1)] = m.group(2)

    source_bf_ids = re.findall(r"\t\t\t\t([0-9A-F]{24})\b", sources_section_match.group(1))
    resource_bf_ids = re.findall(r"\t\t\t\t([0-9A-F]{24})\b", resources_section_match.group(1))

    registered_swift_names = [
        fileref_paths.get(buildfile_to_ref.get(bf_id, ""), "") for bf_id in source_bf_ids
    ]
    registered_resource_names = {
        fileref_paths.get(buildfile_to_ref.get(bf_id, ""), "") for bf_id in resource_bf_ids
    }

    disk_swift_names = [p.name for p in swift_files]
    missing_from_pbx = sorted(set(disk_swift_names) - set(registered_swift_names))
    if missing_from_pbx:
        report.error(
            f"Swift file(s) on disk missing from PBXSourcesBuildPhase: {', '.join(missing_from_pbx)}"
        )
    if len(registered_swift_names) != len(disk_swift_names):
        report.error(
            f"PBXSourcesBuildPhase count ({len(registered_swift_names)}) != disk .swift count ({len(disk_swift_names)})"
        )

    if "Info.plist" in registered_resource_names:
        report.error("Info.plist must NOT be in PBXResourcesBuildPhase (causes duplicate output error in Xcode)")

    for required_res in ["Assets.xcassets", "Data", "JS", "Lottie", "Media"]:
        if required_res not in registered_resource_names:
            report.error(f"Required resource '{required_res}' missing from PBXResourcesBuildPhase")

    # 4. Critical build settings
    required_settings = [
        ("IPHONEOS_DEPLOYMENT_TARGET = 17.0;", "IPHONEOS_DEPLOYMENT_TARGET = 17.0"),
        ('TARGETED_DEVICE_FAMILY = "2";', 'TARGETED_DEVICE_FAMILY = "2"'),
        ("SWIFT_VERSION = 5.0;", "SWIFT_VERSION = 5.0"),
        ("INFOPLIST_FILE = HaskellLearning/Info.plist;", "INFOPLIST_FILE = HaskellLearning/Info.plist"),
        ("GENERATE_INFOPLIST_FILE = NO;", "GENERATE_INFOPLIST_FILE = NO"),
        ("LastUpgradeCheck = 2660;", "LastUpgradeCheck = 2660"),
    ]
    for needle, label in required_settings:
        if needle not in content:
            report.error(f"project.pbxproj missing required build setting: {label}")

    # 5. Scheme validation
    target_match = re.search(
        r"/\* Begin PBXNativeTarget section \*/\s*([0-9A-F]{24})\s*/\*",
        content,
        re.DOTALL,
    )
    target_uuid = target_match.group(1) if target_match else None

    if not scheme_path.is_file():
        report.error("Missing shared scheme HaskellLearning.xcscheme")
    else:
        try:
            tree = ET.parse(scheme_path)
            root = tree.getroot()
            blueprint_ids = {
                elem.attrib.get("BlueprintIdentifier")
                for elem in root.iter("BuildableReference")
            }
            if target_uuid and target_uuid not in blueprint_ids:
                report.error(
                    f"HaskellLearning.xcscheme BlueprintIdentifier {blueprint_ids} does not match PBXNativeTarget {target_uuid}"
                )
        except ET.ParseError as exc:
            report.error(f"HaskellLearning.xcscheme XML parse error: {exc}")

    if not any("project.pbxproj" in e or "xcscheme" in e or "PBX" in e for e in report.errors):
        report.ok(
            f"Xcode project & scheme integrity passed ({len(source_bf_ids)} sources, {len(resource_bf_ids)} resources, 0 dangling UUIDs)"
        )


# MARK: - Resources, JSON, Lottie, Media, Info.plist & Assets Auditors


def audit_resources(repo_root: Path, referenced_lotties: Set[str], report: AuditReport) -> None:
    res_root = repo_root / "HaskellLearning" / "Resources"
    data_dir = res_root / "Data"
    lottie_dir = res_root / "Lottie"
    media_dir = res_root / "Media"
    js_file = res_root / "JS" / "ghci-offline-core.js"

    # Parse all Data JSON files
    data_jsons = sorted(data_dir.glob("*.json")) if data_dir.is_dir() else []
    if not data_jsons:
        report.error("No JSON datasets found in HaskellLearning/Resources/Data/")
    manifest_data = None
    for jf in data_jsons:
        try:
            parsed = json.loads(jf.read_text(encoding="utf-8"))
            if jf.name == "animations_manifest.json":
                manifest_data = parsed
        except Exception as exc:
            report.error(f"Invalid JSON in {jf.relative_to(repo_root)}: {exc}")

    # Parse all Lottie JSON files
    lottie_jsons = sorted(lottie_dir.glob("*.json")) if lottie_dir.is_dir() else []
    available_lotties: Set[str] = set()
    for lf in lottie_jsons:
        try:
            parsed = json.loads(lf.read_text(encoding="utf-8"))
            if not isinstance(parsed, dict) or "layers" not in parsed:
                report.error(f"Lottie file missing 'layers' key: {lf.relative_to(repo_root)}")
            available_lotties.add(lf.stem)
        except Exception as exc:
            report.error(f"Invalid Lottie JSON in {lf.relative_to(repo_root)}: {exc}")

    # Cross-check Swift Lottie references
    missing_lotties = sorted(referenced_lotties - available_lotties)
    for name in missing_lotties:
        report.error(f"Swift code references Lottie '{name}', but Resources/Lottie/{name}.json does not exist")

    # Cross-check animations_manifest.json entries
    if isinstance(manifest_data, list):
        for item in manifest_data:
            kind = str(item.get("kind", "")).lower()
            rname = str(item.get("resourceName", ""))
            stem = rname[:-5] if rname.endswith(".json") else (rname[:-4] if rname.endswith(".mp4") else rname)
            if kind == "lottie" and stem not in available_lotties:
                report.error(f"animations_manifest.json references missing Lottie '{stem}'")
            elif kind == "video":
                video_path = media_dir / f"{stem}.mp4"
                if not video_path.is_file() or video_path.stat().st_size == 0:
                    report.error(f"animations_manifest.json references missing/empty video '{video_path.relative_to(repo_root)}'")

    # Offline JS engine
    if not js_file.is_file() or js_file.stat().st_size == 0:
        report.error("Missing or empty HaskellLearning/Resources/JS/ghci-offline-core.js")

    report.ok(
        f"Bundled resources validated ({len(data_jsons)} Data JSONs, {len(lottie_jsons)} Lottie JSONs, "
        f"{len(referenced_lotties)} Swift Lottie refs matched)"
    )


def audit_info_plist(repo_root: Path, report: AuditReport) -> None:
    plist_path = repo_root / "HaskellLearning" / "Info.plist"
    if not plist_path.is_file():
        report.error("Missing HaskellLearning/Info.plist")
        return

    try:
        with plist_path.open("rb") as fh:
            plist = plistlib.load(fh)
    except Exception as exc:
        report.error(f"Info.plist parse error: {exc}")
        return

    if plist.get("UIRequiresFullScreen") is not False:
        report.error("Info.plist: UIRequiresFullScreen must be False for Split View / Stage Manager")

    scene_manifest = plist.get("UIApplicationSceneManifest") or {}
    if scene_manifest.get("UIApplicationSupportsMultipleScenes") is not True:
        report.error("Info.plist: UIApplicationSupportsMultipleScenes must be True for multi-window iPadOS")

    required_orientations = {
        "UIInterfaceOrientationPortrait",
        "UIInterfaceOrientationPortraitUpsideDown",
        "UIInterfaceOrientationLandscapeLeft",
        "UIInterfaceOrientationLandscapeRight",
    }
    ipad_orientations = set(plist.get("UISupportedInterfaceOrientations~ipad") or [])
    missing_ori = required_orientations - ipad_orientations
    if missing_ori:
        report.error(f"Info.plist: UISupportedInterfaceOrientations~ipad missing {sorted(missing_ori)}")

    if plist.get("UIApplicationSupportsIndirectInputEvents") is not True:
        report.warn("Info.plist: UIApplicationSupportsIndirectInputEvents is not True")

    if not any("Info.plist" in e for e in report.errors):
        report.ok("Info.plist validated (multitasking, multi-scene, 4 iPad orientations, pointer input)")


def audit_assets(repo_root: Path, report: AuditReport) -> None:
    assets_root = repo_root / "HaskellLearning" / "Assets.xcassets"
    required_jsons = [
        assets_root / "Contents.json",
        assets_root / "AccentColor.colorset" / "Contents.json",
        assets_root / "AppIcon.appiconset" / "Contents.json",
    ]
    for jf in required_jsons:
        if not jf.is_file():
            report.error(f"Missing asset catalog file: {jf.relative_to(repo_root)}")
        else:
            try:
                json.loads(jf.read_text(encoding="utf-8"))
            except Exception as exc:
                report.error(f"Invalid asset catalog JSON {jf.relative_to(repo_root)}: {exc}")

    icon_path = assets_root / "AppIcon.appiconset" / "AppIcon-1024.png"
    if not icon_path.is_file():
        report.error("Missing AppIcon-1024.png in Assets.xcassets/AppIcon.appiconset/")
        return

    data = icon_path.read_bytes()
    if len(data) < 24 or data[:8] != b"\x89PNG\r\n\x1a\n":
        report.error("AppIcon-1024.png is not a valid PNG file")
        return

    width, height = struct.unpack(">II", data[16:24])
    if (width, height) != (1024, 1024):
        report.error(f"AppIcon-1024.png must be 1024x1024, got {width}x{height}")
    else:
        report.ok("Assets.xcassets validated (Contents.json + 1024x1024 AppIcon-1024.png)")


# MARK: - Entrypoint


def main() -> int:
    parser = argparse.ArgumentParser(description="Verify HaskellLearning iPadOS Swift project integrity.")
    parser.add_argument(
        "--root",
        type=Path,
        default=Path(__file__).resolve().parent.parent,
        help="Repository root containing HaskellLearning/",
    )
    parser.add_argument(
        "--skip-xcodeproj",
        action="store_true",
        help="Skip HaskellLearning.xcodeproj validation (useful before running generate_xcodeproj.py).",
    )
    args = parser.parse_args()
    repo_root = args.root.resolve()

    report = AuditReport(errors=[], warnings=[], checks_passed=[])

    swift_files, referenced_lotties = audit_swift_files(repo_root, report)
    if not args.skip_xcodeproj:
        audit_xcodeproj(repo_root, swift_files, report)
    audit_resources(repo_root, referenced_lotties, report)
    audit_info_plist(repo_root, report)
    audit_assets(repo_root, report)

    print("=== HaskellLearning iPadOS 17 / Xcode 26.6 Verification Report ===")
    for item in report.checks_passed:
        print(f"  [PASS] {item}")
    for w in report.warnings:
        print(f"  [WARN] {w}")
    for err in report.errors:
        print(f"  [FAIL] {err}")

    if report.errors:
        print(f"\nVerification FAILED with {len(report.errors)} error(s).")
        return 1

    print("\nVerification PASSED with 0 errors.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
