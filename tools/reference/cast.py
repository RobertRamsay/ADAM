# The examples' creatures and things, modelled and lit with hd.Model. Each returns a picture (a list of
# (r, g, b) or None). big = the A1200's 32 x 32 version of a figure that is a 16 x 24 hardware sprite on
# the A500 / 600. Units: about 28 across for the big one.
import math
from hd import Mat, Model, mix, rgb
from heroes import WHITE, BLACK, GOLD

TAU = 2 * math.pi
RED = Mat(0x701028, 0xe83448, 0xffa090, 0.35)
STEEL = Mat(0x404858, 0x98a4b8, 0xf0f8ff, 0.3)
WOOD = Mat(0x5a3010, 0xb07434, 0xe8b870)
OAK2 = Mat(0x40200c, 0x885020, 0xc08848)
IRON = Mat(0x18181c, 0x484450, 0x8c889c, 0.2)
GLASS = Mat(0x184c78, 0x58b8e8, 0xe0fcff, 0.9)

def canvas(big, w=32, h=32, s=1.0, dy=0.0):
    """a model centred on (0, 0): big w x h, or the 16 x 24 version of it"""
    if big: return Model(w, h, s, w / 2, h / 2 + dy)
    return Model(16, 24, 0.55 * s, 8, 12 + dy * 0.55)

def eyes(m, x, y, z, gap, r, look=0.0, blink=False, ly=0.0):
    for sx in (-1, 1):
        if blink: m.limb(x + sx * gap - r * 0.7, y + 0.3, 0.55, x + sx * gap + r * 0.7, y + 0.3, 0.55, z + 1.5, BLACK)
        else:
            m.ball(x + sx * gap, y, z, r, r * 1.25, WHITE, rz=1.0)
            m.ball(x + sx * gap + look, y + 0.3 + ly, z + 1.0, r * 0.5, r * 0.7, BLACK, rz=0.7)

# ------------------------------------------------------------------ Gem Hunter
def hopper(big, squat=0.0, look=0.0, blink=False, stretch=0.0, body=RED, horn=GOLD):
    """a horned blob; squat 0..2 before it springs, stretch as it flies. It stands on the picture's bottom"""
    m = Model(32, 32, 1.0, 16, 31) if big else Model(16, 24, 0.6, 8, 23)
    rx, ry = 10.2 + squat * 1.2 - stretch, 9.4 - squat * 1.8 + stretch * 1.4
    cy = -ry - 1.6
    dark = body.dim(0.6)
    for sx in (-1, 1):
        m.ball(sx * 5.0, -1.7 + stretch * 0.4, 2.0, 3.6, 1.9 + stretch * 0.4, dark, rz=3)
        m.limb(sx * 5.4, cy - ry * 0.72, 2.0, sx * 8.2, cy - ry - 2.2 + squat, 0.7, 0, horn)
    m.ball(0, cy, 0, rx, ry, body, rz=9)
    m.ball(0, cy + ry * 0.42, 1.4, rx * 0.62, ry * 0.5, Mat(0xb83840, 0xff9080, 0xffd0b0), rz=8.0)
    eyes(m, look * 0.6, cy - 1.8, 8.6, 3.7, 2.7, look, blink)
    m.limb(-3.0, cy + 3.8, 0.7, 3.0, cy + 3.8, 0.7, 9.4, Mat(0x400818, 0x500c20, 0x601028))
    for sx in (-1.8, 1.8): m.ball(sx, cy + 4.6, 10.0, 0.9, 1.1, WHITE, rz=0.6)
    return m.render()

def gem(big, t, mat=None, r=9.0):
    """a cut gem turning on its point, t 0..1 = one of its six sides round"""
    m = canvas(big, 32, 32) if big != 'wide' else Model(16, 24, 0.8, 8, 12)
    if big: r = 9.0
    else: r = 11.0
    if mat is None: mat = Mat(0xa04c00, 0xffb818, 0xfffcc8, 0.5)
    n = 6
    for k in range(n):
        a0, a1 = [(q + t) * TAU / n for q in (k, k + 1)]
        am = (a0 + a1) / 2
        if math.cos(am) <= 0.02: continue
        x0, x1 = math.sin(a0) * r, math.sin(a1) * r
        nx, nz = math.sin(am), math.cos(am)
        m.plate([(x0 * 0.55, -r * 0.85), (x1 * 0.55, -r * 0.85), (x1, -r * 0.3), (x0, -r * 0.3)], 1, mat, 0.5, 0.3, (nx * 0.9, -0.75))
        m.plate([(x0, -r * 0.3), (x1, -r * 0.3), (0, r)], 1, mat, 0.5, 0.3, (nx * 1.2, 0.55))
    return m.render()

def cloud(big, k=0):
    m = Model(32, 24, 1.0, 16, 13) if big else Model(16, 24, 0.55, 8, 9)
    M = Mat(0x7888b8, 0xe0ecff, 0xffffff)
    for x, y, r in ((-9, 2, 4.4), (-4, -1.6, 5.6), (2.4, -2.8 + 0.5 * k, 6.2), (8.2, 0.8, 5.0), (0, 3, 5)): m.ball(x, y - 0.3 * k * (x > 0), 0, r + 0.25 * k, r * 0.86, M)
    return m.render(outline=0x3a4a80, ink=0.75)

def pop(big, k):
    """a star burst, k 0..3"""
    m = canvas(big)
    a0 = k * 0.35; r = 5 + 2.4 * k
    for q in range(8):
        a = a0 + q * TAU / 8
        m.limb(math.cos(a) * r * 0.45, math.sin(a) * r * 0.45, 2.4 - 0.4 * k, math.cos(a) * r, math.sin(a) * r, 0.9, 0, Mat(0xff9020, 0xfff0a0, 0xffffff))
    if k < 2: m.ball(0, 0, 2, 5 - k, 5 - k, WHITE)
    return m.render(outline=None if k > 2 else 0x803010)

def crate():
    """16 x 16 on the bottom rows of a 16 x 24 picture (Gem Hunter's Solid block)"""
    m = Model(16, 24, 1.0, 0, 8)
    m.plate([(0, 0), (16, 0), (16, 16), (0, 16)], 0, Mat(0x502c10, 0x98602c, 0xe8b468), 1.0, 1.2)
    for y in (3, 6.4, 9.8): m.plate([(2.4, y), (13.6, y), (13.6, y + 3.1), (2.4, y + 3.1)], 1, Mat(0x6a3c14, 0xb87c3c, 0xf0c078), 0.6, 0.9)
    m.plate([(2.4, 3.6), (4.6, 2.4), (13.6, 12.0), (11.6, 13.6)], 2, Mat(0x6c3c14, 0xd09850, 0xffe0a0), 0.8, 1.0)
    for x, y in ((1.6, 1.6), (14.4, 1.6), (1.6, 14.4), (14.4, 14.4)): m.ball(x, y, 2, 0.8, 0.8, STEEL)
    out = m.render(outline=None)
    for k in range(16):
        for x, y in ((k, 8), (k, 23), (0, 8 + k), (15, 8 + k)): out[y * 16 + x] = rgb(0x2c1608)
    return out

# ------------------------------------------------------------------ Deep Dive
def jelly(big, t):
    """a jellyfish: its bell opens and closes, the arms trail; t 0..1"""
    m = canvas(big, 32, 32, 1.0, -5.0)
    q = math.sin(t * TAU)
    w, h = 10.4 + 1.3 * q, 8.6 - 0.9 * q
    P = Mat(0x901c78, 0xf868b8, 0xffd8f0, 0.45); T = Mat(0x802070, 0xe05cb0, 0xffb0e0)
    m.ball(0, 1.0, 0, w, h, P, rz=8)
    for i, c in enumerate(m.c):                              # the bell is hollow: cut flat, with a frilled rim
        y = ((i // m.W + 0.5) / 3 - m.oy) / m.s
        x = ((i % m.W + 0.5) / 3 - m.ox) / m.s
        if m.z[i] is not None and m.z[i] > 0.2 and y > 2.6 + 0.9 * math.sin(x * 1.5): m.z[i] = m.c[i] = None
    for k in range(5):
        x = (k - 2) * 4.0 * (w / 10.4); py = 1.0
        for j in range(5):
            nx = (k - 2) * (3.8 - 0.3 * j) + 1.5 * math.sin(t * TAU + j * 1.2 + k); ny = py + 2.9
            m.limb(x, py, 1.25 - j * 0.14, nx, ny, 1.1 - j * 0.14, -2 + (k % 2), T); x, py = nx, ny
    for x, y in ((-4, -2.5), (1.5, -4), (4.8, -0.6)): m.ball(x, y, 6.5, 1.3, 1.1, Mat(0xffa0d8, 0xffe0f4, 0xffffff), rz=1)
    return m.render(outline=0x400838)

def shark(t, w=32, h=16):
    """a shark swimming to the right, 32 x 16; its tail beats"""
    m = Model(w, h, 1.0, w / 2, h / 2 + 0.6)
    q = math.sin(t * TAU)
    B = Mat(0x283c58, 0x6484a8, 0xb8d4ec, 0.25); W = Mat(0x90a0b4, 0xe0e8f0, 0xffffff)
    m.limb(-10.5, 0.4 + q * 0.4, 0.9, -14.4, -5.4 + q, 0.6, -1, B); m.limb(-10.5, 0.4 + q * 0.4, 0.9, -13.8, 4.2 + q, 0.5, -1, B)
    m.limb(-3, -2, 2.2, -11.5, 0.3 + q * 0.4, 0.9, 0, B)
    m.ball(3.5, 0, 0, 11.4, 4.3, B, rz=4.2); m.ball(4.5, 1.9, 0.8, 9.6, 2.5, W, rz=3.8)
    m.plate([(-2.5, -3), (3.5, -3.4), (-1.6, -8.0)], 0, B, 0.8)
    m.limb(2.5, 2.2, 1.2, -1.8, 5.8 - q * 0.6, 0.5, 5, B)
    m.ball(10.4, -0.8, 4.2, 1.0, 1.0, WHITE); m.ball(10.7, -0.8, 5.0, 0.6, 0.6, BLACK)
    m.limb(8.6, 2.2, 0.45, 13.0, 1.4, 0.4, 5.0, Mat(0x601020, 0x902030, 0xb03040))
    for k in range(3): m.limb(4.5 - k * 1.3, -1.4, 0.35, 4.2 - k * 1.3, 1.0, 0.35, 5.0, B.dim(0.5))
    return m.render(outline=0x081428)

def pearl(big, t):
    """a pearl in its shell; the shine goes round it"""
    m = canvas(big, 32, 32, 0.95, 1.0)
    S = Mat(0x8a3c60, 0xe08898, 0xffd8c8); L = Mat(0x7c4c78, 0xd0a0c0, 0xffe8f4)
    for k in range(-3, 4): m.limb(0, 4.5, 2.0, k * 3.3, -7.2 + abs(k) * 1.5, 2.3, -4 - abs(k) * 0.2, S if k % 2 else L)
    for k in range(-3, 4): m.limb(0, 6.0, 1.8, k * 3.4, 6.8 + (3 - abs(k)) * 0.7, 1.9, 1, S if k % 2 else L)
    m.ball(0, 0.2, 4, 5.2, 5.2, Mat(0x8c80b0, 0xf0ecff, 0xffffff, 0.6))
    a = t * TAU; m.ball(math.cos(a) * 2.2, 0.2 + math.sin(a) * 2.2, 8.5, 1.1, 1.1, WHITE)
    return m.render(outline=0x301430)

# ------------------------------------------------------------------ Star Catcher
def rocket(big, flame, lean=0.0):
    """the rocket, nose up; flame 0..3; lean = how far its nose leads (pixels)"""
    m = canvas(big, 32, 32, 1.0, -1.0)
    H = Mat(0x7080a8, 0xe0e8f8, 0xffffff, 0.35); R = Mat(0x801828, 0xf04438, 0xffa880, 0.3); B = Mat(0x183078, 0x4078e0, 0xa0d0ff, 0.3)
    k = lean
    for sx in (-1, 1):
        r = 1.0 - 0.28 * (1 if k * sx > 0 else 0) * min(1, abs(k) / 3)
        m.plate([(sx * 2.5, 0), (sx * 10.5 * r, 8.6), (sx * 10.5 * r, 11.4), (sx * 2.5, 8.6)], 0 if sx < 0 else -0.5, B, 1.4, 1.0)
        m.limb(sx * 10.2 * r, 4.2, 0.8, sx * 10.2 * r, 11, 1.0, 1, STEEL)
    F = [Mat(0xff5010, 0xff9020, 0xffd040, glow=True), Mat(0xffd040, 0xffe860, 0xffffff, glow=True)]
    ln = (0, 3.0, 5.0, 4.0)[flame]
    if ln:
        m.limb(0, 9.0, 2.6, -k * 0.2, 9.5 + ln, 0.8, -1, F[0]); m.limb(0, 9.0, 1.4, -k * 0.1, 8.6 + ln * 0.7, 0.6, 2, F[1])
    m.limb(0, 6.5, 3.4, k * 0.7, -5.5, 3.2, 0, H); m.limb(k * 0.75, -7.0, 3.0, k * 1.2, -13.0, 0.6, 0.1, R)
    m.limb(0, 8.6, 2.9, 0, 9.8, 2.4, 0.2, STEEL)
    m.ball(k * 0.5, -2.6, 3.0, 1.9, 2.4, GLASS, rz=1.4); m.limb(-3.0, 4.6, 0.7, 3.0, 4.6, 0.7, 3.0, R)
    return m.render(outline=0x080c20)

def _craters(seed, n):
    out = []; v = seed
    for _ in range(n):
        v = (v * 1103515245 + 12345) % 2147483648; a = v / 2147483648 * TAU
        v = (v * 1103515245 + 12345) % 2147483648; z = v / 2147483648 * 1.8 - 0.9
        v = (v * 1103515245 + 12345) % 2147483648; r = 0.24 + 0.24 * v / 2147483648
        out.append((a, z, r))
    return out

def asteroid(big, t, seed=5, r=11.0):
    """a cratered rock, turning; t 0..1"""
    m = canvas(big, 32, 32) if r > 9 or not big else Model(16, 16, 1.0, 8, 8)
    base = Mat(0x3c2820, 0x9a7050, 0xe8c090); low = Mat(0x2c1c18, 0x6c4c38, 0xa88060)
    C = _craters(seed, 13)
    def surf(x, y, z):
        bx = by = 0; mat = base
        for a, cy, cr in C:
            rr = math.sqrt(1 - cy * cy); a = a + t * TAU
            cx, cz = math.sin(a) * rr, math.cos(a) * rr
            d = math.sqrt((x - cx) ** 2 + (y - cy) ** 2 + (z - cz) ** 2)
            if d < cr:
                k = d / cr
                if k < 0.72: mat = low
                bx -= (x - cx) / cr * 1.0; by -= (y - cy) / cr * 1.0
            elif d < cr * 1.35: bx += (x - cx) / cr * 0.5; by += (y - cy) / cr * 0.5
        return mat, bx, by
    m.globe(0, 0, 0, r, surf)
    for k in range(5):                                       # lumps, so it is no perfect ball
        a = k * TAU / 5 + t * 0.0 + seed; m.ball(math.cos(a) * r * 0.62, math.sin(a) * r * 0.62, -2.0, r * 0.52, r * 0.46, base)
    return m.render(outline=0x140c0c)

def ufo(big, t):
    m = canvas(big, 32, 32, 1.0, 1.0)
    H = Mat(0x106030, 0x48d868, 0xd8ffc0, 0.4)
    m.ball(0, -3.2, 0, 5.6, 6.2, Mat(0x185878, 0x68c8e8, 0xf0ffff, 0.9), rz=5)
    m.ball(0, -2.4, 0.5, 2.6, 2.9, Mat(0x184818, 0x58b838, 0xb8f880), rz=5.2)          # the pilot
    for sx in (-1, 1): m.ball(sx * 1.1, -3.0, 5.2, 0.7, 1.0, BLACK, rz=0.8)
    m.ball(0, 2.0, 2.0, 13.4, 4.3, H, rz=6); m.ball(0, 4.6, 1.0, 7.0, 2.6, H.dim(0.7), rz=5)
    for k in range(7):
        a = (k + t) * TAU / 14 - math.pi / 2; x = math.sin(a) * 11.6
        on = (k + int(t * 4)) % 2
        m.ball(x, 2.4 + math.cos(a) * 1.4, 7.4, 1.25, 1.1, Mat(0xff6040, 0xfff080, 0xffffff, glow=True) if on else Mat(0x601010, 0xc03020, 0xff8060), rz=1)
    return m.render(outline=0x06180c)

def star(big, t):
    """a gold star turning on its point"""
    m = canvas(big, 32, 32); c = math.cos(t * math.pi); R = 11.5
    sq = max(0.18, abs(c)); pts = []
    G = Mat(0xb06000, 0xffc820, 0xfffcc0, 0.4)
    for k in range(10):
        a = -math.pi / 2 + k * TAU / 10; r = R if k % 2 == 0 else R * 0.46
        pts.append((math.cos(a) * r * sq, math.sin(a) * r))
    for k in range(10):                                      # ten facets round the middle
        (x0, y0), (x1, y1) = pts[k], pts[(k + 1) % 10]
        a = -math.pi / 2 + (k + 0.5) * TAU / 10 + (0.9 if k % 2 else -0.9)
        m.plate([(0, 0), (x0, y0), (x1, y1)], 0, G, 0.3, 0.2, (math.cos(a) * 0.75, math.sin(a) * 0.75))
    return m.render(outline=0x502000)

def bolt(big, t=0, hue=0):
    """a laser bolt going up"""
    m = Model(16, 24, 1.0, 8, 12)
    c = ((0x20c0ff, 0x90f0ff), (0x40ff80, 0xc0ffd0))[hue]
    m.limb(0, -6 + t, 2.0, 0, 6, 1.4, 0, Mat(c[0], c[0], c[0], glow=True)); m.limb(0, -5.5 + t, 1.0, 0, 4, 0.7, 3, Mat(0xffffff, 0xffffff, 0xffffff, glow=True))
    return m.render(outline=0x0838a0 if hue == 0 else 0x086020, ink=0.7)

def bomb(big, t):
    m = canvas(big, 32, 32) if not big else Model(16, 24, 1.0, 8, 12)
    s = 0.62 if big else 1.0
    for k in range(8):
        a = (k + t) * TAU / 8; m.limb(0, 0, 1.6 * s, math.cos(a) * 9.6 * s, math.sin(a) * 9.6 * s, 0.8 * s, 0, STEEL)
    m.ball(0, 0, 0, 7.4 * s, 7.4 * s, Mat(0x401058, 0xb038d0, 0xffa0ff, 0.5)); m.ball(0, 0, 6 * s, 2.6 * s, 2.6 * s, Mat(0xffe060, 0xfff8c0, 0xffffff, glow=True))
    return m.render(outline=0x180420)

# ------------------------------------------------------------------ Dodge Ball
def ball(big, t, mat, mat2, r=11.0):
    """a beach ball rolling: six panels round a tilted axis"""
    m = canvas(big, 32, 32); ax, ay = 0.42, -0.82; az = math.sqrt(1 - ax * ax - ay * ay)
    ux, uy, uz = ay, -ax, 0.0; n = math.hypot(ux, uy); ux /= n; uy /= n
    vx, vy, vz = ay * uz - az * uy, az * ux - ax * uz, ax * uy - ay * ux
    def surf(x, y, z):
        h = x * ax + y * ay + z * az
        if h > 0.93: return mat2
        a = math.atan2(x * vx + y * vy + z * vz, x * ux + y * uy + z * uz) / TAU + t / 3
        return mat if int(math.floor(a * 6)) % 2 else mat2
    m.globe(0, 0, 0, r, surf)
    return m.render(outline=0x100420)

def blob(big, squash=0.0, blink=False, look=0.0):
    """Dodge Ball's player: a bouncy blue fellow"""
    m = canvas(big, 32, 32); B = Mat(0x1040a8, 0x30b8ff, 0xd0ffff, 0.6)
    rx, ry = 10.6 + squash, 10.4 - squash
    y = 0.4 + squash
    for sx in (-1, 1): m.ball(sx * 4.4, y + ry - 0.2, 1.0, 3.6, 2.0, Mat(0xa02020, 0xff6040, 0xffc090)); m.ball(sx * (rx - 0.4), y + 1.5, 2.0, 2.4, 2.4, B)
    m.ball(0, y, 0, rx, ry, B, rz=10); eyes(m, 0.4, y - 2.2, 9.2, 3.5, 2.6, look, blink)
    m.limb(-3.2, y + 3.4, 0.7, 0, y + 4.8, 0.8, 9.6, BLACK); m.limb(0, y + 4.8, 0.8, 3.2, y + 3.4, 0.7, 9.6, BLACK)
    return m.render(outline=0x04103c)

# ------------------------------------------------------------------ Firefly Night
def owl(big, f, bob=0.0, blink=False):
    """f = where the wings are: -1 up .. 1 down"""
    m = canvas(big, 32, 32, 1.0 if big else 1.24); k_ = 1.0 if big else 0.72; B = Mat(0x4c2c14, 0xa87440, 0xe8c08c); D = Mat(0x382010, 0x7c5028, 0xb88850); C = Mat(0xa89470, 0xf4e4bc, 0xffffff)
    y = bob + 0.8
    for sx in (-1, 1):                                       # three layers of feathers a wing
        for j in range(4):
            a = f * 0.95 + j * 0.3 - 0.1; r = 14.2 - j * 1.5
            m.limb(sx * 4.5, y - 1.0 + j, 2.6, sx * (4.0 + math.cos(a) * (r - 4)) * k_, y - 1.0 + j + math.sin(a) * 9, 1.5, -2 - j * 0.4, D if j % 2 else B)
        m.limb(sx * 2.4, y + 8.5, 1.0, sx * 2.6, y + 11, 0.9, 3, Mat(0x9c5000, 0xf8a020, 0xffe080))
    m.ball(0, y + 3.0, 0, 7.0, 8.0, B, rz=6); m.ball(0, y + 4.6, 1.8, 4.8, 5.8, C, rz=5.4)
    for r_ in range(3):
        for k in range(-1, 2): m.ball(k * 2.6 + (r_ % 2) * 1.3 - 0.6, y + 2.4 + r_ * 2.2, 7.0, 0.7, 0.6, B, rz=0.4)
    m.ball(0, y - 5.0, 1.2, 8.0, 6.4, B, rz=6.4)
    for sx in (-1, 1):
        m.limb(sx * 5.0, y - 9.4, 1.7, sx * 7.0, y - 12.6, 0.6, 1, D); m.ball(sx * 3.3, y - 4.8, 4.2, 3.6, 3.7, C, rz=3.6)
        if blink: m.limb(sx * 3.3 - 1.8, y - 4.4, 0.6, sx * 3.3 + 1.8, y - 4.4, 0.6, 8.6, BLACK)
        else: m.ball(sx * 3.3, y - 4.8, 7.2, 2.3, 2.3, Mat(0xd88008, 0xffd030, 0xfff8a0), rz=1); m.ball(sx * 3.1, y - 4.8, 8.2, 1.3, 1.5, BLACK, rz=0.6)
    m.limb(0, y - 3.4, 1.4, 0, y - 1.4, 0.5, 8.2, Mat(0x9c5000, 0xf8a020, 0xffe080))
    return m.render(outline=0x140804)

def bat(big, f, body=None):
    """f -1 wings up .. 1 down"""
    m = canvas(big, 32, 32, 1.0 if big else 1.22); k_ = 1.0 if big else 0.76; B = body or Mat(0x3c1868, 0x8848c8, 0xd0a0ff); W = B.dim(0.8); y = -f * 1.0
    for sx in (-1, 1):
        tx, ty = sx * 14.2 * k_, y + f * 8.0; ex, ey = sx * 8.4 * k_, y - 4.8 + f * 1.4
        P = [(sx * 2, y - 1.5), (ex, ey), (tx, ty), (sx * 10.6 * k_, y + 2.4 + f * 3.4), (sx * 7.4 * k_, y + 1.0 + f * 2.2), (sx * 5.0, y + 4.4 + f), (sx * 2, y + 3.4)]
        m.plate(P, -2, W, 1.0, 0.6, (sx * 0.2, 0.25 * f)); m.limb(sx * 2, y - 1.5, 1.0, ex, ey, 0.8, -1, B); m.limb(ex, ey, 0.8, tx, ty, 0.6, -1, B)
        m.limb(sx * 2.4, y - 4.6, 1.7, sx * 3.9, y - 8.6, 0.6, 1.0, B)
    m.ball(0, y + 0.4, 0, 4.9, 5.7, B); m.ball(0, y + 2.0, 2.0, 2.9, 3.2, Mat(0x684090, 0xc898e8, 0xf0d8ff), rz=3.6)
    for sx in (-1, 1): m.ball(sx * 1.9, y - 1.8, 4.6, 1.4, 1.5, Mat(0xff4020, 0xffe040, 0xffffff, glow=True), rz=0.8); m.ball(sx * 1.6, y - 1.6, 5.8, 0.6, 0.8, BLACK, rz=0.5); m.limb(sx * 1.2, y + 1.0, 0.6, sx * 1.2, y + 2.3, 0.3, 5.8, WHITE)
    return m.render(outline=0x100420)

def firefly(k):
    """16 x 16 BOB: wings beat with k 0..3, the lamp swells"""
    m = Model(16, 16, 1.0, 8, 8); g = (0, 1, 2, 1)[k]
    m.ball(0, 3.6, 0, 3.6 + 0.4 * g, 3.4 + 0.4 * g, Mat(0xc8e020, 0xffff60, 0xffffff, glow=True)); m.ball(0, 3.8, 3, 2.0, 1.9, Mat(0xffffff, 0xffffe0, 0xffffff, glow=True))
    m.ball(0, -0.6, 1, 2.0, 2.6, OAK2); m.ball(0, -3.8, 1.4, 2.0, 1.8, OAK2)
    for sx in (-1, 1):
        m.ball(sx * 4.0, -1.8 + (k % 2) * 1.6, 2, 3.0, 1.7, Mat(0x90b0d8, 0xd8ecff, 0xffffff), rot=sx * (30 if k % 2 else -28)); m.limb(sx * 0.8, -5, 0.4, sx * 2.0, -6.6, 0.4, 1, OAK2); m.ball(sx * 0.9, -4.0, 3.0, 0.7, 0.8, WHITE)
    return m.render(outline=0x302008, ink=0.6)

# ------------------------------------------------------------------ Torchlight, Piston Pass (16 x 24, feet on the bottom row)
def thing(s=1.0): return Model(16, 24, s, 8, 23)
def stick():
    m = thing(); m.limb(-6, -1.6, 1.3, 5.4, -6.0, 1.0, 0, WOOD); m.limb(0, -4.0, 0.9, 1.4, -7.4, 0.6, 1, WOOD); m.ball(5.6, -6.0, 1, 1.1, 1.2, Mat(0xa07040, 0xf0d0a0, 0xffffff)); return m.render(outline=0x281004)
def key(t=0):
    m = thing()
    for k in range(14):
        a = k * TAU / 14; b = (k + 1) * TAU / 14; m.limb(-3.8 + math.cos(a) * 2.7, -4.4 + math.sin(a) * 2.7, 1.1, -3.8 + math.cos(b) * 2.7, -4.4 + math.sin(b) * 2.7, 1.1, 0, GOLD)
    m.limb(-1.0, -4.4, 1.0, 6.4, -4.4, 1.0, 0, GOLD); m.limb(3.2, -4.4, 0.8, 3.2, -1.6, 0.8, 0, GOLD); m.limb(5.9, -4.4, 0.8, 5.9, -1.2, 0.8, 0, GOLD)
    if t: m.ball((-4.6, 0.5, 4.4)[t - 1], (-6.6, -5.0, -5.0)[t - 1], 4, 1.2, 1.2, WHITE)
    return m.render(outline=0x482400)
def cloth():
    m = thing(); C = Mat(0x8890b8, 0xf0f0ff, 0xffffff); R = Mat(0x801828, 0xe04040, 0xffa090)
    for k in range(3): m.limb(-5.2 + k * 0.6, -1.9 - k * 2.1, 1.5, 5.2 - k * 0.7, -1.9 - k * 2.1, 1.5, k, R if k == 1 else C)
    m.limb(5.0, -5.5, 1.3, 6.0, -1.6, 1.0, 3, C); return m.render(outline=0x20243c)
def crown(t=0):
    m = thing(); m.limb(-5.2, -2.0, 1.6, 5.2, -2.0, 1.6, 0, GOLD)
    for x, h in ((-5.4, 8.6), (0, 10.6), (5.4, 8.6)):
        m.plate([(x - 2.7, -2.4), (x + 2.7, -2.4), (x, -h)], 0.5, GOLD, 0.9, 0.9); m.ball(x, -h, 1.5, 1.2, 1.2, WHITE)
    for k, x in enumerate((-4, 0, 4)): m.ball(x, -2.2, 2.0, 1.2, 1.1, (RED, Mat(0x105880, 0x30b0f0, 0xd0ffff, 0.8), RED)[k])
    if t: m.ball((-3, 1, 4)[t - 1], -5, 4, 1.2, 1.2, WHITE)
    return m.render(outline=0x482400)
def door(iron=True):
    m = Model(16, 24, 1.0, 0, 0); m.plate([(0, 0), (16, 0), (16, 24), (0, 24)], 0, OAK2, 1.0, 1.2)
    for k in range(3): m.plate([(1.4 + k * 4.5, 1.4), (5.6 + k * 4.5, 1.4), (5.6 + k * 4.5, 23.4), (1.4 + k * 4.5, 23.4)], 1, WOOD, 0.8, 0.9)
    for y in (4.0, 17.5): m.plate([(0.6, y), (15.4, y), (15.4, y + 2.6), (0.6, y + 2.6)], 2, IRON, 0.7, 1.2); [m.ball(x, y + 1.3, 2.4, 0.8, 0.8, STEEL) for x in (2.6, 8, 13.4)]
    m.ball(12.2, 12.4, 2, 1.7, 1.7, GOLD); out = m.render(outline=None)
    for k in range(24): out[k * 16] = out[k * 16 + 15] = rgb(0x1c0c04)
    for k in range(16): out[k] = rgb(0x1c0c04)
    return out
def exit_door(k=0):
    """Piston Pass: a steel door, its lamp blinking"""
    m = Model(16, 24, 1.0, 0, 0); G = Mat(0x184030, 0x38a068, 0x98f0b8, 0.2)
    m.plate([(0, 0), (16, 0), (16, 24), (0, 24)], 0, IRON, 1.0, 1.2); m.plate([(2, 5), (14, 5), (14, 24), (2, 24)], 1, G, 1.2, 1.0); m.plate([(4, 7.6), (12, 7.6), (12, 12.4), (4, 12.4)], 2, GLASS, 0.8, -0.8)
    m.limb(8, 0.9 + 1.4, 1.3, 8, 2.3, 1.3, 2, Mat(0xff3020, 0xffe860, 0xffffff, glow=True) if k else Mat(0x601010, 0xc02818, 0xf07050)); m.limb(11.6, 15.6, 0.8, 11.6, 18.6, 0.8, 3, STEEL)
    m.limb(4, 20.5, 0.6, 12, 20.5, 0.6, 2.4, G.dim()); return m.render(outline=None)
def sconce():
    m = thing(); m.limb(0, -2.5, 1.4, 0, -9.5, 1.4, 0, IRON); m.limb(-3.5, -10.6, 1.3, 3.5, -10.6, 1.3, 1, IRON); m.limb(-2.4, -13, 1.0, 2.4, -13, 1.0, 0, IRON); m.ball(0, -2.0, 0.5, 2.7, 1.6, IRON); m.ball(0, -7, 2, 1.2, 1.2, GOLD); return m.render(outline=0x08060a)
def flame(k, n=6, s=1.0):
    """a flame licking up, k 0..n-1"""
    m = thing(s); t = k / n * TAU
    for j, (r, c) in enumerate(((5.0, 0xe83010), (3.7, 0xff8818), (2.3, 0xffd838), (1.2, 0xfffcd0))):
        M = Mat(c, c, c, glow=True)
        for q in range(7):
            y = -4.0 - q * (2.5 - j * 0.42); rr = r * (1 - q / 7.5) ** 0.8
            m.ball(math.sin(t + q * 0.85) * q * 0.32, y, j * 6, rr, rr * 1.1, M, rz=0.5)
    return m.render(outline=0x701008, ink=0.8)
def torch():
    m = thing(0.95); m.limb(0, -1.4, 1.2, 0, -10, 1.5, 0, WOOD); m.limb(-0.6, -11.6, 2.0, 0.6, -11.6, 2.0, 1, Mat(0x605040, 0xc0a880, 0xffffff))
    for r, c, z in ((3.6, 0xf04810, 0), (2.5, 0xffa020, 5), (1.3, 0xfff080, 9)): m.limb(0, -14, r, 0.8, -19 + r * 0.6, 0.6, z, Mat(c, c, c, glow=True))
    return m.render(outline=0x401004)
def cog(t):
    """a brass cog turning"""
    m = Model(16, 24, 1.0, 8, 12); P = []; B = Mat(0x7c4408, 0xe8a828, 0xfff4a0, 0.4)
    for k in range(8):
        for d, r in ((-0.30, 5.3), (-0.17, 7.3), (0.17, 7.3), (0.30, 5.3)): a = (k + t) * TAU / 8 + d; P.append((math.cos(a) * r, math.sin(a) * r))
    m.plate(P, 0, B, 1.1, 1.2); m.ball(0, 0, -1.2, 3.8, 3.8, B.dim(0.75), rz=2); out = m.render(outline=0x381800)
    for y in range(24):
        for x in range(16):
            d = math.hypot(x - 7.5, y - 11.5)
            if d < 1.6: out[y * 16 + x] = None
    return out
def piston():
    """32 x 32: a hazard-striped plate on a steel block, then the column (its last row goes on down)"""
    m = Model(32, 32, 1.0, 0, 0); S = Mat(0x283040, 0x8898ac, 0xf0f8ff, 0.3)
    m.limb(16, 14, 9.5, 16, 60, 9.5, -8, S); m.plate([(1.5, 5), (30.5, 5), (30.5, 16), (1.5, 16)], 2, Mat(0x303848, 0x74849c, 0xd0dcec), 1.6, 1.2)
    for x in (5, 27): m.ball(x, 10.8, 2.4, 1.5, 1.5, S)
    m.plate([(9, 8), (23, 8), (23, 13.6), (9, 13.6)], 3, Mat(0x202838, 0x4c5a70, 0x98a8c0), 1.0, -1.0); m.plate([(0, 0), (32, 0), (32, 7), (0, 7)], 4, GOLD, 1.2, 1.2)
    out = m.render(outline=None)
    for y in range(1, 6):
        for x in range(32):
            if ((x + y) // 4) % 2: out[y * 32 + x] = mix(out[y * 32 + x], rgb(0x181418), 0.85)
    for x in range(32): out[x] = mix(out[x], (255, 255, 255), 0.5); out[6 * 32 + x] = rgb(0x281c10)
    for y in range(17, 32):                                 # rings sliding out of sight, but never on the last row
        if y in (19, 20): 
            for x in range(32):
                if out[y * 32 + x]: out[y * 32 + x] = mix(out[y * 32 + x], rgb(0x101820), 0.45)
    return out

# ------------------------------------------------------------------ Dig Deep (16 x 24 hardware sprites, 3 colours)
def slime(squat=0.0, stretch=0.0, wob=0.0):
    """a green slime; squat up to 5 = a puddle"""
    m = Model(16, 24, 1.0, 8, 23); G = Mat(0x0c5020, 0x44d048, 0xe8ffe0, 0.6)
    ry = max(1.6, 5.6 - squat * 0.85 + stretch); rx = 6.4 + min(1.0, squat * 0.3) - stretch * 0.5
    m.ball(wob * 0.4, -ry + 0.8, 0, rx, ry, G, rz=5)
    for i, c in enumerate(m.c):
        if (i // m.W + 0.5) / 3 - 23 > 0: m.z[i] = m.c[i] = None
    if squat < 3: eyes(m, 1.0 + wob, -ry - 0.2, 5.0, 2.1, 1.5, 0.4)
    return m.render(outline=0x062810)
def mole(k):
    """a mole to the right, its claws digging, k 0..3"""
    m = Model(16, 24, 1.0, 8, 23); B = Mat(0x40200c, 0xb07840, 0xd89860); C = GOLD; q = math.sin(k * TAU / 4)
    m.limb(-6.4, -3.0, 0.8, -7.4, -5.6, 0.5, -1, C)
    m.ball(-1.2, -4.4, 0, 5.6, 4.2, B, rz=4); m.limb(1.5, -4.8, 3.0, 5.4, -3.8 + q * .3, 1.2, 0.6, B); m.ball(6.6, -3.8 + q * .3, 2, 1.1, 1.0, C)
    m.ball(3.0, -5.8, 3.6, 0.8, 0.9, BLACK)
    for x, p in ((-3.6, -q), (2.6, q)): m.limb(x, -2.2, 1.2, x + 1.6 + p, -0.6 - max(0, p), 1.1, 4, B.dim(.7)); m.limb(x + 1.8 + p, -0.6 - max(0, p), .8, x + 3.6 + p, -0.4 - max(0, p) * 1.4, .4, 5, C)
    return m.render(outline=0x200e04)
def bell(sw):
    """a bell on a wooden post, swinging -1..1"""
    m = Model(16, 24, 1.0, 0, 0); W = Mat(0x40200c, 0xb07840, 0xd89860); G = Mat(0x905008, 0xffcc55, 0xfff0b0)
    m.limb(2.8, 3, 1.2, 2.8, 24, 1.2, 0, W); m.limb(1.6, 2.6, 1.1, 14.2, 2.6, 1.1, 1, W); m.limb(3, 7.4, .8, 6.6, 3.2, .8, 0, W)
    a = sw * 0.42; ca, sa = math.cos(a), math.sin(a); R = lambda x, y: (10 + x * ca - y * sa, 3.6 + x * sa + y * ca)
    def l(x0, y0, r0, x1, y1, r1, z, M): p, q = R(x0, y0), R(x1, y1); m.limb(p[0], p[1], r0, q[0], q[1], r1, z, M)
    l(0, 0, .6, 0, 2.4, .6, 1, W); l(0, 3.4, 1.8, 0, 6.8, 2.7, 2, G); l(-3.0, 8.4, .9, 3.0, 8.4, .9, 3, G); p = R(sw * 1.4, 10.2); m.ball(p[0], p[1], 1, 1.2, 1.2, W)
    return m.render(outline=0x200e04)
def boulder():
    m = Model(16, 24, 1.0, 8, 23); R_ = Mat(0x441122, 0xdd4444, 0xffe0d0)
    m.ball(0, -4.2, 0, 6.4, 4.2, R_, rz=5); m.ball(-2.6, -5.4, 1.6, 3.4, 2.8, R_); m.ball(3.2, -3.4, 1.4, 3.2, 2.8, R_)
    return m.render(outline=0x200810)
