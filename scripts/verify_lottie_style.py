#!/usr/bin/env python3
"""
Anti-Drift Lottie Style, Engine-Safety & Registry Linter for HaskellLearning (Wave 30).

Enforces 8 deterministic governance gates anchored to `scripts/lottie_registry.json`
and `HaskellLearning/Theme/EditorialTheme.swift` ("Swiss Monograph Kinetic Ink"):

  Gate 1 — Engine Safety (ALL files):
    Valid JSON, finite numbers, `ty:4` (or referenced `ty:3` parent null) only,
    shape items strictly in `{"gr","rc","el","sh","fl","st","tm","tr"}`,
    forbids non-empty `assets`, `masksProperties`, `tt`, `td`, `ef`, `bm != 0`,
    `ddd != 0`, `ao != 0`, string expressions `"x"`, spatial tangents `"to"`/`"ti"`,
    `tm.m == 2`, and mismatched bezier `v`/`i`/`o` lengths.
  Gate 2 — Legacy-Frozen Immutability Guard:
    Every `legacy-frozen` asset in `scripts/lottie_registry.json` must exist on disk
    with an exact matching SHA-256 digest (prevents accidental redesigns/edits).
  Gate 3 — Tier Quantitative Budgets (`v2-governed`):
    Exact allowed `w x h`, `fr == 60`, duration bounds, `maxLayers`, `maxShapeOps`,
    `maxKB`, explicit `lc == 2` / `lj == 2` on strokes, stroke-width-to-canvas ratio
    bounds, and rect corner-radius ratio bounds (`StudioRadius` / pill).
  Gate 4 — Canonical Palette & `@tok:` Enforcement (`v2-governed`):
    Every static `fl`/`st` must declare `@tok:<channel>` in `nm` matching canonical
    Light Standard RGB within `deltaRGB <= 0.008` per channel; animated colors must
    stay within allowlisted token RGBs; enforces tier max distinct semantic channels
    (2+1 chromatic discipline) and forbids pure `#000000` / off-brand hues.
  Gate 5 — Motion Curve & Easing Envelope (`v2-governed`):
    Monotonically increasing keyframe times `t` within `[ip, op]`, valid cubic-bezier
    tangent bounds (`x in [0, 1]`, `o.y in [-0.10, 1.05]`, `i.y in [0, 1.28]`),
    and compliance with the 5 canonical easing presets within `+-0.02`.
  Gate 6 — Reduce-Motion & Non-Blank Static Frame Proof (`v2-governed`):
    Enforces tier `loopMode` rules (`micro_icon` and `state_emblem` MUST be `playOnce`),
    evaluates layer visibility & opacity at `ip + staticProgress * (op - ip)`, and
    proves `>= 1` visible drawable shape layer with effective opacity > 10%.
  Gate 7 — Naming, Registry, Manifest & Call-Site Sync (ALL files):
    Every `.json` under `HaskellLearning/Resources/Lottie/` must be lowercase
    `snake_case` and registered (no orphans); every registered entry must exist on
    disk; every `concept_plate` asset must appear in `animations_manifest.json` with
    matching `resourceName`; warns if a `v2-governed` asset is unreferenced.
  Gate 8 — `EditorialTheme.swift` SSOT Token Sync:
    Extracts hex literals directly from `HaskellLearning/Theme/EditorialTheme.swift`
    and verifies `scripts/lottie_registry.json` Light/LightHC/Dark/DarkHC hexes and
    Light RGB floats stay 1:1 synchronized.

Stdlib Python 3 only (zero external dependencies).
"""

from __future__ import annotations

import argparse
import copy
import hashlib
import json
import math
import re
import sys
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any, Dict, Iterable, List, Optional, Sequence, Set, Tuple


ALLOWED_SHAPE_TYPES: Set[str] = {"gr", "rc", "el", "sh", "fl", "st", "tm", "tr"}
FORBIDDEN_SHAPE_TYPES: Set[str] = {"sr", "gf", "gs", "rp", "rd", "mm", "op", "pb", "zz", "tw"}
ALLOWED_LOOP_MODES: Set[str] = {"playOnce", "loop", "pingPong"}
SNAKE_CASE_RE = re.compile(r"^[a-z][a-z0-9_]*$")
TOK_TAG_RE = re.compile(r"@tok:([A-Za-z][A-Za-z0-9_]*)")
HEX_RE = re.compile(r"^#[0-9A-Fa-f]{6}$")


@dataclass
class LintReport:
    errors: List[str] = field(default_factory=list)
    warnings: List[str] = field(default_factory=list)
    passed: List[str] = field(default_factory=list)

    def error(self, msg: str) -> None:
        self.errors.append(msg)

    def warn(self, msg: str) -> None:
        self.warnings.append(msg)

    def ok(self, msg: str) -> None:
        self.passed.append(msg)


# MARK: - Numeric & Color Helpers


def _is_number(val: Any) -> bool:
    return isinstance(val, (int, float)) and not isinstance(val, bool)


def _hex_to_rgb01(hex_str: str) -> Tuple[float, float, float]:
    cleaned = hex_str.lstrip("#")
    r = int(cleaned[0:2], 16) / 255.0
    g = int(cleaned[2:4], 16) / 255.0
    b = int(cleaned[4:6], 16) / 255.0
    return (r, g, b)


def _rgb01_to_hex(rgb: Sequence[float]) -> str:
    r = max(0, min(255, int(round(rgb[0] * 255.0))))
    g = max(0, min(255, int(round(rgb[1] * 255.0))))
    b = max(0, min(255, int(round(rgb[2] * 255.0))))
    return f"#{r:02X}{g:02X}{b:02X}"


def _extract_tangent_scalar(val: Any) -> Optional[float]:
    if _is_number(val):
        return float(val)
    if isinstance(val, list) and val and _is_number(val[0]):
        return float(val[0])
    return None


def _check_all_numbers_finite(obj: Any, path: str, label: str, report: LintReport) -> None:
    if isinstance(obj, bool) or obj is None or isinstance(obj, str):
        return
    if isinstance(obj, (int, float)):
        if math.isnan(obj) or math.isinf(obj):
            report.error(f"[Gate 1] {label}: non-finite number {obj!r} at {path}")
        return
    if isinstance(obj, dict):
        for k, v in obj.items():
            _check_all_numbers_finite(v, f"{path}.{k}", label, report)
    elif isinstance(obj, list):
        for idx, v in enumerate(obj):
            _check_all_numbers_finite(v, f"{path}[{idx}]", label, report)


# MARK: - Cubic-Bezier & Scalar Property Evaluator (Mirrors LottieEvaluator.swift)


def _solve_cubic_bezier(x: float, x1: float, y1: float, x2: float, y2: float) -> float:
    if x <= 0.0:
        return 0.0
    if x >= 1.0:
        return 1.0
    if abs(x1 - y1) < 1e-6 and abs(x2 - y2) < 1e-6:
        return x

    cx = 3.0 * x1
    bx = 3.0 * (x2 - x1) - cx
    ax = 1.0 - cx - bx

    cy = 3.0 * y1
    by = 3.0 * (y2 - y1) - cy
    ay = 1.0 - cy - by

    def sample_x(t: float) -> float:
        return ((ax * t + bx) * t + cx) * t

    def sample_y(t: float) -> float:
        return ((ay * t + by) * t + cy) * t

    def deriv_x(t: float) -> float:
        return (3.0 * ax * t + 2.0 * bx) * t + cx

    t = x
    for _ in range(8):
        err = sample_x(t) - x
        if abs(err) < 1e-6:
            return sample_y(t)
        d = deriv_x(t)
        if abs(d) < 1e-6:
            break
        nxt = t - err / d
        if nxt < 0.0 or nxt > 1.0:
            break
        t = nxt

    lo, hi = 0.0, 1.0
    t = x
    for _ in range(18):
        err = sample_x(t) - x
        if abs(err) < 1e-6:
            break
        if err < 0.0:
            lo = t
        else:
            hi = t
        t = 0.5 * (lo + hi)
    return sample_y(t)


def _first_scalar(val: Any, default: float) -> float:
    if _is_number(val):
        return float(val)
    if isinstance(val, list) and val and _is_number(val[0]):
        return float(val[0])
    return default


def evaluate_scalar_property(prop: Any, frame: float, default: float = 0.0) -> float:
    """Evaluates a Lottie scalar property (static or keyframed) at `frame`."""
    if not isinstance(prop, dict):
        return _first_scalar(prop, default)

    is_anim = prop.get("a") == 1
    k = prop.get("k")
    if not is_anim:
        return _first_scalar(k, default)

    if not isinstance(k, list) or not k:
        return default

    kfs = [kf for kf in k if isinstance(kf, dict) and _is_number(kf.get("t"))]
    if not kfs:
        return default

    if frame <= float(kfs[0]["t"]):
        return _first_scalar(kfs[0].get("s"), default)

    last = kfs[-1]
    if frame >= float(last["t"]):
        if "s" in last:
            return _first_scalar(last.get("s"), default)
        if "e" in last:
            return _first_scalar(last.get("e"), default)
        return default

    for idx in range(len(kfs) - 1):
        k0 = kfs[idx]
        k1 = kfs[idx + 1]
        t0 = float(k0["t"])
        t1 = float(k1["t"])
        if t0 <= frame <= t1:
            a = _first_scalar(k0.get("s"), default)
            hold = bool(k0.get("h"))
            if hold or t1 <= t0:
                return a
            b_raw = k0.get("e") if k0.get("e") is not None else k1.get("s")
            b = _first_scalar(b_raw, a)
            linear = max(0.0, min(1.0, (frame - t0) / (t1 - t0)))
            o_dict = k0.get("o")
            i_dict = k0.get("i")
            if isinstance(o_dict, dict) and isinstance(i_dict, dict):
                ox = _extract_tangent_scalar(o_dict.get("x"))
                oy = _extract_tangent_scalar(o_dict.get("y"))
                ix = _extract_tangent_scalar(i_dict.get("x"))
                iy = _extract_tangent_scalar(i_dict.get("y"))
                if None not in (ox, oy, ix, iy):
                    progress = _solve_cubic_bezier(linear, ox, oy, ix, iy)
                else:
                    progress = linear
            else:
                progress = linear
            return a + (b - a) * progress

    return default


# MARK: - Gate 1: Engine Safety (ALL Files)


def _validate_bezier_dict(bz: Any, path: str, label: str, report: LintReport) -> None:
    if not isinstance(bz, dict):
        report.error(f"[Gate 1] {label}: expected bezier shape object at {path}")
        return
    v = bz.get("v")
    i_t = bz.get("i")
    o_t = bz.get("o")
    if not (isinstance(v, list) and isinstance(i_t, list) and isinstance(o_t, list)):
        report.error(f"[Gate 1] {label}: bezier shape missing list fields v/i/o at {path}")
        return
    if not (len(v) == len(i_t) == len(o_t)):
        report.error(
            f"[Gate 1] {label}: mismatched bezier v/i/o lengths ({len(v)}/{len(i_t)}/{len(o_t)}) at {path}"
        )
        return
    for arr_name, arr in (("v", v), ("i", i_t), ("o", o_t)):
        for p_idx, pt in enumerate(arr):
            if not (isinstance(pt, list) and len(pt) >= 2 and _is_number(pt[0]) and _is_number(pt[1])):
                report.error(f"[Gate 1] {label}: invalid 2D point at {path}.{arr_name}[{p_idx}]")
                break


def _scan_expressions_and_spatial_tangents(obj: Any, path: str, label: str, report: LintReport) -> None:
    if isinstance(obj, dict):
        # String "x" is an After Effects expression (distinguished from separated X/Y dict or tangent float/list)
        if "x" in obj and isinstance(obj["x"], str) and obj["x"].strip():
            report.error(f"[Gate 1] {label}: unsupported expression 'x' at {path}")
        # Keyframe spatial tangents ("to"/"ti") are ignored by LottieEvaluator
        if "t" in obj and _is_number(obj.get("t")):
            if "to" in obj and obj["to"] is not None:
                report.error(f"[Gate 1] {label}: unsupported keyframe spatial tangent 'to' at {path}")
            if "ti" in obj and obj["ti"] is not None:
                report.error(f"[Gate 1] {label}: unsupported keyframe spatial tangent 'ti' at {path}")
        for k, v in obj.items():
            _scan_expressions_and_spatial_tangents(v, f"{path}.{k}", label, report)
    elif isinstance(obj, list):
        for idx, v in enumerate(obj):
            _scan_expressions_and_spatial_tangents(v, f"{path}[{idx}]", label, report)


def check_gate1_engine_safety(doc: Any, label: str, report: LintReport) -> bool:
    err_before = len(report.errors)
    if not isinstance(doc, dict):
        report.error(f"[Gate 1] {label}: top-level JSON must be an object")
        return False

    _check_all_numbers_finite(doc, "$", label, report)

    for key in ("w", "h", "fr"):
        val = doc.get(key)
        if not _is_number(val) or float(val) <= 0.0:
            report.error(f"[Gate 1] {label}: top-level '{key}' must be a positive number (got {val!r})")

    ip = doc.get("ip")
    op = doc.get("op")
    if not (_is_number(ip) and _is_number(op) and float(op) > float(ip)):
        report.error(f"[Gate 1] {label}: top-level 'op' must be > 'ip' (got ip={ip!r}, op={op!r})")

    if doc.get("ddd") not in (None, 0, False):
        report.error(f"[Gate 1] {label}: 3D composition (ddd={doc.get('ddd')!r}) is forbidden")

    assets = doc.get("assets")
    if assets is not None:
        if not isinstance(assets, list) or len(assets) > 0:
            report.error(f"[Gate 1] {label}: top-level 'assets' must be absent or empty (found {len(assets) if isinstance(assets, list) else type(assets).__name__})")

    layers = doc.get("layers")
    if not isinstance(layers, list) or not layers:
        report.error(f"[Gate 1] {label}: top-level 'layers' must be a non-empty list")
        return False

    referenced_parents: Set[int] = set()
    for lyr in layers:
        if isinstance(lyr, dict) and isinstance(lyr.get("parent"), int) and not isinstance(lyr.get("parent"), bool):
            referenced_parents.add(lyr["parent"])

    def walk_shapes(items: Any, path: str) -> None:
        if not isinstance(items, list):
            report.error(f"[Gate 1] {label}: expected shape list at {path}")
            return
        for idx, item in enumerate(items):
            item_path = f"{path}[{idx}]"
            if not isinstance(item, dict):
                report.error(f"[Gate 1] {label}: shape item must be an object at {item_path}")
                continue
            ty = item.get("ty")
            if ty not in ALLOWED_SHAPE_TYPES:
                hint = " (explicitly unsupported by LottieEngine)" if ty in FORBIDDEN_SHAPE_TYPES else ""
                report.error(
                    f"[Gate 1] {label}: forbidden shape item ty={ty!r}{hint} at {item_path}; "
                    f"allowed={sorted(ALLOWED_SHAPE_TYPES)}"
                )
                continue
            if ty == "gr":
                walk_shapes(item.get("it", []), f"{item_path}.it")
            elif ty == "tm":
                if item.get("m") == 2:
                    report.error(
                        f"[Gate 1] {label}: trim path m=2 (individually mode) is unsupported at {item_path}"
                    )
            elif ty == "sh":
                ks = item.get("ks")
                if not isinstance(ks, dict):
                    report.error(f"[Gate 1] {label}: path shape missing 'ks' object at {item_path}")
                else:
                    if ks.get("a") == 1:
                        k_list = ks.get("k")
                        if not isinstance(k_list, list) or not k_list:
                            report.error(f"[Gate 1] {label}: animated path 'ks.k' must be non-empty list at {item_path}")
                        else:
                            for k_idx, kf in enumerate(k_list):
                                if not isinstance(kf, dict):
                                    continue
                                for field_name in ("s", "e"):
                                    if field_name in kf and kf[field_name] is not None:
                                        val = kf[field_name]
                                        bz = val[0] if isinstance(val, list) and val else val
                                        _validate_bezier_dict(bz, f"{item_path}.ks.k[{k_idx}].{field_name}", label, report)
                    else:
                        _validate_bezier_dict(ks.get("k"), f"{item_path}.ks.k", label, report)

    for idx, layer in enumerate(layers):
        l_path = f"layers[{idx}]"
        if not isinstance(layer, dict):
            report.error(f"[Gate 1] {label}: layer must be an object at {l_path}")
            continue

        ty = layer.get("ty")
        if ty == 4:
            walk_shapes(layer.get("shapes", []), f"{l_path}.shapes")
        elif ty == 3:
            ind = layer.get("ind")
            if ind not in referenced_parents:
                report.error(
                    f"[Gate 1] {label}: null layer (ty=3, ind={ind!r}) at {l_path} is not referenced by any child 'parent'"
                )
            if layer.get("shapes"):
                report.error(f"[Gate 1] {label}: null layer (ty=3) at {l_path} must not contain 'shapes'")
        else:
            report.error(
                f"[Gate 1] {label}: forbidden layer ty={ty!r} at {l_path}; only ty=4 (Shape) or referenced ty=3 (Null) allowed"
            )

        if layer.get("masksProperties"):
            report.error(f"[Gate 1] {label}: unsupported 'masksProperties' at {l_path}")
        if layer.get("tt") not in (None, 0):
            report.error(f"[Gate 1] {label}: unsupported track matte 'tt={layer.get('tt')!r}' at {l_path}")
        if layer.get("td") not in (None, 0):
            report.error(f"[Gate 1] {label}: unsupported track matte source 'td={layer.get('td')!r}' at {l_path}")
        if layer.get("ef"):
            report.error(f"[Gate 1] {label}: unsupported layer effects 'ef' at {l_path}")
        if layer.get("bm") not in (None, 0):
            report.error(f"[Gate 1] {label}: unsupported blend mode 'bm={layer.get('bm')!r}' at {l_path}")
        if layer.get("ddd") not in (None, 0, False):
            report.error(f"[Gate 1] {label}: unsupported 3D layer 'ddd={layer.get('ddd')!r}' at {l_path}")
        if layer.get("ao") not in (None, 0, False):
            report.error(f"[Gate 1] {label}: unsupported auto-orient 'ao={layer.get('ao')!r}' at {l_path}")

    _scan_expressions_and_spatial_tangents(doc, "$", label, report)
    return len(report.errors) == err_before


# MARK: - Gate 3: Tier Quantitative Budgets (`v2-governed`)


def _iter_all_shape_items(layers: List[Dict[str, Any]]) -> Iterable[Tuple[str, Dict[str, Any]]]:
    def recurse(items: Any, prefix: str) -> Iterable[Tuple[str, Dict[str, Any]]]:
        if not isinstance(items, list):
            return
        for idx, item in enumerate(items):
            if not isinstance(item, dict):
                continue
            item_path = f"{prefix}[{idx}]"
            yield (item_path, item)
            if item.get("ty") == "gr":
                yield from recurse(item.get("it", []), f"{item_path}.it")

    for l_idx, layer in enumerate(layers):
        if isinstance(layer, dict) and layer.get("ty") == 4:
            yield from recurse(layer.get("shapes", []), f"layers[{l_idx}].shapes")


def _collect_scalar_samples(prop: Any) -> List[float]:
    if not isinstance(prop, dict):
        return [float(prop)] if _is_number(prop) else []
    if prop.get("a") != 1:
        k = prop.get("k")
        if _is_number(k):
            return [float(k)]
        if isinstance(k, list) and k and _is_number(k[0]):
            return [float(k[0])]
        return []
    out: List[float] = []
    for kf in prop.get("k", []):
        if not isinstance(kf, dict):
            continue
        for fn in ("s", "e"):
            val = kf.get(fn)
            if _is_number(val):
                out.append(float(val))
            elif isinstance(val, list) and val and _is_number(val[0]):
                out.append(float(val[0]))
    return out


def _collect_vec2_samples(prop: Any) -> List[Tuple[float, float]]:
    if not isinstance(prop, dict):
        return []
    if prop.get("a") != 1:
        k = prop.get("k")
        if isinstance(k, list) and len(k) >= 2 and _is_number(k[0]) and _is_number(k[1]):
            return [(float(k[0]), float(k[1]))]
        return []
    out: List[Tuple[float, float]] = []
    for kf in prop.get("k", []):
        if not isinstance(kf, dict):
            continue
        for fn in ("s", "e"):
            val = kf.get(fn)
            if isinstance(val, list) and len(val) >= 2 and _is_number(val[0]) and _is_number(val[1]):
                out.append((float(val[0]), float(val[1])))
    return out


def check_gate3_tier_budgets(
    doc: Dict[str, Any],
    byte_size: int,
    tier: str,
    registry: Dict[str, Any],
    label: str,
    report: LintReport,
) -> bool:
    err_before = len(report.errors)
    tiers = registry.get("tiers", {})
    if tier not in tiers:
        report.error(f"[Gate 3] {label}: unknown tier {tier!r} (valid: {sorted(tiers.keys())})")
        return False

    spec = tiers[tier]
    w = float(doc["w"])
    h = float(doc["h"])
    fr = float(doc["fr"])
    ip = float(doc["ip"])
    op = float(doc["op"])
    min_dim = min(w, h)

    allowed_canvases = [tuple(c) for c in spec["allowedCanvases"]]
    if (int(round(w)), int(round(h))) not in allowed_canvases:
        report.error(
            f"[Gate 3] {label} ({tier}): canvas {int(w)}x{int(h)} not in allowed {spec['allowedCanvases']}"
        )

    expected_fr = float(spec["authoringFPS"])
    if abs(fr - expected_fr) > 1e-4:
        report.error(f"[Gate 3] {label} ({tier}): authoring fr={fr:g} must equal {expected_fr:g}")

    dur = (op - ip) / fr
    min_dur = float(spec["minDurationSec"])
    max_dur = float(spec["maxDurationSec"])
    if dur < min_dur - 1e-4 or dur > max_dur + 1e-4:
        report.error(
            f"[Gate 3] {label} ({tier}): duration {dur:.3f}s outside tier budget [{min_dur:.2f}s, {max_dur:.2f}s]"
        )

    layers = doc.get("layers", [])
    shape_layers = [l for l in layers if isinstance(l, dict) and l.get("ty") == 4]
    max_layers = int(spec["maxLayers"])
    if len(shape_layers) > max_layers:
        report.error(
            f"[Gate 3] {label} ({tier}): {len(shape_layers)} shape layers exceeds maxLayers={max_layers}"
        )

    all_items = list(_iter_all_shape_items(layers))
    max_ops = int(spec["maxShapeOps"])
    if len(all_items) > max_ops:
        report.error(
            f"[Gate 3] {label} ({tier}): {len(all_items)} total shape ops exceeds maxShapeOps={max_ops}"
        )

    kb = byte_size / 1024.0
    max_kb = float(spec["maxKB"])
    if kb > max_kb + 1e-6:
        report.error(f"[Gate 3] {label} ({tier}): file size {kb:.2f} KB exceeds maxKB={max_kb:.1f} KB")

    sw_min, sw_max = float(spec["strokeWidthRatioRange"][0]), float(spec["strokeWidthRatioRange"][1])
    cr_min, cr_max = float(spec["cornerRadiusRatioRange"][0]), float(spec["cornerRadiusRatioRange"][1])
    allow_pill = bool(spec.get("allowPillRadius", True))

    for item_path, item in all_items:
        ty = item.get("ty")
        if ty == "st":
            lc = item.get("lc")
            lj = item.get("lj")
            if lc != 2:
                report.error(
                    f"[Gate 3] {label} ({tier}): stroke at {item_path} has lc={lc!r}; must be lc=2 (round cap)"
                )
            if lj != 2:
                report.error(
                    f"[Gate 3] {label} ({tier}): stroke at {item_path} has lj={lj!r}; must be lj=2 (round join)"
                )
            widths = _collect_scalar_samples(item.get("w"))
            if not widths:
                report.error(f"[Gate 3] {label} ({tier}): stroke at {item_path} missing numeric width 'w'")
            for sw in widths:
                ratio = sw / min_dim
                if ratio < sw_min - 1e-4 or ratio > sw_max + 1e-4:
                    report.error(
                        f"[Gate 3] {label} ({tier}): stroke width {sw:g}px ({ratio:.4f} of min canvas {min_dim:g}px) "
                        f"at {item_path} outside [{sw_min:.4f}, {sw_max:.4f}]"
                    )
        elif ty == "rc":
            sizes = _collect_vec2_samples(item.get("s"))
            radii = _collect_scalar_samples(item.get("r"))
            if sizes and radii:
                min_rect_dim = min(min(rw, rh) for rw, rh in sizes)
                if min_rect_dim > 0:
                    for raw_r in radii:
                        eff_r = min(max(raw_r, 0.0), min_rect_dim * 0.5)
                        ratio = eff_r / min_rect_dim
                        in_range = (cr_min - 1e-3) <= ratio <= (cr_max + 1e-3)
                        is_pill = allow_pill and abs(ratio - 0.5) <= 0.02
                        if not (in_range or is_pill):
                            report.error(
                                f"[Gate 3] {label} ({tier}): rect corner radius {raw_r:g}px "
                                f"(ratio {ratio:.3f} of min dim {min_rect_dim:g}px) at {item_path} "
                                f"outside [{cr_min:.2f}, {cr_max:.2f}] or pill (0.50)"
                            )

    return len(report.errors) == err_before


# MARK: - Gate 4: Canonical Palette & @tok: Enforcement (`v2-governed`)


def _extract_rgb_triplet(arr: Any) -> Optional[Tuple[float, float, float]]:
    if not isinstance(arr, list) or len(arr) < 3:
        return None
    if not all(_is_number(arr[i]) for i in range(3)):
        return None
    return (float(arr[0]), float(arr[1]), float(arr[2]))


def _is_pure_black(rgb: Tuple[float, float, float]) -> bool:
    return rgb[0] < 0.01 and rgb[1] < 0.01 and rgb[2] < 0.01


def _matches_rgb(actual: Tuple[float, float, float], target: Sequence[float], tol: float) -> bool:
    return all(abs(actual[i] - float(target[i])) <= tol for i in range(3))


def check_gate4_palette_tokens(
    doc: Dict[str, Any],
    tier: str,
    registry: Dict[str, Any],
    label: str,
    report: LintReport,
) -> bool:
    err_before = len(report.errors)
    tokens: Dict[str, Any] = registry.get("tokens", {})
    tol = float(registry.get("tolerance", {}).get("channelDeltaRGB", 0.008))
    max_colors = int(registry["tiers"][tier]["maxSemanticColors"])

    used_channels: Set[str] = set()

    for item_path, item in _iter_all_shape_items(doc.get("layers", [])):
        ty = item.get("ty")
        if ty not in ("fl", "st"):
            continue

        nm = str(item.get("nm", ""))
        tok_match = TOK_TAG_RE.search(nm)
        channel = tok_match.group(1) if tok_match else None

        color_prop = item.get("c")
        if not isinstance(color_prop, dict):
            report.error(f"[Gate 4] {label}: paint item '{ty}' at {item_path} missing color property 'c'")
            continue

        is_anim = color_prop.get("a") == 1

        if not is_anim:
            rgb = _extract_rgb_triplet(color_prop.get("k"))
            if rgb is None:
                report.error(f"[Gate 4] {label}: invalid static color at {item_path}")
                continue
            if any(c < 0.0 or c > 1.0 for c in rgb):
                report.error(f"[Gate 4] {label}: color {rgb} at {item_path} must be normalized [0..1]")
                continue
            if _is_pure_black(rgb):
                report.error(
                    f"[Gate 4] {label}: forbidden pure black #000000 at {item_path}; use @tok:primaryInk (#16171B)"
                )
                continue

            if not channel:
                report.error(
                    f"[Gate 4] {label}: static '{ty}' at {item_path} (color {_rgb01_to_hex(rgb)}) missing required '@tok:<channel>' tag in nm={nm!r}"
                )
                continue

            if channel not in tokens:
                report.error(
                    f"[Gate 4] {label}: unknown '@tok:{channel}' at {item_path}; valid channels={sorted(tokens.keys())}"
                )
                continue

            expected_rgb = tokens[channel]["rgbLight"]
            if not _matches_rgb(rgb, expected_rgb, tol):
                report.error(
                    f"[Gate 4] {label}: color {_rgb01_to_hex(rgb)} ({[round(x, 3) for x in rgb]}) at {item_path} "
                    f"drifts from @tok:{channel} {tokens[channel]['light']} ({expected_rgb[:3]}) beyond deltaRGB={tol}"
                )
                continue

            used_channels.add(channel)
        else:
            if channel and channel not in tokens:
                report.error(
                    f"[Gate 4] {label}: unknown '@tok:{channel}' on animated '{ty}' at {item_path}"
                )
            kfs = color_prop.get("k", [])
            if not isinstance(kfs, list) or not kfs:
                report.error(f"[Gate 4] {label}: animated color at {item_path} has empty keyframes")
                continue
            for k_idx, kf in enumerate(kfs):
                if not isinstance(kf, dict):
                    continue
                for fn in ("s", "e"):
                    if fn not in kf or kf[fn] is None:
                        continue
                    rgb = _extract_rgb_triplet(kf[fn])
                    if rgb is None:
                        report.error(f"[Gate 4] {label}: invalid animated color keyframe at {item_path}.c.k[{k_idx}].{fn}")
                        continue
                    if _is_pure_black(rgb):
                        report.error(
                            f"[Gate 4] {label}: forbidden pure black #000000 in animated color at {item_path}.c.k[{k_idx}].{fn}"
                        )
                        continue
                    matched_tok: Optional[str] = None
                    for tok_name, tok_spec in tokens.items():
                        if _matches_rgb(rgb, tok_spec["rgbLight"], tol):
                            matched_tok = tok_name
                            break
                    if matched_tok is None:
                        report.error(
                            f"[Gate 4] {label}: off-brand animated color {_rgb01_to_hex(rgb)} at {item_path}.c.k[{k_idx}].{fn} "
                            f"does not match any canonical token within deltaRGB={tol}"
                        )
                    else:
                        used_channels.add(matched_tok)

    if len(used_channels) > max_colors:
        report.error(
            f"[Gate 4] {label} ({tier}): uses {len(used_channels)} distinct semantic tokens {sorted(used_channels)}, "
            f"exceeding 2+1 tier limit maxSemanticColors={max_colors}"
        )

    return len(report.errors) == err_before


# MARK: - Gate 5: Motion Curve & Easing Envelope (`v2-governed`)


def check_gate5_motion_curves(
    doc: Dict[str, Any],
    registry: Dict[str, Any],
    label: str,
    report: LintReport,
) -> bool:
    err_before = len(report.errors)
    ip = float(doc["ip"])
    op = float(doc["op"])
    tol_cfg = registry.get("tolerance", {})
    preset_tol = float(tol_cfg.get("easingPresetDelta", 0.02))
    bounds = tol_cfg.get("easingBounds", {})
    x_min = float(bounds.get("xMin", 0.0))
    x_max = float(bounds.get("xMax", 1.0))
    oy_min = float(bounds.get("outYMin", -0.10))
    oy_max = float(bounds.get("outYMax", 1.05))
    iy_min = float(bounds.get("inYMin", 0.0))
    iy_max = float(bounds.get("inYMax", 1.28))

    presets: List[Tuple[str, float, float, float, float]] = []
    for pname, pspec in registry.get("easingPresets", {}).items():
        presets.append(
            (
                pname,
                float(pspec["o"]["x"]),
                float(pspec["o"]["y"]),
                float(pspec["i"]["x"]),
                float(pspec["i"]["y"]),
            )
        )

    def walk(obj: Any, path: str) -> None:
        if isinstance(obj, dict):
            if obj.get("a") == 1 and isinstance(obj.get("k"), list):
                kfs = obj["k"]
                prev_t: Optional[float] = None
                prev_hold = False
                for idx, kf in enumerate(kfs):
                    if not isinstance(kf, dict):
                        continue
                    t_raw = kf.get("t")
                    if not _is_number(t_raw):
                        report.error(f"[Gate 5] {label}: keyframe missing numeric 't' at {path}.k[{idx}]")
                        continue
                    t = float(t_raw)
                    if t < ip - 1e-6 or t > op + 1e-6:
                        report.error(
                            f"[Gate 5] {label}: keyframe time t={t:g} outside composition [{ip:g}, {op:g}] at {path}.k[{idx}]"
                        )
                    if prev_t is not None:
                        if t < prev_t:
                            report.error(
                                f"[Gate 5] {label}: non-monotonic keyframe time t={t:g} < prev {prev_t:g} at {path}.k[{idx}]"
                            )
                        elif abs(t - prev_t) < 1e-9 and not prev_hold:
                            report.error(
                                f"[Gate 5] {label}: zero-duration non-hold duplicate keyframe at t={t:g} ({path}.k[{idx}])"
                            )
                    is_hold = bool(kf.get("h"))
                    prev_t = t
                    prev_hold = is_hold

                    is_last = idx == len(kfs) - 1
                    if is_hold or is_last:
                        continue

                    o_dict = kf.get("o")
                    i_dict = kf.get("i")
                    if o_dict is None and i_dict is None:
                        # Implicit linear interpolation when tangents omitted is allowed
                        continue
                    if not (isinstance(o_dict, dict) and isinstance(i_dict, dict)):
                        report.error(
                            f"[Gate 5] {label}: incomplete easing tangents (o/i) at {path}.k[{idx}]"
                        )
                        continue

                    ox = _extract_tangent_scalar(o_dict.get("x"))
                    oy = _extract_tangent_scalar(o_dict.get("y"))
                    ix = _extract_tangent_scalar(i_dict.get("x"))
                    iy = _extract_tangent_scalar(i_dict.get("y"))
                    if None in (ox, oy, ix, iy):
                        report.error(f"[Gate 5] {label}: non-numeric easing tangents at {path}.k[{idx}]")
                        continue

                    assert ox is not None and oy is not None and ix is not None and iy is not None
                    if not (x_min <= ox <= x_max and x_min <= ix <= x_max):
                        report.error(
                            f"[Gate 5] {label}: bezier x handle out of [{x_min}, {x_max}] "
                            f"(o.x={ox:g}, i.x={ix:g}) at {path}.k[{idx}]"
                        )
                        continue
                    if not (oy_min <= oy <= oy_max and iy_min <= iy <= iy_max):
                        report.error(
                            f"[Gate 5] {label}: bezier y handle out of envelope "
                            f"(o.y={oy:g} not in [{oy_min}, {oy_max}] or i.y={iy:g} not in [{iy_min}, {iy_max}]) "
                            f"at {path}.k[{idx}]"
                        )
                        continue

                    matched = any(
                        abs(ox - px) <= preset_tol
                        and abs(oy - py) <= preset_tol
                        and abs(ix - qx) <= preset_tol
                        and abs(iy - qy) <= preset_tol
                        for _, px, py, qx, qy in presets
                    )
                    if not matched:
                        report.error(
                            f"[Gate 5] {label}: non-canonical easing ({ox:.2f}, {oy:.2f}, {ix:.2f}, {iy:.2f}) "
                            f"at {path}.k[{idx}] does not match any of the 5 canonical presets within +-{preset_tol}"
                        )
                return

            for k, v in obj.items():
                walk(v, f"{path}.{k}")
        elif isinstance(obj, list):
            for idx, v in enumerate(obj):
                walk(v, f"{path}[{idx}]")

    walk(doc, "$")
    return len(report.errors) == err_before


# MARK: - Gate 6: Reduce-Motion & Non-Blank Static Frame Proof (`v2-governed`)


def _max_drawable_opacity_in_items(items: Any, frame: float, inherited_opacity: float) -> float:
    if not isinstance(items, list) or inherited_opacity <= 0.0:
        return 0.0

    group_opacity_factor = 1.0
    has_geometry = False
    for item in items:
        if not isinstance(item, dict) or item.get("hd") is True:
            continue
        ty = item.get("ty")
        if ty == "tr":
            group_opacity_factor = max(0.0, min(1.0, evaluate_scalar_property(item.get("o"), frame, 100.0) / 100.0))
        elif ty in ("rc", "el", "sh"):
            has_geometry = True

    effective_base = inherited_opacity * group_opacity_factor
    if effective_base <= 0.0:
        return 0.0

    best = 0.0
    for item in items:
        if not isinstance(item, dict) or item.get("hd") is True:
            continue
        ty = item.get("ty")
        if ty == "gr":
            sub = _max_drawable_opacity_in_items(item.get("it", []), frame, effective_base)
            if sub > best:
                best = sub
        elif ty == "fl" and has_geometry:
            paint_op = max(0.0, min(1.0, evaluate_scalar_property(item.get("o"), frame, 100.0) / 100.0))
            best = max(best, effective_base * paint_op)
        elif ty == "st" and has_geometry:
            paint_op = max(0.0, min(1.0, evaluate_scalar_property(item.get("o"), frame, 100.0) / 100.0))
            width = max(0.0, evaluate_scalar_property(item.get("w"), frame, 0.0))
            if width > 1e-4:
                best = max(best, effective_base * paint_op)
    return best


def check_gate6_reduce_motion_static_frame(
    doc: Dict[str, Any],
    tier: str,
    loop_mode: str,
    static_progress: Any,
    registry: Dict[str, Any],
    label: str,
    report: LintReport,
) -> bool:
    err_before = len(report.errors)
    spec = registry["tiers"][tier]

    if loop_mode not in ALLOWED_LOOP_MODES:
        report.error(f"[Gate 6] {label}: invalid loopMode={loop_mode!r} (valid: {sorted(ALLOWED_LOOP_MODES)})")
    elif loop_mode not in spec["allowedLoopModes"]:
        report.error(
            f"[Gate 6] {label} ({tier}): loopMode={loop_mode!r} forbidden for tier '{tier}'; "
            f"allowed={spec['allowedLoopModes']}"
        )

    if not _is_number(static_progress) or not (0.0 <= float(static_progress) <= 1.0):
        report.error(f"[Gate 6] {label}: staticProgress={static_progress!r} must be in [0.0, 1.0]")
        return False

    ip = float(doc["ip"])
    op = float(doc["op"])
    frame = ip + float(static_progress) * (op - ip)

    visible_layers = 0
    for layer in doc.get("layers", []):
        if not isinstance(layer, dict) or layer.get("ty") != 4:
            continue
        if layer.get("hd") is True:
            continue
        l_ip = float(layer.get("ip", ip))
        l_op = float(layer.get("op", op))
        is_at_final = abs(frame - op) < 1e-4 and l_op >= op
        if not (frame >= l_ip and (frame < l_op or is_at_final)):
            continue

        ks = layer.get("ks", {})
        layer_op = max(0.0, min(1.0, evaluate_scalar_property(ks.get("o"), frame, 100.0) / 100.0))
        if layer_op <= 0.10:
            continue

        # Also check effective drawable opacity (accounting for nested group/fill/stroke opacity)
        eff_op = _max_drawable_opacity_in_items(layer.get("shapes", []), frame, layer_op)
        if eff_op > 0.10:
            visible_layers += 1

    if visible_layers < 1:
        report.error(
            f"[Gate 6] {label}: blank Reduce-Motion frame at staticProgress={float(static_progress):.2f} "
            f"(frame {frame:.2f}) — found 0 visible drawable shape layers with opacity > 10%"
        )

    return len(report.errors) == err_before


# MARK: - Gate 8: EditorialTheme.swift SSOT Token Sync


def _extract_block(text: str, marker: str) -> Optional[str]:
    start = text.find(marker)
    if start < 0:
        return None
    brace_start = text.find("(", start)
    if brace_start < 0:
        return None
    depth = 0
    for idx in range(brace_start, len(text)):
        ch = text[idx]
        if ch == "(":
            depth += 1
        elif ch == ")":
            depth -= 1
            if depth == 0:
                return text[brace_start : idx + 1]
    return None


def _extract_raster_hex(block: str, field_name: str) -> Optional[str]:
    m = re.search(rf"\b{re.escape(field_name)}\s*:\s*uiColor\s*\(\s*hex\s*:\s*0x([0-9A-Fa-f]{{6}})\b", block)
    return f"#{m.group(1).upper()}" if m else None


def check_gate8_editorial_theme_sync(
    repo_root: Path,
    registry: Dict[str, Any],
    report: LintReport,
) -> bool:
    err_before = len(report.errors)
    theme_path = repo_root / "HaskellLearning" / "Theme" / "EditorialTheme.swift"
    if not theme_path.is_file():
        report.error("[Gate 8] Missing HaskellLearning/Theme/EditorialTheme.swift")
        return False

    theme_text = theme_path.read_text(encoding="utf-8")
    tokens: Dict[str, Any] = registry.get("tokens", {})

    blocks: Dict[str, Optional[str]] = {
        "light": _extract_block(theme_text, "private static let lightStandard = EditorialRasterColors"),
        "lightHC": _extract_block(theme_text, "private static let lightHighContrast = EditorialRasterColors"),
        "dark": _extract_block(theme_text, "private static let darkStandard = EditorialRasterColors"),
        "darkHC": _extract_block(theme_text, "private static let darkHighContrast = EditorialRasterColors"),
    }

    missing_blocks = [k for k, v in blocks.items() if v is None]
    if missing_blocks:
        report.error(f"[Gate 8] Could not parse EditorialRasterColors blocks in EditorialTheme.swift: {missing_blocks}")
        return False

    # Also extract archivalHighlightRail from EditorialPalette.buildAdaptive
    archival_match = re.search(
        r"archivalHighlightRail\s*:\s*dynamicPair\s*\(\s*light\s*:\s*0x([0-9A-Fa-f]{6})\s*,\s*dark\s*:\s*0x([0-9A-Fa-f]{6})\s*\)",
        theme_text,
    )
    archival_light = f"#{archival_match.group(1).upper()}" if archival_match else None
    archival_dark = f"#{archival_match.group(2).upper()}" if archival_match else None
    if not archival_light or not archival_dark:
        report.error("[Gate 8] Could not parse archivalHighlightRail hex pair from EditorialTheme.swift")

    # Map each token's 4 modes to exact EditorialTheme.swift extractions
    direct_raster_map: Dict[str, Dict[str, str]] = {
        "primaryInk": {"light": "ink", "lightHC": "ink", "dark": "ink", "darkHC": "ink"},
        "secondaryInk": {
            "light": "secondaryInk",
            "lightHC": "secondaryInk",
            "dark": "secondaryInk",
            "darkHC": "secondaryInk",
        },
        "accentCobalt": {"light": "accent", "lightHC": "accent", "dark": "accent", "darkHC": "accent"},
        "accentWash": {
            "light": "tintedSelectionFill",
            "lightHC": "tintedSelectionFill",
            "dark": "tintedSelectionFill",
            "darkHC": "tintedSelectionFill",
        },
        "vermilionSignal": {
            "light": "pitfallAccent",
            "lightHC": "pitfallAccent",
            "dark": "pitfallAccent",
            "darkHC": "pitfallAccent",
        },
        "jadeVerified": {"light": "jade", "lightHC": "jade", "dark": "jade", "darkHC": "jade"},
        "surfaceWell": {
            "light": "codeWell",
            "lightHC": "hoverSurface",
            "dark": "codeWell",
            "darkHC": "hoverSurface",
        },
        "surfaceFolio": {"light": "surface", "lightHC": "surface", "dark": "surface", "darkHC": "surface"},
    }

    verified_hexes = 0

    for tok_name, mode_fields in direct_raster_map.items():
        tok_spec = tokens.get(tok_name)
        if not isinstance(tok_spec, dict):
            report.error(f"[Gate 8] Missing canonical token '{tok_name}' in scripts/lottie_registry.json")
            continue
        for mode, field_name in mode_fields.items():
            swift_hex = _extract_raster_hex(blocks[mode] or "", field_name)
            reg_hex = str(tok_spec.get(mode, "")).upper()
            if not swift_hex:
                report.error(f"[Gate 8] Could not extract {mode}.{field_name} from EditorialTheme.swift")
            elif reg_hex != swift_hex:
                report.error(
                    f"[Gate 8] Token drift on '{tok_name}.{mode}': lottie_registry.json={reg_hex} != EditorialTheme.swift={swift_hex}"
                )
            else:
                verified_hexes += 1

    # Verify amberWarm (archivalHighlightRail for Std + syntaxLiteral for HC)
    amber = tokens.get("amberWarm")
    if not isinstance(amber, dict):
        report.error("[Gate 8] Missing canonical token 'amberWarm' in scripts/lottie_registry.json")
    else:
        amber_expected = {
            "light": archival_light,
            "lightHC": _extract_raster_hex(blocks["lightHC"] or "", "literal"),
            "dark": archival_dark,
            "darkHC": _extract_raster_hex(blocks["darkHC"] or "", "literal"),
        }
        for mode, swift_hex in amber_expected.items():
            reg_hex = str(amber.get(mode, "")).upper()
            if not swift_hex:
                report.error(f"[Gate 8] Could not extract amberWarm.{mode} from EditorialTheme.swift")
            elif reg_hex != swift_hex:
                report.error(
                    f"[Gate 8] Token drift on 'amberWarm.{mode}': lottie_registry.json={reg_hex} != EditorialTheme.swift={swift_hex}"
                )
            else:
                verified_hexes += 1

    # Verify hairlineMuted (derived solid from hairline alpha on EditorialTheme base inks + LottieEvaluator LUT)
    hairline = tokens.get("hairlineMuted")
    if not isinstance(hairline, dict):
        report.error("[Gate 8] Missing canonical token 'hairlineMuted' in scripts/lottie_registry.json")
    else:
        for mode in ("light", "lightHC", "dark", "darkHC"):
            val = str(hairline.get(mode, ""))
            if not HEX_RE.match(val):
                report.error(f"[Gate 8] Invalid hex for hairlineMuted.{mode}: {val!r}")
            else:
                verified_hexes += 1
        # Verify hairline base colors in EditorialTheme.swift match primaryInk light/dark
        hl_light_base = _extract_raster_hex(blocks["light"] or "", "hairline")
        hl_dark_base = _extract_raster_hex(blocks["dark"] or "", "hairline")
        if hl_light_base != tokens.get("primaryInk", {}).get("light") or hl_dark_base != tokens.get("primaryInk", {}).get("dark"):
            report.error(
                f"[Gate 8] EditorialTheme.swift hairline base inks ({hl_light_base}/{hl_dark_base}) "
                f"diverged from primaryInk ({tokens.get('primaryInk', {}).get('light')}/{tokens.get('primaryInk', {}).get('dark')})"
            )

    # Verify every token's rgbLight matches its light hex within rounding tolerance (0.004)
    for tok_name, tok_spec in tokens.items():
        light_hex = str(tok_spec.get("light", ""))
        rgb_light = tok_spec.get("rgbLight")
        if not HEX_RE.match(light_hex):
            report.error(f"[Gate 8] Token '{tok_name}' has invalid light hex {light_hex!r}")
            continue
        rgb = _extract_rgb_triplet(rgb_light)
        if rgb is None:
            report.error(f"[Gate 8] Token '{tok_name}' missing valid rgbLight [r,g,b,a]")
            continue
        expected_rgb = _hex_to_rgb01(light_hex)
        if not _matches_rgb(rgb, expected_rgb, 0.004):
            report.error(
                f"[Gate 8] Token '{tok_name}' rgbLight {rgb} does not match light hex {light_hex} ({tuple(round(x, 3) for x in expected_rgb)})"
            )

    if len(report.errors) == err_before:
        report.ok(
            f"Gate 8 (EditorialTheme.swift SSOT Sync): {len(tokens)} semantic tokens ({verified_hexes} Light/HC/Dark/DarkHC hexes) 1:1 synchronized"
        )
    return len(report.errors) == err_before


# MARK: - Full Repository Audit


def validate_v2_document(
    doc: Any,
    byte_size: int,
    tier: str,
    loop_mode: str,
    static_progress: float,
    registry: Dict[str, Any],
    label: str,
    report: LintReport,
) -> bool:
    """Runs Gates 1, 3, 4, 5, 6 on a single v2-governed Lottie document (used by full audit & --self-test)."""
    ok1 = check_gate1_engine_safety(doc, label, report)
    if not ok1 or not isinstance(doc, dict):
        return False
    ok3 = check_gate3_tier_budgets(doc, byte_size, tier, registry, label, report)
    ok4 = check_gate4_palette_tokens(doc, tier, registry, label, report)
    ok5 = check_gate5_motion_curves(doc, registry, label, report)
    ok6 = check_gate6_reduce_motion_static_frame(doc, tier, loop_mode, static_progress, registry, label, report)
    return ok1 and ok3 and ok4 and ok5 and ok6


def run_audit(repo_root: Path, strict: bool = False) -> LintReport:
    report = LintReport()
    registry_path = repo_root / "scripts" / "lottie_registry.json"
    lottie_dir = repo_root / "HaskellLearning" / "Resources" / "Lottie"
    manifest_path = repo_root / "HaskellLearning" / "Resources" / "Data" / "animations_manifest.json"

    if not registry_path.is_file():
        report.error(f"Missing Lottie governance registry: {registry_path.relative_to(repo_root)}")
        return report

    try:
        registry = json.loads(registry_path.read_text(encoding="utf-8"))
    except Exception as exc:
        report.error(f"Invalid JSON in scripts/lottie_registry.json: {exc}")
        return report

    if registry.get("schemaVersion") != 1:
        report.error(f"Unsupported lottie_registry.json schemaVersion={registry.get('schemaVersion')!r} (expected 1)")

    # Gate 8: EditorialTheme.swift SSOT sync
    check_gate8_editorial_theme_sync(repo_root, registry, report)

    # Gate 7: Naming, Registry & Manifest Sync
    err_g7_before = len(report.errors)
    if not lottie_dir.is_dir():
        report.error("Missing HaskellLearning/Resources/Lottie/ directory")
        return report

    disk_files = sorted(lottie_dir.glob("*.json"))
    disk_by_stem: Dict[str, Path] = {p.stem: p for p in disk_files}
    reg_assets: Dict[str, Any] = registry.get("assets", {})

    for stem, fpath in disk_by_stem.items():
        if not SNAKE_CASE_RE.match(stem):
            report.error(
                f"[Gate 7] Lottie filename '{fpath.name}' is not lowercase ASCII snake_case (expected ^[a-z][a-z0-9_]*$)"
            )
        if stem not in reg_assets:
            report.error(
                f"[Gate 7] Orphan unregistered Lottie file '{fpath.relative_to(repo_root)}'; "
                f"register it in scripts/lottie_registry.json"
            )

    for reg_name in sorted(reg_assets.keys()):
        if not SNAKE_CASE_RE.match(reg_name):
            report.error(f"[Gate 7] Registry key '{reg_name}' is not lowercase ASCII snake_case")
        if reg_name not in disk_by_stem:
            report.error(
                f"[Gate 7] Registered asset '{reg_name}' missing on disk at HaskellLearning/Resources/Lottie/{reg_name}.json"
            )

    manifest_lotties: Set[str] = set()
    if not manifest_path.is_file():
        report.error("[Gate 7] Missing HaskellLearning/Resources/Data/animations_manifest.json")
    else:
        try:
            manifest_items = json.loads(manifest_path.read_text(encoding="utf-8"))
            if isinstance(manifest_items, list):
                for item in manifest_items:
                    if isinstance(item, dict) and str(item.get("kind", "")).lower() == "lottie":
                        res_name = str(item.get("resourceName", "")).strip()
                        if res_name:
                            manifest_lotties.add(res_name)
        except Exception as exc:
            report.error(f"[Gate 7] Invalid JSON in animations_manifest.json: {exc}")

    for reg_name, meta in sorted(reg_assets.items()):
        tier = meta.get("tier")
        in_manifest_flag = bool(meta.get("inManifest", False))
        actually_in_manifest = reg_name in manifest_lotties
        if tier == "concept_plate" and not actually_in_manifest:
            report.error(
                f"[Gate 7] concept_plate asset '{reg_name}' must appear in animations_manifest.json with matching resourceName"
            )
        if in_manifest_flag != actually_in_manifest:
            report.error(
                f"[Gate 7] Registry '{reg_name}'.inManifest={in_manifest_flag} disagrees with animations_manifest.json ({actually_in_manifest})"
            )

    # Scan Swift files for v2-governed call-site references
    swift_corpus: Optional[str] = None
    v2_names = [n for n, m in reg_assets.items() if m.get("status") == "v2-governed"]
    if v2_names:
        swift_chunks: List[str] = []
        for sp in sorted((repo_root / "HaskellLearning").rglob("*.swift")):
            swift_chunks.append(sp.read_text(encoding="utf-8"))
        swift_corpus = "\n".join(swift_chunks)
        for v2_name in sorted(v2_names):
            if v2_name not in manifest_lotties and f'"{v2_name}"' not in swift_corpus:
                report.warn(
                    f"[Gate 7] v2-governed asset '{v2_name}' is not referenced in HaskellLearning/**/*.swift or animations_manifest.json"
                )

    if len(report.errors) == err_g7_before:
        report.ok(
            f"Gate 7 (Naming, Registry & Manifest Sync): {len(disk_files)} on-disk Lotties 1:1 registered, "
            f"0 orphans, {len(manifest_lotties)} manifest entries synced"
        )

    # Gates 1, 2, 3, 4, 5, 6 per asset
    g1_count = 0
    g1_err_before = len(report.errors)
    g2_frozen_count = 0
    g2_err_before = len(report.errors)
    v2_count = 0
    v2_err_before = len(report.errors)

    for name, fpath in sorted(disk_by_stem.items()):
        raw_bytes = fpath.read_bytes()
        meta = reg_assets.get(name, {})
        status = meta.get("status", "unregistered")

        try:
            doc = json.loads(raw_bytes.decode("utf-8"))
        except Exception as exc:
            report.error(f"[Gate 1] {name}.json: JSON decode failed: {exc}")
            continue

        # Gate 1 runs on ALL files
        check_gate1_engine_safety(doc, f"{name}.json", report)
        g1_count += 1

        if status == "legacy-frozen":
            g2_frozen_count += 1
            actual_sha = hashlib.sha256(raw_bytes).hexdigest()
            expected_sha = str(meta.get("sha256", "")).lower()
            if actual_sha != expected_sha:
                report.error(
                    f"[Gate 2] legacy-frozen asset '{name}.json' was modified! "
                    f"expected sha256={expected_sha[:16]}..., actual={actual_sha[:16]}... "
                    f"(frozen baseline assets must not be edited unless explicitly migrated to v2-governed)"
                )
        elif status == "v2-governed":
            v2_count += 1
            tier = str(meta.get("tier", ""))
            loop_mode = str(meta.get("loopMode", ""))
            static_progress = meta.get("staticProgress")
            check_gate3_tier_budgets(doc, len(raw_bytes), tier, registry, f"{name}.json", report)
            check_gate4_palette_tokens(doc, tier, registry, f"{name}.json", report)
            check_gate5_motion_curves(doc, registry, f"{name}.json", report)
            check_gate6_reduce_motion_static_frame(
                doc, tier, loop_mode, static_progress, registry, f"{name}.json", report
            )
        elif status != "unregistered":
            report.error(
                f"[Gate 2] Asset '{name}' has invalid registry status={status!r} "
                f"(expected 'legacy-frozen' or 'v2-governed')"
            )

    if len(report.errors) == g1_err_before:
        report.ok(f"Gate 1 (Engine Safety): all {g1_count} Lottie files verified pure-Swift LottieEngine safe")
    if len(report.errors) == g2_err_before:
        report.ok(
            f"Gate 2 (Legacy-Frozen Immutability): all {g2_frozen_count} baseline assets match recorded SHA-256 checksums"
        )
    if v2_count > 0 and len(report.errors) == v2_err_before:
        report.ok(f"Gates 3-6 (v2-Governed Style, Palette, Motion & Reduce-Motion): all {v2_count} v2 assets passed")
    elif v2_count == 0:
        report.ok(
            "Gates 3-6 (v2-Governed Enforcement): active and armed (0 v2-governed assets registered yet; run --self-test to verify rejection coverage)"
        )

    if strict and report.warnings:
        for w in report.warnings:
            report.error(f"[STRICT] {w}")

    return report


# MARK: - Synthetic In-Memory Self-Tests (`--self-test`)


def _make_compliant_v2_micro_icon() -> Dict[str, Any]:
    """Builds a minimal, 100% compliant v2-governed `micro_icon` (120x120, 60fps, 0.35s)."""
    return {
        "v": "5.9.0",
        "fr": 60,
        "ip": 0,
        "op": 21,
        "w": 120,
        "h": 120,
        "nm": "synthetic_compliant_micro_icon",
        "ddd": 0,
        "assets": [],
        "layers": [
            {
                "ddd": 0,
                "ind": 1,
                "ty": 4,
                "nm": "Rounded Frame",
                "sr": 1,
                "ks": {
                    "o": {
                        "a": 1,
                        "k": [
                            {
                                "t": 0,
                                "s": [0],
                                "e": [100],
                                "o": {"x": [0.22], "y": [1.0]},
                                "i": {"x": [0.36], "y": [1.0]},
                            },
                            {"t": 12, "s": [100]},
                        ],
                    },
                    "r": {"a": 0, "k": 0},
                    "p": {"a": 0, "k": [60, 60, 0]},
                    "a": {"a": 0, "k": [0, 0, 0]},
                    "s": {"a": 0, "k": [100, 100, 100]},
                },
                "ao": 0,
                "shapes": [
                    {
                        "ty": "gr",
                        "nm": "Frame Group",
                        "it": [
                            {
                                "ty": "rc",
                                "nm": "Pill Box",
                                "d": 1,
                                "p": {"a": 0, "k": [0, 0]},
                                "s": {"a": 0, "k": [60, 60]},
                                "r": {"a": 0, "k": 14},
                            },
                            {
                                "ty": "st",
                                "nm": "Accent Stroke @tok:accentCobalt",
                                "c": {"a": 0, "k": [0.169, 0.290, 0.796, 1.0]},
                                "o": {"a": 0, "k": 100},
                                "w": {"a": 0, "k": 4.0},
                                "lc": 2,
                                "lj": 2,
                                "ml": 4,
                            },
                            {
                                "ty": "tm",
                                "nm": "Draw Trim",
                                "s": {"a": 0, "k": 0},
                                "e": {
                                    "a": 1,
                                    "k": [
                                        {
                                            "t": 0,
                                            "s": [0],
                                            "e": [100],
                                            "o": {"x": [0.16], "y": [1.0]},
                                            "i": {"x": [0.30], "y": [1.0]},
                                        },
                                        {"t": 18, "s": [100]},
                                    ],
                                },
                                "o": {"a": 0, "k": 0},
                                "m": 1,
                            },
                            {
                                "ty": "tr",
                                "p": {"a": 0, "k": [0, 0]},
                                "a": {"a": 0, "k": [0, 0]},
                                "s": {"a": 0, "k": [100, 100]},
                                "r": {"a": 0, "k": 0},
                                "o": {"a": 0, "k": 100},
                            },
                        ],
                    }
                ],
                "ip": 0,
                "op": 21,
                "st": 0,
                "bm": 0,
            },
            {
                "ddd": 0,
                "ind": 2,
                "ty": 4,
                "nm": "Center Dot",
                "sr": 1,
                "ks": {
                    "o": {"a": 0, "k": 100},
                    "r": {"a": 0, "k": 0},
                    "p": {"a": 0, "k": [60, 60, 0]},
                    "a": {"a": 0, "k": [0, 0, 0]},
                    "s": {"a": 0, "k": [100, 100, 100]},
                },
                "ao": 0,
                "shapes": [
                    {
                        "ty": "gr",
                        "nm": "Dot Group",
                        "it": [
                            {
                                "ty": "el",
                                "nm": "Dot",
                                "d": 1,
                                "p": {"a": 0, "k": [0, 0]},
                                "s": {"a": 0, "k": [10, 10]},
                            },
                            {
                                "ty": "fl",
                                "nm": "Primary Fill @tok:primaryInk",
                                "c": {"a": 0, "k": [0.086, 0.090, 0.106, 1.0]},
                                "o": {"a": 0, "k": 100},
                                "r": 1,
                            },
                            {
                                "ty": "tr",
                                "p": {"a": 0, "k": [0, 0]},
                                "a": {"a": 0, "k": [0, 0]},
                                "s": {"a": 0, "k": [100, 100]},
                                "r": {"a": 0, "k": 0},
                                "o": {"a": 0, "k": 100},
                            },
                        ],
                    }
                ],
                "ip": 0,
                "op": 21,
                "st": 0,
                "bm": 0,
            },
        ],
    }


def run_self_tests(repo_root: Path) -> int:
    registry = json.loads((repo_root / "scripts" / "lottie_registry.json").read_text(encoding="utf-8"))
    base = _make_compliant_v2_micro_icon()
    base_bytes = len(json.dumps(base, separators=(",", ":")).encode("utf-8"))

    passed_tests: List[str] = []
    failed_tests: List[str] = []

    def expect_pass(case_name: str, doc: Dict[str, Any], tier: str = "micro_icon", loop_mode: str = "playOnce", static_p: float = 1.0) -> None:
        rep = LintReport()
        ok = validate_v2_document(doc, base_bytes, tier, loop_mode, static_p, registry, case_name, rep)
        if ok and not rep.errors:
            passed_tests.append(f"{case_name} -> accepted cleanly (0 errors)")
        else:
            failed_tests.append(f"{case_name}: expected PASS, got errors: {rep.errors}")

    def expect_reject(
        case_name: str,
        doc: Dict[str, Any],
        expected_substring: str,
        tier: str = "micro_icon",
        loop_mode: str = "playOnce",
        static_p: float = 1.0,
    ) -> None:
        rep = LintReport()
        ok = validate_v2_document(doc, base_bytes, tier, loop_mode, static_p, registry, case_name, rep)
        joined = " | ".join(rep.errors)
        if not ok and expected_substring in joined:
            passed_tests.append(f"{case_name} -> REJECTED as expected ({rep.errors[0]})")
        else:
            failed_tests.append(
                f"{case_name}: expected REJECT containing {expected_substring!r}, got ok={ok}, errors={rep.errors}"
            )

    # 1. Compliant synthetic v2 micro_icon passes Gates 1, 3, 4, 5, 6
    expect_pass("compliant_v2_micro_icon", copy.deepcopy(base))

    # 2. Neon purple (#FF00FF) off-brand color rejected (Gate 4)
    neon = copy.deepcopy(base)
    neon["layers"][0]["shapes"][0]["it"][1]["c"]["k"] = [1.0, 0.0, 1.0, 1.0]
    expect_reject("reject_neon_purple_FF00FF", neon, "[Gate 4]")

    # 3. Missing @tok: tag rejected (Gate 4)
    no_tok = copy.deepcopy(base)
    no_tok["layers"][0]["shapes"][0]["it"][1]["nm"] = "Accent Stroke Without Tag"
    expect_reject("reject_missing_tok_tag", no_tok, "missing required '@tok:<channel>'")

    # 4. Pure black #000000 rejected (Gate 4)
    pure_black = copy.deepcopy(base)
    pure_black["layers"][1]["shapes"][0]["it"][1]["c"]["k"] = [0.0, 0.0, 0.0, 1.0]
    expect_reject("reject_pure_black_000000", pure_black, "pure black #000000")

    # 5. Unsupported gradient fill `gf` rejected (Gate 1)
    gf_doc = copy.deepcopy(base)
    gf_doc["layers"][1]["shapes"][0]["it"].insert(1, {"ty": "gf", "nm": "Illegal Gradient"})
    expect_reject("reject_unsupported_gf_gradient", gf_doc, "forbidden shape item ty='gf'")

    # 6. Unsupported text layer `ty:5` rejected (Gate 1)
    text_doc = copy.deepcopy(base)
    text_doc["layers"].append({"ty": 5, "ind": 9, "nm": "Text Layer", "ip": 0, "op": 21, "ks": {}})
    expect_reject("reject_text_layer_ty5", text_doc, "forbidden layer ty=5")

    # 7. Infinite loop on micro_icon rejected (Gate 6)
    expect_reject("reject_infinite_loop_micro_icon", copy.deepcopy(base), "loopMode='loop' forbidden", loop_mode="loop")

    # 8. Blank staticProgress frame rejected (Gate 6)
    blank = copy.deepcopy(base)
    blank["layers"][0]["ks"]["o"] = {"a": 0, "k": 0}
    blank["layers"][1]["ks"]["o"] = {"a": 0, "k": 5}
    expect_reject("reject_blank_static_frame", blank, "blank Reduce-Motion frame")

    # 9. Butt cap `lc=1` rejected (Gate 3)
    butt_cap = copy.deepcopy(base)
    butt_cap["layers"][0]["shapes"][0]["it"][1]["lc"] = 1
    expect_reject("reject_butt_cap_lc1", butt_cap, "must be lc=2")

    # 10. Excessive layers (>5 for micro_icon) rejected (Gate 3)
    too_many = copy.deepcopy(base)
    for extra_idx in range(3, 8):
        cloned = copy.deepcopy(base["layers"][1])
        cloned["ind"] = extra_idx
        cloned["nm"] = f"Extra Dot {extra_idx}"
        too_many["layers"].append(cloned)
    expect_reject("reject_excessive_layers", too_many, "exceeds maxLayers=5")

    # 11. Non-canonical rubber-band easing rejected (Gate 5)
    bad_ease = copy.deepcopy(base)
    bad_ease["layers"][0]["ks"]["o"]["k"][0]["i"] = {"x": [0.10], "y": [1.80]}
    expect_reject("reject_rubberband_easing", bad_ease, "[Gate 5]")

    print("=== HaskellLearning Lottie Anti-Drift Linter Self-Test ===")
    for item in passed_tests:
        print(f"  [PASS] {item}")
    for err in failed_tests:
        print(f"  [FAIL] {err}")

    if failed_tests:
        print(f"\nSelf-test FAILED ({len(failed_tests)} failure(s), {len(passed_tests)} passed).")
        return 1
    print(f"\nSelf-test PASSED ({len(passed_tests)}/{len(passed_tests)} cases verified).")
    return 0


# MARK: - CLI Entry Point


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Verify Lottie engine safety, legacy-frozen immutability, design-system style budgets, and EditorialTheme SSOT token sync."
    )
    parser.add_argument(
        "--root",
        type=Path,
        default=Path(__file__).resolve().parent.parent,
        help="Repository root path",
    )
    parser.add_argument(
        "--strict",
        action="store_true",
        help="Treat warnings as errors",
    )
    parser.add_argument(
        "--self-test",
        action="store_true",
        help="Run in-memory synthetic unit tests proving compliant acceptance and drift rejection",
    )
    args = parser.parse_args()
    repo_root = args.root.resolve()

    if args.self_test:
        return run_self_tests(repo_root)

    report = run_audit(repo_root, strict=args.strict)

    print("=== HaskellLearning Anti-Drift Lottie Style & Registry Audit ===")
    for item in report.passed:
        print(f"  [PASS] {item}")
    for w in report.warnings:
        print(f"  [WARN] {w}")
    for e in report.errors:
        print(f"  [FAIL] {e}")

    if report.errors:
        print(f"\nLottie anti-drift verification FAILED with {len(report.errors)} error(s).")
        return 1

    print("\nLottie anti-drift verification PASSED with 0 errors.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
