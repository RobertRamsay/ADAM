# The shoot 'em ups' ships, bosses and explosions, modelled and lit with hd.Model (true-colour pictures).
# Nebula Strike flies to the right, Starfire and Jade Serpent fly up. Sizes are the BOBs' own.
import math, random
from hd import Mat, Model, mix, rgb, clamp
from heroes import GOLD, WHITE

TAU = 2 * math.pi
HULL = Mat(0x38425c, 0x9aa8c8, 0xf4faff, 0.35)
DARK = Mat(0x141a2c, 0x3c4864, 0x8494b4, 0.2)
GLASS = Mat(0x0c4880, 0x38b8f0, 0xe0ffff, 0.9)
CRIM = Mat(0x5c0c20, 0xd82c38, 0xffa080, 0.3)
CRIMD = Mat(0x300814, 0x801c2c, 0xd05848, 0.2)
BRASS = Mat(0x7c4000, 0xf0a020, 0xfff098, 0.4)
TEAL = Mat(0x083c40, 0x28a494, 0xa8ffe0, 0.3)
VIOL = Mat(0x3c1460, 0xb04cc8, 0xffc0ff, 0.35)
def glow(c): return Mat(c, c, c, glow=True)
FIRE = (glow(0xff5818), glow(0xffb028), glow(0xffffc0))

def mirror(pts, cx): return [(2 * cx - x, y) for x, y in pts]
def flip(pic, w): return [pic[(k // w) * w + w - 1 - k % w] for k in range(len(pic))]

def flame(m, x, y, dx, dy, ln, r):
    """an engine's exhaust from (x, y) going (dx, dy)"""
    for c, k, z in zip(FIRE, (1.0, 0.7, 0.4), (1, 2, 3)): m.limb(x, y, r * k, x + dx * ln * k, y + dy * ln * k, r * 0.35 * k, z, c)

def core(m, cx, cy, r, f, z=8):
    """a boss's heart: it beats with f 0..1"""
    m.ball(cx, cy, z, r + 2.2, r + 2.2, DARK, rz=2); m.ball(cx, cy, z + 2, r, r, Mat(0xc04000, 0xffa018, 0xfff080, 0.5), rz=2.4)
    m.ball(cx, cy, z + 4, r * (0.45 + 0.3 * f), r * (0.45 + 0.3 * f), glow(0xffffd0), rz=1)

# ------------------------------------------------------------------ Nebula Strike
def ship(f):
    """the player's ship, 32 x 16, nose to the right"""
    m = Model(32, 16)
    flame(m, 5.5, 8, -1, 0, (3.6, 5.2, 2.4)[f], 2.0)
    m.plate([(6, 7), (9, 0.8), (13, 0.8), (18, 7)], 0, CRIM, 1.2); m.plate([(6, 9), (10, 15.2), (15, 15.2), (20, 9)], 3, HULL, 1.2, 0.9, (0, 0.35))
    m.plate([(9.5, 13.2), (17, 13.2), (15, 15.4), (10.2, 15.4)], 4, CRIM, 0.8)
    m.limb(5, 8, 2.3, 12, 7.8, 3.3, 1, HULL); m.limb(12, 7.8, 3.3, 30, 8.2, 0.7, 1, HULL); m.limb(4.2, 8, 2.2, 6, 8, 2.4, 1.5, DARK)
    m.ball(18.4, 6.4, 3.4, 3.8, 1.8, GLASS, rz=1.6); m.limb(9, 9.8, 0.6, 21, 9.4, 0.5, 4.2, BRASS)
    return m.render(outline=0x060a18)

def dart(f):
    """a dart fighter, 32 x 16, nose to the left"""
    m = Model(32, 16); flame(m, 26.5, 8, 1, 0, 3 + 1.6 * f, 1.8)
    m.plate([(13, 6), (23, 0.6), (28, 0.6), (24, 6)], 0, BRASS, 1.1); m.plate([(13, 10), (23, 15.4), (28, 15.4), (24, 10)], 0, BRASS, 1.1, 0.8, (0, 0.4))
    m.limb(24, 8, 2.8, 13, 8, 3.2, 1, CRIM); m.limb(13, 8, 3.2, 1.6, 8.2, 0.7, 1, CRIM); m.limb(26, 8, 2.3, 24, 8, 2.6, 2, DARK)
    m.ball(10.6, 6.8, 3.0, 3.0, 1.5, Mat(0x805000, 0xffd030, 0xffffc0, 0.8), rz=1.4); m.limb(15, 9.8, 0.5, 24, 9.8, 0.5, 4, CRIMD)
    return m.render(outline=0x18040c)

def spinner(t):
    """a violet saucer, 32 x 16, lamps running round it"""
    m = Model(32, 16); m.ball(16, 9, 0, 14.4, 5.6, VIOL, rz=5); m.ball(16, 10.6, 0.8, 8, 3.4, VIOL.dim(0.6), rz=4.6)
    m.ball(16, 6.0, 2.6, 5.6, 4.6, Mat(0x501878, 0xff80e0, 0xfff0ff, 0.9), rz=4)
    for k in range(9):
        a = (k + t) * TAU / 9
        if math.cos(a) > -0.25: m.ball(16 + math.sin(a) * 12, 9 + math.cos(a) * 3.0, 6, 1.1, 1.0, glow(0xffffa0) if k % 3 == 0 else glow(0x50f0ff), rz=1)
    return m.render(outline=0x14041c)

def heavy(f):
    """a heavy gunship, 32 x 32, its cannon to the left"""
    m = Model(32, 32)
    for y in (3.2, 28.4): m.limb(22, y, 2.6, 29, y, 2.6, -1, DARK); m.ball(30.2, y, 0, 1.6, 1.9, FIRE[2 if f else 1]); m.limb(21, y + (3 if y < 16 else -3), 1.6, 25, y, 1.6, -2, TEAL)
    m.plate([(12, 4), (25, 3), (31, 9), (31, 23), (25, 29), (12, 28), (6, 20), (6, 12)], 0, TEAL, 2.4, 1.0)
    m.plate([(14, 8), (23, 7), (27, 11), (27, 21), (23, 25), (14, 24), (10, 19), (10, 13)], 2, TEAL, 1.6, 0.9, (-0.1, -0.15))
    m.limb(1.5, 16, 2.0, 12, 16, 2.6, 4, DARK); m.limb(1.6, 16, 2.6, 3.0, 16, 2.6, 4.4, HULL)
    core(m, 19, 16, 3.4, f, 3)
    for x, y in ((24.5, 9.5), (24.5, 22.5), (13, 9.4), (13, 22.6)): m.ball(x, y, 3.4, 0.9, 0.9, BRASS)
    return m.render(outline=0x021414)

def seeker(f):
    m = Model(16, 16)
    for k in range(8): a = TAU * k / 8 + f * 0.4; m.limb(8, 8, 1.5, 8 + math.cos(a) * 7, 8 + math.sin(a) * 7, 0.5, 0, HULL)
    m.ball(8, 8, 0, 5.0, 5.0, Mat(0x702008, 0xf07020, 0xffe090, 0.5)); m.ball(8, 8, 5, 2.0, 2.0, glow(0xffffc0 if f == 0 else 0xff3030), rz=1)
    return m.render(outline=0x180804)

def boss(f):
    """the battleship, 64 x 48, its prow to the left"""
    m = Model(64, 48)
    for y, s in ((13, -1), (35, 1)):
        m.plate([(28, y), (44, y + s * 12.4), (58, y + s * 12.4), (52, y)], -3, CRIMD, 1.6, 0.9, (0, s * 0.3)); m.limb(46, y + s * 11, 1.4, 60, y + s * 11, 1.4, -1, HULL)
        m.limb(50, y + s * 1.5, 3.4, 60, y + s * 1.5, 3.8, 1, DARK); m.ball(61.6, y + s * 1.5, 2, 1.8, 3.2, FIRE[1 + (f > 0.5)])
        m.limb(8, y + s * 0.0, 1.5, 24, y + s * 1.0, 1.9, 2, HULL); m.ball(8, y, 3, 2.0, 2.0, DARK)
    m.plate([(1, 24), (14, 13), (34, 7), (58, 9), (62, 17), (62, 31), (58, 39), (34, 41), (14, 35)], 0, CRIM, 3.0, 1.0)
    m.plate([(12, 24), (20, 16), (38, 11), (54, 13), (57, 19), (57, 29), (54, 35), (38, 37), (20, 32)], 3, CRIM, 2.0, 0.9, (-0.08, -0.12))
    for x in (40, 46, 52): m.plate([(x, 14), (x + 3.6, 14), (x + 3.6, 34), (x, 34)], 4, CRIMD, 0.9, 1.0)
    m.limb(2, 24, 2.2, 16, 24, 3.2, 5, DARK); m.limb(1.8, 24, 2.9, 3.6, 24, 2.9, 5.6, BRASS)
    for k in range(4): m.ball(25 + k * 8, 10.6 + abs(k - 1.5) * 0.4, 4.6, 1.3, 1.0, glow(0xffff90) if (k + int(f * 2)) % 2 else glow(0xff8030), rz=1)
    core(m, 30, 24, 6.4, f, 5)
    return m.render(outline=0x14020c)

# ------------------------------------------------------------------ both
def boom(w, h, f, n, seed):
    """explosion frame f of n: a white flash that swells into balls of fire, which cool to smoke"""
    rnd = random.Random(seed); cx, cy = w / 2, h / 2; R = min(w, h) / 2 - 1.0; wide = w / h if w > h else 1.0
    t = f / max(1, n - 1)
    puffs = [(0.0, 0.0, 1.0)] + [(rnd.uniform(0, TAU), rnd.uniform(0.45, 0.85), rnd.uniform(0.4, 0.62)) for _ in range(8)]
    spread = 1 - (1 - t) ** 2; size = min(1.0, 0.5 + t * 2.0) * (1 - 0.5 * max(0.0, t - 0.45) / 0.55); temp = 1.25 - 1.0 * t
    ramp = [(0.0, 0x201018), (0.16, 0x501820), (0.32, 0xb02c18), (0.5, 0xf06818), (0.68, 0xffb830), (0.85, 0xfff080), (1.0, 0xffffff)]
    out = [None] * (w * h)
    for y in range(h):
        for x in range(w):
            best = 0.0; lit = 0.0
            for a, d, sz in puffs:
                px = cx + math.cos(a) * d * R * spread * 0.72 * wide; py = cy + math.sin(a) * d * R * spread * 0.72; rr = R * sz * size * (0.92 if d == 0 else 1)
                u, v = (x + 0.5 - px) / rr, (y + 0.5 - py) / rr; q = u * u + v * v
                if q >= 1: continue
                e = math.sqrt(1 - q)
                if d == 0: e *= 1 - 0.8 * t
                if e > best: best = e; lit = -(u * 0.5 + v * 0.6)
            nz = ((x * 73856093) ^ (y * 19349663) ^ ((f * 7 + seed) * 83492791)) % 997 / 997 - 0.5
            if best < 0.22 + 0.25 * t: continue
            v = clamp(best * temp * 0.95 + lit * 0.22 * (0.3 + t) + nz * 0.10, 0.02, 1.0)
            for (a0, c0), (a1, c1) in zip(ramp, ramp[1:]):
                if v <= a1: out[y * w + x] = mix(rgb(c0), rgb(c1), (v - a0) / (a1 - a0)); break
    for k in range(9):                                       # sparks
        a = rnd.uniform(0, TAU); d = (R - 1) * (0.3 + 0.7 * spread) * rnd.uniform(0.7, 1.05)
        x, y = int(cx + math.cos(a) * d * wide), int(cy + math.sin(a) * d)
        if t < 0.9 and 0 <= x < w and 0 <= y < h: out[y * w + x] = rgb(0xfff0a0 if t < 0.5 else 0xff8020)
    return out

def warp(t, a=0x40d8ff, b=0x8038d0):
    """a spinning gate, 32 x 32"""
    out = [None] * 1024; A, B = rgb(a), rgb(b)
    for y in range(32):
        for x in range(32):
            u, v = x - 15.5, y - 15.5; d = math.hypot(u, v)
            if d > 15.6: continue
            sp = 0.5 + 0.5 * math.sin(math.atan2(v, u) * 3 + d * 0.62 - t * TAU)
            if d > 12.6: c = mix(B, (255, 255, 255), clamp(1 - abs(d - 14) / 1.7) * (0.45 + 0.55 * sp))
            else: c = mix(mix(rgb(0x100428), B, sp), A, sp * clamp(d / 12)); c = mix(c, (255, 255, 255), clamp(1 - d / 4.5))
            out[y * 32 + x] = c
    return out

def bolt(n, up=False):
    """a laser, 16 x 16 (up: the twin bolts from Starfire's wing guns)"""
    m = Model(16, 16)
    if up:
        for x in (1.2, 14.8): m.limb(x, 1.4 + n, 1.2, x, 11.5, 0.8, 0, glow(0x40d8ff)); m.limb(x, 1.6 + n, 0.7, x, 7, 0.5, 3, glow(0xffffff))
        return m.render(outline=None)
    m.limb(2 + n, 8, 1.0, 14.4, 8, 1.5, 0, glow(0x40d8ff)); m.limb(5 + n, 8, 0.6, 14.4, 8, 0.8, 3, glow(0xffffff)); return m.render(outline=None)

LETTERS = {'P': "1110 1001 1110 1000 1000", 'S': "0111 1000 0110 0001 1110", 'M': "10001 11011 10101 10001 10001", 'O': "0110 1001 1001 1001 0110"}
def pill(letter, shine, mat, h=24, w=16):
    """a power-up: a glossy capsule with its letter"""
    m = Model(w, h, 1.0, 8, h / 2); m.limb(-3.2, 0, 4.4, 3.2, 0, 4.4, 0, HULL); m.limb(-2.6, 0, 3.7, 2.6, 0, 3.7, 1.4, mat)
    x = -5 + shine * 3.6; m.ball(x, -2.6, 5, 1.2, 0.8, glow(0xffffff), rz=1)
    out = m.render(outline=0x080818); rows = LETTERS[letter].split(); x0 = 8 - (len(rows[0]) + 1) // 2; y0 = h // 2 - 2
    for r, row in enumerate(rows):
        for c, ch in enumerate(row):
            if ch == '1':
                out[(y0 + r) * w + x0 + c] = (255, 255, 255)
    return out

# ------------------------------------------------------------------ Starfire
def fighter(fl, bank=0):
    """the fighter, 16 x 24, nose up; bank -1 / 1 = rolling left / right"""
    m = Model(16, 24, 1.0, 8, 0); B = Mat(0x203090, 0x4c80f0, 0xc0e0ff, 0.35); W = Mat(0x586890, 0xd0dcf8, 0xffffff, 0.4)
    flame(m, 0, 20, 0, 1, (2.0, 3.2, 1.0)[fl], 1.5)
    for s in (-1, 1):
        r = 0.72 if bank * s > 0 else 1.0; tip = (0.55 * bank, 0.15)
        m.plate([(s * 1.5, 8), (s * 7.4 * r, 15), (s * 7.4 * r, 18.6), (s * 1.5, 18)], 0, B, 1.0, 0.9, tip); m.limb(s * 7.0 * r, 11.5, 0.6, s * 7.0 * r, 17.5, 0.9, 2, W)
        m.plate([(s * 1.4, 16.6), (s * 4.2 * r, 20), (s * 4.0 * r, 21.4), (s * 1.4, 20.4)], 1, CRIM, 0.7)
    m.limb(0, 1.4, 0.6, 0, 9, 2.5, 1, W); m.limb(0, 9, 2.5, 0, 19, 1.9, 1, W); m.ball(bank * 0.5, 9.2, 3.0, 1.4, 2.9, GLASS, rz=1.5)
    return m.render(outline=0x060a20)

def saucer(t):
    """a green saucer seen from above, 32 x 24"""
    m = Model(32, 24); G = Mat(0x085028, 0x3cc860, 0xd0ffa8, 0.4)
    m.ball(16, 12.6, 0, 15.2, 10.4, G, rz=5); m.ball(16, 12.4, 3.0, 11.0, 7.4, G.dim(0.72), rz=2.6); m.ball(16, 12.2, 3.8, 9.0, 6.0, G, rz=2.4)
    m.ball(16, 11.0, 5.0, 5.4, 4.6, Mat(0x105868, 0x60d8e8, 0xf0ffff, 0.9), rz=3)
    for k in range(10):
        a = (k + t) * TAU / 10; m.ball(16 + math.cos(a) * 12.8, 12.6 + math.sin(a) * 8.6, 5, 1.2, 1.1, glow(0xffff90) if k % 2 else glow(0xff5030), rz=1)
    return m.render(outline=0x04180c)

def diver(f):
    """a dart diving down, 16 x 24"""
    m = Model(16, 24, 1.0, 8, 0); O = Mat(0x7c2c00, 0xf88820, 0xffe890, 0.35)
    flame(m, 0, 4, 0, -1, 1.6 + 1.4 * f, 1.4)
    for s in (-1, 1): m.plate([(s * 1.2, 5), (s * 7.4, 1.6), (s * 4.2, 13), (s * 1.2, 15)], 0, CRIM, 1.0, 0.9, (s * 0.15, 0)); m.limb(s * 6.8, 2.4, 0.6, s * 4.6, 11, 0.5, 2, BRASS)
    m.limb(0, 5, 2.3, 0, 13, 2.2, 1, O); m.limb(0, 13, 2.2, 0, 22.4, 0.5, 1, O); m.ball(0, 13.6, 3, 1.2, 2.6, GLASS, rz=1.2)
    return m.render(outline=0x180604)

def turret(f, side):
    """a gun turret on the hull, 16 x 16, its guns across the lane"""
    m = Model(16, 16)
    m.plate([(4, 0.6), (11, 0.6), (14, 4), (14, 12), (11, 15.4), (4, 15.4), (0.8, 12), (0.8, 4)], 0, DARK, 1.4)
    for y in (5.4, 10.6): m.limb(8, y, 1.4, 14.6, y, 1.1, 4, HULL); m.ball(15, y, 5, 0.8, 0.9, FIRE[2] if f == 0 else DARK)
    m.ball(6.8, 8, 3, 4.6, 4.6, CRIM); m.ball(6.2, 7.4, 7.4, 1.7, 1.7, glow(0xffff80) if f == 0 else CRIMD, rz=1)
    p = m.render(outline=0x0c0810); return flip(p, 16) if side else p

def cruiser(f):
    """a cruiser, 48 x 32, nose down"""
    m = Model(48, 32, 1.0, 24, 0)
    for s in (-1, 1):
        m.plate([(s * 4, 5), (s * 20, 7), (s * 23.4, 16), (s * 18, 23), (s * 4, 21)], 0, HULL, 1.8, 0.9, (s * 0.12, 0.05)); m.plate([(s * 6, 9), (s * 13, 9.5), (s * 12, 18), (s * 6, 18)], 1.2, DARK, 1.0)
        m.limb(s * 16, 7, 3.6, s * 16, 18, 3.2, 2, DARK); m.ball(s * 16, 17.8, 5, 2.0, 2.0, Mat(0x103c80, 0x40b0ff, 0xe0ffff, 0.8) if f else FIRE[1]); m.limb(s * 21.8, 14, 0.9, s * 21.8, 25, 0.8, 1, HULL)
        flame(m, s * 16, 4.0, 0, -1, 1.6 + 1.2 * f, 1.8)
    m.limb(0, 4, 5.4, 0, 15, 5.6, 1, HULL); m.limb(0, 15, 5.6, 0, 30, 1.2, 1, HULL); m.plate([(-3, 3), (3, 3), (4, 11), (0, 15), (-4, 11)], 7, CRIM, 1.0)
    m.ball(0, 19.4, 5.0, 2.0, 3.6, GLASS, rz=2); flame(m, 0, 2.4, 0, -1, 1.4, 2.0)
    return m.render(outline=0x080c1c)

def mother(f):
    """Starfire's mothership, 64 x 48, nose down"""
    m = Model(64, 48, 1.0, 32, 0)
    for s in (-1, 1):
        m.plate([(s * 8, 4), (s * 24, 4), (s * 31.4, 12), (s * 31.4, 26), (s * 18, 34), (s * 8, 36)], 0, CRIM, 2.6, 1.0, (s * 0.12, 0)); m.plate([(s * 9, 24), (s * 28, 20), (s * 28, 24), (s * 10, 31)], 2, CRIMD, 1.2)
        m.ball(s * 22.6, 14, 1, 7.6, 8.6, CRIMD, rz=5); m.ball(s * 22.6, 14, 4, 4.4, 5.0, HULL, rz=3); m.ball(s * 22.6, 14.4, 6.8, 2.2, 2.4, glow(0xffff90 if f > 0.5 else 0xff8020), rz=1)
        for x in (26, 16): m.limb(s * x, 26, 1.7, s * x, 39 - (26 - x) * 0.3, 1.4, 3, DARK); m.ball(s * x, 39.6 - (26 - x) * 0.3, 4, 1.5, 1.2, FIRE[2])
        flame(m, s * 14, 4.4, 0, -1, 1.5 + f, 2.4)
    m.plate([(-9, 3), (9, 3), (14, 16), (9, 35), (0, 46.6), (-9, 35), (-14, 16)], 5, CRIM, 2.6, 1.0); m.plate([(-6, 5), (6, 5), (8.6, 12), (-8.6, 12)], 8, CRIMD, 1.2)
    for k in range(4): m.ball(-5.4 + k * 3.6, 8.6, 9, 1.2, 1.0, glow(0xfff090) if (k + int(f * 2)) % 2 else glow(0x40c8ff), rz=1)
    m.plate([(-4, 31), (4, 31), (3, 38), (0, 43.4), (-3, 38)], 8, BRASS, 1.2); core(m, 0, 21, 6.2, f, 8)
    return m.render(outline=0x14020c)

# ------------------------------------------------------------------ Jade Serpent
JADE = Mat(0x0c4c3c, 0x2cc08c, 0xc0ffe0, 0.5); JADED = Mat(0x082c28, 0x187058, 0x68c8a0, 0.3)
STONE = Mat(0x38342c, 0x8c8670, 0xe0dcc4); MOSS = Mat(0x24401c, 0x5c8c34, 0xb0d860)
def quetzal(fl, bank=0):
    """the jade glider, 16 x 24, nose up: feathered wings"""
    m = Model(16, 24, 1.0, 8, 0); flame(m, 0, 18.6, 0, 1, (2.4, 3.6, 1.4, 4.4)[fl], 1.5)
    for s in (-1, 1):
        r = 0.72 if bank * s > 0 else 1.0
        for k in range(4): m.limb(s * 1.8, 9.4 + k * 1.3, 1.5, s * (7.0 - k * 0.9) * r, 13.4 + k * 1.9, 0.8, 2 - k * 0.6, (JADE, GOLD, JADED, CRIM)[k])
    m.limb(0, 2.6, 0.9, 0, 9, 2.6, 2, JADE); m.limb(0, 9, 2.6, 0, 18.4, 1.6, 2, JADE); m.limb(0, 0.9, 0.5, 0, 2.6, 1.1, 3, GOLD); m.ball(0, 7.6, 4, 1.5, 2.4, GLASS, rz=1.4); m.ball(0, 13.4, 4, 1.2, 1.3, GOLD)
    return m.render(outline=0x04140c)
def glider(k):
    """a winged serpent, 16 x 16; its wings beat"""
    m = Model(16, 16, 1.0, 8, 8); u = (0, -3, 0, 3)[k]
    for s in (-1, 1):
        for j in range(3): m.limb(s * 1.4, -1 + j * 1.2, 1.4, s * (6.8 - j * 1.2), -1.4 + u * 0.8 + j * 2, 0.7, -j, (BRASS, CRIM, CRIMD)[j])
    m.limb(0, -4, 1.8, 0, 2, 1.6, 2, CRIM); m.limb(0, 2, 1.6, math.sin(k * TAU / 4) * 1.6, 6.8, 0.5, 2, CRIM); m.ball(0, 0, 3.2, 1.0, 1.4, GOLD)
    for s in (-1, 1): m.ball(s * 1.0, -4.4, 4, 0.7, 0.8, glow(0xffff80), rz=.5)
    return m.render(outline=0x08140c)
def scarab(f):
    m = Model(16, 16, 1.0, 8, 8)
    for s in (-1, 1):
        for y in (-1, 2, 4.6): m.limb(s * 2, y, 0.6, s * 5.8, y + 1.4, 0.4, -1, DARK)
        m.ball(s * (4.6 if f == 0 else 3.8), -2.4 if f == 0 else 1, 3 if f == 0 else 4, 3.4, 2.0, Mat(0xa87820, 0xffe088, 0xffffff, 0.4), rot=s * (-30 if f == 0 else 40)); m.limb(s * 1, -4.6, 0.5, s * 2.8, -7, 0.4, 0, DARK)
    m.ball(0, 1.6, 0, 4.2, 5.4, Mat(0x103870, 0x2890d8, 0xb0f8ff, 0.6)); m.ball(0, -3.6, 0.5, 2.8, 2.0, JADE); m.limb(0, -1.6, 0.4, 0, 6.4, 0.4, 4.0, DARK)
    return m.render(outline=0x040c1c)
def idol(f):
    m = Model(16, 16); m.plate([(3, 0.8), (13, 0.8), (15.2, 4), (15.2, 13), (13, 15.4), (3, 15.4), (0.8, 13), (0.8, 4)], 0, STONE, 2.0, 1.0)
    E = glow(0xffa020) if f else Mat(0x301008, 0x602010, 0x803018); m.limb(3.4, 4.2, 1.2, 12.6, 4.2, 1.2, 1, STONE)
    for x in (4.9, 11.1): m.ball(x, 7.2, 1, 1.7, 1.3, E, rz=1)
    m.limb(8, 6, 1.0, 8, 9, 1.5, 1.4, STONE); m.limb(5, 12, 1.3, 11, 12, 1.3, 0.6, E); m.limb(3, 1.8, 0.8, 8, 1.6, 0.8, 1.8, MOSS); m.ball(13, 14, 1, 1.8, 1.2, MOSS)
    return m.render(outline=0x0c0a08)
def totem(f):
    """a flying stone mask, 32 x 32"""
    m = Model(32, 32, 1.0, 16, 16); E = glow(0xffd040) if f == 0 else glow(0xe04818)
    for k in range(5): a = (k - 2) * 0.42; m.limb(0, -4, 2.2, math.sin(a) * 13, -4 - math.cos(a) * 11, 1.4, -4, (JADE, CRIM, GOLD, CRIM, JADE)[k])
    m.plate([(-9, -9), (9, -9), (11.6, 0), (9.4, 11), (4, 15), (-4, 15), (-9.4, 11), (-11.6, 0)], 0, STONE, 3.0, 1.1)
    for s in (-1, 1): m.ball(s * 12.6, 2, 0, 2.8, 3.8, GOLD); m.ball(s * 12.6, 2, 3, 1.2, 1.8, JADED); m.limb(s * 2.4, -5.0, 1.4, s * 8.4, -6.2, 1.4, 2, STONE); m.ball(s * 5.2, -1.6, 1.0, 2.8, 2.0, DARK); m.ball(s * 5.2, -1.6, 2.4, 1.9, 1.4, E, rz=1)
    m.limb(0, -3, 1.2, 0, 3.6, 2.1, 2, STONE); m.limb(-5, 8.8, 2.2, 5, 8.8, 2.2, 0.4, DARK); m.limb(-4.2, 8.8, 1.1, 4.2, 8.8, 1.1, 3, E)
    for x in (-3.4, 0, 3.4): m.plate([(x - 1, 6.8), (x + 1, 6.8), (x, 9)], 4.6, WHITE, 0.4)
    m.limb(-7.4, -8.0, 1.0, 1, -8.2, 1.0, 2, MOSS); m.ball(0, -7.4, 3, 1.7, 1.7, JADE)
    return m.render(outline=0x0c0a08)
def shard(k):
    m = Model(16, 16, 1.0, 8, 8); a = k * TAU / 8; ca, sa = math.cos(a), math.sin(a)
    m.plate([(x * ca - y * sa, x * sa + y * ca) for x, y in ((0, -7), (6, -2), (4, 6), (-4, 5), (-6, -3))], 0, STONE, 1.8, 1.1); m.ball(0, 0, 1, 2.4, 2.4, JADE); m.ball(-0.4, -0.4, 3.4, 1.0, 1.0, glow(0xe0ffe0))
    return m.render(outline=0x0c0a08)
def serpent(f):
    """the feathered serpent, 64 x 48; its jaws open with f 0..2"""
    m = Model(64, 48, 1.0, 32, 0); j = f * 3.4
    for layer, (n, r, z) in enumerate(((11, 1.0, -8), (10, 0.76, -6))):
        for k in range(n):
            a = math.pi * (0.03 + 0.94 * k / (n - 1)); c, s_ = math.cos(a), math.sin(a); M = (JADE, CRIM, GOLD)[(min(k, n - 1 - k) + layer) % 3]
            m.limb(0, 23, 2.4, c * 27 * r, 23 - s_ * 18.5 * r, 2.8, z, M); m.ball(c * 28.4 * r, 23 - s_ * 19.6 * r, z + 1.5, 1.7, 1.7, Mat(0x103870, 0x30a0e0, 0xd0ffff, 0.6))
    S = Mat(0x144828, 0x3ca048, 0xc0f080, 0.3)
    m.limb(-9, 33, 5, 9, 33, 5, -2, DARK); m.ball(0, 35 + j * 0.7, -1, 11, 7.0, S.dim(0.75)); m.ball(0, 32.5 + j * 0.5, 3, 7.6, 3.0 + j * 0.62, glow(0x701010), rz=3.6)
    if f: m.ball(0, 33 + j * 0.4, 5, 2.4 * f, 1.1 * f, FIRE[1], rz=2); m.ball(0, 33 + j * 0.4, 6.6, 1.3 * f, 0.6 * f, FIRE[2], rz=1)
    m.ball(0, 21, 0, 17, 11.0, S, rz=9); m.ball(0, 27.4, 3.0, 11.4, 5.2, S, rz=8)
    for s in (-1, 1):
        m.limb(s * 3.6, 14.8, 2.0, s * 15, 15.4, 2.2, 7.4, GOLD); m.ball(s * 9.4, 20, 5.6, 4.6, 3.4, DARK, rz=2.6); m.ball(s * 9.4, 20.2, 7.2, 3.4, 2.5, Mat(0xc05000, 0xffc020, 0xffff90, 0.6), rz=1.6); m.limb(s * 9.0, 18.6, 0.7, s * 9.0, 21.8, 0.7, 8.6, Mat(0x100404, 0x180808, 0x301010))
        m.ball(s * 3.2, 26.6, 10.6, 1.0, 0.8, DARK); m.limb(s * 6.4, 30.4, 1.4, s * 5.8, 36.0 + j * 0.4, 0.3, 8, WHITE); m.limb(s * 2.4, 31, 1.0, s * 2.2, 34, 0.3, 8.4, WHITE)
    m.plate([(0, 10.4), (4, 14), (0, 18.6), (-4, 14)], 11, Mat(0x0c5c4c, 0x30e0a8, 0xe0fff0, 0.6), 1.4, 1.0)
    for k in range(3): m.ball(0, 20.6 + k * 2.3, 10, 1.6 - k * 0.2, 0.9, JADED)
    return m.render(outline=0x04100a)
def powergem(letter, shine, mat):
    m = Model(16, 16, 1.0, 8, 8); m.ball(0, 0, 0, 7.0, 7.0, GOLD, rz=4); m.ball(0, 0, 1.4, 5.6, 5.6, mat, rz=4); m.ball(-3 + shine * 5, -3.6, 5, 1.2, 0.9, glow(0xffffff), rz=1); out = m.render(outline=None)
    rows = LETTERS[letter].split(); x0 = 8 - (len(rows[0]) + 1) // 2
    for r, row in enumerate(rows):
        for c, ch in enumerate(row):
            if ch == '1': out[(5 + r + 1) * 16 + x0 + c] = (255, 255, 255)
    return out
def missile(a):
    m = Model(16, 16, 1.0, 8, 8); ca, sa = math.cos(a), math.sin(a); R = lambda x, y: (x * ca - y * sa, x * sa + y * ca)
    def l(x0, y0, r0, x1, y1, r1, z, M): p, q = R(x0, y0), R(x1, y1); m.limb(p[0], p[1], r0, q[0], q[1], r1, z, M)
    l(0, 4, 1.4, 0, 7, 0.5, 0, FIRE[1]); l(0, -3, 1.8, 0, 3.6, 1.8, 1, STONE); l(0, -6.4, 0.5, 0, -3, 1.8, 1, CRIM); l(-1, 2, 0.8, -3.4, 4.6, 0.6, 0, GOLD); l(1, 2, 0.8, 3.4, 4.6, 0.6, 0, GOLD)
    return m.render(outline=0x0c0808)
def jadebolt(f):
    m = Model(16, 16)
    for x in (4.6, 11.4): m.limb(x, 2.4 + f, 0.9, x, 13, 0.7, 0, glow(0x28d890)); m.limb(x, 2.4 + f, 0.6, x, 7, 0.4, 2, glow(0xf0fff0))
    return m.render(outline=0x086040)
