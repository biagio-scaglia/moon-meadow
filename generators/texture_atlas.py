"""Procedural PS1-style 256x256 pixel-art texture atlas for Lady Vespera (V6).

Every region is listed in REGIONS so the mesh builder can map UVs by name.
Face features (eyes / mouth) are drawn large, high-contrast and without dithering
so they stay readable even at 320x240.
"""

from __future__ import annotations

import math
from pathlib import Path

import numpy as np
from PIL import Image

ATLAS_W = 256
ATLAS_H = 256

# name: (x0, y0, x1, y1) in pixels
REGIONS: dict[str, tuple[int, int, int, int]] = {
    "face": (0, 0, 64, 64),
    "skin": (64, 0, 96, 32),
    "hairpin": (64, 32, 96, 64),
    "bangs": (96, 0, 128, 64),
    "hair": (128, 0, 256, 64),
    "bodice": (0, 64, 128, 128),
    "skirt": (128, 64, 192, 128),
    "cape": (192, 64, 256, 128),
    "sleeve": (0, 128, 64, 192),
    "lace": (64, 128, 128, 160),
    "foot": (64, 160, 96, 192),
    "leg": (96, 160, 128, 256),
    "mouth": (128, 128, 224, 144),   # 4 frames of 24x16
    "eyes": (128, 144, 224, 176),    # 4 frames of 24x32
    "brooch": (224, 128, 256, 160),
    "lock": (128, 176, 160, 256),     # hanging hair-lock cards (3 pointed locks)
    "tome_cover": (0, 192, 64, 256),
    "tome_pages": (64, 192, 96, 256),
}
MOUTH_FRAME = (24, 16)
EYE_FRAME = (24, 32)

# Face texture covers this head-space rectangle (planar front projection).
FACE_X = (-0.090, 0.090)
FACE_Y = (1.395, 1.650)

BAYER_4X4 = np.array(
    [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]], dtype=np.float32
) / 16.0 - 0.5


def uv(region: str, fu: float, fv: float) -> tuple[float, float]:
    """Map (fu, fv) in [0,1] inside a region to atlas UV (v=0 is the image top), half-texel inset."""
    x0, y0, x1, y1 = REGIONS[region]
    fu = min(1.0, max(0.0, fu))
    fv = min(1.0, max(0.0, fv))
    px = x0 + 0.5 + fu * (x1 - x0 - 1.0)
    py = y0 + 0.5 + fv * (y1 - y0 - 1.0)
    return (px / ATLAS_W, py / ATLAS_H)


def frame_uv(region: str, frame: int, size: tuple[int, int], fu: float, fv: float) -> tuple[float, float]:
    x0, y0, _, _ = REGIONS[region]
    fw, fh = size
    px = x0 + frame * fw + 0.35 + fu * (fw - 0.7)
    py = y0 + 0.35 + fv * (fh - 0.7)
    return (px / ATLAS_W, py / ATLAS_H)


def quantize_rgb555(rgba: np.ndarray, dither_strength: float) -> np.ndarray:
    out = rgba.astype(np.float32).copy()
    h, w, _ = out.shape
    bayer = np.tile(BAYER_4X4, (h // 4 + 1, w // 4 + 1))[:h, :w, None]
    out[..., :3] = np.clip(out[..., :3] + bayer * dither_strength, 0, 255)
    out[..., :3] = np.round(np.round(out[..., :3] / 255.0 * 31.0) * (255.0 / 31.0))
    out[..., 3] = np.where(rgba[..., 3] >= 128, 255, 0)
    return out.astype(np.uint8)


def _hex(s: str, a: int = 255) -> np.ndarray:
    s = s.lstrip("#")
    return np.array([int(s[0:2], 16), int(s[2:4], 16), int(s[4:6], 16), a], dtype=np.float32)


def _mix(c0: np.ndarray, c1: np.ndarray, t: float) -> np.ndarray:
    t = max(0.0, min(1.0, t))
    return c0 + (c1 - c0) * t


def _smooth(e0: float, e1: float, x: float) -> float:
    t = max(0.0, min(1.0, (x - e0) / (e1 - e0)))
    return t * t * (3 - 2 * t)


# ---------------------------------------------------------------- palette
SKIN_HI = _hex("#fbeee8")
SKIN = _hex("#f3dcd3")
SKIN_MID = _hex("#e3c2bb")
SKIN_SH = _hex("#c69e9e")
BLUSH = _hex("#f0a8b4")
BROW = _hex("#6d5f8f")
LASH = _hex("#1b1226")
LASH_SOFT = _hex("#4a3550")
IRIS_TOP = _hex("#2a1d4f")
IRIS_MID = _hex("#6146b0")
IRIS_LOW = _hex("#b493f0")
PUPIL = _hex("#150c28")
SCLERA = _hex("#fbf8ff")
SCLERA_SH = _hex("#cfc6e6")
WHITE = _hex("#ffffff")
LIP = _hex("#c0596f")
LIP_DARK = _hex("#7c2c43")
MOUTH_IN = _hex("#3d0f1f")
TONGUE = _hex("#e0798c")
TEETH = _hex("#fbf6f8")

HAIR_HI = _hex("#f6f4ff")
HAIR = _hex("#d3cff0")
HAIR_MID = _hex("#a9a3d9")
HAIR_DEEP = _hex("#7670b4")
HAIR_SH = _hex("#4e4888")

CLOTH_D = _hex("#1d1930")
CLOTH = _hex("#2b2547")
CLOTH_HI = _hex("#40386a")
PANEL = _hex("#5a4c8e")
PANEL_HI = _hex("#7a6bb3")
GOLD = _hex("#d8b765")
GOLD_D = _hex("#8f7139")
SILVER = _hex("#cfcbe6")
LACE_W = _hex("#f1ecf7")
LACE_SH = _hex("#b9b1cf")
GEM = _hex("#8d5ee0")
GEM_HI = _hex("#d8c2ff")
LEATHER = _hex("#2a1f2a")
LEATHER_HI = _hex("#4a3746")
TIGHTS = _hex("#26213a")
TIGHTS_HI = _hex("#3a3356")


def generate_atlas(output_path: Path) -> Image.Image:
    buf = np.zeros((ATLAS_H, ATLAS_W, 4), dtype=np.float32)
    buf[:, :] = _hex("#16121f")
    crisp = np.zeros((ATLAS_H, ATLAS_W), dtype=bool)  # regions exempt from dithering

    def region(name: str):
        x0, y0, x1, y1 = REGIONS[name]
        return x0, y0, x1 - x0, y1 - y0

    def pset(x: int, y: int, col: np.ndarray, a: float = 1.0) -> None:
        if 0 <= x < ATLAS_W and 0 <= y < ATLAS_H:
            if a >= 1.0:
                buf[y, x] = col
            else:
                buf[y, x] = buf[y, x] + (col - buf[y, x]) * a

    def fill(name: str, fn) -> None:
        x0, y0, w, h = region(name)
        for ly in range(h):
            for lx in range(w):
                buf[y0 + ly, x0 + lx] = fn(lx, ly, w, h)

    def vnoise(w: int, h: int, cell: int, seed: int) -> np.ndarray:
        """Smooth value noise in [0,1], used to break up flat / repetitive fills."""
        g = np.random.default_rng(seed).random((h // cell + 2, w // cell + 2))
        ys, xs = np.arange(h) / cell, np.arange(w) / cell
        y0, x0 = ys.astype(int), xs.astype(int)
        fy, fx = ys - y0, xs - x0
        fy, fx = fy * fy * (3 - 2 * fy), fx * fx * (3 - 2 * fx)
        a, b = g[y0][:, x0], g[y0][:, x0 + 1]
        c, d = g[y0 + 1][:, x0], g[y0 + 1][:, x0 + 1]
        top, bot = a + (b - a) * fx[None], c + (d - c) * fx[None]
        return top + (bot - top) * fy[:, None]

    def mottle(name: str, amount: float, cell: int, seed: int) -> None:
        x0, y0, w, h = region(name)
        n = vnoise(w, h, cell, seed)
        blk = buf[y0:y0 + h, x0:x0 + w]
        blk[..., :3] *= (1.0 - amount * 0.5 + amount * n)[..., None]

    # head half-width per height (mirrors build_vespera.HEAD_PROF) for painted jaw shading
    HEAD_RX = ([1.395, 1.410, 1.430, 1.455, 1.480, 1.510, 1.545, 1.580, 1.610, 1.632, 1.645],
               [0.016, 0.040, 0.056, 0.066, 0.075, 0.081, 0.084, 0.081, 0.071, 0.050, 0.022])
    SKIN_COOL = _hex("#c9a3b2")  # cool shadow cast by hair

    # ------------------------------------------------------------ FACE (planar front projection)
    fx0, fy0, fw, fh = region("face")

    def face_px(x: float, y: float) -> tuple[float, float]:
        u = (x - FACE_X[0]) / (FACE_X[1] - FACE_X[0]) * fw
        v = (FACE_Y[1] - y) / (FACE_Y[1] - FACE_Y[0]) * fh
        return u, v

    for ly in range(fh):
        for lx in range(fw):
            x = FACE_X[0] + (lx + 0.5) / fw * (FACE_X[1] - FACE_X[0])
            y = FACE_Y[1] - (ly + 0.5) / fh * (FACE_Y[1] - FACE_Y[0])
            rx = float(np.interp(y, *HEAD_RX))
            side = min(1.2, abs(x) / max(rx, 1e-3))
            col = _mix(SKIN_HI, SKIN, _smooth(0.05, 0.55, side))
            # form shading: cheek plane turning away, darker jaw line
            col = _mix(col, SKIN_MID, _smooth(0.55, 0.92, side) * 0.85)
            col = _mix(col, SKIN_SH, _smooth(0.86, 1.0, side) * 0.45 * _smooth(1.53, 1.43, y))
            # light catches the cheekbones and nose bridge
            for sx in (-1, 1):
                d = math.hypot((x - sx * 0.030) / 0.020, (y - 1.488) / 0.012)
                if d < 1.0:
                    col = _mix(col, SKIN_HI, (1.0 - d) * 0.35)
            # cast shadow of the bangs: jagged band at the top of the forehead
            jag = 0.004 * abs(math.sin(x * 140.0)) + 0.002 * math.sin(x * 61.0 + 1.0)
            col = _mix(col, SKIN_COOL, _smooth(1.538, 1.556, y + jag) * 0.55)
            # under-chin core shadow and a soft shadow under the lower lip
            col = _mix(col, SKIN_SH, _smooth(1.425, 1.400, y) * 0.75)
            col = _mix(col, SKIN_MID, max(0.0, 1.0 - math.hypot(x / 0.010, (y - 1.423) / 0.003)) * 0.5)
            # soft cheek blush
            for sx in (-1, 1):
                d = math.hypot((x - sx * 0.043) / 0.016, (y - 1.473) / 0.008)
                if d < 1.0:
                    col = _mix(col, BLUSH, (1.0 - d) * 0.65)
            buf[fy0 + ly, fx0 + lx] = col
    # blush hatch marks (anime style) — 3 tiny diagonal strokes per cheek
    for sx in (-1, 1):
        cu, cv = face_px(sx * 0.043, 1.473)
        for k in (-2, 0, 2):
            pset(int(cu + k), int(cv), _hex("#e5899b"))
    # eyebrows: thin, gently arched, sitting just above the eye decals
    for sx in (-1, 1):
        for i in range(24):
            t = i / 23.0
            x = sx * (0.018 + t * 0.030)
            y = 1.531 + 0.004 * math.sin(t * math.pi) - 0.003 * t
            u, v = face_px(x, y)
            pset(int(u), int(v), BROW)
    # nose: light on the bridge, small shadow on the lit-away side and under the tip
    for yy, xx, c in ((1.482, -0.002, SKIN_HI), (1.476, -0.002, SKIN_HI), (1.470, 0.004, SKIN_MID), (1.466, 0.002, SKIN_SH)):
        u, v = face_px(xx, yy)
        pset(int(u), int(v), c)
    crisp[fy0:fy0 + fh, fx0:fx0 + fw] = True

    # ------------------------------------------------------------ SKIN (neck w/ deep under-chin shadow, hands)
    NECK_DEEP = _hex("#8c6a7d")
    def paint_skin(lx, ly, w, h):
        t = ly / h
        c = _mix(_mix(SKIN, SKIN_MID, t * 0.75), SKIN_HI, 0.35 * math.sin(math.pi * lx / w) ** 2)
        # Crisp PS1 painted cast shadow under chin/jawline & soft collarbone recess
        chin_sh = _smooth(11.0, 2.0, float(ly)) * 0.78
        clav_sh = _smooth(23.0, 31.0, float(ly)) * 0.32
        c = _mix(c, NECK_DEEP, min(0.85, chin_sh + clav_sh))
        return c
    fill("skin", paint_skin)
    sx0_, sy0_, sw_, sh_ = region("skin")
    crisp[sy0_:sy0_ + sh_, sx0_:sx0_ + sw_] = True

    # ------------------------------------------------------------ HAIRPIN (crescent + star, alpha)
    hx0, hy0, hw, hh = region("hairpin")
    buf[hy0:hy0 + hh, hx0:hx0 + hw] = _hex("#000000", 0)
    for ly in range(hh):
        for lx in range(hw):
            d_out = math.hypot(lx - 15.5, ly - 15.5)
            d_in = math.hypot(lx - 20.0, ly - 12.5)
            if d_out <= 13.0 and d_in >= 10.0:
                c = GOLD if ly > 14 else _mix(GOLD, WHITE, 0.45)
                if d_out > 11.8:
                    c = GOLD_D
                pset(hx0 + lx, hy0 + ly, c)
            if abs(lx - 22) + abs(ly - 20) <= 3 or (abs(lx - 22) <= 5 and ly == 20) or (abs(ly - 20) <= 5 and lx == 22):
                pset(hx0 + lx, hy0 + ly, GEM_HI if abs(lx - 22) + abs(ly - 20) <= 1 else GEM)

    # ------------------------------------------------------------ HAIR: cohesive organic volume (NO stripes!)
    # Underlying hair mass uses soft multi-scale flow + curved halo sheen so it reads
    # as one sculpted volume; individual 3D locks use smooth tapered shading to blend in.
    def paint_organic_hair_mass(name: str, seed: int) -> None:
        x0, y0, w, h = region(name)
        n_big = vnoise(w, h, 16, seed)
        n_med = vnoise(w, h, 7, seed + 5)
        n_fine = vnoise(w, h, 3, seed + 13)
        for ly in range(h):
            t = ly / (h - 1)
            base = _mix(HAIR_HI, HAIR, _smooth(0.0, 0.35, t))
            base = _mix(base, HAIR_MID, _smooth(0.32, 0.82, t))
            base = _mix(base, HAIR_DEEP, _smooth(0.76, 1.0, t))
            for lx in range(w):
                u = (lx + 0.5) / w
                # Non-periodic organic flow with high-contrast PS1 painted shadow pockets
                flow = (
                    math.sin(u * 2.0 * math.pi * 2.0 + t * 1.8 + n_big[ly, lx] * 2.6) * 0.55
                    + math.cos(u * 2.0 * math.pi * 3.0 - t * 2.2 + n_med[ly, lx] * 2.2) * 0.45
                )
                tone = 0.52 + 0.36 * flow
                c = _mix(HAIR_SH, base, _smooth(0.12, 0.88, tone)).copy()
                if flow < -0.32:
                    c = _mix(c, HAIR_DEEP, 0.45 * _smooth(-0.32, -0.75, flow))
                # Soft feathered angel-halo highlight band curving naturally across the upper crown
                halo_y = (0.24 + 0.03 * math.sin(u * 2.0 * math.pi * 2.0 + 0.7)) * h
                halo = _smooth(0.0, 1.0, 1.0 - abs(ly - halo_y) / 3.6)
                c = _mix(c, WHITE, halo * 0.55)
                # Subtle organic lower silhouette variation (not a flat horizontal cut)
                tip_y = (0.82 + 0.10 * math.sin(u * 2.0 * math.pi * 3.0 + n_big[ly, lx] * 1.6) + 0.06 * n_med[ly, lx]) * h
                if ly > tip_y:
                    c[3] = 0
                buf[y0 + ly, x0 + lx] = c

    def paint_organic_bangs(name: str, seed: int) -> None:
        x0, y0, w, h = region(name)
        r = np.random.default_rng(seed)
        n_med = vnoise(w, h, 5, seed + 3)
        # Asymmetric wispy bang clumps
        clumps = [(0, 7, 0.55, 0.88), (7, 13, 0.44, 0.72), (13, 19, 0.40, 0.68), (19, 25, 0.48, 0.76), (25, 32, 0.58, 0.90)]
        for a, b, s0_f, s1_f in clumps:
            lw = b - a
            tone = r.uniform(-0.06, 0.06)
            lean = r.uniform(-0.18, 0.18)
            s0, s1 = s0_f * h, s1_f * h
            for ly in range(h):
                t = ly / (h - 1)
                base = _mix(HAIR_HI, HAIR, _smooth(0.0, 0.45, t))
                base = _mix(base, HAIR_MID, _smooth(0.45, 1.0, t))
                k_tip = (ly - s0) / max(1e-3, s1 - s0)
                for lx in range(a, b):
                    u = (lx - a + 0.5) / lw
                    rnd = math.sin(math.pi * u) ** 0.55
                    c = _mix(HAIR_MID, base, 0.42 + 0.58 * rnd).copy()
                    c[:3] *= 1.0 + tone
                    if abs(ly - 0.24 * h) < 2.2:
                        c = _mix(c, WHITE, 0.40 * rnd)
                    if k_tip > 0 and (k_tip >= 1.0 or abs(u - 0.5 - lean * k_tip) * 2.0 > 1.0 - k_tip):
                        c[3] = 0
                    buf[y0 + ly, x0 + lx] = c

    def paint_sculpted_lock(name: str, seed: int) -> None:
        x0, y0, w, h = region(name)
        buf[y0:y0 + h, x0:x0 + w] = _hex("#000000", 0)
        n_med = vnoise(w, h, 5, seed)
        for ly in range(h):
            t = ly / (h - 1)
            base = _mix(HAIR_HI, HAIR, _smooth(0.0, 0.35, t))
            base = _mix(base, HAIR_MID, _smooth(0.35, 0.85, t))
            base = _mix(base, HAIR_DEEP, _smooth(0.80, 1.0, t))
            # Smoothly tapered lock profile (full width at root/mid, organic pointed tip at bottom)
            half_w = 0.48 * (1.0 - _smooth(0.68, 1.0, t) ** 1.25)
            for lx in range(w):
                u = (lx + 0.5) / w
                dist = abs(u - 0.5)
                if dist > half_w:
                    continue
                arch = math.cos((dist / max(1e-4, half_w)) * math.pi * 0.5) ** 0.75
                c = _mix(HAIR_SH, base, 0.28 + 0.72 * arch).copy()
                # Crisp painted inner strand crease & strong edge shadow for PS1 depth
                if abs(dist / max(1e-4, half_w) - 0.48) < 0.10 and t > 0.20:
                    c = _mix(c, HAIR_DEEP, 0.35)
                if abs(t - 0.32) < 0.07:
                    c = _mix(c, WHITE, (1.0 - abs(t - 0.32) / 0.07) * 0.46 * arch)
                buf[y0 + ly, x0 + lx] = c

    paint_organic_hair_mass("hair", 11)
    paint_organic_bangs("bangs", 23)
    paint_sculpted_lock("lock", 37)

    # ------------------------------------------------------------ BODICE (torso wrap; u: back..front..back, v: neck..hips)
    BODICE_Y = (1.335, 0.840)
    bx0, by0, bw, bh = region("bodice")

    def bod_y(y: float) -> float:
        return (BODICE_Y[0] - y) / (BODICE_Y[0] - BODICE_Y[1]) * bh

    belt_top, belt_bot = bod_y(1.035), bod_y(0.995)
    for ly in range(bh):
        for lx in range(bw):
            u = (lx + 0.5) / bw  # 0.5 == front centre
            du = abs(u - 0.5)
            # form: lit front, darker sides and back
            c = _mix(CLOTH, CLOTH_HI, 0.15 + 0.45 * max(0.0, math.cos((u - 0.5) * 2 * math.pi)))
            # princess and side seams (at real seam positions, not a regular grid)
            for su in (0.37, 0.63, 0.25, 0.75, 0.0, 1.0):
                if abs(u - su) * bw < 0.6:
                    c = _mix(c, CLOTH_D, 0.75)
            # cast shadows: under the capelet hem, under the bust, above/below the belt
            c = _mix(c, CLOTH_D, _smooth(bod_y(1.13), bod_y(1.17), ly) * (1 - _smooth(bod_y(1.17), bod_y(1.19), ly)) * 0.0)
            c = _mix(c, CLOTH_D, (1.0 - _smooth(bod_y(1.17), bod_y(1.12), ly)) * 0.55)
            c = _mix(c, CLOTH_D, max(0.0, 1.0 - abs(ly - bod_y(1.105)) / 2.5) * 0.35 * (1.0 - du * 4))
            c = _mix(c, CLOTH_D, max(0.0, 1.0 - abs(ly - belt_bot - 1.5) / 3.0) * 0.5)
            # front corset panel with lacing
            if du < 0.085 and bod_y(1.27) < ly < belt_top:
                c = _mix(PANEL, PANEL_HI, 0.5 + 0.5 * math.sin(ly * 0.6))
                if du > 0.072:
                    c = GOLD
                lace_x = abs(lx - bw * 0.5)
                if abs(lace_x - (ly % 6) * 0.9) < 0.6:
                    c = SILVER
            # gold buttons on bust line
            if abs(lx - bw * 0.5 + 0.5) < 1.2 and int(ly) in (int(bod_y(1.29)),):
                c = GOLD
            # waist belt with buckle
            if belt_top <= ly <= belt_bot:
                c = LEATHER_HI if (ly - belt_top) in (0, 1) else LEATHER
                if du < 0.035:
                    c = GOLD if (abs(du - 0.025) < 0.01 or abs(ly - (belt_top + belt_bot) / 2) > (belt_bot - belt_top) / 2 - 1.2) else LEATHER
            # shoulder top shading + bordo di luce dipinto appena sotto
            c = _mix(c, CLOTH_D, _smooth(6, 0, ly) * 0.5)
            c = _mix(c, PANEL_HI, max(0.0, 1.0 - abs(ly - 8.0) / 1.5) * 0.35 * max(0.0, math.cos((u - 0.5) * 2 * math.pi)))
            buf[by0 + ly, bx0 + lx] = c

    # ------------------------------------------------------------ SKIRT (pleats, gold embroidery, scalloped silver hem w/ alpha)
    sx0, sy0, sw, sh = region("skirt")
    r = np.random.default_rng(5)
    edges = [0]
    while edges[-1] < sw:
        edges.append(edges[-1] + int(r.integers(4, 8)))
    edges[-1] = sw
    pleat_of = np.zeros(sw)
    for i in range(len(edges) - 1):
        a, b = edges[i], edges[i + 1]
        for lx in range(a, b):
            pleat_of[lx] = math.sin(math.pi * (lx - a + 0.5) / (b - a)) ** 0.8
    scallop_r = np.random.default_rng(6)
    for ly in range(sh):
        for lx in range(sw):
            c = _mix(CLOTH_D, CLOTH_HI, 0.04 + 0.88 * pleat_of[lx])
            if pleat_of[lx] < 0.22:
                c = _mix(c, _hex("#0d0914"), 0.55 * (1.0 - pleat_of[lx] / 0.22))  # crisp PS1 pleat trough shadow
            c = _mix(c, CLOTH_D, (1.0 - _smooth(0, 11, ly)) * 0.80)          # deep shadow under the belt
            c = _mix(c, CLOTH_D, _smooth(42, 54, ly) * 0.38 * (1 - pleat_of[lx]))
            scallop = 55 + 4.0 * abs(math.sin(lx * math.pi / 8.0))
            if 50 <= ly <= 51:
                c = GOLD if pleat_of[lx] > 0.3 else GOLD_D
            if scallop - 2 <= ly <= scallop:
                c = SILVER
            elif ly > scallop:
                c = c.copy()
                c[3] = 0
            buf[sy0 + ly, sx0 + lx] = c
    # scattered star sparkles, denser toward the hem
    for _ in range(34):
        lx = int(r.integers(1, sw - 1))
        ly = int(min(47, 6 + abs(r.normal(0, 1)) * 22 + r.uniform(0, 12)))
        if ly > 47 or ly < 6:
            continue
        big = r.random() < 0.3
        buf[sy0 + ly, sx0 + lx] = GOLD if not big else _mix(GOLD, WHITE, 0.5)
        if big:
            for dx, dy in ((0, 1), (0, -1), (0, 2)):  # vertical arms only: the skirt UVs stretch ~3x horizontally
                buf[sy0 + ly + dy, sx0 + lx + dx] = GOLD_D

    # ------------------------------------------------------------ CAPE (capelet; notched hem, gold trim)
    cx0, cy0, cw, ch = region("cape")
    for ly in range(ch):
        for lx in range(cw):
            fold = (math.sin(lx * 0.61 + 0.8) + 0.6 * math.sin(lx * 1.37 + 2.1) + 0.4 * math.sin(lx * 0.23)) / 2.0
            c = _mix(CLOTH_D, PANEL_HI, 0.28 + 0.65 * (0.5 + 0.5 * fold) * _smooth(3, 38, ly))
            if fold < -0.25:
                c = _mix(c, _hex("#0e0a16"), 0.55 * _smooth(-0.25, -0.75, fold))  # deep fold valleys
            c = _mix(c, CLOTH_D, (1.0 - _smooth(2, 9, ly)) * 0.65)        # crisp collar cast shadow
            c = _mix(c, PANEL_HI, _smooth(8, 16, ly) * (1.0 - _smooth(16, 28, ly)) * 0.42)  # shoulder crown highlight
            c = _mix(c, CLOTH, _smooth(22, 52, ly) * 0.55)
            notch = 52 + 8.0 * (1.0 - abs(((lx + 4) % 16) - 8) / 8.0)
            if ly < 3:
                c = GOLD
            if notch - 3 <= ly <= notch:
                c = GOLD if ly >= notch - 1 else GOLD_D
            elif ly > notch:
                c = c.copy()
                c[3] = 0
            buf[cy0 + ly, cx0 + lx] = c

    # ------------------------------------------------------------ SLEEVE (u around arm, v shoulder..wrist)
    slx0, sly0, slw, slh = region("sleeve")
    elbow_v = 31
    for ly in range(slh):
        for lx in range(slw):
            u = (lx + 0.5) / slw
            # u=0.25 faces the body / palm side (shadow), u=0.75 faces up (light)
            lit = 0.5 - 0.5 * math.cos((u - 0.25) * 2 * math.pi)
            c = _mix(CLOTH_D, CLOTH_HI, 0.15 + 0.7 * lit)
            crease = abs(ly - elbow_v - 4.0 * math.sin(u * 2 * math.pi * 2)) < 1.0 and lit < 0.6
            if crease:
                c = _mix(c, CLOTH_D, 0.7)
            if ly < 2 or 56 <= ly < 59:
                c = GOLD if lit > 0.3 else GOLD_D
            elif ly >= 59:
                c = CLOTH_D
            buf[sly0 + ly, slx0 + lx] = c

    # ------------------------------------------------------------ LACE (white frills; scalloped alpha bottom)
    lx0, ly0, lw, lh = region("lace")
    for ly in range(lh):
        for lx in range(lw):
            c = _mix(LACE_W, LACE_SH, ly / lh * 0.6)
            if (lx + ly) % 6 == 0 and ly > 8:
                c = LACE_SH
            if ly in (3, 4):
                c = GOLD
            scallop = 24 + 6.0 * abs(math.sin(lx * math.pi / 6.0))
            if ly > scallop:
                c = c.copy()
                c[3] = 0
            elif (lx % 6 == 3) and ly > scallop - 4:
                c = c.copy()
                c[3] = 0  # lace holes
            buf[ly0 + ly, lx0 + lx] = c

    # ------------------------------------------------------------ LEG (v: hip .. ankle) tights -> boots
    LEG_Y = (0.96, 0.06)
    gx0, gy0, gw, gh = region("leg")

    def leg_v(y: float) -> float:
        return (LEG_Y[0] - y) / (LEG_Y[0] - LEG_Y[1]) * gh

    boot_top = leg_v(0.395)
    for ly in range(gh):
        for lx in range(gw):
            u = (lx + 0.5) / gw
            front = math.cos((u - 0.5) * 2 * math.pi)
            if ly < boot_top:
                c = _mix(TIGHTS, TIGHTS_HI, 0.5 + 0.4 * front)
            else:
                c = _mix(LEATHER, LEATHER_HI, 0.5 + 0.45 * front)
                if ly < boot_top + 3:
                    c = _mix(LEATHER_HI, GOLD_D, 0.3)  # folded boot top
                if abs(ly - leg_v(0.22)) < 1.2 or abs(ly - leg_v(0.30)) < 1.2:
                    c = GOLD_D  # straps
                    if abs(u - 0.75) < 0.07:
                        c = GOLD  # buckles on the outer side
                if abs(u - 0.5) < 0.03 and (int(ly) % 4 == 0):
                    c = SILVER  # lacing
            buf[gy0 + ly, gx0 + lx] = c

    fill("foot", lambda lx, ly, w, h: _mix(LEATHER_HI, LEATHER, ly / h) if ly < h - 6 else _hex("#120d14"))

    # ------------------------------------------------------------ BROOCH (gem in gold diamond, alpha)
    rx0, ry0, rw, rh = region("brooch")
    buf[ry0:ry0 + rh, rx0:rx0 + rw] = _hex("#000000", 0)
    for ly in range(rh):
        for lx in range(rw):
            d = abs(lx - 15.5) / 14.0 + abs(ly - 15.5) / 15.0
            if d <= 1.0:
                c = GOLD if d > 0.72 else (GOLD_D if d > 0.62 else _mix(GEM_HI, GEM, (ly / rh) * 1.2))
                if d < 0.25 and lx < 15 and ly < 14:
                    c = WHITE
                buf[ry0 + ly, rx0 + lx] = c

    # ------------------------------------------------------------ TOME
    tx0, ty0, tw, th = region("tome_cover")
    for ly in range(th):
        for lx in range(tw):
            c = _mix(_hex("#3a2152"), _hex("#241634"), ly / th)
            if lx < 9:
                c = _hex("#1a1026")
                if ly % 12 < 2:
                    c = GOLD
            corner = (lx > tw - 12 or lx < 18) and (ly < 10 or ly > th - 11)
            if corner and lx >= 9:
                c = GOLD
            elif lx >= 9 and (lx in (12, tw - 4) or ly in (3, th - 4)):
                c = GOLD_D
            d = math.hypot(lx - 36.5, ly - 32)
            if 8.5 <= d <= 11 and math.hypot(lx - 40, ly - 29) >= 9.2:
                c = SILVER
            if abs(lx - 36.5) + abs(ly - 32) <= 3:
                c = GEM_HI if abs(lx - 36.5) + abs(ly - 32) <= 1 else GEM
            buf[ty0 + ly, tx0 + lx] = c
    fill("tome_pages", lambda lx, ly, w, h: _hex("#ece3cc") if ly % 3 else _hex("#c2b69b"))

    # ------------------------------------------------------------ MOUTH FRAMES (24x16, alpha bg)
    mx0, my0, mw, mh = region("mouth")
    buf[my0:my0 + mh, mx0:mx0 + mw] = _hex("#000000", 0)

    def mouth_shape(frame: int, lx: float, ly: float):
        cx = 11.5
        dx = lx - cx
        if frame == 0:  # gentle closed smile
            yc = 8.5 - 0.05 * dx * dx
            if abs(dx) <= 7 and abs(ly - yc) < 0.9:
                return LIP_DARK
            if abs(dx) <= 4.5 and 0.9 <= ly - yc < 1.9:
                return LIP
            return None
        if frame == 1:  # small open (talking)
            top, bot, half = 5.0, 9.5, 5.5
        elif frame == 2:  # wide open, joyful
            top, bot, half = 3.5, 12.5, 7.5
        else:  # "O"
            top, bot, half = 4.0, 12.0, 4.0
        if frame == 3:
            e = (dx / half) ** 2 + ((ly - 8.0) / 4.0) ** 2
            if e <= 1.0:
                return LIP_DARK if e > 0.55 else (TONGUE if ly > 10 else MOUTH_IN)
            return None
        # rounded-bottom "D" shape
        if ly < top - 0.5 or ly > bot + 0.5:
            return None
        t = (ly - top) / (bot - top)
        w = half * math.sqrt(max(0.0, 1.0 - max(0.0, t) ** 2.2)) if t > 0 else half
        if abs(dx) > w + 0.5:
            return None
        if ly < top + 0.9 or abs(dx) > w - 0.6 or ly > bot - 0.4:
            return LIP_DARK
        if frame == 2 and ly < top + 2.6 and abs(dx) < w - 1.5:
            return TEETH
        if ly > top + (bot - top) * 0.55 and abs(dx) < w - 1.5:
            return TONGUE
        return MOUTH_IN

    for f in range(4):
        for ly in range(mh):
            for lx in range(24):
                c = mouth_shape(f, lx + 0.5 - 0.5, ly + 0.5 - 0.5)
                if c is not None:
                    buf[my0 + ly, mx0 + f * 24 + lx] = c

    # ------------------------------------------------------------ EYE FRAMES (24x32; outer corner on the LEFT, alpha bg)
    ex0, ey0, ew, eh = region("eyes")
    buf[ey0:ey0 + eh, ex0:ex0 + ew] = _hex("#000000", 0)

    def eye_put(f: int, x: int, y: int, c: np.ndarray) -> None:
        if 0 <= x < 24 and 0 <= y < 32:
            buf[ey0 + y, ex0 + f * 24 + x] = c

    def lash_y(x: float) -> float:
        # upper lid curve: high in the middle-inner, drops to a winged outer corner
        return 8.5 + 0.022 * (x - 13.5) ** 2

    def draw_open_eye(f: int, lid_drop: float) -> None:
        icx, icy, irx, iry = 13.0, 19.0, 6.6, 9.4
        top_clip = lambda x: lash_y(x) + lid_drop
        for y in range(32):
            for x in range(24):
                fx, fy = x + 0.5, y + 0.5
                lt = top_clip(fx)
                if fy < lt + 1.5:
                    continue
                if fy > 28.0 or fx < 2.0 or fx > 22.5:
                    continue
                # eye-white silhouette (almond)
                if ((fx - 12.5) / 10.5) ** 2 + ((fy - 19.0) / 10.0) ** 2 > 1.0:
                    continue
                c = SCLERA if fy > lt + 3.0 else SCLERA_SH
                e = ((fx - icx) / irx) ** 2 + ((fy - icy) / iry) ** 2
                if e <= 1.0:
                    t = (fy - (icy - iry)) / (2 * iry)
                    c = _mix(IRIS_TOP, IRIS_MID, t * 1.6)
                    c = _mix(c, IRIS_LOW, _smooth(0.55, 0.95, t))
                    if e > 0.82:
                        c = IRIS_TOP
                    pe = ((fx - icx) / 2.6) ** 2 + ((fy - icy + 0.5) / 4.4) ** 2
                    if pe <= 1.0:
                        c = PUPIL
                    if fy < lt + 3.2:
                        c = _mix(c, PUPIL, 0.6)  # lid shadow on the iris
                eye_put(f, x, y, c)
        # highlights (big + small), only where the lid doesn't cover them
        for (hx, hy, w, h) in ((8, 12, 3, 4), (16, 22, 2, 2)):
            for yy in range(hy, hy + h):
                for xx in range(hx, hx + w):
                    if yy + 0.5 > top_clip(xx + 0.5) + 2.0:
                        eye_put(f, xx, yy, WHITE)
        # thick upper lash line + wing
        for x in range(0, 24):
            fx = x + 0.5
            if fx < 1.0 or fx > 23.0:
                continue
            ly_ = top_clip(fx)
            thick = 3.2 if fx < 18 else 2.2
            for y in range(int(ly_), int(ly_ + thick) + 1):
                eye_put(f, x, y, LASH)
        for k in range(4):  # outer wing flick
            eye_put(f, 1 - k // 2, int(top_clip(1.5)) - 1 - k, LASH)
            eye_put(f, 2 - k // 2, int(top_clip(1.5)) - 1 - k, LASH)
        # lower lash hint
        for x in range(5, 19):
            eye_put(f, x, 28, LASH_SOFT if 7 <= x <= 16 else LASH)
        eye_put(f, 3, 27, LASH)
        eye_put(f, 4, 28, LASH)

    draw_open_eye(0, 0.0)
    draw_open_eye(1, 7.0)
    # frame 2: closed — soft downward-curved lid line with lashes
    for x in range(1, 23):
        y = 19.0 + 0.03 * (x - 12.5) ** 2 * -1 + 3.0
        for t in range(3):
            eye_put(2, x, int(y) + t - 1, LASH)
    for k in range(3):
        eye_put(2, 1 + k, 20 + k, LASH)
    # frame 3: happy ^ arch
    for x in range(2, 23):
        y = 13.0 + 0.055 * (x - 12.5) ** 2
        for t in range(3):
            eye_put(3, x, int(y) + t, LASH)

    crisp[my0:my0 + mh, mx0:mx0 + mw] = True
    crisp[ey0:ey0 + eh, ex0:ex0 + ew] = True

    # niente chiazze né retino Bayer: tinte dipinte pulite, come il cavaliere
    rgba = np.clip(buf, 0, 255)
    out = quantize_rgb555(rgba, 0.0)
    img = Image.fromarray(out.astype(np.uint8), mode="RGBA")
    img.save(output_path)

    x0, y0, x1, y1 = REGIONS["mouth"]
    img.crop((x0, y0, x1, y1)).save(output_path.parent / "vespera_mouth_sheet.png")
    x0, y0, x1, y1 = REGIONS["eyes"]
    img.crop((x0, y0, x1, y1)).save(output_path.parent / "vespera_eyes_sheet.png")
    return img


if __name__ == "__main__":
    exports = Path(__file__).resolve().parent.parent / "exports"
    exports.mkdir(parents=True, exist_ok=True)
    out = exports / "vespera_atlas.png"
    generate_atlas(out)
    print(f"Saved {out} ({ATLAS_W}x{ATLAS_H})")
