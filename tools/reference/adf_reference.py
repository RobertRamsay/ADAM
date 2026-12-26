# ADAM reference ADF builder.
# A Python copy of scripts/scr_adf (adam_data_block + build_adf). Keep the two in step:
# any change to the data layout must be made in engine.s, scr_adf.gml AND here.
# Run directly to build a small self-test disk: python adf_reference.py [aga]
import struct, math, random, sys
import os
HERE=os.path.dirname(os.path.abspath(__file__))
REPO=os.path.abspath(os.path.join(HERE,'..','..'))
ENGINE_DIR=os.path.join(REPO,'datafiles','engine')
KEYS_DEFAULT=[0x4c,0x11,0x4d,0x21,0x4f,0x20,0x4e,0x22,0x40,0x60,0x32,0x44]   # up (cursor, W), down (cursor, S), left (cursor, A), right (cursor, D), fire (space, left shift), second button (X, Return)
ENGINE=open(os.path.join(ENGINE_DIR,'engine.bin'),'rb').read()
BOOT=open(os.path.join(ENGINE_DIR,'boot.bin'),'rb').read()

# the place in list cols of the colour nearest to rgb, the first on a tie (scr_gfx rgb_nearest_in)
def nearest_in(cols,rgb):
    d=lambda c: sum(w*(((c>>s)&255)-((rgb>>s)&255))**2 for s,w in ((16,3),(8,4),(0,2)))
    return min(range(len(cols)),key=lambda i:d(cols[i]))

# build(proj, aga) -> the data block (bytes) that goes right after engine.bin; the twin of
# scr_adf.gml adam_data_block / adam_data_block_raw. proj is the flat 'builder' dict that
# gen_examples.to_builder makes (actors already expanded into disk actors), not an .adam file.
# Also sets proj['_need'] (bytes used from the data start, cleared memory included) and
# proj['_disk2'] (the disk 2 image, or None).
# Blocks in the order they are written (offsets go in the header, H_* in engine.s):
#   header 124 bytes (written last), palette, backdrop planes, sprite / BOB images and the
#   animation tables (AN_*), actors (A_*), rules (R_*), sprite pair colours, messages, sounds
#   + sfx table, copper sky, painted ground, game block (G_*), tile world (T_*, TP_*, TL_*,
#   TA_*), custom HUD (UI_*), music (M_*) and disk 2 songs / maps, work and display planes,
#   BOB second display + background, scroll block (SC_*, MP_*, SP_*), named palettes (PS_*),
#   items (IT_* / RC_*), logic (LG_*: health, time limits), title / end screens (SS_*), disk 2 block (D2_*),
#   message boxes (DB_* / DR_*, only with a DO 45 / 46). Cleared
#   memory (BSS) follows the data.
def build(proj, aga):
    depth=proj['depth']; ncol=1<<depth
    actors=proj['actors']; rules=proj['rules'][:128]
    blob=bytearray()
    # pads the block with zeros to a multiple of n bytes (scr_adf buf_align)
    def align(n):
        while len(blob)%n: blob.append(0)
    blob+= b'\0'*124                         # header (HDR_SIZE)
    sc=proj.get('scroll')                     # scrolling backdrop: dict(dir 1 up / 2 right / 3 down / 4 left, speed 1..16)
    if sc and (proj.get('tiles') or not sc.get('dir')): sc=None
    # palette (H_PAL 32): one long $00RRGGBB per colour (scr_adf '// palette')
    align(8)
    off_pal=len(blob)
    for i in range(ncol):
        blob+=struct.pack('>L',proj['pal'][i] if i<len(proj['pal']) else 0)
    # backdrop bitplanes (H_PLANES 36, the pristine copy): depth planes of 256 lines x 40 bytes
    align(8)
    off_planes=len(blob)
    px=proj['pixels']
    for p in range(depth):
        for y in range(256):
            for xb in range(40):
                v=0
                for b in range(8):
                    if (px[y*320+xb*8+b]>>p)&1: v|=128>>b
                blob.append(v)
    align(8)
    # sprite blocks
    spr_offs=[]; spr2_offs=[]
    # sprite dicts: px is w x h (default 16 x 24); pixel (x, y), 0 outside
    def sw(s): return s.get('w',16)
    def sh(s): return s.get('h',24)
    # colour number 0..3 (0..15 in a 16-colour sprite) of sprite s at (x, y), 0 outside it
    def pix(s,x,y):
        if x<0 or y<0 or x>=sw(s) or y>=sh(s): return 0
        return s['px'][y*sw(s)+x]
    # a hardware sprite block (scr_adf adf_sprite_block): 2 control words, 24 lines of 2 plane words, 2 end words
    def sblock(s,cmap,att):
        # hardware sprite: the top-left 16 x 24 pixels, pen v in colour cmap[v-1]; a 16-colour
        # one (att) is two blocks: colour bits 0-1 for the even sprite, bits 2-3 for the odd one
        o=shalf(s,cmap,0)
        if att: shalf(s,cmap,2)
        return o
    def shalf(s,cmap,sft):
        align(8); o=len(blob)
        blob.extend(b'\0\0\0\0')
        for y in range(24):
            w0=w1=0
            for x in range(16):
                v=pix(s,x,y)
                if v: v=cmap[v-1]>>sft
                if v&1: w0|=0x8000>>x
                if v&2: w1|=0x8000>>x
            blob.extend(struct.pack('>HH',w0,w1))
        blob.extend(b'\0\0\0\0'); return o
    # (scr_adf adf_bob_image)
    def bimg(s,cmap,bw,bh):
        # BOB image (engine.s A_BSIZE): a BI_* header, bw/16 x bh mask words, then depth
        # planes the same size; sprite pixel 1-3 becomes backdrop colour cmap[0-2]
        align(8); o=len(blob)
        # header (version 14): the rows and word columns with pixels, the rightmost pixel
        # from the left of the first of those words, the planes empty / solid under the mask
        pts=[(x,y,pix(s,x,y)) for y in range(bh) for x in range(bw) if pix(s,x,y)]
        if pts:
            x0=min(p[0] for p in pts); x1=max(p[0] for p in pts)
            y0=min(p[1] for p in pts); y1=max(p[1] for p in pts)
            wx=x0//16; zero=full=0
            for p in range(depth):
                bits=[(cmap[v-1]>>p)&1 for x,y,v in pts]
                if not any(bits): zero|=1<<p
                if all(bits): full|=1<<p
            blob.extend(struct.pack('>8H',y0,y1-y0+1,wx,x1//16-wx+1,x1-wx*16,zero,full,0))
        else: blob.extend(struct.pack('>8H',0,0,0,0,0,(1<<depth)-1,0,0))
        for y in range(bh):
            for wx in range(0,bw,16):
                m=0
                for x in range(16):
                    if pix(s,wx+x,y): m|=0x8000>>x
                blob.extend(struct.pack('>H',m))
        for p in range(depth):
            for y in range(bh):
                for wx in range(0,bw,16):
                    w=0
                    for x in range(16):
                        v=pix(s,wx+x,y)
                        if v and (cmap[v-1]>>p)&1: w|=0x8000>>x
                    blob.extend(struct.pack('>H',w))
        return o
    # actor dict: bob=1 draws it with the blitter, bobmap = backdrop colours for pixels 1-3;
    # a BOB is its sprite's size, a hardware sprite 16 x 24
    def asize(a):
        s=proj['sprites'][a['sprite']]
        if a.get('bob'): return sw(s),sh(s)
        return 16,24
    # sprite s turned round left to right (scr_adf spr_flipped)
    def flipped(s):
        w,h=sw(s),sh(s)
        return dict(s,px=[s['px'][y*w+(w-1-x)] for y in range(h) for x in range(w)])
    # the colour number each pen of sprite s is drawn as, for actor a (scr_adf adf_pen_map).
    # proj['pal16'] = the 15 colours the 16-colour hardware sprites share; a['att'] = one of them;
    # a['near'] = the nearest backdrop colour of a $RRGGBB (a 16-colour BOB)
    def pen_map(s,a):
        own=proj['sprites'][a['sprite']]['cols']; c=s['cols']
        three=len(own)==3 and len(c)==3
        if a.get('bob') and (three or list(c)==list(own)): return a['bobmap']
        if three and not a.get('att'): return [1,2,3]
        if a.get('att'): return [nearest_in(proj['pal16'],v)+1 for v in c]
        if a.get('bob') and len(own)>3: return [a['near'](v) for v in c]
        if a.get('bob'): return [a['bobmap'][nearest_in(own,v)] for v in c]
        return [nearest_in(own,v)+1 for v in c]
    plans=[]
    for a in actors:
        bw,bh=asize(a)
        if a.get('bob'): mk=lambda s,a=a,bw=bw,bh=bh: bimg(s,pen_map(s,a),bw,bh)
        else: mk=lambda s,a=a: sblock(s,pen_map(s,a),a.get('att'))
        spr_offs.append(mk(proj['sprites'][a['sprite']]))
        # a hopper's crouch frame (two-frame animation of version 4)
        if a['role']==7 and a.get('anim',-1)>=0: spr2_offs.append(mk(proj['sprites'][a['anim']]))
        else: spr2_offs.append(0)
        plan=anim_plan(a)
        if plan:
            made={(a['sprite'],False):spr_offs[-1]}
            # the offset of sprite si's image (fl = turned round); each is written only once per actor
            def img(si,fl,mk=mk):
                if (si,fl) not in made:
                    sp=proj['sprites'][si]
                    made[(si,fl)]=mk(flipped(sp) if fl else sp)
                return made[(si,fl)]
            ents=[]
            dirs=dirs_on(a)
            for ei,(frames,rate,mode,fl) in enumerate(plan):
                right=[img(f,fl) for f in frames]
                hd=hd_used(a) and ei>=len(plan)-2      # Hit / Die face the way it faces too
                left=[img(f,not fl) for f in frames] if a.get('flip') and not dirs and (ei<4 or ei==12 or hd) else right
                ents.append((len(frames),rate,mode,right,left))
            plans.append(ents)
        else: plans.append(None)
    align(8)
    # animation tables (engine.s AN_*): 4 (12 with 8 directions, 21 with Fire, + 2 with Hit / Die)
    # x { n, rate, mode, 0, 16 right offsets, 16 left offsets }
    anim_offs=[]
    for ents in plans:
        if not ents: anim_offs.append(0); continue
        align(8); anim_offs.append(len(blob))
        for n,rate,mode,right,left in ents:
            blob.extend(struct.pack('>HHHH',n,rate,mode,0))
            for side in (right,left):
                for k in range(16): blob.extend(struct.pack('>L',side[k] if k<n else side[0]))
    align(8)
    # actor records (H_ACTORS 40, engine.s A_*, 74 bytes each; scr_adf '// actor records')
    off_act=len(blob)
    lvpos=[]; lvown=False                  # each actor's x, y on levels 1..10 (LG_POS), some differ from A_X / A_Y
    lvspd=[]                               # each actor's own speed on levels 1..10, 0 = A_SPD (LG_SPD, version 26)
    for i,a in enumerate(actors):
        s=proj['sprites'][a['sprite']]
        bw,bh=asize(a)
        xs=[x for y in range(bh) for x in range(bw) if pix(s,x,y)]
        ys=[y for y in range(bh) for x in range(bw) if pix(s,x,y)]
        bx0,bx1=(min(xs),max(xs)) if xs else (0,bw-1)
        by0,by1=(min(ys),max(ys)) if ys else (0,bh-1)
        tsd=min(max(0,min(24,a.get('box_side',0))),max(0,(bx1-bx0-1)//2))   # collision box (scr_adf): sides,
        ttp=min(max(0,min(24,a.get('box_top',0))),max(0,by1-by0-1))          # top, at least 2 pixels left
        bx0+=tsd; bx1-=tsd; by0+=ttp
        bsize=(bh<<6)|(bw//16+1) if a.get('bob') else 0
        ww,wh=320,256
        tiles=proj.get('tiles')
        if tiles and not tiles.get('fixed'):
            ts=tiles.get('size',16)
            ww,wh=tiles['w']*ts,tiles['h']*ts
        smap=(proj.get('scroll') or {}).get('map')
        if smap and not proj.get('tiles'): ww=smap.get('cols',20)*16      # a shoot 'em up map: its play area
        up=a.get('aim',0) if a['role']==9 else int(a['up'])   # A_UP of a shot (role 9) = its aim
        bhy=min(bh,32) if a.get('column') and not proj.get('tiles') else bh   # a column's picture may be taller than the screen
        ax,ay=max(0,min(a['x'],ww-bw)),max(0,min(a['y'],wh-bhy))
        # version 24: where it starts on each level (a['lvl_xy'] = 10 (x, y), gen_examples disk_project;
        # none = level 1's everywhere), kept in the world as A_X / A_Y are - the LG_POS table
        for lx,ly in (a.get('lvl_xy') or [(a['x'],a['y'])]*10)[:10]:
            lvpos+=[max(0,min(lx,ww-bw)),max(0,min(ly,wh-bhy))]
            if (lvpos[-2],lvpos[-1])!=(ax,ay): lvown=True
        # version 26: its own speed on each level (a['lvl_spd'] = 10 numbers, 0 = A_SPD; none = A_SPD everywhere)
        lvspd+=[max(0,min(8,v)) for v in (list(a.get('lvl_spd') or [])+[0]*10)[:10]]
        blob+=struct.pack('>HHHHHHHHHHHL',ax,ay,a['role'],a['speed'],int(a['visible']),int(a['left']),up,bx0,by0,bx1,by1,spr_offs[i])
        aflags=0                                       # A_AMODE bit 0: 8 directions, bit 1: Fire, bit 2: Hit / Die
        nmain=len(plans[i])-(2 if hd_used(a) else 0) if plans[i] else 0
        if plans[i] and dirs_on(a) and nmain>=12: aflags|=1
        if plans[i] and nmain>12: aflags|=2
        if plans[i] and hd_used(a): aflags|=4
        blob+=struct.pack('>HLHHHHHHHH',a.get('chan',i)|(8 if a.get('att') else 0),spr2_offs[i],(1 if a.get('carry') else 0)|(2 if a.get('stand_on') or a.get('solid') else 0)|(4 if a.get('diagonal') and a.get('role') in (2,3) else 0)|(8 if a.get('column') and not proj.get('tiles') else 0)|(16 if a.get('ease') and a.get('role') in (1,2,3) and not a.get('diagonal') else 0)|(32 if a.get('solid') and a.get('role') not in (0,6,9) else 0)|(64 if a.get('jump_btn') and a.get('role')==6 else 0)|(min(255,a.get('patrol',0))<<8),aflags,a.get('from',1),a.get('fast',0),
                          1 if a.get('bob') else 0,ww-bw,wh-bhy,bsize)
        blob+=struct.pack('>L',anim_offs[i])
        # shoot 'em up (version 9): A_PAT, A_ENTER (byte: comes back, byte: edge 0 top 1 right
        # 2 bottom 3 left), A_HP (hits to destroy), A_RANK (an option's place behind the player)
        rank=0
        if a['role']==11: rank=min(6,1+sum(1 for b in actors[:i] if b['role']==11))
        blob+=struct.pack('>HHHH',max(0,min(5,a.get('pattern',0))),(256 if a.get('comeback') else 0)|(a.get('enter',0)&3),
                          max(1,min(99,a.get('hits',1))),rank)
        # version 10: A_TYPE (the first of its copies), A_FIRE (-1 none), A_FRATE, A_FPAT
        fire=a.get('fire',-1)
        if not (0<=fire<len(actors)): fire=-1
        blob+=struct.pack('>HhHH',a.get('type',i),fire,max(10,min(500,a.get('frate',60))),max(0,min(4,a.get('fpat',0))))
        blob+=struct.pack('>H',29+6*max(1,min(15,a.get('jump_strength',5))))
        # version 22: A_LAST (the last level it is on, A_FROM..10), A_OFF (0; the engine sets it)
        # version 25: or 0x8000 | the levels it is on (bit 0 = level 1) when they skip a level (a['lvlmask'])
        lm=a.get('lvlmask',0)&0x3ff
        blob+=struct.pack('>HH',0x8000|lm if lm else max(a.get('from',1),min(10,a.get('last',10))),0)
    align(8)
    # rules (H_RULES 44, engine.s R_*): 16 bytes each, R_NAND = how many 8-byte lines follow it
    # (AND DO lines, then IF lines); scr_adf '// rules', adf_do_line / adf_if_lines
    off_rules=len(blob)
    dlg=[]                                 # DO 45 / 46 lines: (where their target word is, the line)
    # variables (version 29, scr_vars): only when a rule on the disk uses one
    nvar=min(8,len(proj.get('vars',[])))
    uses_vars=nvar>0 and any(rule_uses_vars(r) for r in rules)
    num=lambda v: max(0,min(9999,int(v)))
    # a DO line's target and value words
    def do_words(d,val):
        if 47<=d['act']<=49: return d['vr'],num(d['value'])
        if d['act']==51: return max(1,min(50,d.get('to',5))),max(0,min(8,d['target']))<<8|max(0,min(8,d['value']))   # shake: time, X | Y
        if d['act']==50:                    # a random number: variable << 28 | from << 14 | to, one long
            a,b=sorted((num(d['value']),num(d.get('to',0))))
            w=d['vr']<<28|a<<14|b
            return w>>16,w&0xffff
        return d['target'],val
    for r in rules:
        more=r.get('more',[])[:4]          # AND DO lines: R_NAND, then 8 bytes each (engine.s AND_SIZE)
        ifs=r.get('ifs',[])[:3]            # IF lines (version 13) after them: IF_LINE + cond, n, item, 0
        sv=lambda d: max(0,min(len(proj['sfx'])-1,d['value'])) if d['act']==2 else d['value']   # sound: below the count
        if r['act'] in (45,46): dlg.append((len(blob)+10,r))
        wa,wb,wn=r['a'],r['b'],r['n']
        if r['when']==25: wa,wb,wn=r['wvr'],r['wcond'],num(r['n'])      # variable, VC_*, n
        blob+=struct.pack('>HHHHHHHH',r['when'],wa,wb,wn,r['act'],*do_words(r,sv(r)),len(more)+len(ifs))
        for m in more:
            if m['act'] in (45,46): dlg.append((len(blob)+2,m))
            blob+=struct.pack('>HHHH',m['act'],*do_words(m,sv(m)),0)
        for f in ifs:
            if f.get('kind',0)==1:         # version 18: a position line - IF_LINE + IF_POS + cond, margin, a | b << 8
                blob+=struct.pack('>HHHH',0x8040|f['cond'],f.get('n',0),f['a']|(f['b']<<8),0)
            elif f.get('kind',0)==2:       # version 19: a counter line - IF_LINE + IF_CNT + cond (0 is / 1 at least / 2 below), n
                blob+=struct.pack('>HHHH',0x8020|f['cond'],f.get('n',0),0,0)
            elif f.get('kind',0)==3:       # version 29: a variable line - IF_LINE + IF_VAR + VC_*, n, the variable
                blob+=struct.pack('>HHHH',0x8010|f['cond'],num(f.get('n',0)),f['vr'],0)
            else:
                blob+=struct.pack('>HHHH',0x8000|f['cond'],f.get('n',1),f['item'],0)
    align(8)
    # sprite pair colours (H_SPRCOL 60): 4 pairs x 3 longs $00RRGGBB, from the first actor on each pair
    off_sprcol=len(blob)
    for pair in range(4):
        cols=[0,0,0]
        for k,a in enumerate(actors):
            if not a.get('bob') and a.get('chan',k)//2==pair:      # (a BOB is on no pair)
                cols=proj['sprites'][a['sprite']]['cols']; break
        if proj.get('pal16'): cols=proj['pal16'][pair*4:pair*4+3]
        for c in cols[:3]: blob+=struct.pack('>L',c)
    if proj.get('pal16'):                   # version 31 (H_FLAGS bit 4): the colours between the pairs' too
        for k in (3,7,11): blob+=struct.pack('>L',proj['pal16'][k])
    # a message (H_OVER 52 / H_WIN 56): upper case, up to 40 letters, 0 terminated (scr_adf buf_text)
    def text(s):
        o=len(blob); blob.extend(s.upper().encode('ascii','replace')[:40]+b'\0'); return o
    off_over=text(proj['over']); off_win=text(proj['win'])
    align(8)
    # sounds: a table entry for every sound (up to 64), but only the sounds a rule
    # or a dug tile plays take chip RAM (scr_adf sfx_used_on_disk); the rest are length 0
    nsnd=max(1,min(64,len(proj['sfx'])))
    used=[False]*nsnd
    for r in rules:
        for d in [r]+r.get('more',[])[:4]:
            if d['act']==2: used[max(0,min(nsnd-1,d['value']))]=True
    if proj.get('tiles'):
        for td in proj['tiles']['tiles']:
            if td.get('sound',-1)>=0: used[max(0,min(nsnd-1,td['sound']))]=True
    sfx_entries=[]
    for k,s in enumerate(proj['sfx'][:nsnd]):
        if not used[k]: sfx_entries.append((0,0)); continue
        align(8)
        o=len(blob); data=render_sfx(s)
        if len(data)%2: data+=b'\0'
        blob+=data; sfx_entries.append((o,len(data)//2))
    align(8)
    # sfx table (H_SFX 48): offset, length in words, period (0 here: the engine uses SFX_PERIOD; scr_adf writes the period)
    off_sfx=len(blob)
    for o,l in sfx_entries: blob+=struct.pack('>LHH',o,l,0)
    align(8)
    # copper sky (H_GRAD 68; scr_adf '// copper sky'): 256 lines
    off_grad=0
    if proj.get('grad'):
        off_grad=len(blob)
        # $RRGGBB per line: $0RGB high nibbles, then on AGA the low nibbles (the engine writes them with LOCT)
        for c in proj['grad']: blob+=struct.pack('>H',((c>>12)&0xf00)|((c>>8)&0xf0)|((c>>4)&0xf))
        if aga:
            for c in proj['grad']: blob+=struct.pack('>H',((c>>8)&0xf00)|((c>>4)&0xf0)|(c&0xf))
    align(8)
    # painted ground (H_GROUND 72): per column the first ground-coloured line from the top (scr_adf ground_table)
    off_ground=0
    if proj.get('ground'):
        off_ground=len(blob)
        for c in proj['ground']: blob+=struct.pack('>H',c)
    align(8)
    # game block (H_GAME 28, engine.s G_*; scr_adf '// game block'): levels, terrain on, 4 terrain
    # colours, goal, title on, then label 8 / title 40 / title 40 / level text 16 bytes, then
    # 320 hill heights per level
    off_game=0
    g=proj.get('game')
    if g:
        off_game=len(blob)
        # text in exactly n bytes, 0 padded (scr_adf buf_fixed_text)
        def fixed(t,n):
            b=t.upper().encode('ascii','replace')[:n-1]; return b+b'\0'*(n-len(b))
        blob.extend(struct.pack('>HHHHHHHH',len(g['levels']),1 if g['terrain'] else 0,*g['cols'],g['goal'],1 if g['title'] else 0))
        blob.extend(fixed(g['label'],8)+fixed(g['title1'],40)+fixed(g['title2'],40)+fixed(g['levtxt'],16))
        for lv in g['levels']:
            for h in lv: blob.extend(struct.pack('>H',h))
    align(8)
    # header H_TILES 92; twin: scr_adf '// tile world', adf_map_cells, adf_level_maps_used, tile_anims_on_disk
    # tile world (engine.s T_*): proj['tiles'] = dict(w, h, dig, size (8/16/32/64), tiles=[dict(name,
    # px (size x size colour indexes), solid, dig, hard, points, goal, sound (-1 none), becomes)],
    # map=[w*h tile numbers]). More than 256 tile types: map cells are words.
    off_tiles=0; tile_fix=None
    d2maps=[]                                  # levels' own maps for disk 2: (table slot, bytes), placed after the songs
    d2mapbuf=0
    t=proj.get('tiles')
    if t:
        align(8)
        off_tiles=len(blob)
        nt=len(t['tiles'])
        S=t.get('size',16); sh={8:3,16:4,32:5,64:6}[S]
        ncol=320//S+2; nrow=256//S+2; tline=ncol*S//8; ring=nrow*S*tline
        wcell=nt>256
        flags=(1 if t.get('dig') else 0)|(2 if wcell else 0)|(8 if t.get('fixed') else 0)
        blob.extend(struct.pack('>HHHH',t['w'],t['h'],nt,flags))
        tile_fix=len(blob)
        blob.extend(b'\0'*20)                  # T_IMG T_MAP T_WMAP T_BUF T_BUFPL, filled in below
        tools=t.get('tools',[])[:6] if t.get('dig') else []
        blob.extend(struct.pack('>HHHHHHL',S,sh,tline,ncol,nrow,len(tools),ring))
        blob.extend(b'\0'*4)                   # T_ANIM, filled in below
        for td in t['tiles']:
            fl=(1 if td.get('solid') else 0)|(2 if td.get('dig') else 0)|(4 if td.get('goal') else 0)|(8 if td.get('ladder') else 0)|(16 if td.get('touch',0)==1 else 0)|(64 if td.get('touch',0)==2 else 0)|(128 if td.get('bounce') else 0)
            snd=td.get('sound',-1); snd=0xff if snd<0 else max(0,min(nsnd-1,snd))
            bec=td.get('becomes',0)
            if bec>=nt: bec=0
            blob.extend(struct.pack('>BBHHH',fl,snd,max(1,td.get('hard',10)),td.get('points',0),bec))
        for td in t['tiles']:
            nm=td['name'].upper().encode('ascii','replace')[:4]
            blob.extend(nm+b'\0'*(4-len(nm)))
        # the space bar menu's tools (engine.s TL_*): 0 dig, 1 build with the tile carried, 2 put a tile
        for tl in tools:
            tt=tl.get('tile',0)
            if tt<0 or tt>=nt: tt=0
            nm=tl['name'].upper().encode('ascii','replace')[:8]
            act=max(0,min(3,tl.get('act',0)))
            if act==3: tt=max(4,min(64,tl.get('reach',20))); act|=0x100 if tl.get('auto') else 0
            blob.extend(struct.pack('>HH',act,tt)+nm+b'\0'*(8-len(nm)))
        align(8)
        off_img=len(blob)
        for td in t['tiles']:
            for p in range(depth):
                for y in range(S):
                    w=0
                    for x in range(S):
                        if (td['px'][y*S+x]>>p)&1: w|=1<<(S-1-x)
                    blob.extend(w.to_bytes(S//8,'big'))
        align(8)
        off_map=len(blob)
        if wcell: blob.extend(b''.join(struct.pack('>H',v) for v in t['map']))
        else: blob.extend(bytes(t['map']))
        # levels with maps of their own (t['level_maps'][l] = level l+1's map, None = level 1's):
        # T_FLAGS bit 2, T_MAP -> 10 longs (0 = level 1's)
        lms=t.get('level_maps') or []
        nlev=len(proj['game']['levels']) if proj.get('game') else 1
        own=[l for l in range(1,min(10,nlev)) if l<len(lms) and lms[l]]
        if own:
            while len(blob)%8: blob.append(0)
            offs=[0]*10; offs[0]=off_map
            pend=[]
            for l in own:
                cells=b''.join(struct.pack('>H',v) for v in lms[l]) if wcell else bytes(lms[l])
                if proj.get('d2maps'):             # version 17: on disk 2 (proj['d2maps'], Build page switch)
                    pend.append((l,cells)); continue
                offs[l]=len(blob)
                blob.extend(cells)
                while len(blob)%8: blob.append(0)
            off_map=len(blob)
            blob.extend(struct.pack('>10L',*offs))
            d2maps=[(off_map+l*4,c) for l,c in pend]
            if pend: d2mapbuf=(len(pend[0][1])+5631)//5632*5632
            struct.pack_into('>H',blob,tile_fix-2,struct.unpack_from('>H',blob,tile_fix-2)[0]|4)
        align(8)
        struct.pack_into('>LL',blob,tile_fix,off_img,off_map)
        # animated tiles (version 15, engine.s TA_* / TR_*): a tile's 'anim' = [2..8 tile numbers
        # whose pictures it shows in turn], 'anim_rate' frames each, 'anim_mode' 0 loop / 1 ping-pong
        anims=tile_anims(t['tiles'])
        if anims:
            off_anim=len(blob)
            blob.extend(struct.pack('>HH',len(anims),0))
            blob.extend(b''.join(struct.pack('>H',i) for i in range(nt)))
            for ti,fr,rate,mode in anims:
                blob.extend(struct.pack('>HHBB',ti,rate,mode,len(fr)))
                blob.extend(b''.join(struct.pack('>H',f) for f in fr+[0]*(8-len(fr))))
                blob.extend(b'\0'*6)               # TR_CNT TR_STEP TR_DIR: the engine's
            align(8)
            struct.pack_into('>L',blob,tile_fix+36,off_anim)
    # header H_UI 96; twin: scr_adf '// custom HUD', ui_font_bytes / ui_panel_pixels in scr_ws_ui
    # custom HUD (engine.s UI_*, ADAM Pro): proj['ui'] = dict(bottom, rows, font (512 bytes or None),
    # panel (320 x rows*8 colour indexes or None), fields = [ui_ref field dicts])
    off_ui=0
    u=proj.get('ui')
    # version 30 (hud30): a Variable or Boss bar field, a bar, or a boss (scr_ws_ui boss_*)
    bosses=[(i,a) for i,a in enumerate(actors) if a.get('boss') and a['role'] not in (0,6,9,11,12)]
    hud30=bool(bosses); std=0
    if not u and bosses:                        # the standard HUD: the bar in a row next to it
        import ui_ref
        near=lambda rgb: ui_ref.pal_nearest(proj['pal'],rgb,1<<depth)
        low=not proj.get('tiles') and not proj.get('scroll') and proj['hud_row']>=16
        u=dict(rows=2,fields=[dict(type=12,col=1,row=-1 if low else 1,colour=max(1,min((1<<depth)-1,proj['hud_col'])),
                                   number_colour=near(0xe03030),bar_back=near(0x303030),bar_w=16)]); std=4
    if u:
        import ui_ref
        hud30=hud30 or any(f['type']>=11 or ui_ref.is_bar(f) for f in u['fields'])
        namew=max([len(boss_name(a)) for i,a in bosses] or [4])+1
        align(8)
        off_ui=len(blob)
        blob.extend(struct.pack('>HHHH',std|1|(2 if u.get('bottom') else 0),u['rows'],len(u['fields']),0))
        ufix=len(blob)
        blob.extend(b'\0'*8)
        ffix=len(blob)
        for f in u['fields']: blob.extend(ui_ref.field_bytes(f, 1 << depth, nvar, namew))
        align(8)
        for k,f in enumerate(u['fields']):         # icons (version 28): F_ICON -> their cells
            ib=ui_ref.icon_bytes(f, depth)
            if ib:
                struct.pack_into('>L',blob,ffix+k*40+34,len(blob))
                blob.extend(ib); align(2)
        for k,f in enumerate(u['fields']):         # bars (version 30): F_BAR -> from the UI block
            bb=ui_ref.bar_bytes(f, depth, proj.get('health',0))
            if bb:
                struct.pack_into('>H',blob,ffix+k*40+32,len(blob)-off_ui)
                blob.extend(bb)
        align(8)
        off_font=0
        if u.get('font'):
            off_font=len(blob); blob.extend(bytes(u['font'])); align(8)
        off_panel=0
        if u.get('panel'):
            off_panel=len(blob)
            pp=u['panel']; h=u['rows']*8
            for pl in range(depth):
                for y in range(h):
                    for bx in range(40):
                        v=0
                        for k in range(8):
                            if (min(pp[y*320+bx*8+k],(1<<depth)-1)>>pl)&1: v|=0x80>>k
                        blob.append(v)
            align(8)
        struct.pack_into('>LL',blob,ufix,off_font,off_panel)
    # header H_MUSIC 80; twin: scr_adf adf_music_table, disk2_song_flags, disk2_id_add
    # music table (engine.s M_*): proj['songs'] = list of MOD files as bytes (up to 4),
    # proj['level_song'] = song index per level (10 entries, -1 = none)
    off_music=0
    songs=list(proj.get('songs',[]))[:4]
    d2set=set(proj.get('d2songs',()))            # disk 2 (version 12): these songs go on a second disk
    disk2=None; d2pos=5632; d2max=0; d2id=0x41444d32
    if songs:
        align(8)
        off_music=len(blob)
        ls=list(proj.get('level_song',[]))
        lvb=bytearray()
        for lv in range(10):
            v=ls[lv] if lv<len(ls) else -1
            lvb.append(v if 0<=v<len(songs) else 0xff)
        blob.extend(struct.pack('>HH',len(songs),0)+bytes(lvb)+struct.pack('>H',0))
        tab=len(blob)
        blob.extend(b'\0'*(8*len(songs)))
        for i,m in enumerate(songs):
            if len(m)<1084: continue          # not a MOD: the engine keeps quiet
            if i in d2set and d2pos+len(m)<=901120:
                if disk2 is None: disk2=bytearray(901120)
                disk2[d2pos:d2pos+len(m)]=m
                d2id=disk2_id_add(d2id,m)
                struct.pack_into('>LL',blob,tab+i*8,0x80000000|d2pos,len(m))
                d2max=max(d2max,len(m)); d2pos+=(len(m)+5631)//5632*5632
                continue
            align(8)
            struct.pack_into('>LL',blob,tab+i*8,len(blob),len(m))
            blob.extend(m)
        align(8)
    nd2maps=0
    for slot,m in d2maps:                      # the levels' own maps after the songs, each from a track start
        if d2pos+len(m)>901120: continue       # disk 2 full: level 1's map
        if disk2 is None: disk2=bytearray(901120)
        disk2[d2pos:d2pos+len(m)]=m
        d2id=disk2_id_add(d2id,m)
        struct.pack_into('>L',blob,slot,0x80000000|d2pos)
        d2pos+=(len(m)+5631)//5632*5632; nd2maps+=1
    if not nd2maps: d2mapbuf=0
    # work planes (H_WORK 76: backdrop + hills, the score is restored from it) and display
    # planes (H_DISP 64): depth x 10240 bytes each, zeros here (the engine fills them)
    off_work=len(blob)
    blob+=b'\0'*(depth*10240)
    align(8)
    off_disp=len(blob)
    blob+=b'\0'*(depth*10240)
    off_disp2=off_back=0
    anybob=any(a.get('bob') for a in actors)
    if anybob and not sc:                       # BOBs: second display + background, 8 spare bytes each
        blob+=b'\0'*8                           # (a scrolling game keeps its BOBs in the scroll buffers)
        off_disp2=len(blob); blob+=b'\0'*(depth*10240+8)
        off_back=len(blob); blob+=b'\0'*(depth*10240+8)
    # header H_SCROLL 100; twin: scr_adf '// scrolling backdrop', scroll_on_disk, adf_spawner_records
    # scrolling backdrop (engine.s SC_*): its block, then the buffers in cleared memory after the data
    off_scroll=0
    if sc:
        align(8)
        off_scroll=len(blob)
        nbuf=3 if anybob else 1
        blob.extend(struct.pack('>HHLHHL',sc['dir'],max(1,min(16,sc.get('speed',4))),0,nbuf,0,0))
        align(8)
        m=sc.get('map')
        if m and sc['dir']==1:
            # the shoot 'em up map (engine.s MP_*): tile pictures (depth planes x 16 lines x 2
            # bytes), cols x rows cells (words with more than 256 tiles), the spawners (SP_*)
            # in the order they go off; cols = the play area's width in tiles (12..20, even)
            off_map=len(blob)
            sps=m['spawners']
            mword=len(m['tiles'])>256
            blob.extend(struct.pack('>HHLLHHLHH',m['rows'],len(m['tiles']),0,0,len(sps),1 if mword else 0,0,m.get('cols',20),0))
            align(8)
            off_mimg=len(blob)
            for tp in m['tiles']:
                for pl in range(depth):
                    for y in range(16):
                        w=0
                        for x in range(16):
                            if (tp[y*16+x]>>pl)&1: w|=0x8000>>x
                        blob.extend(struct.pack('>H',w))
            align(8)
            off_cells=len(blob)
            if mword: blob.extend(b''.join(struct.pack('>H',max(0,min(len(m['tiles'])-1,c))) for c in m['cells']))
            else: blob.extend(bytes(max(0,min(len(m['tiles'])-1,c)) for c in m['cells']))
            align(8)
            off_sp=len(blob)
            for e in sps:
                blob.extend(struct.pack('>hhhHHHBBh',e['trig'],e['x'],e['y'],e['act'],e['n'],e['gap'],e['pat'],e['edge'],e['dx']))
            align(8)
            struct.pack_into('>LL',blob,off_map+4,off_mimg,off_cells)
            struct.pack_into('>L',blob,off_map+16,off_sp)
            struct.pack_into('>L',blob,off_scroll+12,off_map)
    # header H_PALS 104, engine.s PS_*; twin: scr_adf '// named palettes'
    # named palettes (version 11): proj['palettes'] = [dict(name, cols=[$RRGGBB or -1 per colour])],
    # proj['level_pal'] = the palette each level starts with (0 = the main one)
    off_pals=0
    pals=list(proj.get('palettes',[]))[:8]
    if pals:
        align(8)
        off_pals=len(blob)
        lp=list(proj.get('level_pal',[]))
        blob.extend(struct.pack('>H',len(pals))+bytes(max(0,min(len(pals),lp[i] if i<len(lp) else 0)) for i in range(10)))
        fix=len(blob)
        blob.extend(b'\0'*4*len(pals))
        for k,pl in enumerate(pals):
            ents=[(i,c) for i,c in enumerate(pl['cols'][:ncol]) if c>=0]
            struct.pack_into('>L',blob,fix+4*k,len(blob))
            blob.extend(struct.pack('>H',len(ents)))
            for i,c in ents: blob.extend(struct.pack('>HHL',i,0,c))
        align(8)
    # header H_ITEMS 112; twin: scr_adf '// items'
    # items (version 13, engine.s IT_* / RC_*): proj['items'] = [dict(name, actor (disk actor, -1 none),
    # use 0 used up / 1 kept / 2 a few uses, uses, max, start, keep (next level), lose (with a life))],
    # proj['recipes'] = [dict(a, b, out, keep_a, keep_b, n)]
    off_items=0
    items=list(proj.get('items',[]))[:16]
    if items:
        align(8)
        off_items=len(blob)
        rcps=list(proj.get('recipes',[]))[:16]
        blob.extend(struct.pack('>HH',len(items),len(rcps)))
        for it in items:
            nm=it['name'].upper().encode('ascii','replace')[:8]
            fl=(1 if it.get('keep',True) else 0)|(2 if it.get('lose') else 0)
            blob.extend(struct.pack('>hBBHHH',it.get('actor',-1),it.get('use',0),fl,it.get('uses',3),it.get('max',9),it.get('start',0))+nm+b'\0'*(10-len(nm)))
        for rc in rcps:
            fl=(1 if rc.get('keep_a') else 0)|(2 if rc.get('keep_b') else 0)
            blob.extend(struct.pack('>HHHBB',rc['a'],rc['b'],rc['out'],fl,rc.get('n',1)))
        align(8)
    # logic block (H_LOGIC 116, version 18, engine.s LG_*; scr_adf '// logic'): proj['health'] (0 = none),
    # proj['level_time'] = 10 seconds (0 = no limit) - only when the game has one or the other
    # version 21: always written, + LG_KEYS = proj['keys'], 10 raw key codes (up, down, left, right,
    # fire - two keys each, $ff none); default arrows + WASD, space + left shift
    # version 23: + LG_GOAL, 10 words = things to collect on each level: the game's goal (0 = no goal
    # counter), or proj['level_goal'][i] (0 = the game's) on a level after the first
    # version 24: + LG_POS (long) and the level places table after it (only when some actor has one)
    # version 26: + LG_SPD (long) after LG_POS, the level speeds table after the places (only when used)
    off_logic=0
    lt=(list(proj.get('level_time',[]))+[0]*10)[:10]
    g0=proj['game']['goal'] if proj.get('game') else 0
    lgs=(list(proj.get('level_goal',[]))+[0]*10)[:10]
    lg=[g0]*10
    if g0:
        for i in range(1,10):
            if lgs[i]>0: lg[i]=max(1,min(99,lgs[i]))
    keys=(list(proj.get('keys',KEYS_DEFAULT))+[255]*10)[:10]
    align(8)
    off_logic=len(blob)
    blob.extend(struct.pack('>H',max(0,min(99,proj.get('health',0))))+struct.pack('>10H',*[max(0,min(999,v)) for v in lt])+bytes([k if 0<=k<=127 else 255 for k in keys])+struct.pack('>10H',*lg))
    # version 24: LG_POS = offset of the level places table (engine.s LP_SIZE: per actor 10 x (x, y)),
    # 0 = every actor starts at A_X / A_Y on every level
    # (the engine goes by the version: every block from 30 on has LG_VARS and LG_BOSS, so 31 too)
    # version 32: + LG_KEY2 (2 key codes, 2 bytes 0) when a rule (WHEN 26) or a platform player uses the second button
    btn2=any(r['when']==26 for r in rules) or any(a['role']==6 and a.get('jump_btn') for a in actors)
    # version 33: + LG_CYC (long) = offset of the colour cycles (engine.s CY_*), proj['cycles'] =
    # [(first colour, how many, frames a step, 1 = down the palette)]; LG_KEY2 is then always there,
    # its last word 1 when nothing uses the second button
    cyc=list(proj.get('cycles',[]))
    key2=btn2 or bool(cyc)
    full=bool(hud30 or proj.get('pal16') or key2)
    blob.extend(struct.pack('>L',len(blob)+(8+16*(uses_vars or full)+4*full+4*key2+4*bool(cyc)) if lvown else 0))
    lgspd=len(blob); blob.extend(struct.pack('>L',0))
    # version 29: LG_VARS = each variable's start value (8 words), only with a rule that uses one
    # (version 30 always has them), then LG_BOSS = offset of the boss table (engine.s BO_*), 0 = none
    if uses_vars or full: blob.extend(struct.pack('>8H',*[num(v) for v in (list(proj.get('vars',[]))+[0]*8)[:8]]))
    lgboss=len(blob)
    if full: blob.extend(struct.pack('>L',0))
    if key2: blob.extend(bytes([k if 0<=k<=127 else 255 for k in (list(proj.get('keys',KEYS_DEFAULT))+[255]*12)[10:12]])+struct.pack('>H',0 if btn2 else 1))
    lgcyc=len(blob)
    if cyc: blob.extend(struct.pack('>L',0))
    if lvown: blob.extend(struct.pack('>%dH'%len(lvpos),*lvpos))
    # version 26: LG_SPD = offset of the level speeds table (engine.s LSP_SIZE: per actor 10 bytes,
    # its speed on levels 1..10, 0 = A_SPD), 0 = every actor at A_SPD on every level
    if bosses:
        blob[lgboss:lgboss+4]=struct.pack('>L',len(blob))
        blob.extend(struct.pack('>H',len(bosses)))
        for i,a in bosses:
            blob.extend(struct.pack('>Hh18s',i,a.get('boss_song',-1),boss_name(a).encode('ascii','replace')))
    if any(lvspd):
        blob[lgspd:lgspd+4]=struct.pack('>L',len(blob))
        blob.extend(bytes(lvspd))
    if cyc:
        if len(blob)&1: blob.append(0)
        blob[lgcyc:lgcyc+4]=struct.pack('>L',len(blob))
        blob.extend(struct.pack('>H',len(cyc)))
        for c in cyc: blob.extend(struct.pack('>4H',*c))
    align(8)
    # title / end screens (H_SCREENS 120, version 27, engine.s SS_* / SE_*; scr_screens screens_block):
    # proj['screens'] = dict(w (a multiple of 16), h, depth, px (w*h colour numbers), pal ($RRGGBB,
    # machine colours), list = 4 x dict(on, text, sx, sy, w, h, dx, dy, col, song)) - 0 title, 1 lose,
    # 2 level complete, 3 game complete. The screen buffer goes in cleared memory (below).
    off_scr=0; scr_bufb=0
    scr=screens_norm(proj.get('screens'),aga)
    if scr:
        align(8)
        off_scr=len(blob)
        d=scr['depth']; bpr=scr['w']//8; bufpl=max(d,depth)
        bcon=0x0200|(0x0010 if d==8 else d<<12)|(1 if aga else 0)
        blob.extend(struct.pack('>HHHHLLLHH',d,bpr,scr['h'],bufpl,0,0,0,bcon,0))
        for e in scr['list']:
            fl=(1 if e['on'] else 0)|(2 if e.get('text') else 0)
            song=e.get('song',-1)
            song=song if 0<=song<len(songs) else 0xff
            blob.extend(struct.pack('>HHHHHHHBB',fl,e['sx']//8,e['sy'],e['w']//8,e['h'],e['dx']//8,e['dy'],e.get('col',1),song))
        align(8)
        struct.pack_into('>L',blob,off_scr+8,len(blob))
        for c in range(1<<d): blob.extend(struct.pack('>L',scr['pal'][c] if c<len(scr['pal']) else 0))
        align(8)
        struct.pack_into('>L',blob,off_scr+12,len(blob))
        w=scr['w']; h=scr['h']; px=scr['px']; cmax=(1<<d)-1
        for p in range(d):
            for y in range(h):
                for xb in range(bpr):
                    v=0
                    for b in range(8):
                        if (min(px[y*w+xb*8+b],cmax)>>p)&1: v|=128>>b
                    blob.append(v)
        align(8)
        scr_bufb=bufpl*10240
    # disk 2 block (H_DISK2 108, engine.s D2_*; scr_adf '// disk 2'): the buffers' offsets are filled in below
    off_d2=0
    if disk2 is not None:                       # D2_ID, raw track buffer, song buffer (fixed below)
        d2id=d2id or 1
        disk2[0:8]=b'ADM2'+struct.pack('>L',d2id)
        align(8)
        off_d2=len(blob)
        blob.extend(struct.pack('>LLLL',d2id,0,0,0))    # D2_ID, D2_RAW, D2_BUF, D2_MAP (version 17)
        align(8)
    proj['_disk2']=bytes(disk2) if disk2 is not None else None
    # message boxes (DO 45 / 46, engine.s DB_* / DR_*; scr_dialog dialog_block): the DB_* block, then
    # a record per DO line, whose target and value words become the long offset of its record
    off_dlg=0
    if dlg:
        align(8)
        off_dlg=len(blob)
        fill,ink=dialog_colours(proj['pal'],proj['msg_col'])
        blob.extend(struct.pack('>LLLL',fill,ink,0,0))      # DB_COP / DB_PIX: filled in below
        dlgh=0
        for pos,d in dlg:
            align(8)
            struct.pack_into('>L',blob,pos,len(blob))
            pages,ans=dialog_layout(d.get('text',''),d.get('choices','') if d['act']==46 else None)
            h,ansy=dialog_size(pages,ans)
            dlgh=max(dlgh,h)
            blob.extend(struct.pack('>LHBBH',off_dlg,h,d.get('vr',-1)+1 if d['act']==46 else 0,len(ans),ansy))
            blob.extend(b'\x0c'.join(b'\n'.join(dialog_bytes(l) for l in pg) for pg in pages)+b'\0')
            for a in ans: blob.extend(dialog_bytes(a)+b'\0')
        align(8)
    # tile world: the map as played and the scrolling picture go in cleared memory after the data
    bss=0
    if t:
        size_now=(len(blob)+7)//8*8
        bufpl=(2*ring+8+7)//8*8                # the ring, kept twice
        off_wmap=size_now
        off_buf=off_wmap+(t['w']*t['h']*(2 if wcell else 1)+7)//8*8
        bss=off_buf+depth*bufpl-size_now
        struct.pack_into('>LLL',blob,tile_fix+8,off_wmap,off_buf,bufpl)
    if sc:
        size_now=(len(blob)+7)//8*8
        pl=25600 if sc['dir'] in (1,3) else 36864   # SCR_PLV / SCR_PLH
        if sc.get('map') and sc['dir']==1: pl=640*sc['map'].get('cols',20)*2     # a map: lines of cols words
        bss=nbuf*(depth*pl+16)
        struct.pack_into('>L',blob,off_scroll+4,size_now)
    if off_d2:
        size_now=(len(blob)+7)//8*8
        base=(size_now+bss+7)//8*8
        songbuf=(d2max+5631)//5632*5632
        struct.pack_into('>LL',blob,off_d2+4,base,base+12800)
        if d2mapbuf: struct.pack_into('>L',blob,off_d2+12,base+12800+songbuf)
        bss=base+12800+songbuf+d2mapbuf-size_now
    if off_scr:                                 # title / end screens: the screen buffer after the rest
        size_now=(len(blob)+7)//8*8
        base=(size_now+bss+7)//8*8
        struct.pack_into('>L',blob,off_scr+16,base)
        bss=base+scr_bufb-size_now
    if off_dlg:                                 # message boxes: the copper list with the box in it, then its picture
        size_now=(len(blob)+7)//8*8
        base=(size_now+bss+7)//8*8
        cop=(6144 if aga else 3072) if off_grad else 1024
        struct.pack_into('>LL',blob,off_dlg+8,base,base+cop)
        bss=base+cop+64+dlgh*40-size_now
    proj['_need']=((len(blob)+7)//8*8)+bss if (t or sc or off_d2 or off_scr or off_dlg) else 0     # bytes needed from the data start
    # the header (engine.s H_*, 124 bytes; scr_adf '// header'): 'ADAM', version 19, flags, depth,
    # counts, HUD settings, the player actor, then the offset of every block above (0 = absent)
    player=-1
    for i,a in enumerate(actors):
        if a['role'] in (0,6): player=i; break
    # H_FLAGS: bit 0 AGA; a test copy (God mode, Test a level - ADAM only, proj['_test']) ORs in
    # bit 1 lives never run out, bit 2 F8 ends the level, and the level to start on << 8
    flags=(1 if aga else 0)|proj.get('_test',0)|(8 if proj.get('steady25') else 0)|(16 if proj.get('pal16') else 0)|(32 if proj.get('pause') else 0)|(64 if proj.get('hiscore') else 0)|(128 if proj.get('hudkeep') else 0)      # bit 3: a steady 25 frames a second, bit 4: 16-colour sprites, bit 5: P pauses, bit 6: high scores
    hdr=struct.pack('>4sHHHHHHHHHHHH',b'ADAM',33 if cyc else 32 if btn2 else 31 if proj.get('pal16') else 30 if hud30 else 29 if uses_vars else 28,flags,depth,len(actors),len(rules),proj['lives'],
                    int(proj['show_score']),int(proj['show_lives']),proj['hud_row'],proj['hud_col'],proj['msg_col'],player & 0xffff)+struct.pack('>L',off_game)
    hdr+=struct.pack('>LLLLLLLLLLLLLLL',off_pal,off_planes,off_act,off_rules,off_sfx,off_over,off_win,off_sprcol,off_disp,off_grad,off_ground,off_work,off_music,off_disp2,off_back)
    hdr+=struct.pack('>LLLLLLLL',off_tiles,off_ui,off_scroll,off_pals,off_d2,off_items,off_logic,off_scr)
    blob[0:124]=hdr
    return bytes(blob)

# the name on a boss's bar: its own, or the actor's (scr_ws_ui boss_bar_name)
def boss_name(a): return (a.get('boss_name','').strip() or a.get('name','').strip() or 'BOSS')[:16].upper()

# does rule r use a variable: WHEN 25, an IF line of kind 3, DO 47..50 or a question answered
# into one (scr_vars rule_uses_vars)
def rule_uses_vars(r):
    return (r['when']==25 or any(f.get('kind',0)==3 for f in r.get('ifs',[]))
            or any(47<=d['act']<=50 or (d['act']==46 and d.get('vr',-1)>=0) for d in [r]+r.get('more',[])))

# message boxes (scr_dialog.gml has the same three): 36 letters a line, 4 lines a page, up to 4 answers
DLG_COLS=36; DLG_ROWS=4; DLG_ANS=4; DLG_ANS_LEN=34
def dialog_bytes(t): return bytes(c if 32<=c<=95 else 63 for c in t.upper().encode('ascii','replace'))   # (the font stops at _)
def dialog_layout(text,choices):
    """-> (pages, answers): pages = lists of lines (at least one page; a page may have no line)"""
    lines=[]; cur=''
    for w in text.split(' '):
        if not w: continue
        while len(w)>DLG_COLS:                  # a word longer than a line is cut
            if cur: lines.append(cur); cur=''
            lines.append(w[:DLG_COLS]); w=w[DLG_COLS:]
        if not w: continue
        if cur and len(cur)+1+len(w)>DLG_COLS: lines.append(cur); cur=w
        else: cur=cur+' '+w if cur else w
    if cur: lines.append(cur)
    pages=[lines[k:k+DLG_ROWS] for k in range(0,len(lines),DLG_ROWS)] or [[]]
    if choices is None: return pages,[]
    ans=[c.strip()[:DLG_ANS_LEN] for c in choices.split('/') if c.strip()][:DLG_ANS]
    return pages,ans or ['YES','NO']
def dialog_size(pages,ans):
    """-> (DR_H the box's height in lines, DR_ANSY the first answer's line in it)"""
    n=len(pages[-1])
    ansy=8+n*10+(4 if n else 0)
    end=max(8+len(p)*10 for p in pages)
    if ans: end=max(end,ansy+len(ans)*10)
    return max(end,18)+6,ansy
def dialog_colours(pal,msg):
    """-> (box, text): the message colour on near black, or white when that would be hard to read"""
    c=pal[msg] if msg<len(pal) else 0xffffff
    lum=((c>>16)&255)*30+((c>>8)&255)*59+(c&255)*11
    return 0x101020,(c if lum>=11000 else 0xffffff)

# title / end screens (scr_screens screen_fit / screens_any): proj['screens'] cleaned up, or None
# when no screen shows a picture (then H_SCREENS is 0). Parts kept in the sheet and on the screen,
# across in 16-pixel steps; the depth held to the machine's (5, A1200 8).
def screens_norm(s,aga):
    if not s or not s.get('w') or not s.get('h') or len(s.get('px',()))!=s['w']*s['h']: return None
    if not any(e.get('on') for e in s.get('list',())): return None
    d=max(1,min(8 if aga else 5,s.get('depth',4)))
    out=dict(w=s['w'],h=s['h'],depth=d,px=s['px'],pal=s['pal'],list=[])
    for k in range(4):
        e=dict(on=False,text=False,sx=0,sy=0,w=320,h=256,dx=0,dy=0,col=1,song=-1)
        if k<len(s['list']): e.update(s['list'][k])
        e['w']=max(16,min(320,s['w'],e['w']//16*16)); e['h']=max(1,min(256,s['h'],e['h']))
        e['sx']=max(0,min(s['w']-e['w'],e['sx']//16*16)); e['sy']=max(0,min(s['h']-e['h'],e['sy']))
        e['dx']=max(0,min(320-e['w'],e['dx']//16*16)); e['dy']=max(0,min(256-e['h'],e['dy']))
        e['col']=max(0,min((1<<d)-1,e['col']))
        out['list'].append(e)
    return out

# ---- animations (data block version 8, 16 frames); scr_project.gml anim_plan() does the same
# actor dict: anims = up to 23 x {frames: [sprite indexes, up to 16], rate: 2..30, mode: 0 loop / 1 once / 2 ping-pong}
# (0 Idle, 1 Walk, 2 Jump, 3 Fall, 4..11 = N NE E SE S SW W NW, 12 Fire, 13..20 Fire + N..NW,
# 21 Hit, 22 Die), dirs = use the 8 directions
# instead of Walk, flip = frames turn round to face left (in 8 directions: a missing
# side is the other side turned round); or the version 4 two-frame animation:
# anim = second sprite, rate, amode (1 = only while moving)
TILE_ANIM_MAX=32   # animated tile types in a game (scr_tiles.gml TILE_ANIM_MAX)

def tile_anims(tiles):
    """Animated tiles that go on the disk (scr_tiles.gml tile_anims_on_disk): (tile, frames, rate, mode)"""
    out=[]
    nt=len(tiles)
    for ti,td in enumerate(tiles):
        fr=[f for f in td.get('anim',[]) if 0<=f<nt][:8]
        if ti==0 or len(fr)<2 or len(out)>=TILE_ANIM_MAX: continue
        out.append((ti,fr,max(1,min(250,td.get('anim_rate',8))),1 if td.get('anim_mode',0)==1 else 0))
    return out

DIR_CHAINS=[  # (entry, turned round) tried in order for each direction; 1 = Walk
    [(4,0),(1,0)],                        # N
    [(5,0),(11,1),(6,0),(10,1),(1,0)],    # NE
    [(6,0),(10,1),(1,0)],                 # E
    [(7,0),(9,1),(6,0),(10,1),(1,0)],     # SE
    [(8,0),(1,0)],                        # S
    [(9,0),(7,1),(10,0),(6,1),(1,2)],     # SW  (2 = Walk, turned round when flip is on)
    [(10,0),(6,1),(1,2)],                 # W
    [(11,0),(5,1),(10,0),(6,1),(1,2)]]    # NW

# the actor's 23 animation entries (0 Idle .. 22 Die): (frames, rate, mode, 0), None when one has no frames
def anim_entries(a):
    out=[]
    for k in range(23):                        # 21 Hit, 22 Die
        e=a.get('anims',[])[k] if k<len(a.get('anims',[])) else {}
        fr=[f for f in e.get('frames',[])][:16]
        out.append((fr,max(2,min(30,e.get('rate',8))),max(0,min(2,e.get('mode',0))),0) if fr else None)
    return out

# any animation has frames
def anims_used(a):
    return any(e for e in anim_entries(a))

def dirs_on(a):
    """the 8 directions are used (instead of Walk) when any of them has frames"""
    return any(e for e in anim_entries(a)[4:12])

# the Fire animations (12 Fire, 13..20 Fire + N..NW) have frames (A_AMODE bit 1)
def fire_used(a):
    return any(e for e in anim_entries(a)[12:21])

def hd_used(a):
    """Hit or Die has frames: both go on the disk after the others (A_AMODE bit 2)"""
    return any(e for e in anim_entries(a)[21:23])

def resolve_dirs(ents,base_k,walk,flip):
    """8 directions from entries base_k..base_k+7 with DIR_CHAINS (entry 1 = walk)"""
    dirs=[]
    for chain in DIR_CHAINS:
        got=None
        for k,t in chain:
            if t==1 and not flip: continue
            src=walk if k==1 else ents[k-4+base_k]
            if src:
                fr,rt,md,_=src
                got=(fr,rt,md,1 if (t==1 or (t==2 and flip)) else 0); break
        dirs.append(got)
    for d in range(8):                         # nothing at all: east (or west)
        if not dirs[d]: dirs[d]=dirs[2] or dirs[6]
    return dirs

def anim_plan(a):
    """None for one frame, else 4 (12 with 8 directions, 21 with Fire) x (frames, rate, mode, turned round),
    then Hit and Die when either has frames"""
    plan=anim_plan_main(a)
    if plan and hd_used(a):
        ents=anim_entries(a)
        hit=ents[21] or ents[22] or plan[0]
        die=ents[22] or hit
        plan=plan+[hit,die]
    return plan

# the plan without Hit / Die (scr_project.gml anim_plan_main): empty entries are filled in
# from the others; the old two-frame animation becomes a 4-entry table
def anim_plan_main(a):
    base=a['sprite']
    if anims_used(a):
        ents=anim_entries(a)
        flip=bool(a.get('flip'))
        idle,walk,jump,fall=ents[:4]
        if dirs_on(a):
            dirs=resolve_dirs(ents,4,walk or idle,flip)
            dirs=[d or ([base],8,0,0) for d in dirs]
            if not idle: idle=([base],8,3,0)              # stand facing the last direction
            if not walk: walk=dirs[2]
        else:
            if not idle: idle=walk if walk else ([base],8,0,0)
            if not walk: walk=idle
            dirs=None
        if not jump: jump=walk
        if not fall: fall=jump
        out=[idle,walk,jump,fall]
        if fire_used(a):
            if dirs is None: dirs=[walk]*8                # not used without 8 directions
            fstand=ents[12]
            fd=resolve_dirs(ents,13,fstand,flip)
            if not fstand: fstand=fd[2] or fd[6] or idle
            fd=[d or fstand for d in fd]
            return out+dirs+[fstand]+fd
        return out+dirs if dirs else out
    if a.get('anim',-1)>=0 and a['role']!=7:
        rate=max(2,min(30,a.get('rate',8)))
        both=([base,a['anim']],rate,0,0)
        idle=([base],rate,0,0) if a.get('amode',0) else both
        return [idle,both,both,both]
    return None

# a synth sound as signed 8-bit samples at the Paula rate of period 322, as sfx_render /
# sfx_render_ex in scr_sfx.gml (keep the two the same). With a filter the output is
# normalised to peak 0.9
def render_sfx(s):
    rate=3546895/322
    atk_ms=[2,8,16,24,38,56,68,80,100,250,500,800,1000,3000,5000,8000]
    dr_ms=[6,24,48,72,114,168,204,240,300,750,1500,2400,3000,9000,15000,24000]
    filt=s.get('filt',0); fspeed=s.get('fspeed',0); fdepth=s.get('fdepth',0)
    cap=3 if (filt>0 and fspeed>0 and fdepth>0) else 1.5     # scr_sfx.gml sfx_max_seconds
    gate=s['len']/50; rel=min(dr_ms[s['rel']]/1000,cap); total=min(gate+rel,cap)
    n=int(total*rate); out=bytearray(); ph=0; hi=s['pitch']; frame=0; noise=0; lq=0; env=0; rs=0
    atk=max(.001,atk_ms[s['atk']]/1000); dec=max(.001,dr_ms[s['dec']]/1000); sus=s['sus']/15; rl=max(.001,dr_ms[s['rel']]/1000)
    rnd=12345
    fbase=(filt/16)**2; frate=fspeed*0.25; fdep=fdepth/15*3; lp1=lp2=0; peak=0; fl=[]
    for i in range(n):
        t=i/rate; f=int(i/(rate/50))
        if f!=frame:
            frame=f
            if t<gate: hi=(hi+s['sweep']+256)%256
        hz=(hi*256)*985248/16777216
        ph+=hz/rate; ph-=math.floor(ph)
        w=s['wave']
        if w==0: v=1-4*abs(ph-.5)
        elif w==1: v=ph*2-1
        elif w==2: v=1 if ph<.5 else -1
        else:
            q=int(ph*4)
            if q!=lq:
                rnd=(rnd*1103515245+12345)&0x7fffffff; noise=(rnd/0x3fffffff)-1; lq=q
            v=noise
        if t<gate:
            env= t/atk if t<atk else sus+(1-sus)*max(0,1-(t-atk)/dec); rs=env
        else: env=rs*max(0,1-(t-gate)/rl)
        if filt>0:
            c=fbase*2**(fdep*math.sin(2*math.pi*frate*t)) if frate>0 else fbase
            c=max(.002,min(1,c))
            lp1+=c*(v-lp1); lp2+=c*(lp1-lp2)
            fl.append(lp2*env); peak=max(peak,abs(fl[-1]))
        else: out.append(int(round(max(-1,min(1,v*env*0.9))*127))&255)
    if filt>0:
        g=0.9/peak if peak>0 else 0
        for x in fl: out.append(int(round(max(-1,min(1,x*g))*127))&255)
    return out

# ---- ADAM Pro loading screen (scr_loadscr.gml / loadscr.s): the block the bootblock reads
# before the game - loadscr.bin, the LS_* header, ADAM's copper list, an empty sprite, the
# picture's planes and a strip of the full bar
LS_HDR=48
LS_PI=16

# a loading screen settings dict with the defaults (scr_loadscr.gml loadscr_new); kw overrides them
def ls_new(**kw):
    l=dict(on=True,source=0,pixels=[],pal=[],depth=5,bar_x=32,bar_y=216,bar_w=256,bar_h=16,style='Metal',
           left_w=8,mid_w=8,right_w=8,left=[],mid=[],right=[],empty=0,mode=0,pics=[])
    l.update(kw)
    return l

# nearest palette colour to $RRGGBB (weights 3 / 4 / 2); colour 0 only if allow0 (loadscr_nearest)
def ls_nearest(pal,n,rgb,allow0):
    r,g,b=(rgb>>16)&255,(rgb>>8)&255,rgb&255
    best=0 if allow0 else 1; bd=1000000000
    for c in range(0 if allow0 else 1,n):
        q=pal[c]
        d=(((q>>16)&255)-r)**2*3+(((q>>8)&255)-g)**2*4+((q&255)-b)**2*2
        if d<bd: bd,best=d,c
    return best

# the loading screen's picture: the backdrop (source 0) or its own PNG (source 1) -> (pixels, palette, depth, colours) (loadscr_picture)
def ls_picture(l,proj_px,proj_pal,proj_depth,aga):
    md=8 if aga else 5
    px,pal,depth=proj_px,proj_pal,max(1,min(md,proj_depth))
    if l['source']==1 and len(l['pixels'])==320*256 and len(l['pal'])>=2:
        px,pal,depth=l['pixels'],l['pal'],max(1,min(md,l['depth']))
    return px,pal,depth,min(1<<depth,len(pal))

# the bar's left / middle / right pieces (colour numbers): the Custom pieces, or cut from the
# 24 x 24 frame preset (loadscr_pieces / loadscr_preset_pieces)
def ls_pieces(l,pal,ncol):
    if l['style']=='Custom': return l['left'],l['mid'],l['right']
    from ui_ref import frame_rgb
    h=l['bar_h']; ws=(l['left_w'],l['mid_w'],l['right_w'])
    out=[[0]*(w*h) for w in ws]; cache={}
    for py in range(h):
        if h>=16:
            fy=py if py<8 else (16+py-(h-8) if py>=h-8 else 8+(py-8)%8)
        else:
            fy=py if py<h//2 else 24-(h-py)
        for k in range(3):
            w=ws[k]
            for px in range(w):
                fx=8+px%8
                if k==0:
                    fx=min(px,7)
                    if px>=8: fx=8+(px-8)%8
                if k==2:
                    fx=23-min(w-1-px,7)
                    if w-1-px>=8: fx=8+px%8
                c=frame_rgb(l['style'],fx,fy)
                if c is None: continue
                if c not in cache: cache[c]=ls_nearest(pal,ncol,c,False)
                out[k][py*w+px]=cache[c]
    return out

# (screen, full): the picture with the bar empty (a dark copy of the frame, or nothing when
# 'empty' is set) and with the bar full (loadscr_compose)
def ls_compose(l,px,pal,ncol):
    pc=ls_pieces(l,pal,ncol)
    mx=ncol-1
    screen=[min(v,mx) for v in px[:320*256]]
    full=screen[:]
    dark=[]
    for c in range(ncol):
        q=pal[c]
        dark.append(ls_nearest(pal,ncol,(int(((q>>16)&255)*0.4)<<16)|(int(((q>>8)&255)*0.4)<<8)|int((q&255)*0.4),True))
    for v in range(l['bar_h']):
        for u in range(l['bar_w']):
            if u<l['left_w']: c=pc[0][v*l['left_w']+u]
            elif u>=l['bar_w']-l['right_w']: c=pc[2][v*l['right_w']+u-(l['bar_w']-l['right_w'])]
            else: c=pc[1][v*l['mid_w']+(u-l['left_w'])%l['mid_w']]
            if c<=0: continue
            c=min(c,mx)
            at=(l['bar_y']+v)*320+l['bar_x']+u
            full[at]=c
            if l['empty']==0: screen[at]=dark[c]
    return screen,full

def ls_pics(l,sprites,pal,ncol):
    """the pictures in the order they show: (thr, x, y, w, h, px) in the picture's nearest colours"""
    out=[]
    for i,q in enumerate(l.get('pics',[])):
        if not 0<=q['spr']<len(sprites): continue
        sp=sprites[q['spr']]; sw=sp.get('w',16); sh=sp.get('h',24)
        w=min(sw,320-q['x']); h=min(sh,256-q['y'])
        if w<1 or h<1: continue
        nc=len(sp['cols'])                  # 3, or 15
        m=[0]+[ls_nearest(pal,ncol,c,False) for c in sp['cols']]
        px=[m[max(1,min(nc,sp['px'][y*sw+x]))] if sp['px'][y*sw+x]>0 else 0 for y in range(h) for x in range(w)]
        out.append(((max(0,min(100,q['pct']))*1024)//100,i,q['x'],q['y'],w,h,px))
    out.sort(key=lambda e:(e[0],e[1]))
    return [(t,x,y,w,h,px) for t,i,x,y,w,h,px in out]

# draws a picture from ls_pics into a 320 x 256 pixel list, 0 = see-through (loadscr_pic_draw)
def ls_pic_draw(a,q):
    t,x,y,w,h,px=q
    for yy in range(h):
        for xx in range(w):
            if px[yy*w+xx]: a[(y+yy)*320+x+xx]=px[yy*w+xx]

# the loading screen's copper list as (register, value) pairs, registers as $dff0xx offsets
# (loadscr_copper): BPLCON0/1/2 ($100-$104), DIWSTRT/STOP ($8e/$90), DDFSTRT/STOP ($92/$94),
# modulos ($108/$10a), AGA FMODE ($1fc) / BPLCON4 ($10c) / BPLCON3 ($106), BPLxPT and SPRxPT
# (offsets from the block, fixed up by loadscr.s init), the colours (AGA: per bank of 32 the
# high nibbles, then with LOCT the low nibbles), then the copper sky with a WAIT per line
def ls_copper(depth,aga,pal,ncol,planes_off,spr_off,sky=None):
    c=[]
    con0=((depth&7)<<12)|0x200
    if depth==8: con0|=0x10
    c+=[(0x100,con0),(0x102,0),(0x104,0),(0x8e,0x2c81),(0x90,0x2cc1),(0x92,0x38),(0x94,0xd0),(0x108,0),(0x10a,0)]
    if aga: c+=[(0x1fc,0),(0x10c,0x0011),(0x106,0x0c00)]
    for p in range(depth):
        o=planes_off+p*10240
        c+=[(0xe0+p*4,(o>>16)&0xffff),(0xe2+p*4,o&0xffff)]
    for s in range(8): c+=[(0x120+s*4,(spr_off>>16)&0xffff),(0x122+s*4,spr_off&0xffff)]
    hi=lambda q: (((q>>20)&15)<<8)|(((q>>12)&15)<<4)|((q>>4)&15)
    lo=lambda q: (((q>>16)&15)<<8)|(((q>>8)&15)<<4)|(q&15)
    if not aga:
        for k in range(min(ncol,32)): c.append((0x180+k*2,hi(pal[k])))
    else:
        for b in range((ncol+31)//32):
            c.append((0x106,(b<<13)|0x0c00))
            for k in range(32):
                if b*32+k>=ncol: break
                c.append((0x180+k*2,hi(pal[b*32+k])))
            c.append((0x106,(b<<13)|0x0e00))
            for k in range(32):
                if b*32+k>=ncol: break
                c.append((0x180+k*2,lo(pal[b*32+k])))
        c.append((0x106,0x0c00))
    if sky:                                   # the copper sky: colour 0 on every line (build_grad)
        for ln in range(256):
            vl=ln+0x2c
            if vl==0x100: c.append((0xffdf,0xfffe))
            if ln>0: c.append((((vl&0xff)<<8)|0x07,0xfffe))
            c.append((0x180,hi(sky[ln])))
            if aga: c+=[(0x106,0x0e00),(0x180,lo(sky[ln])),(0x106,0x0c00)]
    return c

def loadscr_block(l,proj_px,proj_pal,proj_depth,aga,sky=None,sprites=()):
    """the loading-screen block as bytes (padded to sectors), as loadscr_block in scr_loadscr.gml;
    sky = the game's copper sky (256 colours), shown when the loading screen shows the backdrop"""
    if l['source']!=0: sky=None
    code=open(os.path.join(ENGINE_DIR,'loadscr.bin'),'rb').read()
    px,pal,depth,ncol=ls_picture(l,proj_px,proj_pal,proj_depth,aga)
    sx0=l['bar_x']>>3
    stride=((l['bar_x']+l['bar_w']-1)>>3)-sx0+1
    hdr=len(code); cop_off=hdr+LS_HDR
    ncop=len(ls_copper(depth,aga,pal,ncol,0,0,sky))+1
    spr_off=((cop_off+ncop*4+7)>>3)<<3
    planes_off=spr_off+8
    strip_off=planes_off+depth*10240
    end=strip_off+stride*l['bar_h']*depth
    pics=ls_pics(l,sprites,pal,ncol)
    pics_off=0
    if pics:
        pics_off=(end+7)//8*8
        end=pics_off+len(pics)*LS_PI+sum((((x+w-1)>>3)-(x>>3)+1)*h*depth for t,x,y,w,h,_ in pics)
    size=((end+511)>>9)<<9
    screen,full=ls_compose(l,px,pal,ncol)
    for q in pics: ls_pic_draw(full,q)
    b=bytearray(size); b[:len(code)]=code
    struct.pack_into('>4sHHHHLLLHHHHHHHHL',b,hdr,b'LSCR',2,1 if aga else 0,depth,l.get('mode',0),cop_off,planes_off,strip_off,
                     l['bar_x'],l['bar_y'],l['bar_w'],l['bar_h'],sx0,stride,len(pics),0,pics_off)
    o=cop_off
    for r,v in ls_copper(depth,aga,pal,ncol,planes_off,spr_off,sky)+[(0xffff,0xfffe)]:
        struct.pack_into('>HH',b,o,r,v); o+=4
    o=planes_off
    for p in range(depth):
        for y in range(256):
            for xb in range(40):
                v=0
                for bit in range(8): v=(v<<1)|((screen[y*320+xb*8+bit]>>p)&1)
                b[o]=v; o+=1
    o=strip_off
    for p in range(depth):
        for r in range(l['bar_h']):
            for sb in range(stride):
                v=0
                for bit in range(8): v=(v<<1)|((full[(l['bar_y']+r)*320+(sx0+sb)*8+bit]>>p)&1)
                b[o]=v; o+=1
    shown=screen[:]                           # each picture: the screen with it (and the ones before) drawn in
    dat=pics_off+len(pics)*LS_PI
    for k,q in enumerate(pics):
        t,x,y,w,h,_=q
        ls_pic_draw(shown,q)
        c0=x>>3; wb=((x+w-1)>>3)-c0+1
        struct.pack_into('>HHHHHHL',b,pics_off+k*LS_PI,t,c0,y,wb,h,0,dat)
        for p in range(depth):
            for r in range(h):
                for cb in range(wb):
                    v=0
                    for bit in range(8): v=(v<<1)|((shown[(y+r)*320+(c0+cb)*8+bit]>>p)&1)
                    b[dat]=v; dat+=1
    return bytes(b)

def disk2_id_add(h,m):
    """disk 2's id (D2_ID): the length of each song on it and every 256th byte (scr_adf disk2_id_add)"""
    h=(h*31+len(m))&0xffffffff
    for k in range(0,len(m),256): h=(h*31+m[k])&0xffffffff
    return h

def adf(game,need=0,ls=b''):
    """need = bytes the game uses from the data start (tile world: data + cleared memory);
    ls = a loading-screen block (loadscr_block), read before the game"""
    size=(len(game)+511)//512*512
    bss=max(0,len(ENGINE)+need-size)
    boot=bytearray(1024); boot[:len(BOOT)]=BOOT
    struct.pack_into('>LLLL',boot,len(BOOT)-16,len(ls),len(ls),size,bss)
    s=0
    for i in range(256):
        if i==1: continue
        s+=struct.unpack_from('>L',boot,i*4)[0]
        if s>0xffffffff: s=(s&0xffffffff)+1
    struct.pack_into('>L',boot,4,(~s)&0xffffffff)
    img=bytearray(901120); img[:1024]=boot; img[1024:1024+len(ls)]=ls; img[1024+len(ls):1024+len(ls)+len(game)]=game
    return bytes(img)

# a small test game (python adf_reference.py [aga] -> out/test.adf)
def test_project():
    px=[0]*(320*256)
    for y in range(256):
        for x in range(320):
            v=1+((y//16)%7)
            if 40<x<280 and 100<y<160: v=8+((x//20)%7)
            px[y*320+x]=v
    pal=[0x000022,0x223366,0x334488,0x4455aa,0x5566cc,0x6677dd,0x7788ee,0x8899ff,0xff4444,0xffaa22,0xffff44,0x44ff44,0x44ffff,0x8888ff,0xff88ff,0xffffff]
    # a 16 x 24 sprite dict from fn(x, y) -> 0..3
    def spr(fn,cols):
        return {'px':[fn(x,y) for y in range(24) for x in range(16)],'cols':cols}
    hero=spr(lambda x,y: (1 if (x-7.5)**2+(y-11.5)**2<50 else 0) + (2 if abs(x-7.5)<2 and abs(y-8)<2 else 0),[0xffee00,0x000000,0xffffff])
    ghost=spr(lambda x,y: (3 if (x-7.5)**2+(y-11.5)**2<40 else 0),[0xff0000,0x00ff00,0xff66ff])
    gem=spr(lambda x,y: (2 if abs(x-7.5)+abs(y-11.5)<7 else 0),[0x00ffff,0x00ffff,0x00ffff])
    actors=[dict(x=150,y=200,role=0,speed=2,visible=1,left=0,up=0,sprite=0),
            dict(x=20,y=30,role=4,speed=1,visible=1,left=0,up=0,sprite=1,chan=2),
            dict(x=250,y=60,role=1,speed=2,visible=1,left=1,up=0,sprite=1,chan=3),
            dict(x=100,y=120,role=5,speed=1,visible=1,left=0,up=0,sprite=2,chan=4)]
    rules=[dict(when=0,a=0,b=1,n=1,act=1,target=0,value=0),dict(when=0,a=0,b=1,n=1,act=4,target=0,value=0),
           dict(when=0,a=0,b=3,n=1,act=0,target=0,value=10),dict(when=0,a=0,b=3,n=1,act=5,target=3,value=0),
           dict(when=0,a=0,b=3,n=1,act=2,target=0,value=0),dict(when=4,a=0,b=0,n=1,act=9,target=0,value=0),
           dict(when=2,a=0,b=0,n=3,act=3,target=0,value=0),dict(when=3,a=0,b=0,n=50,act=10,target=0,value=0)]
    sfx=[dict(wave=2,pitch=60,sweep=6,len=8,atk=0,dec=6,sus=0,rel=4)]*8
    return dict(depth=4,pal=pal,pixels=px,sprites=[hero,ghost,gem],actors=actors,rules=rules,sfx=sfx,lives=3,
                show_score=1,show_lives=1,hud_row=0,hud_col=15,msg_col=10,over='GAME OVER - PRESS FIRE',win='YOU WIN')

if __name__=='__main__':
    os.makedirs(os.path.join(HERE,'out'),exist_ok=True)
    aga = len(sys.argv)>1 and sys.argv[1]=='aga'
    p=test_project()
    data=build(p,aga)
    game=ENGINE+data
    open(os.path.join(HERE,'out','test.adf'),'wb').write(adf(game))
    print('game bytes',len(game))
