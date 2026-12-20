#!/usr/bin/env python3
"""
Generate 7 custom Bodymovin v5.7.4 Lottie JSON animations for the
Haskell Learning iPadOS app (Editorial Monograph Warm Paper / Deep Ink).

Every generated JSON strictly follows the Bodymovin v5.7.4 specification
using standard shape layers (ty: 4), cubic-bezier easing keyframes (o/i),
groups (gr), rectangles (rc), ellipses (el), bezier paths (sh), fills (fl),
strokes (st, including dashes), and trim paths (tm).
"""

import json
import math
import os
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

SCRIPT_DIR = Path(__file__).resolve().parent
REPO_ROOT = SCRIPT_DIR.parent
OUTPUT_DIR = REPO_ROOT / "HaskellLearning" / "Resources" / "Lottie"

# ============================================================================
# Editorial Monograph — Warm Paper Palette (remapped to Deep Ink at runtime)
# ============================================================================
PINE = [0.118, 0.353, 0.314, 1.0]            # #1E5A50 Botanical Pine Primary
CHARCOAL = [0.102, 0.106, 0.118, 1.0]        # #1A1B1E Charcoal Ink
GRAPHITE = [0.306, 0.325, 0.369, 1.0]        # #4E535E Graphite Secondary
TERRACOTTA = [0.659, 0.325, 0.157, 1.0]      # #A85328 Terracotta Pitfall/Redex
SAGE = [0.149, 0.416, 0.290, 1.0]            # #266A4A Sage Verified Accent
LINEN = [0.929, 0.910, 0.867, 1.0]           # #EDE8DD Pressed Linen Surface
FOLIO = [0.988, 0.984, 0.973, 1.0]           # #FCFBF8 Cotton Folio Surface

# Subtle Editorial Tints & Hairlines (registered in LottieThemeAdapter)
PINE_TINT = [0.894, 0.937, 0.918, 1.0]       # #E4EFEA Soft Pine Wash
TERRACOTTA_TINT = [0.969, 0.918, 0.890, 1.0] # #F7EAE3 Soft Terracotta Wash
SAGE_TINT = [0.894, 0.945, 0.918, 1.0]       # #E4F1EA Soft Sage Wash
HAIRLINE = [0.847, 0.827, 0.784, 1.0]        # #D8D3C8 Editorial Hairline

# Standard Cubic-Bezier Easing Presets (ox, oy, ix, iy)
EASE_SMOOTH = (0.42, 0.0, 0.20, 1.0)
EASE_OUT = (0.16, 0.0, 0.22, 1.0)
EASE_IN_OUT = (0.45, 0.0, 0.55, 1.0)
EASE_SNAPPY = (0.25, 0.0, 0.15, 1.0)
EASE_OVERSHOOT = (0.22, 0.0, 0.18, 1.22)
EASE_LINEAR = (0.33, 0.33, 0.67, 0.67)


def _r(val: float) -> float:
    return round(float(val), 4)


# ============================================================================
# Bodymovin v5.7.4 Builders
# ============================================================================
def static_scalar(v: float) -> Dict[str, Any]:
    return {"a": 0, "k": _r(v)}


def static_vec(x: float, y: float, z: Optional[float] = None) -> Dict[str, Any]:
    if z is None:
        return {"a": 0, "k": [_r(x), _r(y)]}
    return {"a": 0, "k": [_r(x), _r(y), _r(z)]}


def static_color(rgba: List[float]) -> Dict[str, Any]:
    return {"a": 0, "k": [_r(c) for c in rgba]}


def anim_scalar(keyframes: List[Tuple[float, float, Optional[Tuple[float, float, float, float]]]]) -> Dict[str, Any]:
    """keyframes: list of (frame, value, ease_tuple_or_None). Last keyframe ignores ease."""
    ks = []
    for idx, item in enumerate(keyframes):
        t, v = item[0], item[1]
        ease = item[2] if len(item) > 2 else EASE_IN_OUT
        kf: Dict[str, Any] = {"t": _r(t), "s": [_r(v)]}
        if idx < len(keyframes) - 1:
            if ease == "hold":
                kf["h"] = 1
            else:
                ox, oy, ix, iy = ease if ease else EASE_IN_OUT
                kf["o"] = {"x": [_r(ox)], "y": [_r(oy)]}
                kf["i"] = {"x": [_r(ix)], "y": [_r(iy)]}
        ks.append(kf)
    return {"a": 1, "k": ks}


def anim_vec2(keyframes: List[Tuple[float, Tuple[float, float], Optional[Any]]]) -> Dict[str, Any]:
    ks = []
    for idx, item in enumerate(keyframes):
        t, (x, y) = item[0], item[1]
        ease = item[2] if len(item) > 2 else EASE_IN_OUT
        kf: Dict[str, Any] = {"t": _r(t), "s": [_r(x), _r(y), 0]}
        if idx < len(keyframes) - 1:
            if ease == "hold":
                kf["h"] = 1
            else:
                ox, oy, ix, iy = ease if ease else EASE_IN_OUT
                kf["o"] = {"x": [_r(ox)], "y": [_r(oy)]}
                kf["i"] = {"x": [_r(ix)], "y": [_r(iy)]}
        ks.append(kf)
    return {"a": 1, "k": ks}


def anim_color(keyframes: List[Tuple[float, List[float], Optional[Any]]]) -> Dict[str, Any]:
    ks = []
    for idx, item in enumerate(keyframes):
        t, rgba = item[0], item[1]
        ease = item[2] if len(item) > 2 else EASE_IN_OUT
        kf: Dict[str, Any] = {"t": _r(t), "s": [_r(c) for c in rgba]}
        if idx < len(keyframes) - 1:
            if ease == "hold":
                kf["h"] = 1
            else:
                ox, oy, ix, iy = ease if ease else EASE_IN_OUT
                kf["o"] = {"x": [_r(ox)], "y": [_r(oy)]}
                kf["i"] = {"x": [_r(ix)], "y": [_r(iy)]}
        ks.append(kf)
    return {"a": 1, "k": ks}


def bezier_shape(
    vertices: List[Tuple[float, float]],
    in_tangents: Optional[List[Tuple[float, float]]] = None,
    out_tangents: Optional[List[Tuple[float, float]]] = None,
    closed: bool = False,
) -> Dict[str, Any]:
    n = len(vertices)
    ins = in_tangents if in_tangents is not None else [(0.0, 0.0)] * n
    outs = out_tangents if out_tangents is not None else [(0.0, 0.0)] * n
    return {
        "c": closed,
        "v": [[_r(x), _r(y)] for x, y in vertices],
        "i": [[_r(x), _r(y)] for x, y in ins],
        "o": [[_r(x), _r(y)] for x, y in outs],
    }


def shape_path(
    name: str,
    vertices: List[Tuple[float, float]],
    in_tangents: Optional[List[Tuple[float, float]]] = None,
    out_tangents: Optional[List[Tuple[float, float]]] = None,
    closed: bool = False,
) -> Dict[str, Any]:
    return {
        "ty": "sh",
        "d": 1,
        "nm": name,
        "ks": {"a": 0, "k": bezier_shape(vertices, in_tangents, out_tangents, closed)},
    }


def shape_rect(
    name: str,
    w: float,
    h: float,
    r: float = 0.0,
    cx: float = 0.0,
    cy: float = 0.0,
) -> Dict[str, Any]:
    return {
        "ty": "rc",
        "d": 1,
        "nm": name,
        "p": static_vec(cx, cy),
        "s": static_vec(w, h),
        "r": static_scalar(r),
    }


def shape_ellipse(
    name: str,
    w: float,
    h: Optional[float] = None,
    cx: float = 0.0,
    cy: float = 0.0,
) -> Dict[str, Any]:
    return {
        "ty": "el",
        "d": 1,
        "nm": name,
        "p": static_vec(cx, cy),
        "s": static_vec(w, w if h is None else h),
    }


def shape_fill(
    color: Any,
    opacity: Any = 100.0,
    name: str = "Fill",
) -> Dict[str, Any]:
    c_prop = color if isinstance(color, dict) else static_color(color)
    o_prop = opacity if isinstance(opacity, dict) else static_scalar(opacity)
    return {
        "ty": "fl",
        "nm": name,
        "c": c_prop,
        "o": o_prop,
        "r": 1,
    }


def shape_stroke(
    color: Any,
    width: Any = 2.5,
    opacity: Any = 100.0,
    lc: int = 2,
    lj: int = 2,
    dashes: Optional[Tuple[float, float]] = None,
    dash_offset: Optional[Any] = None,
    name: str = "Stroke",
) -> Dict[str, Any]:
    c_prop = color if isinstance(color, dict) else static_color(color)
    w_prop = width if isinstance(width, dict) else static_scalar(width)
    o_prop = opacity if isinstance(opacity, dict) else static_scalar(opacity)
    st: Dict[str, Any] = {
        "ty": "st",
        "nm": name,
        "c": c_prop,
        "o": o_prop,
        "w": w_prop,
        "lc": lc,
        "lj": lj,
        "ml": 4,
    }
    if dashes is not None:
        dash_len, gap_len = dashes
        d_arr = [
            {"n": "d", "nm": "dash", "v": static_scalar(dash_len)},
            {"n": "g", "nm": "gap", "v": static_scalar(gap_len)},
        ]
        if dash_offset is not None:
            off_prop = dash_offset if isinstance(dash_offset, dict) else static_scalar(dash_offset)
            d_arr.append({"n": "o", "nm": "offset", "v": off_prop})
        st["d"] = d_arr
    return st


def shape_trim(
    start: Any = 0.0,
    end: Any = 100.0,
    offset: Any = 0.0,
    name: str = "Trim Paths",
) -> Dict[str, Any]:
    return {
        "ty": "tm",
        "nm": name,
        "s": start if isinstance(start, dict) else static_scalar(start),
        "e": end if isinstance(end, dict) else static_scalar(end),
        "o": offset if isinstance(offset, dict) else static_scalar(offset),
        "m": 1,
    }


def shape_transform(
    p: Any = (0.0, 0.0),
    a: Any = (0.0, 0.0),
    s: Any = (100.0, 100.0),
    r: Any = 0.0,
    o: Any = 100.0,
) -> Dict[str, Any]:
    return {
        "ty": "tr",
        "nm": "Transform",
        "p": p if isinstance(p, dict) else static_vec(p[0], p[1]),
        "a": a if isinstance(a, dict) else static_vec(a[0], a[1]),
        "s": s if isinstance(s, dict) else static_vec(s[0], s[1]),
        "r": r if isinstance(r, dict) else static_scalar(r),
        "o": o if isinstance(o, dict) else static_scalar(o),
    }


def shape_group(
    name: str,
    items: List[Dict[str, Any]],
    tr: Optional[Dict[str, Any]] = None,
) -> Dict[str, Any]:
    """Note: in Bodymovin, earlier items draw ON TOP of later items, so put strokes before fills."""
    full_items = list(items) + [tr if tr is not None else shape_transform()]
    return {
        "ty": "gr",
        "nm": name,
        "it": full_items,
    }


def make_transform(
    p: Any = (0.0, 0.0),
    a: Any = (0.0, 0.0),
    s: Any = (100.0, 100.0),
    r: Any = 0.0,
    o: Any = 100.0,
) -> Dict[str, Any]:
    return {
        "o": o if isinstance(o, dict) else static_scalar(o),
        "r": r if isinstance(r, dict) else static_scalar(r),
        "p": p if isinstance(p, dict) else static_vec(p[0], p[1], 0),
        "a": a if isinstance(a, dict) else static_vec(a[0], a[1], 0),
        "s": s if isinstance(s, dict) else static_vec(s[0], s[1], 100),
    }


def make_shape_layer(
    ind: int,
    name: str,
    op: int,
    shapes: List[Dict[str, Any]],
    ks: Optional[Dict[str, Any]] = None,
    ip: int = 0,
    parent: Optional[int] = None,
) -> Dict[str, Any]:
    layer: Dict[str, Any] = {
        "ddd": 0,
        "ind": ind,
        "ty": 4,
        "nm": name,
        "sr": 1,
        "ks": ks if ks is not None else make_transform(),
        "ao": 0,
        "shapes": shapes,
        "ip": ip,
        "op": op,
        "st": 0,
        "bm": 0,
    }
    if parent is not None:
        layer["parent"] = parent
    return layer


def make_animation(name: str, w: int, h: int, op: int, layers: List[Dict[str, Any]], fr: int = 60) -> Dict[str, Any]:
    """Layers should be passed front-to-back (index 0 = topmost), matching Bodymovin spec."""
    return {
        "v": "5.7.4",
        "fr": fr,
        "ip": 0,
        "op": op,
        "w": w,
        "h": h,
        "nm": name,
        "ddd": 0,
        "assets": [],
        "layers": layers,
    }


def make_circle_arc_bezier(cx: float, cy: float, r: float, start_deg: float, end_deg: float, segments: int = 4) -> Tuple[List[Tuple[float, float]], List[Tuple[float, float]], List[Tuple[float, float]]]:
    """Approximate a circular arc with cubic Beziers for clean trim-path control."""
    verts = []
    ins = []
    outs = []
    total_rad = math.radians(end_deg - start_deg)
    step = total_rad / segments
    k = (4.0 / 3.0) * math.tan(step / 4.0)

    for i in range(segments + 1):
        ang = math.radians(start_deg) + i * step
        vx = cx + r * math.cos(ang)
        vy = cy + r * math.sin(ang)
        tx = -r * math.sin(ang) * k
        ty = r * math.cos(ang) * k
        verts.append((vx, vy))
        ins.append((0.0, 0.0) if i == 0 else (-tx, -ty))
        outs.append((0.0, 0.0) if i == segments else (tx, ty))
    return verts, ins, outs


def make_smooth_arch(x1: float, y1: float, x2: float, y2: float, arch_height: float) -> Tuple[List[Tuple[float, float]], List[Tuple[float, float]], List[Tuple[float, float]]]:
    """Cubic bezier arch between (x1,y1) and (x2,y2) peaking at arch_height above min(y1,y2)."""
    dx = x2 - x1
    verts = [(x1, y1), (x2, y2)]
    outs = [(dx * 0.12, -arch_height), (0.0, 0.0)]
    ins = [(0.0, 0.0), (-dx * 0.12, -arch_height)]
    return verts, ins, outs


def make_arrow_head_path(tip_x: float, tip_y: float, angle_deg: float, size: float = 8.0) -> Dict[str, Any]:
    rad = math.radians(angle_deg)
    spread = math.radians(28)
    p1 = (tip_x - size * math.cos(rad - spread), tip_y - size * math.sin(rad - spread))
    p2 = (tip_x, tip_y)
    p3 = (tip_x - size * math.cos(rad + spread), tip_y - size * math.sin(rad + spread))
    return shape_path("ArrowHead", [p1, p2, p3], closed=False)


# ============================================================================
# 1. lambda_masthead_pulse.json (200x200, 180 frames / 3s loop)
# ============================================================================
def build_lambda_masthead_pulse() -> Dict[str, Any]:
    op = 180
    layers: List[Dict[str, Any]] = []

    # Layer 1 (Top): Apex fork pulse dot in Sage
    apex_scale = anim_vec2([
        (0, (85, 85), EASE_SMOOTH),
        (45, (125, 125), EASE_SMOOTH),
        (90, (92, 92), EASE_SMOOTH),
        (135, (118, 118), EASE_SMOOTH),
        (180, (85, 85), None),
    ])
    layers.append(make_shape_layer(
        ind=1, name="Lambda Apex Node", op=op,
        ks=make_transform(p=(96, 98), s=apex_scale),
        shapes=[
            shape_group("ApexDot", [
                shape_ellipse("Dot", 11),
                shape_stroke(FOLIO, 2.0),
                shape_fill(SAGE),
            ])
        ],
    ))

    # Layer 2: Animated Botanical Pine λ Stroke Shimmer (trim-path sweep)
    stem_verts = [(69, 54), (82, 58), (112, 114), (132, 146)]
    stem_in = [(0, 0), (-5, -1), (-6, -12), (-6, -8)]
    stem_out = [(6, -1), (8, 4), (7, 13), (0, 0)]

    leg_verts = [(96, 98), (82, 123), (66, 146)]
    leg_in = [(0, 0), (5, -8), (5, -6)]
    leg_out = [(-5, 9), (-5, 8), (0, 0)]

    shimmer_start = anim_scalar([
        (0, 0, EASE_IN_OUT),
        (55, 0, EASE_SMOOTH),
        (135, 100, EASE_IN_OUT),
        (180, 100, None),
    ])
    shimmer_end = anim_scalar([
        (0, 0, EASE_SMOOTH),
        (75, 100, EASE_IN_OUT),
        (180, 100, None),
    ])
    lambda_breathe = anim_vec2([
        (0, (100, 100), EASE_IN_OUT),
        (90, (103.5, 103.5), EASE_IN_OUT),
        (180, (100, 100), None),
    ])
    layers.append(make_shape_layer(
        ind=2, name="Lambda Pine Shimmer", op=op,
        ks=make_transform(p=(100, 100), a=(100, 100), s=lambda_breathe),
        shapes=[
            shape_group("StemHighlight", [
                shape_path("StemPath", stem_verts, stem_in, stem_out, closed=False),
                shape_trim(start=shimmer_start, end=shimmer_end),
                shape_stroke(PINE, 9.0, lc=2, lj=2),
            ]),
            shape_group("LegHighlight", [
                shape_path("LegPath", leg_verts, leg_in, leg_out, closed=False),
                shape_trim(start=shimmer_start, end=shimmer_end),
                shape_stroke(PINE, 8.5, lc=2, lj=2),
            ]),
        ],
    ))

    # Layer 3: Crisp Persistent Charcoal Ink λ Glyph Base
    layers.append(make_shape_layer(
        ind=3, name="Lambda Base Glyph", op=op,
        ks=make_transform(p=(100, 100), a=(100, 100), s=lambda_breathe),
        shapes=[
            shape_group("StemBase", [
                shape_path("StemPath", stem_verts, stem_in, stem_out, closed=False),
                shape_stroke(CHARCOAL, 8.5, opacity=92, lc=2, lj=2),
            ]),
            shape_group("LegBase", [
                shape_path("LegPath", leg_verts, leg_in, leg_out, closed=False),
                shape_stroke(CHARCOAL, 8.0, opacity=92, lc=2, lj=2),
            ]),
        ],
    ))

    # Layer 4: Outer Rotating Pine Orbital Ring + Orbiting Beacon Dot
    outer_rot = anim_scalar([(0, 0, EASE_LINEAR), (180, 360, None)])
    layers.append(make_shape_layer(
        ind=4, name="Outer Pine Orbit", op=op,
        ks=make_transform(p=(100, 100), r=outer_rot),
        shapes=[
            shape_group("OrbitBeacon", [
                shape_ellipse("Beacon", 7.5, cx=0, cy=-82),
                shape_fill(PINE),
            ]),
            shape_group("OrbitBeaconOpposite", [
                shape_ellipse("Beacon2", 5.0, cx=0, cy=82),
                shape_fill(TERRACOTTA, opacity=80),
            ]),
            shape_group("OuterArcA", [
                shape_ellipse("Ring", 164),
                shape_trim(start=5, end=42, offset=0),
                shape_stroke(PINE, 2.2, opacity=75, lc=2),
            ]),
            shape_group("OuterArcB", [
                shape_ellipse("Ring2", 164),
                shape_trim(start=55, end=88, offset=0),
                shape_stroke(PINE, 1.8, opacity=45, lc=2),
            ]),
        ],
    ))

    # Layer 5: Inner Counter-Rotating Graphite Precision Ring
    inner_rot = anim_scalar([(0, 0, EASE_LINEAR), (180, -360, None)])
    layers.append(make_shape_layer(
        ind=5, name="Inner Graphite Orbit", op=op,
        ks=make_transform(p=(100, 100), r=inner_rot),
        shapes=[
            shape_group("InnerDashedRing", [
                shape_ellipse("InnerRing", 136),
                shape_stroke(GRAPHITE, 1.25, opacity=38, dashes=(5, 7)),
            ]),
        ],
    ))

    # Layer 6 (Bottom): Editorial Medallion Backdrop
    layers.append(make_shape_layer(
        ind=6, name="Medallion Surface", op=op,
        ks=make_transform(p=(100, 100)),
        shapes=[
            shape_group("InnerWash", [
                shape_ellipse("WashDisc", 122),
                shape_fill(PINE_TINT, opacity=42),
            ]),
            shape_group("Medallion", [
                shape_ellipse("Disc", 184),
                shape_stroke(HAIRLINE, 1.5),
                shape_fill(FOLIO),
            ]),
        ],
    ))

    return make_animation("lambda_masthead_pulse", 200, 200, op, layers)


# ============================================================================
# 2. fold_reduction_flow.json (640x360, 240 frames / 4s loop)
# ============================================================================
def build_fold_reduction_flow() -> Dict[str, Any]:
    op = 240
    layers: List[Dict[str, Any]] = []
    ind = 1

    xs = [110.0, 215.0, 320.0, 425.0]
    z_x = 535.0
    top_y = 112.0
    bot_y = 258.0

    # --- TOP TRACK (foldr): Right-associated nested Terracotta arches ---
    # Arches appear sequentially right-to-left: (425->535), (320->535), (215->535), (110->535)
    arch_specs = [
        (425.0, z_x, 30.0, 16, 48),
        (320.0, z_x, 52.0, 48, 84),
        (215.0, z_x, 72.0, 84, 120),
        (110.0, z_x, 90.0, 120, 158),
    ]
    for i, (x1, x2, h, t_start, t_end) in enumerate(arch_specs):
        v, ins, outs = make_smooth_arch(x1, top_y - 20, x2, top_y - 20, h)
        trim_e = anim_scalar([
            (0, 0, "hold"),
            (t_start, 0, EASE_SMOOTH),
            (t_end, 100, EASE_IN_OUT),
            (205, 100, EASE_SMOOTH),
            (232, 0, None),
        ])
        layers.append(make_shape_layer(
            ind=ind, name=f"Foldr Thunk Arch {i+1}", op=op,
            shapes=[
                shape_group(f"Arch{i+1}", [
                    shape_path(f"ArchPath{i+1}", v, ins, outs, closed=False),
                    shape_trim(start=0, end=trim_e),
                    shape_stroke(TERRACOTTA, 2.4, opacity=88 - i * 8, lc=2),
                ]),
            ],
        ))
        ind += 1

    # Deferred thunk warning badge pulsing at top right (foldr stack depth)
    stack_dot_scale = anim_vec2([
        (0, (70, 70), "hold"),
        (120, (70, 70), EASE_OVERSHOOT),
        (158, (118, 118), EASE_SMOOTH),
        (205, (100, 100), EASE_SMOOTH),
        (232, (70, 70), None),
    ])
    layers.append(make_shape_layer(
        ind=ind, name="Foldr Thunk Stack Indicator", op=op,
        ks=make_transform(p=(z_x, top_y), s=stack_dot_scale),
        shapes=[
            shape_group("FoldrCoreDot", [
                shape_ellipse("Core", 10),
                shape_fill(TERRACOTTA),
            ]),
            shape_group("FoldrBase", [
                shape_rect("BasePill", 64, 38, r=19),
                shape_stroke(TERRACOTTA, 2.5, dashes=(5, 4)),
                shape_fill(TERRACOTTA_TINT),
            ]),
        ],
    ))
    ind += 1

    # Top track 4 data nodes
    for i, nx in enumerate(xs):
        layers.append(make_shape_layer(
            ind=ind, name=f"Foldr Node {i+1}", op=op,
            ks=make_transform(p=(nx, top_y)),
            shapes=[
                shape_group(f"TopNodeDot{i+1}", [
                    shape_ellipse("Dot", 8),
                    shape_fill(GRAPHITE),
                ]),
                shape_group(f"TopNode{i+1}", [
                    shape_rect("Card", 44, 38, r=10),
                    shape_stroke(CHARCOAL, 2.0),
                    shape_fill(FOLIO),
                ]),
            ],
        ))
        ind += 1

    # --- BOTTOM TRACK (foldl'): Strict sliding accumulator -> Sage result pill ---
    # Celebratory Sage Halo at result pill (x = z_x, bot_y)
    halo_scale = anim_vec2([
        (0, (75, 75), "hold"),
        (155, (75, 75), EASE_OUT),
        (195, (132, 132), EASE_SMOOTH),
        (240, (132, 132), None),
    ])
    halo_op = anim_scalar([
        (0, 0, "hold"),
        (155, 0, "hold"),
        (158, 72, EASE_OUT),
        (200, 0, None),
    ])
    layers.append(make_shape_layer(
        ind=ind, name="Foldl Verified Halo", op=op,
        ks=make_transform(p=(z_x, bot_y), s=halo_scale, o=halo_op),
        shapes=[
            shape_group("Halo", [
                shape_rect("HaloRect", 74, 46, r=23),
                shape_stroke(SAGE, 2.5),
            ]),
        ],
    ))
    ind += 1

    # Sage Verified Result Pill (morphs in when accumulator arrives at frame 155)
    res_op = anim_scalar([
        (0, 0, "hold"),
        (150, 0, EASE_SMOOTH),
        (165, 100, EASE_IN_OUT),
        (218, 100, EASE_SMOOTH),
        (235, 0, None),
    ])
    res_check_trim = anim_scalar([
        (0, 0, "hold"),
        (162, 0, EASE_OUT),
        (184, 100, EASE_IN_OUT),
        (218, 100, EASE_SMOOTH),
        (235, 0, None),
    ])
    layers.append(make_shape_layer(
        ind=ind, name="Foldl Sage Result Pill", op=op,
        ks=make_transform(p=(z_x, bot_y), o=res_op),
        shapes=[
            shape_group("ResultCheck", [
                shape_path("Check", [(-10, 1), (-3, 8), (11, -7)], closed=False),
                shape_trim(start=0, end=res_check_trim),
                shape_stroke(SAGE, 3.2, lc=2, lj=2),
            ]),
            shape_group("ResultPill", [
                shape_rect("Pill", 72, 42, r=21),
                shape_stroke(SAGE, 2.8),
                shape_fill(SAGE_TINT),
            ]),
        ],
    ))
    ind += 1

    # Sliding strict Botanical Pine accumulator capsule
    acc_pos = anim_vec2([
        (0, (xs[0], bot_y), EASE_SMOOTH),
        (24, (xs[0], bot_y), EASE_SNAPPY),
        (52, (xs[1], bot_y), EASE_SMOOTH),
        (64, (xs[1], bot_y), EASE_SNAPPY),
        (92, (xs[2], bot_y), EASE_SMOOTH),
        (104, (xs[2], bot_y), EASE_SNAPPY),
        (132, (xs[3], bot_y), EASE_SMOOTH),
        (140, (xs[3], bot_y), EASE_SNAPPY),
        (160, (z_x, bot_y), EASE_SMOOTH),
        (220, (z_x, bot_y), EASE_SMOOTH),
        (240, (xs[0], bot_y), None),
    ])
    acc_op = anim_scalar([
        (0, 100, "hold"),
        (152, 100, EASE_SMOOTH),
        (164, 0, "hold"),
        (226, 0, EASE_SMOOTH),
        (238, 100, None),
    ])
    acc_scale = anim_vec2([
        (0, (100, 100), EASE_SMOOTH),
        (52, (108, 104), EASE_SMOOTH),
        (92, (112, 106), EASE_SMOOTH),
        (132, (116, 108), EASE_SMOOTH),
        (160, (100, 100), None),
    ])
    layers.append(make_shape_layer(
        ind=ind, name="Foldl Strict Accumulator", op=op,
        ks=make_transform(p=acc_pos, s=acc_scale, o=acc_op),
        shapes=[
            shape_group("AccCore", [
                shape_ellipse("CoreDot", 12),
                shape_fill(FOLIO),
            ]),
            shape_group("AccCapsule", [
                shape_rect("Capsule", 58, 42, r=21),
                shape_stroke(PINE, 2.5),
                shape_fill(PINE),
            ]),
        ],
    ))
    ind += 1

    # Bottom track trim-path strict arrows between nodes
    arrow_stops = [
        (xs[0] + 24, xs[1] - 24, 24, 52),
        (xs[1] + 24, xs[2] - 24, 64, 92),
        (xs[2] + 24, xs[3] - 24, 104, 132),
        (xs[3] + 24, z_x - 38, 140, 160),
    ]
    for i, (ax1, ax2, t1, t2) in enumerate(arrow_stops):
        arrow_trim = anim_scalar([
            (0, 0, "hold"),
            (t1, 0, EASE_SNAPPY),
            (t2, 100, EASE_IN_OUT),
            (215, 100, EASE_SMOOTH),
            (235, 0, None),
        ])
        layers.append(make_shape_layer(
            ind=ind, name=f"Foldl Arrow {i+1}", op=op,
            shapes=[
                shape_group(f"ArrowLine{i+1}", [
                    shape_path(f"Line{i+1}", [(ax1, bot_y), (ax2, bot_y)]),
                    shape_trim(start=0, end=arrow_trim),
                    shape_stroke(PINE, 2.8, lc=2),
                ]),
                shape_group(f"ArrowTip{i+1}", [
                    make_arrow_head_path(ax2, bot_y, 0.0, size=7.5),
                    shape_trim(start=0, end=arrow_trim),
                    shape_stroke(PINE, 2.4, lc=2, lj=2),
                ]),
            ],
        ))
        ind += 1

    # Bottom track 4 data nodes (dim cleanly once strictly consumed)
    consume_frames = [20, 56, 96, 136]
    for i, nx in enumerate(xs):
        cf = consume_frames[i]
        node_op = anim_scalar([
            (0, 100, "hold"),
            (cf, 100, EASE_SMOOTH),
            (cf + 16, 36, EASE_IN_OUT),
            (218, 36, EASE_SMOOTH),
            (235, 100, None),
        ])
        layers.append(make_shape_layer(
            ind=ind, name=f"Foldl Node {i+1}", op=op,
            ks=make_transform(p=(nx, bot_y), o=node_op),
            shapes=[
                shape_group(f"BotNodeDot{i+1}", [
                    shape_ellipse("Dot", 8),
                    shape_fill(PINE),
                ]),
                shape_group(f"BotNode{i+1}", [
                    shape_rect("Card", 44, 38, r=10),
                    shape_stroke(PINE, 2.0),
                    shape_fill(PINE_TINT),
                ]),
            ],
        ))
        ind += 1

    # Bottom track base placeholder pill at z_x
    layers.append(make_shape_layer(
        ind=ind, name="Foldl Result Slot", op=op,
        ks=make_transform(p=(z_x, bot_y)),
        shapes=[
            shape_group("ResultSlot", [
                shape_rect("Slot", 72, 42, r=21),
                shape_stroke(HAIRLINE, 1.8, dashes=(4, 4)),
                shape_fill(LINEN, opacity=55),
            ]),
        ],
    ))
    ind += 1

    # Editorial Background Frame & Lane Dividers
    layers.append(make_shape_layer(
        ind=ind, name="Editorial Plate Backdrop", op=op,
        shapes=[
            shape_group("TopTrackRail", [
                shape_path("TopRail", [(110, top_y), (z_x, top_y)]),
                shape_stroke(HAIRLINE, 1.5),
            ]),
            shape_group("BotTrackRail", [
                shape_path("BotRail", [(110, bot_y), (z_x, bot_y)]),
                shape_stroke(HAIRLINE, 1.5),
            ]),
            shape_group("CenterRule", [
                shape_path("Divider", [(44, 184), (596, 184)]),
                shape_stroke(HAIRLINE, 1.4, dashes=(6, 5)),
            ]),
            shape_group("TopLaneTag", [
                shape_rect("Tag1", 10, 34, r=5, cx=56, cy=top_y),
                shape_fill(TERRACOTTA, opacity=82),
            ]),
            shape_group("BotLaneTag", [
                shape_rect("Tag2", 10, 34, r=5, cx=56, cy=bot_y),
                shape_fill(PINE, opacity=88),
            ]),
            shape_group("CanvasPlate", [
                shape_rect("Plate", 616, 336, r=18, cx=320, cy=180),
                shape_stroke(HAIRLINE, 1.5),
                shape_fill(FOLIO),
            ]),
        ],
    ))

    return make_animation("fold_reduction_flow", 640, 360, op, layers)


# ============================================================================
# 3. functor_applicative_monad.json (640x360, 300 frames / 5s loop)
# ============================================================================
def build_functor_applicative_monad() -> Dict[str, Any]:
    op = 300
    layers: List[Dict[str, Any]] = []
    ind = 1

    c1, c2, c3 = 118.0, 320.0, 522.0
    cy = 186.0

    # --- STAGE INDICATOR BAR (bottom progress) ---
    indicator_x = anim_vec2([
        (0, (c1, 318), EASE_SMOOTH),
        (85, (c1, 318), EASE_SNAPPY),
        (108, (c2, 318), EASE_SMOOTH),
        (185, (c2, 318), EASE_SNAPPY),
        (208, (c3, 318), EASE_SMOOTH),
        (285, (c3, 318), EASE_SMOOTH),
        (300, (c1, 318), None),
    ])
    layers.append(make_shape_layer(
        ind=ind, name="Stage Active Pill", op=op,
        ks=make_transform(p=indicator_x),
        shapes=[
            shape_group("StagePill", [
                shape_rect("Pill", 72, 6, r=3),
                shape_fill(PINE),
            ]),
        ],
    ))
    ind += 1

    # --- STAGE 1: FUNCTOR (fmap) — frames 0..95 ---
    # Function dot descending into Just frame along curved arc
    fmap_dot_pos = anim_vec2([
        (0, (c1 - 44, 78), EASE_SMOOTH),
        (18, (c1 - 24, 90), EASE_SNAPPY),
        (52, (c1, cy), EASE_SMOOTH),
        (78, (c1, cy), EASE_SMOOTH),
        (98, (c1 + 42, 92), None),
    ])
    fmap_dot_op = anim_scalar([
        (0, 0, EASE_SMOOTH),
        (14, 100, "hold"),
        (50, 100, EASE_SMOOTH),
        (68, 0, None),
    ])
    layers.append(make_shape_layer(
        ind=ind, name="Stage1 Fmap Function Dot", op=op,
        ks=make_transform(p=fmap_dot_pos, o=fmap_dot_op),
        shapes=[
            shape_group("FuncDot", [
                shape_ellipse("Dot", 18),
                shape_stroke(FOLIO, 2.0),
                shape_fill(TERRACOTTA),
            ]),
        ],
    ))
    ind += 1

    # Curved lift rail for fmap
    fmap_rail_trim = anim_scalar([
        (0, 0, EASE_SMOOTH),
        (46, 100, "hold"),
        (72, 100, EASE_SMOOTH),
        (94, 0, None),
    ])
    layers.append(make_shape_layer(
        ind=ind, name="Stage1 Fmap Arc", op=op,
        shapes=[
            shape_group("FmapArc", [
                shape_path(
                    "Arc",
                    [(c1 - 44, 78), (c1, cy - 22)],
                    in_tangents=[(0, 0), (-36, -34)],
                    out_tangents=[(28, -4), (0, 0)],
                ),
                shape_trim(start=0, end=fmap_rail_trim),
                shape_stroke(TERRACOTTA, 2.2, dashes=(5, 4), lc=2),
            ]),
        ],
    ))
    ind += 1

    # Stage 1 Value Dot inside Just frame (morphs color Charcoal -> Pine on arrival)
    s1_val_color = anim_color([
        (0, CHARCOAL, "hold"),
        (48, CHARCOAL, EASE_SMOOTH),
        (62, PINE, "hold"),
        (265, PINE, EASE_SMOOTH),
        (292, CHARCOAL, None),
    ])
    s1_val_scale = anim_vec2([
        (0, (100, 100), "hold"),
        (48, (100, 100), EASE_OVERSHOOT),
        (62, (132, 132), EASE_SMOOTH),
        (80, (108, 108), None),
    ])
    layers.append(make_shape_layer(
        ind=ind, name="Stage1 Functor Box", op=op,
        ks=make_transform(p=(c1, cy)),
        shapes=[
            shape_group("InnerVal", [
                shape_ellipse("ValDot", 24),
                shape_fill(s1_val_color),
            ], tr=shape_transform(s=s1_val_scale)),
            shape_group("JustFrame", [
                shape_rect("Frame", 92, 92, r=20),
                shape_stroke(PINE, 2.8),
                shape_fill(PINE_TINT, opacity=65),
            ]),
        ],
    ))
    ind += 1

    # --- STAGE 2: APPLICATIVE (<*>) — frames 95..195 ---
    # Two contextual frames converging along curved bezier rails
    app_rail_trim = anim_scalar([
        (0, 0, "hold"),
        (95, 0, EASE_SMOOTH),
        (145, 100, "hold"),
        (260, 100, EASE_SMOOTH),
        (292, 0, None),
    ])
    layers.append(make_shape_layer(
        ind=ind, name="Stage2 Applicative Rails", op=op,
        shapes=[
            shape_group("UpperRail", [
                shape_path("Up", [(c2 - 58, cy - 62), (c2, cy)],
                           in_tangents=[(0, 0), (-32, -26)], out_tangents=[(26, 0), (0, 0)]),
                shape_trim(start=0, end=app_rail_trim),
                shape_stroke(TERRACOTTA, 2.2, lc=2),
            ]),
            shape_group("LowerRail", [
                shape_path("Low", [(c2 - 58, cy + 62), (c2, cy)],
                           in_tangents=[(0, 0), (-32, 26)], out_tangents=[(26, 0), (0, 0)]),
                shape_trim(start=0, end=app_rail_trim),
                shape_stroke(PINE, 2.2, lc=2),
            ]),
        ],
    ))
    ind += 1

    # Top Applicative Box (function diamond in context) sliding into center
    app_top_pos = anim_vec2([
        (0, (c2 - 58, cy - 62), "hold"),
        (102, (c2 - 58, cy - 62), EASE_SMOOTH),
        (152, (c2, cy), "hold"),
        (265, (c2, cy), EASE_SMOOTH),
        (295, (c2 - 58, cy - 62), None),
    ])
    app_top_op = anim_scalar([
        (0, 88, "hold"),
        (146, 88, EASE_SMOOTH),
        (160, 0, "hold"),
        (275, 0, EASE_SMOOTH),
        (295, 88, None),
    ])
    layers.append(make_shape_layer(
        ind=ind, name="Stage2 Top Context", op=op,
        ks=make_transform(p=app_top_pos, o=app_top_op),
        shapes=[
            shape_group("FuncDiamond", [
                shape_rect("Diamond", 16, 16, r=3),
                shape_fill(TERRACOTTA),
            ], tr=shape_transform(r=45)),
            shape_group("TopBox", [
                shape_rect("Box", 54, 54, r=14),
                shape_stroke(TERRACOTTA, 2.4),
                shape_fill(TERRACOTTA_TINT, opacity=80),
            ]),
        ],
    ))
    ind += 1

    # Bottom Applicative Box (value dot in context) sliding into center
    app_bot_pos = anim_vec2([
        (0, (c2 - 58, cy + 62), "hold"),
        (102, (c2 - 58, cy + 62), EASE_SMOOTH),
        (152, (c2, cy), "hold"),
        (265, (c2, cy), EASE_SMOOTH),
        (295, (c2 - 58, cy + 62), None),
    ])
    layers.append(make_shape_layer(
        ind=ind, name="Stage2 Bottom Context", op=op,
        ks=make_transform(p=app_bot_pos, o=app_top_op),
        shapes=[
            shape_group("ValCircle", [
                shape_ellipse("Circ", 18),
                shape_fill(PINE),
            ]),
            shape_group("BotBox", [
                shape_rect("Box", 54, 54, r=14),
                shape_stroke(PINE, 2.4),
                shape_fill(PINE_TINT, opacity=80),
            ]),
        ],
    ))
    ind += 1

    # Merged Applicative Frame appearing at center (c2, cy)
    merged_scale = anim_vec2([
        (0, (68, 68), "hold"),
        (146, (68, 68), EASE_OVERSHOOT),
        (170, (105, 105), EASE_SMOOTH),
        (188, (100, 100), "hold"),
        (268, (100, 100), EASE_SMOOTH),
        (292, (68, 68), None),
    ])
    merged_op = anim_scalar([
        (0, 0, "hold"),
        (146, 0, EASE_SMOOTH),
        (160, 100, "hold"),
        (268, 100, EASE_SMOOTH),
        (290, 0, None),
    ])
    layers.append(make_shape_layer(
        ind=ind, name="Stage2 Merged Frame", op=op,
        ks=make_transform(p=(c2, cy), s=merged_scale, o=merged_op),
        shapes=[
            shape_group("MergedCore", [
                shape_ellipse("Core", 24),
                shape_stroke(TERRACOTTA, 3.0),
                shape_fill(PINE),
            ]),
            shape_group("MergedBox", [
                shape_rect("Frame", 96, 96, r=22),
                shape_stroke(PINE, 3.0),
                shape_fill(PINE_TINT, opacity=82),
            ]),
        ],
    ))
    ind += 1

    # --- STAGE 3: MONAD (>>= / join) — frames 195..300 ---
    # Outer redundant nested shell that contracts & flattens into the single Sage container!
    outer_shell_scale = anim_vec2([
        (0, (100, 100), "hold"),
        (205, (100, 100), EASE_SMOOTH),
        (246, (74, 74), "hold"),
        (285, (74, 74), EASE_SMOOTH),
        (300, (100, 100), None),
    ])
    outer_shell_op = anim_scalar([
        (0, 92, "hold"),
        (210, 92, EASE_SMOOTH),
        (246, 0, "hold"),
        (284, 0, EASE_SMOOTH),
        (299, 92, None),
    ])
    layers.append(make_shape_layer(
        ind=ind, name="Stage3 Outer Nested Shell", op=op,
        ks=make_transform(p=(c3, cy), s=outer_shell_scale, o=outer_shell_op),
        shapes=[
            shape_group("OuterNested", [
                shape_rect("OuterBox", 128, 128, r=28),
                shape_stroke(TERRACOTTA, 2.5, dashes=(6, 5)),
                shape_fill(TERRACOTTA_TINT, opacity=35),
            ]),
        ],
    ))
    ind += 1

    # Inner Sage Flattened Container (cleanly locks into verified Sage state)
    s3_stroke_color = anim_color([
        (0, PINE, "hold"),
        (218, PINE, EASE_SMOOTH),
        (248, SAGE, "hold"),
        (284, SAGE, EASE_SMOOTH),
        (299, PINE, None),
    ])
    s3_fill_color = anim_color([
        (0, PINE_TINT, "hold"),
        (218, PINE_TINT, EASE_SMOOTH),
        (248, SAGE_TINT, "hold"),
        (284, SAGE_TINT, EASE_SMOOTH),
        (299, PINE_TINT, None),
    ])
    s3_scale = anim_vec2([
        (0, (86, 86), "hold"),
        (218, (86, 86), EASE_OVERSHOOT),
        (250, (104, 104), EASE_SMOOTH),
        (268, (100, 100), "hold"),
        (286, (100, 100), EASE_SMOOTH),
        (300, (86, 86), None),
    ])
    layers.append(make_shape_layer(
        ind=ind, name="Stage3 Flattened Sage Container", op=op,
        ks=make_transform(p=(c3, cy), s=s3_scale),
        shapes=[
            shape_group("SageCore", [
                shape_ellipse("Core", 26),
                shape_fill(s3_stroke_color),
            ]),
            shape_group("FlattenedBox", [
                shape_rect("Box", 96, 96, r=22),
                shape_stroke(s3_stroke_color, 3.0),
                shape_fill(s3_fill_color, opacity=85),
            ]),
        ],
    ))
    ind += 1

    # Stage 3 Verified Halo Ripple
    s3_halo_scale = anim_vec2([
        (0, (80, 80), "hold"),
        (242, (80, 80), EASE_OUT),
        (278, (132, 132), None),
    ])
    s3_halo_op = anim_scalar([
        (0, 0, "hold"),
        (242, 0, "hold"),
        (245, 70, EASE_OUT),
        (280, 0, None),
    ])
    layers.append(make_shape_layer(
        ind=ind, name="Stage3 Verified Ripple", op=op,
        ks=make_transform(p=(c3, cy), s=s3_halo_scale, o=s3_halo_op),
        shapes=[
            shape_group("Halo", [
                shape_rect("Ring", 98, 98, r=24),
                shape_stroke(SAGE, 2.2),
            ]),
        ],
    ))
    ind += 1

    # Connecting Stage Flow Arrows (Stage 1 -> Stage 2 -> Stage 3)
    layers.append(make_shape_layer(
        ind=ind, name="Editorial Stage Connectors", op=op,
        shapes=[
            shape_group("Conn1", [
                shape_path("Arrow1", [(184, cy), (222, cy)]),
                shape_stroke(HAIRLINE, 2.0, lc=2),
            ]),
            shape_group("Conn1Tip", [
                make_arrow_head_path(222, cy, 0.0, size=6.5),
                shape_stroke(HAIRLINE, 2.0, lc=2, lj=2),
            ]),
            shape_group("Conn2", [
                shape_path("Arrow2", [(388, cy), (426, cy)]),
                shape_stroke(HAIRLINE, 2.0, lc=2),
            ]),
            shape_group("Conn2Tip", [
                make_arrow_head_path(426, cy, 0.0, size=6.5),
                shape_stroke(HAIRLINE, 2.0, lc=2, lj=2),
            ]),
            shape_group("StageTrackBg", [
                shape_rect("Track", 480, 6, r=3, cx=320, cy=318),
                shape_fill(LINEN),
            ]),
            shape_group("Backdrop", [
                shape_rect("Plate", 616, 336, r=18, cx=320, cy=180),
                shape_stroke(HAIRLINE, 1.5),
                shape_fill(FOLIO),
            ]),
        ],
    ))

    return make_animation("functor_applicative_monad", 640, 360, op, layers)


# ============================================================================
# 4. lazy_thunk_sharing.json (640x360, 240 frames / 4s loop)
# ============================================================================
def build_lazy_thunk_sharing() -> Dict[str, Any]:
    op = 240
    layers: List[Dict[str, Any]] = []
    ind = 1

    root_p = (320.0, 74.0)
    shared_p = (320.0, 248.0)

    left_edge_v = [(296, 86), (190, 152), (254, 232)]
    left_edge_i = [(0, 0), (14, -44), (-38, -28)]
    left_edge_o = [(-44, 14), (-14, 44), (0, 0)]

    right_edge_v = [(344, 86), (450, 152), (386, 232)]
    right_edge_i = [(0, 0), (-14, -44), (38, -28)]
    right_edge_o = [(44, 14), (14, 44), (0, 0)]

    # Layer 1: Root '*' Multiplication Operator Node (pulses Sage when both refs return)
    root_stroke = anim_color([
        (0, CHARCOAL, "hold"),
        (160, CHARCOAL, EASE_SMOOTH),
        (178, SAGE, "hold"),
        (216, SAGE, EASE_SMOOTH),
        (236, CHARCOAL, None),
    ])
    root_scale = anim_vec2([
        (0, (100, 100), "hold"),
        (164, (100, 100), EASE_OVERSHOOT),
        (182, (112, 112), EASE_SMOOTH),
        (206, (100, 100), None),
    ])
    layers.append(make_shape_layer(
        ind=ind, name="Root Multiply Node", op=op,
        ks=make_transform(p=root_p, s=root_scale),
        shapes=[
            # Crisp geometric '*' star glyph (3 intersecting lines)
            shape_group("StarA", [
                shape_path("L1", [(0, -10), (0, 10)]),
                shape_stroke(root_stroke, 2.8, lc=2),
            ]),
            shape_group("StarB", [
                shape_path("L2", [(-8.6, -5), (8.6, 5)]),
                shape_stroke(root_stroke, 2.8, lc=2),
            ]),
            shape_group("StarC", [
                shape_path("L3", [(-8.6, 5), (8.6, -5)]),
                shape_stroke(root_stroke, 2.8, lc=2),
            ]),
            shape_group("RootCircle", [
                shape_ellipse("Ring", 58),
                shape_stroke(root_stroke, 2.8),
                shape_fill(FOLIO),
            ]),
        ],
    ))
    ind += 1

    # Layer 2: Evaluation Demand Pulse traveling DOWN left pointer edge (frames 22..72)
    demand_s = anim_scalar([
        (0, 0, "hold"),
        (22, 0, EASE_SMOOTH),
        (56, 70, EASE_SMOOTH),
        (76, 100, None),
    ])
    demand_e = anim_scalar([
        (0, 0, "hold"),
        (22, 0, EASE_SMOOTH),
        (46, 85, EASE_SMOOTH),
        (70, 100, None),
    ])
    layers.append(make_shape_layer(
        ind=ind, name="Demand Pulse Down Left", op=op,
        shapes=[
            shape_group("DemandSignal", [
                shape_path("LeftPath", left_edge_v, left_edge_i, left_edge_o),
                shape_trim(start=demand_s, end=demand_e),
                shape_stroke(TERRACOTTA, 4.2, lc=2),
            ]),
        ],
    ))
    ind += 1

    # Layer 3: Dual Shared Return Pulses illuminating BOTH pointers simultaneously! (frames 124..216)
    shared_ret_trim = anim_scalar([
        (0, 100, "hold"),
        (124, 100, EASE_SMOOTH),
        (168, 0, "hold"),
        (214, 0, EASE_SMOOTH),
        (234, 100, None),
    ])
    shared_ret_op = anim_scalar([
        (0, 0, "hold"),
        (122, 0, "hold"),
        (126, 100, "hold"),
        (212, 100, EASE_SMOOTH),
        (232, 0, None),
    ])
    layers.append(make_shape_layer(
        ind=ind, name="Shared Return Highlights", op=op,
        ks=make_transform(o=shared_ret_op),
        shapes=[
            shape_group("LeftShared", [
                shape_path("LeftPath", left_edge_v, left_edge_i, left_edge_o),
                shape_trim(start=shared_ret_trim, end=100),
                shape_stroke(SAGE, 3.6, lc=2),
            ]),
            shape_group("RightShared", [
                shape_path("RightPath", right_edge_v, right_edge_i, right_edge_o),
                shape_trim(start=shared_ret_trim, end=100),
                shape_stroke(SAGE, 3.6, lc=2),
            ]),
        ],
    ))
    ind += 1

    # Layer 4: Shared Node — Evaluated Solid Botanical Pine Value (WHNF = 5)
    whnf_op = anim_scalar([
        (0, 0, "hold"),
        (92, 0, EASE_SMOOTH),
        (114, 100, "hold"),
        (212, 100, EASE_SMOOTH),
        (234, 0, None),
    ])
    whnf_scale = anim_vec2([
        (0, (84, 84), "hold"),
        (92, (84, 84), EASE_OVERSHOOT),
        (116, (106, 106), EASE_SMOOTH),
        (134, (100, 100), None),
    ])
    layers.append(make_shape_layer(
        ind=ind, name="Evaluated WHNF Node", op=op,
        ks=make_transform(p=shared_p, s=whnf_scale, o=whnf_op),
        shapes=[
            shape_group("WhnfValueCore", [
                shape_ellipse("ValDot", 22),
                shape_stroke(FOLIO, 2.5),
                shape_fill(SAGE),
            ]),
            shape_group("WhnfPill", [
                shape_rect("Pill", 124, 62, r=31),
                shape_stroke(PINE, 3.2),
                shape_fill(PINE_TINT),
            ]),
        ],
    ))
    ind += 1

    # Layer 5: Shared Node — Terracotta Dashed Thunk (2 + 3) collapsing inward on evaluation!
    thunk_op = anim_scalar([
        (0, 100, "hold"),
        (88, 100, EASE_SMOOTH),
        (108, 0, "hold"),
        (218, 0, EASE_SMOOTH),
        (236, 100, None),
    ])
    op1_pos = anim_vec2([
        (0, (-28, 0), "hold"),
        (72, (-28, 0), EASE_SNAPPY),
        (98, (0, 0), "hold"),
        (220, (0, 0), EASE_SMOOTH),
        (236, (-28, 0), None),
    ])
    op2_pos = anim_vec2([
        (0, (28, 0), "hold"),
        (72, (28, 0), EASE_SNAPPY),
        (98, (0, 0), "hold"),
        (220, (0, 0), EASE_SMOOTH),
        (236, (28, 0), None),
    ])
    dash_scroll = anim_scalar([(0, 0, EASE_LINEAR), (240, 48, None)])
    layers.append(make_shape_layer(
        ind=ind, name="Terracotta Dashed Thunk", op=op,
        ks=make_transform(p=shared_p, o=thunk_op),
        shapes=[
            shape_group("OperandLeft", [
                shape_ellipse("Op1", 16),
                shape_fill(TERRACOTTA),
            ], tr=shape_transform(p=op1_pos)),
            shape_group("OperandRight", [
                shape_ellipse("Op2", 16),
                shape_fill(TERRACOTTA),
            ], tr=shape_transform(p=op2_pos)),
            shape_group("PlusHoriz", [
                shape_path("H", [(-6, 0), (6, 0)]),
                shape_stroke(CHARCOAL, 2.2, lc=2),
            ]),
            shape_group("PlusVert", [
                shape_path("V", [(0, -6), (0, 6)]),
                shape_stroke(CHARCOAL, 2.2, lc=2),
            ]),
            shape_group("DashedThunkShell", [
                shape_rect("Shell", 136, 68, r=34),
                shape_stroke(TERRACOTTA, 2.8, dashes=(7, 5), dash_offset=dash_scroll),
                shape_fill(TERRACOTTA_TINT),
            ]),
        ],
    ))
    ind += 1

    # Layer 6: Evaluation Ripple Burst at Shared Node (frames 82..126)
    rip_scale = anim_vec2([
        (0, (70, 70), "hold"),
        (82, (70, 70), EASE_OUT),
        (126, (148, 148), None),
    ])
    rip_op = anim_scalar([
        (0, 0, "hold"),
        (82, 0, "hold"),
        (86, 75, EASE_OUT),
        (126, 0, None),
    ])
    layers.append(make_shape_layer(
        ind=ind, name="Evaluation Ripple", op=op,
        ks=make_transform(p=shared_p, s=rip_scale, o=rip_op),
        shapes=[
            shape_group("Ripple", [
                shape_rect("Ring", 132, 66, r=33),
                shape_stroke(PINE, 2.4),
            ]),
        ],
    ))
    ind += 1

    # Layer 7: Base DAG Pointer Edges & Backdrop
    layers.append(make_shape_layer(
        ind=ind, name="DAG Base Edges and Backdrop", op=op,
        shapes=[
            shape_group("LeftBaseEdge", [
                shape_path("LBase", left_edge_v, left_edge_i, left_edge_o),
                shape_stroke(GRAPHITE, 2.2, opacity=65, lc=2),
            ]),
            shape_group("RightBaseEdge", [
                shape_path("RBase", right_edge_v, right_edge_i, right_edge_o),
                shape_stroke(GRAPHITE, 2.2, opacity=65, lc=2),
            ]),
            shape_group("LeftArrowTip", [
                make_arrow_head_path(254, 232, 34.0, size=7.5),
                shape_stroke(GRAPHITE, 2.0, opacity=70, lc=2, lj=2),
            ]),
            shape_group("RightArrowTip", [
                make_arrow_head_path(386, 232, 146.0, size=7.5),
                shape_stroke(GRAPHITE, 2.0, opacity=70, lc=2, lj=2),
            ]),
            shape_group("HeapZone", [
                shape_rect("HeapBg", 230, 114, r=18, cx=320, cy=248),
                shape_stroke(HAIRLINE, 1.4, dashes=(5, 5)),
                shape_fill(LINEN, opacity=45),
            ]),
            shape_group("Plate", [
                shape_rect("Backdrop", 616, 336, r=18, cx=320, cy=180),
                shape_stroke(HAIRLINE, 1.5),
                shape_fill(FOLIO),
            ]),
        ],
    ))

    return make_animation("lazy_thunk_sharing", 640, 360, op, layers)


# ============================================================================
# 5. zipper_tree_focus.json (640x360, 240 frames / 4s loop)
# ============================================================================
def build_zipper_tree_focus() -> Dict[str, Any]:
    op = 240
    layers: List[Dict[str, Any]] = []
    ind = 1

    # Balanced binary tree coordinates (left-center canvas)
    n_root = (232.0, 78.0)
    n_l = (142.0, 174.0)
    n_r = (322.0, 174.0)
    n_ll = (92.0, 274.0)
    n_lr = (192.0, 274.0)
    n_rl = (272.0, 274.0)
    n_rr = (372.0, 274.0)

    # Layer 1: Botanical Pine Focus Halo gliding Root -> Left -> Right Grandchild -> Left -> Root
    focus_pos = anim_vec2([
        (0, n_root, "hold"),
        (22, n_root, EASE_SMOOTH),
        (58, n_l, "hold"),
        (78, n_l, EASE_SMOOTH),
        (114, n_lr, "hold"),
        (146, n_lr, EASE_SMOOTH),
        (178, n_l, "hold"),
        (194, n_l, EASE_SMOOTH),
        (226, n_root, None),
    ])
    focus_pulse = anim_vec2([
        (0, (100, 100), EASE_SMOOTH),
        (60, (108, 108), EASE_SMOOTH),
        (126, (114, 114), EASE_SMOOTH),
        (180, (104, 104), EASE_SMOOTH),
        (240, (100, 100), None),
    ])
    layers.append(make_shape_layer(
        ind=ind, name="Zipper Focus Ring", op=op,
        ks=make_transform(p=focus_pos),
        shapes=[
            shape_group("OuterFocusPulse", [
                shape_ellipse("PulseRing", 62),
                shape_stroke(PINE, 1.8, opacity=45, dashes=(4, 4)),
            ], tr=shape_transform(s=focus_pulse)),
            shape_group("MainFocusRing", [
                shape_ellipse("FocusRing", 48),
                shape_stroke(PINE, 3.2),
            ]),
        ],
    ))
    ind += 1

    # Layer 2: Breadcrumb Pill #1 (LeftCrumb) appearing when moving Root -> L
    crumb1_pos = anim_vec2([
        (0, (578, 134), "hold"),
        (28, (578, 134), EASE_SNAPPY),
        (58, (526, 134), "hold"),
        (194, (526, 134), EASE_SMOOTH),
        (222, (578, 134), None),
    ])
    crumb1_op = anim_scalar([
        (0, 0, "hold"),
        (28, 0, EASE_SMOOTH),
        (54, 100, "hold"),
        (196, 100, EASE_SMOOTH),
        (220, 0, None),
    ])
    layers.append(make_shape_layer(
        ind=ind, name="Breadcrumb Pill 1 LeftCrumb", op=op,
        ks=make_transform(p=crumb1_pos, o=crumb1_op),
        shapes=[
            shape_group("Crumb1Bar", [
                shape_rect("Bar", 44, 5, r=2.5, cx=8, cy=-6),
                shape_fill(CHARCOAL, opacity=75),
            ]),
            shape_group("Crumb1Sub", [
                shape_rect("Sub", 30, 4, r=2, cx=1, cy=6),
                shape_fill(GRAPHITE, opacity=65),
            ]),
            shape_group("Crumb1Dot", [
                shape_ellipse("Dot", 12, cx=-34, cy=0),
                shape_fill(TERRACOTTA),
            ]),
            shape_group("Crumb1Card", [
                shape_rect("Card", 106, 44, r=12),
                shape_stroke(TERRACOTTA, 2.0),
                shape_fill(TERRACOTTA_TINT),
            ]),
        ],
    ))
    ind += 1

    # Layer 3: Breadcrumb Pill #2 (RightCrumb) appearing when moving L -> LR
    crumb2_pos = anim_vec2([
        (0, (578, 194), "hold"),
        (84, (578, 194), EASE_SNAPPY),
        (114, (526, 194), "hold"),
        (146, (526, 194), EASE_SMOOTH),
        (174, (578, 194), None),
    ])
    crumb2_op = anim_scalar([
        (0, 0, "hold"),
        (84, 0, EASE_SMOOTH),
        (110, 100, "hold"),
        (148, 100, EASE_SMOOTH),
        (172, 0, None),
    ])
    layers.append(make_shape_layer(
        ind=ind, name="Breadcrumb Pill 2 RightCrumb", op=op,
        ks=make_transform(p=crumb2_pos, o=crumb2_op),
        shapes=[
            shape_group("Crumb2Bar", [
                shape_rect("Bar", 44, 5, r=2.5, cx=8, cy=-6),
                shape_fill(CHARCOAL, opacity=75),
            ]),
            shape_group("Crumb2Sub", [
                shape_rect("Sub", 34, 4, r=2, cx=3, cy=6),
                shape_fill(GRAPHITE, opacity=65),
            ]),
            shape_group("Crumb2Dot", [
                shape_ellipse("Dot", 12, cx=-34, cy=0),
                shape_fill(PINE),
            ]),
            shape_group("Crumb2Card", [
                shape_rect("Card", 106, 44, r=12),
                shape_stroke(PINE, 2.0),
                shape_fill(PINE_TINT),
            ]),
        ],
    ))
    ind += 1

    # Layer 4: LR Local O(1) Modification Highlight (Sage pulse at frames 116..148)
    lr_mod_op = anim_scalar([
        (0, 0, "hold"),
        (116, 0, EASE_SMOOTH),
        (128, 100, "hold"),
        (146, 100, EASE_SMOOTH),
        (164, 0, None),
    ])
    layers.append(make_shape_layer(
        ind=ind, name="Focus Local Update Highlight", op=op,
        ks=make_transform(p=n_lr, o=lr_mod_op),
        shapes=[
            shape_group("SageNode", [
                shape_ellipse("Node", 34),
                shape_stroke(SAGE, 2.8),
                shape_fill(SAGE_TINT),
            ]),
        ],
    ))
    ind += 1

    # Layer 5: Tree Nodes (7 balanced nodes)
    all_nodes = [
        ("Root", n_root, PINE),
        ("Left", n_l, CHARCOAL),
        ("Right", n_r, GRAPHITE),
        ("LL", n_ll, GRAPHITE),
        ("LR", n_lr, CHARCOAL),
        ("RL", n_rl, GRAPHITE),
        ("RR", n_rr, GRAPHITE),
    ]
    node_groups = []
    for nm, (nx, ny), col in all_nodes:
        node_groups.append(shape_group(f"Node_{nm}", [
            shape_ellipse("InnerDot", 10, cx=nx, cy=ny),
            shape_fill(col),
        ]))
        node_groups.append(shape_group(f"NodeRing_{nm}", [
            shape_ellipse("Disc", 34, cx=nx, cy=ny),
            shape_stroke(col, 2.2),
            shape_fill(FOLIO),
        ]))
    layers.append(make_shape_layer(ind=ind, name="Binary Tree Nodes", op=op, shapes=node_groups))
    ind += 1

    # Layer 6: Active Animated Focus Edges (Root->L and L->LR)
    e1_trim = anim_scalar([
        (0, 0, "hold"),
        (22, 0, EASE_SMOOTH),
        (56, 100, "hold"),
        (194, 100, EASE_SMOOTH),
        (224, 0, None),
    ])
    e2_trim = anim_scalar([
        (0, 0, "hold"),
        (78, 0, EASE_SMOOTH),
        (112, 100, "hold"),
        (146, 100, EASE_SMOOTH),
        (176, 0, None),
    ])
    layers.append(make_shape_layer(
        ind=ind, name="Active Traversal Edges", op=op,
        shapes=[
            shape_group("EdgeRootToL", [
                shape_path("RL", [n_root, n_l]),
                shape_trim(start=0, end=e1_trim),
                shape_stroke(PINE, 3.4, lc=2),
            ]),
            shape_group("EdgeLToLR", [
                shape_path("LLR", [n_l, n_lr]),
                shape_trim(start=0, end=e2_trim),
                shape_stroke(PINE, 3.4, lc=2),
            ]),
        ],
    ))
    ind += 1

    # Layer 7: Static Tree Edges + Breadcrumb Trail Margin Panel + Backdrop
    tree_edges = [
        (n_root, n_l), (n_root, n_r),
        (n_l, n_ll), (n_l, n_lr),
        (n_r, n_rl), (n_r, n_rr),
    ]
    edge_groups = [
        shape_group(f"TreeEdge{i+1}", [
            shape_path(f"E{i+1}", [p1, p2]),
            shape_stroke(HAIRLINE, 2.2, lc=2),
        ])
        for i, (p1, p2) in enumerate(tree_edges)
    ]
    edge_groups.extend([
        shape_group("MarginHeaderBar", [
            shape_rect("Header", 68, 6, r=3, cx=526, cy=74),
            shape_fill(GRAPHITE, opacity=45),
        ]),
        shape_group("BreadcrumbPanel", [
            shape_rect("Panel", 142, 268, r=14, cx=526, cy=180),
            shape_stroke(HAIRLINE, 1.4, dashes=(5, 4)),
            shape_fill(LINEN, opacity=55),
        ]),
        shape_group("Plate", [
            shape_rect("Backdrop", 616, 336, r=18, cx=320, cy=180),
            shape_stroke(HAIRLINE, 1.5),
            shape_fill(FOLIO),
        ]),
    ])
    layers.append(make_shape_layer(ind=ind, name="Tree Structure and Margin", op=op, shapes=edge_groups))

    return make_animation("zipper_tree_focus", 640, 360, op, layers)


# ============================================================================
# 6. typeclass_constellation.json (640x360, 240 frames / 4s loop)
# ============================================================================
def build_typeclass_constellation() -> Dict[str, Any]:
    op = 240
    layers: List[Dict[str, Any]] = []
    ind = 1

    # Lattice nodes:
    # Cluster 1: Eq -> Ord
    p_eq = (112.0, 108.0)
    p_ord = (242.0, 108.0)
    # Cluster 2: Semigroup -> Monoid
    p_semi = (112.0, 252.0)
    p_mon = (242.0, 252.0)
    # Cluster 3: Functor -> Applicative -> Monad
    p_func = (376.0, 92.0)
    p_app = (468.0, 180.0)
    p_monad = (552.0, 268.0)

    # Pulse arrival halos on subclass nodes (Ord, Monoid, Applicative, Monad)
    pulse_nodes = [
        ("OrdHalo", p_ord, 52, 92, PINE),
        ("MonoidHalo", p_mon, 82, 122, PINE),
        ("ApplicativeHalo", p_app, 114, 154, TERRACOTTA),
        ("MonadHalo", p_monad, 166, 212, SAGE),
    ]
    for nm, pos, t0, t1, col in pulse_nodes:
        h_scale = anim_vec2([
            (0, (80, 80), "hold"),
            (t0, (80, 80), EASE_OUT),
            (t1, (152, 152), None),
        ])
        h_op = anim_scalar([
            (0, 0, "hold"),
            (t0, 0, "hold"),
            (t0 + 4, 72, EASE_OUT),
            (t1, 0, None),
        ])
        layers.append(make_shape_layer(
            ind=ind, name=nm, op=op,
            ks=make_transform(p=pos, s=h_scale, o=h_op),
            shapes=[
                shape_group(nm, [
                    shape_ellipse("Ring", 46),
                    shape_stroke(col, 2.2),
                ]),
            ],
        ))
        ind += 1

    # Lattice Nodes (front layer over edges)
    node_specs = [
        ("Eq", p_eq, CHARCOAL, FOLIO, 22),
        ("Ord", p_ord, PINE, PINE_TINT, 24),
        ("Semigroup", p_semi, CHARCOAL, FOLIO, 22),
        ("Monoid", p_mon, PINE, PINE_TINT, 24),
        ("Functor", p_func, PINE, PINE_TINT, 24),
        ("Applicative", p_app, TERRACOTTA, TERRACOTTA_TINT, 26),
        ("Monad", p_monad, SAGE, SAGE_TINT, 28),
    ]
    node_shapes = []
    for nm, (nx, ny), st_col, fl_col, rad in node_specs:
        node_shapes.append(shape_group(f"Core_{nm}", [
            shape_ellipse("Dot", rad * 0.45, cx=nx, cy=ny),
            shape_fill(st_col),
        ]))
        node_shapes.append(shape_group(f"Node_{nm}", [
            shape_ellipse("Disc", rad * 2.0, cx=nx, cy=ny),
            shape_stroke(st_col, 2.6),
            shape_fill(fl_col),
        ]))
    layers.append(make_shape_layer(ind=ind, name="Typeclass Lattice Nodes", op=op, shapes=node_shapes))
    ind += 1

    # Animated Signal Pulses along Superclass Edges (trim-path travelling segments)
    edge_pulses = [
        ("EqToOrd", p_eq, p_ord, 12, 56, PINE),
        ("SemiToMon", p_semi, p_mon, 42, 86, PINE),
        ("FuncToApp", p_func, p_app, 70, 118, TERRACOTTA),
        ("AppToMonad", p_app, p_monad, 122, 170, SAGE),
    ]
    for nm, p1, p2, t_start, t_end, col in edge_pulses:
        tm_s = anim_scalar([
            (0, 0, "hold"),
            (t_start + 12, 0, EASE_SMOOTH),
            (t_end + 14, 100, None),
        ])
        tm_e = anim_scalar([
            (0, 0, "hold"),
            (t_start, 0, EASE_SMOOTH),
            (t_end, 100, None),
        ])
        layers.append(make_shape_layer(
            ind=ind, name=f"Pulse_{nm}", op=op,
            shapes=[
                shape_group(f"Sig_{nm}", [
                    shape_path(f"P_{nm}", [p1, p2]),
                    shape_trim(start=tm_s, end=tm_e),
                    shape_stroke(col, 4.2, lc=2),
                ]),
            ],
        ))
        ind += 1

    # Static Superclass Lattice Edges + Subtle Cluster Regions + Backdrop
    base_edges = [
        ("EqOrd", p_eq, p_ord),
        ("SemiMon", p_semi, p_mon),
        ("FuncApp", p_func, p_app),
        ("AppMonad", p_app, p_monad),
    ]
    bg_shapes = []
    for nm, p1, p2 in base_edges:
        bg_shapes.append(shape_group(f"BaseEdge_{nm}", [
            shape_path(f"BE_{nm}", [p1, p2]),
            shape_stroke(GRAPHITE, 2.2, opacity=58, lc=2),
        ]))

    # Subtle curved companion bridge from Monoid -> Applicative (dashed editorial arc)
    bg_shapes.append(shape_group("MonoidToApplicativeBridge", [
        shape_path(
            "Bridge",
            [p_mon, p_app],
            in_tangents=[(0, 0), (-75, 42)],
            out_tangents=[(75, -10), (0, 0)],
        ),
        shape_stroke(HAIRLINE, 1.6, dashes=(5, 5), lc=2),
    ]))

    # Subtle cluster frames
    bg_shapes.extend([
        shape_group("OrderCluster", [
            shape_rect("OrderBox", 224, 104, r=16, cx=177, cy=108),
            shape_stroke(HAIRLINE, 1.3, dashes=(4, 4)),
            shape_fill(LINEN, opacity=45),
        ]),
        shape_group("AlgebraCluster", [
            shape_rect("AlgebraBox", 224, 104, r=16, cx=177, cy=252),
            shape_stroke(HAIRLINE, 1.3, dashes=(4, 4)),
            shape_fill(LINEN, opacity=45),
        ]),
        shape_group("ComputationCluster", [
            shape_rect("CompBox", 274, 266, r=18, cx=464, cy=180),
            shape_stroke(HAIRLINE, 1.3, dashes=(4, 4)),
            shape_fill(PINE_TINT, opacity=30),
        ]),
        shape_group("Plate", [
            shape_rect("Backdrop", 616, 336, r=18, cx=320, cy=180),
            shape_stroke(HAIRLINE, 1.5),
            shape_fill(FOLIO),
        ]),
    ])
    layers.append(make_shape_layer(ind=ind, name="Lattice Structure and Clusters", op=op, shapes=bg_shapes))

    return make_animation("typeclass_constellation", 640, 360, op, layers)


# ============================================================================
# 7. chapter_complete_seal.json (240x240, 90 frames / 1.5s play-once)
# ============================================================================
def build_chapter_complete_seal() -> Dict[str, Any]:
    op = 90
    layers: List[Dict[str, Any]] = []
    ind = 1

    # Layer 1: 8 Subtle Radial Ink Ticks bursting outward (frames 44..84)
    tick_s = anim_scalar([
        (0, 0, "hold"),
        (52, 0, EASE_OUT),
        (84, 34, None),
    ])
    tick_e = anim_scalar([
        (0, 0, "hold"),
        (44, 0, EASE_SNAPPY),
        (74, 100, None),
    ])
    tick_op = anim_scalar([
        (0, 0, "hold"),
        (44, 0, "hold"),
        (48, 90, EASE_SMOOTH),
        (86, 55, None),
    ])
    tick_groups = []
    for k in range(8):
        ang = math.radians(k * 45.0)
        p1 = (120 + 91 * math.cos(ang), 120 + 91 * math.sin(ang))
        p2 = (120 + 109 * math.cos(ang), 120 + 109 * math.sin(ang))
        col = PINE if k % 2 == 0 else TERRACOTTA
        tick_groups.append(shape_group(f"RadialTick{k+1}", [
            shape_path(f"Tick{k+1}", [p1, p2]),
            shape_trim(start=tick_s, end=tick_e),
            shape_stroke(col, 2.6, lc=2),
        ]))
    layers.append(make_shape_layer(
        ind=ind, name="Radial Ink Ticks", op=op,
        ks=make_transform(o=tick_op),
        shapes=tick_groups,
    ))
    ind += 1

    # Layer 2: Crisp Center Checkmark Stroke-Draw (frames 28..58)
    check_trim = anim_scalar([
        (0, 0, "hold"),
        (28, 0, EASE_SNAPPY),
        (58, 100, None),
    ])
    layers.append(make_shape_layer(
        ind=ind, name="Seal Checkmark", op=op,
        shapes=[
            shape_group("Checkmark", [
                shape_path("CheckPath", [(86, 122), (109, 146), (156, 94)]),
                shape_trim(start=0, end=check_trim),
                shape_stroke(SAGE, 7.5, lc=2, lj=2),
            ]),
        ],
    ))
    ind += 1

    # Layer 3: Outer Botanical Pine Seal Ring (trim-path draw frames 6..42)
    outer_trim = anim_scalar([
        (0, 0, "hold"),
        (6, 0, EASE_SMOOTH),
        (42, 100, None),
    ])
    layers.append(make_shape_layer(
        ind=ind, name="Outer Botanical Seal Ring", op=op,
        ks=make_transform(p=(120, 120)),
        shapes=[
            shape_group("OuterRing", [
                shape_ellipse("Ring", 162),
                shape_trim(start=0, end=outer_trim, offset=-90),
                shape_stroke(PINE, 4.5, lc=2),
            ]),
        ],
    ))
    ind += 1

    # Layer 4: Inner Fine Editorial Hairline Ring (counter-drawn frames 14..48)
    inner_trim = anim_scalar([
        (0, 0, "hold"),
        (14, 0, EASE_SMOOTH),
        (48, 100, None),
    ])
    layers.append(make_shape_layer(
        ind=ind, name="Inner Hairline Ring", op=op,
        ks=make_transform(p=(120, 120)),
        shapes=[
            shape_group("InnerRing", [
                shape_ellipse("Ring", 138),
                shape_trim(start=0, end=inner_trim, offset=90),
                shape_stroke(GRAPHITE, 1.5, opacity=55, dashes=(4, 4), lc=2),
            ]),
        ],
    ))
    ind += 1

    # Layer 5 (Bottom): Soft Sage-Tinted Seal Disc scaling in with crisp settle
    disc_scale = anim_vec2([
        (0, (35, 35), EASE_OVERSHOOT),
        (24, (104, 104), EASE_SMOOTH),
        (38, (100, 100), None),
    ])
    disc_op = anim_scalar([
        (0, 0, EASE_OUT),
        (18, 100, None),
    ])
    layers.append(make_shape_layer(
        ind=ind, name="Seal Surface Disc", op=op,
        ks=make_transform(p=(120, 120), s=disc_scale, o=disc_op),
        shapes=[
            shape_group("SealDisc", [
                shape_ellipse("Disc", 156),
                shape_fill(SAGE_TINT),
            ]),
        ],
    ))

    return make_animation("chapter_complete_seal", 240, 240, op, layers)


# ============================================================================
# Main Generator
# ============================================================================
def main() -> None:
    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
    builders = [
        ("lambda_masthead_pulse.json", build_lambda_masthead_pulse),
        ("fold_reduction_flow.json", build_fold_reduction_flow),
        ("functor_applicative_monad.json", build_functor_applicative_monad),
        ("lazy_thunk_sharing.json", build_lazy_thunk_sharing),
        ("zipper_tree_focus.json", build_zipper_tree_focus),
        ("typeclass_constellation.json", build_typeclass_constellation),
        ("chapter_complete_seal.json", build_chapter_complete_seal),
    ]

    for filename, builder in builders:
        data = builder()
        out_path = OUTPUT_DIR / filename
        with out_path.open("w", encoding="utf-8") as f:
            json.dump(data, f, ensure_ascii=False, separators=(",", ":"))
        size_kb = out_path.stat().st_size / 1024.0
        print(f"Generated {filename:34s} | {data['w']}x{data['h']} | {data['op']:3d}f @ {data['fr']}fps | {len(data['layers']):2d} layers | {size_kb:.1f} KB")


if __name__ == "__main__":
    main()
