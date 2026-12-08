"""Dungeons banner: a party walking into a torch-lit dungeon gate cut in a cliff, at night. Original art for the addon.
    python dungeon_art.py <out.tga> [preview.png]   (writes Media/DungeonsBanner.tga: 1024x256 RGBA, uncompressed)
"""
# --- shared banner kit (the same night palette as the Camping banner) ---------------------------------------------
import math, random, sys
from PIL import Image, ImageDraw, ImageFilter, ImageChops

W, H = 1024, 256
S = 2  # supersample
w, h = W * S, H * S
BG = (17, 18, 22)          # the window background the bottom edge fades into
SIL = (10, 10, 14)         # silhouettes
NIGHT = [(0.0, (12, 16, 30)), (1.0, (26, 32, 48))]


def lerp(a, b, t):
    return tuple(int(round(a[i] + (b[i] - a[i]) * t)) for i in range(len(a)))


def mask():
    m = Image.new("L", (w, h), 0)
    return m, ImageDraw.Draw(m)


class Scene:
    def __init__(self, stops=NIGHT, seed=7):
        random.seed(seed)
        col = Image.new("RGB", (1, h))
        for y in range(h):
            t = y / (h - 1)
            for i in range(len(stops) - 1):
                (t0, c0), (t1, c1) = stops[i], stops[i + 1]
                if t0 <= t <= t1:
                    col.putpixel((0, y), lerp(c0, c1, (t - t0) / max(1e-6, t1 - t0)))
                    break
        self.img = col.resize((w, h)).convert("RGBA")

    # -- painting -----------------------------------------------------------------------------------------------
    def fill(self, m, color):
        self.img.paste(tuple(color[:3]) + (255,), (0, 0), m)

    def draw(self):
        return ImageDraw.Draw(self.img, "RGBA")  # blends: a colour's alpha is how much of it shows

    def stars(self, n=220, maxy=0.55, seed=3, keep=None):
        random.seed(seed)
        d = self.draw()
        for _ in range(n):
            x, y = random.randrange(w), random.randrange(int(h * maxy))
            if keep and not keep(x / w, y / h):
                continue
            a = random.randint(60, 200); s = random.choice([1, 1, 1, 2, 2, 3])
            d.ellipse([x, y, x + s, y + s], fill=(220, 228, 255, a))

    def light(self, cx, cy, color, r, k=1.0, squash=1.0, core=None):
        """Additive light: a soft blurred pool, strongest in the middle, only where it is (no wash over the scene)."""
        L = Image.new("L", (w, h), 0)
        d = ImageDraw.Draw(L)
        for i in range(24, 0, -1):
            rr = r * i / 24
            v = int(255 * (1 - i / 24) ** 1.6 * k)
            d.ellipse([cx - rr, cy - rr * squash, cx + rr, cy + rr * squash], fill=min(255, v))
        L = L.filter(ImageFilter.GaussianBlur(r * 0.18))
        self.add(L, color)
        if core:
            self.light(cx, cy, core, r * 0.25, k, squash)

    def add(self, L, color):
        layer = Image.merge("RGB", [L.point(lambda v, c=c: v * c // 255) for c in color[:3]])
        rgb = ImageChops.add(self.img.convert("RGB"), layer)
        self.img = rgb.convert("RGBA")

    def sil(self, m, color=SIL, lights=(), rim=1.1):
        """A silhouette from mask m, edge-lit from each light (x, y, colour, strength, reach); color None: the rim only."""
        if color is not None:
            self.fill(m, color)
        bb = m.getbbox()
        if not bb:
            return
        cx, cy = (bb[0] + bb[2]) / 2, (bb[1] + bb[3]) / 2
        for (lx, ly, col, k, reach) in lights:
            dx, dy = lx - cx, ly - cy
            n = math.hypot(dx, dy) or 1
            ox, oy = int(round(dx / n * rim * S)), int(round(dy / n * rim * S))
            shifted = ImageChops.offset(m, -ox, -oy)
            edge = ImageChops.subtract(m, shifted).filter(ImageFilter.GaussianBlur(0.45 * S))
            fall = falloff(lx, ly, reach)
            edge = ImageChops.multiply(edge, fall).point(lambda v: min(255, int(v * k)))
            self.img.paste(tuple(col[:3]) + (255,), (0, 0), edge)

    def sparks(self, cx, cy, n, spread, rise, color=(255, 190, 90), seed=11, size=(1, 1.5, 2)):
        random.seed(seed)
        d = self.draw()
        for _ in range(n):
            x = cx + random.uniform(-spread, spread) * S; y = cy - random.uniform(rise[0], rise[1]) * S
            r = random.choice(size) * S
            d.ellipse([x - r, y - r, x + r, y + r], fill=tuple(color) + (random.randint(90, 220),))

    def moon(self, cx, cy, r, cut=0.32, color=(232, 228, 210), halo=(60, 64, 80), halo_r=3.0, full=False, angle=-0.45):
        """A crescent cut with a mask (no disc left behind), with a faint halo."""
        self.light(cx, cy, halo, r * halo_r, 0.55)
        m, d = mask()
        d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=255)
        if not full:
            ox, oy = math.cos(angle) * r * cut * 2, math.sin(angle) * r * cut * 2
            d.ellipse([cx - r + ox, cy - r + oy, cx + r + ox, cy + r + oy], fill=0)
        m = m.filter(ImageFilter.GaussianBlur(0.5 * S))
        self.fill(m, color)
        return m

    def hills(self, base, amp, col, seed, step, freq=3.1, x0=0, x1=None):
        random.seed(seed)
        x1 = w if x1 is None else x1
        m, d = mask()
        pts = [(x0, h)]
        for x in range(int(x0), int(x1) + step, step):
            y = base + amp * math.sin(x / (w / freq) + seed) + random.uniform(-amp * 0.25, amp * 0.25)
            pts.append((x, y))
        pts.append((x1, h))
        d.polygon(pts, fill=255)
        self.fill(m, col)

    def pine(self, d, x, base, ht):
        for i in range(5):
            f = i / 5
            half = ht * 0.18 * (0.5 + f)
            d.polygon([(x, base - ht), (x - half, base - ht * (0.62 - f * 0.12) + f * ht * 0.5),
                       (x + half, base - ht * (0.62 - f * 0.12) + f * ht * 0.5)], fill=255)
        d.rectangle([x - 3 * S, base - ht * 0.12, x + 3 * S, base], fill=255)

    def pines(self, xs, base, hrange, col, seed=3):
        random.seed(seed)
        m, d = mask()
        for x in xs:
            self.pine(d, x + random.randint(-8, 8) * S, base, random.randint(*hrange) * S)
        self.fill(m, col)

    def facets(self, m, col, var=4, cell=26, seed=5):
        """Fills mask m with col as low-poly rock: jittered triangles a few shades apart."""
        random.seed(seed)
        layer = Image.new("RGBA", (w, h), tuple(col) + (255,))
        d = ImageDraw.Draw(layer)
        c = cell * S
        nx, ny = w // c + 2, h // c + 2
        g = [[(i * c + random.uniform(-0.4, 0.4) * c, j * c + random.uniform(-0.4, 0.4) * c) for j in range(ny)] for i in range(nx)]
        for i in range(nx - 1):
            for j in range(ny - 1):
                a, b, cc, dd = g[i][j], g[i + 1][j], g[i + 1][j + 1], g[i][j + 1]
                for tri in ((a, b, cc), (a, cc, dd)):
                    k = random.randint(-var, var)
                    d.polygon(tri, fill=tuple(max(0, min(255, v + k)) for v in col) + (255,))
        self.img.paste(layer, (0, 0), m)

    def finish(self, out_tga, out_png=None):
        img = self.img.resize((W, H), Image.BOX)  # a box filter: no light halos round dark shapes
        img.putalpha(255)
        px = img.load()
        for y in range(H - 40, H):
            t = (y - (H - 40)) / 40
            for x in range(W):
                r, g, b, a = px[x, y]
                px[x, y] = (int(r + (BG[0] - r) * t), int(g + (BG[1] - g) * t), int(b + (BG[2] - b) * t), 255)
        img.save(out_tga)  # Pillow writes uncompressed TGA unless asked to compress
        if out_png:
            img.convert("RGB").save(out_png)


_fall = {}
def falloff(lx, ly, reach):
    """L mask: 255 at (lx, ly), fading to 0 at `reach` px (supersampled units)."""
    g = Image.radial_gradient("L").point(lambda v: max(0, 255 - int(v * 255 / 128)))  # 256x256, 255 centre
    size = int(reach * 2)
    g = g.resize((size, size))
    out = Image.new("L", (w, h), 0)
    out.paste(g, (int(lx - reach), int(ly - reach)))
    return out


def flame(d, x, base, fw, fh, col, lean=0.0):
    pts = []
    for i in range(0, 41):
        t = i / 40
        ang = math.pi * t
        rx = math.cos(ang) * fw
        ry = math.sin(ang) * fh * (0.25 + 0.75 * (1 - abs(0.5 - t) * 2) ** 1.5)
        pts.append((x - rx + lean * ry, base - ry))
    d.polygon(pts, fill=col)


def fire(scene, x, base, size=1.0, glow=(255, 140, 50), reach=180, k=0.9):
    """A torch or brazier flame with its light."""
    scene.light(x, base - 14 * size * S, glow, reach * S * size, k)
    d = scene.draw()
    flame(d, x, base, 9 * S * size, 30 * S * size, (230, 90, 30, 255))
    flame(d, x - 1 * S * size, base, 6 * S * size, 22 * S * size, (255, 150, 40, 255))
    flame(d, x + 1 * S * size, base, 3.5 * S * size, 13 * S * size, (255, 220, 120, 255))


# -- figures ---------------------------------------------------------------------------------------------------------
class Fig:
    """Draws into an L mask in local units: origin at the feet, y up, about 64 units tall standing; s = px per unit."""
    def __init__(self, d, x, base, s, flip=1):
        self.d, self.x, self.base, self.s, self.f = d, x, base, s * S, flip

    def P(self, u, v):
        return (self.x + u * self.s * self.f, self.base - v * self.s)

    def poly(self, pts):
        self.d.polygon([self.P(u, v) for u, v in pts], fill=255)

    def disc(self, u, v, r, ry=None):
        cx, cy = self.P(u, v)
        ry = r if ry is None else ry
        self.d.ellipse([cx - r * self.s, cy - ry * self.s, cx + r * self.s, cy + ry * self.s], fill=255)

    def limb(self, pts, widths):
        for i in range(len(pts) - 1):
            a, b = self.P(*pts[i]), self.P(*pts[i + 1])
            wd = widths[i] * self.s
            self.d.line([a, b], fill=255, width=max(1, int(wd)))
        for i, p in enumerate(pts):
            r = widths[min(i, len(widths) - 1)] * 0.5
            self.disc(p[0], p[1], r)

    def line(self, a, b, wd):
        self.d.line([self.P(*a), self.P(*b)], fill=255, width=max(1, int(wd * self.s)))

    def human(self, pose=None, head=(0, 58), hood=False, helm=False, cloak=None, robe=False, pack=False, pauldrons=False,
              hair=False, lean=0.0):
        p = {"hip": (0, 33), "neck": (0, 52),
             "la": [(-6, 50), (-8, 38), (-8, 27)], "ra": [(6, 50), (8, 38), (8, 27)],
             "ll": [(-3, 33), (-3.5, 17), (-4, 1)], "rl": [(3, 33), (3.5, 17), (4, 1)]}
        if pose:
            p.update(pose)
        hx, hy = p["hip"]; nx, ny = p["neck"]
        # legs and feet
        for k in ("ll", "rl"):
            self.limb(p[k], [6.2, 4.6, 3.6])
            fx, fy = p[k][-1]
            self.poly([(fx - 2, fy - 1), (fx + 5, fy - 1), (fx + 4.5, fy + 2.5), (fx - 2, fy + 3)])
        # torso
        self.poly([(nx - 7.2, ny - 0.5), (nx + 7.2, ny - 0.5), (hx + 5.4, hy - 1), (hx - 5.4, hy - 1)])
        self.disc(hx, hy, 5.4, 3.5)
        self.limb([(nx, ny - 1), (head[0], head[1] - 3)], [4])
        if robe:
            self.poly([(nx - 7, ny - 1), (nx + 7, ny - 1), (hx + 13, 0), (hx - 12, 0)])
        if cloak:
            c = cloak  # how far it swings back (+u is in front)
            self.poly([(nx - 7, ny - 1), (nx + 2, ny), (hx - 2, 10), (-c - 6, 2), (-c - 9, 8), (nx - 9, ny - 8)])
        if pack:
            self.poly([(nx - 6, ny - 1), (nx - 13, ny - 4), (nx - 13, ny - 17), (nx - 6, ny - 19)])
        # arms
        for k in ("la", "ra"):
            self.limb(p[k], [4.6, 3.8, 3.2])
            hx2, hy2 = p[k][-1]
            self.disc(hx2, hy2, 2.4)
        if pauldrons:
            self.disc(nx - 6.5, ny - 1.5, 4.2, 3.2); self.disc(nx + 6.5, ny - 1.5, 4.2, 3.2)
        hx3, hy3 = head
        self.disc(hx3, hy3, 4.4, 5.0)
        if hood:
            self.disc(hx3 - 0.6, hy3 + 0.6, 5.6, 6.2)
            self.poly([(hx3 - 5.8, hy3 + 2), (hx3 - 2, hy3 + 7.2), (hx3 - 8.5, hy3 + 3), (hx3 - 9, hy3 - 6), (hx3 - 4, hy3 - 6)])
        if helm:
            self.poly([(hx3 - 5, hy3 - 1), (hx3 - 4.5, hy3 + 5), (hx3, hy3 + 7), (hx3 + 4.5, hy3 + 5), (hx3 + 5.2, hy3 - 1)])
            self.poly([(hx3 - 1, hy3 + 6), (hx3 + 1, hy3 + 6), (hx3 + 0.5, hy3 + 10), (hx3 - 0.5, hy3 + 10)])
        if hair:
            self.poly([(hx3 - 4.5, hy3 + 2), (hx3 - 7, hy3 - 6), (hx3 - 4, hy3 - 9), (hx3 + 1, hy3 + 4)])
        return p

    def sword(self, hand, ang, length=22, wd=1.6):
        a = math.radians(ang)
        hx, hy = hand
        tip = (hx + math.cos(a) * length, hy + math.sin(a) * length)
        self.line(hand, tip, wd)
        guard = (math.cos(a + math.pi / 2) * 3.5, math.sin(a + math.pi / 2) * 3.5)
        g0 = (hx + math.cos(a) * 2, hy + math.sin(a) * 2)
        self.line((g0[0] - guard[0], g0[1] - guard[1]), (g0[0] + guard[0], g0[1] + guard[1]), 1.6)
        pom = (hx - math.cos(a) * 3, hy - math.sin(a) * 3)
        self.line(hand, pom, 1.6)
        return tip

    def shield(self, hand, r=8.5):
        u, v = hand
        self.poly([(u - r * 0.8, v + r), (u + r * 0.8, v + r), (u + r * 0.85, v - r * 0.1), (u, v - r * 1.2), (u - r * 0.85, v - r * 0.1)])

    def staff(self, hand, top, wd=1.4, knob=2.2):
        u, v = hand
        tu, tv = top
        bu, bv = u + (u - tu) * 0.9, v + (v - tv) * 0.9
        self.line((bu, max(0, bv)), top, wd)
        self.disc(tu, tv, knob)

    def bow(self, hand, ht=26):
        u, v = hand
        pts = [(u + 3.5 * math.sin(math.pi * t), v - ht / 2 + ht * t) for t in [i / 16 for i in range(17)]]
        for i in range(len(pts) - 1):
            self.line(pts[i], pts[i + 1], 1.6)
        self.line(pts[0], pts[-1], 0.5)


def wolf(d, x, base, s, flip=1, sit=False, howl=False):
    """A wolf in profile, facing +x (flip=-1 faces left). About 40 units long, 26 tall at the ears."""
    f = Fig(d, x, base, s, flip)
    if sit:
        f.poly([(-10, 0), (-12, 6), (-9, 14), (-4, 22), (0, 30), (5, 33), (8, 31), (6, 22), (5, 12), (7, 4), (10, 0)])
        f.poly([(3, 30), (6, 36), (8, 40), (10, 38), (12, 37), (17, 34), (18, 32), (13, 31), (10, 28), (6, 25)])
        f.poly([(6, 38), (7, 45), (9, 39)]); f.poly([(9, 39), (11, 45), (12, 38)])
        f.poly([(-11, 2), (-19, 3), (-24, 6), (-20, 1), (-12, -0.5)])
        f.limb([(4, 22), (5, 10), (5.5, 0.5)], [3.2, 2.6, 2.4])
        f.limb([(8, 22), (9, 10), (10, 0.5)], [3.2, 2.6, 2.4])
        return f
    # body: a deep chest, a tucked belly, a ruff at the neck
    f.poly([(-17, 19), (-13, 24), (-3, 24.5), (7, 26), (12, 28), (16, 24), (15, 14), (11, 10.5), (5, 11), (-3, 13.5), (-12, 13.5), (-17, 15)])
    if howl:
        f.poly([(8, 24), (12, 32), (16, 38), (19, 42), (21.5, 41), (20, 34), (18, 27), (16, 18)])
        f.poly([(15, 38), (16, 43), (18, 40)])
    else:
        f.poly([(7, 25), (11, 31), (15, 33), (19, 32.5), (24, 29.5), (27, 27.4), (26.6, 26), (21.5, 25), (18.5, 23), (17, 17), (13, 15)])
        f.poly([(12.8, 31), (13.8, 36), (16.4, 32)]); f.poly([(15.4, 32.4), (17.0, 36.4), (18.6, 31.8)])
    # a bushy tail, hanging
    f.poly([(-15, 22.5), (-20, 21), (-25, 16), (-28, 10), (-27, 7), (-24, 9), (-20, 13.5), (-16, 15.5)])
    # legs
    f.limb([(-12, 16), (-15, 8), (-13.5, 0.8)], [6.0, 3.4, 3.0])
    f.limb([(-9, 16), (-8, 8), (-9.5, 0.8)], [4.8, 3.0, 2.8])
    f.limb([(11, 14), (12, 7), (12.5, 0.8)], [5.2, 3.2, 2.9])
    f.limb([(7, 14), (6.5, 7), (5.5, 0.8)], [4.4, 2.9, 2.7])
    return f


# --- the scene ------------------------------------------------------------------------------------------

sc = Scene(seed=7)
sc.stars(240, 0.6)
sc.moon(w * 0.30, h * 0.30, 22 * S)
sc.hills(h * 0.66, 14 * S, (22, 28, 44), 1, 40 * S)
sc.pines(list(range(0, int(w * 0.36), 30 * S)), h * 0.76, (60, 100), (16, 20, 30))

# the cliff: a big rock mass on the right with a jagged top
DOOR = w * 0.66
m, d = mask()
pts = [(w * 0.44, h), (w * 0.46, h * 0.70), (w * 0.49, h * 0.52), (w * 0.52, h * 0.40), (w * 0.55, h * 0.30), (w * 0.58, h * 0.22),
       (w * 0.61, h * 0.17), (w * 0.64, h * 0.12), (w * 0.67, h * 0.15), (w * 0.70, h * 0.10), (w * 0.74, h * 0.06),
       (w * 0.78, h * 0.12), (w * 0.82, h * 0.09), (w * 0.86, h * 0.16), (w * 0.90, h * 0.13), (w * 0.95, h * 0.20), (w, h * 0.18), (w, h)]
d.polygon(pts, fill=255)
sc.facets(m, (26, 28, 38), 4, 30)

# the gate: a round-topped arch with a stone band, black inside
top, bot, half = h * 0.40, h * 0.84, 34 * S
m, dm = mask()
dm.rectangle([DOOR - half - 9 * S, top + half * 0.6, DOOR + half + 9 * S, bot], fill=255)
dm.ellipse([DOOR - half - 9 * S, top - 9 * S, DOOR + half + 9 * S, top + 2 * half + 9 * S], fill=255)
sc.fill(m, (44, 42, 50))
d = sc.draw()
for i in range(9):  # the arch's stones
    a = math.pi + math.pi * i / 8
    r0, r1 = half, half + 9 * S
    cy = top + half
    d.line([(DOOR + math.cos(a) * r0, cy + math.sin(a) * r0), (DOOR + math.cos(a) * r1, cy + math.sin(a) * r1)], fill=(24, 22, 28, 255), width=int(1.5 * S))
# steps up to the gate
d = sc.draw()
for i in range(4):
    y = bot + i * 5 * S
    d.rectangle([DOOR - half - 14 * S - i * 10 * S, y, DOOR + half + 14 * S + i * 10 * S, y + 5 * S], fill=(30 - i * 2, 30 - i * 2, 38 - i * 2, 255))
    d.line([(DOOR - half - 14 * S - i * 10 * S, y), (DOOR + half + 14 * S + i * 10 * S, y)], fill=(52, 48, 50, 255), width=S)

# ground and a path leading in from the left
m, d = mask()
d.polygon([(0, h * 0.86), (w * 0.3, h * 0.84), (w * 0.55, h * 0.88), (w, h * 0.87), (w, h), (0, h)], fill=255)
sc.fill(m, (14, 16, 22))
m, d = mask()
d.polygon([(w * 0.18, h), (w * 0.40, h * 0.905), (DOOR - half - 50 * S, h * 0.875), (DOOR + half + 50 * S, h * 0.875), (w * 0.62, h)], fill=255)
sc.fill(m, (24, 24, 30))

# torches either side, with their light on the rock
TL, TR = (DOOR - half - 26 * S, h * 0.56), (DOOR + half + 26 * S, h * 0.56)
d = sc.draw()
for tx, ty in (TL, TR):
    d.polygon([(tx - 3 * S, ty), (tx + 3 * S, ty), (tx + 1.5 * S, ty + 22 * S), (tx - 1.5 * S, ty + 22 * S)], fill=(20, 16, 14, 255))
    d.rectangle([tx - 4 * S, ty - 2 * S, tx + 4 * S, ty + 2 * S], fill=(36, 28, 22, 255))
for tx, ty in (TL, TR):
    sc.light(tx, ty + 30 * S, (150, 80, 25), 150 * S, 0.85, squash=1.0)
for tx, ty in (TL, TR):
    fire(sc, tx, ty, 0.9, glow=(255, 150, 50), reach=70, k=0.9)
# the doorway stays black, with a faint glow deep inside
m, dm = mask()
dm.rectangle([DOOR - half, top + half, DOOR + half, bot], fill=255)
dm.ellipse([DOOR - half, top, DOOR + half, top + 2 * half], fill=255)
sc.fill(m, (5, 5, 8))
inner = Image.new("L", (w, h), 0)
ImageDraw.Draw(inner).ellipse([DOOR - half * 0.7, bot - 30 * S, DOOR + half * 0.7, bot + 12 * S], fill=120)
inner = ImageChops.multiply(inner.filter(ImageFilter.GaussianBlur(10 * S)), m)
sc.add(inner, (200, 110, 40))
sc.sparks(TL[0], TL[1], 8, 10, (25, 70), seed=4)
sc.sparks(TR[0], TR[1], 8, 10, (25, 70), seed=9)

# the party walking in: a warrior with a shield in front, then a hooded rogue, a mage with a staff, a hunter with a bow
lights = [(TL[0], TL[1], (255, 160, 80), 1.6, 260 * S), (TR[0], TR[1], (255, 150, 70), 1.0, 300 * S)]
walk1 = {"ll": [(-3, 33), (-8, 17), (-12, 1)], "rl": [(3, 33), (6, 17), (9, 1)],
         "la": [(-6, 50), (-9, 39), (-7, 29)], "ra": [(6, 50), (11, 40), (17, 38)]}
walk2 = {"ll": [(-3, 33), (2, 17), (6, 1)], "rl": [(3, 33), (-4, 17), (-9, 1)],
         "la": [(-6, 50), (-5, 38), (-1, 30)], "ra": [(6, 50), (9, 38), (10, 28)]}
party = []
m, d = mask(); f = Fig(d, w * 0.565, h * 0.905, 1.12)
p = f.human(walk1, helm=True, pauldrons=True, cloak=8)
f.shield((15, 38), 8.5); f.sword(p["la"][-1], 250, 18)
party.append(m)
m, d = mask(); f = Fig(d, w * 0.51, h * 0.92, 1.06)
p = f.human(walk2, hood=True, cloak=10, head=(1, 58))
f.sword((10, 28), 300, 10, 1.4)
party.append(m)
m, d = mask(); f = Fig(d, w * 0.458, h * 0.935, 1.08)
p = f.human(walk1, hood=True, robe=True, head=(1, 58))
f.staff((17, 38), (19, 76), 1.4, 2.4)
party.append(m)
m, d = mask(); f = Fig(d, w * 0.408, h * 0.95, 1.05)
p = f.human(walk2, pack=True, hair=True)
f.bow((-9, 36), 28)
party.append(m)
for m in party:
    sc.sil(m, lights=lights)
# a soft blue glow on the mage's staff knob
sc.light(w * 0.458 + 19 * 1.08 * S, h * 0.935 - 76 * 1.08 * S, (60, 110, 200), 14 * S, 0.9)

if __name__ == "__main__":
    sc.finish(sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else None)
