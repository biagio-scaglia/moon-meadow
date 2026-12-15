"""Build and export Lady Vespera V6 — PS1-style scholar-witch.

* A-pose bind with straight, cleanly weighted limbs (every bone can be rotated freely).
* Analytic sculpted head; eyes & mouth are flipbook decals that hug the face surface,
  so they are always in front of the skin and always visible.
* 31-bone rig (23 body + 8 flipbook switch bones) and clips: Idle, Walk, Run, Jump, Talk, Wave, Summon, Cast, poses, HandIdle, HandWalk, Hug.
"""

from __future__ import annotations

import json
import math
import struct
from dataclasses import dataclass, field
from pathlib import Path

import numpy as np

from texture_atlas import EYE_FRAME, MOUTH_FRAME, frame_uv, generate_atlas, uv

# =============================================================================
# SKELETON (world-space joint positions in the A-pose bind)
# =============================================================================
ARM_SPREAD = math.radians(42.0)  # upper arm angle from straight down
UA_LEN, FA_LEN = 0.255, 0.23


def _arm_joints(s: float):
    ua = np.array([s * 0.128, 1.268, -0.005])
    d = np.array([s * math.sin(ARM_SPREAD), -math.cos(ARM_SPREAD), 0.0])
    elbow = ua + d * UA_LEN
    wrist = elbow + d * FA_LEN
    return ua, d, elbow, wrist


UA_L, D_L, EL_L, WR_L = _arm_joints(+1.0)
UA_R, D_R, EL_R, WR_R = _arm_joints(-1.0)


def _t(v) -> tuple[float, float, float]:
    return (float(v[0]), float(v[1]), float(v[2]))


JOINTS = [
    ("Root", -1, (0.0, 0.0, 0.0)),            # 0
    ("Hips", 0, (0.0, 0.90, 0.0)),            # 1
    ("Spine", 1, (0.0, 1.02, 0.0)),           # 2
    ("Chest", 2, (0.0, 1.15, 0.0)),           # 3
    ("Neck", 3, (0.0, 1.315, -0.004)),        # 4
    ("Head", 4, (0.0, 1.405, 0.004)),         # 5
    ("HairBack_1", 5, (0.0, 1.40, -0.095)),   # 6
    ("HairBack_2", 6, (0.0, 1.20, -0.115)),   # 7
    ("Shoulder_L", 3, (0.042, 1.278, -0.004)),  # 8
    ("UpperArm_L", 8, _t(UA_L)),              # 9
    ("Forearm_L", 9, _t(EL_L)),               # 10
    ("Hand_L", 10, _t(WR_L)),                 # 11
    ("Shoulder_R", 3, (-0.042, 1.278, -0.004)),  # 12
    ("UpperArm_R", 12, _t(UA_R)),             # 13
    ("Forearm_R", 13, _t(EL_R)),              # 14
    ("Hand_R", 14, _t(WR_R)),                 # 15
    ("Thigh_L", 1, (0.085, 0.89, 0.0)),       # 16
    ("Shin_L", 16, (0.085, 0.49, 0.006)),     # 17
    ("Foot_L", 17, (0.085, 0.09, 0.0)),       # 18
    ("Thigh_R", 1, (-0.085, 0.89, 0.0)),      # 19
    ("Shin_R", 19, (-0.085, 0.49, 0.006)),    # 20
    ("Foot_R", 20, (-0.085, 0.09, 0.0)),      # 21
    ("Tome", 1, (0.150, 0.955, 0.030)),       # 22
    ("Mouth_0", 5, (0.0, 1.439, 0.070)),      # 23  smile
    ("Mouth_1", 5, (0.0, 1.439, 0.070)),      # 24  half open
    ("Mouth_2", 5, (0.0, 1.439, 0.070)),      # 25  open "ah"
    ("Mouth_3", 5, (0.0, 1.439, 0.070)),      # 26  "o"
    ("Eyes_0", 5, (0.0, 1.506, 0.075)),       # 27  open
    ("Eyes_1", 5, (0.0, 1.506, 0.075)),       # 28  half
    ("Eyes_2", 5, (0.0, 1.506, 0.075)),       # 29  closed
    ("Eyes_3", 5, (0.0, 1.506, 0.075)),       # 30  happy ^^
    # gonna: davanti e dietro separati, così da seduta si appoggia sulle gambe
    ("SkirtF_L", 1, (0.085, 0.89, 0.0)),      # 31
    ("SkirtF_R", 1, (-0.085, 0.89, 0.0)),     # 32
    ("SkirtB_L", 1, (0.085, 0.89, 0.0)),      # 33
    ("SkirtB_R", 1, (-0.085, 0.89, 0.0)),     # 34
]
SKIRT_BONES = ("SkirtF_L", "SkirtF_R", "SkirtB_L", "SkirtB_R")
J_IDX = {name: i for i, (name, _, _) in enumerate(JOINTS)}


# =============================================================================
# MESH CONTAINERS
# =============================================================================
def W(*args) -> dict[str, float]:
    """W("Hips") or W("Hips", 0.3, "Thigh_L", 0.7)."""
    if len(args) == 1:
        return {args[0]: 1.0}
    return {args[i]: float(args[i + 1]) for i in range(0, len(args), 2)}


def wlerp(a: dict, b: dict, t: float) -> dict:
    t = max(0.0, min(1.0, t))
    out: dict[str, float] = {}
    for k, v in a.items():
        out[k] = out.get(k, 0.0) + v * (1.0 - t)
    for k, v in b.items():
        out[k] = out.get(k, 0.0) + v * t
    return out


def smooth(e0: float, e1: float, x: float) -> float:
    t = max(0.0, min(1.0, (x - e0) / (e1 - e0)))
    return t * t * (3.0 - 2.0 * t)


def Vx(p, uvc, c=1.0, w=None) -> dict:
    col = (c, c, c, 1.0) if isinstance(c, (int, float)) else c
    return {"p": np.asarray(p, dtype=np.float64), "uv": uvc, "c": col, "w": w or W("Root")}


@dataclass
class MeshPart:
    name: str
    material_idx: int
    smooth: bool = True
    positions: list = field(default_factory=list)
    uvs: list = field(default_factory=list)
    colors: list = field(default_factory=list)
    joints: list = field(default_factory=list)
    weights: list = field(default_factory=list)
    indices: list = field(default_factory=list)

    def tri(self, a: dict, b: dict, c: dict, inside=None) -> None:
        pa, pb, pc = a["p"], b["p"], c["p"]
        n = np.cross(pb - pa, pc - pa)
        if np.linalg.norm(n) < 1e-12:
            return
        if inside is not None:
            cen = (pa + pb + pc) / 3.0
            if np.dot(n, cen - np.asarray(inside)) < 0:
                b, c = c, b
        base = len(self.positions)
        for v in (a, b, c):
            items = sorted(v["w"].items(), key=lambda kv: -kv[1])[:4]
            s = sum(w for _, w in items) or 1.0
            js = [J_IDX[k] for k, _ in items] + [0] * (4 - len(items))
            ws = [w / s for _, w in items] + [0.0] * (4 - len(items))
            self.positions.append(tuple(float(x) for x in v["p"]))
            self.uvs.append(v["uv"])
            self.colors.append(v["c"])
            self.joints.append(tuple(js))
            self.weights.append(tuple(ws))
        self.indices.extend([base, base + 1, base + 2])

    def quad(self, a, b, c, d, inside=None) -> None:
        self.tri(a, b, c, inside)
        self.tri(a, c, d, inside)


def tube(part: MeshPart, rings: list[list[dict]], centers=None) -> None:
    """Loft consecutive rings (each ring already carries its seam duplicate)."""
    for r in range(len(rings) - 1):
        inside = None if centers is None else (np.asarray(centers[r]) + np.asarray(centers[r + 1])) * 0.5
        r0, r1 = rings[r], rings[r + 1]
        for i in range(len(r0) - 1):
            part.quad(r0[i], r0[i + 1], r1[i + 1], r1[i], inside)


def fan(part: MeshPart, ring: list[dict], pole: dict, inside) -> None:
    for i in range(len(ring) - 1):
        part.tri(ring[i], ring[i + 1], pole, inside)


def sheet(part: MeshPart, grid: list[list[dict]], inside=None) -> None:
    for r in range(len(grid) - 1):
        for i in range(len(grid[r]) - 1):
            part.quad(grid[r][i], grid[r][i + 1], grid[r + 1][i + 1], grid[r + 1][i], inside)


@dataclass
class PackedPrimitive:
    material_idx: int
    positions: np.ndarray
    normals: np.ndarray
    uvs: np.ndarray
    colors: np.ndarray
    joints: np.ndarray
    weights: np.ndarray
    indices: np.ndarray


def pack(part: MeshPart) -> PackedPrimitive:
    pos = np.array(part.positions, dtype=np.float64)
    idx = np.array(part.indices, dtype=np.int64).reshape(-1, 3)
    fn = np.cross(pos[idx[:, 1]] - pos[idx[:, 0]], pos[idx[:, 2]] - pos[idx[:, 0]])  # area weighted
    normals = np.zeros_like(pos)
    if part.smooth:
        keys = [tuple(np.round(p * 20000).astype(np.int64)) for p in pos]
        acc: dict = {}
        for f, tri in enumerate(idx):
            for vi in tri:
                acc[keys[vi]] = acc.get(keys[vi], 0) + fn[f]
        for i, k in enumerate(keys):
            normals[i] = acc[k]
    else:
        for f, tri in enumerate(idx):
            normals[tri] = fn[f]
    ln = np.linalg.norm(normals, axis=1, keepdims=True)
    normals = np.where(ln > 1e-12, normals / np.maximum(ln, 1e-12), np.array([0.0, 1.0, 0.0]))

    vmap: dict = {}
    o_pos, o_nrm, o_uv, o_col, o_j, o_w, o_idx = [], [], [], [], [], [], []
    for i in range(len(pos)):
        key = (
            tuple(np.round(pos[i], 5)), tuple(np.round(normals[i], 3)),
            tuple(round(x, 5) for x in part.uvs[i]), tuple(round(x, 3) for x in part.colors[i]),
            part.joints[i], tuple(round(x, 3) for x in part.weights[i]),
        )
        ni = vmap.get(key)
        if ni is None:
            ni = len(o_pos)
            vmap[key] = ni
            o_pos.append(pos[i]); o_nrm.append(normals[i]); o_uv.append(part.uvs[i])
            o_col.append(part.colors[i]); o_j.append(part.joints[i]); o_w.append(part.weights[i])
        o_idx.append(ni)
    return PackedPrimitive(
        part.material_idx,
        np.array(o_pos, np.float32), np.array(o_nrm, np.float32), np.array(o_uv, np.float32),
        np.array(o_col, np.float32), np.array(o_j, np.uint16), np.array(o_w, np.float32),
        np.array(o_idx, np.uint16),
    )


# =============================================================================
# ANALYTIC HEAD (shared by head mesh, hair and face decals)
# =============================================================================
#             y      rx     rzf    rzb    cz
HEAD_PROF = np.array([
    (1.393, 0.012, 0.010, 0.010, 0.049),
    (1.408, 0.031, 0.026, 0.031, 0.040),
    (1.428, 0.049, 0.041, 0.053, 0.029),
    (1.454, 0.064, 0.056, 0.072, 0.019),
    (1.480, 0.075, 0.068, 0.086, 0.011),
    (1.510, 0.081, 0.076, 0.095, 0.005),
    (1.545, 0.084, 0.078, 0.099, 0.000),
    (1.580, 0.081, 0.072, 0.097, -0.004),
    (1.610, 0.071, 0.058, 0.086, -0.008),
    (1.632, 0.050, 0.038, 0.062, -0.010),
    (1.645, 0.022, 0.016, 0.028, -0.010),
])
HEAD_TOP = 1.650
HEAD_N = 20


def head_params(y: float):
    ys = HEAD_PROF[:, 0]
    return tuple(float(np.interp(y, ys, HEAD_PROF[:, k])) for k in range(1, 5))


def head_pt(a: float, y: float, off: float = 0.0) -> np.ndarray:
    """Point on the head at yaw angle a (0 = facing +Z), height y, pushed outward by `off`."""
    rx, rzf, rzb, cz = head_params(y)
    s, c = math.sin(a), math.cos(a)
    rz = rzf if c >= 0 else rzb
    # Sculpted facial relief on front (+Z) so profile has nose tip, lip-cleft & defined chin
    front_mask = max(0.0, c) ** 2.2
    center_mask = math.exp(-(a * a) / 0.14) if c > 0 else 0.0
    # Subtle anime nose bridge/tip around y=1.468
    nose = 0.0055 * math.exp(-((y - 1.468) / 0.017) ** 2) * math.exp(-(a * a) / 0.045) * max(0.0, c)
    # Soft labiomental cleft under lower lip (y=1.422) + gentle rounded chin (y=1.404)
    cleft = -0.0012 * math.exp(-((y - 1.422) / 0.008) ** 2) * center_mask
    chin_bump = 0.0016 * math.exp(-((y - 1.404) / 0.012) ** 2) * front_mask
    # Delicate V-tapered jaw contour (pinches slightly inward at front-lower cheeks)
    jaw_taper = 1.0 - 0.12 * smooth(1.455, 1.395, y) * (max(0.0, c) ** 1.5)
    return np.array([s * (rx * jaw_taper + off), y, cz + c * (rz + off) + nose + cleft + chin_bump])


def face_pt(x: float, y: float, off: float) -> np.ndarray:
    rx, _, _, _ = head_params(y)
    a = math.asin(max(-0.999, min(0.999, x / rx)))
    return head_pt(a, y, off)


def hairline(a: float) -> float:
    deg = abs(math.degrees(math.atan2(math.sin(a), math.cos(a))))
    return float(np.interp(deg, [0, 35, 65, 95, 130, 180], [1.590, 1.578, 1.520, 1.450, 1.420, 1.410]))


def face_uv(p: np.ndarray) -> tuple[float, float]:
    from texture_atlas import FACE_X, FACE_Y
    fu = (p[0] - FACE_X[0]) / (FACE_X[1] - FACE_X[0])
    fv = (FACE_Y[1] - p[1]) / (FACE_Y[1] - FACE_Y[0])
    return uv("face", fu, fv)


# =============================================================================
# CHARACTER GEOMETRY
# =============================================================================
def build_geometry(include_inactive_flipbook: bool = True) -> list[PackedPrimitive]:
    body = MeshPart("Body", 0, smooth=True)
    flat = MeshPart("Props", 0, smooth=False)
    trim = MeshPart("Trim", 1, smooth=True)
    head_w = W("Head")
    head_c = np.array([0.0, 1.52, 0.0])

    # ------------------------------------------------------------------ HEAD
    rings, centers = [], []
    for y, rx, rzf, rzb, cz in HEAD_PROF:
        ring = []
        for k in range(HEAD_N + 1):
            a = -math.pi + 2 * math.pi * k / HEAD_N
            p = head_pt(a, y)
            shade = 0.92 + 0.08 * smooth(1.40, 1.47, y)
            ring.append(Vx(p, face_uv(p), shade, head_w))
        rings.append(ring)
        centers.append((0.0, y, cz))
    tube(body, rings, centers)
    chin = Vx((0.0, 1.388, 0.049), face_uv(np.array([0.0, 1.394, 0.0])), 0.85, head_w)
    fan(body, rings[0], chin, (0.0, 1.45, 0.02))
    crown = Vx((0.0, HEAD_TOP, -0.010), face_uv(np.array([0.0, 1.645, 0])), 1.0, head_w)
    fan(body, rings[-1], crown, (0.0, 1.58, 0.0))

    # ------------------------------------------------------------------ FACE DECALS (flipbook)
    def decal(x0: float, x1: float, y0: float, y1: float, nx: int, ny: int, uv_fn, w: dict, off: float) -> None:
        grid = []
        for j in range(ny + 1):
            fy = j / ny
            y = y1 + (y0 - y1) * fy  # top row first
            row = []
            for i in range(nx + 1):
                fx = i / nx
                x = x0 + (x1 - x0) * fx
                row.append(Vx(face_pt(x, y, off), uv_fn(fx, fy), 1.0, w))
            grid.append(row)
        sheet(trim, grid, inside=head_c)

    mw, mh = 0.034, 0.022
    for k in ([0, 1, 2, 3] if include_inactive_flipbook else [0]):
        decal(-mw / 2, mw / 2, 1.439 - mh / 2, 1.439 + mh / 2, 4, 2,
              lambda fx, fy, k=k: frame_uv("mouth", k, MOUTH_FRAME, fx, fy), W(f"Mouth_{k}"), 0.0016)

    for k in ([0, 1, 2, 3] if include_inactive_flipbook else [0]):
        ew = W(f"Eyes_{k}")
        # right eye (-X): outer corner at -X == sprite left
        decal(-0.053, -0.014, 1.481, 1.532, 4, 4,
              lambda fx, fy, k=k: frame_uv("eyes", k, EYE_FRAME, fx, fy), ew, 0.0016)
        # left eye (+X): mirrored
        decal(0.014, 0.053, 1.481, 1.532, 4, 4,
              lambda fx, fy, k=k: frame_uv("eyes", k, EYE_FRAME, 1.0 - fx, fy), ew, 0.0016)

    # ------------------------------------------------------------------ HAIR: ORGANIC PRIMARY VOLUME
    # Sculpted volumetric hair foundation with subtle off-center crown part (x=+0.010),
    # natural nape tuck, and irregular organic silhouette (zero radial pole pinching or stripes).
    shell_rows = [1.648, 1.630, 1.605, 1.576, 1.544, 1.508, 1.472, 1.435,
                  1.385, 1.320, 1.240, 1.150, 1.070, 1.000]
    #          y      rx     rzb    cz     arc compression (toward the back)
    hang = np.array([
        (1.000, 0.106, 0.114, -0.008, 0.56),
        (1.070, 0.118, 0.126, -0.010, 0.61),
        (1.150, 0.126, 0.134, -0.012, 0.65),
        (1.240, 0.125, 0.132, -0.012, 0.68),
        (1.320, 0.113, 0.113, -0.009, 0.74),
        (1.385, 0.098, 0.100, -0.006, 0.82),
        (1.435, 0.090, 0.096, -0.002, 0.88),
    ])
    n_sh = 22
    LONG_FROM = 78.0

    def hang_params(y):
        return [float(np.interp(y, hang[:, 0], hang[:, i])) for i in range(1, 5)]

    def hair_w(y):
        if y >= 1.44:
            return head_w
        if y >= 1.30:
            return wlerp(head_w, W("HairBack_1"), smooth(1.44, 1.30, y))
        return wlerp(W("HairBack_1"), W("HairBack_2"), smooth(1.30, 1.06, y))

    shell = []
    for r_i, y in enumerate(shell_rows):
        row = []
        for k in range(n_sh + 1):
            a = 2 * math.pi * k / n_sh
            deg = abs(math.degrees(math.atan2(math.sin(a), math.cos(a))))
            long_col = deg >= LONG_FROM
            hl = hairline(a)
            # Organic asymmetrical hem length around the back
            hem_y = 1.015 + 0.055 * math.sin(2.0 * a + 0.6) + 0.035 * math.cos(3.0 * a - 0.4)
            ye = max(y, hem_y) if long_col else max(y, hl)
            if ye >= 1.445 or not long_col:
                off = 0.020 if long_col else 0.005 + 0.015 * smooth(0.0, 0.014, ye - hl)
                # Subtle organic crown volume + slight part dip near x=+0.010 at the top
                part_dip = -0.004 * math.exp(-((math.sin(a) - 0.12) ** 2) / 0.04) * smooth(1.58, 1.648, ye)
                sway_vol = 0.004 * math.sin(2.0 * a + 0.9) * smooth(1.45, 1.59, ye)
                p = head_pt(a, ye, off * (1.0 - 0.28 * smooth(1.625, 1.648, ye)) + part_dip + sway_vol)
            else:
                rx, rzb, cz, comp = hang_params(ye)
                bb = math.atan2(math.sin(a - math.pi), math.cos(a - math.pi)) * comp
                aa = math.pi + bb
                # Soft organic S-curve swell (non-uniform, breaks cylindrical silhouette)
                flow_x = 0.010 * math.sin(ye * 9.0 + 0.4) * smooth(1.42, 1.15, ye)
                flow_z = -0.009 * math.sin(ye * 7.5 - 0.3) * smooth(1.42, 1.12, ye)
                vol = 0.007 * math.sin(2.0 * a + ye * 6.0) * smooth(1.42, 1.20, ye)
                p = np.array([math.sin(aa) * (rx + vol) + flow_x, ye, cz + math.cos(aa) * (rzb + vol) + flow_z])
            # Map V smoothly without radial crown pinching
            u_tex = 0.5 + 0.46 * math.sin(a) * (0.45 + 0.55 * smooth(1.648, 1.45, ye))
            v_tex = 0.04 + 0.88 * (1.648 - ye) / 0.648
            row.append(Vx(p, uv("hair", u_tex, v_tex), 0.88 + 0.12 * smooth(1.38, 1.61, ye), hair_w(ye)))
        shell.append(row)
    for r in range(len(shell) - 1):
        ymid = 0.5 * (shell_rows[r] + shell_rows[r + 1])
        inside = (0.0, min(ymid, 1.53), 0.0)
        for i in range(n_sh):
            trim.quad(shell[r][i], shell[r][i + 1], shell[r + 1][i + 1], shell[r + 1][i], inside)
    # Smoothly sculpted rounded crown dome (no pointy cone peak!)
    crown_hair = Vx((0.004, HEAD_TOP + 0.008, -0.010), uv("hair", 0.52, 0.03), 1.0, head_w)
    fan(trim, shell[0], crown_hair, head_c)

    # ------------------------------------------------------------------ HAIR: 10 SCULPTED 3D VOLUMETRIC LOCKS
    # Secondary & tertiary hair volumes: each lock emerges smoothly from inside the
    # primary mass (zero abrupt root bumps), with unique curvature, twist, and tip.
    # (start_deg, end_deg, y_top, y_end, width0, arch_depth, curve_amp, curve_phase)
    vol_locks = [
        (-74.0, -82.0, 1.565, 1.135, 0.044, 0.011, 0.010, 0.2),
        (-54.0, -45.0, 1.630, 1.015, 0.058, 0.014, -0.009, 0.9),
        (-33.0, -39.0, 1.638, 0.945, 0.064, 0.016, 0.012, 1.5),
        (-13.0,  -6.0, 1.640, 1.045, 0.056, 0.014, -0.008, 2.2),
        (  8.0,  16.0, 1.640, 0.960, 0.062, 0.015, 0.012, 0.5),
        ( 30.0,  22.0, 1.635, 1.065, 0.054, 0.013, -0.010, 1.8),
        ( 52.0,  60.0, 1.628, 0.990, 0.058, 0.014, 0.009, 2.6),
        ( 74.0,  84.0, 1.560, 1.155, 0.042, 0.011, -0.009, 0.4),
        # Two shorter overlapping mid-back secondary locks for layered depth
        (-22.0, -14.0, 1.595, 1.185, 0.048, 0.012, 0.008, 1.1),
        ( 42.0,  34.0, 1.590, 1.175, 0.048, 0.012, -0.008, 2.0),
    ]
    for s_deg, e_deg, y_top, y_end, w0, depth0, camp, cph in vol_locks:
        frs = [0.0, 0.16, 0.34, 0.54, 0.74, 0.90, 1.0]
        grid = []
        for r, fr in enumerate(frs):
            y = y_top + (y_end - y_top) * fr
            b_deg = s_deg + (e_deg - s_deg) * (fr ** 1.15) + math.sin(fr * math.pi * 1.3 + cph) * 4.0
            b = math.radians(b_deg)
            # Stay flush inside the upper crown (y > 1.50), then emerge smoothly below the occiput
            emerge = smooth(0.16, 0.52, fr)
            embed = -0.012 * (1.0 - emerge) + (0.006 + camp * 0.28 * math.sin(fr * math.pi)) * emerge
            if y >= 1.445:
                aa = math.pi + b
                c0 = head_pt(aa, y, 0.020 + embed)
            else:
                rx, rzb, cz, comp = hang_params(y)
                aa = math.pi + b * comp
                flow_x = 0.010 * math.sin(y * 9.0 + 0.4) * smooth(1.42, 1.15, y)
                flow_z = -0.009 * math.sin(y * 7.5 - 0.3) * smooth(1.42, 1.12, y)
                c0 = np.array([math.sin(aa) * (rx + embed) + flow_x, y, cz + math.cos(aa) * (rzb + embed) + flow_z])
            outward = np.array([math.sin(aa), 0.0, math.cos(aa)])
            tang = np.array([math.cos(aa), 0.0, -math.sin(aa)])
            w_scale = (0.45 + 0.55 * smooth(0.0, 0.32, fr)) * (1.0 - 0.85 * (smooth(0.65, 1.0, fr) ** 1.3))
            half = w0 * w_scale * 0.5
            d_bulge = depth0 * emerge * (1.0 - 0.75 * smooth(0.75, 1.0, fr))
            row = []
            for fu, off_t, off_n in [(0.0, -1.0, -0.35), (0.33, -0.38, 0.85), (0.67, 0.38, 0.85), (1.0, 1.0, -0.35)]:
                p = c0 + tang * (half * off_t) + outward * (d_bulge * off_n)
                sh = 0.90 - 0.08 * fr + (0.08 if off_n > 0.4 else -0.04) * emerge
                row.append(Vx(p, uv("lock", fu, 0.04 + 0.92 * fr), sh, hair_w(y)))
            grid.append(row)
        sheet(trim, grid, inside=(0.0, 1.30, 0.0))

    # ------------------------------------------------------------------ HAIR: ASYMMETRIC LAYERED BANGS
    n_b = 12
    bang = []
    for r, fr in enumerate([0.0, 0.28, 0.62, 1.0]):
        row = []
        for k in range(n_b + 1):
            a = math.radians(-80.0 + 160.0 * k / n_b)
            deg = math.degrees(a)
            y_top = hairline(a) + 0.016
            # Asymmetric off-center part & varied wispy length
            asym = -0.010 * smooth(0.0, 50.0, abs(deg - 10.0)) + 0.008 * math.sin(k * 1.3)
            y_bot = 1.538 - 0.066 * (abs(deg) / 80.0) ** 1.85 + asym
            y = y_top + (y_bot - y_top) * fr
            off = 0.007 + 0.012 * fr + 0.003 * math.sin(fr * math.pi)
            row.append(Vx(head_pt(a, y, off), uv("bangs", k / n_b, 0.02 + 0.96 * fr), 1.0 - 0.07 * fr, head_w))
        bang.append(row)
    sheet(trim, bang, inside=head_c)

    # ------------------------------------------------------------------ HAIR: FACE-FRAMING SIDE LOCKS + RIGHT COLLARBONE SWEEP
    for s in (+1.0, -1.0):
        grid = []
        # Right side (-X, s=-1) sweeps longer and curves inward over her right collarbone
        ys = [1.568, 1.505, 1.440, 1.375, 1.305, 1.235, 1.175] if s < 0 else [1.568, 1.505, 1.440, 1.375, 1.310]
        for r, y in enumerate(ys):
            fr = r / (len(ys) - 1)
            row = []
            for k, deg in enumerate([68.0, 83.0, 98.0]):
                a = math.radians(deg) * s
                y_eval = max(y, 1.475)
                p = head_pt(a, y_eval, 0.012 + 0.010 * math.sin(fr * math.pi * 0.7))
                p[1] = y
                if s < 0:
                    # Graceful S-curve sweeping forward over right collarbone
                    p[0] += -0.018 * smooth(0.35, 1.0, fr) + 0.010 * smooth(0.70, 1.0, fr)
                    p[2] += 0.048 * smooth(0.35, 1.0, fr)
                    lw = wlerp(head_w, W("Chest", 0.7, "Neck", 0.3), smooth(1.40, 1.24, y))
                else:
                    p[0] += s * 0.005 * fr
                    lw = wlerp(head_w, W("Head", 0.6, "Neck", 0.4), smooth(1.40, 1.32, y))
                row.append(Vx(p, uv("lock", k / 2.0, 0.04 + 0.94 * fr), 0.97 - 0.08 * fr, lw))
            grid.append(row)
        sheet(trim, grid, inside=head_c)

    # ------------------------------------------------------------------ HAIRPIN (crescent, left temple)
    a = math.radians(64.0)
    cen = head_pt(a, 1.578, 0.024)
    t1 = np.array([math.cos(a), 0.0, -math.sin(a)]) * 0.024
    t2 = np.array([0.0, 1.0, 0.0]) * 0.024
    pin = [Vx(cen - t1 - t2, uv("hairpin", 0, 1), 1.0, head_w), Vx(cen + t1 - t2, uv("hairpin", 1, 1), 1.0, head_w),
           Vx(cen + t1 + t2, uv("hairpin", 1, 0), 1.0, head_w), Vx(cen - t1 + t2, uv("hairpin", 0, 0), 1.0, head_w)]
    trim.quad(pin[0], pin[1], pin[2], pin[3], inside=head_c)

    # ------------------------------------------------------------------ NECK (smooth trapezius transition)
    #            y      rx     rz     zc      shade  weights
    neck_spec = [
        (1.300, 0.044, 0.036, -0.004, 0.92, W("Chest", 0.65, "Neck", 0.35)),
        (1.326, 0.035, 0.030, -0.003, 0.92, W("Chest", 0.25, "Neck", 0.75)),
        (1.360, 0.029, 0.027, -0.002, 0.90, W("Neck")),
        (1.400, 0.027, 0.027, -0.001, 0.78, W("Neck", 0.5, "Head", 0.5)),
        (1.465, 0.026, 0.026, -0.006, 0.74, W("Head", 0.85, "Neck", 0.15)),
    ]
    neck, nc = [], []
    for y, rx, rz, zc, sh, w_ in neck_spec:
        ring = []
        for k in range(11):
            a = -math.pi + 2 * math.pi * k / 10
            front = max(0.0, math.cos(a))
            ring.append(Vx((math.sin(a) * rx, y, zc + math.cos(a) * rz), uv("skin", k / 10, (1.47 - y) / 0.18),
                           sh + (1.0 - sh) * (1.0 - front) * 0.5 if y > 1.38 else sh, w_))
        neck.append(ring)
        nc.append((0.0, y, zc))
    tube(body, neck, nc)

    # ------------------------------------------------------------------ TORSO (anatomical slope: chest -> clavicle -> trapezius)
    #          y      rx     rzf    rzb    cz
    torso_spec = [
        (0.840, 0.150, 0.098, 0.128, 0.000),
        (0.900, 0.150, 0.096, 0.124, 0.000),
        (0.960, 0.122, 0.083, 0.098, 0.000),
        (1.020, 0.094, 0.069, 0.067, 0.000),
        (1.080, 0.104, 0.083, 0.070, 0.004),
        (1.140, 0.123, 0.130, 0.074, 0.010),
        (1.195, 0.129, 0.126, 0.076, 0.007),
        (1.242, 0.112, 0.070, 0.070, 0.000),
        (1.275, 0.102, 0.055, 0.060, -0.003),
        (1.304, 0.074, 0.042, 0.047, -0.004),
        (1.334, 0.041, 0.032, 0.034, -0.003),
    ]
    n_t = 16

    def torso_w(y: float, a: float) -> dict:
        if y < 0.93:
            w_ = W("Hips")
        elif y < 1.02:
            w_ = wlerp(W("Hips"), W("Spine"), smooth(0.93, 1.02, y))
        elif y < 1.10:
            w_ = W("Spine")
        elif y < 1.17:
            w_ = wlerp(W("Spine"), W("Chest"), smooth(1.10, 1.17, y))
        else:
            w_ = W("Chest")
        if y > 1.31:
            w_ = wlerp(w_, W("Neck"), 0.45 * smooth(1.31, 1.34, y))
        side = math.sin(a)
        if 1.21 <= y <= 1.30 and abs(side) > 0.65:
            sh = "Shoulder_L" if side > 0 else "Shoulder_R"
            w_ = wlerp(w_, W(sh), 0.35 * smooth(0.65, 1.0, abs(side)))
        return w_

    torso, tc = [], []
    for y, rx, rzf, rzb, cz in torso_spec:
        ring = []
        for k in range(n_t + 1):
            a = -math.pi + 2 * math.pi * k / n_t
            s_, c_ = math.sin(a), math.cos(a)
            # Subtle collarbone & trapezius contour
            trap_drop = -0.005 * (abs(s_) ** 1.4) * smooth(1.26, 1.32, y)
            p = (s_ * rx, y + trap_drop, cz + c_ * (rzf if c_ >= 0 else rzb))
            ring.append(Vx(p, uv("bodice", k / n_t, (1.334 - y) / 0.494), 0.80 + 0.2 * smooth(0.84, 1.1, y), torso_w(y, a)))
        torso.append(ring)
        tc.append((0.0, y, cz))
    tube(body, torso, tc)
    fan(body, torso[0], Vx((0.0, 0.83, 0.0), uv("bodice", 0.5, 1.0), 0.6, W("Hips")), (0.0, 0.95, 0.0))

    # ------------------------------------------------------------------ COLLAR
    collar = []
    for y, rx, rz, fv in [(1.320, 0.039, 0.034, 0.02), (1.338, 0.036, 0.032, 0.45), (1.356, 0.039, 0.035, 0.95)]:
        row = []
        for k in range(15):
            a = math.radians(20.0 + 320.0 * k / 14)
            row.append(Vx((math.sin(a) * rx, y, -0.003 + math.cos(a) * rz), uv("lace", k / 14, fv), 1.0,
                          W("Neck", 0.4, "Chest", 0.6) if y < 1.33 else W("Neck")))
        collar.append(row)
    sheet(trim, collar, inside=(0.0, 1.337, -0.003))

    # ------------------------------------------------------------------ DRAPED CAPELET (hugs sloped shoulders & deltoids)
    # Follows the natural trapezius-to-deltoid slope rather than jutting out horizontally.
    n_c = 20

    def arm_wrap(s_sign: float, along: float, theta: float, clear: float) -> np.ndarray:
        ua, d = (UA_L, D_L) if s_sign > 0 else (UA_R, D_R)
        up = np.array([-d[1] * s_sign, d[0] * s_sign, 0.0])
        up /= np.linalg.norm(up)
        # Account for sculpted deltoid outer bulge (~0.046) so sleeve never clips through capelet
        r_arm = 0.046 - 0.016 * max(0.0, along)
        return ua + d * along + (up * math.cos(theta) + np.array([0.0, 0.0, 1.0]) * math.sin(theta)) * (r_arm + clear)

    #   level  base: (rx,  y,     rzf,   rzb)   arm wrap: (along, clearance)
    cape_levels = [
        (0.00, (0.043, 1.326, 0.036, 0.040), None),
        (0.32, (0.092, 1.302, 0.058, 0.060), (-0.025, 0.014)),
        (0.66, (0.137, 1.250, 0.103, 0.087), (0.022, 0.014)),
        (1.00, (0.164, 1.180, 0.150, 0.108), (0.075, 0.014)),
    ]
    cape = []
    for level, (rx, yb, rzf, rzb), wrap in cape_levels:
        row = []
        for k in range(n_c + 1):
            a = -math.pi + 2 * math.pi * k / n_c
            s_, c_ = math.sin(a), math.cos(a)
            fold = 1.0 + 0.022 * math.cos(8 * a) * level
            base = np.array([s_ * rx * fold, yb, -0.004 + c_ * (rzf if c_ >= 0 else rzb) * fold])
            w_ = W("Chest", 0.55, "Neck", 0.45) if level == 0.0 else W("Chest")
            if wrap is not None:
                side = s_
                ws = smooth(0.55, 0.94, abs(side))
                theta = math.atan2(c_, abs(side)) * 0.80
                pa = arm_wrap(1.0 if side > 0 else -1.0, wrap[0], theta, wrap[1])
                p = base + (pa - base) * ws
                arm = "UpperArm_L" if side > 0 else "UpperArm_R"
                sh = "Shoulder_L" if side > 0 else "Shoulder_R"
                arm_share = ws * (0.28 if level < 0.5 else (0.72 if level < 0.9 else 0.95))
                w_ = wlerp(wlerp(W("Chest"), W(sh), 0.55 * ws), W(arm), arm_share)
            else:
                p = base
            row.append(Vx(p, uv("cape", k / n_c, 0.02 + 0.95 * level), 1.0 - 0.12 * level, w_))
        cape.append(row)
    sheet(trim, cape, inside=(0.0, 1.20, 0.0))

    # ------------------------------------------------------------------ SIGNATURE IDENTITY:
    # 1) 3D Sculpted Gold Crescent-Astrolabe Clasp at left collarbone (x=+0.044, y=1.288, z=0.056)
    # 2) Asymmetric Flowing Celestial Mantle Stole draped from clasp over left shoulder down back-left!
    clasp_c = np.array([0.044, 1.288, 0.068])
    clasp_w = W("Chest", 0.7, "Shoulder_L", 0.3)
    # 3D volumetric crescent arc (8 segments, rectangular cross-section, mapped to gold!)
    c_rings = []
    for k in range(9):
        ang = math.radians(-115.0 + 230.0 * k / 8)
        t_rad = 1.0 - 0.55 * (abs(ang) / math.radians(115.0)) ** 1.6
        r_arc = 0.017
        center = clasp_c + np.array([math.cos(ang) * r_arc, math.sin(ang) * r_arc, 0.003])
        rad_dir = np.array([math.cos(ang), math.sin(ang), 0.0])
        z_dir = np.array([0.0, 0.0, 1.0])
        hw_r, hw_z = 0.0038 * t_rad, 0.0035 * t_rad
        ring = [
            Vx(center - rad_dir * hw_r - z_dir * hw_z, uv("brooch", 0.50, 0.14), 0.90, clasp_w),
            Vx(center + rad_dir * hw_r - z_dir * hw_z, uv("brooch", 0.50, 0.16), 1.05, clasp_w),
            Vx(center + rad_dir * hw_r + z_dir * hw_z, uv("brooch", 0.50, 0.18), 1.15, clasp_w),
            Vx(center - rad_dir * hw_r + z_dir * hw_z, uv("brooch", 0.50, 0.16), 1.05, clasp_w),
        ]
        ring.append(ring[0])
        c_rings.append(ring)
    tube(flat, c_rings)
    # Faceted violet star-gem nestled inside the crescent
    gem_c = clasp_c + np.array([0.002, 0.0, 0.005])
    gem_pts = [
        Vx(gem_c + np.array([0.0, 0.008, 0.0]), uv("brooch", 0.50, 0.42), 1.05, clasp_w),
        Vx(gem_c + np.array([0.007, 0.0, 0.0]), uv("brooch", 0.58, 0.50), 0.95, clasp_w),
        Vx(gem_c + np.array([0.0, -0.008, 0.0]), uv("brooch", 0.50, 0.58), 0.85, clasp_w),
        Vx(gem_c + np.array([-0.007, 0.0, 0.0]), uv("brooch", 0.42, 0.50), 0.95, clasp_w),
    ]
    gem_apex = Vx(gem_c + np.array([0.0, 0.0, 0.007]), uv("brooch", 0.50, 0.50), 1.15, clasp_w)
    for k in range(4):
        flat.tri(gem_pts[k], gem_pts[(k + 1) % 4], gem_apex)

    # Flowing Asymmetric Celestial Sash (curves cleanly OVER left shoulder and trails down back-left)
    sash_pts = [
        # (center_xyz, width, normal_dir, weights)
        (np.array([0.044, 1.288,  0.068]), 0.032, np.array([ 0.25,  0.25,  0.93]), W("Chest", 0.7, "Shoulder_L", 0.3)),
        (np.array([0.092, 1.304,  0.038]), 0.038, np.array([ 0.45,  0.65,  0.60]), W("Chest", 0.4, "Shoulder_L", 0.6)),
        (np.array([0.124, 1.286, -0.026]), 0.044, np.array([ 0.58,  0.52, -0.62]), W("Shoulder_L", 0.6, "Chest", 0.4)),
        (np.array([0.132, 1.225, -0.082]), 0.048, np.array([ 0.52,  0.22, -0.82]), W("Chest", 0.7, "Shoulder_L", 0.3)),
        (np.array([0.140, 1.130, -0.124]), 0.054, np.array([ 0.48,  0.08, -0.87]), W("Chest", 0.8, "Spine", 0.2)),
        (np.array([0.150, 1.020, -0.165]), 0.058, np.array([ 0.45,  0.05, -0.89]), W("Spine", 0.8, "Chest", 0.2)),
        (np.array([0.170, 0.910, -0.220]), 0.048, np.array([ 0.42,  0.04, -0.90]), W("Spine", 0.4, "Hips", 0.6)),
        (np.array([0.188, 0.835, -0.262]), 0.012, np.array([ 0.40,  0.04, -0.91]), W("Hips")),
    ]
    sash_grid = []
    for r, (c_pt, sw, n_dir, sw_w) in enumerate(sash_pts):
        fr = r / (len(sash_pts) - 1)
        n_d = n_dir / np.linalg.norm(n_dir)
        tang_y = (sash_pts[min(r + 1, len(sash_pts) - 1)][0] - sash_pts[max(r - 1, 0)][0])
        across = np.cross(tang_y, n_d)
        across = across / max(1e-6, np.linalg.norm(across))
        row = []
        for i, fu in enumerate((0.0, 0.5, 1.0)):
            bulge = 0.004 if i == 1 else -0.002
            p = c_pt + across * (sw * (fu - 0.5)) + n_d * bulge
            row.append(Vx(p, uv("cape", 0.1 + 0.8 * fu, 0.05 + 0.90 * fr), 1.0 - 0.14 * fr, sw_w))
        sash_grid.append(row)
    sheet(trim, sash_grid, inside=(0.0, 1.10, 0.0))

    # ------------------------------------------------------------------ SKIRT + PETTICOAT
    #          y      rx     rzf    rzb    leg-influence
    skirt_spec = [
        (1.000, 0.103, 0.077, 0.076, 0.00),
        (0.930, 0.190, 0.128, 0.162, 0.12),
        (0.830, 0.248, 0.174, 0.220, 0.42),
        (0.700, 0.265, 0.203, 0.240, 0.70),
        (0.540, 0.266, 0.220, 0.240, 0.90),
    ]
    n_s = 18

    def skirt_w(a: float, k_leg: float, x: float, rx: float) -> dict:
        f = x / rx
        wl = smooth(-0.30, 0.30, f)
        front = smooth(-0.4, 0.4, math.cos(a))
        return {"Hips": 1.0 - k_leg,
                "SkirtF_L": k_leg * wl * front, "SkirtF_R": k_leg * (1.0 - wl) * front,
                "SkirtB_L": k_leg * wl * (1.0 - front), "SkirtB_R": k_leg * (1.0 - wl) * (1.0 - front)}

    def skirt_ring(y, rx, rzf, rzb, k_leg, depth, scale=1.0, fv=0.0, region="skirt"):
        row = []
        for k in range(n_s + 1):
            a = -math.pi + 2 * math.pi * k / n_s
            s_, c_ = math.sin(a), math.cos(a)
            pleat = 1.0 + 0.04 * math.cos(12 * a) * depth
            r_x, r_z = rx * pleat * scale, (rzf if c_ >= 0 else rzb) * pleat * scale
            yy = y - 0.022 * depth * max(0.0, -c_)  # hem dips at the back
            p = (s_ * r_x, yy, c_ * r_z)
            shade = (0.86 + 0.14 * (0.5 + 0.5 * math.cos(12 * a))) if depth > 0 else 0.9
            row.append(Vx(p, uv(region, k / n_s, fv), shade, skirt_w(a, k_leg, p[0], rx * scale)))
        return row

    skirt = []
    for i, (y, rx, rzf, rzb, kl) in enumerate(skirt_spec):
        depth = smooth(1.0, 0.6, y)
        skirt.append(skirt_ring(y, rx, rzf, rzb, kl, depth, fv=0.93 * (1.0 - y) / 0.46))
    sheet(trim, skirt, inside=(0.0, 0.85, 0.0))

    def skirt_at(y):
        ys = [s[0] for s in skirt_spec][::-1]
        return [float(np.interp(y, ys, [s[i] for s in skirt_spec][::-1])) for i in range(1, 5)]

    pet = []
    for y, sc, fv in [(0.600, 0.955, 0.0), (0.495, 1.02, 0.97)]:
        rx, rzf, rzb, kl = skirt_at(max(y, 0.54))
        if y < 0.54:
            rx, rzf, rzb = rx * 1.0, rzf * 1.0, rzb * 1.0
        pet.append(skirt_ring(y, rx, rzf, rzb, kl, 1.0, scale=sc, fv=fv, region="lace"))
    sheet(trim, pet, inside=(0.0, 0.6, 0.0))

    # ------------------------------------------------------------------ LEGS + BOOTS
    def build_leg(s: float) -> None:
        side = "L" if s > 0 else "R"
        th, sh, ft = f"Thigh_{side}", f"Shin_{side}", f"Foot_{side}"
        x0 = s * 0.085
        #         y      r      zoff    weights
        spec = [
            (0.960, 0.076, 0.000, W("Hips", 0.6, th, 0.4)),
            (0.880, 0.080, 0.000, W("Hips", 0.25, th, 0.75)),
            (0.780, 0.076, 0.002, W(th)),
            (0.640, 0.067, 0.004, W(th)),
            (0.540, 0.062, 0.006, W(th, 0.85, sh, 0.15)),
            (0.490, 0.056, 0.008, W(th, 0.5, sh, 0.5)),
            (0.440, 0.060, 0.006, W(th, 0.12, sh, 0.88)),
            (0.400, 0.070, 0.004, W(sh)),
            (0.380, 0.067, 0.002, W(sh)),
            (0.260, 0.054, 0.000, W(sh)),
            (0.140, 0.036, 0.000, W(sh)),
            (0.095, 0.035, 0.000, W(sh, 0.5, ft, 0.5)),
        ]
        rings, cs = [], []
        n_l = 10
        for y, r, zo, w_ in spec:
            ring = []
            for k in range(n_l + 1):
                a = -math.pi + 2 * math.pi * k / n_l
                calf = 1.0 + 0.10 * max(0.0, -math.cos(a)) * smooth(0.44, 0.30, y) * smooth(0.14, 0.26, y)
                p = (x0 + math.sin(a) * r, y, zo + math.cos(a) * r * calf)
                ring.append(Vx(p, uv("leg", k / n_l, (0.96 - y) / 0.90), 0.86 + 0.14 * smooth(0.0, 0.5, y), w_))
            rings.append(ring)
            cs.append((x0, y, zo))
        tube(body, rings, cs)

        # boot foot (lofted forward from heel to toe)
        #          z       y_bot  y_top  half_w
        fspec = [
            (-0.042, 0.000, 0.082, 0.024),
            (-0.012, 0.000, 0.108, 0.031),
            (0.035, 0.014, 0.080, 0.035),
            (0.085, 0.008, 0.048, 0.034),
            (0.128, 0.006, 0.030, 0.022),
        ]
        frs, fcs = [], []
        for z, yb, yt, hw in fspec:
            ym = (yb + yt) * 0.5
            hw *= 1.15
            prof = [(-hw, yb), (hw, yb), (hw * 1.06, ym), (hw * 0.72, yt), (-hw * 0.72, yt), (-hw * 1.06, ym), (-hw, yb)]
            ring = []
            for k, (dx, yy) in enumerate(prof):
                w_ = W(ft) if not (z < 0.0 and yy > 0.09) else W(ft, 0.7, sh, 0.3)
                ring.append(Vx((x0 + dx, yy, z), uv("foot", k / 6.0, 0.2 + 0.7 * (1.0 - yy / 0.11)), 0.9, w_))
            frs.append(ring)
            fcs.append((x0, ym, z))
        tube(body, frs, fcs)
        heel = Vx((x0, 0.05, -0.046), uv("foot", 0.5, 0.5), 0.8, W(ft))
        fan(body, frs[0], heel, (x0, 0.05, 0.0))
        toe = Vx((x0, 0.016, 0.142), uv("foot", 0.5, 0.6), 1.0, W(ft))
        fan(body, frs[-1], toe, (x0, 0.02, 0.09))

    build_leg(+1.0)
    build_leg(-1.0)

    # ------------------------------------------------------------------ ARMS, CUFFS, HANDS
    zf = np.array([0.0, 0.0, 1.0])

    def build_arm(s: float) -> None:
        side = "L" if s > 0 else "R"
        ua, d, el, wr = (UA_L, D_L, EL_L, WR_L) if s > 0 else (UA_R, D_R, EL_R, WR_R)
        nrm = s * np.cross(d, zf)  # palm side (down / inward)
        nrm /= np.linalg.norm(nrm)
        b1, b2 = zf, nrm
        SH, UA, FA, HD = f"Shoulder_{side}", f"UpperArm_{side}", f"Forearm_{side}", f"Hand_{side}"
        spec = [
            (-0.042, 0.032, W("Chest", 0.6, SH, 0.4)),
            (-0.015, 0.039, W(SH, 0.45, UA, 0.55)),
            (0.022,  0.041, W(SH, 0.15, UA, 0.85)),
            (0.068,  0.037, W(UA)),
            (0.145,  0.034, W(UA)),
            (0.215,  0.030, W(UA, 0.85, FA, 0.15)),
            (0.255,  0.029, W(UA, 0.50, FA, 0.50)),
            (0.305,  0.030, W(UA, 0.15, FA, 0.85)),
            (0.415,  0.027, W(FA)),
            (0.470,  0.023, W(FA, 0.8, HD, 0.2)),
        ]
        rings, cs = [], []
        n_a = 10
        for dist, r, w_ in spec:
            c = ua + d * dist
            # Anatomical deltoid contour: rounded outer cap, tucked armpit medial side
            delt = smooth(-0.042, 0.015, dist) * (1.0 - smooth(0.025, 0.090, dist))
            ring = []
            for k in range(n_a + 1):
                a = 2 * math.pi * k / n_a
                sa = math.sin(a)  # <0 = outer deltoid, >0 = medial/armpit
                r_anat = r * (1.0 + 0.12 * delt * max(0.0, -sa) - 0.14 * delt * max(0.0, sa))
                p = c + (b1 * math.cos(a) + b2 * sa) * r_anat
                ring.append(Vx(p, uv("sleeve", k / n_a, 0.14 + 0.74 * max(0.0, dist) / 0.470), 0.90 + 0.06 * max(0.0, -sa) * delt, w_))
            rings.append(ring)
            cs.append(c)
        tube(body, rings, cs)
        fan(body, rings[0], Vx(ua - d * 0.055, uv("sleeve", 0.5, 0.0), 0.7, W("Chest", 0.6, SH, 0.4)), ua)

        # bell cuff (lace)
        cuff = []
        for dist, r, fv in [(0.405, 0.031, 0.02), (0.500, 0.050, 0.97)]:
            c = ua + d * dist
            row = []
            for k in range(13):
                a = 2 * math.pi * k / 12
                p = c + (b1 * math.cos(a) + b2 * math.sin(a)) * r
                row.append(Vx(p, uv("lace", k / 12, fv), 1.0, W(FA)))
            cuff.append(row)
        sheet(trim, cuff, inside=ua + d * 0.45)

        # hand: palm + 4 fingers + thumb
        def hp(df, ds, dn):
            return wr + d * df + zf * ds + nrm * dn

        palm = []
        pcs = []
        for df, hw, ht, w_ in [(-0.010, 0.017, 0.011, W(FA, 0.3, HD, 0.7)), (0.030, 0.022, 0.011, W(HD)), (0.068, 0.023, 0.009, W(HD))]:
            ring = []
            for k in range(9):
                a = 2 * math.pi * k / 8
                ring.append(Vx(hp(df, math.cos(a) * hw, math.sin(a) * ht), uv("skin", k / 8, 0.3 + df * 4), 0.95, w_))
            palm.append(ring)
            pcs.append(hp(df, 0, 0))
        tube(body, palm, pcs)
        fan(body, palm[-1], Vx(hp(0.074, 0, 0), uv("skin", 0.5, 0.6), 0.9, W(HD)), hp(0.05, 0, 0))

        hw_ = W(HD)
        for ds, ln in [(0.0165, 0.050), (0.0055, 0.056), (-0.0055, 0.052), (-0.0165, 0.042)]:
            pts = [hp(0.064, ds, 0.0), hp(0.064 + ln * 0.55, ds * 1.05, 0.007), hp(0.064 + ln, ds * 1.08, 0.017)]
            rads = [0.0055, 0.0050, 0.0042]
            frings = []
            for c, r in zip(pts, rads):
                ring = []
                for k in range(5):
                    a = 2 * math.pi * k / 4 + math.pi / 4
                    ring.append(Vx(c + (zf * math.cos(a) + nrm * math.sin(a)) * r, uv("skin", k / 4, 0.5), 0.95, hw_))
                frings.append(ring)
            tube(body, frings, pts)
            tip = pts[2] + (pts[2] - pts[1]) / np.linalg.norm(pts[2] - pts[1]) * 0.005
            fan(body, frings[-1], Vx(tip, uv("skin", 0.5, 0.8), 1.0, hw_), pts[2] - (pts[2] - pts[1]) * 0.3)
        tpts = [hp(0.018, 0.019, 0.004), hp(0.040, 0.032, 0.010), hp(0.058, 0.038, 0.017)]
        trings = []
        for c, r in zip(tpts, [0.0070, 0.0058, 0.0048]):
            ring = []
            for k in range(5):
                a = 2 * math.pi * k / 4 + math.pi / 4
                ring.append(Vx(c + (d * math.cos(a) * 0.4 + zf * math.cos(a) * 0.6 + nrm * math.sin(a)) * r, uv("skin", k / 4, 0.5), 0.95, hw_))
            trings.append(ring)
        tube(body, trings, tpts)
        ttip = tpts[2] + (tpts[2] - tpts[1]) / np.linalg.norm(tpts[2] - tpts[1]) * 0.006
        fan(body, trings[-1], Vx(ttip, uv("skin", 0.5, 0.8), 1.0, hw_), tpts[1])

    build_arm(+1.0)
    build_arm(-1.0)

    # ------------------------------------------------------------------ TOME on the left hip
    tw = W("Tome")
    cx, cy, cz = 0.236, 0.905, 0.035
    hx, hy, hz = 0.015, 0.060, 0.046
    yaw = math.radians(-18.0)
    roll = math.radians(6.0)

    def xf(lx, ly, lz):
        x1 = lx * math.cos(roll) - ly * math.sin(roll)
        y1 = lx * math.sin(roll) + ly * math.cos(roll)
        x2 = x1 * math.cos(yaw) + lz * math.sin(yaw)
        z2 = -x1 * math.sin(yaw) + lz * math.cos(yaw)
        return (cx + x2, cy + y1, cz + z2)

    def box_face(pts, reg, br, u_rng=(0.0, 1.0)):
        uvs = [uv(reg, u_rng[0], 1), uv(reg, u_rng[1], 1), uv(reg, u_rng[1], 0), uv(reg, u_rng[0], 0)]
        vs = [Vx(xf(*p), q, br, tw) for p, q in zip(pts, uvs)]
        flat.quad(vs[0], vs[1], vs[2], vs[3], inside=(cx, cy, cz))

    box_face([(hx, -hy, hz), (hx, -hy, -hz), (hx, hy, -hz), (hx, hy, hz)], "tome_cover", 1.0)          # outer cover
    box_face([(-hx, -hy, -hz), (-hx, -hy, hz), (-hx, hy, hz), (-hx, hy, -hz)], "tome_cover", 0.8)       # inner cover
    box_face([(-hx, -hy, hz), (hx, -hy, hz), (hx, hy, hz), (-hx, hy, hz)], "tome_cover", 0.9, (0.0, 0.14))  # spine (front)
    box_face([(hx, -hy, -hz), (-hx, -hy, -hz), (-hx, hy, -hz), (hx, hy, -hz)], "tome_pages", 0.85)      # fore-edge
    box_face([(-hx, hy, hz), (hx, hy, hz), (hx, hy, -hz), (-hx, hy, -hz)], "tome_pages", 1.0)           # top
    box_face([(-hx, -hy, -hz), (hx, -hy, -hz), (hx, -hy, hz), (-hx, -hy, hz)], "tome_pages", 0.7)       # bottom
    # little gold strap tying the tome to the belt
    s0 = np.array(xf(0.0, hy, 0.0))
    strap = [Vx(s0 + [-0.004, 0, -0.006], uv("bodice", 0.40, 0.62), 1.0, tw), Vx(s0 + [-0.004, 0, 0.006], uv("bodice", 0.42, 0.62), 1.0, tw),
             Vx(np.array([0.112, 1.005, 0.064]), uv("bodice", 0.42, 0.64), 1.0, W("Hips")), Vx(np.array([0.110, 1.005, 0.051]), uv("bodice", 0.40, 0.64), 1.0, W("Hips"))]
    trim.quad(strap[0], strap[1], strap[2], strap[3])

    return [pack(body), pack(flat), pack(trim)]


# =============================================================================
# QUATERNION HELPERS (glTF order x, y, z, w)
# =============================================================================
def qaxis(axis, deg: float) -> np.ndarray:
    ax = np.asarray(axis, dtype=np.float64)
    ax = ax / np.linalg.norm(ax)
    h = math.radians(deg) * 0.5
    return np.array([ax[0] * math.sin(h), ax[1] * math.sin(h), ax[2] * math.sin(h), math.cos(h)])


def qmul(*qs) -> np.ndarray:
    out = np.array([0.0, 0.0, 0.0, 1.0])
    for q in qs:
        x1, y1, z1, w1 = out
        x2, y2, z2, w2 = q
        out = np.array([
            w1 * x2 + x1 * w2 + y1 * z2 - z1 * y2,
            w1 * y2 - x1 * z2 + y1 * w2 + z1 * x2,
            w1 * z2 + x1 * y2 - y1 * x2 + z1 * w2,
            w1 * w2 - x1 * x2 - y1 * y2 - z1 * z2,
        ])
    return out


X, Y, Z = (1, 0, 0), (0, 1, 0), (0, 0, 1)
BEND_L = np.cross(D_L, [0, 0, 1])  # positive rotation bends the forearm forward
BEND_R = np.cross(D_R, [0, 0, 1])
ARM_DOWN = 21.0
# Coppia (gli stessi numeri stanno in build_knight.py e in scripts/couple.gd)
HOLD_SEP = 0.62                     # mano nella mano: metri tra lei e il cavaliere, alla sua destra
KNIGHT_HOLD_X, HOLD_Y, HOLD_Z = 0.30, 0.88, 0.14   # dove il cavaliere tiene la sinistra
HUG_SEP = 0.30                      # abbraccio: metri tra i due, uno davanti all'altra
HUG_HAND_X, HUG_HAND_Y, HUG_HAND_Z = 0.17, 1.10, 0.08   # le mani di lei sui fianchi di lui, oltre il suo centro


def arm_pose(side: str, down: float = ARM_DOWN, swing: float = 0.0, elbow: float = 12.0, twist: float = 0.0):
    """UpperArm / Forearm local rotations. swing>0 = forward, elbow>0 = bend forward."""
    s = 1.0 if side == "L" else -1.0
    ua = qmul(qaxis(X, -swing), qaxis(Z, -s * down), qaxis(D_L if s > 0 else D_R, twist))
    fa = qaxis(BEND_L if s > 0 else BEND_R, elbow)
    return ua, fa


# ---- IK delle braccia: si dice dove va la mano (spazio modello), il gomito segue il polo
def qrot(q, v) -> np.ndarray:
    u = np.array(q[:3])
    v = np.asarray(v, dtype=np.float64)
    return v + 2.0 * np.cross(u, np.cross(u, v) + q[3] * v)


def qinv(q) -> np.ndarray:
    return np.array([-q[0], -q[1], -q[2], q[3]])


def mat_to_q(m) -> np.ndarray:
    tr = m[0, 0] + m[1, 1] + m[2, 2]
    if tr > 0.0:
        s = math.sqrt(tr + 1.0) * 2.0
        q = [(m[2, 1] - m[1, 2]) / s, (m[0, 2] - m[2, 0]) / s, (m[1, 0] - m[0, 1]) / s, 0.25 * s]
    elif m[0, 0] > m[1, 1] and m[0, 0] > m[2, 2]:
        s = math.sqrt(1.0 + m[0, 0] - m[1, 1] - m[2, 2]) * 2.0
        q = [0.25 * s, (m[0, 1] + m[1, 0]) / s, (m[0, 2] + m[2, 0]) / s, (m[2, 1] - m[1, 2]) / s]
    elif m[1, 1] > m[2, 2]:
        s = math.sqrt(1.0 + m[1, 1] - m[0, 0] - m[2, 2]) * 2.0
        q = [(m[0, 1] + m[1, 0]) / s, 0.25 * s, (m[1, 2] + m[2, 1]) / s, (m[0, 2] - m[2, 0]) / s]
    else:
        s = math.sqrt(1.0 + m[2, 2] - m[0, 0] - m[1, 1]) * 2.0
        q = [(m[0, 2] + m[2, 0]) / s, (m[1, 2] + m[2, 1]) / s, 0.25 * s, (m[1, 0] - m[0, 1]) / s]
    q = np.array(q)
    return q / np.linalg.norm(q)


def unit(v) -> np.ndarray:
    v = np.asarray(v, dtype=np.float64)
    return v / max(1e-9, float(np.linalg.norm(v)))


def fk(rot: dict, hips_pos=None):
    """Rotazioni e posizioni nel mondo del modello, dalle rotazioni locali di una posa."""
    wq, wp = {}, {}
    for name, parent, rest in JOINTS:
        local = rot.get(name, np.array([0.0, 0.0, 0.0, 1.0]))
        if parent < 0:
            wq[name], wp[name] = local, np.array(rest)
            continue
        pn = JOINTS[parent][0]
        if name == "Hips" and hips_pos is not None:
            wp[name] = np.asarray(hips_pos, dtype=np.float64)
        else:
            wp[name] = wp[pn] + qrot(wq[pn], np.array(rest) - np.array(JOINTS[parent][2]))
        wq[name] = qmul(wq[pn], local)
    return wq, wp


def arm_ik(rot: dict, side: str, target, pole, hips_pos=None) -> None:
    """Aggiunge a rot le rotazioni di braccio e avambraccio che portano il polso su target."""
    wq, wp = fk(rot, hips_pos)
    start = wp[f"UpperArm_{side}"]
    target = np.asarray(target, dtype=np.float64)
    d = target - start
    dist = float(np.clip(np.linalg.norm(d), abs(UA_LEN - FA_LEN) + 1e-3, UA_LEN + FA_LEN - 1e-4))
    u_line = unit(d)
    p = unit(np.asarray(pole, dtype=np.float64) - u_line * np.dot(pole, u_line))
    a = (UA_LEN ** 2 - FA_LEN ** 2 + dist ** 2) / (2.0 * dist)
    elbow = start + u_line * a + p * math.sqrt(max(0.0, UA_LEN ** 2 - a * a))
    wrist = start + u_line * dist
    u = unit(elbow - start)
    v = unit(wrist - elbow)
    w = v - u * np.dot(v, u)
    w = unit(w) if np.linalg.norm(w) > 1e-4 else unit(np.cross(u, p))
    bind_d = D_L if side == "L" else D_R
    bind = np.column_stack([bind_d, [0.0, 0.0, 1.0], np.cross(bind_d, [0.0, 0.0, 1.0])])
    posed = np.column_stack([u, w, np.cross(u, w)])
    world = mat_to_q(posed @ bind.T)
    rot[f"UpperArm_{side}"] = qmul(qinv(wq[f"Shoulder_{side}"]), world)
    rot[f"Forearm_{side}"] = qaxis(BEND_L if side == "L" else BEND_R, math.degrees(math.acos(float(np.clip(np.dot(u, v), -1.0, 1.0)))))


# =============================================================================
# CLIPS
# =============================================================================
def blink(p: float, centers) -> int:
    for c in centers:
        d = abs(p - c)
        if d < 0.018:
            return 2
        if d < 0.040:
            return 1
    return 0


def make_clips():
    TAU = 2 * math.pi
    rest_hips = np.array(JOINTS[J_IDX["Hips"]][2])
    clips = []

    # ---- Idle: relaxed arms, breathing, weight shift, hair sway, blink
    def idle_rot(p):
        ph = p * TAU
        uaL, faL = arm_pose("L", ARM_DOWN + 1.5 * math.sin(ph), 2.0 * math.sin(ph + 0.4), 14 + 2 * math.sin(ph))
        uaR, faR = arm_pose("R", ARM_DOWN + 1.5 * math.sin(ph + 0.3), -2.0 * math.sin(ph + 0.4), 16 + 2 * math.sin(ph + 0.6))
        return {
            "Hips": qaxis(Z, 1.6 * math.sin(ph)),
            "Spine": qaxis(Z, -1.2 * math.sin(ph)),
            "Chest": qmul(qaxis(X, -1.4 * math.sin(2 * ph)), qaxis(Y, 1.5 * math.sin(ph))),
            "Neck": qaxis(X, 1.0 * math.sin(ph + 1.0)),
            "Head": qmul(qaxis(Y, 4.0 * math.sin(ph + 0.6)), qaxis(Z, -2.0 * math.sin(ph)), qaxis(X, 2.0)),
            "HairBack_1": qaxis(X, 2.5 * math.sin(ph - 0.8)),
            "HairBack_2": qaxis(X, 3.5 * math.sin(ph - 1.6)),
            "UpperArm_L": uaL, "Forearm_L": faL, "UpperArm_R": uaR, "Forearm_R": faR,
            "Thigh_L": qaxis(Z, -1.6 * math.sin(ph)), "Thigh_R": qaxis(Z, -1.6 * math.sin(ph)),
            "Foot_L": qaxis(Z, 1.6 * math.sin(ph)), "Foot_R": qaxis(Z, 1.6 * math.sin(ph)),
            "Tome": qaxis(Z, 2.0 * math.sin(ph - 0.5)),
        }

    clips.append(dict(name="Idle", duration=4.0, keys=41, rot=idle_rot, trans=None,
                      mouth=lambda p: 0, eyes=lambda p: blink(p, (0.30, 0.82))))

    # ---- Walk: in-place cycle with knee flex, foot roll, arm swing, hip bob & twist
    def walk_rot(p):
        ph = p * TAU
        out = {}
        for side, off in (("L", 0.0), ("R", math.pi)):
            A = 30.0 * math.sin(ph + off)
            K = 6.0 + 50.0 * max(0.0, math.cos(ph + off)) ** 2
            out[f"Thigh_{side}"] = qaxis(X, -A)
            out[f"Shin_{side}"] = qaxis(X, K)
            out[f"Foot_{side}"] = qaxis(X, 0.8 * (A - K) + 8.0 * max(0.0, -math.sin(ph + off)))
            ua, fa = arm_pose(side, ARM_DOWN + 2.0, -0.65 * A, 18.0 + 10.0 * max(0.0, -A / 30.0))
            out[f"UpperArm_{side}"] = ua
            out[f"Forearm_{side}"] = fa
        out["Hips"] = qmul(qaxis(Y, -6.0 * math.sin(ph)), qaxis(Z, 2.5 * math.sin(ph)))
        out["Spine"] = qaxis(Y, 3.0 * math.sin(ph))
        out["Chest"] = qmul(qaxis(Y, 5.0 * math.sin(ph)), qaxis(X, 3.0))
        out["Head"] = qmul(qaxis(Y, -2.0 * math.sin(ph)), qaxis(Z, -1.5 * math.sin(ph)))
        out["HairBack_1"] = qaxis(X, 6.0 + 3.0 * math.sin(2 * ph - 1.0))
        out["HairBack_2"] = qaxis(X, 6.0 + 4.0 * math.sin(2 * ph - 1.8))
        out["Tome"] = qmul(qaxis(X, 8.0 * math.sin(ph - 0.6)), qaxis(Z, 4.0))
        return out

    def walk_trans(p):
        ph = p * TAU
        return {"Hips": rest_hips + np.array([0.012 * math.sin(ph), -0.065 * (1 - math.cos(2 * ph)) / 2, 0.0])}

    clips.append(dict(name="Walk", duration=1.1, keys=45, rot=walk_rot, trans=walk_trans,
                      mouth=lambda p: 0, eyes=lambda p: blink(p, (0.6,))))

    # ---- Run: forward lean, energetic stride, bent-elbow arm pump, streaming hair
    def run_rot(p):
        ph = p * TAU
        out = {}
        for side, off in (("L", 0.0), ("R", math.pi)):
            A = 46.0 * math.sin(ph + off)
            K = 14.0 + 82.0 * max(0.0, math.cos(ph + off)) ** 2
            out[f"Thigh_{side}"] = qaxis(X, -A)
            out[f"Shin_{side}"] = qaxis(X, K)
            out[f"Foot_{side}"] = qaxis(X, 0.65 * (A - K) + 14.0 * max(0.0, -math.sin(ph + off)))
            ua, fa = arm_pose(side, ARM_DOWN + 4.0, -1.0 * A + 12.0, 74.0 + 18.0 * max(0.0, -A / 46.0))
            out[f"UpperArm_{side}"] = ua
            out[f"Forearm_{side}"] = fa
        out["Hips"] = qmul(qaxis(Y, -11.0 * math.sin(ph)), qaxis(Z, 3.8 * math.sin(ph)), qaxis(X, 7.0))
        out["Spine"] = qmul(qaxis(Y, 5.5 * math.sin(ph)), qaxis(X, 7.0))
        out["Chest"] = qmul(qaxis(Y, 9.0 * math.sin(ph)), qaxis(X, 11.0))
        out["Neck"] = qaxis(X, -6.5)
        out["Head"] = qmul(qaxis(Y, -4.5 * math.sin(ph)), qaxis(Z, -2.5 * math.sin(ph)), qaxis(X, -8.5))
        out["HairBack_1"] = qaxis(X, 24.0 + 6.0 * math.sin(2 * ph - 0.8))
        out["HairBack_2"] = qaxis(X, 22.0 + 8.0 * math.sin(2 * ph - 1.5))
        out["Tome"] = qmul(qaxis(X, 16.0 * math.sin(ph - 0.5)), qaxis(Z, 12.0))
        return out

    def run_trans(p):
        ph = p * TAU
        return {"Hips": rest_hips + np.array([0.020 * math.sin(ph), 0.005 - 0.060 * (1 - math.cos(2 * ph)) / 2, 0.0])}

    clips.append(dict(name="Run", duration=0.62, keys=37, rot=run_rot, trans=run_trans,
                      mouth=lambda p: 0, eyes=lambda p: blink(p, (0.5,))))

    # ---- Jump: buoyant mid-air leap pose with arms for balance & floating hair
    def jump_rot(p):
        ph = p * TAU
        uaL, faL = arm_pose("L", 16.0 + 3.0 * math.sin(ph), 18.0, 28.0)
        uaR, faR = arm_pose("R", 16.0 - 3.0 * math.sin(ph), -8.0, 32.0)
        return {
            "Hips": qaxis(X, -4.0),
            "Spine": qaxis(X, 3.0),
            "Chest": qaxis(X, -5.0 + 2.0 * math.sin(ph)),
            "Head": qmul(qaxis(X, -6.0), qaxis(Z, 2.5 * math.sin(ph))),
            "UpperArm_L": uaL, "Forearm_L": faL,
            "UpperArm_R": uaR, "Forearm_R": faR,
            "Thigh_L": qaxis(X, -38.0 + 4.0 * math.sin(ph)),
            "Shin_L": qaxis(X, 58.0 + 5.0 * math.sin(ph)),
            "Foot_L": qaxis(X, 18.0),
            "Thigh_R": qaxis(X, 16.0 - 4.0 * math.sin(ph)),
            "Shin_R": qaxis(X, 24.0),
            "Foot_R": qaxis(X, 22.0),
            "HairBack_1": qaxis(X, 22.0 + 4.0 * math.sin(ph)),
            "HairBack_2": qaxis(X, 20.0 + 5.0 * math.sin(ph - 0.7)),
            "Tome": qmul(qaxis(X, 12.0), qaxis(Z, 12.0 + 4.0 * math.sin(ph))),
        }

    clips.append(dict(name="Jump", duration=0.8, keys=25, rot=jump_rot, trans=None,
                      mouth=lambda p: 1, eyes=lambda p: 0))

    # ---- Talk: explaining gesture with the right hand + flipbook lip-sync
    talk_seq = [0, 1, 2, 1, 3, 2, 1, 0, 1, 2, 3, 1, 2, 1, 0, 1, 2, 3, 2, 1, 0, 0]

    def talk_rot(p):
        ph = p * TAU
        uaL, faL = arm_pose("L", ARM_DOWN, 4.0, 22.0)
        uaR, faR = arm_pose("R", 26.0 + 4 * math.sin(ph), 22.0 + 8.0 * math.sin(ph), 72.0 + 14.0 * math.sin(2 * ph))
        return {
            "Chest": qmul(qaxis(Y, -5.0 + 3.0 * math.sin(ph)), qaxis(X, 1.5 * math.sin(2 * ph))),
            "Head": qmul(qaxis(X, 3.0 * math.sin(2 * ph)), qaxis(Y, -6.0 + 6.0 * math.sin(ph)), qaxis(Z, 4.0 * math.sin(ph + 0.4))),
            "UpperArm_L": uaL, "Forearm_L": faL, "UpperArm_R": uaR, "Forearm_R": faR,
            "Hand_R": qmul(qaxis(D_R, 50.0 + 20 * math.sin(ph)), qaxis(Z, 10.0 * math.sin(2 * ph))),
            "HairBack_1": qaxis(X, 2.0 * math.sin(ph - 0.8)),
            "HairBack_2": qaxis(X, 3.0 * math.sin(ph - 1.6)),
        }

    clips.append(dict(name="Talk", duration=2.4, keys=49, rot=talk_rot, trans=None,
                      mouth=lambda p: talk_seq[min(len(talk_seq) - 1, int(p * len(talk_seq)))],
                      eyes=lambda p: blink(p, (0.55,))))

    # ---- Wave: cheerful greeting with the right hand
    def wave_rot(p):
        ph = p * TAU
        uaL, faL = arm_pose("L", ARM_DOWN, 0.0, 16.0)
        uaR = qmul(qaxis(X, -12.0), qaxis(Z, -88.0))
        return {
            "Chest": qmul(qaxis(Z, 3.0), qaxis(Y, -4.0)),
            "Head": qmul(qaxis(Z, 7.0 + 2.0 * math.sin(ph)), qaxis(X, 2.0), qaxis(Y, -4.0)),
            "UpperArm_L": uaL, "Forearm_L": faL,
            "UpperArm_R": uaR,
            "Forearm_R": qaxis(Z, -42.0 + 22.0 * math.sin(2 * ph)),
            "Hand_R": qmul(qaxis(D_R, 90.0), qaxis(Z, 8.0 * math.sin(2 * ph - 0.6))),
            "HairBack_1": qaxis(Z, 2.0 * math.sin(2 * ph - 0.8)),
            "Hips": qaxis(Z, -1.5),
        }

    clips.append(dict(name="Wave", duration=2.0, keys=41, rot=wave_rot, trans=None,
                      mouth=lambda p: 2 if (p % 0.5) < 0.38 else 0,
                      eyes=lambda p: 3 if 0.15 < p < 0.85 else blink(p, (0.95,))))

    # ---- Summon: channeling a magic circle in front with arcane wind & floating Tome
    def summon_rot(p):
        ph = p * TAU
        uaL, faL = arm_pose("L", 24.0, 48.0 + 3.0 * math.cos(ph), 52.0 + 4.0 * math.sin(ph), twist=-16.0)
        uaR, faR = arm_pose("R", 22.0, 76.0 + 4.0 * math.sin(ph), 20.0 - 4.0 * math.sin(ph), twist=14.0)
        return {
            "Hips": qmul(qaxis(Y, 6.0), qaxis(X, 2.0)),
            "Spine": qmul(qaxis(Y, -4.0), qaxis(X, 4.0)),
            "Chest": qmul(qaxis(Y, -6.0), qaxis(X, 6.0 + 1.5 * math.sin(2 * ph))),
            "Neck": qaxis(X, -3.0),
            "Head": qmul(qaxis(X, -4.0), qaxis(Y, 3.0), qaxis(Z, 2.0 * math.sin(ph))),
            "UpperArm_L": uaL, "Forearm_L": faL,
            "UpperArm_R": uaR, "Forearm_R": faR,
            "Hand_R": qaxis(D_R, 40.0 + 12.0 * math.sin(ph)),
            "Thigh_L": qaxis(X, -8.0), "Shin_L": qaxis(X, 14.0), "Foot_L": qaxis(X, -6.0),
            "Thigh_R": qaxis(X, 6.0), "Shin_R": qaxis(X, 10.0), "Foot_R": qaxis(X, -12.0),
            "HairBack_1": qaxis(X, 16.0 + 5.0 * math.sin(2 * ph)),
            "HairBack_2": qaxis(X, 18.0 + 7.0 * math.sin(2 * ph - 0.7)),
            "Tome": qmul(qaxis(X, -12.0 + 5.0 * math.sin(ph)), qaxis(Z, 18.0 + 4.0 * math.cos(ph))),
        }

    clips.append(dict(name="Summon", duration=1.6, keys=33, rot=summon_rot, trans=lambda p: {"Hips": rest_hips + np.array([0.0, -0.008, 0.0])},
                      mouth=lambda p: 1 if int(p * 8) % 2 == 0 else 2,
                      eyes=lambda p: blink(p, (0.75,))))

    def summon_walk_rot(p):
        out = summon_rot(p)
        legs = walk_rot(p)
        for name in ("Hips", "Thigh_L", "Shin_L", "Foot_L", "Thigh_R", "Shin_R", "Foot_R"):
            out[name] = legs[name]
        return out

    clips.append(dict(name="SummonWalk", duration=1.1, keys=45, rot=summon_walk_rot, trans=walk_trans,
                      mouth=lambda p: 1 if int(p * 6) % 2 == 0 else 2,
                      eyes=lambda p: blink(p, (0.75,))))

    # ---- Pose: seduta, accovacciata, inchino
    def legs(thigh: float, knee: float, spread: float = 0.0) -> dict:
        """thigh = coscia in avanti, knee = piega del ginocchio; il piede resta piatto."""
        out = {}
        for side, s in (("L", 1.0), ("R", -1.0)):
            out[f"Thigh_{side}"] = qmul(qaxis(Z, s * spread), qaxis(X, -thigh))
            out[f"Shin_{side}"] = qaxis(X, knee)
            out[f"Foot_{side}"] = qaxis(X, thigh - knee)
        return out

    def hips_at(y: float, z: float = 0.0):
        return lambda p: {"Hips": np.array([0.0, y + 0.004 * math.sin(p * TAU), z])}

    def pose(p, thigh, knee, lean, head, arm_l, arm_r, hair=4.0, spread=0.0, skirt=None):
        breath = math.sin(p * TAU)
        uaL, faL = arm_pose("L", *arm_l)
        uaR, faR = arm_pose("R", *arm_r)
        out = legs(thigh, knee, spread)
        if skirt is not None:  # (angolo davanti, angolo dietro)
            for name in SKIRT_BONES:
                out[name] = qaxis(X, -(skirt[0] if "F_" in name else skirt[1]))
        out.update({
            "Spine": qaxis(X, lean * 0.55), "Chest": qaxis(X, lean * 0.45 + 1.2 * breath),
            "Head": qmul(qaxis(X, head), qaxis(Y, 4.0 * math.sin(p * TAU + 0.8))),
            "UpperArm_L": uaL, "Forearm_L": faL, "UpperArm_R": uaR, "Forearm_R": faR,
            "HairBack_1": qaxis(X, hair + 1.5 * breath), "HairBack_2": qaxis(X, hair + 2.0 * math.sin(p * TAU - 0.9)),
        })
        return out

    def sit_rot(p):
        return pose(p, 86.0, 86.0, 3.0, 2.0, (12.0, 24.0, 42.0), (12.0, 24.0, 42.0), skirt=(84.0, 14.0))

    def drink_rot(p):
        sip = smooth(0.20, 0.38, p) * (1.0 - smooth(0.62, 0.80, p))  # tazza su, sorso, giù
        out = pose(p, 86.0, 86.0, 3.0, 4.0 - 14.0 * sip, (12.0, 24.0, 42.0),
                   (12.0 + 17.0 * sip, 30.0 + 45.0 * sip, 50.0 + 81.0 * sip), skirt=(84.0, 14.0))
        # ruotando il polso la mano arriva davanti alla bocca
        uaR, _ = arm_pose("R", 12.0 + 17.0 * sip, 30.0 + 45.0 * sip, 50.0 + 81.0 * sip, twist=-35.0 * sip)
        out["UpperArm_R"] = uaR
        out["Hand_R"] = qaxis(D_R, 60.0)
        return out

    def sit_ground_rot(p):
        return pose(p, 94.0, 12.0, -10.0, 6.0, (30.0, -24.0, 8.0), (30.0, -24.0, 8.0), hair=8.0, skirt=(92.0, 58.0))

    def crouch_rot(p):
        return pose(p, 75.0, 135.0, 24.0, 6.0, (14.0, 30.0, 40.0), (8.0, 52.0 + 4.0 * math.sin(p * TAU), 18.0), hair=-6.0, skirt=(74.0, 16.0))

    def bow_rot(p):
        out = pose(p, 0.0, 0.0, 34.0, 12.0, (26.0, -8.0, 14.0), (16.0, 28.0, 108.0), hair=-12.0)
        return out

    closed = lambda p: 2
    flat_skirt = {"Sit": (0.52, 0.85), "Drink": (0.52, 0.85), "SitGround": (0.50, 0.60), "Crouch": (0.60, 0.80)}

    for name, rot, trans, dur, eyes in (
        ("Sit", sit_rot, hips_at(0.53), 4.0, lambda p: blink(p, (0.4,))),
        ("Drink", drink_rot, hips_at(0.53), 4.4, lambda p: 3 if 0.34 < p < 0.68 else blink(p, (0.9,))),
        ("SitGround", sit_ground_rot, hips_at(0.14), 4.0, lambda p: blink(p, (0.3, 0.75))),
        ("Crouch", crouch_rot, hips_at(0.404), 3.0, lambda p: blink(p, (0.6,))),
        ("Bow", bow_rot, hips_at(0.90), 3.0, closed),
    ):
        clips.append(dict(name=name, duration=dur, keys=45, rot=rot, trans=trans, mouth=lambda p: 0, eyes=eyes,
                          skirt_depth=flat_skirt.get(name)))

    # ---- Cast: releasing the spell forward from the magic circle
    def cast_rot(p):
        # Quick recoil -> snap forward thrust -> settle
        if p < 0.25:
            k = p / 0.25
            swing_r = 76.0 - 24.0 * math.sin(k * math.pi * 0.5)
            elbow_r = 22.0 + 38.0 * k
            chest_y = -10.0 * k
            chest_x = -4.0 * k
        elif p < 0.55:
            k = smooth(0.25, 0.55, p)
            swing_r = 52.0 + 44.0 * k
            elbow_r = 60.0 - 54.0 * k
            chest_y = -10.0 + 22.0 * k
            chest_x = -4.0 + 14.0 * k
        else:
            k = smooth(0.55, 1.0, p)
            swing_r = 96.0 - 20.0 * k
            elbow_r = 6.0 + 16.0 * k
            chest_y = 12.0 - 12.0 * k
            chest_x = 10.0 - 6.0 * k
        uaL, faL = arm_pose("L", 26.0, 34.0, 44.0, twist=-10.0)
        uaR, faR = arm_pose("R", 22.0, swing_r, elbow_r, twist=12.0)
        burst = math.sin(min(1.0, max(0.0, (p - 0.20) / 0.6)) * math.pi)
        return {
            "Hips": qaxis(Y, -chest_y * 0.4),
            "Spine": qmul(qaxis(Y, chest_y * 0.5), qaxis(X, chest_x * 0.5)),
            "Chest": qmul(qaxis(Y, chest_y), qaxis(X, chest_x)),
            "Neck": qaxis(X, -chest_x * 0.4),
            "Head": qmul(qaxis(X, -4.0), qaxis(Y, -chest_y * 0.5)),
            "UpperArm_L": uaL, "Forearm_L": faL,
            "UpperArm_R": uaR, "Forearm_R": faR,
            "Hand_R": qaxis(D_R, 60.0),
            "Thigh_L": qaxis(X, -12.0), "Shin_L": qaxis(X, 20.0), "Foot_L": qaxis(X, -8.0),
            "Thigh_R": qaxis(X, 10.0), "Shin_R": qaxis(X, 12.0), "Foot_R": qaxis(X, -18.0),
            "HairBack_1": qaxis(X, 14.0 + 14.0 * burst),
            "HairBack_2": qaxis(X, 16.0 + 18.0 * burst),
            "Tome": qmul(qaxis(X, -8.0 + 14.0 * burst), qaxis(Z, 22.0)),
        }

    clips.append(dict(name="Cast", duration=0.72, keys=25, rot=cast_rot, trans=lambda p: {"Hips": rest_hips + np.array([0.0, -0.015, 0.0])},
                      mouth=lambda p: 2 if 0.2 < p < 0.7 else 0,
                      eyes=lambda p: 0))

    # ---- Mano nella mano: la destra stringe la sinistra del cavaliere, che le cammina a destra
    # (il gioco li tiene a HOLD_SEP metri di lato: la mano di lui arriva proprio qui)
    hold_hand = np.array([-(HOLD_SEP - KNIGHT_HOLD_X), HOLD_Y, HOLD_Z])

    def hand_idle_rot(p):
        ph = p * TAU
        out = idle_rot(p)
        out["Head"] = qmul(qaxis(Y, -16.0 + 4.0 * math.sin(ph + 0.6)), qaxis(X, -6.0), qaxis(Z, -4.0))
        out["Chest"] = qmul(qaxis(X, -1.4 * math.sin(2 * ph)), qaxis(Y, -4.0))
        uaL, faL = arm_pose("L", ARM_DOWN + 2.0, 4.0, 30.0)
        out["UpperArm_L"], out["Forearm_L"] = uaL, faL
        arm_ik(out, "R", hold_hand + np.array([0.0, 0.006 * math.sin(2 * ph), 0.0]), (-0.5, -0.3, -1.0))
        out["Hand_R"] = qmul(qaxis(D_R, 55.0), qaxis(Z, 12.0))
        return out

    clips.append(dict(name="HandIdle", duration=4.0, keys=41, rot=hand_idle_rot, trans=None,
                      mouth=lambda p: 0, eyes=lambda p: 3 if 0.45 < p < 0.7 else blink(p, (0.25, 0.9))))

    def hand_walk_rot(p):
        ph = p * TAU
        out = walk_rot(p)
        out["Head"] = qmul(qaxis(Y, -14.0 - 2.0 * math.sin(ph)), qaxis(X, -6.0), qaxis(Z, -5.0 - 1.5 * math.sin(ph)))
        out["Chest"] = qmul(out["Chest"], qaxis(Z, -2.5))
        hips = walk_trans(p)["Hips"]
        # la mano dondola appena avanti e indietro col passo, come quella di lui
        arm_ik(out, "R", hold_hand + np.array([0.0, 0.012 * abs(math.sin(ph)), 0.06 * math.sin(ph)]), (-0.5, -0.3, -1.0), hips)
        out["Hand_R"] = qmul(qaxis(D_R, 55.0), qaxis(Z, 12.0))
        return out

    clips.append(dict(name="HandWalk", duration=1.1, keys=45, rot=hand_walk_rot, trans=walk_trans,
                      mouth=lambda p: 0, eyes=lambda p: blink(p, (0.6,))))

    # ---- Abbraccio: il cavaliere le sta davanti a HUG_SEP metri; lei appoggia la guancia al suo petto
    # e lo stringe in vita, lui le cinge le spalle. Dondolano piano insieme.
    def hug_rot(p):
        ph = p * TAU
        sway = math.sin(ph)
        out = {
            "Hips": qmul(qaxis(Z, 2.0 * sway), qaxis(X, 3.0)),
            "Spine": qmul(qaxis(X, 5.0), qaxis(Z, -1.0 * sway)),
            "Chest": qmul(qaxis(X, 3.0 + 1.2 * math.sin(2 * ph)), qaxis(Y, -3.0)),
            "Neck": qaxis(X, -4.0),
            "Head": qmul(qaxis(Y, -62.0), qaxis(Z, -10.0 - 2.0 * sway), qaxis(X, -6.0)),
            "HairBack_1": qaxis(X, 4.0 + 2.0 * sway), "HairBack_2": qaxis(X, 5.0 + 3.0 * math.sin(ph - 0.9)),
            "Tome": qaxis(Z, 4.0),
        }
        out.update({
            "Thigh_L": qaxis(Z, -2.0 * sway), "Thigh_R": qaxis(Z, -2.0 * sway),
            "Foot_L": qaxis(Z, 2.0 * sway), "Foot_R": qaxis(Z, 2.0 * sway),
        })
        for side, s in (("L", 1.0), ("R", -1.0)):
            arm_ik(out, side, (s * HUG_HAND_X, HUG_HAND_Y + 0.01 * math.sin(2 * ph), HUG_SEP + HUG_HAND_Z), (s * 1.0, -0.5, -0.25))
            out[f"Hand_{side}"] = qaxis(D_L if side == "L" else D_R, -s * 20.0)
        return out

    clips.append(dict(name="Hug", duration=4.0, keys=41, rot=hug_rot, trans=None,
                      mouth=lambda p: 0, eyes=lambda p: 2 if p < 0.92 else 3))

    def follow_legs(rot):
        def wrapped(p):
            out = dict(rot(p))
            for name in SKIRT_BONES:
                out.setdefault(name, out.get("Thigh_" + name[-1], np.array([0.0, 0.0, 0.0, 1.0])))
            return out
        return wrapped

    for clip in clips:
        clip["rot"] = follow_legs(clip["rot"])
    return clips


# =============================================================================
# GLB / OBJ EXPORT
# =============================================================================
def export_glb(out_path: Path, atlas_path: Path, prims: list[PackedPrimitive]) -> None:
    bin_buf = bytearray()
    buffer_views, accessors = [], []

    def push(arr: np.ndarray, target, acc_type: str, comp: int, min_max: bool = False) -> int:
        raw = np.ascontiguousarray(arr).tobytes()
        off = len(bin_buf)
        bin_buf.extend(raw)
        while len(bin_buf) % 4:
            bin_buf.append(0)
        bv = {"buffer": 0, "byteOffset": off, "byteLength": len(raw)}
        if target is not None:
            bv["target"] = target
        buffer_views.append(bv)
        acc = {"bufferView": len(buffer_views) - 1, "componentType": comp, "count": int(len(arr)), "type": acc_type}
        if min_max:
            a2 = arr.reshape(len(arr), -1)
            acc["min"] = [float(v) for v in a2.min(axis=0)]
            acc["max"] = [float(v) for v in a2.max(axis=0)]
        accessors.append(acc)
        return len(accessors) - 1

    png = atlas_path.read_bytes()
    png_off = len(bin_buf)
    bin_buf.extend(png)
    while len(bin_buf) % 4:
        bin_buf.append(0)
    buffer_views.append({"buffer": 0, "byteOffset": png_off, "byteLength": len(png)})
    png_bv = len(buffer_views) - 1

    gl_prims = []
    for p in prims:
        gl_prims.append({
            "attributes": {
                "POSITION": push(p.positions, 34962, "VEC3", 5126, True),
                "NORMAL": push(p.normals, 34962, "VEC3", 5126),
                "TEXCOORD_0": push(p.uvs, 34962, "VEC2", 5126),
                "COLOR_0": push(p.colors, 34962, "VEC4", 5126),
                "JOINTS_0": push(p.joints, 34962, "VEC4", 5123),
                "WEIGHTS_0": push(p.weights, 34962, "VEC4", 5126),
            },
            "indices": push(p.indices, 34963, "SCALAR", 5123),
            "material": p.material_idx,
            "mode": 4,
        })

    ibms = []
    for _, _, wp in JOINTS:
        m = np.eye(4, dtype=np.float32)
        m[3, :3] = [-wp[0], -wp[1], -wp[2]]  # column-major: translation in the last column
        ibms.append(m)
    ibm_acc = push(np.stack(ibms), None, "MAT4", 5126)

    children = {i: [] for i in range(len(JOINTS))}
    nodes = []
    for i, (name, parent, wp) in enumerate(JOINTS):
        if parent >= 0:
            children[parent].append(i)
            pw = JOINTS[parent][2]
            rel = [wp[0] - pw[0], wp[1] - pw[1], wp[2] - pw[2]]
        else:
            rel = list(wp)
        nd = {"name": name, "translation": [float(v) for v in rel]}
        if name in ("Mouth_1", "Mouth_2", "Mouth_3", "Eyes_1", "Eyes_2", "Eyes_3"):
            nd["scale"] = [0.0001, 0.0001, 0.0001]
        nodes.append(nd)
    for i, ch in children.items():
        if ch:
            nodes[i]["children"] = ch
    mesh_node = len(nodes)
    nodes.append({"name": "LadyVespera", "mesh": 0, "skin": 0})

    animations = []
    for clip in make_clips():
        times = np.linspace(0.0, clip["duration"], clip["keys"], dtype=np.float32)
        t_acc = push(times, None, "SCALAR", 5126, True)
        ps = [float(t) / clip["duration"] for t in times]
        channels, samplers = [], []
        rot_frames = [clip["rot"](p) for p in ps]
        for jn in rot_frames[0].keys():
            q = np.array([rf[jn] for rf in rot_frames], dtype=np.float32)
            for i in range(1, len(q)):  # keep hemisphere continuity
                if np.dot(q[i], q[i - 1]) < 0:
                    q[i] = -q[i]
            samplers.append({"input": t_acc, "interpolation": "LINEAR", "output": push(q, None, "VEC4", 5126)})
            channels.append({"sampler": len(samplers) - 1, "target": {"node": J_IDX[jn], "path": "rotation"}})
        if clip["trans"] is not None:
            tr_frames = [clip["trans"](p) for p in ps]
            for jn in tr_frames[0].keys():
                parent = JOINTS[J_IDX[jn]][1]
                pw = np.array(JOINTS[parent][2])
                arr = np.array([tf[jn] - pw for tf in tr_frames], dtype=np.float32)
                samplers.append({"input": t_acc, "interpolation": "LINEAR", "output": push(arr, None, "VEC3", 5126)})
                channels.append({"sampler": len(samplers) - 1, "target": {"node": J_IDX[jn], "path": "translation"}})
        depth = clip.get("skirt_depth") or (1.0, 1.0)
        for jn in SKIRT_BONES:
            sc = np.array([[1.0, 1.0, depth[0] if "F_" in jn else depth[1]]] * len(ps), dtype=np.float32)
            samplers.append({"input": t_acc, "interpolation": "LINEAR", "output": push(sc, None, "VEC3", 5126)})
            channels.append({"sampler": len(samplers) - 1, "target": {"node": J_IDX[jn], "path": "scale"}})
        for prefix, fn in (("Mouth", clip["mouth"]), ("Eyes", clip["eyes"])):
            for k in range(4):
                sc = np.array([[1.0] * 3 if fn(p) == k else [0.0001] * 3 for p in ps], dtype=np.float32)
                samplers.append({"input": t_acc, "interpolation": "STEP", "output": push(sc, None, "VEC3", 5126)})
                channels.append({"sampler": len(samplers) - 1, "target": {"node": J_IDX[f"{prefix}_{k}"], "path": "scale"}})
        animations.append({"name": clip["name"], "channels": channels, "samplers": samplers})

    mat = lambda name, mode, ds: {
        "name": name,
        "pbrMetallicRoughness": {"baseColorTexture": {"index": 0}, "metallicFactor": 0.0, "roughnessFactor": 0.9},
        "alphaMode": mode, **({"alphaCutoff": 0.5} if mode == "MASK" else {}), "doubleSided": ds,
    }
    gltf = {
        "asset": {"version": "2.0", "generator": "Vespera PS1 Builder V6"},
        "scene": 0,
        "scenes": [{"name": "Scene", "nodes": [0, mesh_node]}],
        "nodes": nodes,
        "meshes": [{"name": "LadyVespera_Mesh", "primitives": gl_prims}],
        "skins": [{"name": "Vespera_Rig", "inverseBindMatrices": ibm_acc, "skeleton": 0, "joints": list(range(len(JOINTS)))}],
        "animations": animations,
        "materials": [mat("Mat_PS1_Opaque", "OPAQUE", False), mat("Mat_PS1_Cutout", "MASK", True)],
        "textures": [{"sampler": 0, "source": 0}],
        "samplers": [{"magFilter": 9728, "minFilter": 9728, "wrapS": 33071, "wrapT": 33071}],
        "images": [{"name": "vespera_atlas", "mimeType": "image/png", "bufferView": png_bv}],
        "bufferViews": buffer_views,
        "accessors": accessors,
        "buffers": [{"byteLength": len(bin_buf)}],
    }
    js = bytearray(json.dumps(gltf, separators=(",", ":")).encode("utf-8"))
    while len(js) % 4:
        js.append(0x20)
    total = 12 + 8 + len(js) + 8 + len(bin_buf)
    out_path.write_bytes(
        struct.pack("<III", 0x46546C67, 2, total)
        + struct.pack("<II", len(js), 0x4E4F534A) + bytes(js)
        + struct.pack("<II", len(bin_buf), 0x004E4942) + bytes(bin_buf)
    )


def export_obj_mtl(obj_path: Path, mtl_path: Path, atlas_name: str, prims: list[PackedPrimitive]) -> None:
    mtl_path.write_text("\n".join([
        "# Lady Vespera PS1 Materials",
        "newmtl Mat_PS1_Opaque", "Kd 1.0 1.0 1.0", "Ka 0.2 0.2 0.2", "Ks 0.0 0.0 0.0", "d 1.0", f"map_Kd {atlas_name}", "",
        "newmtl Mat_PS1_Cutout", "Kd 1.0 1.0 1.0", "Ka 0.2 0.2 0.2", "Ks 0.0 0.0 0.0", "d 1.0", f"map_Kd {atlas_name}", f"map_d {atlas_name}", "",
    ]), encoding="utf-8")
    lines = ["# Lady Vespera V6 - PS1 style character (A-pose bind)", f"mtllib {mtl_path.name}"]
    vo = 1
    for i, p in enumerate(prims):
        lines.append(f"g Vespera_{['Body', 'Props', 'Trim'][i]}")
        lines.append(f"usemtl {'Mat_PS1_Opaque' if p.material_idx == 0 else 'Mat_PS1_Cutout'}")
        lines += [f"v {x:.5f} {y:.5f} {z:.5f}" for x, y, z in p.positions]
        lines += [f"vt {u:.5f} {1.0 - v:.5f}" for u, v in p.uvs]
        lines += [f"vn {x:.4f} {y:.4f} {z:.4f}" for x, y, z in p.normals]
        for t in range(0, len(p.indices), 3):
            a, b, c = (int(p.indices[t + j]) + vo for j in range(3))
            lines.append(f"f {a}/{a}/{a} {b}/{b}/{b} {c}/{c}/{c}")
        vo += len(p.positions)
    obj_path.write_text("\n".join(lines) + "\n", encoding="utf-8")


def main() -> None:
    root = Path(__file__).resolve().parent.parent
    exports = root / "exports"
    exports.mkdir(parents=True, exist_ok=True)
    atlas = exports / "vespera_atlas.png"
    generate_atlas(atlas)
    prims_glb = build_geometry(include_inactive_flipbook=True)
    prims_obj = build_geometry(include_inactive_flipbook=False)
    export_glb(exports / "vespera_ps1.glb", atlas, prims_glb)
    export_obj_mtl(exports / "vespera_ps1.obj", exports / "vespera_ps1.mtl", atlas.name, prims_obj)
    tris = sum(len(p.indices) // 3 for p in prims_obj)
    verts = sum(len(p.positions) for p in prims_obj)
    print(f"Exported exports/vespera_ps1.glb ({(exports / 'vespera_ps1.glb').stat().st_size} bytes) + OBJ/MTL")
    print(f"Visible: {tris} triangles, {verts} vertices | {len(JOINTS)} bones | clips: {', '.join(c['name'] for c in make_clips())}")


if __name__ == "__main__":
    main()
