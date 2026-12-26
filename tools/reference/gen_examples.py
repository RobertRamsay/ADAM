# Generates the example projects (datafiles/examples/*.adam; Firefly Night is the ADAM Pro / BOB one)
# plus test ADFs and previews in tools/reference/out.
# Usage: python gen_examples.py
#
# What it makes, for each example (gem_hunter, deep_dive, star_catcher, dodge_ball, firefly_night
# here; dig_deep, nebula_strike, starfire, jade_serpent, torchlight, piston_pass, pillar_run in the ex_*.py files;
# pillar_run is PRIVATE - not shipped, made only when named, into out/private):
#   datafiles/examples/<name>.adam and <name>_a1200.adam   the projects ADAM loads (json)
#   datafiles/examples/shots/<name>.png                    first screen, 320 x 256 (Home page, shot())
#   tools/reference/out/<name>.adf (+ <name>_disk2.adf)    test disks, built by adf_reference.py
#   tools/reference/out/<name>.png (and dig_deep_map.png)  2x previews
# python gen_examples.py <name> ...  makes only those.
#
# How an example function is put together (gem_hunter is the simplest to read):
#   1. pal = the 16 base colours (colour 0 shows the copper sky).
#   2. The picture: im = canvas(), drawn with PIL and P[x, y]; blends use dmix / ramp, fades
#      into the sky use skymix (dithered on the A500/600).
#   3. sprites = [(name, art name, 3 colours)] (art.py / gh_art.py pictures, or new ones put
#      in art.A), actors = actor(...), rules = R(...) (one DO each; merge_rules makes cards).
#   4. sounds (sfx_list with changes) and songs (song / bars from the loop library LIB).
#   5. p = make_project(...), then levels, title, HUD (dress_ui) and so on are set on p.
#   6. animate(p, prefix, specs) adds the Animate page animations and their frames.
# Each example function runs twice: once plain, once between aga_begin() / aga_end() for
# the A1200 version, where dmix / skymix hand out real in-between colours (16..127) instead
# of dithering and make_project puts them in the palette (depth 7). Then the main loop below
# shades the sprites (shade.py), makes the rule groups, writes the .adam, turns it into
# the builder's dict (to_builder) and builds the ADF with adf_reference.build / adf.
#
# The script is deterministic: running it must not change datafiles/examples/*.adam (or the
# shots) unless an example was meant to change - check with git status after a run.
import json, math, random, struct, sys, os
from PIL import Image, ImageDraw
import art, gh_art, shade
import arcade        # the arcade redraws: replaces art.A pictures of the same names
import heroes, cast, scenes                 # the modelled cast (hd.py) and the painted A1200 backdrops
from dress import Cast, scene
from adf_reference import build, adf, loadscr_block, ENGINE, ENGINE_DIR, HERE, REPO

W,H=320,256
# an 8-bit colour channel rounded to the Amiga's 12-bit steps (0, 17 .. 255)
def gun(v): return round(v/17)*17
# $RRGGBB as an A500/600 shows it (each channel rounded with gun)
def q(c): return (gun((c>>16)&255)<<16)|(gun((c>>8)&255)<<8)|gun(c&255)

# ADAM's default 128-colour palette: 16 base colours, then 112 hues and greys for the A1200
def palette_default():
    p=[0x000000,0xffffff,0x0055aa,0xff8800,0x1a2a4a,0x33598c,0x5c9cd6,0xa8d8ff,0x1e4a1e,0x3f8a2e,0x7acc44,0x6a4426,0xb07a45,0xdd3322,0xffdd33,0x8a8a8a]
    import colorsys
    for i in range(16,128):
        k=i-16; hue=(k%16)*16/255; row=k//16
        sat,val=[(255,255),(170,255),(90,255),(255,190),(255,120),(140,140),(0,(k%16)*17)][row]
        r,g,b=colorsys.hsv_to_rgb(hue,sat/255,val/255)
        p.append((int(r*255)<<16)|(int(g*255)<<8)|int(b*255))
    return p

PRESETS=[[2,60,6,8,0,6,0,4],[1,120,-8,12,0,8,0,6],[3,40,-1,25,0,10,0,9],[0,30,4,14,0,7,4,5],[3,14,0,6,0,5,0,3],[2,40,3,30,2,6,8,6],[0,50,-2,30,0,9,6,8],[2,90,0,3,0,3,0,2]]
NAMES=["Coin","Laser","Explosion","Jump","Hit","Power up","Lose","Blip"]
# the 8 default sounds (the Sound page presets) as project sound dicts; over = {index: changes}
def sfx_list(over=None):
    out=[]
    for i,p in enumerate(PRESETS):
        d=dict(name=NAMES[i],kind=0,wave=p[0],pitch=p[1],sweep=p[2],len=p[3],atk=p[4],dec=p[5],sus=p[6],rel=p[7],
               smp="",smp_rate=0,smp_len=0,smp_file="",rate=11025,bits=8,gain=100,trim_a=0,trim_b=1000)
        if over and i in over: d.update(over[i])
        out.append(d)
    return out

# ---- songs for the Music page: loops copied from ADAM's built-in library (global.MUS_LIB, lib = its index)
MUS_ROOT=18; MIN=0x37; MAJ=0x47
# a drum loop of the library: pat = 16 steps, letters K S H O T C pick drums 0..5, '.' = rest
def ldrums(name,lib,pat):
    notes=[MUS_ROOT if c in "KSHOTC" else 0 for c in pat]; insts=["KSHOTC".index(c) if c in "KSHOTC" else 0 for c in pat]
    return dict(name=name,cat=0,lib=lib,inst=0,notes=notes,insts=insts,arps=[0]*16)
# a tone loop of the library: cat 1 bass / 2 chords / 3 lead, 16 note steps (0 = rest), arps = chord per step
def ltone(name,lib,cat,inst,notes,arps=None):
    return dict(name=name,cat=cat,lib=lib,inst=inst,notes=list(notes),insts=[inst]*16,arps=list(arps or [0]*16))
LIB={
    "Four on the floor":ldrums("Four on the floor",0,"K.H.K.H.K.H.K.H."),
    "Rock beat":ldrums("Rock beat",1,"K.H.S.H.K.KHS.H."),
    "Breakbeat":ldrums("Breakbeat",2,"K.H.S..KK.H.S.HC"),
    "Half time":ldrums("Half time",3,"K...H...S...H..."),
    "Disco claps":ldrums("Disco claps",4,"K.H.C.H.K.H.C.HO"),
    "Tom fill":ldrums("Tom fill",6,"T.T.TT.TS.S.SSSC"),
    "Root pulse":ltone("Root pulse",7,1,6,[13,0,0,0]*4),
    "Octave bounce":ltone("Octave bounce",8,1,7,[13,0,25,0]*4),
    "Walking bass":ltone("Walking bass",9,1,6,[13,0,0,0,16,0,0,0,18,0,0,0,20,0,18,0]),
    "Offbeat bass":ltone("Offbeat bass",10,1,6,[0,0,13,0]*4),
    "Acid line":ltone("Acid line",11,1,7,[13,13,25,13,0,13,23,13,13,0,25,0,16,13,18,13]),
    "Minor to major":ltone("Minor to major",14,2,9,[13]+[0]*7+[21]+[0]*7,[MIN]+[0]*7+[MAJ]+[0]*7),
    "Offbeat skank":ltone("Offbeat skank",15,2,8,[0,0,13,0]*4,[0,0,MIN,0]*4),
    "Rising chords":ltone("Rising chords",16,2,9,[13,0,0,0,16,0,0,0,18,0,0,0,20,0,0,0],[MIN,0,0,0,MAJ,0,0,0,MIN,0,0,0,MIN,0,0,0]),
    "Long minor":ltone("Long minor",17,2,9,[13]+[0]*15,[MIN]+[0]*15),
    "Arp up":ltone("Arp up",18,3,12,[13,16,20,25]*4),
    "Arp down":ltone("Arp down",19,3,12,[25,20,16,13]*4),
    "Hook one":ltone("Hook one",20,3,10,[13,0,0,16,0,0,20,0,18,0,16,0,15,0,13,0]),
    "Hook two":ltone("Hook two",21,3,11,[25,0,23,0,20,0,0,0,18,0,20,0,23,0,0,0]),
    "Long notes":ltone("Long notes",22,3,10,[20]+[0]*7+[18]+[0]*7),
    "Trill":ltone("Trill",23,3,12,[25,27,25,27,25,27,25,27,23,25,23,25,23,25,23,25]),
}
# a Music page song: bpm, 4 lanes of loop names per bar, loop_bar = the bar it loops back to
def song(name,bpm,lanes,loop_bar=0):
    # lanes: 4 lists of loop names per bar ('' = empty bar)
    loops=[]; out=[]
    for lane in lanes:
        row=[-1]*128
        for b,n in enumerate(lane):
            if not n: continue
            if n not in [l['name'] for l in loops]: loops.append(LIB[n])
            row[b]=[l['name'] for l in loops].index(n)
        out.append(row)
    return dict(name=name,kind=0,bpm=bpm,speed=6,swing=0,loop_bar=loop_bar,arr=dict(bars=max(len(l) for l in lanes),lanes=out,loops=loops))
def bars(*parts):
    # bars("A",4,"B",2) -> ["A","A","A","A","B","B"]
    out=[]
    for i in range(0,len(parts),2): out+=[parts[i]]*parts[i+1]
    return out

FONT=[]
import re
FONT=[int(v,16) for v in re.findall(r'\$([0-9a-f]{2})',open(os.path.join(ENGINE_DIR,'font.inc')).read())]
# draws text s into the pixel list px at (x, y) in colour c with the engine's 8 x 8 font (font.inc)
def text(px,s,x,y,c):
    for i,ch in enumerate(s.upper()):
        o=ord(ch)
        if o<32 or o>95: o=32
        for r in range(8):
            b=FONT[(o-32)*8+r]
            for k in range(8):
                if b&(128>>k):
                    xx=x+i*8+k; yy=y+r
                    if 0<=xx<W and 0<=yy<H: px[yy*W+xx]=c

# a new actor dict with the .adam field names; anim / rate / moving = the old two-frame animation
def actor(name,sprite,role,speed,x,y,anim=-1,rate=8,moving=False,vis=True,left=False,up=False):
    return dict(name=name,sprite=sprite,role=role,speed=speed,x=x,y=y,visible=vis,start_left=left,start_up=up,anim_sprite=anim,anim_rate=rate,anim_moving=moving,from_level=1,faster_every=0)
# a rule dict: WHEN when (a, b, n), DO act (target, value) - the numbers are listed in CLAUDE.md
def R(when=0,a=0,b=1,n=1,act=0,target=0,value=10): return dict(when=when,a=a,b=b,n=n,act=act,target=target,value=value,group=-1)

def merge_rules(p):
    # back-to-back rules with the same WHEN (and group) become one card with AND DO lines (up to 5 DOs)
    # (and the same IF lines)
    out=[]
    key=lambda r:(r['when'],r['a'],r['b'],r['n'],r['group'],json.dumps(r.get('ifs',[])))
    for r in p['rules']:
        r.setdefault('more',[])
        k=key(r)
        if out and key(out[-1])==k and len(out[-1]['more'])<4:
            out[-1]['more'].append(dict(act=r['act'],target=r['target'],value=r['value']))
        else: out.append(r)
    p['rules']=out

# sorts the rules into named Logic page groups (per example, else by WHEN); an example can
# give its own key function in p['_gk']
def auto_groups(p):
    names=p['actors']
    # the group name of rule r
    def key(r):
        if p['name']=="Gem Hunter":
            if r['when']==0 and r['b'] in (1,2,3,4): return "Hoppers hit the hero"
            if r['when']==0: return "Collecting gems"
            if r['when']==6: return "Jump sounds"
            return "Game and level flow"
        if p['name']=="Firefly Night" and r['when']==0:
            return "Catching fireflies" if names[r['b']]['name'].startswith("Firefly") else "Bats"
        if r['when']==0:
            tgt=names[r['b']]['name'] if r['b']<len(names) else "?"
            return names[r['a']]['name']+" touches "+tgt
        if r['when'] in (1,6): return "Controls and sounds"
        if r['when']==2: return "Timers"
        if r['when']==9: return "Sounds in view"
        if r['when']==10: return "Sword strikes"
        if r['when']==11 and names[r['a']]['role']==9: return "Shooting"
        if r['when'] in (11,12): return "Throwing"
        return "Game flow"
    if '_gk' in p: key=p.pop('_gk')            # the example's own groups (ex_shmup)
    order=[]; 
    for r in p['rules']:
        k=key(r)
        if k not in order: order.append(k)
    p['groups']=[dict(name=k,collapsed=False,enabled=True) for k in order]
    for r in p['rules']: r['group']=order.index(key(r))
    p['rules']=sorted(p['rules'],key=lambda r:r['group'])

# ---- animations (Animate page): each animated actor gets 3 or 4 frames per animation.
# Extra frames are made from the drawn ones with these small changes.
# moves the picture dx pixels right and dy down (empty rows / columns come in)
def tf_shift(rows,dx=0,dy=0):
    out=[]
    for y in range(24):
        sy=y-dy
        r=rows[sy] if 0<=sy<24 else "."*16
        if dx>0: r="."*dx+r[:16-dx]
        elif dx<0: r=r[-dx:]+"."*(-dx)
        out.append(r)
    return out
# turns the rows round left to right
def tf_hflip(rows): return [r[::-1] for r in rows]
def tf_flip_from(rows,y0): return rows[:y0]+[r[::-1] for r in rows[y0:]]   # legs / flame the other way
def tf_lean(rows,k):
    # leans the picture to the right: the top moves k pixels, the bottom stays
    out=[]
    for y,r in enumerate(rows):
        d=round(k*(23-y)/23)
        out.append(("."*d+r)[:16] if d>0 else r)
    return out
# the rows with row y replaced by new
def tf_row(rows,y,new): return rows[:y]+[new]+rows[y+1:]

def animate(p,prefix,specs):
    """specs: {actor index: dict(anims={0..22: (frames, rate, mode)}, flip=bool, dirs=bool)}
    frames are art names or row lists; new pictures go in the next free sprite slots
    with the colours of the actor's own sprite"""
    slots={}
    # the sprite slot of frame fr: an int already is one; an art name or row list gets a new slot once per key
    def slot_for(fr,cols,name):
        if isinstance(fr,int): return fr
        key=fr if isinstance(fr,str) else prefix+name
        if key in slots: return slots[key]
        rows=art.A[fr] if isinstance(fr,str) else fr
        for i,s in enumerate(p['sprites']):
            if s['name'].startswith('Sprite ') and not any(s['px']):
                break
        else:
            i=len(p['sprites']); p['sprites'].append(dict(name="",px=[0]*384,cols=cols))
        p['sprites'][i]=dict(name=name,px=[int(c) if c in '123' else 0 for r in rows for c in r],cols=list(cols))
        slots[key]=i; return i
    for ai,sp in specs.items():
        a=p['actors'][ai]
        cols=p['sprites'][a['sprite']]['cols']
        anims=[dict(frames=[],rate=8,mode=0) for _ in range(max([21]+[k+1 for k in sp['anims']]))]   # 21, 23 with Hit / Die
        for k,(frames,rate,mode) in sp['anims'].items():
            fl=[]
            for j,fr in enumerate(frames):
                if isinstance(fr,tuple): nm,rows=fr; fl.append(slot_for(rows,cols,nm))
                else: fl.append(slot_for(fr,cols,fr))
            anims[k]=dict(frames=fl,rate=rate,mode=mode)
        a['anims']=anims; a['anim_flip']=sp.get('flip',False); a['anim_dirs']=sp.get('dirs',False)
        if a['role']!=7: a['anim_sprite']=-1
    for i,s in enumerate(p['sprites']):
        if not s['name']: s['name']="Frame %d"%(i+1)

# the .adam project dict (the fields project_from_loaded in scr_project reads), with defaults.
# sprites = [(name, art name, 3 colours)], sky = [top, middle, bottom, middle line].
# In the A1200 pass the in-between colours dmix / skymix made go into the palette (depth 7).
def make_project(name,pal16,img,sprites,actors,rules,sky,hud_col=1,msg_col=14,lives=3,over="GAME OVER - PRESS FIRE",win="YOU WIN! - PRESS FIRE",sfx=None,songs=None):
    pal=palette_default(); pal[:16]=pal16
    depth=4; machine="A500_600"
    if AGA['on']:
        # resolve the in-between colours in the order they were made (a blend can use an earlier one)
        for i,(a,b,k) in enumerate(AGA['order']):
            t=k/AGA['steps']; ca=pal[a]; cb=pal[b]
            pal[16+i]=sum(int(round(((ca>>sh)&255)*(1-t)+((cb>>sh)&255)*t))<<sh for sh in (16,8,0))
        depth=7; machine="A1200"
    pixels=list(img.getdata())
    if AGA['on'] and AGA['sky']:
        # the sky blends go after the in-between colours, one number per colour made
        cols=[]; num=[]
        for (c,ly,t) in AGA['sky']:
            v=rgb_mix(pal[c],sky_rgb(sky,ly),t)
            if v not in cols: cols.append(v)
            num.append(cols.index(v))
        base=16+len(AGA['order'])
        assert base+len(cols)<=AGA.get('max',128), "%s: too many A1200 colours"%name
        for k,v in enumerate(cols): pal[base+k]=v
        pixels=[base+num[v-SKY_PH] if v>=SKY_PH else v for v in pixels]
        print('%s a1200: %d blends + %d sky blends'%(name,len(AGA['order']),len(cols)))
    spr=[]
    for i in range(32):
        if i<len(sprites):
            n,a,cols=sprites[i]; spr.append(dict(name=n,px=art.px(a),cols=cols))
        else: spr.append(dict(name="Sprite %d"%(i+1),px=[0]*384,cols=[0xffdd33,0xdd3322,0xffffff]))
    return dict(version=1,name=name,machine=machine,depth=depth,pal=pal,pixels=pixels,sprites=spr,actors=actors,rules=rules,
                sfx=sfx or sfx_list(),lives=lives,show_score=True,show_lives=True,hud_row=0,hud_colour=hud_col,msg_colour=msg_col,
                over_text=over,win_text=win,solid=[0]*128,levels_on=False,levels=[],terrain_cols=[10,9,11,12],goal_on=False,goal=20,goal_label='GEMS',title_on=False,title1=name.upper(),title2='PRESS FIRE TO START',lev_text='LEVEL',sky_on=True,sky_top=sky[0],sky_mid=sky[1],sky_bot=sky[2],sky_mid_y=sky[3],
                songs=songs or [],level_song=[-1]*10,ui=ui_default())

def ui_default():
    # the custom HUD is off: the standard one (scr_ws_ui.gml ui_new)
    return dict(on=False,bottom=False,rows=1,frame_on=True,style="Metal",frame=[0]*576,font_style=0,font=[],fields=[])

def dress_ui(p,style,font_style,rows,fields,bottom=False):
    # ADAM Pro custom HUD: a 9-slice panel in the game's own colours, a font style and the fields.
    # fields: (type, label, col, row, colour rgb, shadow rgb or None, digits[, item (type 7)])
    import ui_ref
    ncol=1<<p['depth']
    ui_ref.CYCLING=cycling(p)|set(p.get('_avoid',()))     # (Torchlight: the cave's colours, dark at first)
    near=lambda c: ui_ref.pal_nearest(p['pal'],c,ncol)
    fl=[dict(type=f[0],label=f[1],col=f[2],row=f[3],colour=near(f[4]),shadow=(near(f[5]) if f[5] is not None else -1),digits=f[6],
             **({'item':f[7]} if len(f)>7 else {})) for f in fields]
    p['ui']=dict(on=True,bottom=bottom,rows=rows,frame_on=True,style=style,frame=ui_ref.frame_preset(style,p['pal'],ncol),font_style=font_style,font=[],fields=fl)

# a blank 320 x 256 picture of colour numbers
def canvas(): return Image.new('P',(W,H),0)

# ordered (Bayer 8 x 8) dithering - the same matrix as global.BAYER8 in ADAM
BAYER8=[0,32,8,40,2,34,10,42, 48,16,56,24,50,18,58,26, 12,44,4,36,14,46,6,38, 60,28,52,20,62,30,54,22,
        3,35,11,43,1,33,9,41, 51,19,59,27,49,17,57,25, 15,47,7,39,13,45,5,37, 63,31,55,23,61,29,53,21]
# the Bayer threshold 0..63 at (x, y)
def bayer(x,y): return BAYER8[(y&7)*8+(x&7)]
# A1200 versions: the same pictures, but each dithered blend between two backdrop colours
# becomes a real in-between colour (16..127), so gradients are smooth and the 16 base
# colours keep their numbers. Blends with colour 0 (the copper sky) stay dithered.
AGA={'on':False,'steps':16,'keys':{},'order':[],'sky':[]}
SKY_PH=128                                   # sky blend placeholders 128.. until make_project numbers them
# starts the A1200 pass: dmix / skymix now hand out in-between colours
def aga_begin():
    AGA.update(on=True,keys={},order=[],sky=[])
# back to the A500/600 pass (plain dithering)
def aga_end():
    AGA['on']=False
# colour numbers still free for in-between colours (AGA['max'] 128; ex_shmup.aga_cap sets 64)
def aga_free():
    return AGA.get('max',128)-16-len(AGA['order'])-len(AGA['sky'])
def dmix(a,b,t,x,y):
    # colour a at t=0 to colour b at t=1, dithered (A1200: an in-between colour)
    if AGA['on'] and a!=b and a!=0 and b!=0:
        n=AGA['steps']; k=int(round(max(0.0,min(1.0,t))*n))
        if k<=0: return a
        if k>=n: return b
        key=(a,b,k)
        if key in AGA['keys']: return AGA['keys'][key]
        if (b,a,n-k) in AGA['keys']: return AGA['keys'][(b,a,n-k)]
        if aga_free()>0:
            i=16+len(AGA['order']); AGA['keys'][key]=i; AGA['order'].append(key); return i
    return b if (bayer(x,y)+0.5)/64<t else a
def skymix(c,t,x,y,steps=6,band=16):
    # colour c at t=0 fading into the copper sky (colour 0) at t=1, dithered. A1200: the sky
    # colour of its band of lines mixed in (steps-1 colours a band, no dither) - only for still
    # pictures, as the sky stays put on the screen
    if AGA['on'] and c!=0:
        k=min(steps-1,int(max(0.0,min(1.0,t))*steps))
        if k<=0: return c
        key=(c,(y//band)*band+band//2,k/steps)
        if key in AGA['sky']: return SKY_PH+AGA['sky'].index(key)
        if aga_free()>0:
            AGA['sky'].append(key); return SKY_PH+len(AGA['sky'])-1
    return dmix(c,0,t,x,y)
def sky_rgb(sky,y):
    # the copper sky's colour on line y (top, middle, bottom, middle line)
    a,b,t=sky[0],sky[1],y/sky[3]
    if y>sky[3]: a,b,t=sky[1],sky[2],(y-sky[3])/(255-sky[3])
    return rgb_mix(a,b,t)
# $RRGGBB a at t=0 to b at t=1
def rgb_mix(a,b,t):
    return sum(int(round(((a>>s)&255)*(1-t)+((b>>s)&255)*t))<<s for s in (16,8,0))
def ramp(cols,t,x,y):
    # dithered gradient through a list of palette colours, t 0..1
    t=max(0.0,min(1.0,t)); pos=t*(len(cols)-1); k=min(int(pos),len(cols)-2)
    return dmix(cols[k],cols[k+1],pos-k,x,y)

# a level's 320 hill heights (100..240) from three sine waves; the random numbers (an LCG)
# must stay the same as terrain_generate in scr_levels.gml
def terrain(seed, hilly, base):
    st=[seed & 0x7fffffff]
    # the next random number, 0..1
    def rnd():
        st[0]=(st[0]*1103515245+12345) % 2147483648
        return st[0]/2147483648
    freqs=[(45,70),(20,30),(9,14)]; amps=[14,7,3]
    terms=[]
    for k in range(3):
        f=1.0/(freqs[k][0]+rnd()*(freqs[k][1]-freqs[k][0])); ph=rnd()*6.283185307179586
        terms.append((f,ph,amps[k]*hilly/100.0))
    out=[]
    for x in range(320):
        y=base
        for f,ph,a in terms: y+=math.sin(x*f+ph)*a
        out.append(max(100,min(240,math.floor(y+0.5))))
    return out

# ------------------------------------------------------------------ GEM HUNTER
def gem_hunter():
    pal=[0x000000,0xffffff,0x1c4f9c,0xffb040,0x4a3a78,0x8a7ab8,0xe0e0ff,0xfff0b0,0x1e5a2a,0x3f9a2e,0x8adc4a,0x6a4426,0xb07a45,0xdd3322,0xffdd33,0x2e6e3a]
    im=canvas(); d=ImageDraw.Draw(im); P=im.load()
    # sun: pale core, orange rim, then a dithered glow fading into the copper sky (colour 0)
    sx,sy=228,92
    for y in range(40,150):
        for x in range(170,290):
            r=math.hypot(x-sx,y-sy)
            if r<=20: P[x,y]=7
            elif r<=27: P[x,y]=dmix(7,3,(r-20)/7,x,y)
            elif r<=44: P[x,y]=skymix(3,(r-27)/17,x,y)
    # the mountain ridge's top at column x
    def ridge(x): return int(130-abs(((x+40)%110)-55)*1.1-10*math.sin(x/17))
    for x in range(320):                                                     # far mountains, lit from the sun
        y=ridge(x); lit=(x+40)%110<55                                        # faces sloping down to the right face the sun
        for yy in range(y,256):
            dep=(yy-y)/45
            if lit: c=ramp([5,4],dep,x,yy)
            else: c=4 if yy-y>2 else dmix(5,4,0.75,x,yy)                    # shadow side, a glint on the ridge
            if y<96 and yy-y<7: c=dmix(6,c,(yy-y)/7,x,yy)                    # snow caps, melting into the rock
            P[x,yy]=c
    # the green hills' top at column x
    def hill(x): return int(150+math.sin(x/23)*8+math.sin(x/9)*3)
    for x in range(320):                                                     # distant green hills, darker further down
        y=hill(x)
        for yy in range(y,256): P[x,yy]=dmix(10,15,0.5,x,yy) if yy-y<2 else ramp([15,8],(yy-y-2)/38,x,yy)
    rnd=random.Random(3)
    for t in range(12):                                                      # far trees, a lit edge on the sun side
        x=rnd.randint(8,310); base=hill(x)+3
        d.polygon([(x,base-12),(x-4,base),(x+4,base)],fill=8)
        for yy in range(base-11,base+1):
            hw=(yy-(base-12))*4//12
            if hw>0: P[x+hw,yy]=dmix(8,15,0.5,x+hw,yy)
    d.rectangle([0,0,319,11],fill=2)
    hero_cols=[0xffd23a,0x3a2410,0xffffff]; hop_cols=[0xff5060,0x601020,0xffffff]; cloud_cols=[0xffffff,0xa8b8d0,0xd8e4f4]
    # round, shaded cast (gh_art: lit from the upper left, a dithered shadow, a shine)
    gh_stand,gh_walk,gh_idle,gh_jump,gh_fall=gh_art.hero_frames()
    art.A['gh_hero']=gh_stand; art.A['gh_hero2']=gh_walk[0]
    art.A['gh_hop']=gh_art.hopper(2); art.A['gh_hop2']=gh_art.hopper(0)
    art.A['gh_crate']=gh_art.crate(); crate_cols=[0xb07a45,0x3a2410,0xffd890]
    # the gem shares the hero's colour pair (gold), so 4 hoppers still fit the 8 hardware sprites
    sprites=[("Hero","gh_hero",hero_cols),("Hopper","gh_hop2",hop_cols),("Gem","gem",hero_cols),("Cloud","cloud",cloud_cols),
             ("Hero walk","gh_hero2",hero_cols),("Hopper squat","gh_hop",hop_cols),("Gem sparkle","gem2",hero_cols),("Cloud puff","cloud2",cloud_cols),
             ("Pop","pop",cloud_cols),("Pop big","pop2",cloud_cols),("Crate","gh_crate",crate_cols)]
    # a hopper (role 7) that comes in on level frm and gets faster every 3 levels
    def hop(name,x,frm,left=False):
        a=actor(name,1,7,1,x,120,5,10,left=left); a['from_level']=frm; a['faster_every']=3; return a
    actors=[actor("Hero",0,6,2,24,120,4,6,True),
            hop("Hopper A",170,1),hop("Hopper B",280,1,True),hop("Hopper C",120,2,True),hop("Hopper D",230,3),
            actor("Cloud",3,2,1,60,20,7,25),
            actor("Gem",2,8,1,60,30,6,12),
            actor("Pop",8,5,1,0,0,9,4,vis=False)]
    # a Solid crate (a BOB: the 8 sprites are taken) that drops onto the hills: walk into it,
    # jump onto it, bump your head under it
    crate=actor("Crate",10,8,1,96,120); crate['solid']=True; actors.append(crate)
    actors[0]['box_side']=3                      # the hero's collision box: its body and feet, not its arms
    rules=[]
    for b in (1,2,3,4):
        rules+=[R(b=b,act=1),R(b=b,act=2,value=4),R(b=b,act=2,value=6),
                R(b=b,act=14,target=7,value=0),R(b=b,act=15,target=7),
                R(b=b,act=4,target=0),R(b=b,act=16,target=0)]
    rules+=[R(b=6,act=0,value=10),R(b=6,act=2,value=0),R(b=6,act=17),R(b=6,act=14,target=6,value=5),
            R(when=6,a=0,act=2,value=3)]
    for b in (1,2,3,4): rules.append(R(when=6,a=b,act=2,value=1))
    rules+=[R(when=4,act=9),
            R(when=7,act=14,target=6,value=5),R(when=7,act=16,target=0),R(when=7,act=2,value=5)]
    sfx=sfx_list({0:dict(name="Gem",wave=2,pitch=80,sweep=10,len=6,atk=0,dec=5,sus=0,rel=4),
                  1:dict(name="Squidge",wave=1,pitch=12,sweep=5,len=6,atk=1,dec=4,sus=2,rel=3),
                  3:dict(name="Jump",wave=2,pitch=24,sweep=6,len=10,atk=0,dec=6,sus=2,rel=4),
                  4:dict(name="Pop",wave=3,pitch=90,sweep=-12,len=3,atk=0,dec=3,sus=0,rel=3),
                  5:dict(name="Get ready",wave=2,pitch=40,sweep=3,len=20,atk=2,dec=6,sus=8,rel=6),
                  6:dict(name="Ouch",wave=0,pitch=46,sweep=-1,len=26,atk=1,dec=8,sus=9,rel=7)})
    tune=song("Hilltop",125,[
        bars("Half time",2,"Rock beat",5,"Tom fill",1,"Rock beat",7,"Tom fill",1),
        bars("Root pulse",4,"Walking bass",4,"Root pulse",4,"Walking bass",4),
        bars("Long minor",2,"Minor to major",2,"Long minor",2,"Minor to major",2,"Long minor",2,"Minor to major",2,"Long minor",2,"Minor to major",2),
        bars("",4,"Hook one",1,"Hook two",1,"Hook one",1,"Hook two",1,"",4,"Hook one",1,"Hook two",1,"Hook one",1,"Hook two",1)],loop_bar=2)
    sky=[0x101848,0x5a6ac8,0xffa850,150]
    p=make_project("Gem Hunter",pal,im,sprites,actors,rules,sky,hud_col=1,msg_col=14,sfx=sfx,
                   win="CONGRATULATIONS! ALL 10 LEVELS DONE",songs=[tune])
    p['level_song']=[0]*10
    levels=[]
    for i in range(10):
        seed=1000+i*37; hilly=60+i*8
        levels.append(dict(seed=seed,hilly=hilly,base=200,heights=terrain(seed,hilly,200)))
    p.update(levels_on=True,levels=levels,terrain_cols=[10,9,11,12],goal_on=True,goal=20,goal_label="GEMS",
             title_on=True,title1="GEM HUNTER",title2="PRESS FIRE TO START",lev_text="LEVEL")
    if AGA['on']: scene(p,lambda: scenes.gem_hunter(sky),room=60)
    big=AGA['on']; w,h=(32,32) if big else (16,24)
    c=Cast(p)
    # the hero is a 16-colour hardware sprite, hoppers and gem have 3 colours a pair, the others are BOBs in
    # the backdrop's colours. On the A1200 everything is a BOB, the cast 32 x 32
    for grp,kind,cols in (('hero','hw16',None),('hopper','hw3',[0xee3344,0x550822,0xffffff]),('gem','hw3',[0xffbb22,0x884400,0xffffbb]),('cloud','bob',None),('pop','bob',None),('crate','bob',None)):
        c.group(grp,'bob' if big else kind,None if big else cols,2 if grp=='hopper' else 1)     # four hoppers: two pairs
    F=heroes.frames('explorer',big)
    idle,run,jump,fall=[c.seq('hero',w,h,"Hero "+k,F[k]) for k in ('idle','run','jump','fall')]
    H_=lambda **k: cast.hopper(big,**k)
    c.add('hopper',w,h,{"Hopper":H_(),"Hopper look":H_(look=1.2),"Hopper look back":H_(look=-1.2),"Hopper blink":H_(blink=True),"Hopper squat":H_(squat=2),
                        "Hopper crouch":H_(squat=1),"Hopper stretch":H_(stretch=1.2)})
    gems=c.seq('gem',16,24,"Gem",[cast.gem(False,k/6) for k in range(6)])
    clouds=c.seq('cloud',32 if big else 16,24,"Cloud",[cast.cloud(big,k) for k in (0,1)])
    pops=c.seq('pop',w,h,"Pop",[cast.pop(big,k) for k in range(4)])
    c.add('crate',16,24,{"Crate":cast.crate()})
    c.finish()
    c.wear(0,{0:([idle[0],idle[1],idle[2],idle[3]],14,0),1:(run,4,0),2:(jump,6,1),3:(fall,8,2)},box=(12,22) if big else (10,19),flip=True)
    c.wear((1,2,3,4),{0:(["Hopper","Hopper look","Hopper","Hopper look back","Hopper","Hopper blink"],14,0),2:(["Hopper crouch","Hopper stretch"],4,1)},
           box=(16,14) if big else (11,11),squat="Hopper squat")
    c.wear(5,{0:(clouds,25,2)},stand=False); c.wear(6,{0:(gems,5,0)}); c.wear(7,{0:(pops,4,1)},stand=False); c.wear(8,{0:(["Crate"],8,0)})
    return p

# ------------------------------------------------------------------ DEEP DIVE
def deep_dive():
    # the water moves by colour cycling (Backdrop page, Cycling tab): colours 4-7, light - mid - deep -
    # mid, so the run has no seam; the A1200 has 8 finer shades of the same at 112-119
    pal=[0x000000,0xffffff,0x204060,0xff9040,0xc8f4ff,0x80e0ff,0x48b4e8,0x80e0ff,0x506070,0x2f8f4a,0x6acc6a,0x8a7040,0xd8c070,0xe04060,0xffe060,0xa0a8b0]
    im=canvas(); d=ImageDraw.Draw(im); P=im.load()
    AGA['max']=112
    # the water's colour number for a place along the run (1 = once round it)
    def wat(t):
        if AGA['on']: return 112+int(t*8)%8
        return 4+int(t*4)%4
    # surface ripples that run along it, with a dithered shimmer under them
    for x in range(320):
        y=14+round(math.sin(x/9)*2)
        for yy in range(12,y+1): P[x,yy]=wat((x+3*(yy-12))/32)
        for yy in range(y+1,y+7):
            if AGA['on']: P[x,yy]=skymix(5,(yy-y)/7,x,yy)
            elif (bayer(x,yy)+0.5)/64>=(yy-y)/7: P[x,yy]=wat((x+3*(yy-12))/32)
    # light rays: slanted beams that fade out with depth (pattern dither over the copper water);
    # the light runs down them
    for k in range(5):
        x0=30+k*70
        for y in range(16,180):
            w=3+y//30; xs=x0+y//6
            for x in range(xs,min(320,xs+w)):
                edge=min(x-xs+1,xs+w-x)/2.5                                  # soft sides
                a=min(1,edge)*0.5*(1-(y-16)/164)
                if AGA['on']:                                                # A1200: the beam's colour, no dither
                    if a<1/12: continue
                    if P[x,y]==0: P[x,y]=skymix(5,1-a,x,y)
                elif (bayer(x,y)+0.5)/64<a: P[x,y]=wat(y/24)
    # sand dunes: a lit crest blending down into darker sand
    for x in range(320):
        y=212+round(math.sin(x/29)*8+math.sin(x/11)*3)
        for yy in range(y,256): P[x,yy]=ramp([12,11],(yy-y)/9,x,yy)
    for i in range(160):
        rnd=random.Random(i)
        x=rnd.randint(0,319); y=rnd.randint(222,254); im.putpixel((x,y),12)
    # rocks, lit from above
    for (x,y,r) in [(40,214,18),(270,210,22),(150,222,12)]:
        ry=r/1.4
        for yy in range(int(y-ry),int(y+ry)+1):
            for xx in range(x-r,x+r+1):
                u=(xx-x)/r; v=(yy-y)/ry
                if u*u+v*v<=1 and 0<=xx<W: P[xx,yy]=ramp([15,8,2],(u+v)*0.45+0.5,xx,yy)
    # seaweed
    for k,x0 in enumerate([18,70,95,190,230,300]):
        top=150+(k*13)%40
        for y in range(top,222):
            x=x0+round(math.sin(y/8+k)*3)
            d.line([(x,y),(x+2,y)],fill=9 if (y//6)%2 else 10)
    # coral
    for (x,y) in [(120,214),(205,212),(258,190)]:
        for a in range(-60,61,30):
            ex=x+round(math.sin(math.radians(a))*16); ey=y-round(math.cos(math.radians(a))*20)
            d.line([(x,y),(ex,ey)],fill=13,width=3); d.ellipse([ex-3,ey-3,ex+3,ey+3],fill=3)
    # bubbles: a glint goes round each
    rnd=random.Random(7)
    for i in range(18):
        x=rnd.randint(10,310); y=rnd.randint(30,190); r=rnd.randint(2,5)
        ring=Image.new('1',(W,H)); ImageDraw.Draw(ring).ellipse([x-r,y-r,x+r,y+r],outline=1); R1=ring.load()
        for yy in range(y-r,y+r+1):
            for xx in range(x-r,x+r+1):
                if R1[xx,yy]: P[xx,yy]=wat(math.atan2(yy-y,xx-x)/math.tau+0.5)
    d.rectangle([0,0,319,11],fill=2)
    px=list(im.getdata()); text(px,"FIND THE PEARLS - MIND THE SHARK",28,246,1); im.putdata(px)
    diver=[0xffcc30,0x203040,0xc8f4ff]; jelly=[0xff80c0,0x8a1a5a,0xffd0f0]; shark=[0x000000,0x6a7a8a,0xe0e8f0]; pearl=[0xf0d8ec,0x8a5a8a,0xffffff]
    sprites=[("Diver","diver",diver),("Jellyfish","jelly",jelly),("Shark","shark",shark),("Pearl","pearl",pearl),
             ("Diver kick","diver2",diver),("Jelly swim","jelly2",jelly),("Shark tail","shark2",shark),("Pearl shine","pearl2",pearl)]
    actors=[actor("Diver",0,0,2,150,110,4,7,True),actor("Jelly 1",1,3,1,70,40,5,12,up=False),actor("Jelly 2",1,3,1,240,150,5,12,up=True),
            actor("Shark",2,2,2,10,175,6,6),actor("Pearl",3,5,1,200,120,7,10),actor("Pearl 2",3,5,1,40,90,7,14)]
    rules=[R(b=1,act=1),R(b=1,act=4,target=0),R(b=1,act=2,value=4),R(b=1,act=3),
           R(b=2,act=1),R(b=2,act=4,target=0),R(b=2,act=2,value=4),R(b=2,act=3),
           R(b=3,act=1),R(b=3,act=4,target=0),R(b=3,act=2,value=2),R(b=3,act=3),
           R(b=4,act=0,value=25),R(b=4,act=5,target=4),R(b=4,act=2,value=0),
           R(b=5,act=0,value=25),R(b=5,act=5,target=5),R(b=5,act=2,value=0),
           R(when=1,act=2,value=7),R(when=2,n=15,act=11,target=3),R(when=3,n=300,act=10),R(when=4,act=9),R(when=5,act=2,value=5),
           R(when=5,act=18,value=0)]
    sfx=sfx_list({7:dict(name="Bubble",wave=0,pitch=70,sweep=5,len=6,atk=0,dec=4,sus=0,rel=3)})
    tune=song("Undertow",100,[
        bars("Half time",16),
        bars("",2,"Offbeat bass",14),
        bars("Long minor",4,"Minor to major",4,"Long minor",4,"Minor to major",4),
        bars("",4,"Long notes",4,"Hook two",2,"Long notes",2,"Hook two",2,"Long notes",2)])
    sky=[0x70d8f0,0x1868a8,0x021028,95]
    p=make_project("Deep Dive",pal,im,sprites,actors,rules,sky,sfx=sfx,msg_col=14,
                        win="YOU FOUND THEM ALL!",over="OUT OF AIR - PRESS FIRE",songs=[tune])
    AGA['max']=128
    p['cycles']=[{'from':4,'to':7,'rate':8,'back':False}]
    if AGA['on']:
        for k in range(8):                  # 4, 5, 6 and 7 with a shade between each two
            p['pal'][112+k]=rgb_mix(pal[4+k//2],pal[4+(k//2+1)%4],(k%2)/2)
        p['cycles']=[{'from':112,'to':119,'rate':4,'back':False}]
    if AGA['on']:                           # the painted reef, with the moving water still on top of it
        scene(p,lambda: scenes.deep_dive(sky),room=52,captions=[("FIND THE PEARLS - MIND THE SHARK",28,246,1)],keep=lambda v: 112<=v<=119)
    big=AGA['on']; w,h=(32,32) if big else (16,24)
    c=Cast(p)
    for grp,kind in (('diver','hw16'),('jelly','hw16'),('pearl','hw3'),('shark','bob')): c.group(grp,'bob' if big else kind,None if big or grp!='pearl' else [0xe88898,0x602040,0xffffff])
    kick,rest=heroes.diver_frames(big)
    rest=c.seq('diver',w,h,"Diver float",rest); kick=c.seq('diver',w,h,"Diver kick",kick)
    jelly=c.seq('jelly',w,h,"Jellyfish",[cast.jelly(big,k/6) for k in range(6)])
    shark=c.seq('shark',32,16,"Shark",[cast.shark(k/6) for k in range(6)])
    pearl=c.seq('pearl',w,h,"Pearl",[cast.pearl(big,k/6) for k in range(6)])
    c.finish()
    c.wear(0,{0:(rest,14,2),1:(kick,5,0)},box=(12,20) if big else (8,15),stand=False,flip=True)
    c.wear((1,2),{0:(jelly,8,0)},box=(16,18) if big else (10,12),stand=False)
    c.wear(3,{0:(shark,5,0)},box=(24,9),stand=False,flip=True)
    c.wear((4,5),{0:(pearl,7,0)},box=(18,16) if big else None,stand=False)
    return p

# ------------------------------------------------------------------ STAR CATCHER
def star_catcher():
    pal=[0x000000,0xffffff,0x182848,0xff8030,0x403850,0x8070a0,0xc0c8ff,0x90a0ff,0x2a1840,0x6a3a8a,0xb070e0,0x6a4030,0xc08050,0xe05040,0xffe070,0x9098a8]
    im=canvas(); d=ImageDraw.Draw(im); P=im.load()
    rnd=random.Random(11)
    # nebula: soft dithered clouds over the copper sky, brightest in the middle
    for y in range(14,220):
        for x in range(0,230):
            u=(x-90)/100; v=(y-112)/42
            t=1-math.sqrt(u*u+v*v)
            t+=0.18*math.sin(x/9+y/13)*math.sin(y/7-x/23)                    # wisps
            if t>0:
                if AGA['on'] and t*1.25*3<1: P[x,y]=skymix(8,1-t*1.25*3,x,y,3,128)   # A1200: its edge melts into the sky
                else: P[x,y]=ramp([0,8,9,10],t*1.25,x,y)
    for i in range(220):
        x=rnd.randint(0,319); y=rnd.randint(14,255); c=rnd.choice([1,15,15,6,14])
        im.putpixel((x,y),c)
        if rnd.random()<0.08:
            for dx,dy in((1,0),(-1,0),(0,1),(0,-1)):
                if 0<=x+dx<W and 0<=y+dy<H: im.putpixel((x+dx,y+dy),15)
    # planet: banded, lit from the top left, dithered into shadow
    cx,cy,r=250,215,70
    L=(-0.55,-0.6,0.58); ln=math.sqrt(sum(c*c for c in L)); L=[c/ln for c in L]
    for y in range(cy-r,min(H,cy+r)):
        for x in range(cx-r,min(W,cx+r)):
            u=(x-cx)/r; v=(y-cy)/r
            if u*u+v*v>1: continue
            w=math.sqrt(max(0.0,1-u*u-v*v))
            lum=u*L[0]+v*L[1]+w*L[2]
            band=[12,3,11][int((v*r+r)//9)%3]
            P[x,y]=ramp([band,4,2],(0.55-lum)/0.75,x,y)
    for a in range(200,341):                                                 # rings, dithered as they go behind
        for th in (0,1):
            t=math.radians(a); x=int(cx+math.cos(t)*110); y=int(cy+math.sin(t)*(22-th))
            if 0<=x<W and 0<=y<H: P[x,y]=dmix(7,15,abs(a-270)/70,x,y)
    # moon with a dithered terminator
    for y in range(26,66):
        for x in range(26,70):
            if (x-46)**2+(y-46)**2<=16*16:
                k=math.hypot(x-56,y-42)/16                                   # distance from the dark disc
                if k>1: P[x,y]=15
                elif k>0.7:
                    if AGA['on']: P[x,y]=skymix(15,1-(k-0.7)/0.3,x,y,3,64)
                    else: P[x,y]=dmix(0,15,(k-0.7)/0.3,x,y)
    d.ellipse([34,44,40,50],fill=4)
    d.rectangle([0,0,319,11],fill=2)
    ship=[0xe8e8f0,0x3050a0,0xff9020]; rock=[0x9a7a5a,0x4a3a2a,0xc0a080]; ufo=[0x60e060,0x206030,0xb0ffb0]; star=[0xffe040,0xc08000,0xffffff]
    # the two lasers share a colour pair each with the star and the rocket (8 hardware sprites, no clashes):
    # a white core with a warm edge in either set of colours
    bolt=lambda core,edge: ["................"]*6+[".......%s%s......."%(core,core)]+["......%s%s%s%s......"%(edge,core,core,edge)]*8+[".......%s%s......."%(core,core)]+["................"]*8
    art.A['sc_laser']=bolt('3','1'); art.A['sc_laser2']=bolt('1','3')
    art.A['sc_bomb']=["................"]*8+[".......22.......",".....211112.....","....21133112....","....21333312....",
                      "....21333312....","....21133112....",".....211112.....",".......22......."]+["................"]*8
    sprites=[("Rocket","ship",ship),("Asteroid","rock",rock),("UFO","ufo",ufo),("Star","star",star),
             ("Rocket flame","ship2",ship),("Asteroid spin","rock2",rock),("UFO lights","ufo2",ufo),("Star twinkle","star2",star),
             ("Laser","sc_laser",star),("Laser B","sc_laser2",ship),("Bomb","sc_bomb",ufo)]
    # a Shot actor (role 9), hidden until a DO 22 rule fires it; aim = A_UP
    def shot(name,spr,speed,aim):
        a=actor(name,spr,9,speed,0,0,vis=False); a['aim']=aim; return a
    # 4 and 5 are the laser and its rapid-fire copy (Shot actors in a row); the star waits, hidden, until
    # something is shot, then drops from it (a Faller); the UFO cruises along the top and its bomb flies at the rocket
    actors=[actor("Rocket",0,0,3,150,200,4,4),actor("Asteroid 1",1,1,1,40,40,5,16,left=False,up=False),actor("Asteroid 2",1,1,2,260,100,5,16,left=True,up=True),
            actor("UFO",2,2,1,10,20,6,12),shot("Laser",8,8,1),shot("Laser 2",9,8,1),
            actor("Star",3,8,1,160,90,7,10,vis=False),shot("Bomb",10,2,5)]
    rules=[]
    for b in (1,2):                                                          # an asteroid hits the rocket
        rules+=[R(b=b,act=1),R(b=b,act=4,target=0),R(b=b,act=2,value=2),R(b=b,act=3),R(b=b,act=16,target=0)]
    rules+=[R(b=3,act=1),R(b=3,act=4,target=0),R(b=3,act=4,target=3),R(b=3,act=2,value=6),R(b=3,act=16,target=0)]
    rules+=[R(b=6,act=0,value=10),R(b=6,act=6,target=6),R(b=6,act=2,value=0)]     # catch the star
    for b in (1,2):                                                          # shoot an asteroid: it drops a star
        rules+=[R(when=11,a=4,b=b,act=0,value=5),R(when=11,a=4,b=b,act=14,target=6,value=b),R(when=11,a=4,b=b,act=7,target=6),
                R(when=11,a=4,b=b,act=5,target=b),R(when=11,a=4,b=b,act=2,value=2)]
    rules+=[R(when=11,a=4,b=3,act=0,value=25),R(when=11,a=4,b=3,act=14,target=6,value=3),R(when=11,a=4,b=3,act=7,target=6),
            R(when=11,a=4,b=3,act=4,target=3),R(when=11,a=4,b=3,act=2,value=2)]
    rules+=[R(when=11,a=7,b=0,act=1),R(when=11,a=7,b=0,act=4,target=0),R(when=11,a=7,b=0,act=3),
            R(when=11,a=7,b=0,act=2,value=6),R(when=11,a=7,b=0,act=16,target=0)]     # the UFO's bomb hits
    rules+=[R(when=1,act=22,target=4,value=0),R(when=1,act=2,value=1),
            R(when=9,a=3,n=4,act=22,target=7,value=3),
            R(when=2,n=20,act=11,target=3),R(when=3,n=250,act=10),R(when=4,act=9),R(when=5,act=2,value=5),
            R(when=5,act=18,value=0)]
    tune=song("Orbit",130,[
        bars("Four on the floor",7,"Tom fill",1,"Four on the floor",7,"Tom fill",1),
        bars("Octave bounce",16),
        bars("Rising chords",16),
        bars("",4,"Arp up",2,"Arp down",2,"Arp up",2,"Arp down",2,"Arp up",2,"Arp down",2)])
    sky=[0x000000,0x1a0838,0x0a1840,140]
    p=make_project("Star Catcher",pal,im,sprites,actors,rules,sky,msg_col=14,
                        win="GALAXY SAVED! - PRESS FIRE",over="SHIP LOST - PRESS FIRE",songs=[tune])
    p['hud_keep']=True                      # the asteroids turn round under the score
    if AGA['on']: scene(p,lambda: scenes.star_catcher(sky),room=66)
    big=AGA['on']; w,h=(32,32) if big else (16,24)
    c=Cast(p)
    # A500 / 600: the rocket and the UFO have 16 colours, the lasers and the rocks 3 a pair, star and bomb are BOBs
    for grp,kind in (('rocket','hw16'),('ufo','hw16'),('rock','hw3'),('laser','hw3'),('gold','bob'),('bomb','bob')):
        c.group(grp,'bob' if big else kind,None if big else {'rock':[0xaa7750,0x442a1a,0xeebb88],'laser':[0x33bbff,0x1144aa,0xffffff]}.get(grp))
    fly=c.seq('rocket',w,h,"Rocket",[cast.rocket(big,k) for k in (1,2,3)])
    glide=c.seq('rocket',w,h,"Rocket glide",[cast.rocket(big,0)]); veer=c.seq('rocket',w,h,"Rocket veer",[cast.rocket(big,1+k%2,k+1) for k in range(3)])
    rock=c.seq('rock',w,h,"Asteroid",[cast.asteroid(big,k/6,r=11 if big else 13) for k in range(6)])
    ufo=c.seq('ufo',w,h,"UFO",[cast.ufo(big,k/4) for k in range(4)])
    star=c.seq('gold',w,h,"Star",[cast.star(big,k/6) for k in range(6)])
    bomb=c.seq('bomb',16,24,"Bomb",[cast.bomb(True,k/3) for k in range(3)])
    bolt=c.seq('laser',16,24,"Laser",[cast.bolt(True,k) for k in (0,2)])
    c.finish()
    c.wear(0,{0:(fly,4,0),4:(fly,4,0),8:(glide,6,0),6:(veer,4,1)},box=(12,20) if big else (8,13),stand=False,flip=True,dirs=True)
    c.wear((1,2),{0:(rock,11,0)},box=(16,18) if big else (12,13),stand=False)
    c.wear(3,{0:(ufo,7,0)},box=(20,13) if big else None,stand=False)
    c.wear((4,5),{0:(bolt,3,0)},stand=False); c.wear(6,{0:(star,6,0)},box=(18,18) if big else None,stand=False); c.wear(7,{0:(bomb,4,0)},stand=False)
    return p

# ------------------------------------------------------------------ DODGE BALL
def dodge_ball():
    pal=[0x000000,0xffffff,0x200040,0xff9020,0x180828,0x301850,0xff40c0,0x40e0ff,0x101830,0x2a2a60,0x6060c0,0x402060,0x8040a0,0xff3040,0xfff060,0x9090b0]
    im=canvas(); d=ImageDraw.Draw(im); P=im.load()
    # skyline, glowing from the street below
    rnd=random.Random(5)
    x=0
    while x<320:
        w=rnd.randint(14,30); h=rnd.randint(20,70)
        for yy in range(128-h,129):
            for xx in range(x,min(320,x+w-1)): P[xx,yy]=ramp([4,5,11],(yy-(128-h))/max(1,h),xx,yy)
        for wy in range(128-h+4,126,6):
            for wx in range(x+3,x+w-4,5):
                if rnd.random()<0.35: d.rectangle([wx,wy,wx+1,wy+2],fill=14)
        x+=w
    # floor: neon glow at the horizon fading into the dark, then the perspective grid
    for yy in range(128,256):
        for xx in range(320): P[xx,yy]=ramp([11,5,4],(yy-128)/70,xx,yy)
    for i in range(-20,21):
        d.line([(160,118),(160+i*40,256)],fill=12)
    yy=130; k=2
    while yy<256:
        d.line([(0,int(yy)),(319,int(yy))],fill=12); yy+=k; k*=1.35
    d.line([(0,128),(319,128)],fill=6,width=2)
    # neon frame
    d.rectangle([2,14,317,253],outline=6); d.rectangle([4,16,315,251],outline=7)
    d.rectangle([0,0,319,11],fill=2)
    px=list(im.getdata()); text(px,"DODGE THE BALLS!",96,40,1); im.putdata(px)
    blob=[0x40e0ff,0x103060,0xffffff]; red=[0xff3040,0x601020,0xffc0c0]; yel=[0xffe040,0x806000,0xffffff]; gem=[0xff40ff,0x601060,0xffffff]
    sprites=[("Player","blob",blob),("Red ball","ball",red),("Yellow ball","ball",yel),("Bonus","gem",gem),
             ("Player squash","blob2",blob),("Red ball spin","ball2",red),("Yellow ball spin","ball2",yel),("Bonus sparkle","gem2",gem)]
    actors=[actor("Player",0,0,3,150,180,4,8,True),actor("Red 1",1,1,2,30,30,5,8),actor("Red 2",1,1,2,270,40,5,8,left=True),
            actor("Yellow 1",2,1,1,60,200,6,8,up=True),actor("Yellow 2",2,1,1,240,190,6,8,left=True,up=True),actor("Bonus",3,5,1,160,100,7,10)]
    rules=[]
    for b in (1,2,3,4):                                                      # a hit: a life, back home, and a moment's safety
        rules+=[R(b=b,act=1),R(b=b,act=4,target=0),R(b=b,act=2,value=2),R(b=b,act=3),R(b=b,act=16,target=0)]
    rules+=[R(b=5,act=0,value=50),R(b=5,act=5,target=5),R(b=5,act=2,value=5),
            R(when=2,n=1,act=0,value=1),R(when=2,n=8,act=11,target=1),R(when=2,n=12,act=11,target=3),
            R(when=2,n=16,act=11,target=2),R(when=3,n=300,act=10),R(when=4,act=9),R(when=5,act=2,value=5),
            R(when=5,act=18,value=0)]
    tune=song("Neon",140,[
        bars("Breakbeat",3,"Disco claps",1,"Breakbeat",3,"Disco claps",1,"Breakbeat",3,"Disco claps",1,"Breakbeat",3,"Tom fill",1),
        bars("Acid line",16),
        bars("Offbeat skank",16),
        bars("",8,"Trill",2,"Hook two",2,"Trill",2,"Hook two",2)])
    sky=[0x300050,0xb02090,0xffa040,118]
    p=make_project("Dodge Ball",pal,im,sprites,actors,rules,sky,msg_col=14,
                        win="CHAMPION! - PRESS FIRE",over="KNOCKED OUT - PRESS FIRE",songs=[tune])
    p['hud_keep']=True                      # the balls turn round under the score
    if AGA['on']: scene(p,lambda: scenes.dodge_ball(sky),room=64,captions=[("DODGE THE BALLS!",96,30,1)])
    big=AGA['on']; w,h=(32,32) if big else (16,24)
    c=Cast(p); M=cast.Mat
    for grp,kind,cols in (('player','hw16',None),('red','hw3',[0xff3344,0x661122,0xffffff]),('yellow','hw3',[0xffcc22,0x774400,0xffffcc]),('bonus','bob',None)):
        c.group(grp,'bob' if big else kind,None if big else cols)
    B=lambda **k: cast.blob(big,**k)
    c.add('player',w,h,{"Player":B(),"Player breathe":B(squash=0.7),"Player blink":B(blink=True),"Player squash":B(squash=1.6),"Player stretch":B(squash=-0.9),"Player look":B(look=0.9)})
    red=c.seq('red',w,h,"Red ball",[cast.ball(big,k/6,cast.RED,M(0x8088a8,0xffffff,0xffffff,0.4)) for k in range(6)])
    yel=c.seq('yellow',w,h,"Yellow ball",[cast.ball(big,k/6,M(0x905000,0xffc818,0xffffb0,0.4),M(0x702c00,0xe07010,0xffc070,0.4) if not big else M(0x105048,0x20b898,0xb0ffe8,0.4)) for k in range(6)])
    bon=c.seq('bonus',16,24,"Bonus",[cast.gem(False,k/6,M(0x701080,0xf848e8,0xffe0ff,0.5)) for k in range(6)])
    c.finish()
    c.wear(0,{0:(["Player","Player breathe","Player look","Player breathe","Player","Player blink"],12,0),1:(["Player squash","Player","Player stretch","Player"],5,0)},box=(14,16) if big else (11,11),stand=False)
    c.wear((1,2),{0:(red,5,0)},box=(16,16) if big else (11,11),stand=False); c.wear((3,4),{0:(yel,6,0)},box=(16,16) if big else (11,11),stand=False)
    c.wear(5,{0:(bon,5,0)},stand=False)
    return p

# ------------------------------------------------------------------ FIREFLY NIGHT (ADAM Pro: BOBs)
def firefly_night():
    # 0 copper sky, 2 HUD, 4-7 meadow greens, 8 trees, 9-10 moon, 11-12 bark, 14 glow, 15 mist
    pal=[0x000000,0xffffff,0x14183a,0xffb040,0x0a1810,0x16301e,0x2a5232,0x6a9a4a,0x0c0c16,0xfff4c8,0xc8c4a0,0x3a2818,0x806040,0xff5040,0xffee70,0x50608a]
    im=canvas(); d=ImageDraw.Draw(im); P=im.load()
    rnd=random.Random(21)
    for i in range(90):                                                      # stars, a few brighter ones
        x=rnd.randint(0,319); y=rnd.randint(14,120); P[x,y]=1 if rnd.random()<0.25 else 15
    mx,my=246,52                                                             # moon: pale core, soft edge, dithered haze
    for y in range(14,110):
        for x in range(190,310):
            r=math.hypot(x-mx,y-my)
            if r<=15: P[x,y]=9 if math.hypot(x-mx+4,y-my+4)<=12 else dmix(9,10,0.6,x,y)
            elif r<=17: P[x,y]=10
            elif r<=34: P[x,y]=skymix(15,(r-17)/17,x,y)
    # the far hills' top at column x
    def far(x): return int(150+math.sin(x/31)*10+math.sin(x/13+1)*4)
    for x in range(320):                                                     # far hills, moonlit edge, darker down
        y=far(x)
        for yy in range(y,256): P[x,yy]=dmix(15,5,0.6,x,yy) if yy-y<2 else ramp([6,5,4],(yy-y-2)/90,x,yy)
    def tree(x,base,h):                                                      # fir silhouettes, a moonlit right edge
        for yy in range(base-h,base+1):
            hw=(yy-(base-h))*7//h+((yy-(base-h))%7)//3
            for xx in range(x-hw,x+hw+1):
                if 0<=xx<W: P[xx,yy]=8
            if 0<=x+hw<W and hw>1: P[x+hw,yy]=dmix(8,15,0.4,x+hw,yy)
        d.rectangle([x-1,base,x+1,base+5],fill=11)
    for x,h in [(14,46),(40,34),(286,40),(306,52)]: tree(x,far(x)+6,h)
    # the meadow's top at column x
    def near(x): return int(206+math.sin(x/37)*7+math.sin(x/11)*2)
    for x in range(320):                                                     # the meadow, lit from the moon side
        y=near(x)
        for yy in range(y,256): P[x,yy]=dmix(7,6,0.5,x,yy) if yy-y<2 else ramp([6,5,4],(yy-y-2)/40,x,yy)
    for i in range(70):                                                      # grass tufts
        x=rnd.randint(2,317); y=near(x)+rnd.randint(2,40)
        if y<255: d.line([(x,y),(x+rnd.choice((-1,1)),y-3)],fill=7)
    d.rectangle([0,0,319,11],fill=2)
    px=list(im.getdata()); text(px,"CATCH THE FIREFLIES - MIND THE BATS",20,246,1); im.putdata(px)
    # the cast: ff_owl / ff_bat / ff_fly (and their flap / blink frames) are drawn in arcade.py
    owl_c=[0xa0703a,0x2a1808,0xf0e0b0]; fly_c=[0xffee70,0x3a2818,0xffffff]; bat_c=[0x7a4ab0,0x160c22,0xff4040]
    sprites=[("Owl","ff_owl",owl_c),("Firefly","ff_fly",fly_c),("Bat","ff_bat",bat_c),
             ("Owl flap","ff_owl2",owl_c),("Firefly blink","ff_fly2",fly_c),("Bat flap","ff_bat2",bat_c)]
    actors=[actor("Owl",0,0,2,150,110,3,8,True),
            actor("Bat 1",2,4,1,16,24,5,6),actor("Bat 2",2,2,2,200,70,5,6,left=True),actor("Bat 3",2,1,1,280,170,5,6,left=True,up=True)]
    spots=[(30,40),(80,150),(120,30),(170,180),(220,120),(260,40),(40,190),(100,90),(150,60),(200,30),(270,200),(300,100)]
    for i,(x,y) in enumerate(spots):
        a=actor("Firefly %d"%(i+1),1,1,1+(i%3==0),x,y,4,6+(i%5)*2,left=i%2==1,up=i%3==1); a['bob']=True
        actors.append(a)
    nfly=len(spots); first=4
    rules=[]
    for b in range(first,first+nfly):
        rules+=[R(b=b,act=0,value=10),R(b=b,act=5,target=b),R(b=b,act=2,value=0)]
    for b in (1,2,3):
        rules+=[R(b=b,act=1),R(b=b,act=4,target=0),R(b=b,act=2,value=4),R(b=b,act=3),R(b=b,act=16,target=0)]
    rules+=[R(when=2,n=20,act=11,target=1),R(when=3,n=600,act=10),R(when=4,act=9),
            R(when=5,act=2,value=5),R(when=5,act=16,target=0),R(when=5,act=18,value=0)]
    sfx=sfx_list({0:dict(name="Glow",wave=0,pitch=96,sweep=6,len=5,atk=0,dec=4,sus=0,rel=4),
                  4:dict(name="Swoop",wave=1,pitch=30,sweep=-4,len=10,atk=0,dec=6,sus=2,rel=5),
                  5:dict(name="Night falls",wave=0,pitch=34,sweep=1,len=30,atk=4,dec=8,sus=8,rel=9)})
    tune=song("Moonlight",95,[
        bars("Half time",8,"Rock beat",7,"Tom fill",1),
        bars("",2,"Root pulse",6,"Walking bass",8),
        bars("Long minor",4,"Minor to major",4,"Long minor",4,"Minor to major",4),
        bars("",4,"Long notes",4,"Arp up",2,"Hook one",2,"Arp down",2,"Hook two",2)],loop_bar=2)
    sky=[0x02030c,0x101a48,0x34305e,165]
    p=make_project("Firefly Night",pal,im,sprites,actors,rules,sky,hud_col=1,msg_col=14,sfx=sfx,
                   win="THE JAR IS FULL! - PRESS FIRE",over="THE BATS WIN - PRESS FIRE",songs=[tune])
    p.update(title_on=True,title1="FIREFLY NIGHT",title2="PRESS FIRE TO START")
    # the picture and the cast come before the HUD panel, which takes its colours from the palette
    if AGA['on']: scene(p,lambda: scenes.firefly_night(sky),room=62,captions=[("CATCH THE FIREFLIES - MIND THE BATS",20,246,1)])
    big=AGA['on']; w,h=(32,32) if big else (16,24)
    c=Cast(p)
    for grp,kind in (('owl','hw16'),('bat','hw16'),('fly','bob')): c.group(grp,'bob' if big else kind)
    wing=lambda n: [math.cos(k/n*math.tau) for k in range(n)]
    flap=c.seq('owl',w,h,"Owl flap",[cast.owl(big,-f,bob=-0.9*math.sin(k/6*math.tau)) for k,f in enumerate(wing(6))])
    hover=c.seq('owl',w,h,"Owl hover",[cast.owl(big,0.35-0.55*f,bob=0.7*f,blink=k==5) for k,f in enumerate(wing(6))])
    bats=c.seq('bat',w,h,"Bat",[cast.bat(big,-f) for f in wing(6)])
    glow=c.seq('fly',16,16,"Firefly",[cast.firefly(k) for k in range(4)])
    c.finish()
    p['hud_keep']=True                      # the fireflies turn round under the wooden panel
    # ADAM Pro: a carved wooden HUD panel, italic amber lettering with a dark shadow
    dress_ui(p,"Wood",3,2,[(1,"SCORE ",2,0,0xffd060,0x301808,5),(2,"LIVES ",29,0,0xffd060,0x301808,1),
                         (0,"FIREFLY NIGHT",14,1,0xf0e0b0,0x301808,0)])
    c.wear(0,{0:(hover,9,0),1:(flap,4,0)},box=(16,20) if big else (10,15),stand=False)
    c.wear((1,2,3),{0:(bats,4,0)},box=(16,12) if big else (10,8),stand=False)
    for k in range(4,len(p['actors'])): c.wear(k,{0:(glow,4+k%3,0)},stand=False)
    return p

# ------------------------------------------------------------------ helpers
def bob_flags(p):
    # as actors_bob_flags in scr_ws_actors (ADAM Pro): set to BOB, a sprite bigger than 16 x 24,
    # or a sprite actor after the 8th (the 7th when the backdrop scrolls across)
    # (a 16-colour one takes a whole pair: hw_new / hw_add)
    out=[]; h=hw_new(scroll_across(p))
    for a in p['actors'][:32]:
        s=p['sprites'][a['sprite']]
        b=bool(a.get('bob')) or bool(a.get('column')) or s.get('w',16)>16 or s.get('h',24)>24
        if not b and not p.get('tiles_on'): b=not hw_add(h,len(s['cols'])>3)
        out.append(b)
    return out

# the hardware sprites actors are counted onto (scr_ws_actors hw_sprites_new / hw_sprites_add):
# [whole pairs, sprites, 16-colour actors, 3-colour actors]
def hw_new(single): return [3,7,0,0] if single else [4,8,0,0]
def hw_add(h,is16):
    a=h[2]+(1 if is16 else 0); b=h[3]+(0 if is16 else 1)
    if a>h[0] or a*2+b>h[1]: return False
    h[2]=a; h[3]=b; return True

def is16(p,a): return len(p['sprites'][a['sprite']]['cols'])>3

def cols_used(p,a):
    # actor_cols_used: the machine's colours actor a's pictures use, each once
    m=(lambda c:c) if p.get('machine')=='A1200' else q
    sl=[a['sprite']]
    if 0<=a.get('anim_sprite',-1)<len(p['sprites']) and a['anim_sprite'] not in sl: sl.append(a['anim_sprite'])
    for an in a.get('anims',[]):
        for f in an['frames']:
            if f not in sl: sl.append(f)
    out=[]
    for si in sl:
        s=p['sprites'][si]
        for v in sorted(set(s['px'])-{0}):
            c=m(s['cols'][v-1])
            if c not in out: out.append(c)
    return out

def spr16_palette(p,att,owner):
    # spr16_palette in scr_ws_actors: the 15 colours all 16-colour hardware sprites share; the
    # pairs with ordinary sprites on them pick their 3 places first
    from adf_reference import nearest_in
    m=(lambda c:c) if p.get('machine')=='A1200' else q
    want=[]
    for i,t in enumerate(att):
        if t:
            for c in cols_used(p,p['actors'][i]):
                if len(want)<15 and c not in want: want.append(c)
    free=15-len(want); pal=[-1]*15
    for pr in range(4):
        if owner[pr]<0 or att[owner[pr]]: continue
        for k,c in enumerate(p['sprites'][p['actors'][owner[pr]]['sprite']]['cols']):
            c=m(c)
            if c not in want and free>0: free-=1; pal[pr*4+k]=c; continue
            at=want.index(c) if c in want else nearest_in(want,c)
            pal[pr*4+k]=want.pop(at)
    for s in range(15):
        if pal[s]<0: pal[s]=want.pop(0) if want else 0
    return pal

def pal_nearest(p,rgb):
    # as pal_nearest in scr_adf: nearest backdrop colour, never colour 0, nor one that cycles
    import ui_ref
    ui_ref.CYCLING=cycling(p)
    return ui_ref.pal_nearest(p['pal'],rgb,1<<p['depth'])

def cycles_used(p):
    # the colour cycles that go on the disk (scr_project cycles_used): [(first, how many, frames, down)]
    n=1<<p['depth']; out=[]; taken=set()
    for c in p.get('cycles',[])[:4]:
        lo,hi=max(1,c['from']),min(n-1,c['to'])
        run=set(range(lo,hi+1))
        if hi<=lo or run&taken: continue
        taken|=run
        out.append((lo,hi-lo+1,max(3,min(50,c['rate'])),1 if c['back'] else 0))
    return out

def cycling(p):
    return {k for lo,n,_,_ in cycles_used(p) for k in range(lo,lo+n)}

def scroll_across(p):
    # the backdrop scrolls left or right (the fine scroll's early fetch takes sprite 7, as in a tile world)
    return not p.get('tiles_on') and p.get('scroll_dir',0) in (2,4)

# as actors_alloc_channels in scr_ws_actors: each actor's hardware sprite (pair x 2 + 0 / 1,
# -1 = a BOB); actors with the same 12-bit colours share a pair (a tile world or a scroll
# across has only one sprite in pair 3) -> (channels, clashes, first actor on each pair).
# Cast order first (alloc_greedy); with a clash, the plan (alloc_planned) when it has fewer.
def alloc(p):
    acts=p['actors']; bob=bob_flags(p)
    cap=[2,2,2,1] if (p.get('tiles_on') or scroll_across(p)) else [2,2,2,2]     # a tile world loses sprite 7 (DDFSTRT $30)
    n=len(acts[:7] if p.get('tiles_on') else acts[:32])
    # 16-colour actors first: a whole pair each, the first pairs; p['_att'], p['_pal16'] say so
    att=[False]*n; skip=[bool(b) for b in bob[:n]]; apair={}
    h=hw_new(cap[3]==1)
    for i in range(n):
        if bob[i]: continue
        if not hw_add(h,is16(p,acts[i])): skip[i]=True
        elif is16(p,acts[i]): att[i]=skip[i]=True; apair[i]=len(apair)
    for k in range(len(apair)): cap[k]=0
    keys=['' if skip[i] else str([q(c) for c in p['sprites'][acts[i]['sprite']]['cols']]) for i in range(n)]
    r=alloc_greedy(n,skip,keys,cap)
    if sum(r[1])>0:
        r2=alloc_planned(n,skip,keys,cap,[p['sprites'][acts[i]['sprite']]['cols'] for i in range(n)])
        if sum(r2[1])<sum(r[1]): r=r2
    p['_att']=att; p['_pal16']=[]
    if apair:
        chan,conf,owner=r
        for i,k in apair.items(): chan[i]=k*2; owner[k]=i
        pal=p['_pal16']=spr16_palette(p,att,owner)
        m=(lambda c:c) if p.get('machine')=='A1200' else q
        for i in range(n):
            if att[i]: conf[i]=any(c not in pal for c in cols_used(p,acts[i]))
            elif chan[i]>=0: conf[i]=[m(c) for c in p['sprites'][acts[i]['sprite']]['cols']]!=pal[chan[i]//2*4:chan[i]//2*4+3]
    return r

def alloc_greedy(n,bob,keys,cap):
    # actors_alloc_greedy: in cast order, a pair of its colours with room, else an empty pair,
    # else any pair with room (a clash)
    key=['']*4; used=[0]*4; owner=[-1]*4; chan=[]; conf=[]
    for i in range(n):
        if bob[i]: chan.append(-1); conf.append(False); continue
        k=keys[i]; pp=-1; cf=False
        for j in range(4):
            if pp<0 and used[j]==1 and cap[j]>1 and key[j]==k: pp=j
        for j in range(4):
            if pp<0 and used[j]==0 and cap[j]>0: pp=j
        for j in range(4):
            if pp<0 and used[j]<cap[j]: pp=j; cf=True
        if pp<0: chan.append(-1); conf.append(False); continue
        if used[pp]==0: key[pp]=k; owner[pp]=i
        chan.append(pp*2+used[pp]); used[pp]+=1; conf.append(cf)
    return chan,conf,owner

def alloc_planned(n,bob,keys,cap,cols):
    # actors_alloc_planned: colour sets; while they need more pairs than there are, the two sets
    # with an odd number of actors and the closest colours (cols_dist) share; then sets, most
    # actors first (ties in order of first use), take empty whole pairs two at a time, one left
    # over takes the single sprite (else an empty pair); the rest share any pair with room
    chan=[-1]*n; conf=[False]*n; used=[0]*4; owner=[-1]*4; sets=[]
    for i in range(n):
        if bob[i]: continue
        for s in sets:
            if s[0]==keys[i]: s[1].append(i); break
        else: sets.append((keys[i],[i]))
    c2=sum(1 for c in cap if c==2); c1=sum(1 for c in cap if c==1)
    while True:
        whole=sum(len(s[1])//2 for s in sets); odd=sum(len(s[1])%2 for s in sets)
        if whole<=c2 and whole+odd<=c2+c1: break
        best=None
        for ia in range(len(sets)):
            if len(sets[ia][1])%2==0: continue
            for ib in range(ia+1,len(sets)):
                if len(sets[ib][1])%2==0: continue
                d=cols_dist(cols[sets[ia][1][0]],cols[sets[ib][1][0]])
                if best is None or d<best[0]: best=(d,ia,ib)
        if best is None: break
        sets[best[1]][1].extend(sets[best[2]][1]); del sets[best[2]]
    for _,acts in sorted(sets,key=lambda s:-len(s[1])):
        ai=0
        while ai<len(acts):
            left=len(acts)-ai; pp=-1
            if left>=2:
                for j in range(4):
                    if pp<0 and used[j]==0 and cap[j]==2: pp=j
            for j in range(4):
                if pp<0 and used[j]==0 and cap[j]==1: pp=j
            for j in range(4):
                if pp<0 and used[j]==0 and cap[j]>0: pp=j
            if pp<0: break
            owner[pp]=acts[ai]
            while ai<len(acts) and used[pp]<cap[pp]:
                chan[acts[ai]]=pp*2+used[pp]; used[pp]+=1; ai+=1
    for i in range(n):
        if bob[i] or chan[i]>=0: continue
        for j in range(4):
            if chan[i]<0 and used[j]<cap[j]: chan[i]=j*2+used[j]; used[j]+=1
    for i in range(n):
        if not bob[i] and chan[i]>=0: conf[i]=keys[i]!=keys[owner[chan[i]//2]]
    return chan,conf,owner

def cols_dist(ca,cb):
    # actor_cols_dist: the sum of the squared red, green and blue differences of 3 colours
    return sum((((int(x)>>s)&255)-((int(y)>>s)&255))**2 for x,y in zip(ca[:3],cb[:3]) for s in (16,8,0))

# whole-colour line blending for copper bars - as COPPER_BLEND / copper_blend_lines in scr_gfx
COPPER_BLEND='AAAABAAABAABABABBABBBABBBB'
COPPER_BLEND_SOLID=4

def copper_blend_share(p0,p1):
    # share of B in COPPER_BLEND over [p0,p1) - letters are 1 wide, past the end counts as B
    s=0.0; p=p0
    while p<p1-1e-6:
        c=math.floor(p); e=min(c+1,p1)
        if c>=len(COPPER_BLEND) or (c>=0 and COPPER_BLEND[c]=='B'): s+=e-p
        p=e
    return s/(p1-p0)

def copper_blend_lines(q):
    # q: one rounded colour per line (bands); blend neighbouring bands between their middle lines
    cols=[]; mids=[]; lens=[]; start=0
    for i in range(1,len(q)+1):
        if i==len(q) or q[i]!=q[start]:
            cols.append(q[start]); mids.append((start+i-1)/2); lens.append(i-start); start=i
    # leave out sliver bands (much shorter than their neighbours), shortest first, never the end bands
    while True:
        pick=-1
        for k in range(1,len(lens)-1):
            if lens[k]*4<lens[k-1]+lens[k+1] and (pick<0 or lens[k]<lens[pick]): pick=k
        if pick<0: break
        del cols[pick]; del mids[pick]; del lens[pick]
    n=len(COPPER_BLEND)-COPPER_BLEND_SOLID
    out=[]; b=0; span=-1; carry=0.0
    for j in range(len(q)):
        while b+1<len(cols) and j>=mids[b+1]: b+=1
        if j<mids[b] or b+1>=len(cols): out.append(cols[b]); continue
        if span!=b: span=b; carry=0.0
        l=mids[b+1]-mids[b]; f=(j-mids[b])/l
        carry+=copper_blend_share(COPPER_BLEND_SOLID+f*n,COPPER_BLEND_SOLID+(f+1/l)*n)
        if carry>=0.5: out.append(cols[b+1]); carry-=1
        else: out.append(cols[b])
    return out

def sky_table(p,aga=False):
    # 256 x $RRGGBB as the machine shows them: 12-bit steps (A500/600) or 24-bit (A1200), bands blended
    mx,sc=(255,1) if aga else (15,17)
    q=[]; my=max(1,min(254,p['sky_mid_y']))
    for i in range(256):
        a,b,t=p['sky_top'],p['sky_mid'],i/my
        if i>my: a,b,t=p['sky_mid'],p['sky_bot'],(i-my)/(255-my)
        c=[]
        for s in (16,8,0):
            ca=(a>>s)&255; cb=(b>>s)&255
            c.append(max(0,min(mx,round((ca+(cb-ca)*t)/sc)))*sc)
        q.append((c[0]<<16)|(c[1]<<8)|c[2])
    return copper_blend_lines(q)

# as ground_table in scr_adf: per column the first line in a solid ('ground') colour, 256 = none; None when no colour is ground
def ground_table(p):
    if not any(p.get('solid',[])): return None
    out=[]
    for x in range(W):
        g=256
        for y in range(H):
            if p['solid'][p['pixels'][y*W+x]]: g=y; break
        out.append(g)
    return out

# the builder's game block (G_*), or None when levels, goal and title are all off (one flat level when levels are off)
def game_block(p):
    if not (p['levels_on'] or p['goal_on'] or p['title_on']): return None
    lv=[l['heights'] for l in p['levels']] if p['levels_on'] and p['levels'] else [[256]*320]
    return dict(levels=lv,terrain=p['levels_on'] and bool(p['levels']) and p.get('hills_on',True) and not p.get('tiles_on'),cols=p['terrain_cols'],goal=p['goal'] if p['goal_on'] else 0,
                title=p['title_on'],label=p['goal_label'],title1=p['title1'],title2=p['title2'],levtxt=p['lev_text'])

def disk_actors(p):
    # as disk_expand in scr_adf: each actor, then its copies (Actors page 'Copies'),
    # up to 32 on the disk (a tile world: 7). A run of shots with the same aim and speed, or of
    # effects with the same picture, are copies of the first of the run too (rapid fire, several
    # explosions at once). -> [(actor index, disk index of its type)], and each actor's first
    # disk index (-1: not on the disk)
    lim=7 if p.get('tiles_on') else 32
    hw=hw_new(True)                         # a tile world's hardware sprites: a 16-colour one takes two
    out=[]; first=[]
    acts=p['actors']
    for i,a in enumerate(acts):
        head=len(out)
        if head>=lim or (p.get('tiles_on') and not hw_add(hw,is16(p,a))):
            first.append(-1); continue
        typ=head
        if i>0 and first[i-1]>=0:
            b=acts[i-1]
            if (a['role']==9 and b['role']==9 and a.get('aim',0)==b.get('aim',0) and a['speed']==b['speed']) or \
               (a['role']==12 and b['role']==12 and a['sprite']==b['sprite']):
                typ=out[first[i-1]][1]
        first.append(head)
        for k in range(max(1,min(16,a.get('copies',1)))):
            if len(out)>=lim: break
            if p.get('tiles_on') and k>0 and not hw_add(hw,is16(p,a)): break
            out.append((i,typ))
    return out,first

def disk_project(p):
    # the project as the disk sees it: a record per actor and copy, rules naming disk actors
    out,first=disk_actors(p)
    # project actor i -> its first disk actor (0 when it is not on the disk)
    def m(i):
        if 0<=i<len(first) and first[i]>=0: return first[i]
        return 0
    spawned=set(s['act'] for s in p.get('spawners',[])) if p.get('shmup_map') else set()
    acts=[]
    for d,(i,typ) in enumerate(out):
        a=dict(p['actors'][i])
        k=d-first[i]
        pk=0                                # which of its places it starts at (0 the actor, k its copy k)
        if a.get('copies_placed') and a['role'] not in (0,6) and k>0 and i not in spawned:   # (actor_place_count)
            # copies placed on the map (scr_ws_actors actor_base_xy): each where it was put, shown as the actor is
            pk=k
            at=a.get('copy_at',[])
            if k-1<len(at): a['x'],a['y']=at[k-1]['x'],at[k-1]['y']
            else: a['x']=a['x']+24*k
        elif k>0 or i in spawned: a['visible']=False     # copies wait for a spawner / Shoot / Spawn
        # its own places on later levels (scr_adf disk_expand disk_lvl, scr_ws_actors actor_lvl_xy):
        # a['lvl_at'][lv] = [{x, y} of place 0, 1 ...], [] = level 1's place
        la=a.pop('lvl_at',None)
        if la and p.get('levels_on'):
            xy=[]
            for lv in range(10):
                own=la[lv] if lv>0 and lv<len(la) else []
                if own: xy.append((own[pk]['x'],own[pk]['y']) if pk<len(own) else (a['x'],a['y']))
                else: xy.append((a['x'],a['y']))
            a['lvl_xy']=xy
        # its own speed on later levels (scr_adf disk_expand disk_spd): a['lvl_spd'][lv] 1..8, 0 = its speed
        ls=a.pop('lvl_spd',None)
        if ls and p.get('levels_on'): a['lvl_spd_d']=[0]+[max(0,min(8,v)) for v in (list(ls)+[0]*10)[1:10]]
        a['_type']=typ
        f=a.get('fire',-1)
        a['_fire']=first[f] if 0<=f<len(first) and first[f]>=0 else -1
        acts.append(a)
    # a DO line with its actor numbers turned into disk actors
    def rl(d):
        d=dict(d)
        # (scr_project do_target_is_actor / do_value_is_actor) DO 27 Switch palette: fade frames;
        # 28 / 29 items: how many; 30..34, 38..40, 43..50: no actor; 35 bounce, 36 stick, 37 let go,
        # 41 stop, 42 move again: an actor
        if d['act']<27 or 35<=d['act']<=37 or d['act'] in (41,42): d['target']=m(d['target'])
        if d['act'] in (14,22,24,25,36): d['value']=m(d['value'])
        return d
    # an IF line with its actors turned into disk actors (position lines, version 18)
    def fl(f):
        f=dict(f)
        if f.get('kind',0)==1: f['a']=m(f['a']); f['b']=m(f['b'])
        return f
    # (scr_adf disk_expand) a rule whose WHEN or IF names an actor not on the disk is left out,
    # and so is a DO line acting on one (when_uses_a / when_uses_b / do_target_used in scr_project)
    def on(i): return 0<=i<len(first) and first[i]>=0
    WA=(0,6,9,11,12,16,19,20); WB=(0,10,11,18)
    TU=(4,5,6,7,11,12,14,15,16,20,22,24,25,26,35,36,37,41,42); VA=(14,22,24,25,36)
    rules=[]
    for r in p['rules']:
        if (r['when'] in WA and not on(r['a'])) or (r['when'] in WB and not on(r['b'])): continue
        if any(f.get('kind',0)==1 and not (on(f['a']) and on(f['b'])) for f in r.get('ifs',[])): continue
        # (scr_adf disk_expand) a variable that was deleted: the rule, or just the DO line, stays off the disk
        nv=min(8,len(p.get('vars',[]))); isv=lambda v: 0<=v<nv
        if r['when']==25 and not isv(r.get('wvr',-1)): continue
        if any(f.get('kind',0)==3 and not isv(f.get('vr',-1)) for f in r.get('ifs',[])): continue
        lines=[d for d in [r]+r.get('more',[])
               if not ((47<=d['act']<=50 and not isv(d.get('vr',-1))) or (d['act']==46 and d.get('vr',-1)!=-1 and not isv(d['vr']))) and not ((d['act'] in TU and not on(d['target'])) or (d['act'] in VA and not on(d['value'])))]
        if not lines: continue
        r2=rl(r); r2['a']=m(r['a']); r2['b']=m(r['b'])
        d0=rl(lines[0]); r2['act'],r2['target'],r2['value']=d0['act'],d0['target'],d0['value']
        for k in ('text','choices','vr','to'):  # DO 45 / 46: the message goes with its line; 46..50: the variable
            if k in d0: r2[k]=d0[k]
            elif k in r2: del r2[k]
        r2['more']=[rl(x) for x in lines[1:]]
        r2['ifs']=[fl(x) for x in r.get('ifs',[])]
        rules.append(r2)
    pd=dict(p,actors=acts,rules=rules)
    pd['_first']=first
    return pd

def spawner_records(pd,p):
    # as adf_spawner_records in scr_adf: each spawner of the shoot 'em up map as the engine reads it
    # (engine.s SP_*), in the order they go off (from the bottom of the map up)
    first=pd['_first']; rows=p['map_h']; out=[]
    pw=p['map_w']*16                            # the play area's width (the map's tiles across)
    for n,s in enumerate(p.get('spawners',[])):
        ai=s.get('act',0)
        if not (0<=ai<len(first)) or first[ai]<0: continue
        a=p['actors'][ai]; sp=p['sprites'][a['sprite']]
        w,h=(sp.get('w',16),sp.get('h',24)) if (a.get('bob') or sp.get('w',16)>16 or sp.get('h',24)>24) else (16,24)
        pat=s.get('pattern',-1); pp=a.get('pattern',0) if pat<0 else pat
        edge=s.get('edge',0)&3; x=s['x']; y=s['y']; at=s.get('at',40)
        trig=y
        if pp==4: trig=y+h; sx,sy=x,-h
        elif edge==0: sx,sy=x,-h
        elif edge==2: sx,sy=x,256
        elif edge==3: sx,sy=-w,at
        else: sx,sy=pw,at
        trig=max(0,min(rows*16,trig))
        out.append((trig,n,dict(trig=trig,x=sx,y=sy,act=first[ai],n=max(1,min(16,s.get('n',1))),gap=max(0,min(250,s.get('gap',20))),
                                pat=0xff if pat<0 else max(0,min(5,pat)),edge=edge,dx=s.get('dx',0))))
    out.sort(key=lambda e:(-e[0],e[1]))
    return [e[2] for e in out]

# the .adam project -> the flat dict adf_reference.build() takes (what scr_adf reads from the
# project: disk actors, 12-bit or 24-bit colours, sky table, ground, game block, items,
# palettes, HUD, tiles, scroll) -> (builder dict, sprite pair clashes)
def to_builder(p):
    p0=p
    p=disk_project(p0)
    chan,conf,owner=alloc(p)
    aga=p.get('machine')=='A1200'
    def qm(c):
        # the colour as the machine shows it: 12-bit on the A500/600, 24-bit on the A1200
        if aga: return c
        return q(c)
    spr=[dict(px=s['px'],cols=[qm(c) for c in s['cols']],w=s.get('w',16),h=s.get('h',24)) for s in p['sprites']]
    # pair colours = owner's colours: emulate by giving each actor's sprite the owner colours is the same as build_test's rule
    acts=[]
    for i,a in enumerate(p['actors'][:32]):
        d=dict(x=a['x'],y=a['y'],role=a['role'],speed=a['speed'],visible=int(a['visible']),left=int(a['start_left']),up=int(a['start_up']),
               sprite=a['sprite'],chan=max(0,chan[i]),anim=a['anim_sprite'],rate=a['anim_rate'],amode=int(a['anim_moving']),anims=a.get('anims',[]),carry=a.get('carry',False),aim=a.get('aim',0),flip=a.get('anim_flip',False),dirs=a.get('anim_dirs',False),
               pattern=a.get('pattern',0),enter=a.get('enter',1),comeback=a.get('comeback',True),hits=a.get('hits',1),jump_strength=a.get('jump_strength',5),jump_btn=a.get('jump_btn',0),
               type=a['_type'],fire=a['_fire'],frate=a.get('fire_rate',60),fpat=a.get('fire_pat',0),stand_on=a.get('stand_on',False),patrol=a.get('patrol',0),diagonal=a.get('diagonal',False),column=a.get('column',False),ease=a.get('ease',False),solid=a.get('solid',False),box_side=a.get('box_side',0),box_top=a.get('box_top',0),last=a.get('to_level',10),lvlmask=a.get('lvl_mask',0),**{'from':a['from_level'],'fast':a['faster_every']})
        if a.get('boss'): d.update(boss=True,boss_name=a.get('boss_name',''),name=a.get('name',''),boss_song=a['boss_song'] if 0<=a.get('boss_song',-1)<min(4,len(p.get('songs',[]))) else -1)   # version 30
        if a.get('lvl_xy'): d['lvl_xy']=a['lvl_xy']      # version 24: its place on each level (disk_project)
        if a.get('lvl_spd_d'): d['lvl_spd']=a['lvl_spd_d']   # version 26: its speed on each level (disk_project)
        if chan[i]<0:
            d['bob']=1; d['bobmap']=[pal_nearest(p,c) for c in p['sprites'][a['sprite']]['cols']]
            d['near']=lambda c: pal_nearest(p,c)
        if p['_att'][i]: d['att']=1
        acts.append(d)
    bp=dict(depth=p['depth'],pal=[qm(c) for c in p['pal']],pixels=p['pixels'],sprites=spr,actors=acts,rules=p['rules'],
                sfx=[s for s in p['sfx']],lives=p['lives'],show_score=1,show_lives=1,hud_row=p.get('hud_row',0),hud_col=p['hud_colour'],msg_col=p['msg_colour'],
                over=p['over_text'],win=p['win_text'],grad=sky_table(p,aga),ground=ground_table(p),game=game_block(p))
    if p['_pal16']: bp['pal16']=p['_pal16']                     # version 31: the 16-colour hardware sprites' 15 colours
    # health and time limits (version 18; scr_adf writes level 1's limit only when levels are off)
    lt=list(p.get('level_time',[0]*10))[:10]
    if not p.get('levels_on'): lt=[lt[0] if lt else 0]+[0]*9
    bp['health']=p.get('health',0); bp['level_time']=lt
    bp['vars']=[v.get('start',0) for v in p.get('vars',[])[:8]]      # version 29: the variables' start values
    if p.get('levels_on'): bp['level_goal']=list(p.get('level_goal',[0]*10))[:10]   # version 23: a goal per level (0 = level 1's)
    if p.get('steady25'): bp['steady25']=True                  # H_FLAGS bit 3: every frame takes two
    bp['cycles']=cycles_used(p)                                # version 33: colour cycling
    import ui_ref
    ui_ref.CYCLING=cycling(p)                                  # (the custom HUD's frame keeps off them)
    if p.get('hud_keep'): bp['hudkeep']=True                   # H_FLAGS bit 7: actors keep out of the HUD
    if p.get('hiscore_on'): bp['hiscore']=True                 # H_FLAGS bit 6: the high scores
    if p.get('pause_on') and 0x19 not in p.get('keys',[]): bp['pause']=True   # H_FLAGS bit 5: P pauses the game
    if p.get('disk2_music'):
        # disk 2 (version 12): the songs levels start with that no 'play music' rule plays
        ns=min(4,len(p.get('songs',[])))
        nl=max(1,min(10,len(p['levels']))) if p.get('levels_on') else 1
        d2=set(v for v in p.get('level_song',[])[:nl] if 0<=v<ns)
        for r in p['rules']:
            for d in [r]+list(r.get('more',[])):
                if d['act']==18: d2.discard(d['value'])
        for a in p['actors']:
            if a.get('boss') and a['role'] not in (0,6,9,11,12): d2.discard(a.get('boss_song',-1))
        bp['d2songs']=sorted(d2)
    if p.get('items'):
        # items (version 13): the actor each is found as becomes a disk actor (scr_adf the same)
        first=p['_first']
        # project actor -> disk actor, or -1
        def da(i): return first[i] if 0<=i<len(first) and first[i]>=0 else -1
        bp['items']=[dict(name=it['name'],actor=da(it.get('actor',-1)),use=it.get('use',0),uses=it.get('uses',3),max=it.get('max',9),
                          start=min(it.get('start',0),it.get('max',9)),keep=it.get('keep_level',True),lose=it.get('lose_life',False)) for it in p['items'][:16]]
        bp['recipes']=[dict(r) for r in p.get('recipes',[])[:16]]
    if p.get('palettes'):
        # named palettes (version 11), in the machine's colours as scr_adf writes them
        bp['palettes']=[dict(name=pl['name'],cols=[qm(c) if c>=0 else -1 for c in pl['cols']]) for pl in p['palettes'][:8]]
        bp['level_pal']=p.get('level_pal',[0]*10)
    sc=p.get('screens')
    if sc and sc.get('w'):
        # title / end screens (version 27): the sheet in the machine's colours, as scr_screens writes it
        bp['screens']=dict(sc,pal=[qm(c) for c in sc.get('pal',[])])
    u=p.get('ui')
    if u and u.get('on'):
        import ui_ref
        uu=dict(u); uu['bottom']=bool(u.get('bottom')) and not p.get('tiles_on') and not p.get('scroll_dir',0)
        bp['ui']=dict(bottom=uu['bottom'],rows=u['rows'],fields=[f for f in u['fields'] if f['row']<u['rows'] and f['col']<40][:16],
                      font=(ui_ref.font_bytes(u) if u.get('font_style',0)!=0 else None),
                      panel=(ui_ref.panel_pixels(uu,p['pixels'],p.get('screens'),p['pal'],1<<p['depth']) if u.get('frame_on',True) or ui_ref.from_sheet(u,p.get('screens')) else None))
    if p.get('tiles_on'):
        bp['tiles']=dict(w=p['map_w'],h=p['map_h'],dig=p['tile_dig'],tiles=p['tiles'],map=p['map'],size=p.get('tile_size',16),tools=p.get('tools',[]),
                         level_maps=p.get('level_maps') if p.get('levels_on') else None,fixed=p.get('tile_fixed',False))
        if p.get('disk2_music'): bp['d2maps']=True             # the levels' own maps go on disk 2 too (version 17)
    elif p.get('shmup_map'):
        # a shoot 'em up map (version 10): map_w (12..20) x map_h tiles of 16 that scroll past once, flying up
        bp['scroll']=dict(dir=1,speed=p.get('scroll_speed',4),
                          map=dict(rows=p['map_h'],cols=p['map_w'],tiles=[t['px'] for t in p['tiles']],cells=p['map'],spawners=spawner_records(p,p0)))
    elif p.get('scroll_dir',0):
        bp['scroll']=dict(dir=p['scroll_dir'],speed=p.get('scroll_speed',4))
    return bp, conf

def shot(p):
    # the game's first screen, 320 x 256 (the Home page's Example games list):
    # the backdrop, or the map around the player (a tile world) or the bottom of a
    # shoot 'em up map (its play area centred), with the actors that are out
    aga=p.get("machine")=="A1200"
    pal=[q(c) for c in p["pal"]]; g=sky_table(p,aga)
    if aga: pal=list(p["pal"])
    # $RRGGBB -> (r, g, b)
    def rgb(c): return ((c>>16)&255,(c>>8)&255,c&255)
    im=Image.new('RGB',(W,H))
    dx=dy=0
    if p.get('tiles_on') or p.get('shmup_map'):
        S=p['tile_size']; mw=p['map_w']; mh=p['map_h']
        if p.get('tiles_on'):
            pl=[a for a in p['actors'] if a['role'] in (0,6)][0]
            cx=max(0,min(mw*S-W,pl['x']+8-W//2)); cy=max(0,min(mh*S-H,pl['y']+12-H//2)); xo=0
            if p.get('tile_fixed'): cx=cy=0
            dx,dy=-cx,-cy
        else:
            cx=0; cy=mh*S-H; xo=(W-mw*S)//2
            dx=xo
        for y in range(H):
            sky=rgb(g[y])
            for x in range(W):
                wx=x-xo+cx; wy=y+cy; v=0
                if 0<=wx<mw*S and 0<=wy<mh*S: v=p['tiles'][p['map'][(wy//S)*mw+wx//S]]['px'][(wy%S)*S+wx%S]
                im.putpixel((x,y),sky if v==0 else rgb(pal[v]))
    else:
        for y in range(H):
            sky=rgb(g[y])
            for x in range(W):
                v=p['pixels'][y*W+x]
                im.putpixel((x,y),sky if v==0 else rgb(pal[v]))
    chan,conf,owner=alloc(p)
    for i,a in enumerate(p['actors'][:32]):
        s=p['sprites'][a['sprite']]
        if chan[i]<0: oc=[pal[pal_nearest(p,c)] for c in s['cols']]        # BOB: nearest backdrop colours
        elif p['_att'][i]:
            from adf_reference import nearest_in
            oc=[p['_pal16'][nearest_in(p['_pal16'],q(c) if not aga else c)] for c in s['cols']]
        elif p['_pal16']: oc=p['_pal16'][chan[i]//2*4:chan[i]//2*4+3]
        else: oc=p['sprites'][p['actors'][owner[chan[i]//2]]['sprite']]['cols']
        if not a.get('visible',True): continue
        sw=s.get('w',16); sh=s.get('h',24); ax=a['x']+dx; ay=a['y']+dy
        rows=list(range(sh))
        if a.get('column') and not p.get('tiles_on'):
            # a column: its last drawn row again down to the bottom (engine bob_blit)
            last=max([yy for yy in range(sh) if any(s['px'][yy*sw:(yy+1)*sw])] or [sh-1])
            u=p.get('ui',{}); floor=H              # it stands on the top of a HUD in the bottom half
            if u.get('on') and u.get('bottom'): floor=H-8*u.get('rows',1)
            elif not u.get('on') and p.get('hud_row',0)>=16: floor=8*p['hud_row']
            rows=list(range(min(last+1,max(0,floor-ay))))+[last]*max(0,floor-(ay+last+1))
        for k,yy in enumerate(rows):
            for xx in range(sw):
                v=s['px'][yy*sw+xx]
                if v and 0<=ax+xx<W and 0<=ay+k<H: im.putpixel((ax+xx,ay+k),rgb(oc[v-1] if aga else q(oc[v-1])))
    return im

# saves the first screen to <shots>/<name>.png (default datafiles/examples/shots, the Home page) and a 2x copy as fn
def preview(p,fn,shots=None):
    im=shot(p)
    if shots is None: shots=os.path.join(REPO,'datafiles','examples','shots')
    im.save(os.path.join(shots,os.path.splitext(os.path.basename(fn))[0]+'.png'))
    im.resize((640,512),Image.NEAREST).save(fn)

# examples that are not shipped with ADAM (made for one game's authors): built only when named
# (python gen_examples.py pillar_run), written to out/private instead of datafiles/examples
PRIVATE={'pillar_run'}

# the examples' flat-coloured actors get light from the upper left (shade.py): a shine and a
# dithered shadow on round bodies ('round'), a lit rim and a shadow edge on others ('edge')
R_=dict(mode='round'); E_=dict(mode='edge')
SHADE={}

if __name__=='__main__':
    OUT=os.path.join(HERE,'out'); os.makedirs(OUT,exist_ok=True)
    os.makedirs(os.path.join(REPO,'datafiles','examples','shots'),exist_ok=True)    # shot(): the Home page's pictures
    sys.modules['gen_examples']=sys.modules['__main__']   # one AGA state for ex_dig_deep too
    import ex_dig_deep, ex_shmup, ex_aztec, ex_torch, ex_piston, ex_pillar
    only=sys.argv[1:]                           # e.g. python gen_examples.py nebula_strike: just that one
    for fn,make in [('gem_hunter',gem_hunter),('deep_dive',deep_dive),('star_catcher',star_catcher),('dodge_ball',dodge_ball),
                    ('firefly_night',firefly_night),('dig_deep',ex_dig_deep.dig_deep),
                    ('nebula_strike',ex_shmup.nebula_strike),('starfire',ex_shmup.starfire),('jade_serpent',ex_aztec.jade_serpent),
                    ('torchlight',ex_torch.torchlight),('piston_pass',ex_piston.piston_pass),('pillar_run',ex_pillar.pillar_run)]:
      if only and fn not in only: continue
      if fn in PRIVATE and fn not in only: continue
      dest=os.path.join(REPO,'datafiles','examples'); shots=None
      if fn in PRIVATE:
        dest=os.path.join(OUT,'private'); shots=dest; os.makedirs(dest,exist_ok=True)
      for aga in (False,True):
        # every example also comes as an A1200 version with smooth in-between colours (<name>_a1200.adam)
        if aga: aga_begin()
        p=make()
        aga_end()
        if fn in SHADE: shade.shade_actors(p,SHADE[fn])     # round, lit bodies for the flat sprites
        p.pop('_avoid',None)
        auto_groups(p)
        merge_rules(p)
        name=fn
        if aga: name=fn+'_a1200'
        json.dump(p,open(os.path.join(dest,'%s.adam'%name),'w'),separators=(',',':'))
        bp,conf=to_builder(p)
        # build_test's pair colour rule takes the first actor on the pair
        data=build(bp,aga)
        ls=b''
        if p.get('loadscr',{}).get('on'):         # ADAM Pro loading screen (read before the game)
            ls=loadscr_block(p['loadscr'],p['pixels'],p['pal'],p['depth'],aga,bp.get('grad'),p['sprites'])
        open(os.path.join(OUT,'%s.adf'%name),'wb').write(adf(ENGINE+data,bp.get('_need',0),ls))
        if bp.get('_disk2'): open(os.path.join(OUT,'%s_disk2.adf'%name),'wb').write(bp['_disk2'])
        preview(p,os.path.join(OUT,'%s.png'%name),shots)
        if p.get('tiles_on') and not aga: ex_dig_deep.map_png(p,os.path.join(OUT,'%s_map.png'%fn))
        print(name,'conflicts' if any(conf) else 'ok', len(json.dumps(p)), 'colours', 1<<p['depth'], 'blends', len(AGA['order']) if aga else 0)
