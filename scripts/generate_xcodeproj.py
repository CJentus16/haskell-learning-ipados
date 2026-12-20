#!/usr/bin/env python3
"""
Deterministic Xcode 26.6 project generator for HaskellLearning (iPadOS 17.0+).

Scans `HaskellLearning/` for all `.swift` and `.metal` sources (including `LottieEngine/` and `Shaders/`),
`Assets.xcassets`, `Info.plist`, and `Resources/{Data,Lottie,Media}` folder references, then generates:
  - `HaskellLearning.xcodeproj/project.pbxproj` (objectVersion = 56, LastUpgradeCheck = 2660)
  - `HaskellLearning.xcodeproj/xcshareddata/xcschemes/HaskellLearning.xcscheme`
  - `HaskellLearning.xcodeproj/project.xcworkspace/contents.xcworkspacedata`

Zero external dependencies (Python 3 standard library only).
"""

from __future__ import annotations

import argparse
import hashlib
import re
import sys
from dataclasses import dataclass, field
from pathlib import Path
from typing import Dict, List, Optional, Tuple


PROJECT_NAME = "HaskellLearning"
APP_SOURCE_DIR = "HaskellLearning"
BUNDLE_IDENTIFIER = "com.michaelshu.haskelllearning.ipad"
MARKETING_VERSION = "2.0.0"
CURRENT_PROJECT_VERSION = "1"
DEPLOYMENT_TARGET = "17.0"
SWIFT_VERSION = "5.0"
XCODE_UPGRADE_CHECK = "2660"
XCODE_TOOLS_VERSION = "26.6"


class DeterministicUUIDs:
    """Produces collision-free, deterministic 24-hex Xcode object identifiers."""

    def __init__(self) -> None:
        self._by_seed: Dict[str, str] = {}
        self._used_ids: Dict[str, str] = {}

    def get(self, seed: str) -> str:
        if seed in self._by_seed:
            return self._by_seed[seed]
        attempt = 0
        while True:
            material = f"{PROJECT_NAME}::{seed}" if attempt == 0 else f"{PROJECT_NAME}::{seed}::{attempt}"
            candidate = hashlib.sha256(material.encode("utf-8")).hexdigest()[:24].upper()
            if candidate not in self._used_ids:
                self._by_seed[seed] = candidate
                self._used_ids[candidate] = seed
                return candidate
            attempt += 1


SAFE_PBX_TOKEN_RE = re.compile(r"^[A-Za-z0-9_./$]+$")


def pbx_quote(value: str) -> str:
    """Quotes a string for NeXTSTEP/pbxproj plist syntax when required."""
    if value and SAFE_PBX_TOKEN_RE.match(value):
        return value
    escaped = value.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n")
    return f'"{escaped}"'


def guess_file_type(path: Path) -> str:
    ext = path.suffix.lower()
    mapping = {
        ".swift": "sourcecode.swift",
        ".metal": "sourcecode.metal",
        ".h": "sourcecode.c.h",
        ".m": "sourcecode.c.objc",
        ".json": "text.json",
        ".js": "sourcecode.javascript",
        ".mp4": "video.mp4",
        ".plist": "text.plist.xml",
        ".xcassets": "folder.assetcatalog",
        ".strings": "text.plist.strings",
        ".xcstrings": "text.json.xcstrings",
        ".md": "net.daringfireball.markdown",
    }
    return mapping.get(ext, "file")


@dataclass
class FileRefEntry:
    uuid: str
    name: str
    path: str
    file_type: str
    source_tree: str = "<group>"
    explicit_type: Optional[str] = None
    include_in_index: Optional[int] = None


@dataclass
class BuildFileEntry:
    uuid: str
    file_ref_uuid: str
    file_name: str
    phase: str  # "Sources" or "Resources"


@dataclass
class GroupEntry:
    uuid: str
    name: Optional[str]
    path: Optional[str]
    children: List[Tuple[str, str]] = field(default_factory=list)  # (uuid, comment)
    source_tree: str = "<group>"


class XcodeProjectBuilder:
    def __init__(self, repo_root: Path) -> None:
        self.repo_root = repo_root.resolve()
        self.app_root = self.repo_root / APP_SOURCE_DIR
        self.uuids = DeterministicUUIDs()

        self.file_refs: List[FileRefEntry] = []
        self.build_files: List[BuildFileEntry] = []
        self.groups: List[GroupEntry] = []
        self.source_build_files: List[Tuple[str, str]] = []
        self.resource_build_files: List[Tuple[str, str]] = []
        self.discovered_swift_files: List[Path] = []
        self.discovered_metal_files: List[Path] = []
        self.discovered_resource_entries: List[str] = []
        self.development_team: Optional[str] = self._detect_existing_development_team()

        # Fixed structural UUIDs
        self.project_uuid = self.uuids.get("PBXProject::root")
        self.main_group_uuid = self.uuids.get("PBXGroup::main")
        self.products_group_uuid = self.uuids.get("PBXGroup::Products")
        self.product_ref_uuid = self.uuids.get("PBXFileReference::Product.app")
        self.target_uuid = self.uuids.get("PBXNativeTarget::HaskellLearning")
        self.sources_phase_uuid = self.uuids.get("PBXSourcesBuildPhase::HaskellLearning")
        self.frameworks_phase_uuid = self.uuids.get("PBXFrameworksBuildPhase::HaskellLearning")
        self.resources_phase_uuid = self.uuids.get("PBXResourcesBuildPhase::HaskellLearning")
        self.project_config_list_uuid = self.uuids.get("XCConfigurationList::Project")
        self.target_config_list_uuid = self.uuids.get("XCConfigurationList::Target")
        self.project_debug_uuid = self.uuids.get("XCBuildConfiguration::Project::Debug")
        self.project_release_uuid = self.uuids.get("XCBuildConfiguration::Project::Release")
        self.target_debug_uuid = self.uuids.get("XCBuildConfiguration::Target::Debug")
        self.target_release_uuid = self.uuids.get("XCBuildConfiguration::Target::Release")

    def _detect_existing_development_team(self) -> Optional[str]:
        pbxproj = self.repo_root / f"{PROJECT_NAME}.xcodeproj" / "project.pbxproj"
        if not pbxproj.is_file():
            return None
        try:
            text = pbxproj.read_text(encoding="utf-8")
            m = re.search(r"DEVELOPMENT_TEAM\s*=\s*\"?([A-Za-z0-9]+)\"?;", text)
            return m.group(1) if m else None
        except Exception:
            return None

    def scan(self) -> None:
        if not self.app_root.is_dir():
            raise FileNotFoundError(f"Expected app source directory at {self.app_root}")

        # Product reference
        self.file_refs.append(
            FileRefEntry(
                uuid=self.product_ref_uuid,
                name=f"{PROJECT_NAME}.app",
                path=f"{PROJECT_NAME}.app",
                file_type="",
                source_tree="BUILT_PRODUCTS_DIR",
                explicit_type="wrapper.application",
                include_in_index=0,
            )
        )

        # Build recursive group tree for HaskellLearning/
        app_group = self._scan_code_directory(self.app_root, rel_prefix=APP_SOURCE_DIR, is_app_root=True)

        # Products group
        products_group = GroupEntry(
            uuid=self.products_group_uuid,
            name="Products",
            path=None,
            children=[(self.product_ref_uuid, f"{PROJECT_NAME}.app")],
        )
        self.groups.append(products_group)

        # Main root group
        main_group = GroupEntry(
            uuid=self.main_group_uuid,
            name=None,
            path=None,
            children=[
                (app_group.uuid, APP_SOURCE_DIR),
                (products_group.uuid, "Products"),
            ],
        )
        self.groups.insert(0, main_group)

    def _scan_code_directory(self, directory: Path, rel_prefix: str, is_app_root: bool = False) -> GroupEntry:
        group_uuid = self.uuids.get(f"PBXGroup::{rel_prefix}")
        children: List[Tuple[str, str]] = []

        entries = sorted(
            [p for p in directory.iterdir() if not p.name.startswith(".")],
            key=lambda p: (0 if p.is_dir() else 1, p.name.lower()),
        )

        for entry in entries:
            entry_rel = f"{rel_prefix}/{entry.name}"

            if is_app_root and entry.name == "Assets.xcassets" and entry.is_dir():
                ref_uuid = self.uuids.get(f"PBXFileReference::{entry_rel}")
                bf_uuid = self.uuids.get(f"PBXBuildFile::Resources::{entry_rel}")
                self.file_refs.append(
                    FileRefEntry(
                        uuid=ref_uuid,
                        name=entry.name,
                        path=entry.name,
                        file_type="folder.assetcatalog",
                    )
                )
                self.build_files.append(
                    BuildFileEntry(
                        uuid=bf_uuid,
                        file_ref_uuid=ref_uuid,
                        file_name=entry.name,
                        phase="Resources",
                    )
                )
                self.resource_build_files.append((bf_uuid, f"{entry.name} in Resources"))
                self.discovered_resource_entries.append(entry_rel)
                children.append((ref_uuid, entry.name))
                continue

            if is_app_root and entry.name == "Resources" and entry.is_dir():
                resources_group = self._scan_resources_directory(entry, entry_rel)
                children.append((resources_group.uuid, entry.name))
                continue

            if is_app_root and entry.name == "Info.plist" and entry.is_file():
                # Info.plist is referenced in project navigator & INFOPLIST_FILE build setting,
                # and MUST NOT be added to PBXResourcesBuildPhase.
                ref_uuid = self.uuids.get(f"PBXFileReference::{entry_rel}")
                self.file_refs.append(
                    FileRefEntry(
                        uuid=ref_uuid,
                        name=entry.name,
                        path=entry.name,
                        file_type="text.plist.xml",
                    )
                )
                children.append((ref_uuid, entry.name))
                continue

            if entry.is_dir():
                subgroup = self._scan_code_directory(entry, entry_rel, is_app_root=False)
                if subgroup.children:
                    children.append((subgroup.uuid, entry.name))
            elif entry.is_file() and entry.suffix in (".swift", ".metal"):
                ref_uuid = self.uuids.get(f"PBXFileReference::{entry_rel}")
                bf_uuid = self.uuids.get(f"PBXBuildFile::Sources::{entry_rel}")
                file_type = "sourcecode.metal" if entry.suffix == ".metal" else "sourcecode.swift"
                self.file_refs.append(
                    FileRefEntry(
                        uuid=ref_uuid,
                        name=entry.name,
                        path=entry.name,
                        file_type=file_type,
                    )
                )
                self.build_files.append(
                    BuildFileEntry(
                        uuid=bf_uuid,
                        file_ref_uuid=ref_uuid,
                        file_name=entry.name,
                        phase="Sources",
                    )
                )
                self.source_build_files.append((bf_uuid, f"{entry.name} in Sources"))
                if entry.suffix == ".metal":
                    self.discovered_metal_files.append(entry)
                else:
                    self.discovered_swift_files.append(entry)
                children.append((ref_uuid, entry.name))

        group = GroupEntry(
            uuid=group_uuid,
            name=None,
            path=directory.name,
            children=children,
        )
        self.groups.append(group)
        return group

    def _scan_resources_directory(self, res_dir: Path, rel_prefix: str) -> GroupEntry:
        """
        Registers each top-level folder under `HaskellLearning/Resources/` (Data, Lottie, Media)
        as a blue folder reference (`lastKnownFileType = folder`) in PBXResourcesBuildPhase so Xcode
        preserves subdirectories in the app bundle (`App.app/Data`, `App.app/Lottie`, `App.app/Media`)
        and avoids filename collisions.
        """
        group_uuid = self.uuids.get(f"PBXGroup::{rel_prefix}")
        children: List[Tuple[str, str]] = []

        entries = sorted(
            [p for p in res_dir.iterdir() if not p.name.startswith(".")],
            key=lambda p: (0 if p.is_dir() else 1, p.name.lower()),
        )

        for entry in entries:
            entry_rel = f"{rel_prefix}/{entry.name}"
            ref_uuid = self.uuids.get(f"PBXFileReference::{entry_rel}")
            bf_uuid = self.uuids.get(f"PBXBuildFile::Resources::{entry_rel}")

            if entry.is_dir():
                file_type = "folder"
            else:
                file_type = guess_file_type(entry)

            self.file_refs.append(
                FileRefEntry(
                    uuid=ref_uuid,
                    name=entry.name,
                    path=entry.name,
                    file_type=file_type,
                )
            )
            self.build_files.append(
                BuildFileEntry(
                    uuid=bf_uuid,
                    file_ref_uuid=ref_uuid,
                    file_name=entry.name,
                    phase="Resources",
                )
            )
            self.resource_build_files.append((bf_uuid, f"{entry.name} in Resources"))
            self.discovered_resource_entries.append(entry_rel)
            children.append((ref_uuid, entry.name))

        group = GroupEntry(
            uuid=group_uuid,
            name=None,
            path=res_dir.name,
            children=children,
        )
        self.groups.append(group)
        return group

    def render_pbxproj(self) -> str:
        lines: List[str] = []
        lines.append("// !$*UTF8*$!")
        lines.append("{")
        lines.append("\tarchiveVersion = 1;")
        lines.append("\tclasses = {")
        lines.append("\t};")
        lines.append("\tobjectVersion = 56;")
        lines.append("\tobjects = {")
        lines.append("")

        # 1. PBXBuildFile
        lines.append("/* Begin PBXBuildFile section */")
        for bf in sorted(self.build_files, key=lambda b: b.uuid):
            comment = f"{bf.file_name} in {bf.phase}"
            lines.append(
                f"\t\t{bf.uuid} /* {comment} */ = "
                f"{{isa = PBXBuildFile; fileRef = {bf.file_ref_uuid} /* {bf.file_name} */; }};"
            )
        lines.append("/* End PBXBuildFile section */")
        lines.append("")

        # 2. PBXFileReference
        lines.append("/* Begin PBXFileReference section */")
        for ref in sorted(self.file_refs, key=lambda r: r.uuid):
            parts = ["isa = PBXFileReference"]
            if ref.explicit_type:
                parts.append(f"explicitFileType = {pbx_quote(ref.explicit_type)}")
            if ref.include_in_index is not None:
                parts.append(f"includeInIndex = {ref.include_in_index}")
            if ref.file_type:
                parts.append(f"lastKnownFileType = {pbx_quote(ref.file_type)}")
            parts.append(f"path = {pbx_quote(ref.path)}")
            parts.append(f"sourceTree = {pbx_quote(ref.source_tree)}")
            body = "; ".join(parts) + ";"
            lines.append(f"\t\t{ref.uuid} /* {ref.name} */ = {{{body} }};")
        lines.append("/* End PBXFileReference section */")
        lines.append("")

        # 3. PBXFrameworksBuildPhase
        lines.append("/* Begin PBXFrameworksBuildPhase section */")
        lines.append(f"\t\t{self.frameworks_phase_uuid} /* Frameworks */ = {{")
        lines.append("\t\t\tisa = PBXFrameworksBuildPhase;")
        lines.append("\t\t\tbuildActionMask = 2147483647;")
        lines.append("\t\t\tfiles = (")
        lines.append("\t\t\t);")
        lines.append("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
        lines.append("\t\t};")
        lines.append("/* End PBXFrameworksBuildPhase section */")
        lines.append("")

        # 4. PBXGroup
        lines.append("/* Begin PBXGroup section */")
        for grp in sorted(self.groups, key=lambda g: g.uuid):
            label = grp.path or grp.name or ""
            comment_str = f" /* {label} */" if label else ""
            lines.append(f"\t\t{grp.uuid}{comment_str} = {{")
            lines.append("\t\t\tisa = PBXGroup;")
            lines.append("\t\t\tchildren = (")
            for child_uuid, child_comment in grp.children:
                lines.append(f"\t\t\t\t{child_uuid} /* {child_comment} */,")
            lines.append("\t\t\t);")
            if grp.name is not None:
                lines.append(f"\t\t\tname = {pbx_quote(grp.name)};")
            if grp.path is not None:
                lines.append(f"\t\t\tpath = {pbx_quote(grp.path)};")
            lines.append(f"\t\t\tsourceTree = {pbx_quote(grp.source_tree)};")
            lines.append("\t\t};")
        lines.append("/* End PBXGroup section */")
        lines.append("")

        # 5. PBXNativeTarget
        lines.append("/* Begin PBXNativeTarget section */")
        lines.append(f"\t\t{self.target_uuid} /* {PROJECT_NAME} */ = {{")
        lines.append("\t\t\tisa = PBXNativeTarget;")
        lines.append(
            f'\t\t\tbuildConfigurationList = {self.target_config_list_uuid} '
            f'/* Build configuration list for PBXNativeTarget "{PROJECT_NAME}" */;'
        )
        lines.append("\t\t\tbuildPhases = (")
        lines.append(f"\t\t\t\t{self.sources_phase_uuid} /* Sources */,")
        lines.append(f"\t\t\t\t{self.frameworks_phase_uuid} /* Frameworks */,")
        lines.append(f"\t\t\t\t{self.resources_phase_uuid} /* Resources */,")
        lines.append("\t\t\t);")
        lines.append("\t\t\tbuildRules = (")
        lines.append("\t\t\t);")
        lines.append("\t\t\tdependencies = (")
        lines.append("\t\t\t);")
        lines.append(f"\t\t\tname = {PROJECT_NAME};")
        lines.append(f"\t\t\tproductName = {PROJECT_NAME};")
        lines.append(f"\t\t\tproductReference = {self.product_ref_uuid} /* {PROJECT_NAME}.app */;")
        lines.append('\t\t\tproductType = "com.apple.product-type.application";')
        lines.append("\t\t};")
        lines.append("/* End PBXNativeTarget section */")
        lines.append("")

        # 6. PBXProject
        lines.append("/* Begin PBXProject section */")
        lines.append(f"\t\t{self.project_uuid} /* Project object */ = {{")
        lines.append("\t\t\tisa = PBXProject;")
        lines.append("\t\t\tattributes = {")
        lines.append("\t\t\t\tBuildIndependentTargetsInParallel = 1;")
        lines.append(f"\t\t\t\tLastSwiftUpdateCheck = {XCODE_UPGRADE_CHECK};")
        lines.append(f"\t\t\t\tLastUpgradeCheck = {XCODE_UPGRADE_CHECK};")
        lines.append("\t\t\t\tTargetAttributes = {")
        lines.append(f"\t\t\t\t\t{self.target_uuid} = {{")
        lines.append(f"\t\t\t\t\t\tCreatedOnToolsVersion = {XCODE_TOOLS_VERSION};")
        lines.append("\t\t\t\t\t};")
        lines.append("\t\t\t\t};")
        lines.append("\t\t\t};")
        lines.append(
            f'\t\t\tbuildConfigurationList = {self.project_config_list_uuid} '
            f'/* Build configuration list for PBXProject "{PROJECT_NAME}" */;'
        )
        lines.append('\t\t\tcompatibilityVersion = "Xcode 15.0";')
        lines.append('\t\t\tdevelopmentRegion = "zh-Hans";')
        lines.append("\t\t\thasScannedForEncodings = 0;")
        lines.append("\t\t\tknownRegions = (")
        lines.append('\t\t\t\t"zh-Hans",')
        lines.append("\t\t\t\ten,")
        lines.append("\t\t\t\tBase,")
        lines.append("\t\t\t);")
        lines.append(f"\t\t\tmainGroup = {self.main_group_uuid};")
        lines.append(f"\t\t\tproductRefGroup = {self.products_group_uuid} /* Products */;")
        lines.append('\t\t\tprojectDirPath = "";')
        lines.append('\t\t\tprojectRoot = "";')
        lines.append("\t\t\ttargets = (")
        lines.append(f"\t\t\t\t{self.target_uuid} /* {PROJECT_NAME} */,")
        lines.append("\t\t\t);")
        lines.append("\t\t};")
        lines.append("/* End PBXProject section */")
        lines.append("")

        # 7. PBXResourcesBuildPhase
        lines.append("/* Begin PBXResourcesBuildPhase section */")
        lines.append(f"\t\t{self.resources_phase_uuid} /* Resources */ = {{")
        lines.append("\t\t\tisa = PBXResourcesBuildPhase;")
        lines.append("\t\t\tbuildActionMask = 2147483647;")
        lines.append("\t\t\tfiles = (")
        for bf_uuid, comment in self.resource_build_files:
            lines.append(f"\t\t\t\t{bf_uuid} /* {comment} */,")
        lines.append("\t\t\t);")
        lines.append("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
        lines.append("\t\t};")
        lines.append("/* End PBXResourcesBuildPhase section */")
        lines.append("")

        # 8. PBXSourcesBuildPhase
        lines.append("/* Begin PBXSourcesBuildPhase section */")
        lines.append(f"\t\t{self.sources_phase_uuid} /* Sources */ = {{")
        lines.append("\t\t\tisa = PBXSourcesBuildPhase;")
        lines.append("\t\t\tbuildActionMask = 2147483647;")
        lines.append("\t\t\tfiles = (")
        for bf_uuid, comment in self.source_build_files:
            lines.append(f"\t\t\t\t{bf_uuid} /* {comment} */,")
        lines.append("\t\t\t);")
        lines.append("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
        lines.append("\t\t};")
        lines.append("/* End PBXSourcesBuildPhase section */")
        lines.append("")

        # 9. XCBuildConfiguration
        lines.append("/* Begin XCBuildConfiguration section */")
        lines.extend(self._render_project_config(self.project_debug_uuid, "Debug", is_release=False))
        lines.extend(self._render_project_config(self.project_release_uuid, "Release", is_release=True))
        lines.extend(self._render_target_config(self.target_debug_uuid, "Debug", is_release=False))
        lines.extend(self._render_target_config(self.target_release_uuid, "Release", is_release=True))
        lines.append("/* End XCBuildConfiguration section */")
        lines.append("")

        # 10. XCConfigurationList
        lines.append("/* Begin XCConfigurationList section */")
        lines.append(
            f'\t\t{self.project_config_list_uuid} /* Build configuration list for PBXProject "{PROJECT_NAME}" */ = {{'
        )
        lines.append("\t\t\tisa = XCConfigurationList;")
        lines.append("\t\t\tbuildConfigurations = (")
        lines.append(f"\t\t\t\t{self.project_debug_uuid} /* Debug */,")
        lines.append(f"\t\t\t\t{self.project_release_uuid} /* Release */,")
        lines.append("\t\t\t);")
        lines.append("\t\t\tdefaultConfigurationIsVisible = 0;")
        lines.append("\t\t\tdefaultConfigurationName = Release;")
        lines.append("\t\t};")

        lines.append(
            f'\t\t{self.target_config_list_uuid} /* Build configuration list for PBXNativeTarget "{PROJECT_NAME}" */ = {{'
        )
        lines.append("\t\t\tisa = XCConfigurationList;")
        lines.append("\t\t\tbuildConfigurations = (")
        lines.append(f"\t\t\t\t{self.target_debug_uuid} /* Debug */,")
        lines.append(f"\t\t\t\t{self.target_release_uuid} /* Release */,")
        lines.append("\t\t\t);")
        lines.append("\t\t\tdefaultConfigurationIsVisible = 0;")
        lines.append("\t\t\tdefaultConfigurationName = Release;")
        lines.append("\t\t};")
        lines.append("/* End XCConfigurationList section */")
        lines.append("")

        lines.append("\t};")
        lines.append(f"\trootObject = {self.project_uuid} /* Project object */;")
        lines.append("}")
        lines.append("")
        return "\n".join(lines)

    def _render_project_config(self, uuid: str, name: str, is_release: bool) -> List[str]:
        settings: List[Tuple[str, str]] = [
            ("ALWAYS_SEARCH_USER_PATHS", "NO"),
            ("ASSETCATALOG_COMPILER_GENERATE_SWIFT_ASSET_SYMBOL_EXTENSIONS", "YES"),
            ("CLANG_ANALYZER_NONNULL", "YES"),
            ("CLANG_CXX_LANGUAGE_STANDARD", '"gnu++20"'),
            ("CLANG_ENABLE_MODULES", "YES"),
            ("CLANG_ENABLE_OBJC_ARC", "YES"),
            ("CLANG_ENABLE_OBJC_WEAK", "YES"),
            ("COPY_PHASE_STRIP", "NO"),
            ("DEBUG_INFORMATION_FORMAT", '"dwarf-with-dsym"' if is_release else "dwarf"),
            ("ENABLE_NS_ASSERTIONS", "NO" if is_release else "YES"),
            ("ENABLE_STRICT_OBJC_MSGSEND", "YES"),
            ("ENABLE_USER_SCRIPT_SANDBOXING", "YES"),
            ("GCC_C_LANGUAGE_STANDARD", "gnu17"),
            ("GCC_NO_COMMON_BLOCKS", "YES"),
            ("IPHONEOS_DEPLOYMENT_TARGET", DEPLOYMENT_TARGET),
            ("MTL_ENABLE_DEBUG_INFO", "NO" if is_release else "INCLUDE_SOURCE"),
            ("MTL_FAST_MATH", "YES"),
            ("SDKROOT", "iphoneos"),
            ("SWIFT_VERSION", SWIFT_VERSION),
            ("TARGETED_DEVICE_FAMILY", '"2"'),
        ]
        if self.development_team:
            settings.append(("DEVELOPMENT_TEAM", self.development_team))
        if is_release:
            settings.extend(
                [
                    ("SWIFT_COMPILATION_MODE", "wholemodule"),
                    ("SWIFT_OPTIMIZATION_LEVEL", '"-O"'),
                    ("VALIDATE_PRODUCT", "YES"),
                ]
            )
        else:
            settings.extend(
                [
                    ("ENABLE_TESTABILITY", "YES"),
                    ("GCC_DYNAMIC_NO_PIC", "NO"),
                    ("GCC_OPTIMIZATION_LEVEL", "0"),
                    ("ONLY_ACTIVE_ARCH", "YES"),
                    ("SWIFT_ACTIVE_COMPILATION_CONDITIONS", '"DEBUG $(inherited)"'),
                    ("SWIFT_OPTIMIZATION_LEVEL", '"-Onone"'),
                ]
            )

        out = [
            f"\t\t{uuid} /* {name} */ = {{",
            "\t\t\tisa = XCBuildConfiguration;",
            "\t\t\tbuildSettings = {",
        ]
        for k, v in sorted(settings, key=lambda pair: pair[0]):
            out.append(f"\t\t\t\t{k} = {v};")
        out.append("\t\t\t};")
        out.append(f"\t\t\tname = {name};")
        out.append("\t\t};")
        return out

    def _render_target_config(self, uuid: str, name: str, is_release: bool) -> List[str]:
        settings: List[Tuple[str, str]] = [
            ("ASSETCATALOG_COMPILER_APPICON_NAME", "AppIcon"),
            ("ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME", "AccentColor"),
            ("CODE_SIGN_STYLE", "Automatic"),
            ("CURRENT_PROJECT_VERSION", CURRENT_PROJECT_VERSION),
            ("ENABLE_PREVIEWS", "YES"),
            ("GENERATE_INFOPLIST_FILE", "NO"),
            ("INFOPLIST_FILE", f"{APP_SOURCE_DIR}/Info.plist"),
            ("IPHONEOS_DEPLOYMENT_TARGET", DEPLOYMENT_TARGET),
            ("MARKETING_VERSION", MARKETING_VERSION),
            ("PRODUCT_BUNDLE_IDENTIFIER", f'"{BUNDLE_IDENTIFIER}"'),
            ("PRODUCT_NAME", '"$(TARGET_NAME)"'),
            ("SDKROOT", "iphoneos"),
            ("STRING_CATALOG_GENERATE_SYMBOLS", "YES"),
            ("SUPPORTS_MACCATALYST", "NO"),
            ("SUPPORTS_MAC_DESIGNED_FOR_IPHONE_IPAD", "NO"),
            ("SWIFT_EMIT_LOC_STRINGS", "YES"),
            ("SWIFT_VERSION", SWIFT_VERSION),
            ("TARGETED_DEVICE_FAMILY", '"2"'),
        ]
        if self.development_team:
            settings.append(("DEVELOPMENT_TEAM", self.development_team))
        if is_release:
            settings.append(("SWIFT_COMPILATION_MODE", "wholemodule"))
            settings.append(("SWIFT_OPTIMIZATION_LEVEL", '"-O"'))
        else:
            settings.append(("SWIFT_OPTIMIZATION_LEVEL", '"-Onone"'))

        out = [
            f"\t\t{uuid} /* {name} */ = {{",
            "\t\t\tisa = XCBuildConfiguration;",
            "\t\t\tbuildSettings = {",
        ]
        for k, v in sorted(settings, key=lambda pair: pair[0]):
            out.append(f"\t\t\t\t{k} = {v};")
        out.append("\t\t\t\tLD_RUNPATH_SEARCH_PATHS = (")
        out.append('\t\t\t\t\t"$(inherited)",')
        out.append('\t\t\t\t\t"@executable_path/Frameworks",')
        out.append("\t\t\t\t);")
        out.append("\t\t\t};")
        out.append(f"\t\t\tname = {name};")
        out.append("\t\t};")
        return out

    def render_xcscheme(self) -> str:
        return f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme
   LastUpgradeVersion = "{XCODE_UPGRADE_CHECK}"
   version = "1.7">
   <BuildAction
      parallelizeBuildables = "YES"
      buildImplicitDependencies = "YES"
      buildArchitectures = "Automatic">
      <BuildActionEntries>
         <BuildActionEntry
            buildForTesting = "YES"
            buildForRunning = "YES"
            buildForProfiling = "YES"
            buildForArchiving = "YES"
            buildForAnalyzing = "YES">
            <BuildableReference
               BuildableIdentifier = "primary"
               BlueprintIdentifier = "{self.target_uuid}"
               BuildableName = "{PROJECT_NAME}.app"
               BlueprintName = "{PROJECT_NAME}"
               ReferencedContainer = "container:{PROJECT_NAME}.xcodeproj">
            </BuildableReference>
         </BuildActionEntry>
      </BuildActionEntries>
   </BuildAction>
   <TestAction
      buildConfiguration = "Debug"
      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
      shouldUseLaunchSchemeArgsEnv = "YES"
      shouldAutocreateTestPlan = "YES">
   </TestAction>
   <LaunchAction
      buildConfiguration = "Debug"
      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
      launchStyle = "0"
      useCustomWorkingDirectory = "NO"
      ignoresPersistentStateOnLaunch = "NO"
      debugDocumentVersioning = "YES"
      debugServiceExtension = "internal"
      allowLocationSimulation = "YES">
      <BuildableProductRunnable
         runnableDebuggingMode = "0">
         <BuildableReference
            BuildableIdentifier = "primary"
            BlueprintIdentifier = "{self.target_uuid}"
            BuildableName = "{PROJECT_NAME}.app"
            BlueprintName = "{PROJECT_NAME}"
            ReferencedContainer = "container:{PROJECT_NAME}.xcodeproj">
         </BuildableReference>
      </BuildableProductRunnable>
   </LaunchAction>
   <ProfileAction
      buildConfiguration = "Release"
      shouldUseLaunchSchemeArgsEnv = "YES"
      savedToolIdentifier = ""
      useCustomWorkingDirectory = "NO"
      debugDocumentVersioning = "YES">
      <BuildableProductRunnable
         runnableDebuggingMode = "0">
         <BuildableReference
            BuildableIdentifier = "primary"
            BlueprintIdentifier = "{self.target_uuid}"
            BuildableName = "{PROJECT_NAME}.app"
            BlueprintName = "{PROJECT_NAME}"
            ReferencedContainer = "container:{PROJECT_NAME}.xcodeproj">
         </BuildableReference>
      </BuildableProductRunnable>
   </ProfileAction>
   <AnalyzeAction
      buildConfiguration = "Debug">
   </AnalyzeAction>
   <ArchiveAction
      buildConfiguration = "Release"
      revealArchiveInOrganizer = "YES">
   </ArchiveAction>
</Scheme>
'''

    def render_xcworkspacedata(self) -> str:
        return f'''<?xml version="1.0" encoding="UTF-8"?>
<Workspace
   version = "1.0">
   <FileRef
      location = "self:">
   </FileRef>
</Workspace>
'''

    def write(self, dry_run: bool = False) -> None:
        pbxproj_content = self.render_pbxproj()
        xcscheme_content = self.render_xcscheme()
        workspace_content = self.render_xcworkspacedata()

        xcodeproj_dir = self.repo_root / f"{PROJECT_NAME}.xcodeproj"
        pbxproj_path = xcodeproj_dir / "project.pbxproj"
        scheme_path = xcodeproj_dir / "xcshareddata" / "xcschemes" / f"{PROJECT_NAME}.xcscheme"
        workspace_path = xcodeproj_dir / "project.xcworkspace" / "contents.xcworkspacedata"

        if not dry_run:
            scheme_path.parent.mkdir(parents=True, exist_ok=True)
            workspace_path.parent.mkdir(parents=True, exist_ok=True)
            pbxproj_path.write_text(pbxproj_content, encoding="utf-8")
            scheme_path.write_text(xcscheme_content, encoding="utf-8")
            workspace_path.write_text(workspace_content, encoding="utf-8")

        mode_label = "[DRY RUN] " if dry_run else ""
        print(f"{mode_label}Generated {PROJECT_NAME}.xcodeproj (Xcode {XCODE_TOOLS_VERSION}, iPadOS {DEPLOYMENT_TARGET}+, Swift {SWIFT_VERSION})")
        print(f"  - Swift sources registered : {len(self.discovered_swift_files)}")
        print(f"  - Metal shaders registered : {len(self.discovered_metal_files)}")
        print(f"  - Resource entries         : {len(self.discovered_resource_entries)} ({', '.join(self.discovered_resource_entries)})")
        print(f"  - Target UUID              : {self.target_uuid}")
        if not dry_run:
            print(f"  - Wrote                    : {pbxproj_path.relative_to(self.repo_root)}")
            print(f"  - Wrote                    : {scheme_path.relative_to(self.repo_root)}")
            print(f"  - Wrote                    : {workspace_path.relative_to(self.repo_root)}")


def main() -> int:
    parser = argparse.ArgumentParser(description="Generate Xcode 26.6 project for HaskellLearning (iPadOS 17.0+).")
    parser.add_argument(
        "--root",
        type=Path,
        default=Path(__file__).resolve().parent.parent,
        help="Repository root containing HaskellLearning/",
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="Validate discovery and rendering without writing files to disk.",
    )
    args = parser.parse_args()

    builder = XcodeProjectBuilder(args.root)
    builder.scan()
    builder.write(dry_run=args.dry_run)
    return 0


if __name__ == "__main__":
    sys.exit(main())
