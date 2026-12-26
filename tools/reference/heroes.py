# The examples' people: one jointed figure (hd.Model) in several outfits - Gem Hunter's explorer,
# Torchlight's adventurer, Piston Pass's worker. Side on, facing right; the game turns them round.
import math
from hd import Mat, Model

def _dir(a): return math.sin(math.radians(a)), math.cos(math.radians(a))     # 0 = straight down, + = forward

SKIN = Mat(0xa85838, 0xf0b080, 0xffe0c0)
WHITE = Mat(0xc8d0e0, 0xffffff, 0xffffff)
BLACK = Mat(0x101018, 0x18141c, 0x383040)
GOLD = Mat(0x9a5c08, 0xffc428, 0xfff4a0, 0.6)

OUTFITS = {
    'explorer': dict(shirt=Mat(0x8c1c24, 0xe8483c, 0xff9c70), trousers=Mat(0x1c2c60, 0x3a60b0, 0x7ca8e8),
                     boots=Mat(0x4a2410, 0x9a5c2c, 0xd89c58), gloves=Mat(0xb0a890, 0xf8f0d8, 0xffffff),
                     hair=Mat(0x4a2410, 0x94501c, 0xd08840), hat='band', hatmat=Mat(0xa87808, 0xffd038, 0xfff4a0), pack=Mat(0x1c5030, 0x389858, 0x80d890),
                     scarf=Mat(0xa87808, 0xffd038, 0xfff4a0)),
    'adventurer': dict(shirt=Mat(0x1c5428, 0x3ca048, 0x90e080), trousers=Mat(0x4a3420, 0x8c6840, 0xc8a470),
                       boots=Mat(0x2c1810, 0x6a4024, 0xa87848), gloves=SKIN, hair=Mat(0x301808, 0x6a3c18, 0xa06c38), hat='fedora',
                       hatmat=Mat(0x40240c, 0x8c5c2c, 0xd0a060), pack=Mat(0x5c3010, 0xa86830, 0xe0a868), scarf=None),
    'worker': dict(shirt=Mat(0x1c3c70, 0x3c74c0, 0x88c0f8), trousers=Mat(0xa04008, 0xf08820, 0xffcc70),
                   boots=Mat(0x282428, 0x585058, 0x9c949c), gloves=Mat(0x9c7408, 0xf0c838, 0xfff4a8), hair=Mat(0x301808, 0x5c3418, 0x946038),
                   hat='hard', hatmat=Mat(0xa87008, 0xffd020, 0xfff8b0, 0.7), pack=None, scarf=None),
    'miner': dict(shirt=Mat(0x8c1c24, 0xdd4444, 0xf06858), trousers=Mat(0x183070, 0x3060c8, 0x78a8f8), boots=Mat(0x38200c, 0x7c4c20, 0xbc8448),
                  gloves=SKIN, hair=Mat(0x301808, 0x5c3418, 0x946038), hat='lamp', hatmat=Mat(0xa06808, 0xffc820, 0xfff4a0, 0.6), pack=None, scarf=None),
    'diver': dict(shirt=Mat(0xa05008, 0xf8a028, 0xffe088), trousers=Mat(0xa05008, 0xf8a028, 0xffe088), boots=Mat(0x145048, 0x28a890, 0x90f0d0),
                  gloves=Mat(0x145048, 0x28a890, 0x90f0d0), hair=GOLD, hat='helm', hatmat=Mat(0x804c08, 0xe0a030, 0xfff0a0, 0.7),
                  pack=Mat(0x484c58, 0x98a4b4, 0xe8f0f8, 0.4), scarf=None),
}

def figure(outfit, w, h, s, pose):
    """pose: legs ((thigh, knee) near, far), arms ((upper, elbow) near, far), lean, lift (feet off the ground),
    drop (body lower: knees bend by themselves in the pose), blink, look (head tilt), mouth"""
    o = OUTFITS[outfit]
    m = Model(w, h, s, w / 2 - 0.3 * s, h - 1.0)           # (0, 0) = the ground under the middle
    g = pose.get
    TH, SH = 4.5, 4.3
    legs = g('legs', ((9, 6), (-13, 6)))
    # the hips stand on the lower foot
    reach = max(TH * _dir(a)[1] + SH * _dir(a - k)[1] for a, k in legs)
    hipy = -(reach + 1.9) - g('lift', 0.0)
    lean = g('lean', 0.0); lx, ly = _dir(lean)
    hx = g('x', 0.0)
    cx, cy = hx + lx * 5.6, hipy - 5.2 * ly                # the chest
    def leg(a, k, z, dim):
        t, b = (o['trousers'], o['boots'])
        if dim: t, b = t.dim(), b.dim()
        dx, dy = _dir(a); kx, ky = hx + dx * TH, hipy + dy * TH
        ex, ey = _dir(a - k); fx, fy = kx + ex * SH, ky + ey * SH
        m.limb(hx, hipy, 2.4, kx, ky, 2.0, z, t); m.limb(kx, ky, 2.0, fx, fy, 1.7, z, t)
        ft = (a - k) * 0.7                                 # the boot turns with the shin
        px, py = _dir(90 + ft)
        m.limb(kx + ex * SH * 0.62, ky + ey * SH * 0.62, 2.1, fx, fy, 2.0, z + 0.3, b)
        m.limb(fx - px * 0.4, fy + 0.2 - py * 0.4, 1.7, fx + px * 2.5, fy + 0.35 + py * 2.5, 1.45, z + 0.5, b)
    def arm(a, k, z, dim):
        t, b = (o['shirt'], o['gloves'])
        if dim: t, b = t.dim(), b.dim()
        sx, sy = cx - 0.2, cy - 1.9
        dx, dy = _dir(a); ex, ey = sx + dx * 3.5, sy + dy * 3.5
        qx, qy = _dir(a + k); fx, fy = ex + qx * 3.2, ey + qy * 3.2
        m.limb(sx, sy, 1.9, ex, ey, 1.6, z, t); m.limb(ex, ey, 1.6, fx, fy, 1.3, z, t)
        m.ball(fx + qx * 0.7, fy + qy * 0.7, z + 0.6, 1.8, 1.8, b)
    arms = g('arms', ((-8, 24), (10, 24)))
    leg(legs[1][0], legs[1][1], -4, True); arm(arms[1][0], arms[1][1], -5.0, True)
    if o['pack']: m.ball(cx - 4.0, cy + 0.2, -1.0, 2.6, 3.7, o['pack'], rot=-lean)
    m.limb(hx, hipy - 0.6, 3.0, cx, cy, 3.6, 0, o['shirt'])                  # the body
    m.limb(hx - 0.2, hipy - 0.2, 3.05, hx + lx * 1.2, hipy - 1.6, 3.1, 0.25, o['trousers'])
    if outfit in ('worker', 'miner'):                                                   # a bib and a strap
        m.ball(cx + 1.3, cy + 1.2, 1.6, 2.2, 2.6, o['trousers'], rz=2.6)
        m.limb(cx - 0.6, cy - 3.0, 0.7, cx + 1.0, cy, 0.7, 3.2, o['trousers'])
    else: m.limb(hx - 2.6, hipy - 2.0, 0.55, hx + 2.9, hipy - 2.0, 0.55, 2.6, BLACK)   # a belt
    leg(legs[0][0], legs[0][1], 2.0, False)
    # the head: big, a round nose, one eye towards us and the edge of the other
    tilt = g('look', 0.0)
    qx, qy = cx + lx * 5.5 + 0.7, cy - 6.7 + g('nod', 0.0)
    def hp(dx, dy):                                                          # a place on the head, tilted with it
        a = math.radians(tilt); return qx + dx * math.cos(a) - dy * math.sin(a), qy + dx * math.sin(a) + dy * math.cos(a)
    m.ball(qx, qy, 0, 5.9, 5.6, SKIN, rz=5.4)
    hxr, hyr = hp(-1.7, -0.6); m.ball(hxr, hyr, 0.2, 5.1, 5.7, o['hair'], rz=5.0)
    fx, fy = hp(1.9, 0.9); m.ball(fx, fy, 1.6, 4.3, 4.4, SKIN, rz=4.2)
    ex, ey = hp(-1.9, 1.4); m.ball(ex, ey, 5.0, 1.1, 1.5, SKIN, rz=1.0)     # the ear
    nx, ny = hp(6.1, 1.6); m.ball(nx, ny, 3.0, 1.5, 1.3, SKIN)
    for dx, z in ((4.7, 4.4), (1.8, 5.6)):                                   # the eyes
        ax, ay = hp(dx, 0.2)
        if g('blink'): m.limb(ax - 0.9, ay + 0.6, 0.4, ax + 0.8, ay + 0.6, 0.4, z + 1.5, BLACK)
        else:
            m.ball(ax, ay, z, 1.35, 2.0, WHITE, rz=1.0)
            m.ball(ax + 0.45, ay + 0.2, z + 0.8, 0.85, 1.4, BLACK, rz=0.8)
    if g('mouth') == 'ooh':
        ax, ay = hp(3.5, 3.8); m.ball(ax, ay, 5.0, 1.0, 1.1, Mat(0x501018, 0x701820, 0x902830), rz=1)
    if o['scarf']:
        m.limb(cx - 1.8, cy - 3.0, 1.3, cx + 2.6, cy - 2.9, 1.3, 3.0, o['scarf'])
        fl = g('flap', 0.0)                                                  # its end flies behind
        m.limb(cx - 2.0, cy - 3.0, 1.1, cx - 5.6, cy - 2.6 + fl, 0.9, 2.4, o['scarf'])
        m.limb(cx - 5.6, cy - 2.6 + fl, 0.9, cx - 7.6, cy - 1.6 - fl * 0.6, 0.7, 2.4, o['scarf'])
    H = o['hatmat']
    if o['hat'] == 'band':                                                   # tousled hair and a yellow headband, its ends flying
        for dx, dy, r in ((-4.6, -3.6, 2.2), (-1.8, -5.2, 2.4), (1.4, -5.3, 2.2), (3.9, -4.0, 1.7)):
            ax, ay = hp(dx, dy); m.ball(ax, ay, 1.6, r, r, o['hair'])
        ax, ay = hp(-5.2, -2.0); bx, by = hp(5.2, -2.7); m.limb(ax, ay, 1.0, bx, by, 1.0, 5.0, H)
        fl = g('flap', 0.0)
        for k in (0, 1): m.limb(ax, ay, 0.9, ax - 3.6, ay + 1.2 + fl - 2.0 * k, 0.6, 3.0, H)
    elif o['hat'] == 'fedora':
        ax, ay = hp(-6.6, -2.6); bx, by = hp(7.2, -2.9); m.limb(ax, ay, 1.0, bx, by, 1.0, 5.0, H)
        ax, ay = hp(-0.4, -4.6); m.ball(ax, ay, 1.4, 4.7, 3.3, H, rz=4.6, rot=tilt)
        ax, ay = hp(-4.0, -3.7); bx, by = hp(3.4, -3.9); m.limb(ax, ay, 0.8, bx, by, 0.8, 5.4, Mat(0x300c0c, 0x702020, 0xa84038))
    elif o['hat'] == 'hard':
        ax, ay = hp(-0.2, -2.9); m.ball(ax, ay, 0.9, 6.0, 4.7, H, rz=5.6, rot=tilt)
        ax, ay = hp(-4.6, -1.7); bx, by = hp(7.2, -1.9); m.limb(ax, ay, 0.9, bx, by, 0.9, 5.4, H)
        ax, ay = hp(-1.0, -7.2); bx, by = hp(1.0, -7.2); m.limb(ax, ay + 0.6, 0.9, bx, by + 0.6, 0.9, 5.2, H)
    elif o['hat'] == 'helm':                                                 # a brass diving helmet with a round window
        m.ball(qx, qy, 1.0, 7.0, 6.9, H, rz=6.6)
        ax, ay = hp(2.6, 0.4); m.ball(ax, ay, 5.6, 4.0, 4.2, Mat(0x7c4408, 0xc88020, 0xffe080, 0.3), rz=1.8)
        m.ball(ax, ay, 6.3, 3.0, 3.2, Mat(0x103c60, 0x3c94c8, 0xb8f0ff, 0.9), rz=1.6)
        for k in (0, 1): bx, by = hp(1.7 + k * 2.2, 0.5); m.ball(bx, by, 7.6, 0.6, 1.1, BLACK, rz=0.6)
        ax, ay = hp(-1.0, -6.6); m.ball(ax, ay, 2.0, 1.9, 1.3, H)
    elif o['hat'] == 'lamp':                                                 # a miner's helmet, its lamp lit
        ax, ay = hp(-0.2, -2.7); m.ball(ax, ay, 0.9, 6.0, 4.6, H, rz=5.6, rot=tilt)
        ax, ay = hp(-5.4, -1.8); bx, by = hp(6.2, -2.0); m.limb(ax, ay, 0.9, bx, by, 0.9, 5.4, H)
        ax, ay = hp(4.6, -4.4); m.ball(ax, ay, 5.0, 1.9, 1.9, Mat(0xc0a040, 0xfff8c0, 0xffffff, glow=True))
    arm(arms[0][0], arms[0][1], g('armz', 4.4), False)
    tool = g('tool')
    if tool:                                                                 # held in the near hand; angle as an arm's
        kind, ang = tool
        a, k = arms[0]
        dx, dy = _dir(a); qx2, qy2 = _dir(a + k)
        px, py = cx - 0.2 + dx * 3.5 + qx2 * 3.9, cy - 1.9 + dy * 3.5 + qy2 * 3.9
        tx, ty = _dir(ang)
        if kind == 'pick':
            m.limb(px - tx * 2, py - ty * 2, 0.75, px + tx * 7, py + ty * 7, 0.75, 6.4, Mat(0x5c3010, 0xa86830, 0xe0a868))
            ex, ey = px + tx * 7, py + ty * 7; sx, sy = -ty, tx
            for q in (-1, 1): m.limb(ex, ey, 1.2, ex + sx * 4.4 * q - tx * 1.4, ey + sy * 4.4 * q - ty * 1.4, 0.6, 7.0, Mat(0x586070, 0xb8c4d0, 0xffffff, 0.5))
        else:
            m.limb(px + ty * 1.8, py - tx * 1.8, 0.8, px - ty * 1.8, py + tx * 1.8, 0.8, 6.8, GOLD)
            m.limb(px, py, 1.1, px + tx * 9.5, py + ty * 9.5, 0.6, 6.4, Mat(0x7888a0, 0xd8e4f0, 0xffffff, 0.5))
    return m.render()

def run_pose(t):
    """t 0..1 round the run: the leg that swings forward is bent, both feet leave the ground twice"""
    P = []
    for ph in (t, t + 0.5):
        a = ph * 2 * math.pi
        P.append((6 + 40 * math.sin(a), 12 + 72 * max(0.0, math.cos(a + 0.35)) ** 1.2))
    A = [(-44 * math.sin((t + d) * 2 * math.pi) - 4, 72) for d in (0, 0.5)]
    air = abs(math.sin(t * 2 * math.pi))
    return dict(legs=P, arms=A, lean=14, lift=1.3 * air ** 2, flap=math.sin(t * 4 * math.pi) * 1.3)

def poses(n_run=6):
    """{animation: poses}: idle, run, jump, fall"""
    idle = [dict(nod=k, blink=b, arms=((-8 - 3 * k, 24), (10 + 3 * k, 24)), flap=f) for k, b, f in ((0, 0, 0), (0.5, 0, 0.5), (0, 0, 0), (0.5, 1, -0.5))]
    jump = [dict(legs=((62, 88), (-14, 24)), arms=((-52, 40), (150, 10)), lean=10, lift=1.0, flap=1.8, look=-6),
            dict(legs=((78, 100), (-30, 46)), arms=((-66, 40), (160, 6)), lean=8, lift=2.4, flap=2.2, look=-8)]
    fall = [dict(legs=((38, 38), (-26, 30)), arms=((-104, -24), (118, 26)), lean=-3, lift=1.0, flap=-2.2, mouth='ooh', look=6),
            dict(legs=((30, 26), (-34, 34)), arms=((-122, -24), (134, 24)), lean=-3, lift=1.0, flap=-1.4, mouth='ooh', look=6)]
    return dict(idle=idle, run=[run_pose(k / n_run) for k in range(n_run)], jump=jump, fall=fall)

def frames(outfit, big, n_run=6):
    """{animation: pictures}: big = 32 x 32 (A1200), else 16 x 24"""
    w, h, s = (32, 32, 1.0) if big else (16, 24, 0.76)
    return {k: [figure(outfit, w, h, s, q) for q in v] for k, v in poses(n_run).items()}

# the diver swims: tilted forward, flippers kicking
def diver_frames(big):
    w, h, s = (32, 32, 0.95) if big else (16, 24, 0.72)
    out = []
    for k in range(6):
        a = k / 6 * 2 * math.pi
        out.append(figure('diver', w, h, s, dict(legs=((-14 + 26 * math.sin(a), 16 + 14 * math.cos(a)), (-14 - 26 * math.sin(a), 16 - 14 * math.cos(a))),
                                                 arms=((34 + 22 * math.sin(a), 40), (60 - 22 * math.sin(a), 30)), lean=20, lift=0.5 + 0.6 * math.sin(2 * a), x=-1.5)))
    fl = [figure('diver', w, h, s, dict(legs=((8 + q * 4, 14), (-14 - q * 4, 14)), arms=((24 + 14 * q, 34), (52 - 10 * q, 30)), lift=0.4 + q)) for q in (0, 1, 2)]
    return out, fl

# Dig Deep's miner, 16 x 24: every pose of the pickaxe and the sword
def miner_frames():
    f = lambda **k: figure('miner', 16, 24, 0.72, dict(k, x=k.get('x', -1.6)))
    P = poses(8)
    out = {k: [figure('miner', 16, 24, 0.74, q) for q in v] for k, v in P.items()}
    st = ((16, 12), (-18, 14))
    out['fwd'] = [f(legs=st, arms=((120, 20), (90, 20)), tool=('pick', 170), lean=-6, look=-4), f(legs=((30, 34), (-26, 20)), arms=((58, 40), (50, 40)), tool=('pick', 84), lean=12, look=6, x=-4.4),
                  f(legs=((26, 26), (-22, 18)), arms=((50, 40), (44, 40)), tool=('pick', 58), lean=9, look=6, x=-4.0)]
    out['down'] = [f(legs=st, arms=((120, 20), (90, 20)), tool=('pick', 170), lean=-6, look=-4), f(legs=((34, 46), (-30, 26)), arms=((38, 4), (30, 10)), tool=('pick', 22), lean=24, look=16),
                   f(legs=((28, 34), (-24, 20)), arms=((44, 10), (34, 10)), tool=('pick', 34), lean=18, look=12)]
    out['up'] = [f(legs=((34, 50), (-30, 34)), arms=((96, 30), (80, 30)), tool=('pick', 150), lean=0, look=-8), f(legs=((8, 4), (-10, 4)), arms=((150, 14), (140, 10)), tool=('pick', 176), lean=-4, look=-16, y=0),
                 f(legs=((14, 12), (-14, 12)), arms=((138, 14), (126, 10)), tool=('pick', 168), look=-12)]
    out['sword'] = [f(legs=st, arms=((140, 10), (20, 30)), tool=('sword', 196), lean=-6), f(legs=((34, 30), (-28, 16)), arms=((62, 40), (-20, 30)), tool=('sword', 90), lean=10, x=-4.6),
                    f(legs=((30, 30), (-26, 16)), arms=((44, 6), (-30, 30)), tool=('sword', 34), lean=16, x=-3.6)]
    return out
