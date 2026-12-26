# The examples' shaded cast and painted A1200 pictures.
#
# Model: a figure built from balls, limbs and plates in true colour, lit from the upper left and
# rendered bigger than needed, then averaged down - so a character is posed by its joints (a real
# run cycle) and the same figure can be made at two sizes: 16 x 24 for the A500 / 600 (a 16-colour
# hardware sprite) and up to 64 x 64 for the A1200 (a BOB in up to 15 of the backdrop's colours).
#
# quant / fit_cast: many pictures cut down to one small set of colours.
# Everything here is plain Python and gives the same result every time.
import math

SS = 3                                  # samples a pixel, across and down
LIGHT = (-0.52, -0.62, 0.59)            # towards the light: upper left, a little towards us


def rgb(c): return ((c >> 16) & 255, (c >> 8) & 255, c & 255)
def hexc(t): return (int(t[0]) << 16) | (int(t[1]) << 8) | int(t[2])
def mix(a, b, t): return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t)
def clamp(v, lo=0.0, hi=1.0): return lo if v < lo else hi if v > hi else v


class Mat:
    """a surface: its colours from shadow to light, how shiny it is (0..1), glow = not shaded at all"""
    def __init__(self, dark, mid, light, shine=0.0, glow=False):
        self.d, self.m, self.l = rgb(dark), rgb(mid), rgb(light)
        self.shine = shine; self.glow = glow
    def at(self, nx, ny, nz):
        if self.glow: return self.m
        k = nx * LIGHT[0] + ny * LIGHT[1] + nz * LIGHT[2]
        t = clamp(k * 0.62 + 0.38)
        c = mix(self.d, self.m, t * 2) if t < 0.5 else mix(self.m, self.l, t * 2 - 1)
        if self.shine:
            r = 2 * k * nz - LIGHT[2]                      # the light's mirror image, towards us
            if r > 0: c = mix(c, (255, 255, 255), clamp(self.shine * r ** 14))
        return c
    def dim(self, k=0.68):
        """the same surface further away (the far arm and leg)"""
        o = Mat(0, 0, 0, self.shine * 0.5, self.glow)
        o.d, o.m, o.l = [tuple(v * k for v in c) for c in (self.d, self.m, self.l)]
        return o


class Model:
    """w x h pixels; everything is placed in design units, s pixels each, (ox, oy) = the pixel of (0, 0)"""
    def __init__(self, w, h, s=1.0, ox=0.0, oy=0.0):
        self.w, self.h, self.s, self.ox, self.oy = w, h, s, ox, oy
        self.W, self.H = w * SS, h * SS
        self.z = [None] * (self.W * self.H)
        self.c = [None] * (self.W * self.H)

    def _span(self, x0, y0, x1, y1):
        k = self.s * SS
        ax = max(0, int((x0 * self.s + self.ox) * SS) - 1); bx = min(self.W, int((x1 * self.s + self.ox) * SS) + 2)
        ay = max(0, int((y0 * self.s + self.oy) * SS) - 1); by = min(self.H, int((y1 * self.s + self.oy) * SS) + 2)
        for j in range(ay, by):
            v = ((j + 0.5) / SS - self.oy) / self.s
            for i in range(ax, bx):
                yield j * self.W + i, ((i + 0.5) / SS - self.ox) / self.s, v

    def _put(self, i, z, c):
        if self.z[i] is None or z > self.z[i]:
            self.z[i] = z; self.c[i] = c

    def ball(self, cx, cy, cz, rx, ry, mat, rz=None, rot=0.0):
        """an ellipsoid; rot turns it (degrees)"""
        if rz is None: rz = min(rx, ry)
        a = math.radians(rot); ca, sa = math.cos(a), math.sin(a); R = max(rx, ry)
        for i, u, v in self._span(cx - R, cy - R, cx + R, cy + R):
            dx, dy = u - cx, v - cy
            p, q = (dx * ca + dy * sa) / rx, (dy * ca - dx * sa) / ry
            r2 = p * p + q * q
            if r2 > 1: continue
            w = math.sqrt(1 - r2)
            nx, ny, nz = p / rx, q / ry, w / rz
            n = math.sqrt(nx * nx + ny * ny + nz * nz) or 1
            nx, ny, nz = nx / n, ny / n, nz / n
            self._put(i, cz + rz * w, mat.at(nx * ca - ny * sa, nx * sa + ny * ca, nz))
        return self

    def globe(self, cx, cy, cz, r, fn):
        """a ball whose surface is fn(nx, ny, nz) -> Mat (or (Mat, bump x, bump y)), for turning patterns"""
        for i, u, v in self._span(cx - r, cy - r, cx + r, cy + r):
            p, q = (u - cx) / r, (v - cy) / r
            r2 = p * p + q * q
            if r2 > 1: continue
            w = math.sqrt(1 - r2); f = fn(p, q, w)
            if isinstance(f, tuple):
                f, bx, by = f; n = math.sqrt((p + bx) ** 2 + (q + by) ** 2 + w * w)
                self._put(i, cz + r * w, f.at((p + bx) / n, (q + by) / n, w / n))
            else: self._put(i, cz + r * w, f.at(p, q, w))
        return self

    def limb(self, x0, y0, r0, x1, y1, r1, z, mat, z1=None):
        """a rounded limb from (x0, y0) thick r0 to (x1, y1) thick r1"""
        if z1 is None: z1 = z
        R = max(r0, r1); dx, dy = x1 - x0, y1 - y0; l2 = dx * dx + dy * dy or 1e-6
        for i, u, v in self._span(min(x0, x1) - R, min(y0, y1) - R, max(x0, x1) + R, max(y0, y1) + R):
            t = clamp(((u - x0) * dx + (v - y0) * dy) / l2)
            r = r0 + (r1 - r0) * t
            ex, ey = u - x0 - dx * t, v - y0 - dy * t
            d2 = ex * ex + ey * ey
            if d2 > r * r: continue
            w = math.sqrt(r * r - d2)
            self._put(i, z + (z1 - z) * t + w, mat.at(ex / r, ey / r, w / r))
        return self

    def plate(self, pts, z, mat, bevel=1.2, tilt=0.8, lean=(0.0, 0.0)):
        """a flat plate with bevelled edges; lean tips its face towards (x, y)"""
        n = len(pts)
        area = sum(pts[k][0] * pts[(k + 1) % n][1] - pts[(k + 1) % n][0] * pts[k][1] for k in range(n))
        E = []
        for k in range(n):
            (ax, ay), (bx, by) = pts[k], pts[(k + 1) % n]
            ln = math.hypot(bx - ax, by - ay) or 1e-6
            sgn = 1 if area > 0 else -1
            E.append((ax, ay, bx, by, (by - ay) / ln * sgn, -(bx - ax) / ln * sgn, ln))
        xs = [q[0] for q in pts]; ys = [q[1] for q in pts]
        for i, u, v in self._span(min(xs), min(ys), max(xs), max(ys)):
            inside = False; best = 1e9; en = (0, 0)
            for ax, ay, bx, by, ex, ey, ln in E:
                if (ay > v) != (by > v) and u < (bx - ax) * (v - ay) / (by - ay) + ax: inside = not inside
                t = clamp(((u - ax) * (bx - ax) + (v - ay) * (by - ay)) / (ln * ln))
                d = math.hypot(u - ax - (bx - ax) * t, v - ay - (by - ay) * t)
                if d < best: best = d; en = (ex, ey)
            if not inside: continue
            nx, ny = lean; zz = z
            if best < bevel:
                k = 1 - best / bevel
                nx += en[0] * tilt * k; ny += en[1] * tilt * k; zz -= k * bevel * 0.6
            q = math.sqrt(nx * nx + ny * ny + 1)
            self._put(i, zz, mat.at(nx / q, ny / q, 1 / q))
        return self

    def render(self, outline=0x140c1c, ink=0.80, crease=True):
        """-> [(r, g, b) or None] for the w x h pixels: averaged down, creases where one part stands in
        front of another, and a dark line round the outside (outline None: no line)"""
        W, H = self.W, self.H
        if crease:
            src = list(self.c)
            for j in range(H):
                for i in range(W):
                    k = j * W + i
                    if self.z[k] is None: continue
                    far = 0.0
                    for di, dj, wt in ((-SS, 0, 1.0), (0, -SS, 1.0), (SS, 0, 0.6), (0, SS, 0.6)):
                        a, b = i + di, j + dj
                        if 0 <= a < W and 0 <= b < H:
                            zz = self.z[b * W + a]
                            if zz is not None: far = max(far, (zz - self.z[k]) / self.s * wt if self.s else 0)
                    if far > 1.2: self.c[k] = tuple(v * (1 - 0.5 * clamp((far - 1.2) / 2.0)) for v in src[k])
        out = [None] * (self.w * self.h)
        for y in range(self.h):
            for x in range(self.w):
                r = g = b = n = 0
                for j in range(SS):
                    for i in range(SS):
                        c = self.c[(y * SS + j) * W + x * SS + i]
                        if c: r += c[0]; g += c[1]; b += c[2]; n += 1
                if n * 2 > SS * SS: out[y * self.w + x] = (r / n, g / n, b / n)
        if outline is not None:
            ol = rgb(outline); src = list(out)
            for y in range(self.h):
                for x in range(self.w):
                    if src[y * self.w + x] is not None: continue
                    near = []
                    for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                        a, b = x + dx, y + dy
                        if 0 <= a < self.w and 0 <= b < self.h and src[b * self.w + a] is not None: near.append(src[b * self.w + a])
                    if near:
                        m = tuple(sum(c[k] for c in near) / len(near) for k in range(3))
                        out[y * self.w + x] = mix(tuple(v * 0.4 for v in m), ol, ink)
        return out


# ------------------------------------------------------------------ colours
def _dist(a, b):
    # how different two colours look (weighted for the eye)
    return 3 * (a[0] - b[0]) ** 2 + 5 * (a[1] - b[1]) ** 2 + 2 * (a[2] - b[2]) ** 2

def snap12(c): return tuple(int(clamp(round(v / 17), 0, 15)) * 17 for v in c)
def snap24(c): return tuple(int(clamp(round(v), 0, 255)) for v in c)

def quant(cols, n, fixed=(), snap=snap24, rounds=12):
    """the n best colours for cols = {colour: how often}; fixed ones are there already and are not
    counted -> [(r, g, b)] of up to n new colours"""
    fixed = [tuple(c) for c in fixed]
    if n <= 0 or not cols: return []
    hist = {}
    for c, k in cols.items():
        c = tuple(int(v) >> 2 << 2 for v in c)             # near-equal colours counted together
        hist[c] = hist.get(c, 0) + k
    pts = sorted(hist.items())
    # the seeds: each time the colour that is worst off (often used and far from every one picked)
    best = [min([_dist(c, f) for f in fixed] or [1e12]) for c, _ in pts]
    seeds = []
    while len(seeds) < n:
        i = max(range(len(pts)), key=lambda q: (best[q] * pts[q][1] ** 0.5, pts[q][0]))
        if best[i] <= 0: break
        seeds.append(pts[i][0])
        best = [min(b, _dist(c, pts[i][0])) for b, (c, _) in zip(best, pts)]
    for _ in range(rounds):                                # then each moves to the middle of what it stands for
        allc = fixed + seeds; acc = [[0, 0, 0, 0] for _ in allc]
        for c, k in pts:
            j = min(range(len(allc)), key=lambda q: _dist(c, allc[q])); a = acc[j]
            w = k ** 0.75
            a[0] += c[0] * w; a[1] += c[1] * w; a[2] += c[2] * w; a[3] += w
        new = [tuple(a[q] / a[3] for q in range(3)) if a[3] else s for a, s in zip(acc[len(fixed):], seeds)]
        if new == seeds: break
        seeds = new
    out = []
    for c in seeds:
        c = snap(c)
        if c not in out and c not in fixed: out.append(c)
    return out

def hist_of(pics, into=None):
    h = {} if into is None else into
    for p in pics:
        for c in p:
            if c is not None:
                c = snap24(c); h[c] = h.get(c, 0) + 1
    return h

def index_of(c, pal):
    return min(range(len(pal)), key=lambda q: (_dist(c, pal[q]), q))

def to_sprite(name, w, h, pic, pal):
    """picture -> an ADAM sprite; pal = up to 15 colours (3 or fewer: an ordinary one)"""
    memo = {}; px = []
    for c in pic:
        if c is None: px.append(0); continue
        c = snap24(c)
        if c not in memo: memo[c] = index_of(c, pal) + 1
        px.append(memo[c])
    n = 3 if len(pal) <= 3 else 15
    return dict(name=name, w=w, h=h, px=px, cols=[hexc(c) for c in pal] + [0] * (n - len(pal)))
