# Custom HUD (ADAM Pro UI editor) - the same rules as scr_ws_ui.gml:
# font styles, panel frame presets (9-slice, 24 x 24 = 3 x 3 cells of 8 x 8),
# the panel picture (backdrop strip with the frame baked in) and the field records.
import re, os, struct
HERE = os.path.dirname(os.path.abspath(__file__))
FONT = [int(v, 16) for v in re.findall(r'\$([0-9a-f]{2})', open(os.path.join(HERE, '..', '..', 'datafiles', 'engine', 'font.inc')).read())]
FONT_STYLES = ["ADAM", "Bold", "Thin", "Italic", "Bold italic", "Custom"]
FRAME_STYLES = ["Metal", "Wood", "Stone", "Neon", "Parchment", "Window"]
FIELD_TYPES = ["Text", "Score", "Lives", "Goal", "Tile carried", "Level", "Tool"]

# the HUD font as 512 bytes (64 letters x 8 rows): Custom (style 5), or ADAM's font made bold / thin / italic (scr_ws_ui ui_font_bytes)
def font_bytes(ui):
    st = ui.get('font_style', 0)
    if st == 5 and len(ui.get('font', [])) == 512: return list(ui['font'])
    out = []
    for c in range(64):
        for i in range(8):
            r = FONT[c * 8 + i]
            if st in (1, 4): r = (r | (r >> 1)) & 255
            if st == 2: r = r & ~(r >> 1) & 255
            if st in (3, 4):
                if i < 3: r = r >> 1
                elif i >= 5: r = (r << 1) & 255
            out.append(r)
    return out

def frame_rgb(style, x, y):
    """colour of frame pixel (x, y) of the 24 x 24 template, or None = see-through"""
    d = min(x, y, 23 - x, 23 - y)
    lt = min(x, y) <= min(23 - x, 23 - y)          # top / left side: the lit bevel
    mx, my = x % 8, y % 8
    if style == "Metal":
        if d == 0: return 0x202430
        if d == 1: return 0xd0d8e8 if lt else 0x404858
        if x in (4, 19) and y in (4, 19): return 0xe8f0ff
        if x in (5, 20) and y in (5, 20): return 0x303440
        return 0x687080 if (mx + my) % 4 else 0x5c6474
    if style == "Wood":
        if d == 0: return 0x301808
        if d == 1: return 0xb07840 if lt else 0x583018
        return 0x6a3c1c if (my * 3 + mx // 3) % 7 == 0 else 0x8a5228
    if style == "Stone":
        if d == 0: return 0x282830
        if d == 1: return 0x9c9ca8 if lt else 0x48484f
        off = 4 if (y // 4) % 2 else 0
        if y % 4 == 3 or (mx + off) % 8 == 7: return 0x4a4a52
        return 0x7a7a84
    if style == "Neon":
        if d == 0: return 0xc020d0
        if d == 2: return 0x40f0ff
        return 0x100820
    if style == "Parchment":
        if d <= 1: return 0x704018
        if d == 2: return 0xa07040
        return 0xd4c08c if (x * 7 + y * 13) % 11 == 0 else 0xecdcaa
    if style == "Window":
        if d == 0: return 0xffffff
        if d == 1: return 0x6080b0
        return None
    return None

# the colour numbers that cycle (to_builder sets it): only used when there is nothing else
CYCLING = set()

# nearest palette colour to $RRGGBB, never colour 0, nor one that cycles (scr_adf pal_nearest)
def pal_nearest(pal, rgb, ncol):
    best, bd = 1, -1
    skip = CYCLING if len(CYCLING) < ncol - 1 else ()
    r, g, b = (rgb >> 16) & 255, (rgb >> 8) & 255, rgb & 255
    for c in range(1, ncol):
        if c in skip: continue
        q = pal[c]
        dd = (((q >> 16) & 255) - r) ** 2 * 3 + (((q >> 8) & 255) - g) ** 2 * 4 + ((q & 255) - b) ** 2 * 2
        if bd < 0 or dd < bd: bd, best = dd, c
    return best

# the 24 x 24 frame template of a style in the nearest palette colours, 0 = see-through
def frame_preset(style, pal, ncol):
    out = []
    for y in range(24):
        for x in range(24):
            c = frame_rgb(style, x, y)
            out.append(0 if c is None else pal_nearest(pal, c, ncol))
    return out

# True when the HUD strip shows a part of the Screens sheet: picked, and there is a sheet
# (twin: scr_ws_ui ui_panel_from_sheet / scr_screens screens_has_sheet)
def from_sheet(ui, screens):
    s = screens or {}
    w, h = s.get('w', 0), s.get('h', 0)
    return ui.get('pic_src', 0) == 1 and w > 0 and h > 0 and len(s.get('px', [])) == w * h and len(s.get('pal', [])) >= 2

def panel_pixels(ui, pixels, screens=None, pal=None, ncol=16):
    """the HUD strip: the backdrop's rows, or (pic_src 1) a full-width part of the Screens
    sheet from (pic_sx, pic_sy) in the nearest backdrop colours (sheet colour 0 = colour 0;
    outside the sheet the backdrop shows), with the 9-slice frame on top (0 in the frame =
    what is under it); twin: scr_ws_ui ui_panel_pixels"""
    rows = ui['rows']; h = rows * 8
    row0 = (32 - rows) if ui.get('bottom') else 0
    out = list(pixels[row0 * 8 * 320:(row0 * 8 + h) * 320])
    s = screens or {}
    if from_sheet(ui, s) and pal:
        sw, sh = s['w'], s['h']
        sx = max(0, min(ui.get('pic_sx', 0), max(0, sw - 320)))
        sy = max(0, min(ui.get('pic_sy', 0), max(0, sh - h)))
        cmap = [0] + [pal_nearest(pal, c, ncol) for c in s['pal'][1:]]
        for y in range(min(h, sh - sy)):
            for x in range(min(320, sw - sx)):
                out[y * 320 + x] = cmap[s['px'][(sy + y) * sw + sx + x]]
    if not ui.get('frame_on', True): return out
    fr = ui['frame']
    for y in range(h):
        if h >= 16:
            fy = y if y < 8 else (16 + y - (h - 8) if y >= h - 8 else 8 + (y - 8) % 8)
        else:
            fy = 8 + y
        for x in range(320):
            fx = x if x < 8 else (16 + x - 312 if x >= 312 else 8 + (x - 8) % 8)
            v = fr[fy * 24 + fx]
            if v: out[y * 320 + x] = v
    return out

# field types that can show their number as a row of icons (lives, goal, level, item
# count, health, counter, variable); twin: scr_ws_ui ui_field_can_repeat
REPEAT_TYPES = (2, 3, 5, 7, 8, 10, 11)
F_HEALTH, F_VAR, F_BOSS = 8, 11, 12
ICON_MAX = 40

# is field f a bar (version 30)? twin: scr_ws_ui ui_field_is_bar
def is_bar(f): return f['type'] == F_BOSS or (bool(f.get('bar_on')) and f['type'] in (F_HEALTH, F_VAR))

# a field's bar as the engine reads it (engine.s F_BAR): the full value (0 = the boss's own hits),
# then a column with 0 to 8 pixels filled; twin: scr_ws_ui ui_bar_disk
def bar_bytes(f, depth, health):
    if not is_bar(f): return b''
    full = {F_BOSS: 0, F_HEALTH: max(1, min(99, health))}.get(f['type'], max(1, min(9999, f.get('bar_full', 100))))
    fc = f.get('number_colour', -1)
    if fc < 0: fc = f['colour']
    out = struct.pack('>H', full)
    for k in range(9):
        pix = [0] * 256
        for y in range(1, 7):
            for x in range(8): pix[y * 16 + x] = fc if x < k else f.get('bar_back', 0)
        out += icon_cells(pix, False, depth)
    return out

# a field's icon settings as the disk has them: (on, big, repeat, places)
def field_icon(f):
    if not f.get('icon_on') or f['type'] == F_BOSS: return (False, False, False, 0)
    rep = bool(f.get('icon_repeat')) and f['type'] in REPEAT_TYPES and not is_bar(f)
    n = max(1, min(ICON_MAX, f.get('icon_max', 3))) if rep else 0
    return (True, f.get('icon_size', 16) == 16, rep, n)

# a HUD field as the engine reads it (engine.s F_*, 40 bytes); F_ICON is 0 here, the
# writer fills it in after the icons (icon_bytes)
# (F_BAR too); nvar = how many variables there are, namew = the columns of the bosses' names
def field_bytes(f, ncol, nvar=0, namew=0):
    lab = ('' if f['type'] == F_BOSS else f.get('label', '')).upper().encode('ascii', 'replace')[:19]
    sh = f.get('shadow', -1)
    dig = f.get('digits', 5)
    if f['type'] == 7: dig |= f.get('item', 0) << 8      # item count: the item in the high byte
    if f['type'] == F_VAR: dig |= (f['vr'] if 0 <= f.get('vr', -1) < nvar else 255) << 8
    if f['type'] == F_BOSS: dig = namew
    number_colour = max(-1, min(ncol - 1, f.get('number_colour', -1)))
    on, big, rep, n = field_icon(f)
    mode = (1 if rep else 0) | (2 if big else 0)
    if is_bar(f): mode |= 8; n = max(1, min(ICON_MAX, f.get('bar_w', 10)))
    return struct.pack('>hhhhhH20shLBB', f['type'], f['col'], f['row'], f['colour'], sh if sh >= 0 else -1, dig, lab, number_colour, 0, mode, n)

# one icon picture as the engine's cells (engine.s F_ICON): pix = 256 colour numbers
# (16 x 16, 0 = see-through; an 8 x 8 icon is the top-left corner); each 8 x 8 cell
# (1, or 4: top left, top right, bottom left, bottom right) = 8 mask bytes, then
# depth x 8 plane bytes; twin: scr_ws_ui ui_icon_disk
def icon_cells(pix, big, depth):
    out = bytearray()
    top = (1 << depth) - 1
    for cy, cx in ((0, 0), (0, 1), (1, 0), (1, 1)) if big else ((0, 0),):
        rows = [[pix[(cy * 8 + y) * 16 + cx * 8 + k] for k in range(8)] for y in range(8)]
        for r in rows:
            out.append(sum(0x80 >> k for k in range(8) if r[k]))
        for pl in range(depth):
            for r in rows:
                out.append(sum(0x80 >> k for k in range(8) if r[k] and (min(r[k], top) >> pl) & 1))
    return bytes(out)

# a field's icon block: the icon, and for a repeat field its empty picture after it
def icon_bytes(f, depth):
    on, big, rep, n = field_icon(f)
    if not on: return b''
    blob = icon_cells(f.get('icon', [0] * 256), big, depth)
    if rep: blob += icon_cells(f.get('icon_empty', [0] * 256), big, depth)
    return blob
