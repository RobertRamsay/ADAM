# The examples' A1200 backdrops: painted in true colour, then cut down to the game's share of the
# 128 colours (paint -> index_scene). Each scene returns (pixels, regions): pixels = 320 x 256 of
# (r, g, b) or None where the copper sky shows; regions = {name: (test(x, y), colours)} for parts that
# need colour numbers of their own (solid ground, Torchlight's cave) - the rest shares what is left.
import math, random
from hd import Mat, Model, mix, rgb, clamp, quant, snap24, index_of, hexc
import hd
from cast import WOOD, OAK2, IRON, STEEL, GLASS
from heroes import GOLD

W, H = 320, 256
TAU = 2 * math.pi

# ------------------------------------------------------------------ noise
def hsh(x, y, s=0):
    v = (x * 374761393 + y * 668265263 + s * 974711) & 0xffffffff
    v = ((v ^ (v >> 13)) * 1274126177) & 0xffffffff
    return ((v ^ (v >> 16)) & 0xffff) / 65535

def vn(x, y, s=0, wrapx=0, wrapy=0):
    ix, iy = math.floor(x), math.floor(y); fx, fy = x - ix, y - iy
    fx = fx * fx * (3 - 2 * fx); fy = fy * fy * (3 - 2 * fy)
    x1, y1 = ix + 1, iy + 1
    if wrapx: ix %= wrapx; x1 %= wrapx
    if wrapy: iy %= wrapy; y1 %= wrapy
    a = hsh(ix, iy, s); b = hsh(x1, iy, s); c = hsh(ix, y1, s); d = hsh(x1, y1, s)
    return (a + (b - a) * fx) * (1 - fy) + (c + (d - c) * fx) * fy

def fbm(x, y, s=0, o=4, wrapx=0, wrapy=0):
    t = 0; a = 0.5; n = 0
    for k in range(o):
        t += a * vn(x, y, s + k, wrapx, wrapy); n += a; a *= 0.5; x *= 2; y *= 2; wrapx *= 2; wrapy *= 2
    return t / n

def grad(stops, t):
    """a colour along [(place, $RRGGBB)]"""
    if t <= stops[0][0]: return rgb(stops[0][1])
    for (a, ca), (b, cb) in zip(stops, stops[1:]):
        if t <= b: return mix(rgb(ca), rgb(cb), (t - a) / (b - a))
    return rgb(stops[-1][1])

def add(c, d, k): return tuple(min(255, c[i] + d[i] * k) for i in range(3))
def mul(c, k): return tuple(min(255, v * k) for v in c)

def sky(sk, y):
    a, b, t = sk[0], sk[1], y / sk[3]
    if y > sk[3]: a, b, t = sk[1], sk[2], (y - sk[3]) / (255 - sk[3])
    return mix(rgb(a), rgb(b), t)

def over(out, pic, x0=0, y0=0, w=W):
    for i, c in enumerate(pic):
        if c is not None:
            x, y = x0 + i % w, y0 + i // w
            if 0 <= x < W and 0 <= y < H: out[y * W + x] = c

BAYER = [0,32,8,40,2,34,10,42, 48,16,56,24,50,18,58,26, 12,44,4,36,14,46,6,38, 60,28,52,20,62,30,54,22,
         3,35,11,43,1,33,9,41, 51,19,59,27,49,17,57,25, 15,47,7,39,13,45,5,37, 63,31,55,23,61,29,53,21]

def index_scene(out, regions, base, n, dither=9.0, w=W):
    """true-colour pixels -> (colour numbers from base on, 0 = sky; the colours; {region: its numbers})"""
    names = [None] * len(out)
    for i in range(len(out)):
        if out[i] is None: continue
        names[i] = ''
        for r, (test, _) in regions.items():
            if test(i % w, i // w): names[i] = r; break
    left = n - sum(k for _, k in regions.values())
    px = [0] * len(out); cols = []; where = {}
    for r in list(regions) + ['']:
        h = {}
        for i, c in enumerate(out):
            if names[i] == r: c = snap24(c); h[c] = h.get(c, 0) + 1
        pal = quant(h, regions[r][1] if r else left)
        if not pal: where[r] = []; continue
        memo = {}; b = base + len(cols)
        for i, c in enumerate(out):
            if names[i] != r: continue
            d = ((BAYER[(i // w & 7) * 8 + (i % w & 7)] + 0.5) / 64 - 0.5) * dither
            c = tuple(int(v + d) >> 1 << 1 for v in c)
            if c not in memo: memo[c] = b + index_of(c, pal)
            px[i] = memo[c]
        where[r] = list(range(b, b + len(pal))); cols += [hexc(c) for c in pal]
    return px, cols, where

# ------------------------------------------------------------------ shared pieces
def glow_at(out, sk, cx, cy, r0, r1, col, k=1.0, y0=12, y1=H):
    """light round (cx, cy) laid over the sky (and over what is painted there already)"""
    c = rgb(col)
    for y in range(max(y0, int(cy - r1)), min(y1, int(cy + r1) + 1)):
        for x in range(max(0, int(cx - r1)), min(W, int(cx + r1) + 1)):
            d = math.hypot(x - cx, y - cy)
            if d >= r1: continue
            a = k * (1 - clamp((d - r0) / (r1 - r0))) ** 2
            b = out[y * W + x]
            if b is None and a < 0.16 and (BAYER[(y & 7) * 8 + (x & 7)] + 0.5) / 64 > a / 0.16: continue   # its edge dithers into the sky
            if a < 0.01: continue
            if b is None: a = max(a, 0.08)
            out[y * W + x] = mix(b if b is not None else sky(sk, y), c, a)

def rock(x, y, s, sc=1.0):
    """light on broken rock: 0 dark .. 1 bright"""
    f = lambda u, v: abs(2 * fbm(u * 0.045 * sc + v * 0.012, v * 0.034 * sc, s, 5) - 1)
    a = f(x, y); return clamp(0.5 + (a - f(x - 1.6, y - 1.6)) * 5.0 + (a - 0.2) * 0.4)

def fir(m, x, y, h, dark, seed=0, lit=None):
    """a fir tree standing at (x, y), h high"""
    M = dark; n = max(4, int(h / 4)); L = lit or M
    m.limb(x, y, h * 0.035 + 0.3, x, y - h * 0.3, 0.5, -2, OAK2)
    for k in range(n):
        t = k / n; yy = y - h * (0.12 + 0.86 * t); r = h * 0.24 * (1 - t) + 0.5
        for s in (-1, 1):
            j = (hsh(k, seed, 5) - 0.5) * r * 0.35
            m.limb(x, yy - h * 0.06, h * 0.035 + 0.4, x + s * r + j, yy + h * 0.045, 0.35, t * 4 + (0.5 if s < 0 else 0), L if s < 0 else M)

# ------------------------------------------------------------------ Gem Hunter: mountains at sunset
def gem_hunter(sk):
    out = [None] * (W * H); sx, sy = 228, 92
    glow_at(out, sk, sx, sy, 14, 110, 0xffa060, 0.85)
    for k in range(6):                                       # long thin clouds, lit from below
        cy = 40 + k * 13; cx = (k * 97 + 40) % 320
        for y in range(cy - 5, cy + 6):
            for x in range(W):
                d = fbm(x * 0.02 + k * 9, y * 0.16, 40 + k, 4) - 0.44 - abs(y - cy) * 0.03 - abs(x - cx) / 420
                if d > 0:
                    b = out[y * W + x] or sky(sk, y); near = clamp(1 - math.hypot(x - sx, y - sy) / 230)
                    out[y * W + x] = mix(b, mix(rgb(0x8a68b8), rgb(0xffd0a0), near), clamp(d * 4.2) * 0.75)
    for y in range(sy - 23, sy + 24):
        for x in range(sx - 23, sx + 24):
            d = math.hypot(x - sx, y - sy)
            if d < 22: out[y * W + x] = mix(rgb(0xfffbe0), rgb(0xffd070), clamp((d - 9) / 13) ** 2)
            elif d < 23: out[y * W + x] = mix(out[y * W + x], rgb(0xffd070), 0.5)
    # three ranges, each nearer one darker and clearer
    for r, (base, amp, haze, seed, fr) in enumerate(((118, 34, 0.62, 3, 0.021), (138, 46, 0.30, 8, 0.0145), (158, 30, 0.10, 21, 0.03))):
        top = [base - amp * abs(2 * fbm(x * fr + seed, 0.5, seed, 5) - 1) * 1.5 for x in range(W + 2)]
        hz = rgb((0xe89a90, 0xa878a8, 0x604880)[r])
        for x in range(W):
            for y in range(int(top[x]), H):
                d = y - top[x]; l = rock(x, y, seed, 1.0 + 0.25 * (2 - r)); face = clamp((x - sx) * -0.004 + 0.55 + (top[x + 1] - top[x]) * -0.10)
                l = clamp(l * 0.75 + face * 0.35)
                c = grad([(0, 0x1c1840), (0.4, 0x4c3c78), (0.75, 0x9c74a0), (1, 0xffc898)], l)
                snow = clamp((base - amp * 0.52 + 9 * fbm(x * 0.12, y * 0.12, 77, 2) - y) / 5)
                if snow: c = mix(c, grad([(0, 0x6070b8), (0.5, 0xc8c8f0), (1, 0xfff4e8)], l), snow)
                out[y * W + x] = mix(c, hz, clamp(haze + d / 260 * (1 - haze)))
    # a lake of mist, then two rows of forest
    for y in range(150, 190):
        for x in range(W):
            a = clamp((y - 146) / 26) * (0.35 + 0.65 * fbm(x * 0.016, y * 0.09, 60, 3))
            out[y * W + x] = mix(out[y * W + x], rgb(0xe8a898), a * 0.62)
    rnd = random.Random(3); m = Model(W, H)
    far = Mat(0x243058, 0x3c4c74, 0xa88088); near = Mat(0x0a2420, 0x1c5038, 0x88a050); lit = Mat(0x103428, 0x2c6c40, 0xd0c868)
    for k in range(64):
        x = k * 5.1 + rnd.uniform(-2, 2); fir(m, x, 186 + math.sin(x / 23) * 5, rnd.uniform(13, 24), far, k)
    over(out, m.render(outline=None, crease=False))
    def hill(x): return 184 + math.sin(x / 41 + 1) * 7 + math.sin(x / 15) * 2.4
    for x in range(W):
        y0 = hill(x)
        for y in range(int(y0), H):
            d = y - y0; t = fbm(x * 0.07, y * 0.16, 9, 4); bl = hsh(x, y // 2, 4)
            c = grad([(0, 0xc8d860), (0.05, 0x78a840), (0.3, 0x2c7038), (1, 0x0c3028)], clamp(d / 62 + (t - 0.5) * 0.34))
            out[y * W + x] = mul(c, 0.86 + 0.28 * bl)
    m = Model(W, H)
    for k, (x, h) in enumerate(((12, 58), (38, 40), (300, 62), (278, 44), (316, 44), (60, 27), (250, 28))): fir(m, x, hill(x) + 5, h, near, k + 90, lit)
    over(out, m.render(outline=0x04100c))
    return out, {}

# ------------------------------------------------------------------ Deep Dive: the reef
def deep_dive(sk):
    out = [None] * (W * H)
    for y in range(12, 215):                                 # shafts of light
        for x in range(W):
            u = x - (y - 12) * 0.32; s = 0.0
            for cx, w, k in ((20, 13, 1), (62, 7, .7), (104, 17, 1), (150, 9, .8), (196, 14, 1), (236, 7, .7), (282, 16, .9), (-30, 14, .8)):
                s += k * math.exp(-((u - cx) / (w + y * 0.06)) ** 2)
            a = s * 0.40 * (1 - clamp((y - 12) / 190)) ** 1.1 * (0.8 + 0.4 * vn(u * 0.2, 1, 5))
            if a > 0.10 or (BAYER[(y & 7) * 8 + (x & 7)] + 0.5) / 64 < a / 0.10: out[y * W + x] = mix(sky(sk, y), rgb(0xb8f8ff), clamp(max(a, 0.05)))
    for r, (base, amp, seed, col, hz) in enumerate(((176, 60, 4, 0x1c5c8c, 0.8), (200, 52, 11, 0x103c64, 0.45))):       # far reefs in the haze
        for x in range(W):
            top = base - amp * max(0, 2 * fbm(x * 0.017 + seed, 0.3, seed, 4) - 0.86) * 1.7
            for y in range(int(top), H):
                b = out[y * W + x] or sky(sk, y); l = rock(x, y, seed + 30, 1.3); c = mix(rgb(col), rgb(0x68b8d8), clamp(l - 0.42) * 0.9)
                out[y * W + x] = mix(c, b, hz * 0.62 + 0.1)
    def sand(x): return 212 + math.sin(x / 29) * 8 + math.sin(x / 11) * 3
    for x in range(W):
        y0 = sand(x)
        for y in range(int(y0), H):
            d = y - y0; rip = math.sin(d * 0.9 + 2.2 * math.sin(x / 17 + d / 9) + fbm(x * .05, y * .05, 3, 2) * 7)
            caus = max(0, 1 - abs(fbm(x * 0.075, y * 0.17, 20, 3) - 0.5) * 16) * clamp(1.2 - d / 40)       # light rippling on the sand
            c = grad([(0, 0xfff0b0), (0.1, 0xe8cc80), (0.55, 0xa88850), (1, 0x54503c)], clamp(d / 46)); c = mul(c, 0.93 + 0.10 * rip + 0.10 * (hsh(x, y) - 0.5))
            out[y * W + x] = add(c, (110, 130, 110), caus * 0.6)
    m = Model(W, H); rnd = random.Random(12)
    R = Mat(0x14283c, 0x486478, 0xa8d0d0); C1 = Mat(0x6c1038, 0xf04870, 0xffc0b0); C2 = Mat(0x804008, 0xff9830, 0xffeca0); C3 = Mat(0x401868, 0xa858d8, 0xf0c0ff); G = Mat(0x084430, 0x209860, 0xb8f080)
    for cx, cy, rx in ((40, 226, 27), (62, 231, 15), (266, 224, 32), (298, 230, 20), (150, 233, 14)):             # boulders
        m.ball(cx, cy, 0, rx, rx * 0.68, R, rz=10)
        for k in range(7): a = rnd.uniform(3.4, 6.0); m.ball(cx + math.cos(a) * rx * .6, cy + math.sin(a) * rx * .4, 3, rx * rnd.uniform(.25, .4), rx * rnd.uniform(.2, .3), R, rz=6)
    def branch(x, y, a, ln, r, M, d, z):
        ex, ey = x + math.sin(a) * ln, y - math.cos(a) * ln; m.limb(x, y, r, ex, ey, r * 0.72, z, M)
        if d == 0: m.ball(ex, ey, z + 1, r * 1.1, r * 1.1, M); return
        for q in (-1, 1): branch(ex, ey, a + q * rnd.uniform(0.3, 0.55), ln * 0.76, r * 0.74, M, d - 1, z + q * 0.5)
    for x, y, ln, M in ((118, 216, 12, C1), (206, 214, 11, C2), (252, 200, 9, C1), (30, 210, 8, C2), (296, 214, 8, C3), (84, 226, 7, C3)): branch(x, y, 0.05, ln, 2.7, M, 3, 6)
    for x, y, r, M in ((136, 224, 8, C3), (190, 224, 7, C1), (228, 236, 8, C2), (12, 236, 9, C1), (100, 240, 5, C2)):               # brain coral
        m.ball(x, y, 4, r, r * 0.76, M)
        for k in range(16): a = k * 2.4; q = (k / 16) ** .5; m.ball(x + math.cos(a) * q * r * .86, y + math.sin(a) * q * r * .62, 4 + r * .65 * (1 - q * q) ** .5, 1.2, 1.0, M, rz=1.6)
    for k, x0 in enumerate((16, 24, 72, 78, 168, 176, 234, 240, 304, 312)):                                              # kelp
        px, py = x0, 232; top = 60 + (k * 23) % 50
        for j in range(top // 6):
            nx = x0 + math.sin(j * 0.55 + k) * 4.2 * min(1, j / 4); ny = py - 6; m.limb(px, py, 1.3, nx, ny, 1.2, 8, G)
            s = 1 if j % 2 else -1; m.limb(nx, ny, 1.6, nx + s * 5.2, ny - 3.6, 0.5, 7.5, G); px, py = nx, ny
    for x, y in ((166, 240), (60, 246)):                                                                             # starfish
        for k in range(5): a = k * TAU / 5 - 1.57; m.limb(x, y, 2.2, x + math.cos(a) * 6.4, y + math.sin(a) * 4.6, 0.9, 12, C2)
    pic = m.render(outline=0x041828, ink=0.7)
    for i, c in enumerate(pic):                              # everything a little blue with depth
        if c: out[i] = mix(c, rgb(0x1868a0), 0.13 + 0.16 * clamp((190 - i // W) / 60))
    return out, {}

# ------------------------------------------------------------------ Star Catcher: the ringed giant
def star_catcher(sk):
    out = [None] * (W * H); rnd = random.Random(11)
    for y in range(12, H):                                   # two clouds of gas run into each other
        for x in range(W):
            wx = fbm(x * 0.012, y * 0.012, 1, 4) * 2.2; wy = fbm(x * 0.012 + 7, y * 0.012, 2, 4) * 2.2
            n = fbm(x * 0.014 + wx, y * 0.018 + wy, 3, 5); e = math.exp(-((y - 118 + (x - 120) * 0.28) / 58) ** 2) * clamp(1.15 - x / 420)
            v = clamp((n - 0.34) * 2.5 * e); v2 = clamp((fbm(x * 0.016 + wy, y * 0.016 - wx, 8, 5) - 0.45) * 3 * e)
            if v + v2 > 0.05:
                c = mix(sky(sk, y), grad([(0, 0x20104c), (0.4, 0x7c2c9c), (0.72, 0xf060a0), (1, 0xffe0c0)], v), clamp(v * 1.5)); out[y * W + x] = add(c, (30, 120, 200), v2 * 0.65)
    for i in range(300):
        x, y = rnd.randint(0, 319), rnd.randint(13, 255); b = rnd.random() ** 3; c = rgb(rnd.choice((0xffffff, 0xa8c8ff, 0xffd8b0, 0xffffff)))
        out[y * W + x] = mix(out[y * W + x] or sky(sk, y), c, 0.35 + 0.65 * b)
        if b > 0.7:
            for r in range(1, 2 + int(b * 4)):
                for dx, dy in ((r, 0), (-r, 0), (0, r), (0, -r)):
                    if 0 <= x + dx < W and 13 <= y + dy < H: j = (y + dy) * W + x + dx; out[j] = mix(out[j] or sky(sk, y), c, 0.55 / r)
    cx, cy, r = 250, 215, 72; L = hd.LIGHT
    def planet(x, y):
        u, v = (x - cx) / r, (y - cy) / r; q = u * u + v * v
        if q > 1.06: return None
        if q > 1: return ('air', (1.06 - q) / 0.06)
        w = math.sqrt(1 - q); tl = v * 0.94 - u * 0.30                                                                       # its bands are tipped, and churn
        s = fbm(u * 2.2 + w, tl * 6, 5, 4); b = tl * 5.2 + (s - 0.5) * 1.7 + 0.5 * vn(u * 5, tl * 11, 9)
        c = grad([(0, 0xb85c28), (0.2, 0xffc070), (0.36, 0xfff0c8), (0.5, 0xe08840), (0.66, 0x984428), (0.8, 0xffa858), (1, 0xb85c28)], (b * 0.5) % 1.0)
        d2 = ((u + 0.25) / 0.20) ** 2 + ((tl - 0.34) / 0.10) ** 2
        if d2 < 1: c = mix(rgb(0xd03c20), rgb(0xffa070), abs(math.sin(d2 * 5)))                                           # the great storm
        l = clamp((u * L[0] + v * L[1] + w * L[2]) * 1.25 + 0.06); return ('ball', mix(rgb(0x08061c), c, l ** 0.8))
    def ring(x, y):
        dx, dy = x - cx, y - cy; u = dx * 0.955 + dy * -0.297; v = (dx * 0.297 + dy * 0.955) / 0.235; q = math.hypot(u, v) / r
        if not 1.28 < q < 2.05 or 1.70 < q < 1.755: return None
        t = vn(q * 34, 0.5, 4); a = (0.35 + 0.6 * t) * clamp((q - 1.28) * 12) * clamp((2.05 - q) * 12); return v > 0, mix(rgb(0x907068), rgb(0xffe8c8), t), a, u
    for y in range(cy - 100, H):
        for x in range(W):
            j = y * W + x; p = planet(x, y); g = ring(x, y)
            if g and not g[0]: out[j] = mix(out[j] or sky(sk, y), mul(g[1], 0.35 if g[3] > 10 and (x - cx) > 0 else 0.9), g[2])
            if p: out[j] = p[1] if p[0] == 'ball' else mix(out[j] or sky(sk, y), rgb(0xffb080), 0.4 * p[1] * (1 if x < cx + 20 else 0.2))
            if g and g[0]: out[j] = mix(out[j] or sky(sk, y), g[1], g[2])
    m = Model(80, 80, 1.0, 40, 40); from cast import _craters
    C = _craters(77, 22); M1 = Mat(0x10122c, 0x848cb0, 0xf4f8ff); M2 = Mat(0x0c0e20, 0x5c6488, 0xc0c8e0)
    def moon(x, y, z):
        bx = by = 0; t = M2 if fbm(x * 2 + 5, y * 2, 3, 3) > 0.55 else M1
        for a, qy, cr in C:
            rr = math.sqrt(1 - qy * qy); d = math.sqrt((x - math.sin(a) * rr) ** 2 + (y - qy) ** 2 + (z - math.cos(a) * rr) ** 2); cr *= 0.7
            if d < cr * 1.3: s = -1 if d < cr else 0.8; bx += s * (x - math.sin(a) * rr) / cr * 0.8; by += s * (y - qy) / cr * 0.8
        return t, bx, by
    m.globe(0, 0, 0, 21, moon); over(out, m.render(outline=None), 8, 10, 80)
    return out, {}

# ------------------------------------------------------------------ Dodge Ball: the neon city
def dodge_ball(sk):
    out = [None] * (W * H); hy = 128; sx, sy, R = 160, 104, 50
    glow_at(out, sk, sx, sy + 10, 30, 170, 0xff60a0, 0.55, y1=hy)
    for y in range(sy - R, hy):                              # the striped sun
        for x in range(sx - R, sx + R):
            d = math.hypot(x + .5 - sx, y + .5 - sy)
            if d < R and not (y > 84 and (y - 84) % 8 < 1 + (y - 84) // 9): out[y * W + x] = mix(out[y * W + x] or sky(sk, y), grad([(0, 0xfff890), (0.45, 0xffa840), (1, 0xff3890)], (y - sy + R) / (hy - sy + R)), clamp(R - d))
    rnd = random.Random(5)
    for layer, (lo, hi, body, rim_, win) in enumerate(((26, 62, 0x5c1c74, 0xff70c0, 0.16), (14, 52, 0x140c34, 0x58c8ff, 0.34))):
        x = -4
        while x < W:
            w = rnd.randint(13, 27); h = rnd.randint(lo, hi) * (0.5 if layer and 110 < x < 200 else 1); top = int(hy - h); kind = rnd.randint(0, 3)
            for xx in range(max(0, x), min(W, x + w - 1)):
                u = (xx - x) / (w - 1); t0 = top - (int((1 - abs(u - .5) * 2) * 9) if kind == 1 else 0) - (4 if kind == 2 and .25 < u < .75 else 0)
                for y in range(max(13, t0), hy):
                    c = mix(rgb(body), rgb(0xd03890), clamp((y - top) / 70) * (0.55 if layer == 0 else 0.30)); c = mul(c, 1.25 - 0.55 * u)
                    if xx == x or y == t0: c = mix(c, rgb(rim_), 0.7)
                    px, py = (xx - x) % 4, (y - top) % 5
                    if 1 <= px <= 2 and 2 <= py <= 3 and y > top + 1 and hsh((xx - x) // 4 + x * 7, (y - top) // 5, layer) < win: c = rgb((0xfff0a0, 0x70f0ff, 0xffb060)[int(hsh(x, (y - top) // 5, 9) * 3)])
                    out[y * W + xx] = c
            if kind == 3 and layer:
                for y in range(max(13, top - 12), top): 
                    if 0 <= x + w // 2 < W: out[y * W + x + w // 2] = rgb(0xff4060) if y == max(13, top - 12) else rgb(0x584080)
            x += w
    for y in range(hy, H):                                   # a wet floor: the city upside down, then the glowing grid
        d = y - hy + 0.6
        for x in range(W):
            my = int(hy - d * 1.15 + 1.4 * math.sin(d * 1.3 + x / 21)); mx = max(0, min(319, x + int(2.2 * math.sin(d * .8)))); c = grad([(0, 0x5c1c68), (0.35, 0x200c40), (1, 0x080414)], d / 128)
            if my > 14: c = mix(c, out[my * W + mx] or sky(sk, my), 0.42 * (1 - d / 128) ** 1.5)
            gz = 420 / d; gx = (x - 160) * gz / 100; w = gz / 100
            lx = abs(gx / 1.75 - round(gx / 1.75)) * 1.75 / w; dz = 420 / (d * d) * 0.5; lz = abs(gz / 4 - round(gz / 4)) * 4 / max(dz * 2, 1e-6)
            g = max(clamp(1.1 - lx), clamp(1.1 - lz)); h = max(math.exp(-lx * lx / 7), math.exp(-lz * lz / 7)) * 0.32
            fade = clamp(d / 12); out[y * W + x] = mix(add(c, (200, 40, 220), h * fade), rgb(0xff70f0), g * 0.85 * fade)
    for y, k in ((hy - 1, .6), (hy, 1), (hy + 1, .7), (hy + 2, .3)):
        for x in range(W): out[y * W + x] = mix(out[y * W + x], rgb(0xffc0f0), k)
    for d, c, k in ((0, 0xff40c0, .35), (1, 0xffa0e8, 1), (2, 0xff40c0, .5), (3, 0x40e0ff, .5), (4, 0xb0f8ff, 1), (5, 0x40e0ff, .35)):          # the arena's neon frame
        x0, y0, x1, y1 = 1 + d, 13 + d, 318 - d, 254 - d
        for x in range(x0, x1 + 1):
            for y in (y0, y1): out[y * W + x] = mix(out[y * W + x] or sky(sk, y), rgb(c), k)
        for y in range(y0, y1 + 1):
            for x in (x0, x1): out[y * W + x] = mix(out[y * W + x] or sky(sk, y), rgb(c), k)
    return out, {}

# ------------------------------------------------------------------ Firefly Night: a moonlit meadow
def firefly_night(sk):
    out = [None] * (W * H); rnd = random.Random(21); mx, my = 246, 52
    for i in range(150):
        x, y = rnd.randint(0, 319), rnd.randint(14, 150); out[y * W + x] = mix(sky(sk, y), rgb(rnd.choice((0xffffff, 0xb0c8ff, 0xffe8c0))), 0.25 + 0.75 * rnd.random() ** 2)
    glow_at(out, sk, mx, my, 17, 118, 0x7090e0, 0.75)
    for y in range(20, 104):                                 # thin clouds, silver where they pass the moon
        for x in range(W):
            d = fbm(x * 0.018 + 3, y * 0.07, 31, 5) - 0.53 + 0.08 * math.sin(y / 9)
            if d > 0: near = clamp(1 - math.hypot(x - mx, (y - my) * 1.3) / 130); out[y * W + x] = mix(out[y * W + x] or sky(sk, y), mix(rgb(0x303c70), rgb(0xd0dcff), near), clamp(d * 5) * 0.6)
    from cast import _craters
    m = Model(48, 48, 1.0, 24, 24); C = _craters(9, 14); A = Mat(0xa8a080, 0xfff8d8, 0xffffff); B = Mat(0x908868, 0xd8d0b0, 0xf0ecd0)
    def moon(x, y, z):
        bx = by = 0
        for a, qy, cr in C:
            rr = math.sqrt(1 - qy * qy); d = math.sqrt((x - math.sin(a) * rr) ** 2 + (y - qy) ** 2 + (z - math.cos(a) * rr) ** 2)
            if d < cr * .7: bx -= (x - math.sin(a) * rr) * 1.0; by -= (y - qy) * 1.0
        return (B if fbm(x * 2.1 + 9, y * 2.1, 6, 3) > 0.53 else A), bx, by
    m.globe(0, 0, 0, 18, moon); over(out, m.render(outline=None), mx - 24, my - 24, 48)
    for r, (base, a, col, top_) in enumerate(((148, 9, 0x24386c, 0x5870b0), (160, 11, 0x182c50, 0x40609c))):                   # hills, mist between them
        for x in range(W):
            y0 = base + math.sin(x / (31 + r * 9) + r * 2) * a + math.sin(x / 13 + r) * 3 - 4 * vn(x * 0.5, r, 3)
            for y in range(int(y0), H): out[y * W + x] = mix(mix(rgb(top_), rgb(col), clamp((y - y0) / 5)), rgb(0x6880b8), 0.5 * clamp((y - y0) / 44))
    m = Model(W, H); F1 = Mat(0x10203c, 0x1c3858, 0x6c90c0); F2 = Mat(0x040c10, 0x0c2428, 0x5c88a0)
    for k in range(46): x = k * 7.1 + rnd.uniform(-3, 3); fir(m, x, 184 + math.sin(x / 40) * 5, rnd.uniform(16, 34), F1, k, F1)
    over(out, m.render(outline=None, crease=False))
    for y in range(168, 212):
        for x in range(W): out[y * W + x] = mix(out[y * W + x], rgb(0x7898c8), clamp((y - 164) / 26) * 0.5 * fbm(x * .015, y * .08, 50, 3))
    def near(x): return 206 + math.sin(x / 37) * 7 + math.sin(x / 11) * 2
    for x in range(W):
        y0 = near(x)
        for y in range(int(y0), H):
            d = y - y0; t = fbm(x * .06, y * .13, 5, 4); lit = math.exp(-((x - 215) / 120) ** 2)
            out[y * W + x] = mul(grad([(0, 0xa8e088), (0.06, 0x4c9058), (0.4, 0x1c5038), (1, 0x061c1c)], clamp(d / 50 + (t - .5) * .4 + 0.10 * (1 - lit))), 0.85 + 0.3 * hsh(x, y // 2, 2))
    m = Model(W, H)
    for k, (x, h) in enumerate(((14, 78), (40, 54), (286, 64), (306, 86), (66, 34))): fir(m, x, near(x) + 5, h, F2, k + 60, Mat(0x081820, 0x163c40, 0x90b8c8))
    Gm = Mat(0x0c3428, 0x3c8848, 0xc0f090)
    for k in range(120): x = rnd.uniform(0, 320); y = near(x) + rnd.uniform(0, 44); h = rnd.uniform(3, 7); s = rnd.uniform(-2.4, 2.4); m.limb(x, y, 0.55, x + s, y - h, 0.3, y / 9, Gm)
    for k in range(34):
        x = rnd.uniform(4, 316); y = near(x) + rnd.uniform(6, 34); M = rnd.choice((Mat(0x6878c0, 0xd8e0ff, 0xffffff), Mat(0x803868, 0xf080b8, 0xffd0f0), Mat(0x907020, 0xf8d860, 0xffffd0)))
        m.limb(x, y + 4, .4, x, y, .4, y / 9, Gm)
        for q in range(4): m.ball(x + math.cos(q * 1.57) * 1.1, y + math.sin(q * 1.57) * 1.0, y / 9 + 1, .9, .8, M, rz=.5)
    over(out, m.render(outline=None))
    return out, {}

# ------------------------------------------------------------------ Torchlight: the hill cave
def torchlight(sk, GROUND, cliff, in_cave):
    out = [None] * (W * H); sx, sy = 70, 168
    glow_at(out, sk, sx, sy, 16, 150, 0xffa050, 0.9, y1=GROUND)
    for k in range(5):
        cy = 60 + k * 19
        for y in range(cy - 7, cy + 8):
            for x in range(W):
                d = fbm(x * .017 + k * 5, y * .14, 60 + k, 4) - .45 - abs(y - cy) * .024
                if d > 0: out[y * W + x] = mix(out[y * W + x] or sky(sk, y), mix(rgb(0x6c3c88), rgb(0xffb080), clamp(1.1 - math.hypot(x - sx, y - sy) / 190)), clamp(d * 4) * .7)
    for y in range(sy - 20, sy + 20):
        for x in range(sx - 20, sx + 20):
            d = math.hypot(x - sx, y - sy)
            if d < 19: out[y * W + x] = mix(rgb(0xfffce0), rgb(0xffc860), clamp((d - 8) / 11) ** 2)
    for r, (b, a, f, c0, c1) in enumerate(((160, 12, 25, 0xc07898, 0x7c4c88), (176, 9, 31, 0x7c9850, 0x2c5040))):
        for x in range(W):
            y0 = b + math.sin(x / f + r) * a + math.sin(x / 13 + 1) * 4 - 3 * vn(x * .4, r, 8)
            for y in range(int(y0), GROUND): out[y * W + x] = mix(mix(rgb(c0), rgb(c1), clamp((y - y0) / 14 + .4 * (fbm(x * .1, y * .15, r, 3) - .5))), rgb(0xffa878), clamp(.35 - abs(x - sx) / 500) * (1 - r * .4))
    rnd = random.Random(5); m = Model(W, H)
    for k in range(15): x = 4 + k * 13 + rnd.uniform(-4, 4); fir(m, x, 200 + rnd.uniform(-4, 3), rnd.uniform(14, 28), Mat(0x142c2c, 0x2c5038, 0xe0a860), k)
    over(out, m.render(outline=None))
    cx = 275
    for x in range(W):
        top = cliff(x)
        for y in range(max(12, min(top, GROUND)), GROUND):
            if in_cave(x, y):                                # the back wall: fitted stones, lit in the middle
                row = (y + 2) // 12; off = 6 if row % 2 else 0; bx = (x + off) // 14; u = (x + off) % 14; v = (y + 2) % 12
                lit = clamp(1.05 - math.hypot((x - 263) / 52, (y - 166) / 60)); tone = .8 + .35 * hsh(bx, row, 3) + .22 * (fbm(x * .2, y * .2, 4, 3) - .5)
                c = grad([(0, 0x241410), (0.5, 0x84563c), (1, 0xf0c088)], clamp(lit * tone * 1.05 + .08))
                if u == 0 or v == 0: c = mul(c, .42)
                elif u == 1 or v == 1: c = mul(c, 1.25)
                elif u == 13 or v == 11: c = mul(c, .72)
                out[y * W + x] = c
            else:
                l = rock(x, y, 14, 1.25); edge = clamp((226 - x) / 34) if x < 226 else 0; e2 = clamp(1 - (y - top) / 7)
                c = grad([(0, 0x20182c), (.38, 0x56465c), (.7, 0x9c8088), (1, 0xffd8b0)], clamp(l * .85 + edge * .30 + e2 * .25 - .06)); out[y * W + x] = mul(c, .88 + .2 * fbm(x * .04, y * .22, 6, 3))
                if in_cave(x + 3, y + 3) or in_cave(x - 3, y + 3) or in_cave(x, y + 4): out[y * W + x] = mul(out[y * W + x], 1.25 if x < cx else .6)
    for x in range(W):
        for y in range(GROUND, H):
            d = y - GROUND; t = fbm(x * .06, y * .10, 17, 4); c = grad([(0, 0xe0a860), (.05, 0xa8703c), (.35, 0x7c4c2c), (1, 0x3c2420)], clamp(d / 52 + (t - .5) * .35))
            out[y * W + x] = mul(c, .92 + .16 * hsh(x, y, 5))
    m = Model(W, H)
    for k in range(46): x, y = rnd.uniform(0, 320), GROUND + 6 + rnd.uniform(0, 40); r = rnd.uniform(1.2, 3.8); m.ball(x, y, 0, r * 1.3, r, Mat(0x402c28, 0x90705c, 0xd8b898))
    over(out, m.render(outline=0x2c1814, ink=.5))
    m = Model(W, GROUND); Gm = Mat(0x1c4820, 0x58a834, 0xe0f078)
    for x in range(0, W, 1):
        if in_cave(x, GROUND - 1): continue
        for k in range(2): h = 3 + 5 * hsh(x, k, 6) ** 2; s = (hsh(x, k, 7) - .5) * 4; m.limb(x + k * .5, GROUND, .8, x + s, GROUND - h, .3, k, Gm)
    over(out, m.render(outline=None))
    return out, {'cave': (lambda x, y: y < GROUND and in_cave(x, y), 14), 'ground': (lambda x, y: y >= GROUND, 14)}

# ------------------------------------------------------------------ Piston Pass: the works
def piston_pass(sk, X0, SH, N, LT, RT):
    out = [None] * (W * H); lamps = (104, 216)
    def light(x, y): return clamp(.20 + sum(math.exp(-(((x - lx) / (26 + (y - 60) * .36)) ** 2)) * math.exp(-max(0, y - 66) / 105) * (1 if y > 62 else .35) for lx in lamps))
    for y in range(12, H):
        row = (y - 12) // 8; off = 8 if row % 2 else 0
        for x in range(W):
            bx = (x + off) // 16; u = (x + off) % 16; v = (y - 12) % 8; t = hsh(bx, row, 2)
            c = mix(rgb(0x7c3828), rgb(0xb86444), t); c = mul(c, .86 + .3 * (fbm(x * .25, y * .3, 3, 3)))
            if t > .93: c = rgb(0x6c5860)
            if v == 7 or u == 15: c = rgb(0x382428)
            elif v == 0 or u == 0: c = mul(c, 1.28)
            elif v == 6 or u == 14: c = mul(c, .78)
            l = light(x, y); c = mul(c, .25 + 1.05 * l); out[y * W + x] = add(c, (70, 46, 14), max(0, l - .45))
    cu = Mat(0x542008, 0xc8742c, 0xffe0a0, .5); m = Model(W, H)
    def pipe(x0, y0, x1, y1, r, z=2):
        m.limb(x0, y0, r, x1, y1, r, z, cu); n = max(1, int(max(abs(x1 - x0), abs(y1 - y0)) / 40))
        for k in range(n + 1):
            x, y = x0 + (x1 - x0) * k / n, y0 + (y1 - y0) * k / n; d = (2.0, 0) if y0 == y1 else (0, 2.0); m.limb(x - d[0], y - d[1], r + 1.2, x + d[0], y + d[1], r + 1.2, z, cu)
    pipe(-6, 32, 326, 32, 3.4); pipe(23, 32, 23, LT + 6, 3.4); pipe(293, 32, 293, RT + 6, 3.4); pipe(-6, 21, 326, 21, 2.2, 0); pipe(160, 32, 160, 72, 2.6)
    m.ball(160, 74, 4, 7, 7, Mat(0x701010, 0xe03828, 0xffa080), rz=3); m.ball(160, 74, 6, 4.4, 4.4, IRON, rz=2)                              # a valve wheel
    for k in range(5): a = k * TAU / 5; m.limb(160, 74, 1.0, 160 + math.cos(a) * 6, 74 + math.sin(a) * 6, 1.0, 9, Mat(0x701010, 0xe03828, 0xffa080))
    for lx in lamps:
        m.limb(lx, 36, 1.2, lx, 60, 1.2, 1, IRON); m.plate([(lx - 4, 60), (lx + 4, 60), (lx + 11, 68), (lx - 11, 68)], 3, Mat(0x183830, 0x388870, 0xa8f0d0), 1.4); m.ball(lx, 69, 2, 4.6, 3.0, Mat(0xffe080, 0xfff8d0, 0xffffff, glow=True))
    gx, gy = 252, 104; m.ball(gx, gy, 2, 18, 18, cu, rz=4)                                                                      # the steam gauge
    pic = m.render(outline=0x100808)
    for i, c in enumerate(pic):
        if c: out[i] = mul(c, .55 + .75 * light(i % W, i // W)) if abs(i // W - 68) > 6 else c
    for y in range(gy - 15, gy + 16):
        for x in range(gx - 15, gx + 16):
            d = math.hypot(x - gx, y - gy); a = (math.degrees(math.atan2(y - gy, x - gx)) - 135) % 360
            if d < 14.4:
                c = mix(rgb(0xfffff4), rgb(0xb0b8c0), clamp(d / 15) ** 2 + .12 * (y - gy) / 15)
                if 9.5 < d < 12.5 and a < 270: c = mix(c, rgb(0x30a050 if a < 150 else 0xf0b020 if a < 215 else 0xe03020), .85)
                if 7.6 < d < 12.5 and a < 275 and abs(a % 33.75 - 1) < 240 / (d * 4): c = rgb(0x202028)
                nd = abs((x - gx) * math.sin(1.9 * math.pi) - (y - gy) * math.cos(1.9 * math.pi)); al = (x - gx) * math.cos(1.9 * math.pi) + (y - gy) * math.sin(1.9 * math.pi)
                if nd < .9 and -3 < al < 11: c = rgb(0xc81818)
                if d < 2.2: c = rgb(0x383840)
                out[y * W + x] = c
    glow_ = [(lx, 70) for lx in lamps]
    for lx, ly in glow_: glow_at(out, sk, lx, ly, 3, 38, 0xffd890, .55)
    for k in range(N):                                       # the shafts: steel sides, guide rails, a dim red glow far down
        x0 = X0 + k * SH
        for y in range(148, H):
            for x in range(x0, x0 + SH):
                u = (x - x0) / (SH - 1); d = (y - 148) / 108; c = mul(rgb(0x3c4c60), (.5 + .5 * math.sin(u * math.pi)) * (1 - .8 * d)); c = mul(c, .9 + .2 * fbm(x * .3, y * .05, 5, 2)); c = add(c, (150, 40, 10), max(0, d - .55) * .55)
                if (y - 148) % 24 == 0: c = mul(c, .5)
                elif (y - 148) % 24 == 1: c = mul(c, 1.5)
                e = min(x - x0, x0 + SH - 1 - x)
                if e < 3: c = mul(rgb((0x283040, 0xa8b8c8, 0x506070)[e]), .95 - .5 * d); c = mul(c, .55) if y % 12 == 0 else c
                if y < 151: c = rgb((0x101418, 0xb0bcc8, 0x586470)[y - 148])
                out[y * W + x] = c
    for x0, x1, top in ((0, X0, LT), (X0 + N * SH, W, RT)):
        for y in range(top, H):
            for x in range(x0, x1):
                d = y - top; px, py = (x - x0) % 24, (d - 7) % 24; c = mul(mix(rgb(0x8494a4), rgb(0x3c4858), clamp(d / 90)), .9 + .22 * fbm(x * .12, y * .5, 9, 3))
                if d < 7:
                    c = rgb(0xffc828) if ((x + y) // 5) % 2 else rgb(0x201c20); c = mul(c, (1.25, 1.1, 1, 1, .92, .8, .5)[d])
                    if d == 0: c = mix(c, (255, 255, 255), .45)
                elif px == 0 or py == 0: c = mul(c, .5)
                elif px == 1 or py == 1: c = mul(c, 1.3)
                elif px in (4, 5, 20, 21) and py in (4, 5, 20, 21): c = mul(c, 1.45 if px in (4, 20) and py in (4, 20) else .7 if px in (5, 21) and py in (5, 21) else 1.1)
                out[y * W + x] = c
    def ledge(x, y): return (x < X0 and y >= LT) or (x >= X0 + N * SH and y >= RT)
    return out, {'ground': (ledge, 14)}


# ------------------------------------------------------------------ Nebula Strike: an alien city under the nebula (joins up left to right)
def nebula_strike(sk):
    out = [None] * (W * H); rnd = random.Random(77)
    for y in range(8, 236):
        for x in range(W):
            wx = fbm(x / 64, y / 58, 1, 4, 5) * 1.6; e = math.exp(-((y - 78 - 20 * math.sin(x * TAU / W + 1)) / 44) ** 2) + .55 * math.exp(-((y - 168) / 30) ** 2)
            v = clamp((fbm(x / 40 + wx, y / 52 + wx, 3, 5, 8) - .36) * 2.7 * e); v2 = clamp((fbm(x / 40 - wx, y / 44, 9, 4, 8) - .46) * 2.6 * e)
            if v + v2 > .12: c = mix(sky(sk, y), grad([(0, 0x180c3c), (.4, 0x5c2490), (.7, 0xd048b0), (1, 0xffc8d0)], v), clamp(v * 1.7)); out[y * W + x] = add(c, (20, 90, 170), v2 * .55)
    for i in range(240):
        x, y = rnd.randint(0, 319), rnd.randint(9, 200); b = rnd.random() ** 3; c = rgb(rnd.choice((0xffffff, 0xa8c8ff, 0xffd8b0))); out[y * W + x] = mix(out[y * W + x] or sky(sk, y), c, .4 + .6 * b)
        if b > .75:
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                j = max(8, y + dy) * W + (x + dx) % W; out[j] = mix(out[j] or sky(sk, y), c, .45)
    m = Model(96, 96, 1.0, 48, 48)                           # a banded world with a shadow side
    P = [Mat(0x080820, a, b) for a, b in ((0x2c6c90, 0x90e8f0), (0x3c5ca0, 0xa0d0ff), (0x246078, 0x68c8d0))]
    m.globe(0, 0, 0, 30, lambda x, y, z: P[int((y * .95 + x * .3) * 7 + fbm(x * 3 + 5, y * 8, 2, 3) * 3) % 3]); over(out, m.render(outline=None), 196, -2, 96)
    def ridge(x): return 176 + 10 * math.sin(x * TAU / W * 2 + .5) + 6 * math.sin(x * TAU / W * 7 + 1.3)
    for layer, (n, lo, hi, base, col, edge, win, hz) in enumerate(((34, 14, 62, 0, 0x34205c, 0x9058b8, .12, .55), (22, 20, 70, 26, 0x1c2444, 0x50c8d8, .30, .12))):
        T = [ridge(x) + base for x in range(W)]; who = [None] * W
        for k in range(n):
            tx, tw, th, kind = rnd.randint(0, 319), rnd.randint(9, 20), rnd.randint(lo, hi), rnd.randint(0, 3)
            for d in range(tw):
                x = (tx + d) % W; u = abs(d - (tw - 1) / 2) / (tw / 2); top = ridge(tx) + base - th + (0, u * 10, 9 * u * u, 6 if u > .55 else 0)[kind]
                if top < T[x]: T[x] = top; who[x] = (k, d, tw)
        for x in range(W):
            for y in range(int(T[x]), H):
                dd = y - T[x]
                if who[x]:
                    k, d, tw = who[x]; c = mul(rgb(col), 1.45 - .8 * d / tw)
                    if dd < 1.2 or d == 0: c = mix(c, rgb(edge), .75)
                    elif d % 3 and y % 5 in (1, 2) and dd > 4 and d < tw - 1 and hsh(d // 3 + k * 9, y // 5, layer) < win: c = rgb((0xffd860, 0x60e8ff, 0xff9048)[int(hsh(k, y // 5, 4) * 3)])
                else: c = mix(rgb(edge), rgb(col), clamp(dd / 4))
                out[y * W + x] = mix(c, rgb(0x7c2c80), clamp(hz * (.35 + dd / 70)))
    return out, {}

# ------------------------------------------------------------------ Starfire: gas between the hulls (joins up top to bottom); hull(x, y) = the metal's light, or None
def starfire(sk, hull, seam):
    out = [None] * (W * H)
    for y in range(H):
        for x in range(W):
            l = hull(x, y)
            if l is not None:
                c = grad([(0, 0x080c18), (.25, 0x24304c), (.5, 0x566a8c), (.75, 0x90a8c8), (1, 0xf0f8ff)], l); u = x if x < 160 else 319 - x
                c = mul(c, .88 + .22 * fbm(x / 6, y / 16, 5, 3, 0, 16) + (.05 if hsh(x, y, 3) > .8 else 0)); out[y * W + x] = c; continue
            mid = 160 + 50 * math.sin(y * TAU / H + .6); wx = fbm(x / 60, y / 64, 1, 4, 0, 4) * 2; e = math.exp(-((x - mid) / 84) ** 2)
            v = clamp((fbm(x / 44 + wx, y / 32 + wx, 3, 5, 0, 8) - .33) * 2.5 * e); v2 = clamp((fbm(x / 40 - wx, y / 32, 8, 4, 0, 8) - .42) * 2.4 * e)
            c = grad([(0, 0x04041a), (.35, 0x2c1870), (.68, 0x8c34b8), (1, 0xffa0d8)], v); out[y * W + x] = add(c, (0, 90, 150), v2 * .5)
    return out, {'hull': (lambda x, y: hull(x, y) is not None, 15)}
