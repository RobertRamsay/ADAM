# Dig Deep's tiles, painted in true colour (16 x 16, every texture joins up with itself), then cut down
# to the A500 / 600's 16 colours or to colours of their own on the A1200.
import math, random
from hd import Mat, Model, mix, rgb, clamp, quant, index_of, snap24, hexc, hist_of
from scenes import fbm, vn, hsh, grad, mul, add, BAYER

S = 16
def paint(fn): return [fn(x, y) for y in range(S) for x in range(S)]
def tn(x, y, s, cells=4, o=3): return fbm(x * cells / S, y * cells / S, s, o, cells, cells)
def bump(h, x, y): return (h(x, y) - h(x - 1, y)) + (h(x, y) - h(x, y - 1))          # light from the upper left on a height

def cells(x, y, pts):
    """the nearest and second nearest of pts (they repeat every 16 pixels) -> (which, distance, how far to the join)"""
    d = sorted((math.hypot((x - px + 8) % 16 - 8, (y - py + 8) % 16 - 8), k) for k, (px, py) in enumerate(pts))
    return d[0][1], d[0][0], d[1][0] - d[0][0]

def soil(ramp, seed, stones=2):
    rnd = random.Random(seed); P = [(rnd.randrange(16), rnd.randrange(16), rnd.uniform(1.3, 2.4)) for _ in range(stones)]
    def f(x, y):
        h = lambda a, b: tn(a % 16, b % 16, seed, 4, 3)
        c = grad(ramp, clamp(0.5 + (h(x, y) - .5) * .7 + bump(h, x, y) * .75 + (hsh(x, y, seed) - .5) * .30))
        for px, py, r in P:
            dx, dy = (x - px + 8) % 16 - 8, (y - py + 8) % 16 - 8; d = math.hypot(dx, dy * 1.25)
            if d < r: c = mix(rgb(ramp[-1][1]), rgb(ramp[1][1]), clamp(.45 + (dx + dy) / r * .4))
            elif d < r + .9 and dx + dy > 0: c = mul(c, .62)
        return c
    return paint(f)

def stone(ramp, seed, n=5, gap=1.3, joint=.42):
    rnd = random.Random(seed); P = [(rnd.uniform(0, 16), rnd.uniform(0, 16)) for _ in range(n * 4)]
    P = [P[0]] + [q for k, q in enumerate(P[1:]) if all(math.hypot((q[0] - o[0] + 8) % 16 - 8, (q[1] - o[1] + 8) % 16 - 8) > 5.4 for o in P[:k + 1])][:n]
    def f(x, y):
        k, d, e = cells(x, y, P); q = P[k]; dx, dy = (x - q[0] + 8) % 16 - 8, (y - q[1] + 8) % 16 - 8
        t = .50 + .16 * (hsh(k, seed) - .5) - (dx + dy) * .052 + (tn(x, y, seed + 3, 8, 2) - .5) * .34
        if e < gap: return mul(grad(ramp, .12), joint / .42)
        if e < gap + 1.1: t += .20 if dx + dy < 0 else -.18
        return grad(ramp, clamp(t))
    return paint(f)

EARTH = [(0, 0x341a10), (.35, 0x663a20), (.65, 0x935a32), (1, 0xd09258)]
GREY = [(0, 0x22222e), (.35, 0x545868), (.65, 0x868c9c), (1, 0xc8d0dc)]
SLATE = [(0, 0x10121e), (.35, 0x2a3046), (.65, 0x4a5470), (1, 0x8090b0)]

def model(px, build, outline=None):
    """things modelled with hd.Model on top of a painted tile"""
    m = Model(S, S); build(m); o = m.render(outline=outline)
    return [a if a is not None else b for a, b in zip(o, px)]

def nuggets(px, mat, seed, n, r, glint=None, sharp=False):
    rnd = random.Random(seed)
    def b(m):
        at = []
        while len(at) < n:
            x, y = rnd.uniform(3, 13), rnd.uniform(3, 13)
            if all(math.hypot(x - a, y - c) > r * 1.7 for a, c in at): at.append((x, y))
        for x, y in at:
            q = r * rnd.uniform(.8, 1.15)
            if sharp:
                m.plate([(x, y - q * 1.5), (x + q, y - q * .3), (x, y + q * 1.4)], 2, mat, .5, .3, (.7, 0)); m.plate([(x, y - q * 1.5), (x - q, y - q * .3), (x, y + q * 1.4)], 2, mat, .5, .3, (-.6, -.3))
            else: m.ball(x, y, 2, q, q * .85, mat); m.ball(x + q * .9, y + q * .5, 1.6, q * .6, q * .5, mat)
    return model(px, b, 0x101018)

def tiles():
    """{tile name: 256 colours (None = the sky shows)}"""
    T = {}
    T['DIRT'] = soil(EARTH, 2, 2); dirt = soil(EARTH, 2, 1)
    def grass(x, y):
        e = 4 + 2.4 * tn(x, 1, 9, 8, 1) + (1.6 if hsh(x, 0, 9) > .6 else 0)
        if y < e: return grad([(0, 0x1c6420), (.35, 0x3ca030), (.7, 0x84d440), (1, 0xe4ff90)], clamp(1.0 - y / e * .8 + (hsh(x, y // 2, 4) - .5) * .5))
        return mul(dirt[y * 16 + x], .55 if y < e + 1.2 else 1)
    T['GRAS'] = paint(grass)
    T['STON'] = stone(GREY, 3); T['SLAT'] = stone(SLATE, 14, 4)
    T['SLAT'] = [(rgb(0x60e8ff) if i in (52, 171) else c) for i, c in enumerate(T['SLAT'])]
    T['SAND'] = paint(lambda x, y: grad([(0, 0xa87838), (.5, 0xe0b868), (1, 0xfff0b0)], clamp(.5 + .32 * math.sin((y + 1.5 * math.sin(x * math.tau / 16)) * math.tau / 5.334) + (hsh(x, y, 5) - .5) * .45)))
    T['CLAY'] = soil([(0, 0x501810), (.35, 0x943020), (.65, 0xcc5030), (1, 0xf89868)], 6, 2)
    gs = stone(GREY, 8, 4)
    T['COAL'] = nuggets(gs, Mat(0x08080c, 0x24242e, 0x8890a8, .5), 70, 5, 2.3); T['IRON'] = nuggets(gs, Mat(0x7c3c1c, 0xd88850, 0xffdcb0, .4), 83, 5, 1.9)
    T['GOLD'] = nuggets(gs, Mat(0xa06008, 0xffc820, 0xfffcc0, .7), 91, 5, 2.0); T['GEM'] = nuggets(stone(SLATE, 14, 4), Mat(0x0860a0, 0x30d8f8, 0xf0ffff, .5), 101, 4, 2.4, sharp=True)
    def wood(x, y):
        if not 3 <= x <= 12: return None
        u = (x - 7.5) / 5; l = math.sqrt(max(0, 1 - u * u)); g_ = vn(x * .9, y / 4, 7, 0, 4)
        return grad([(0, 0x2c140c), (.4, 0x6c3c20), (.75, 0xa86c3c), (1, 0xe0a868)], clamp(.12 + .55 * l - u * .28 + (g_ - .5) * .6)) if x not in (3, 12) else rgb(0x2c140c)
    T['WOOD'] = paint(wood)
    rnd = random.Random(4); LV = [(rnd.uniform(0, 16), rnd.uniform(0, 16), rnd.random()) for _ in range(17)]
    def leaf(x, y):
        best = None
        for k, (px, py, t) in enumerate(LV):
            dx, dy = (x - px + 8) % 16 - 8, (y - py + 8) % 16 - 8; d = math.hypot(dx, dy)
            if d < 3.3 and (best is None or k > best[0]): best = (k, clamp(.52 + (t - .5) * .35 - (dx + dy) * .12 - (.25 if d > 2.6 else 0)))
        if best is None: return None if hsh(x, y, 3) > .35 else rgb(0x0c3818)
        return grad([(0, 0x0c3818), (.4, 0x2c7c28), (.7, 0x60b838), (1, 0xd0f878)], best[1])
    T['LEAF'] = paint(leaf)
    def brick(x, y):
        row = y // 4; u = (x + (4 if row % 2 else 0)) % 8; v = y % 4; k = ((x + (4 if row % 2 else 0)) // 8) % 2
        if v == 3 or u == 7: return rgb(0x40302c)
        c = mul(mix(rgb(0xa84028), rgb(0xd87048), hsh(k, row, 13)), .86 + .3 * hsh(x, y, 12)); return mul(c, 1.3) if v == 0 or u == 0 else mul(c, .8) if v == 2 or u == 6 else c
    T['BRIK'] = paint(brick)
    T['BEDR'] = stone([(0, 0x04040a), (.35, 0x181824), (.65, 0x343448), (1, 0x686c88)], 25, 4, 1.5)
    ms = stone(GREY, 3)
    def moss(x, y):
        n = tn(x, y, 15, 4, 3) + (.22 * (1 - y / 6) if y < 6 else 0); c = ms[y * 16 + x]
        if n > .56: return grad([(0, 0x1c4c1c), (.5, 0x4c9434), (1, 0xb0e860)], clamp((n - .5) * 3 + (hsh(x, y, 2) - .5) * .5))
        return mul(c, .7) if n > .52 else c
    T['MOSS'] = paint(moss)
    def water(ph):
        def f(x, y):
            q = ph * 4; s = 1.6 + 1.2 * math.sin((x + q) * math.tau / 16)
            if y < s: return grad([(0, 0xf0ffff), (1, 0x80e0ff)], y / 3)
            n = 1 - abs(2 * fbm((x + q) / 4, (y + ph * 4) / 4, 6, 2, 4, 4) - 1)
            return add(grad([(0, 0x3cb0e8), (.4, 0x1c70c0), (1, 0x184c98)], y / 16), (60, 110, 100), clamp((n - .82) * 5))
        return paint(f)
    for k in range(4): T['WATR' if k == 0 else 'WAT%d' % (k + 1)] = water(k)
    T['DWAL'] = [mul(c, .36) for c in soil(EARTH, 17, 1)]; T['SWAL'] = [mix(mul(c, .34), rgb(0x141830), .3) for c in stone(GREY, 18, 5)]
    def torch(dx, dh):
        c0 = T['SWAL']; lit = [add(c0[y * 16 + x], (210, 120, 40), max(0, 1 - math.hypot(x - 7.5, y - 5) / 10) ** 2 * .75) for y in range(16) for x in range(16)]
        def b(m):
            m.limb(8, 9, 1.1, 8, 14.6, .9, 1, Mat(0x4c2810, 0xa86c34, 0xf0c080)); m.limb(6.6, 9, .8, 9.4, 9, .8, 2, Mat(0x303038, 0x787888, 0xd0d0e0))
            for r, c, z in ((2.7, 0xf05010, 3), (1.8, 0xffa820, 5), (.9, 0xfffcc0, 7)): m.limb(8, 6.6, r, 8 + dx, 4.2 - dh - r * .2, r * .4, z, Mat(c, c, c, glow=True))
        return model(lit, b)
    T['TRCH'] = torch(0, 0); T['TRC2'] = torch(-1.2, .8); T['TRC3'] = torch(1.2, .3)
    def ladder(m):
        W_ = Mat(0x4c2810, 0xb07838, 0xf8d090)
        for y in (2.6, 8.0, 13.4): m.limb(3, y, .95, 13, y, .95, 0, W_)
        for x in (3.6, 12.4): m.limb(x, -2, 1.15, x, 18, 1.15, 2, W_)
    T['LADR'] = model([None] * 256, ladder)
    return T

def fit(px16, aga):
    """the painted tiles -> ({name: colour numbers}, the colours from number 16 on)"""
    T = tiles()
    if aga:
        h = {}
        for nm, t in T.items():
            for c in t:
                if c is not None: c = snap24(c); h[c] = h.get(c, 0) + (4 if nm in ('GOLD', 'GEM', 'IRON', 'TRCH', 'LADR', 'GRAS') else 1)
        cols = quant(h, 108, rounds=5); pal = [(16 + k, c) for k, c in enumerate(cols)]; amp = 0
    else: cols = []; pal = [(k, rgb(px16[k])) for k in range(1, 16)]; amp = 26
    # the A500 / 600: sand and water stay as ex_dig_deep draws them, some keep to their own few colours
    few = {} if aga else dict(CLAY=(2, 3, 4, 13), WOOD=(2, 3, 4), LADR=(2, 3, 4), BRIK=(2, 5, 13, 4), GRAS=(2, 3, 4, 8, 9, 10), DIRT=(2, 3, 4), DWAL=(2, 15))
    out = {}
    for nm, t in T.items():
        if not aga and nm in ('SAND', 'WATR', 'WAT2', 'WAT3', 'WAT4'): continue
        use = [q for q in pal if nm not in few or q[0] in few[nm]]; P = [c for _, c in use]
        out[nm] = [0 if c is None else use[index_of(tuple(clamp(v + ((BAYER[(i // 16 & 7) * 8 + (i & 7)] + .5) / 64 - .5) * amp, 0, 255) for v in c), P)][0] for i, c in enumerate(t)]
    return out, [hexc(c) for c in cols]
