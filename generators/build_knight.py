"""Cavaliere del Sole, il cavaliere di Vespera: modello PS1 riggato e animato -> exports/cavaliere_ps1.glb

Convenzioni: Y in alto, il cavaliere guarda +Z, la sua sinistra è +X.
Braccia e gambe sono animate con IK a due ossa: si indica dove vanno mani e piedi.
"""

from __future__ import annotations

import io
import json
import math
import struct
from pathlib import Path

import numpy as np
from PIL import Image

# =============================================================================
# SCHELETRO (posizioni in posa di riposo; tutte le ossa senza rotazione)
# =============================================================================
JOINTS = [
    ("Root", None, (0.0, 0.0, 0.0)),
    ("Hips", "Root", (0.0, 0.98, 0.0)),
    ("Spine", "Hips", (0.0, 1.10, 0.0)),
    ("Chest", "Spine", (0.0, 1.27, 0.0)),
    ("Neck", "Chest", (0.0, 1.54, 0.0)),
    ("Head", "Neck", (0.0, 1.62, 0.0)),
    ("Crest_1", "Head", (0.0, 1.87, -0.02)),
    ("Crest_2", "Crest_1", (0.0, 1.83, -0.20)),
    ("UpperArm_L", "Chest", (0.245, 1.45, 0.0)),
    ("Forearm_L", "UpperArm_L", (0.245, 1.15, 0.0)),
    ("Hand_L", "Forearm_L", (0.245, 0.87, 0.0)),
    ("UpperArm_R", "Chest", (-0.245, 1.45, 0.0)),
    ("Forearm_R", "UpperArm_R", (-0.245, 1.15, 0.0)),
    ("Hand_R", "Forearm_R", (-0.245, 0.87, 0.0)),
    ("Sword", "Hand_R", (-0.245, 0.80, 0.0)),
    ("Thigh_L", "Hips", (0.11, 0.95, 0.0)),
    ("Shin_L", "Thigh_L", (0.11, 0.52, 0.0)),
    ("Foot_L", "Shin_L", (0.11, 0.09, 0.0)),
    ("Thigh_R", "Hips", (-0.11, 0.95, 0.0)),
    ("Shin_R", "Thigh_R", (-0.11, 0.52, 0.0)),
    ("Foot_R", "Shin_R", (-0.11, 0.09, 0.0)),
    ("Tabard_F", "Hips", (0.0, 0.97, 0.12)),
    ("Tabard_B", "Hips", (0.0, 0.97, -0.12)),
    ("Cape_1", "Chest", (0.0, 1.48, -0.15)),
    ("Cape_2", "Cape_1", (0.0, 1.10, -0.19)),
]
IDX = {name: i for i, (name, _, _) in enumerate(JOINTS)}
POS = {name: np.array(p, float) for name, _, p in JOINTS}
PARENT = {name: parent for name, parent, _ in JOINTS}

# =============================================================================
# TAVOLOZZA + ATLANTE 256x256 PS1 (acciaio spazzolato, maglia, stoffa, oro)
# =============================================================================
PALETTE = {
    "plate": (228, 216, 192), "plate_shade": (168, 152, 128), "gold": (232, 182, 72), "gold_dark": (164, 114, 38),
    "cloth": (222, 138, 36), "cloth_dark": (148, 72, 22), "red": (214, 62, 40), "red_dark": (146, 32, 26),
    "leather": (118, 72, 42), "under": (68, 44, 32), "mail": (158, 148, 132), "black": (24, 16, 12),
    "blade": (242, 244, 240), "blade_dark": (176, 180, 190), "white": (250, 244, 228),
}
NAMES = list(PALETTE)
BAYER_4X4 = np.array(
    [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]], dtype=np.float32
) / 16.0 - 0.5


def _line(t, x0, y0, x1, y1, k):
    """Linea sottile di 1 px che schiarisce (k>1) o scurisce (k<1) la tessera."""
    n = int(max(abs(x1 - x0), abs(y1 - y0))) + 1
    for i in range(n):
        x = round(x0 + (x1 - x0) * i / max(1, n - 1))
        y = round(y0 + (y1 - y0) * i / max(1, n - 1))
        t[y, x] *= k


def make_atlas() -> bytes:
    """Atlante 256x256 dipinto come le texture PS1: smussi chiari sui bordi delle piastre,
    graffi, cuciture sul cuoio, pieghe sulla stoffa. Solo linee e sfumature: niente grana."""
    img = np.zeros((256, 256, 3), np.float32)
    yy, xx = np.mgrid[0:64, 0:64]
    for i, name in enumerate(NAMES):
        tx, ty = (i % 4) * 64, (i // 4) * 64
        t = np.broadcast_to(np.array(PALETTE[name], np.float32), (64, 64, 3)).copy()
        if name in ("plate", "plate_shade"):
            # le facce dei pezzi usano i pixel 10..54: bordo alto e basso smussati e lucidi,
            # una giuntura scura ai lati, il centro appena più spento
            edge_v = np.minimum(np.abs(yy - 10), np.abs(yy - 54))
            # (niente graffi: la tessera si ripete su ogni faccia e diventava grana)
            t *= (1.0 + 0.10 * (edge_v <= 1) - 0.04 * ((edge_v > 1) & (edge_v <= 4)))[:, :, None]
        elif name in ("gold", "gold_dark"):
            t *= (1.0 + 0.22 * np.exp(-((yy - 22) / 5.0) ** 2) - 0.14 * (yy > 44))[:, :, None]
        elif name in ("blade", "blade_dark"):
            t *= (1.04 - 0.10 * (yy / 63.0) + 0.10 * np.exp(-((xx - 32) / 4.0) ** 2))[:, :, None]
        elif name == "leather":
            t *= (1.0 + 0.10 * np.exp(-((yy - 30) / 8.0) ** 2))[:, :, None]
            for y in (14, 50):
                for x in range(10, 55, 5):
                    _line(t, x, y, x + 2, y, 0.62)
                    _line(t, x, y - 1, x + 2, y - 1, 1.12)
        elif name in ("cloth", "cloth_dark"):
            pass  # stoffa piatta: le pieghe le fa la forma del mantello
        elif name == "mail":
            rings = ((xx % 6 < 3) ^ (yy % 6 < 3)).astype(np.float32)
            t *= (0.90 + 0.10 * rings[:, :, None])
        img[ty:ty + 64, tx:tx + 64] = np.clip(t, 0, 255)
    buf = io.BytesIO()
    Image.fromarray(img.astype(np.uint8), "RGB").save(buf, "PNG")
    return buf.getvalue()


def swatch_uv(name: str, fx: float, fy: float) -> tuple[float, float]:
    i = NAMES.index(name)
    return ((i % 4) * 64 + 6 + fx * 52) / 256.0, ((i // 4) * 64 + 6 + fy * 52) / 256.0


# =============================================================================
# GEOMETRIA: le parti tonde hanno normali morbide (un gruppo di lisciatura per pezzo),
# gli spigoli restano netti. Ogni vertice ha i suoi pesi, così il mantello si piega.
# =============================================================================
class Mesh:
    def __init__(self):
        self.pos, self.fn, self.uv, self.col, self.wts, self.grp, self.idx = [], [], [], [], [], [], []
        self.groups = 0

    def group(self):
        self.groups += 1
        return self.groups

    def _shade_for(self, n: np.ndarray, pos: np.ndarray) -> tuple[float, float, float, float]:
        ln = np.linalg.norm(n)
        nu = n / (ln if ln > 1e-10 else 1.0)
        # Sole caldo alto-fronte + leggero stacco verticale AO stile Vespera
        key = max(0.0, float(np.dot(nu, np.array([0.28, 0.72, 0.63]))))
        rim = max(0.0, float(np.dot(nu, np.array([-0.2, 0.35, -0.91])))) ** 2
        ao = min(1.0, max(0.74, 0.76 + 0.24 * (float(pos[1]) / 1.4)))
        s = (0.64 + 0.46 * key) * ao + 0.10 * rim
        warm, cool = np.array([1.05, 1.00, 0.90]), np.array([0.86, 0.88, 1.02])
        c = s * (cool + (warm - cool) * min(1.0, key * 1.2))
        return (min(1.08, c[0]), min(1.06, c[1]), min(1.06, c[2]), 1.0)

    def tri(self, a, b, c, color, bone, inside=None, group=None, weights=None, uvs=None):
        a, b, c = (np.asarray(v, float) for v in (a, b, c))
        w = list(weights) if weights else [{bone: 1.0}] * 3
        uv_pts = list(uvs) if uvs else [(0.12, 0.12), (0.88, 0.22), (0.48, 0.88)]
        n = np.cross(b - a, c - a)
        if np.linalg.norm(n) < 1e-10:
            return
        if inside is not None and np.dot(n, (a + b + c) / 3.0 - np.asarray(inside, float)) < 0:
            b, c, n = c, b, -n
            w[1], w[2] = w[2], w[1]
            uv_pts[1], uv_pts[2] = uv_pts[2], uv_pts[1]
        for v, wv, (fx, fy) in zip((a, b, c), w, uv_pts):
            self.idx.append(len(self.pos))
            self.pos.append(v)
            self.fn.append(n)
            self.uv.append(swatch_uv(color, fx, fy))
            self.col.append(self._shade_for(n, v))
            self.wts.append(wv)
            self.grp.append(group)

    def quad(self, a, b, c, d, color, bone, inside=None, group=None, weights=None):
        wa = weights or [None] * 4
        self.tri(a, b, c, color, bone, inside, group, weights and [wa[0], wa[1], wa[2]], uvs=((0.08, 0.08), (0.92, 0.08), (0.92, 0.92)))
        self.tri(a, c, d, color, bone, inside, group, weights and [wa[0], wa[2], wa[3]], uvs=((0.08, 0.08), (0.92, 0.92), (0.08, 0.92)))

    def normals(self):
        """Normali per vertice: media pesata per area nel gruppo, faccia piatta altrimenti."""
        acc = {}
        keys = []
        for p, n, g in zip(self.pos, self.fn, self.grp):
            key = None if g is None else (g, *np.round(p, 5))
            keys.append(key)
            if key is not None:
                acc[key] = acc.get(key, 0.0) + n
        out = [acc[k] if k is not None else n for k, n in zip(keys, self.fn)]
        return np.array([v / (np.linalg.norm(v) or 1.0) for v in out], np.float32)

    def loft(self, rings, color, bone, n=10, caps=(True, True), phase=0.5, smooth=True, ring_weights=None):
        """rings: (cx, cy, cz, rx, rz) dal basso o dall'alto; bone o ring_weights per ring."""
        pts, centers = [], []
        for cx, cy, cz, rx, rz in rings:
            centers.append(np.array([cx, cy, cz]))
            pts.append([np.array([cx + math.sin(a) * rx, cy, cz + math.cos(a) * rz])
                        for a in (math.tau * (i + phase) / n for i in range(n))])
        colors = color if isinstance(color, list) else [color] * (len(rings) - 1)
        g = self.group() if smooth else None
        for r in range(len(rings) - 1):
            inside = (centers[r] + centers[r + 1]) / 2
            w_pair = None
            if ring_weights is not None:
                wa, wb = ring_weights[r], ring_weights[r + 1]
                w_pair = [wa, wa, wb, wb]
            for i in range(n):
                j = (i + 1) % n
                self.quad(pts[r][i], pts[r][j], pts[r + 1][j], pts[r + 1][i], colors[r], bone, inside, g, w_pair)
        for end, other, cap in ((0, 1, caps[0]), (-1, -2, caps[1])):
            if cap:
                inward = centers[end] + (centers[other] - centers[end]) * 0.5
                we = ring_weights[end] if ring_weights is not None else None
                w_tri = [we, we, we] if we is not None else None
                for i in range(n):
                    self.tri(pts[end][i], pts[end][(i + 1) % n], centers[end], colors[end], bone, inward, weights=w_tri)

    def box(self, c, size, color, bone, rot=None):
        c = np.asarray(c, float)
        h = np.asarray(size, float) / 2
        r = np.eye(3) if rot is None else rot
        p = [c + r @ (h * np.array([x, y, z])) for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)]
        for f in ((0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)):
            self.quad(p[f[0]], p[f[1]], p[f[2]], p[f[3]], color, bone, c)

    def leaf(self, spine, widths, color, bone, side=(1.0, 0.0, 0.0)):
        """Lama piatta a due facce lungo una spina di punti (piume, lembi)."""
        s = np.asarray(side, float)
        for i in range(len(spine) - 1):
            a, b = np.asarray(spine[i], float), np.asarray(spine[i + 1], float)
            q = (a - s * widths[i], a + s * widths[i], b + s * widths[i + 1], b - s * widths[i + 1])
            self.quad(q[0], q[1], q[2], q[3], color, bone)
            self.quad(q[3], q[2], q[1], q[0], color, bone)


def build_mesh() -> Mesh:
    m = Mesh()

    # ---------------- gambe (prismi esagonali regolari con cresta anteriore, niente tubi tondi)
    for side, s in (("L", 1.0), ("R", -1.0)):
        x = s * 0.11
        thigh, shin, foot = f"Thigh_{side}", f"Shin_{side}", f"Foot_{side}"
        m.loft([(x, 0.97, 0, 0.082, 0.088), (x, 0.74, 0.004, 0.086, 0.092), (x, 0.53, 0, 0.062, 0.066)],
               ["under", "plate"], thigh, n=10, phase=0.5, smooth=True)
        m.loft([(x, 0.90, 0.012, 0.090, 0.096), (x, 0.78, 0.018, 0.094, 0.100), (x, 0.66, 0.012, 0.078, 0.086)],
               "plate", thigh, n=10, phase=0.0, caps=(False, False), smooth=True)
        m.loft([(x, 0.905, 0.012, 0.092, 0.098), (x, 0.885, 0.012, 0.093, 0.099)],
               "gold", thigh, n=10, phase=0.0, caps=(False, False), smooth=True)
        # ginocchiera sfaccettata, schiniere con cresta, scarpa d'arme angolosa
        m.loft([(x, 0.58, 0.02, 0.058, 0.066), (x, 0.52, 0.048, 0.082, 0.078), (x, 0.46, 0.02, 0.056, 0.064)],
               "plate_shade", shin, n=10, phase=0.0, smooth=True)
        m.box((x, 0.52, 0.122), (0.040, 0.040, 0.030), "gold", shin, rot_z(45))
        m.loft([(x, 0.50, 0, 0.058, 0.064), (x, 0.38, -0.004, 0.074, 0.086), (x, 0.12, 0, 0.050, 0.058)],
               "plate", shin, n=10, phase=0.0, smooth=True)
        m.loft([(x, 0.17, 0, 0.062, 0.068), (x, 0.12, 0, 0.064, 0.070)],
               "gold", shin, n=10, phase=0.0, caps=(False, False), smooth=True)
        m.loft([(x, 0.14, -0.005, 0.056, 0.064), (x, 0.0, 0.0, 0.070, 0.084)],
               "plate_shade", foot, n=10, phase=0.5, smooth=True)
        m.box((x, 0.045, 0.095), (0.124, 0.088, 0.11), "plate_shade", foot)
        m.loft([(x, 0.0, 0.165, 0.060, 0.070), (x, 0.055, 0.155, 0.038, 0.048)],
               "plate", foot, n=10, phase=0.0, smooth=True)

    # ---------------- bacino, cotta di maglia ottagonale, cintura, scarselle, tabarro
    m.loft([(0, 0.875, 0, 0.188, 0.142), (0, 1.00, 0, 0.164, 0.120)],
           "mail", "Hips", n=10, phase=0.5, caps=(False, False), smooth=True)
    m.loft([(0, 0.90, 0, 0.120, 0.095), (0, 1.07, 0, 0.140, 0.100)],
           "under", "Hips", n=10, phase=0.5, smooth=True)
    m.loft([(0, 0.985, 0, 0.178, 0.135), (0, 1.045, 0, 0.170, 0.128)],
           "leather", "Hips", n=10, phase=0.5, caps=(False, True), smooth=True)
    m.box((0, 1.015, 0.135), (0.072, 0.062, 0.022), "gold", "Hips")
    m.box((0, 1.015, 0.149), (0.030, 0.026, 0.012), "gold_dark", "Hips")
    m.box((0.165, 0.95, 0.075), (0.070, 0.090, 0.055), "leather", "Hips", rot_y(62))
    m.box((0.168, 0.985, 0.090), (0.072, 0.022, 0.058), "gold_dark", "Hips", rot_y(62))
    # scarselle a piastre trapezoidali sui fianchi
    for side, s in (("L", 1.0), ("R", -1.0)):
        tw = [{"Hips": 0.85, f"Thigh_{side}": 0.15}, {"Hips": 0.65, f"Thigh_{side}": 0.35}]
        m.loft([(s * 0.172, 0.995, 0.0, 0.048, 0.102), (s * 0.198, 0.855, 0.0, 0.054, 0.114)],
               "plate_shade", "Hips", n=4, phase=0.5, smooth=False, ring_weights=tw)
        m.loft([(s * 0.198, 0.865, 0.0, 0.056, 0.116), (s * 0.200, 0.845, 0.0, 0.056, 0.116)],
               "gold", "Hips", n=4, phase=0.5, caps=(False, False), smooth=False, ring_weights=[tw[1], tw[1]])
    for bone, z, s in (("Tabard_F", 0.165, 1.0), ("Tabard_B", -0.165, -1.0)):
        spine = [(0, 0.99, z - s * 0.030), (0, 0.80, z + s * 0.018), (0, 0.62, z + s * 0.026)]
        m.leaf(spine, [0.092, 0.108, 0.112], "cloth", bone)
        m.leaf([(0, 0.62, z + s * 0.026), (0, 0.585, z + s * 0.027)], [0.112, 0.112], "white", bone)
        m.leaf([(0, 0.585, z + s * 0.027), (0, 0.52, z + s * 0.029)], [0.112, 0.0], "cloth", bone)
    sun(m, (0, 0.795, 0.195), 0.034, "Tabard_F", rot_x(-14))
    # fodero vuoto appeso alla cintura sul fianco sinistro, inclinato all'indietro
    tilt = rot_z(-4) @ rot_x(24)
    m.box((0.205, 0.690, -0.170), (0.040, 0.640, 0.072), "leather", "Hips", tilt)
    m.box((0.205, 0.970, -0.045), (0.050, 0.070, 0.084), "gold", "Hips", tilt)
    m.box((0.206, 0.410, -0.296), (0.048, 0.080, 0.080), "gold", "Hips", tilt)
    m.box((0.207, 0.700, -0.166), (0.046, 0.020, 0.078), "gold_dark", "Hips", tilt)

    # ---------------- busto (corazza ottagonale con carena centrale netta + gorgiera)
    m.loft([(0, 1.04, 0, 0.128, 0.094), (0, 1.16, 0, 0.120, 0.090), (0, 1.30, 0, 0.158, 0.114)],
           ["plate_shade", "plate"], "Spine", n=10, phase=0.5, caps=(False, False), smooth=True)
    m.loft([(0, 1.25, 0.006, 0.168, 0.128), (0, 1.34, 0.018, 0.206, 0.162), (0, 1.44, 0.016, 0.214, 0.158),
            (0, 1.50, 0, 0.192, 0.122), (0, 1.55, 0, 0.102, 0.086)],
           "plate", "Chest", n=10, phase=0.0, smooth=True)
    m.loft([(0, 1.25, 0.006, 0.172, 0.132), (0, 1.275, 0.008, 0.180, 0.138)],
           "gold", "Chest", n=10, phase=0.0, caps=(False, False), smooth=True)
    sun(m, (0, 1.39, 0.186), 0.042, "Chest")
    m.loft([(0, 1.505, 0, 0.150, 0.128), (0, 1.545, 0, 0.128, 0.112), (0, 1.600, 0, 0.088, 0.086)],
           "plate_shade", "Chest", n=10, phase=0.0, caps=(False, False), smooth=True)
    m.loft([(0, 1.55, 0, 0.064, 0.064), (0, 1.66, 0, 0.062, 0.062)],
           "under", "Neck", n=10, phase=0.5, smooth=True)
    build_cape(m)

    # ---------------- braccia a piastre esagonali regolari (niente tubi tondi)
    for side, s in (("L", 1.0), ("R", -1.0)):
        x = s * 0.245
        ua, fa, hand = f"UpperArm_{side}", f"Forearm_{side}", f"Hand_{side}"

        # Sotto-manica esagonale continua
        sleeve_w = [
            {"Chest": 0.55, ua: 0.45},
            {ua: 0.85, "Chest": 0.15},
            {ua: 0.50, fa: 0.50},
            {fa: 0.88, ua: 0.12},
            {fa: 0.45, hand: 0.55},
        ]
        m.loft([
            (x - s * 0.042, 1.45, 0.0, 0.076, 0.076),
            (x, 1.32, 0.0, 0.062, 0.064),
            (x, 1.15, 0.0, 0.054, 0.056),
            (x, 1.00, 0.0, 0.052, 0.054),
            (x, 0.865, 0.0, 0.045, 0.047),
        ], ["under", "under", "under", "under"], ua, n=10, phase=0.5, smooth=True, ring_weights=sleeve_w)

        # Spallaccio esagonale scolpito a 2 lame (ingrandito dopo: il sinistro più del destro)
        pauldron_start = len(m.pos)
        pauldron_w = [
            {"Chest": 0.35, ua: 0.65},
            {"Chest": 0.48, ua: 0.52},
            {"Chest": 0.65, ua: 0.35},
        ]
        m.loft([
            (x + s * 0.022, 1.420, 0.0, 0.104, 0.106),
            (x + s * 0.005, 1.500, 0.0, 0.092, 0.098),
            (x - s * 0.015, 1.542, 0.0, 0.044, 0.056),
        ], "plate", ua, n=10, phase=0.5, smooth=True, ring_weights=pauldron_w)
        m.loft([
            (x + s * 0.026, 1.404, 0.0, 0.110, 0.110),
            (x + s * 0.022, 1.425, 0.0, 0.107, 0.108),
        ], "gold", ua, n=10, phase=0.5, caps=(False, False), smooth=True, ring_weights=[pauldron_w[0], pauldron_w[0]])
        m.loft([
            (x + s * 0.012, 1.345, 0.0, 0.082, 0.086),
            (x + s * 0.022, 1.412, 0.0, 0.096, 0.098),
        ], "plate_shade", ua, n=10, phase=0.5, caps=(False, False), smooth=True, ring_weights=[{ua: 0.85, "Chest": 0.15}, pauldron_w[0]])

        scale_range(m, pauldron_start, len(m.pos), (x, 1.44, 0.0), 1.30 if side == "L" else 1.10)
        if side == "L":  # una lama in più e un sole sul lato scudo
            m.loft([(x + s * 0.040, 1.318, 0.0, 0.118, 0.120), (x + s * 0.034, 1.372, 0.0, 0.124, 0.126)],
                   "plate_shade", ua, n=10, phase=0.5, caps=(False, False), smooth=True,
                   ring_weights=[{ua: 0.9, "Chest": 0.1}, {ua: 0.8, "Chest": 0.2}])
            sun(m, (x + s * 0.118, 1.470, 0.0), 0.024, ua, rot_y(90))

        # Cannone superiore esagonale
        m.loft([(x, 1.335, 0, 0.066, 0.068), (x, 1.205, 0, 0.058, 0.060)], "plate", ua, n=10, phase=0.5, smooth=True)

        # Cubitiera sfaccettata sul gomito
        couter_w = [{ua: 0.30, fa: 0.70}] * 3
        m.loft([(x, 1.195, -0.004, 0.056, 0.058), (x, 1.150, -0.022, 0.072, 0.072), (x, 1.105, -0.004, 0.054, 0.056)],
               "plate_shade", fa, n=10, phase=0.0, smooth=True, ring_weights=couter_w)
        m.box((x + s * 0.056, 1.150, -0.012), (0.018, 0.048, 0.054), "gold", fa)

        # Bracciale avambraccio esagonale scolpito
        vambrace_w = [{fa: 1.0}, {fa: 1.0}, {fa: 0.72, hand: 0.28}]
        m.loft([(x, 1.115, 0, 0.055, 0.057), (x, 1.015, 0, 0.063, 0.063), (x, 0.880, 0, 0.047, 0.049)],
               "plate", fa, n=10, phase=0.5, smooth=True, ring_weights=vambrace_w)
        m.loft([(x, 0.925, 0, 0.059, 0.059), (x, 0.872, 0, 0.053, 0.053)],
               "gold", fa, n=10, phase=0.5, caps=(False, False), smooth=True, ring_weights=[{fa: 0.85, hand: 0.15}, {fa: 0.55, hand: 0.45}])

        # Guanto d'arme prismatico
        m.loft([(x, 0.875, 0.0, 0.048, 0.050), (x, 0.815, 0.005, 0.044, 0.052), (x, 0.770, 0.014, 0.036, 0.044)],
               ["plate_shade", "leather"], hand, n=10, phase=0.5, smooth=True,
               ring_weights=[{fa: 0.30, hand: 0.70}, {hand: 1.0}, {hand: 1.0}])
        hand_start = len(m.pos)
        m.box((x + s * 0.026, 0.815, 0.004), (0.020, 0.074, 0.082), "plate", hand)      # dorso
        for k, z in enumerate((-0.030, -0.010, 0.010, 0.030)):                             # quattro dita
            for ang, ln in ((-35.0, 0.030), (-95.0, 0.028), (-150.0, 0.024)):
                a = math.radians(ang)
                c = (x + s * 0.036 * math.cos(a), 0.800 + 0.036 * math.sin(a), z)
                m.box(c, (ln, 0.020, 0.017), "plate_shade" if ang > -60 else "leather", hand,
                      rot_z(s * (ang + 90.0)) if s > 0 else rot_z(-(ang + 90.0)))
            m.box((x + s * 0.040, 0.776 + 0.004 * (k % 2), z), (0.010, 0.012, 0.016), "gold_dark", hand)  # nocche
        m.box((x - s * 0.026, 0.832, 0.040), (0.022, 0.020, 0.040), "plate_shade", hand, rot_x(-20))  # pollice
        scale_range(m, hand_start, len(m.pos), (x, 0.80, 0.0), 1.18)

    # ---------------- spada (impugnata nella destra, lama verso +Z)
    g = POS["Sword"]

    def sw(z, y=0.0, x=0.0):
        return (g[0] + x, g[1] + y, g[2] + z)

    m.box(sw(0.0), (0.030, 0.034, 0.170), "leather", "Sword")
    for z in (-0.045, 0.0, 0.045):
        m.box(sw(z), (0.034, 0.038, 0.012), "gold_dark", "Sword")
    m.box(sw(-0.108), (0.050, 0.056, 0.048), "gold", "Sword", rot_z(45))
    m.box(sw(0.098), (0.046, 0.230, 0.030), "gold", "Sword")
    for y in (-0.122, 0.122):
        m.box(sw(0.106, y), (0.052, 0.034, 0.046), "gold_dark", "Sword")
    m.box(sw(0.098, x=0.0), (0.056, 0.040, 0.036), "red", "Sword", rot_x(45))
    zs = [0.112, 0.20, 0.82, 0.98]
    ws = [0.048, 0.060, 0.048, 0.0]
    for i in range(3):
        for sx in (-1.0, 1.0):
            for sy in (-1.0, 1.0):
                a, b = sw(zs[i], sy * ws[i]), sw(zs[i + 1], sy * ws[i + 1])
                ra, rb = sw(zs[i], 0, sx * 0.017), sw(zs[i + 1], 0, sx * 0.017 if i < 2 else 0.0)
                m.quad(a, b, rb, ra, "blade" if sy > 0 else "blade_dark", "Sword", sw((zs[i] + zs[i + 1]) / 2))
    for sx in (-1.0, 1.0):
        m.box(sw(0.42, 0, sx * 0.021), (0.004, 0.016, 0.52), "gold_dark", "Sword")

    helmet_start = len(m.pos)
    build_helmet(m)
    scale_range(m, helmet_start, len(m.pos), (0.0, 1.60, 0.0), 1.08)
    return m


def scale_range(m: Mesh, start, end, pivot, k):
    """Ingrandisce un pezzo già costruito attorno a un perno (le normali non cambiano)."""
    pv = np.asarray(pivot, float)
    for i in range(start, end):
        m.pos[i] = pv + (np.asarray(m.pos[i], float) - pv) * k


def sun(m: Mesh, center, radius, bone, rot=None):
    """Il sole: disco d'oro bombato e otto raggi, sulla faccia rivolta a +Z."""
    c = np.asarray(center, float)
    r = np.eye(3) if rot is None else rot
    put = lambda x, y, z=0.0: c + r @ np.array([x, y, z])
    behind = put(0, 0, -0.05)
    n = 12
    rim = [put(math.cos(math.tau * i / n) * radius, math.sin(math.tau * i / n) * radius) for i in range(n)]
    tip = put(0, 0, radius * 0.35)
    g = m.group()
    for i in range(n):
        m.tri(rim[i], rim[(i + 1) % n], tip, "gold", bone, behind, g)
    for k in range(8):
        a = math.tau * (k + 0.5) / 8
        long = radius * (1.85 if k % 2 == 0 else 1.5)
        side = radius * 0.30
        base = (math.cos(a) * radius * 0.9, math.sin(a) * radius * 0.9)
        perp = (-math.sin(a) * side, math.cos(a) * side)
        m.tri(put(base[0] + perp[0], base[1] + perp[1], 0.005), put(base[0] - perp[0], base[1] - perp[1], 0.005),
              put(math.cos(a) * long, math.sin(a) * long, 0.005), "gold_dark" if k % 2 else "gold", bone, behind)


def build_cape(m: Mesh):
    """Mantello zafferano con fodera scura: si attacca sotto gli spallacci e si piega su due ossa."""
    rows = [  # y, z al centro, z ai bordi, mezza larghezza, pesi, colore della fascia sotto
        (1.525, -0.150, -0.104, 0.165, {"Chest": 1.0}, "cloth"),
        (1.420, -0.172, -0.116, 0.190, {"Chest": 0.35, "Cape_1": 0.65}, "cloth"),
        (1.270, -0.184, -0.128, 0.212, {"Cape_1": 1.0}, "cloth"),
        (1.100, -0.200, -0.140, 0.236, {"Cape_1": 0.5, "Cape_2": 0.5}, "cloth"),
        (0.920, -0.222, -0.158, 0.262, {"Cape_2": 1.0}, "cloth"),
        (0.770, -0.240, -0.174, 0.284, {"Cape_2": 1.0}, "gold"),
        (0.735, -0.244, -0.178, 0.290, {"Cape_2": 1.0}, None),
    ]
    cols = 12
    grid = []
    for y, zc, ze, hw, w, _ in rows:
        drop = (1.525 - y) / (1.525 - 0.735)          # 0 in cima, 1 all'orlo: le pieghe si aprono scendendo
        fold = lambda u: -0.018 * (0.2 + 0.8 * drop) * math.cos(u * math.pi * 3.0)
        row = len(grid)
        def tear(u, i):  # strappo: solo sul lato destro (u < 0), solo nelle file basse
            side = min(1.0, max(0.0, (-u - 0.1) / 0.6))
            jag = 1.0 if i % 2 == 0 else 0.55
            return 0.17 * side * jag * {3: 0.2, 4: 0.5, 5: 1.0, 6: 1.0}.get(row, 0.0)
        grid.append([(np.array([u * hw, y + (0.014 * math.cos(u * math.pi * 3.0) if y < 0.8 else 0.0) + tear(u, i),
                                ze + (zc - ze) * (1 - u * u) + fold(u)]), w)
                     for i, u in enumerate(-1 + 2 * i / cols for i in range(cols + 1))])
    outer, inner = m.group(), m.group()
    for r in range(len(rows) - 1):
        for i in range(cols):
            q = (grid[r][i], grid[r][i + 1], grid[r + 1][i + 1], grid[r + 1][i])
            p = [v[0] for v in q]
            w = [v[1] for v in q]
            mid = sum(p) / 4
            m.quad(*p, rows[r][5], "Chest", mid + np.array([0, 0, 0.3]), outer, w)
            m.quad(*p, "cloth_dark" if rows[r][5] == "cloth" else rows[r][5], "Chest", mid - np.array([0, 0, 0.3]), inner, w)
    # fermagli d'oro sotto gli spallacci
    for s in (-1.0, 1.0):
        m.box((s * 0.160, 1.505, -0.100), (0.050, 0.050, 0.020), "gold", "Chest", rot_z(45))


def build_helmet(m: Mesh):
    """Grande elmo tondo: calotta liscia, fessura degli occhi, fori di respirazione, cresta a spazzola."""
    m.loft([(0, 1.600, -0.004, 0.110, 0.122), (0, 1.660, 0.000, 0.128, 0.142), (0, 1.745, 0.000, 0.134, 0.148),
            (0, 1.815, -0.004, 0.124, 0.136), (0, 1.865, -0.010, 0.094, 0.104), (0, 1.893, -0.014, 0.046, 0.052),
            (0, 1.900, -0.015, 0.004, 0.004)], "plate", "Head", n=16, phase=0.0)
    m.loft([(0, 1.588, -0.004, 0.118, 0.130), (0, 1.614, -0.004, 0.122, 0.134)],
           "gold", "Head", n=16, phase=0.0, caps=(False, False))
    # fessura degli occhi: una fascia scura che segue la curva del volto, con un bordo d'oro sopra
    def band(y0, y1, half_angle, color, out=0.004):
        g = m.group()
        steps = 8
        for i in range(steps):
            a0 = math.radians(-half_angle + 2 * half_angle * i / steps)
            a1 = math.radians(-half_angle + 2 * half_angle * (i + 1) / steps)
            pt = lambda a, y: (math.sin(a) * (0.134 + out), y, math.cos(a) * (0.148 + out))
            m.quad(pt(a0, y0), pt(a1, y0), pt(a1, y1), pt(a0, y1), color, "Head", (0, (y0 + y1) / 2, 0), g)
    band(1.732, 1.758, 62, "black", 0.003)
    band(1.758, 1.772, 66, "gold", 0.006)
    # fori di respirazione: tre file sul lato destro del volto, come i grandi elmi da torneo
    for row in range(3):
        for col in range(3):
            a = math.radians(-14 - col * 12)
            y = 1.692 - row * 0.024
            m.box((math.sin(a) * 0.140, y, math.cos(a) * 0.154), (0.010, 0.010, 0.008), "black", "Head", rot_y(math.degrees(a)))
    # fascia d'oro verticale dalla fronte al mento, in rilievo
    for (y0, z0), (y1, z1) in zip([(1.885, 0.050), (1.86, 0.10), (1.82, 0.135), (1.775, 0.150)],
                                  [(1.86, 0.10), (1.82, 0.135), (1.775, 0.150), (1.772, 0.151)]):
        ln = math.hypot(y1 - y0, z1 - z0) + 0.006
        m.box((0, (y0 + y1) / 2, (z0 + z1) / 2 + 0.004), (0.020, 0.012, ln), "gold", "Head",
              rot_x(math.degrees(math.atan2(y0 - y1, z1 - z0))))
    m.box((0, 1.660, 0.152), (0.018, 0.120, 0.010), "gold", "Head", rot_x(10))

    # cresta a spazzola: un nastro pieno che corre sulla calotta, dentellato in cima
    def crest_point(phi, h):
        base = np.array([0.0, 1.745 + 0.150 * math.sin(phi), -0.010 + 0.152 * math.cos(phi)])
        outward = np.array([0.0, math.sin(phi), math.cos(phi)])
        return base + outward * h
    k = 22
    phis = [math.radians(62 + (205 - 62) * i / k) for i in range(k + 1)]
    heights = []
    for i in range(k + 1):
        u = i / k
        h = 0.05 + 0.10 * math.sin(math.pi * min(1.0, u * 1.15)) ** 0.7
        heights.append(h * (0.86 if i % 2 else 1.0))
    widths = [0.034 + 0.040 * math.sin(math.pi * i / k) ** 0.5 for i in range(k + 1)]
    side_g = m.group()
    for i in range(k):
        b0, b1 = crest_point(phis[i], -0.01), crest_point(phis[i + 1], -0.01)
        t0, t1 = crest_point(phis[i], heights[i]), crest_point(phis[i + 1], heights[i + 1])
        w0, w1 = widths[i], widths[i + 1]
        # la spazzola è rigida sull'elmo: piegandola con un osso, nei salti le facce si rovesciavano
        # e sparivano. Ondeggia solo la coda (Crest_2).
        wb = [{"Head": 1.0}] * 4
        col = "red" if i % 3 else "red_dark"
        for sx in (-1.0, 1.0):
            off0, off1 = np.array([sx * w0, 0, 0]), np.array([sx * w1, 0, 0])
            m.quad(b0 + off0 * 0.8, b1 + off1 * 0.8, t1 + off1 * 0.62, t0 + off0 * 0.62, col, "Head",
                   (b0 + t1) / 2, side_g, wb[:2] + wb[2:][::-1])
        # cima
        m.quad(t0 + np.array([-w0 * 0.62, 0, 0]), t0 + np.array([w0 * 0.62, 0, 0]),
               t1 + np.array([w1 * 0.62, 0, 0]), t1 + np.array([-w1 * 0.62, 0, 0]), col, "Head",
               (b0 + b1) / 2, side_g, [{"Head": 1.0}] * 4)
    # testate davanti e dietro: vista di fronte la cresta resta piena, non una lama di carta
    for i, j in ((0, 1), (k, k - 1)):
        b, t = crest_point(phis[i], -0.01), crest_point(phis[i], heights[i])
        w = np.array([widths[i], 0, 0])
        m.quad(b - w * 0.8, b + w * 0.8, t + w * 0.62, t - w * 0.62, "red_dark", "Head",
               crest_point(phis[j], heights[j] * 0.5), None, [{"Head": 1.0}] * 4)

    # niente coda sotto la cresta: resta solo la spazzola sull'elmo


# =============================================================================
# ROTAZIONI
# =============================================================================
def rot_x(d):
    c, s = math.cos(math.radians(d)), math.sin(math.radians(d))
    return np.array([[1, 0, 0], [0, c, -s], [0, s, c]])


def rot_y(d):
    c, s = math.cos(math.radians(d)), math.sin(math.radians(d))
    return np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]])


def rot_z(d):
    c, s = math.cos(math.radians(d)), math.sin(math.radians(d))
    return np.array([[c, -s, 0], [s, c, 0], [0, 0, 1]])


def unit(v):
    v = np.asarray(v, float)
    return v / (np.linalg.norm(v) or 1.0)


def frame(direction, hint):
    a = unit(direction)
    b = np.asarray(hint, float) - a * np.dot(hint, a)
    if np.linalg.norm(b) < 1e-5:
        b = np.array([1.0, 0, 0]) - a * a[0]
    b = unit(b)
    return np.column_stack([a, b, np.cross(a, b)])


def align(bind_dir, bind_hint, new_dir, new_hint):
    return frame(new_dir, new_hint) @ frame(bind_dir, bind_hint).T


def to_quat(r):
    t = np.trace(r)
    if t > 0:
        s = math.sqrt(t + 1.0) * 2
        q = [(r[2, 1] - r[1, 2]) / s, (r[0, 2] - r[2, 0]) / s, (r[1, 0] - r[0, 1]) / s, s / 4]
    else:
        i = int(np.argmax(np.diag(r)))
        j, k = (i + 1) % 3, (i + 2) % 3
        s = math.sqrt(max(1e-12, 1.0 + r[i, i] - r[j, j] - r[k, k])) * 2
        q = [0.0, 0.0, 0.0, (r[k, j] - r[j, k]) / s]
        q[i] = s / 4
        q[j] = (r[j, i] + r[i, j]) / s
        q[k] = (r[k, i] + r[i, k]) / s
    return unit(q)


def two_bone(start, target, l1, l2, pole):
    """Ritorna (gomito/ginocchio, punta raggiunta)."""
    d = target - start
    dist = float(np.clip(np.linalg.norm(d), abs(l1 - l2) + 1e-3, l1 + l2 - 1e-4))
    u = unit(d)
    p = np.asarray(pole, float) - u * np.dot(pole, u)
    p = unit(p)
    a = (l1 * l1 - l2 * l2 + dist * dist) / (2 * dist)
    h = math.sqrt(max(0.0, l1 * l1 - a * a))
    return start + u * a + p * h, start + u * dist


# =============================================================================
# POSA -> rotazioni locali delle ossa
# =============================================================================
BASE = dict(
    hips=(0.0, -0.035, 0.0), turn=0.0, lean=3.0, roll=0.0,      # bacino
    twist=0.0, bend=2.0, side=0.0,                              # busto
    look=(0.0, 0.0),                                            # testa: giro, inclinazione
    foot_l=(0.14, 0.09, 0.07), foot_r=(-0.14, 0.09, -0.09),     # caviglie
    pitch_l=0.0, pitch_r=0.0, out_l=12.0, out_r=-22.0,
    hand_r=(-0.35, 0.94, 0.14), elbow_r=(-0.38, -0.1, -1.0),
    hand_l=(0.33, 0.93, 0.09), elbow_l=(0.38, -0.1, -1.0),
    blade=(-0.20, -0.42, 0.88), edge=(0.0, 0.9, 0.43),
    grip=0.0,                                                   # 1 = sinistra sull'elsa
    air=0.0, crest=0.0, flap=0.0,
    cape=(3.0, 5.0),                                            # mantello: alzata delle due ossa
)


def P(base=None, **kw):
    pose = dict(BASE if base is None else base)
    pose.update(kw)
    return pose


def solve(p: dict):
    world = {"Root": np.eye(3)}
    where = {"Root": np.zeros(3)}

    def place(name, rot):
        parent = PARENT[name]
        where[name] = where[parent] + world[parent] @ (POS[name] - POS[parent])
        world[name] = rot

    hips_rot = rot_y(p["turn"]) @ rot_x(p["lean"]) @ rot_z(p["roll"])
    where["Hips"] = POS["Hips"] + np.array(p["hips"], float)
    world["Hips"] = hips_rot
    spine = hips_rot @ rot_y(p["twist"] * 0.45) @ rot_x(p["bend"] * 0.5) @ rot_z(p["side"] * 0.5)
    place("Spine", spine)
    chest = spine @ rot_y(p["twist"] * 0.55) @ rot_x(p["bend"] * 0.5) @ rot_z(p["side"] * 0.5)
    place("Chest", chest)
    # la testa resta in buona parte rivolta avanti anche quando il busto si torce
    head = rot_y(p["turn"] * 0.35 + p["twist"] * 0.25 + p["look"][0]) @ rot_x(p["lean"] * 0.4 + p["bend"] * 0.4 + p["look"][1])
    place("Neck", world["Chest"])
    place("Head", head)
    place("Crest_1", head @ rot_x(p["crest"] * 0.5))
    place("Crest_2", head @ rot_x(p["crest"] * 1.3))

    # gambe
    for side, s in (("L", 1.0), ("R", -1.0)):
        low = side.lower()
        thigh, shin, foot = f"Thigh_{side}", f"Shin_{side}", f"Foot_{side}"
        start = where["Hips"] + hips_rot @ (POS[thigh] - POS["Hips"])
        yaw = p["turn"] * 0.4 + p[f"out_{low}"]
        fwd = rot_y(yaw) @ np.array([0.0, 0.0, 1.0])
        knee, ankle = two_bone(start, np.array(p[f"foot_{low}"], float), 0.43, 0.43, fwd)
        down = np.array([0.0, -1.0, 0.0])
        # il ginocchio piega attorno a un asse fisso: da lì il "davanti" di coscia e stinco,
        # sempre definito (in ginocchio lo stinco orizzontale si girava di 180 gradi)
        hinge = rot_y(yaw) @ np.array([1.0, 0.0, 0.0])
        place(thigh, align(down, (0, 0, 1), knee - start, np.cross(unit(knee - start), hinge)))
        place(shin, align(down, (0, 0, 1), ankle - knee, np.cross(unit(ankle - knee), hinge)))
        place(foot, rot_y(yaw) @ rot_x(p[f"pitch_{low}"]))

    # braccia (bersagli in spazio modello, trasporto parallelo al gomito + pronazione polso)
    blade = unit(p["blade"])
    for side in ("R", "L"):
        low = side.lower()
        ua, fa, hand = f"UpperArm_{side}", f"Forearm_{side}", f"Hand_{side}"
        start = where["Chest"] + world["Chest"] @ (POS[ua] - POS["Chest"])
        target = np.array(p[f"hand_{low}"], float)
        if side == "L" and p["grip"] > 0.0:
            held = where["Hand_R"] + world["Hand_R"] @ (POS["Sword"] - POS["Hand_R"]) - blade * 0.075
            target = target * (1 - p["grip"]) + (held + np.array([0.02, 0.04, 0.0])) * p["grip"]
        # direzione del gomito: il polo della posa, preso di traverso alla linea spalla-mano;
        # se il polo è quasi allineato a quella linea scivola con dolcezza su "indietro e in fuori".
        # La stessa direzione piega il braccio e ne decide la torsione: niente giri improvvisi.
        sgn = 1.0 if side == "L" else -1.0
        # direzione naturale del gomito: a braccio libero indietro e in fuori,
        # a due mani sull'elsa in fuori e un po' avanti (vale sia sopra la testa sia davanti al petto)
        g = p["grip"] if side == "L" else 0.0
        natural = world["Chest"] @ unit(np.array([0.6 * sgn, 0.0, -0.8]) * (1 - g) + np.array([0.75 * sgn, -0.35, 0.15]) * g)
        pole = unit(np.array(p[f"elbow_{low}"], float))
        pole = unit(pole * (1 - g) + natural * g)
        # mano troppo vicina alla spalla (a metà presa): la si scosta, se no il braccio non sa dove girarsi
        reach = float(np.linalg.norm(target - start))
        target = target + natural * max(0.0, 0.30 - reach)
        line = unit(target - start)
        p_line = pole - line * float(np.dot(pole, line))
        rest = natural - line * float(np.dot(natural, line))
        hint = p_line + max(0.0, 0.45 - float(np.linalg.norm(p_line))) * unit(rest)
        elbow, wrist = two_bone(start, target, 0.30, 0.28, hint)
        down = np.array([0.0, -1.0, 0.0])
        ua_dir = unit(elbow - start)
        fa_dir = unit(wrist - elbow)
        ua_rot = align(down, (0, 0, -1), ua_dir, hint)
        place(ua, ua_rot)

        # Trasporto lungo l'asse di cerniera del gomito (+X locale): zero singolarità a 90°!
        ua_side = ua_rot @ np.array([1.0, 0.0, 0.0])
        hinge_back = np.cross(ua_side, fa_dir)
        fa_back = unit(hinge_back) if np.linalg.norm(hinge_back) > 1e-4 else (ua_rot @ np.array([0.0, 0.0, -1.0]))

        if side == "R":
            hand_rot = align((0, 0, 1), (0, 1, 0), blade, p["edge"])
            hand_back = hand_rot @ np.array([0.0, 0.0, -1.0])
            if np.dot(fa_back, hand_back) > 0.30:
                fa_hint = unit(0.70 * fa_back + 0.30 * hand_back)
            else:
                fa_hint = fa_back
            fa_rot = align(down, (0, 0, -1), fa_dir, fa_hint)
            place(fa, fa_rot)
            place(hand, hand_rot)
        else:
            fa_rot = align(down, (0, 0, -1), fa_dir, fa_back)
            place(fa, fa_rot)
            place(hand, fa_rot @ rot_x(-14 if p["grip"] > 0.5 else -12))
    place("Sword", world["Hand_R"])

    # il tabarro segue la coscia più avanti / più indietro
    pitches = []
    for side in ("L", "R"):
        d = hips_rot.T @ (world[f"Thigh_{side}"] @ np.array([0.0, -1.0, 0.0]))
        pitches.append(math.degrees(math.atan2(d[2], -d[1])))
    # (con un limite: oltre i 32 gradi i lembi si vedevano di taglio come stecchi)
    place("Tabard_F", hips_rot @ rot_x(-min(32.0, max(0.0, max(pitches)) + p["flap"])))
    place("Tabard_B", hips_rot @ rot_x(min(32.0, max(0.0, -min(pitches)) + p["flap"])))
    # il mantello pende: compensa in parte l'inclinazione del busto e si scosta dalle gambe
    body = p["lean"] + p["bend"]
    c1 = max(0.0, p["cape"][0] - body * 0.5)
    c2 = max(0.0, max(p["cape"][1], max(0.0, -min(pitches)) * 0.8 + 4.0) - body * 0.8)
    place("Cape_1", world["Chest"] @ rot_x(c1))
    place("Cape_2", world["Chest"] @ rot_x(c2))

    local = {}
    for name, parent, _ in JOINTS[1:]:
        local[name] = to_quat(world[parent].T @ world[name])
    hips_pos = where["Hips"] + np.array([0.0, p["air"], 0.0])
    return local, hips_pos


# =============================================================================
# ANIMAZIONI
# =============================================================================
def blade_slerp(a, b, k):
    qa = to_quat(frame(a["blade"], a["edge"]))
    qb = to_quat(frame(b["blade"], b["edge"]))
    if np.dot(qa, qb) < 0:
        qb = -qb
    dot = float(np.clip(np.dot(qa, qb), -1.0, 1.0))
    if dot > 0.9995:
        q = unit(qa * (1 - k) + qb * k)
    else:
        th = math.acos(dot)
        q = (math.sin((1 - k) * th) * qa + math.sin(k * th) * qb) / math.sin(th)
    x, y, z, w = q
    r = np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                  [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                  [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])
    return r[:, 0], r[:, 1]


def ease(t):
    return t * t * (3 - 2 * t)


def keyframes(keys):
    """keys: lista di (tempo, posa, curva) con curva 'soft', 'in' (accelera), 'out' o 'lin'."""
    def at(t):
        if t <= keys[0][0]:
            return keys[0][1]
        for (t0, a, _), (t1, b, curve) in zip(keys, keys[1:]):
            if t <= t1:
                k = (t - t0) / (t1 - t0)
                k = {"soft": ease(k), "in": k * k, "out": 1 - (1 - k) ** 2, "lin": k}[curve]
                out = {n: np.asarray(a[n], float) * (1 - k) + np.asarray(b[n], float) * k for n in a}
                # la lama ruota, non si accorcia: le direzioni si interpolano come rotazioni.
                # (mescolarle come vettori le faceva passare per lo zero e la spada saltava)
                out["blade"], out["edge"] = blade_slerp(a, b, k)
                return out
        return keys[-1][1]
    return at


def idle(t):
    a = math.tau * t / 2.4
    breath, sway = math.sin(a * 2), math.sin(a)
    return P(hips=(0.012 * sway, -0.035 - 0.006 * breath, 0.0), bend=2.0 + 1.6 * breath, roll=0.8 * sway,
             look=(7.0 * math.sin(a), -1.0), hand_r=(-0.37, 0.93 + 0.008 * breath, 0.13),
             hand_l=(0.34, 0.92 + 0.010 * breath, 0.07), crest=3.0 * math.sin(a * 2 - 0.7))


def gait(t, length, stride, lift, stance, crouch, lean, arm, running):
    u = (t / length) % 1.0

    def foot(phase, x):
        v = (u + phase) % 1.0
        if v < stance:                      # a terra: scorre all'indietro a velocità costante
            k = v / stance
            z, y, pitch = stride * (0.5 - k), 0.09, -14.0 * max(0.0, 1 - k * 5) + 24.0 * max(0.0, k - 0.75) * 4
            y += 0.05 * max(0.0, k - 0.8) * 5
        else:                               # in volo verso avanti
            k = (v - stance) / (1 - stance)
            z = stride * (-0.5 + ease(k))
            y = 0.09 + 0.05 * (1 - k) ** 2 + lift * math.sin(math.pi * k)
            pitch = 36.0 * (1 - k) - 14.0 * k
        return (x, y, z), pitch

    fl, pl = foot(0.0, 0.11)
    fr, pr = foot(0.5, -0.11)
    swing = math.cos(math.tau * u)                      # +1 = piede sinistro avanti
    bob = -math.cos(math.tau * u * 2) * (0.035 if running else 0.018)
    pose = P(hips=(0.014 * math.sin(math.tau * u), -crouch + (-bob if running else bob), 0.0),
             turn=-5.0 * swing, twist=(14.0 if running else 11.0) * swing, lean=lean, roll=2.2 * math.sin(math.tau * u),
             foot_l=fl, foot_r=fr, pitch_l=pl, pitch_r=pr, out_l=4.0, out_r=-4.0,
             crest=(16.0 if running else 6.0) + 8.0 * math.sin(math.tau * u * 2 - 1.0),
             flap=3.0 if running else 0.0,
             cape=((12.0, 22.0) if running else (5.0, 9.0)) + np.array([3.0, 6.0]) * math.sin(math.tau * u * 2 + 0.6))
    if running:
        # carica: la spada resta davanti al corpo, punta in avanti e un po' in alto;
        # la destra la tiene ferma all'altezza della vita, la sinistra oscilla opposta alle gambe
        # sinistra ferma: gomito piegato, pugno davanti al fianco (niente oscillazione)
        pose.update(hand_l=(0.30, 1.05, 0.12), elbow_l=(0.45, -0.25, -1.0),
                    hand_r=(-0.20, 1.06 + 0.025 * swing, 0.30 + 0.03 * swing), elbow_r=(-0.85, -0.45, -0.3),
                    blade=(0.18, 0.30, 0.94), edge=(0.0, 0.95, -0.30))
    else:
        pose.update(hand_l=(0.34, 0.93 + 0.02 * abs(swing), 0.04 - arm * swing),
                    hand_r=(-0.37, 0.94, 0.08 + arm * 0.4 * swing))
    return pose


# Velocità a cui i piedi non scivolano: passo / (appoggio * durata del ciclo).
# Il gioco le usa per regolare la velocità delle animazioni (knight.gd).
WALK_LEN, RUN_LEN = 0.9, 0.62
WALK_GROUND_SPEED = 0.68 / (0.60 * WALK_LEN)
RUN_GROUND_SPEED = 0.80 / (0.38 * RUN_LEN)


def walk(t):
    return gait(t, WALK_LEN, 0.68, 0.09, 0.60, 0.075, 6.0, 0.22, False)


def run(t):
    return gait(t, RUN_LEN, 0.80, 0.22, 0.38, 0.115, 18.0, 0.30, True)


STAND = P()
CROUCH = P(hips=(0.0, -0.22, -0.04), lean=18.0, bend=12.0, look=(0.0, -12.0), foot_l=(0.17, 0.09, 0.09), foot_r=(-0.17, 0.09, -0.11),
           hand_r=(-0.43, 0.80, -0.08), hand_l=(0.40, 0.82, -0.06), blade=(-0.30, -0.45, 0.60), crest=-12.0, cape=(2.0, 3.0))
TAKEOFF = P(hips=(0.0, 0.0, 0.03), lean=8.0, bend=-6.0, look=(0.0, -8.0), foot_l=(0.13, 0.15, -0.02), foot_r=(-0.13, 0.12, -0.14),
            pitch_l=38.0, pitch_r=45.0, hand_r=(-0.44, 1.35, 0.20), hand_l=(0.42, 1.45, 0.20), blade=(-0.3, 0.5, 0.8), crest=28.0, air=0.18, flap=4.0, cape=(0.0, 0.0))
APEX = P(hips=(0.0, -0.03, 0.0), lean=12.0, bend=6.0, foot_l=(0.14, 0.42, 0.17), foot_r=(-0.15, 0.34, -0.20), pitch_l=10.0, pitch_r=40.0,
         hand_r=(-0.52, 1.28, 0.05), hand_l=(0.50, 1.35, 0.10), blade=(-0.55, 0.15, 0.82), crest=8.0, air=0.62, flap=8.0, cape=(18.0, 32.0))
FALL = P(APEX, hips=(0.0, -0.01, 0.0), foot_l=(0.15, 0.20, 0.12), foot_r=(-0.15, 0.17, -0.10), pitch_l=-6.0, pitch_r=16.0,
         hand_r=(-0.54, 1.30, 0.02), hand_l=(0.52, 1.36, 0.05), crest=-34.0, air=0.30, flap=26.0, cape=(42.0, 72.0))
LANDING = P(CROUCH, hips=(0.0, -0.27, -0.03), lean=24.0, hand_r=(-0.46, 0.72, 0.16), hand_l=(0.42, 0.70, 0.20), crest=26.0, cape=(10.0, 16.0))

jump = keyframes([(0.0, STAND, "soft"), (0.18, CROUCH, "soft"), (0.30, TAKEOFF, "in"), (0.55, APEX, "out"),
                  (0.78, FALL, "in"), (0.88, LANDING, "out"), (1.25, STAND, "soft")])
jump_start = keyframes([(0.0, STAND, "soft"), (0.12, CROUCH, "out"), (0.24, P(TAKEOFF, air=0.0), "in")])


def jump_air(t):
    pose = P(FALL, air=0.0)
    pose["crest"] = -30.0 + 6.0 * math.sin(math.tau * t / 0.5)
    pose["cape"] = (42.0 + 5.0 * math.sin(math.tau * t / 0.5), 72.0 + 9.0 * math.sin(math.tau * t / 0.5 + 0.8))
    return pose


land = keyframes([(0.0, P(FALL, air=0.0), "soft"), (0.10, LANDING, "out"), (0.45, STAND, "soft")])

# --- fendenti -----------------------------------------------------------------
STANCE = dict(foot_l=(0.17, 0.09, 0.22), foot_r=(-0.17, 0.09, -0.22), out_l=4.0, out_r=-35.0)
LUNGE = dict(foot_l=(0.18, 0.09, 0.36), foot_r=(-0.18, 0.09, -0.26), out_l=4.0, out_r=-36.0)

A1_WIND = P(**STANCE, hips=(-0.02, -0.11, -0.08), turn=-28.0, twist=-48.0, lean=5.0,
            hand_r=(-0.54, 1.24, -0.18), elbow_r=(-1.0, -0.35, -0.45), hand_l=(0.22, 1.18, 0.32),
            blade=(-0.62, 0.22, -0.75), edge=(-0.75, 0.1, 0.65), crest=-10.0, cape=(8.0, 14.0))
A1_MID = P(**LUNGE, hips=(0.0, -0.15, 0.08), turn=-6.0, twist=-8.0, lean=12.0,
           hand_r=(-0.38, 1.18, 0.42), elbow_r=(-1.0, -0.5, -0.3), hand_l=(0.36, 1.12, 0.14),
           blade=(0.68, 0.02, 0.73), edge=(0.73, 0.10, -0.68), crest=10.0, cape=(14.0, 24.0))
A1_HIT = P(**LUNGE, hips=(0.01, -0.15, 0.12), turn=8.0, twist=12.0, lean=14.0,
           hand_r=(-0.12, 1.20, 0.52), elbow_r=(-0.95, -0.6, -0.25), hand_l=(0.42, 1.08, 0.02),
           blade=(-0.06, -0.05, 1.0), edge=(1.0, 0.05, 0.0), crest=16.0, cape=(18.0, 30.0))
A1_END = P(**LUNGE, hips=(0.03, -0.13, 0.10), turn=28.0, twist=46.0, lean=11.0,
           hand_r=(0.28, 1.14, 0.30), elbow_r=(-0.6, -0.7, -0.35), hand_l=(0.44, 1.02, -0.18),
           blade=(0.86, -0.16, 0.48), edge=(-0.48, 0.10, 0.87), crest=24.0, cape=(22.0, 36.0))
A1_PRE = P(A1_MID, turn=-18.0, twist=-30.0, hand_r=(-0.52, 1.22, 0.16), blade=(-0.30, 0.14, 0.94), edge=(0.94, 0.12, 0.30))
attack1 = keyframes([(0.0, STAND, "soft"), (0.20, A1_WIND, "out"), (0.275, A1_PRE, "soft"), (0.315, A1_MID, "lin"), (0.36, A1_HIT, "lin"),
                     (0.48, A1_END, "out"), (0.64, P(A1_END, twist=50.0), "soft"), (0.95, STAND, "soft")])

A2_WIND = P(A1_END, hips=(0.02, -0.14, 0.06), turn=24.0, twist=44.0, hand_r=(0.24, 1.06, 0.28),
            blade=(0.82, -0.34, 0.46))
A2_HIT = P(**LUNGE, hips=(0.0, -0.14, 0.12), turn=-4.0, twist=-6.0, lean=12.0,
           hand_r=(-0.16, 1.28, 0.52), elbow_r=(-0.95, -0.5, -0.3), hand_l=(0.40, 1.10, 0.04),
           blade=(0.14, 0.28, 0.95), edge=(-0.86, 0.50, 0.0), crest=16.0, cape=(18.0, 30.0))
A2_END = P(A1_WIND, hips=(-0.02, -0.08, 0.06), twist=-38.0, turn=-20.0, lean=6.0,
           hand_r=(-0.52, 1.54, 0.12), elbow_r=(-0.9, -0.4, -0.4), hand_l=(0.34, 1.08, 0.22),
           blade=(-0.78, 0.58, 0.20), edge=(-0.20, 0.40, -0.90), crest=22.0, cape=(20.0, 32.0))
attack2 = keyframes([(0.0, STAND, "soft"), (0.18, A2_WIND, "out"), (0.32, A2_HIT, "soft"), (0.44, A2_END, "out"),
                     (0.58, P(A2_END, twist=-42.0), "soft"), (0.90, STAND, "soft")])

A3_WIND = P(**STANCE, hips=(0.0, -0.08, -0.10), lean=-8.0, bend=-18.0, look=(0.0, 4.0), grip=1.0,
            hand_r=(-0.10, 1.92, 0.02), elbow_r=(-1.0, -0.2, 0.35), elbow_l=(1.0, -0.2, 0.35),
            blade=(0.0, 0.48, -0.88), edge=(0.0, 0.88, 0.48), crest=-22.0, cape=(8.0, 14.0))
A3_HIT = P(foot_l=(0.18, 0.09, 0.44), foot_r=(-0.18, 0.09, -0.30), out_l=2.0, out_r=-35.0,
           hips=(0.0, -0.28, 0.18), lean=26.0, bend=22.0, look=(0.0, -20.0), grip=1.0,
           hand_r=(-0.08, 0.95, 0.66), elbow_r=(-1.0, -0.3, -0.3), elbow_l=(1.0, -0.3, -0.3),
           blade=(0.0, -0.36, 0.93), edge=(0.0, -0.93, -0.36), crest=34.0, flap=6.0, cape=(24.0, 42.0))
A3_TOP = P(A3_WIND, hips=(0.0, -0.18, 0.06), lean=10.0, bend=0.0, hand_r=(-0.10, 1.62, 0.42),
           blade=(0.0, 0.87, 0.50), edge=(0.0, -0.50, 0.87), crest=8.0)
attack3 = keyframes([(0.0, STAND, "soft"), (0.18, P(A3_WIND, hand_r=(-0.18, 1.48, 0.32), blade=(0.0, 0.9, 0.3), edge=(0.0, -0.3, 0.9)), "soft"),
                     (0.38, A3_WIND, "out"), (0.45, A3_TOP, "in"), (0.52, A3_HIT, "lin"), (0.70, P(A3_HIT, hips=(0.0, -0.30, 0.18)), "soft"), (1.0, STAND, "soft")])

JA_WIND = P(APEX, grip=1.0, hand_l=(0.40, 1.80, 0.10), hips=(0.0, -0.02, 0.0), lean=-6.0, bend=-18.0, hand_r=(-0.12, 1.88, -0.06),
            elbow_r=(-1.0, -0.2, 0.3), elbow_l=(1.0, -0.2, 0.3), blade=(0.0, 0.15, -0.99), edge=(0.0, 0.99, 0.15),
            foot_l=(0.15, 0.48, 0.05), foot_r=(-0.15, 0.42, -0.26), air=0.80, crest=-10.0, cape=(30.0, 50.0))
JA_HIT = P(A3_HIT, hips=(0.0, -0.34, 0.14), lean=30.0, hand_r=(-0.08, 0.72, 0.62), blade=(0.0, -0.55, 0.83), edge=(0.0, -0.83, -0.55), crest=38.0)
jump_attack = keyframes([(0.0, STAND, "soft"), (0.16, CROUCH, "soft"), (0.28, TAKEOFF, "in"), (0.60, JA_WIND, "out"),
                         (0.72, P(JA_WIND, air=0.55), "in"), (0.79, P(JA_WIND, air=0.40, hand_r=(-0.10, 1.62, 0.42), blade=(0.0, 0.94, 0.34), edge=(0.0, -0.34, 0.94)), "in"), (0.86, JA_HIT, "lin"), (1.15, P(JA_HIT, hips=(0.0, -0.36, 0.14)), "soft"),
                         (1.60, STAND, "soft")])

GUARD = P(**STANCE, hips=(0.0, -0.15, -0.02), lean=8.0, turn=-12.0, grip=1.0, hand_r=(-0.20, 1.30, 0.40),
          elbow_r=(-1.0, -0.8, 0.0), elbow_l=(1.0, -0.8, 0.0), blade=(0.62, 0.78, 0.10), edge=(-0.1, -0.05, 1.0), look=(0.0, -6.0), cape=(5.0, 8.0))


def guard(t):
    pose = dict(GUARD)
    pose["hips"] = (0.0, -0.15 - 0.008 * math.sin(math.tau * t / 1.6), -0.02)
    return pose


KNEEL = P(hips=(0.0, -0.42, -0.02), lean=8.0, bend=14.0, look=(0.0, -24.0),
          foot_l=(0.13, 0.09, 0.32), foot_r=(-0.12, 0.13, -0.36), pitch_r=65.0, out_l=4.0, out_r=-4.0,
          grip=1.0, hand_r=(-0.04, 0.80, 0.36), elbow_r=(-1.0, -0.5, 0.0), elbow_l=(1.0, -0.5, 0.0),
          blade=(0.0, -0.78, 0.62), edge=(1.0, 0.0, 0.0), crest=-6.0, cape=(0.0, 0.0))
kneel_down = keyframes([(0.0, STAND, "soft"),
                        (0.45, P(KNEEL, hips=(0.0, -0.22, 0.0), foot_r=(-0.12, 0.24, -0.26), pitch_r=30.0, look=(0.0, -10.0),
                                 hand_r=(-0.20, 1.05, 0.30), blade=(0.0, -0.2, 0.98)), "soft"),
                        (0.95, KNEEL, "out")])


def kneel(t):
    if t < 0.95:
        return kneel_down(t)
    b = math.sin(math.tau * (t - 0.95) / 2.05)
    return P(KNEEL, hips=(0.0, -0.42 - 0.006 * b, -0.02), bend=14.0 + 1.5 * b)


# colpo in picchiata: in aria carica a due mani e scende con la lama in avanti; l'impatto lo fa il gioco
AIR_WIND = P(JA_WIND, air=0.0, foot_l=(0.15, 0.40, 0.10), foot_r=(-0.15, 0.30, -0.22))
AIR_DIVE = P(JA_HIT, hips=(0.0, -0.10, 0.10), lean=26.0, foot_l=(0.16, 0.24, 0.22), foot_r=(-0.16, 0.16, -0.20),
             cape=(50.0, 80.0), crest=-30.0)
air_attack = keyframes([(0.0, P(FALL, air=0.0, elbow_l=(1.0, -0.2, 0.3), elbow_r=(-1.0, -0.2, 0.3)), "soft"), (0.06, P(FALL, air=0.0, hand_l=(0.46, 1.66, 0.10), elbow_l=(1.0, -0.2, 0.3), elbow_r=(-1.0, -0.2, 0.3)), "soft"), (0.15, AIR_WIND, "soft"), (0.22, P(AIR_WIND, hand_r=(-0.10, 1.62, 0.42), blade=(0.0, 0.94, 0.34), edge=(0.0, -0.34, 0.94)), "in"), (0.30, AIR_DIVE, "lin"), (0.5, AIR_DIVE, "lin")])

# --- la coppia (gli stessi numeri stanno in build_vespera.py e in scripts/couple.gd) ----------
HOLD_SEP = 0.62                                     # Vespera gli cammina a sinistra, a questa distanza
HOLD_HAND = (0.30, 0.88, 0.14)                      # dove la sinistra di lui stringe la destra di lei
HUG_SEP = 0.30                                      # abbraccio: lei davanti a lui, a questa distanza


def hand_idle(t):
    pose = idle(t)
    a = math.tau * t / 2.4
    pose.update(hand_l=(HOLD_HAND[0], HOLD_HAND[1] + 0.006 * math.sin(a * 2), HOLD_HAND[2]), elbow_l=(0.6, -0.3, -1.0),
                look=(20.0 + 3.0 * math.sin(a), -10.0), twist=4.0)
    return pose


def hand_walk(t):
    pose = walk(t)
    u = (t / WALK_LEN) % 1.0
    pose.update(hand_l=(HOLD_HAND[0], HOLD_HAND[1] + 0.012 * abs(math.sin(math.tau * u)), HOLD_HAND[2] + 0.06 * math.sin(math.tau * u)),
                elbow_l=(0.5, -0.3, -1.0), look=(16.0, -10.0))
    return pose


def hug(t):
    a = math.tau * t / 4.0
    sway = math.sin(a)
    # le braccia le cingono le spalle; la spada (nascosta dal gioco) punta a terra dietro di lei
    return P(hips=(0.0, -0.05, -0.02), roll=-2.0 * sway, lean=4.0, bend=8.0 + 1.2 * math.sin(a * 2), look=(10.0, -26.0),
             foot_l=(0.14, 0.09, 0.03), foot_r=(-0.14, 0.09, -0.07), out_l=8.0, out_r=-12.0,
             hand_l=(0.02, 1.24 + 0.01 * math.sin(a * 2), HUG_SEP + 0.10), elbow_l=(1.0, -0.4, -0.2),
             hand_r=(-0.06, 1.16 + 0.01 * math.sin(a * 2), HUG_SEP + 0.12), elbow_r=(-1.0, -0.4, -0.2),
             blade=(0.0, -1.0, 0.05), edge=(1.0, 0.0, 0.0), crest=-8.0, cape=(2.0, 4.0))

# nome, durata, funzione, in ciclo
CLIPS = [
    ("Idle", 2.4, idle, True), ("Walk", WALK_LEN, walk, True), ("Run", RUN_LEN, run, True),
    ("Jump", 1.25, jump, False), ("JumpStart", 0.24, jump_start, False), ("JumpAir", 0.5, jump_air, True), ("Land", 0.45, land, False),
    ("Attack1", 0.95, attack1, False), ("Attack2", 0.90, attack2, False), ("Attack3", 1.0, attack3, False),
    ("JumpAttack", 1.60, jump_attack, False), ("Guard", 1.6, guard, True), ("Kneel", 3.0, kneel, False),
    ("AirAttack", 0.5, air_attack, False),
    ("HandIdle", 2.4, hand_idle, True), ("HandWalk", WALK_LEN, hand_walk, True), ("Hug", 4.0, hug, True),
]
FPS = 60  # i fendenti durano pochi centesimi: a 30 si vedevano a scatti


# =============================================================================
# ESPORTAZIONE GLB
# =============================================================================
def export(path: Path):
    mesh = build_mesh()
    blob = bytearray()
    views, accessors = [], []

    def view(data: bytes, target=None):
        while len(blob) % 4:
            blob.append(0)
        v = {"buffer": 0, "byteOffset": len(blob), "byteLength": len(data)}
        if target:
            v["target"] = target
        blob.extend(data)
        views.append(v)
        return len(views) - 1

    def acc(arr, kind, comp, target=None, bounds=False):
        a = {"bufferView": view(np.ascontiguousarray(arr).tobytes(), target), "componentType": comp, "count": len(arr), "type": kind}
        if bounds:
            flat = arr.reshape(len(arr), -1)
            a["min"], a["max"] = flat.min(0).tolist(), flat.max(0).tolist()
        accessors.append(a)
        return len(accessors) - 1

    count = len(mesh.pos)
    joints = np.zeros((count, 4), np.uint16)
    weights = np.zeros((count, 4), np.float32)
    for i, w in enumerate(mesh.wts):
        items = sorted(w.items(), key=lambda kv: -kv[1])[:4]
        total = sum(v for _, v in items)
        for k, (bone, v) in enumerate(items):
            joints[i, k] = IDX[bone]
            weights[i, k] = v / total
    prim = {"attributes": {
        "POSITION": acc(np.array(mesh.pos, np.float32), "VEC3", 5126, 34962, True),
        "NORMAL": acc(mesh.normals(), "VEC3", 5126, 34962),
        "TEXCOORD_0": acc(np.array(mesh.uv, np.float32), "VEC2", 5126, 34962),
        "COLOR_0": acc(np.array([mesh._shade_for(n, p) for n, p in zip(mesh.normals(), mesh.pos)], np.float32), "VEC4", 5126, 34962),
        "JOINTS_0": acc(joints, "VEC4", 5123, 34962),
        "WEIGHTS_0": acc(weights, "VEC4", 5126, 34962),
    }, "indices": acc(np.array(mesh.idx, np.uint16), "SCALAR", 5123, 34963), "material": 0}

    ibm = []
    for name, _, p in JOINTS:
        m = np.eye(4, dtype=np.float32)
        m[3, :3] = [-p[0], -p[1], -p[2]]
        ibm.append(m)
    ibm_acc = acc(np.stack(ibm), "MAT4", 5126)

    nodes = []
    for name, parent, p in JOINTS:
        rel = POS[name] - POS[parent] if parent else POS[name]
        nodes.append({"name": name, "translation": rel.tolist()})
    for i, (name, parent, _) in enumerate(JOINTS):
        if parent:
            nodes[IDX[parent]].setdefault("children", []).append(i)
    nodes.append({"name": "Cavaliere", "mesh": 0, "skin": 0})

    animations = []
    for clip, length, fn, _ in CLIPS:
        times = np.linspace(0.0, length, int(round(length * FPS)) + 1, dtype=np.float32)
        solved = [solve(fn(float(t))) for t in times]
        t_acc = acc(times, "SCALAR", 5126, bounds=True)
        channels, samplers = [], []

        def channel(node, what, data, kind):
            samplers.append({"input": t_acc, "output": acc(data, kind, 5126), "interpolation": "LINEAR"})
            channels.append({"sampler": len(samplers) - 1, "target": {"node": node, "path": what}})

        for name, _, _ in JOINTS[1:]:
            q = np.array([s[0][name] for s in solved], np.float32)
            for i in range(1, len(q)):
                if np.dot(q[i], q[i - 1]) < 0:
                    q[i] = -q[i]
            channel(IDX[name], "rotation", q, "VEC4")
        channel(IDX["Hips"], "translation", np.array([s[1] for s in solved], np.float32), "VEC3")
        animations.append({"name": clip, "channels": channels, "samplers": samplers})

    png_view = view(make_atlas())
    while len(blob) % 4:
        blob.append(0)
    gltf = {
        "asset": {"version": "2.0", "generator": "build_knight.py"},
        "scene": 0, "scenes": [{"nodes": [0, len(nodes) - 1]}], "nodes": nodes,
        "meshes": [{"name": "Cavaliere_Mesh", "primitives": [prim]}],
        "skins": [{"inverseBindMatrices": ibm_acc, "skeleton": 0, "joints": list(range(len(JOINTS)))}],
        "animations": animations,
        "materials": [{"name": "Mat_Cavaliere", "doubleSided": False,
                       "pbrMetallicRoughness": {"baseColorTexture": {"index": 0}, "metallicFactor": 0.0, "roughnessFactor": 0.62}}],
        "textures": [{"source": 0, "sampler": 0}], "samplers": [{"magFilter": 9728, "minFilter": 9728}],
        "images": [{"name": "cavaliere_atlas", "mimeType": "image/png", "bufferView": png_view}],
        "bufferViews": views, "accessors": accessors, "buffers": [{"byteLength": len(blob)}],
    }
    js = json.dumps(gltf, separators=(",", ":")).encode()
    js += b" " * (-len(js) % 4)
    path.write_bytes(struct.pack("<III", 0x46546C67, 2, 28 + len(js) + len(blob))
                     + struct.pack("<II", len(js), 0x4E4F534A) + js
                     + struct.pack("<II", len(blob), 0x004E4942) + bytes(blob))
    print(f"{path.name}: {len(mesh.idx) // 3} triangoli, {len(JOINTS)} ossa, {len(CLIPS)} animazioni, {path.stat().st_size} byte")


if __name__ == "__main__":
    out = Path(__file__).resolve().parent.parent / "exports"
    out.mkdir(exist_ok=True)
    export(out / "cavaliere_ps1.glb")
