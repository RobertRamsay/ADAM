# Puts the modelled cast (heroes / cast / ships) and the painted A1200 backdrops (scenes) into an
# example project: which colours each picture gets, and the sprite slots and animations of the actors.
#
# A group of pictures shares its colours. Its kind says how it is drawn:
#   'hw16'  a 16-colour hardware sprite (16 x 24, two sprites joined): all of them share 15 colours
#   'hw3'   an ordinary hardware sprite: 3 colours of its own, which are also among the shared 15
#   'bob'   drawn by the blitter in the backdrop's colours, up to 15 of them; the A1200's palette has
#           room for new ones, the A500 / 600's 16 colours are used as they are
from hd import quant, hist_of, index_of, snap12, snap24, rgb, hexc, to_sprite, clamp


def scene(p, make, base=16, room=64, captions=(), keep=None, strip=12, under=False):
    """the A1200's painted backdrop in colours base .. base + room - 1 of project p. make() -> scenes.*'s
    answer; captions = (text, x, y, colour); keep(v) = the old picture's colours that stay on top;
    under = the old picture shows where the painted one is empty"""
    import gen_examples as g, scenes
    out, regions = make()
    px, cols, where = scenes.index_scene(out, regions, base, room)
    old = p['pixels']
    for i in range(len(px)):
        if i < strip * 320: px[i] = old[i]
        elif keep and keep(old[i]): px[i] = old[i]
        elif under and not px[i]: px[i] = old[i]
    for s, x, y, c in captions: g.text(px, s, x + 1, y + 1, 2); g.text(px, s, x, y, c)
    p['pixels'] = px
    for i in range(16, 128):
        if not (keep and keep(i)): p['pal'][i] = 0
    for k, c in enumerate(cols): p['pal'][base + k] = c
    p['_used'] = base + len(cols)
    return where


class Cast:
    def __init__(self, p):
        self.p = p; self.aga = p['machine'] == "A1200"
        self.pics = []; self.kind = {}; self.at = {}; self.cols3 = {}; self.pairs = {}

    def group(self, name, kind, cols=None, pairs=1):
        """cols: an 'hw3' group's own three colours, instead of the best three; pairs = how many sprite
        pairs its actors take (each pair has places of its own among the shared 15 colours)"""
        self.kind[name] = kind; self.pairs[name] = pairs
        if cols: self.cols3[name] = [rgb(c) for c in cols]
        return self

    def add(self, grp, w, h, pics):
        """pics = {name: picture}, all w x h"""
        for nm, q in pics.items():
            assert len(q) == w * h, nm
            self.pics.append((nm, grp, w, h, q))
        return self

    def seq(self, grp, w, h, name, pics):
        """an animation's pictures, called name 1, name 2 ... -> the names"""
        nm = ["%s %d" % (name, k + 1) for k in range(len(pics))]
        self.add(grp, w, h, dict(zip(nm, pics))); return nm

    def finish(self, slots=None, bank=64, room=None, pairs=()):
        """colours, then the sprites: a new bank, or slots = {name: slot} in the one there is. pairs = the
        colours of sprite pairs whose pictures are not in this cast"""
        p = self.p; snap = snap24 if self.aga else snap12; ncol = 1 << p['depth']
        H = {}
        for nm, grp, w, h, q in self.pics: hist_of([q], H.setdefault(grp, {}))
        pal = {}
        for grp in H:
            if self.kind[grp] == 'hw3': pal[grp] = [snap(c) for c in self.cols3.get(grp) or quant(H[grp], 3, snap=snap)]
        both = {}
        for grp in H:
            if self.kind[grp] == 'hw16':
                tot = sum(H[grp].values())                   # each character counts the same
                for c, k in H[grp].items(): both[c] = both.get(c, 0) + k * 1000 // tot + 1
        if both:
            fixed = []; places = 3 * (sum(self.pairs[grp] for grp in pal) + len(pairs))
            for tri in list(pal.values()) + [[snap(rgb(c)) for c in t] for t in pairs]:
                for c in tri:
                    if c not in fixed: fixed.append(c)
            shared = fixed + quant(both, 15 - places, fixed=fixed, snap=snap)
            for grp in H:
                if self.kind[grp] == 'hw16': pal[grp] = shared
        bobs = [grp for grp in H if self.kind[grp] == 'bob']
        if bobs:
            import gen_examples as g
            cyc = g.cycling(p) | set(p.get('_avoid', ()))    # colours that move, or that a dark palette blacks out
            taken = {rgb(p['pal'][i]) for i in p.get('_avoid', ())}
            used = p.get('_used', ncol)
            if self.aga and used < ncol:                     # the palette's empty places, for the cast
                pool = {}
                for grp in bobs:
                    tot = sum(H[grp].values())
                    for c, k in H[grp].items(): pool[c] = pool.get(c, 0) + k * 1000 // tot + 1      # each group counts the same
                have = [rgb(p['pal'][i]) for i in range(1, used) if i not in cyc]
                top = min([ncol] + [i for i in cyc if i >= used])
                for c in quant(pool, top - used if room is None else min(room, top - used), fixed=have): p['pal'][used] = hexc(c); used += 1
                p['_used'] = used
            have = []
            for i in range(1, used):
                c = rgb(p['pal'][i])
                if i not in cyc and c not in have and c not in taken: have.append(c)
            for grp in bobs:
                cnt = {}
                for c, k in H[grp].items(): j = index_of(c, have); cnt[j] = cnt.get(j, 0) + k
                # the 15 that matter most: drop, one at a time, the one whose pixels lose least
                keep = sorted(cnt)
                from hd import _dist
                while len(keep) > 15:
                    j = min(keep, key=lambda a: cnt[a] * min(_dist(have[a], have[b]) for b in keep if b != a))
                    n = min((b for b in keep if b != j), key=lambda b: _dist(have[j], have[b])); cnt[n] += cnt[j]; keep.remove(j)
                pal[grp] = [have[j] for j in keep]
        for grp in pal: pal[grp] = sorted(pal[grp], key=lambda c: (c[0] * 3 + c[1] * 6 + c[2], c)) if self.kind[grp] != 'hw3' else pal[grp]
        spr = [to_sprite(nm, w, h, q, pal[grp]) for nm, grp, w, h, q in self.pics]
        for s, (nm, grp, w, h, q) in zip(spr, self.pics):
            if self.kind[grp] != 'hw3': s['cols'] += [0] * (15 - len(s['cols']))
        if slots:
            for s in spr: p['sprites'][slots[s['name']]] = s
            self.at = dict(slots)
        else:
            assert len(spr) <= bank, "%s: %d sprites" % (p['name'], len(spr))
            self.at = {s['name']: k for k, s in enumerate(spr)}
            p['sprites'] = spr + [dict(name="Sprite %d" % (k + 1), px=[0] * 384, cols=[0xffdd33, 0xdd3322, 0xffffff]) for k in range(len(spr), 32)]
        p.pop('_used', None)
        return self

    def __getitem__(self, name): return self.at[name]

    def wear(self, i, anims, box=None, stand=True, flip=False, dirs=False, squat=None, move=True, n=4, bob=None):
        """actor i (a number, or several) plays anims = {animation: (names, rate, mode)}; it keeps its feet
        (stand) or its middle where a 16 x 24 picture had them; box = (width, height) its collision box
        should have (None: all of the first picture), its bottom is the picture's; squat = a hopper's crouching picture"""
        p = self.p
        if not isinstance(i, int):
            for k in i: self.wear(k, anims, box, stand, flip, dirs, squat, move, n, bob)
            return self
        a = p['actors'][i]; first = anims[0][0][0]; s = p['sprites'][self.at[first]]
        a['sprite'] = self.at[first]; w, h = s.get('w', 16), s.get('h', 24)
        grp = [q[1] for q in self.pics if q[0] == first][0]
        a['bob'] = self.kind[grp] == 'bob' if bob is None else bob
        if move:
            a['x'] -= (w - 16) // 2; a['y'] -= (h - 24) if stand else (h - 24) // 2
            a['x'] = max(0, min(320 - w, a['x'])); a['y'] = max(0, min(256 - h, a['y']))
        a['anims'] = [dict(frames=[], rate=8, mode=0) for _ in range(max([21] + [k + 1 for k in anims]))]
        for k, (names, rate, mode) in anims.items(): a['anims'][k] = dict(frames=[self.at[q] for q in names], rate=rate, mode=mode)
        a['anim_flip'] = flip; a['anim_dirs'] = dirs
        a['anim_sprite'] = self.at[squat] if squat else -1
        a.pop('box_side', None); a.pop('box_top', None)
        if box:                                              # (box_side / box_top trim the drawn part of the picture)
            xs = [k % w for k, v in enumerate(s['px']) if v]; ys = [k // w for k, v in enumerate(s['px']) if v]
            a['box_side'] = max(0, min(24, (max(xs) - min(xs) + 1 - box[0]) // 2)); a['box_top'] = max(0, min(24, max(ys) - min(ys) + 1 - box[1]))
        return self
