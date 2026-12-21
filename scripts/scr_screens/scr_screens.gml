/// ADAM - title and end screens (data block version 27, engine.s SS_* / SE_*, scr_open).
/// One picture sheet (imported IFF / PNG / BMP / GIF / JPG, up to SHEET_W_MAX x SHEET_H_MAX,
/// with its own colours: up to 32 on the A500 / 600, 256 on the A1200) holds the pictures of
/// four screens: 0 Title, 1 Lose (game over), 2 Level complete, 3 Game complete. Each screen
/// that is on copies a part of the sheet (16-pixel steps across) to a place on a 320 x 256
/// screen of its own (colour 0 round it), with the sheet's colours; the game's text for that
/// screen can be drawn over it in a colour of the sheet, and a song can play. A screen that is
/// off is text, as before. Editor: UI page, Screens tab (screens_page_draw). The same layout
/// is in tools/reference/adf_reference.py (screens_block).

#macro SCREEN_COUNT 4
#macro SHEET_W_MAX 640
#macro SHEET_H_MAX 512
#macro SS_HDR 24                 // engine.s SS_ENT
#macro SE_BYTES 16               // engine.s SE_SIZE

/// The names of the four screens, in engine order
function screen_names()
{
    return ["Title", "Lose (game over)", "Level complete", "Game complete"];
}

/// proj.screens of a new project: no sheet, every screen text only
function screens_new()
{
    var _l = [];
    for (var i = 0; i < SCREEN_COUNT; i++) { array_push(_l, screen_entry_new()); }
    return {
        w : 0,                            // the sheet's size in pixels (w a multiple of 16), 0 = no sheet
        h : 0,
        depth : 4,                        // its bitplanes: 1 << depth colours
        px : [],                          // w x h colour numbers, row by row
        pal : [],                         // its colours, 0xRRGGBB (1 << depth of them)
        list : _l                         // the four screens (screen_entry_new)
    };
}

/// One screen: off (text only), the part of the sheet it shows and where
function screen_entry_new()
{
    return {
        on : false,                       // show a part of the sheet
        text : false,                     // draw the screen's text over it (title lines, the message, "LEVEL 2")
        sx : 0,                           // the part's left edge in the sheet (a multiple of 16)
        sy : 0,                           // its top line
        w : 320,                          // its width (a multiple of 16, 16..320)
        h : 256,                          // its height (1..256)
        dx : 0,                           // where it goes on the screen (a multiple of 16)
        dy : 0,
        col : 1,                          // text colour: a colour of the sheet
        song : -1                         // song while it shows, -1 = none
    };
}

/// proj.screens from a loaded .adam (_raw = the parsed struct, or anything else): starts
/// from screens_new, takes each field of the right type and clamps it; a sheet whose pixels
/// do not match its size is dropped. Never fails.
function screens_from_loaded(_raw)
{
    var _s = screens_new();
    if (!is_struct(_raw)) { return _s; }
    var _nums = ["w", "h", "depth"];
    for (var i = 0; i < array_length(_nums); i++)
    {
        var _v = _raw[$ _nums[i]];
        if (is_numeric(_v)) { _s[$ _nums[i]] = floor(_v); }
    }
    _s.depth = clamp(_s.depth, 1, 8);
    _s.w = clamp(_s.w, 0, SHEET_W_MAX);
    _s.h = clamp(_s.h, 0, SHEET_H_MAX);
    var _px = _raw[$ "px"];
    var _pal = _raw[$ "pal"];
    if (_s.w > 0 && _s.h > 0 && (_s.w mod 16) == 0 && is_array(_px) && array_length(_px) == _s.w * _s.h && is_array(_pal))
    {
        _s.px = loadscr_clean_px(_px, (1 << _s.depth) - 1);
        for (var c = 0; c < min(256, array_length(_pal)); c++)
        {
            var _col = 0;
            if (is_numeric(_pal[c])) { _col = clamp(floor(_pal[c]), 0, 0xffffff); }
            array_push(_s.pal, _col);
        }
        while (array_length(_s.pal) < (1 << _s.depth)) { array_push(_s.pal, 0); }
    }
    else
    {
        _s.w = 0;
        _s.h = 0;
        _s.px = [];
        _s.pal = [];
    }
    var _rl = _raw[$ "list"];
    if (is_array(_rl))
    {
        for (var k = 0; k < min(SCREEN_COUNT, array_length(_rl)); k++)
        {
            var _r = _rl[k];
            if (!is_struct(_r)) { continue; }
            var _e = _s.list[k];
            var _on = _r[$ "on"];
            if (is_numeric(_on)) { _e.on = (_on != 0); }
            var _tx = _r[$ "text"];
            if (is_numeric(_tx)) { _e.text = (_tx != 0); }
            var _ek = ["sx", "sy", "w", "h", "dx", "dy", "col", "song"];
            for (var j = 0; j < array_length(_ek); j++)
            {
                var _ev = _r[$ _ek[j]];
                if (is_numeric(_ev)) { _e[$ _ek[j]] = floor(_ev); }
            }
            screen_fit(_s, _e);
        }
    }
    return _s;
}

/// True when the sheet holds a picture
function screens_has_sheet(_s)
{
    return (_s.w > 0 && _s.h > 0 && array_length(_s.px) == _s.w * _s.h && array_length(_s.pal) >= 2);
}

/// True when screen _k of project _p shows a picture (it is on and there is a sheet)
function screen_shown(_p, _k)
{
    var _s = _p.screens;
    if (_k < 0 || _k >= array_length(_s.list)) { return false; }
    return (_s.list[_k].on && screens_has_sheet(_s));
}

/// True when any screen of _p shows a picture (then the screens block goes on the disk)
function screens_any(_p)
{
    for (var k = 0; k < SCREEN_COUNT; k++)
    {
        if (screen_shown(_p, k)) { return true; }
    }
    return false;
}

/// Bitplanes a sheet may use on this machine (sprites are off while a screen shows, so
/// the A500 / 600 has all 32 colours)
function screens_max_depth(_aga)
{
    if (_aga) { return 8; }
    return 5;
}

/// Keeps screen _e's part inside sheet _s and on the screen: across in 16-pixel steps,
/// 16..320 wide, 1..256 high; text colour a colour of the sheet
function screen_fit(_s, _e)
{
    var _sw = max(16, _s.w);
    var _sh = max(1, _s.h);
    _e.w = clamp((_e.w div 16) * 16, 16, min(BD_W, _sw));
    _e.h = clamp(_e.h, 1, min(BD_H, _sh));
    _e.sx = clamp((_e.sx div 16) * 16, 0, _sw - _e.w);
    _e.sy = clamp(_e.sy, 0, _sh - _e.h);
    _e.dx = clamp((_e.dx div 16) * 16, 0, BD_W - _e.w);
    _e.dy = clamp(_e.dy, 0, BD_H - _e.h);
    _e.col = clamp(_e.col, 0, (1 << clamp(_s.depth, 1, 8)) - 1);
    _e.song = max(-1, _e.song);
}

/// Picks every screen's part after an import: a sheet of whole 320 x 256 screens (two
/// across, two down ...) gives screen k the k-th in reading order (the last again when
/// there are fewer); a smaller picture is shown whole, in the middle of the screen
function screens_auto_parts(_s)
{
    var _cx = _s.w div BD_W;
    var _cy = _s.h div BD_H;
    for (var k = 0; k < SCREEN_COUNT; k++)
    {
        var _e = _s.list[k];
        if (_cx >= 1 && _cy >= 1)
        {
            var _n = min(k, _cx * _cy - 1);
            _e.sx = (_n mod _cx) * BD_W;
            _e.sy = (_n div _cx) * BD_H;
            _e.w = BD_W;
            _e.h = BD_H;
            _e.dx = 0;
            _e.dy = 0;
        }
        else
        {
            _e.sx = 0;
            _e.sy = 0;
            _e.w = min(BD_W, _s.w);
            _e.h = min(BD_H, _s.h);
            _e.dx = ((BD_W - _e.w) div 32) * 16;
            _e.dy = (BD_H - _e.h) div 2;
        }
        screen_fit(_s, _e);
    }
}

/// Bitplanes for _n colours (at least 1)
function screens_depth_for(_n)
{
    var _d = 1;
    while ((1 << _d) < _n) { _d += 1; }
    return _d;
}

/// Imports picture file _path as the sheet of _s. An indexed picture (IFF, PNG, BMP, GIF)
/// that uses no more colours than the machine allows keeps its own colours and pixels; any
/// other (or one with too many colours) is cut down to 1 << _depth colours (median cut, dither
/// _dither as the Backdrop page). Pictures over SHEET_W_MAX x SHEET_H_MAX are made smaller
/// (true-colour) or cut (indexed). Returns "" when done, else why not.
function screens_import(_s, _path, _aga, _depth, _dither)
{
    var _md = screens_max_depth(_aga);
    var _ix = indexed_read(_path);
    if (_ix.err == "" && _ix.indexed && _ix.w > 0 && _ix.h > 0)
    {
        var _mx = 0;
        for (var i = 0; i < array_length(_ix.idx); i++) { _mx = max(_mx, _ix.idx[i]); }
        var _d = screens_depth_for(_mx + 1);
        if (_d <= _md)
        {
            var _w = min(SHEET_W_MAX, ((_ix.w + 15) div 16) * 16);
            var _h = min(SHEET_H_MAX, _ix.h);
            var _px = array_create(_w * _h, 0);
            for (var _iy = 0; _iy < _h; _iy++)
            {
                var _row = _iy * _ix.w;
                for (var _ixx = 0; _ixx < min(_w, _ix.w); _ixx++) { _px[_iy * _w + _ixx] = _ix.idx[_row + _ixx]; }
            }
            var _pal = [];
            for (var c = 0; c < (1 << _d); c++)
            {
                var _col = 0;
                if (c < array_length(_ix.pal)) { _col = _ix.pal[c]; }
                array_push(_pal, _col);
            }
            _s.w = _w;
            _s.h = _h;
            _s.depth = _d;
            _s.px = _px;
            _s.pal = _pal;
            screens_auto_parts(_s);
            return "";
        }
    }
    // true colour, or more colours than the machine shows: cut down
    var _file = _path;
    var _tmp = "";
    if (_ix.err == "" && _ix.indexed && _ix.w > 0)
    {
        // an indexed picture with too many colours: through a PNG (sprite_add reads no IFF)
        _tmp = temp_directory + "adam_sheet.png";
        if (!iff_to_png(_ix, _tmp)) { return "That picture could not be read"; }
        _file = _tmp;
    }
    var _spr = sprite_add(_file, 1, false, false, 0, 0);
    if (_spr == -1) { return "That picture could not be read"; }
    var _sw0 = sprite_get_width(_spr);
    var _sh0 = sprite_get_height(_spr);
    sprite_delete(_spr);
    var _k = min(1, SHEET_W_MAX / _sw0, SHEET_H_MAX / _sh0);
    var _ow = min(SHEET_W_MAX, ((floor(_sw0 * _k) + 15) div 16) * 16);
    var _oh = max(1, floor(_sh0 * _k));
    var _dq = clamp(_depth, 1, _md);
    var _q = picture_quantize_wh(_file, 1 << _dq, _dither, _ow, _oh, false);
    if (_tmp != "" && file_exists(_tmp)) { file_delete(_tmp); }
    if (is_undefined(_q)) { return "That picture could not be read"; }
    _s.w = _ow;
    _s.h = _oh;
    _s.depth = _dq;
    _s.px = _q.pixels;
    _s.pal = _q.pal;
    screens_auto_parts(_s);
    return "";
}

/// Bytes of chip RAM the screens take: the sheet on the disk, the screen buffer after it
function screens_bytes(_p, _gdepth)
{
    var _s = _p.screens;
    if (!screens_any(_p)) { return { sheet : 0, buffer : 0 }; }
    return { sheet : (_s.w div 8) * _s.h * _s.depth + (4 << _s.depth) + SS_HDR + SCREEN_COUNT * SE_BYTES, buffer : max(_s.depth, _gdepth) * 10240 };
}

/// Writes the screens block (engine.s SS_* / SE_*) at the end of _b when a screen of _p shows
/// a picture: header, the four SE_* entries, the palette (1 << depth longs), the sheet's planes.
/// _gdepth = the game's bitplanes, _nsongs = songs on the disk, _measure = sizes only (zeros).
/// Returns undefined (nothing written), or { off, fix (where SS_BUF goes: the screen buffer in
/// cleared memory, set by the caller), bufbytes, warn (Build page lines) }.
function screens_block(_b, _p, _gdepth, _aga, _nsongs, _measure)
{
    if (!screens_any(_p)) { return undefined; }
    var _s = _p.screens;
    var _warn = [];
    var _md = screens_max_depth(_aga);
    var _d = clamp(_s.depth, 1, _md);
    if (_s.depth > _md) { array_push(_warn, "The title / end screen picture has " + string(1 << _s.depth) + " colours; this machine shows " + string(1 << _d) + " - import it again on the UI page (Screens tab)."); }
    var _cmax = (1 << _d) - 1;
    var _bpr = _s.w div 8;
    var _bufpl = max(_d, _gdepth);
    buf_align(_b, 8);
    var _off = buffer_tell(_b);
    be16(_b, _d);                       // SS_DEPTH
    be16(_b, _bpr);                     // SS_BPR
    be16(_b, _s.h);                     // SS_H
    be16(_b, _bufpl);                   // SS_BUFPL
    be32(_b, 0);                        // SS_PAL, filled in below
    be32(_b, 0);                        // SS_IMG
    be32(_b, 0);                        // SS_BUF (the caller: cleared memory)
    var _bcon = 0x0200;                 // SS_BCON: BPLCON0 for _d planes (COLOR on)
    if (_d == 8) { _bcon |= 0x0010; }
    else { _bcon |= (_d << 12); }
    if (_aga) { _bcon |= 0x0001; }      // ECSENA, as init_display
    be16(_b, _bcon);
    be16(_b, 0);
    for (var k = 0; k < SCREEN_COUNT; k++)
    {
        var _e = struct_overlay(screen_entry_new(), _s.list[k]);
        screen_fit(_s, _e);
        var _fl = 0;
        if (screen_shown(_p, k)) { _fl |= 1; }
        if (_e.text) { _fl |= 2; }
        be16(_b, _fl);                  // SE_FLAGS
        be16(_b, _e.sx div 8);          // SE_SX (bytes)
        be16(_b, _e.sy);                // SE_SY
        be16(_b, _e.w div 8);           // SE_WB
        be16(_b, _e.h);                 // SE_H
        be16(_b, _e.dx div 8);          // SE_DX
        be16(_b, _e.dy);                // SE_DY
        buffer_write(_b, buffer_u8, min(_e.col, _cmax));     // SE_COL
        var _song = 255;
        if (_e.song >= 0 && _e.song < _nsongs) { _song = _e.song; }
        else if (_e.song >= 0 && (_fl & 1) != 0) { array_push(_warn, "The " + screen_names()[k] + " screen plays a song that does not exist - pick one on the UI page (Screens tab)."); }
        buffer_write(_b, buffer_u8, _song);     // SE_SONG
    }
    buf_align(_b, 8);
    poke32(_b, _off + 8, buffer_tell(_b));
    for (var c = 0; c <= _cmax; c++)
    {
        var _col = 0;
        if (c < array_length(_s.pal)) { _col = _s.pal[c]; }
        be32(_b, rgb_machine(_col));
    }
    buf_align(_b, 8);
    poke32(_b, _off + 12, buffer_tell(_b));
    var _plsz = _bpr * _s.h;
    if (_measure) { buf_zeros(_b, _plsz * _d); }
    else
    {
        // the planes one after another (plane 0 first), each line _bpr bytes, built a line at a time
        var _start = buffer_tell(_b);
        buf_zeros(_b, _plsz * _d);
        var _wrd = array_create(_d, 0);
        for (var _iy = 0; _iy < _s.h; _iy++)
        {
            for (var _wx = 0; _wx < _bpr div 2; _wx++)
            {
                for (var p = 0; p < _d; p++) { _wrd[p] = 0; }
                var _i0 = _iy * _s.w + _wx * 16;
                for (var b = 0; b < 16; b++)
                {
                    var _v = min(_s.px[_i0 + b], _cmax);
                    if (_v == 0) { continue; }
                    var _bit = 0x8000 >> b;
                    for (var p2 = 0; p2 < _d; p2++)
                    {
                        if (((_v >> p2) & 1) != 0) { _wrd[p2] |= _bit; }
                    }
                }
                for (var p3 = 0; p3 < _d; p3++)
                {
                    if (_wrd[p3] != 0) { poke16(_b, _start + p3 * _plsz + _iy * _bpr + _wx * 2, _wrd[p3]); }
                }
            }
        }
    }
    buf_align(_b, 8);
    return { off : _off, fix : _off + 16, bufbytes : _bufpl * 10240, warn : _warn };
}

// ---------------------------------------------------------------------------
// Editor: UI page, Screens tab
// ---------------------------------------------------------------------------

/// The sheet as a surface in its own colours (as the machine shows them), remade when the
/// sheet or its colours change (an import, Undo) or the surface is lost
function screens_sheet_surface(_s)
{
    var _key = string(_s.w) + "x" + string(_s.h) + "," + machine_cur().id;
    if (surface_exists(scr_sheet_surf) && scr_sheet_px == _s.px && scr_sheet_pal == _s.pal && scr_sheet_key == _key) { return scr_sheet_surf; }
    if (surface_exists(scr_sheet_surf)) { surface_free(scr_sheet_surf); }
    scr_sheet_surf = -1;
    scr_sheet_px = _s.px;
    scr_sheet_pal = _s.pal;
    scr_sheet_key = _key;
    if (!screens_has_sheet(_s)) { return -1; }
    scr_sheet_surf = surface_create(_s.w, _s.h);
    var _np = array_length(_s.pal);
    var _lut = array_create(_np, 0);
    for (var c = 0; c < _np; c++)
    {
        var _rgb = rgb_machine(_s.pal[c]);
        _lut[c] = 0xff000000 | (rgb_b(_rgb) << 16) | (rgb_g(_rgb) << 8) | rgb_r(_rgb);
    }
    var _n = _s.w * _s.h;
    var _buf = buffer_create(_n * 4, buffer_fixed, 1);
    for (var i = 0; i < _n; i++) { buffer_write(_buf, buffer_u32, _lut[min(_s.px[i], _np - 1)]); }
    buffer_set_surface(_buf, scr_sheet_surf, 0);
    buffer_delete(_buf);
    return scr_sheet_surf;
}

/// Frees the Screens tab's surface (the UI page's gfx free)
function screens_gfx_free()
{
    if (surface_exists(scr_sheet_surf)) { surface_free(scr_sheet_surf); }
    scr_sheet_surf = -1;
}

/// GameMaker colour of sheet colour _c
function screens_col(_s, _c)
{
    if (_c < 0 || _c >= array_length(_s.pal)) { return c_black; }
    return amiga_col(_s.pal[_c]);
}

/// Text as the engine draws it: _str in the 8 x 8 font at screen column _col, line _line,
/// _scale 1 (draw_text) or 2 (big_text), onto a preview at (_vx, _vy) drawn _sc times bigger
function screens_text_preview(_vx, _vy, _sc, _str, _col, _line, _scale, _c)
{
    if (_str == "") { return; }
    draw_font8(_vx + _col * 8 * _sc, _vy + _line * _sc, string_upper(_str), _sc * _scale, _c);
}

/// The text the engine draws over screen _k (when its 'Text over it' is on), on a preview
/// at (_vx, _vy) drawn _sc times bigger, in colour _c (GameMaker colour); _bg = colour 0
function screens_text_draw(_p, _k, _vx, _vy, _sc, _c, _bg)
{
    if (_k == 0)
    {
        // title_text: G_TITLE1 big on line 72, G_TITLE2 on row 16 (only with a title)
        if (!_p.title_on) { return; }
        var _t1 = string_copy(_p.title1, 1, 20);
        screens_text_preview(_vx, _vy, _sc, _t1, max(0, (40 - 2 * string_length(_t1)) div 2), 72, 2, _c);
        var _t2 = string_copy(_p.title2, 1, 40);
        screens_text_preview(_vx, _vy, _sc, _t2, max(0, (40 - string_length(_t2)) div 2), 128, 1, _c);
    }
    else if (_k == 2)
    {
        // the level card: "LEVEL 2" big on line 88, PRESS FIRE on row 16
        var _lt = string_copy(_p.lev_text + " 2", 1, 20);
        screens_text_preview(_vx, _vy, _sc, _lt, max(0, (40 - 2 * string_length(_lt)) div 2), 88, 2, _c);
        screens_text_preview(_vx, _vy, _sc, "PRESS FIRE", 15, 128, 1, _c);
    }
    else
    {
        // end_screen: the message in a colour-0 box, one space either side, on row 15
        var _m = _p.over_text;
        if (_k == 3) { _m = _p.win_text; }
        _m = string_copy(_m, 1, 40);
        var _mc = (40 - string_length(_m)) div 2 - 1;
        draw_rectangle_colour(_vx + max(0, _mc) * 8 * _sc, _vy + 120 * _sc, _vx + min(40, _mc + string_length(_m) + 2) * 8 * _sc - 1, _vy + 128 * _sc - 1, _bg, _bg, _bg, _bg, false);
        screens_text_preview(_vx, _vy, _sc, _m, _mc + 1, 120, 1, _c);
    }
}

/// The UI page's Screens tab, in the rect (_x1, _y1)-(_x2, _y2): left panel _lw wide (the
/// sheet: import, colours; the screen picked: on, text, colour, song, part and place), centre
/// the screen as the Amiga shows it, right panel _rw wide the whole sheet with each screen's
/// part outlined (drag the picked one to move it). Called by ws_ui_draw.
function screens_page_draw(_x1, _y1, _x2, _y2, _lw, _rw)
{
    var _s = proj.screens;
    var _aga = machine_cur().aga;
    var _md = screens_max_depth(_aga);
    var _cx1 = _x1 + _lw + 12;
    var _cx2 = _x2 - _rw - 12;
    var _has = screens_has_sheet(_s);
    scr_sel = clamp(scr_sel, 0, SCREEN_COUNT - 1);
    var _e = _s.list[scr_sel];

    // ---------------- left: the sheet, then the screen picked ----------------
    ui_panel(_x1, _y1, _x1 + _lw, _y2, "");
    ui_page_tabs(_x1, _y1, _lw);
    var _fx = _x1 + 16;
    var _fw = _lw - 32;
    var _half = floor((_fw - 8) / 2);
    var _y = _y1 + 58;
    ui_heading(_fx, _y, "Picture sheet");
    if (ui_button("scr_import", _fx, _y + 18, _half, 30, "Import...", "Import the sheet|One picture (IFF, PNG, BMP, GIF or JPG, up to " + string(SHEET_W_MAX) + " x " + string(SHEET_H_MAX) + ") that holds the screens' pictures - one big screen, or several side by side and one under another (640 x 512 holds four 320 x 256 screens). An IFF or other picture with up to " + string(1 << _md) + " colours keeps its own colours; any other is cut down to the colours on the right.", BTN_NORMAL))
    {
        // file_pick: the system box on Windows / macOS, ADAM's own on Linux (no file dialogs there)
        file_pick(false, "Pictures|*.iff;*.ilbm;*.lbm;*.png;*.bmp;*.gif;*.jpg;*.jpeg|All files|*.*", "", "Import the picture sheet", screens_import_file, 0);
    }
    scr_imp_depth = ui_stepper("scr_depth", _fx + _half + 8, _y + 18, _half, clamp(scr_imp_depth, 1, _md), 1, _md, "Colours (when importing)|Bitplanes a true-colour picture (PNG, JPG) is cut down to: 1 = 2 colours up to 5 = 32 (A1200: 8 = 256). An IFF keeps its own colours. While a screen shows, the game's sprites are off, so all of them are the picture's.");
    ui_text(_fx + _half + 8, _y + 52, string(1 << clamp(scr_imp_depth, 1, _md)) + " colours", global.TH.text_faint, fa_left, fa_top, global.f_small, 1);
    _y += 74;
    var _info = "No sheet yet: import a picture.";
    if (_has)
    {
        var _sb = screens_bytes(proj, proj.depth);
        _info = string(_s.w) + " x " + string(_s.h) + ", " + string(1 << _s.depth) + " colours. ";
        if (screens_any(proj)) { _info += "Chip RAM: " + string(ceil(_sb.sheet / 1024)) + " KB sheet + " + string(ceil(_sb.buffer / 1024)) + " KB screen."; }
        else { _info += "No screen uses it yet (not on the disk)."; }
        if (_s.depth > _md) { _info += " Too many colours for this machine: import it again."; }
    }
    ui_text_wrap(_fx, _y, _info, global.TH.text_faint, _fw, global.f_small, 1);
    _y += 50;

    ui_heading(_fx, _y, "Screen");
    var _nsel = ui_dropdown("scr_which", _fx, _y + 18, _fw, 30, screen_names(), scr_sel, "Screen|Title: before the game starts. Lose: game over. Level complete: when a level is finished, before the next one (instead of the LEVEL card). Game complete: when the game is won.");
    if (_nsel != scr_sel)
    {
        scr_sel = _nsel;
        _e = _s.list[scr_sel];
    }
    _y += 58;
    set_val(_e, "on", ui_toggle("scr_on", _fx, _y, "Show a picture", _e.on, "Show a picture|This screen shows its part of the sheet, on a screen of its own with the sheet's colours. Off: the text, as before."), "scron");
    _y += 32;
    set_val(_e, "text", ui_toggle("scr_text", _fx, _y, "Text over it", _e.text, "Text over it|Draws this screen's text over the picture: the title lines (Levels page), the game over or win message (Home page), or the next level's card. Off: the picture says it all."), "scrtext");
    _y += 34;
    ui_heading(_fx, _y, "Text colour");
    ui_heading(_fx + _half + 8, _y, "Music");
    var _nc = ui_stepper("scr_col", _fx, _y + 18, _half - 34, _e.col, 0, (1 << clamp(_s.depth, 1, 8)) - 1, "Text colour|A colour of the sheet for the text drawn over the picture.");
    if (_nc != _e.col) { set_val(_e, "col", _nc, "scrcol"); }
    var _swx = _fx + _half - 28;
    ui_rrect(_swx, _y + 18, _swx + 28, _y + 48, 6, screens_col(_s, _e.col), screens_col(_s, _e.col), 1);
    ui_rrect_line(_swx, _y + 18, _swx + 28, _y + 48, 6, global.TH.panel_edge, 1, 1);
    var _mopts = music_song_options();
    var _mcur = clamp(_e.song + 1, 0, array_length(_mopts) - 1);
    var _mnew = ui_dropdown("scr_song", _fx + _half + 8, _y + 18, _half, 30, _mopts, _mcur, "Music|A song that plays while this screen shows (it stops when fire is pressed). Make songs on the Music page.");
    if (_mnew != _mcur) { set_val(_e, "song", _mnew - 1, "scrsong"); }
    _y += 58;
    ui_heading(_fx, _y, "Part of the sheet: left, top");
    var _nsx = ui_stepper("scr_sx", _fx, _y + 18, _half, _e.sx, 0, max(0, _s.w - _e.w), "Part left|Where the part starts across the sheet, in steps of 16 pixels (or drag it on the sheet, right).");
    var _nsy = ui_stepper("scr_sy", _fx + _half + 8, _y + 18, _half, _e.sy, 0, max(0, _s.h - _e.h), "Part top|Its top line in the sheet (or drag it on the sheet, right).");
    _y += 58;
    ui_heading(_fx, _y, "Width, height");
    var _nw = ui_stepper("scr_w", _fx, _y + 18, _half, _e.w, 16, min(BD_W, max(16, _s.w)), "Part width|In steps of 16 pixels, up to 320.");
    var _nh = ui_stepper("scr_h", _fx + _half + 8, _y + 18, _half, _e.h, 1, min(BD_H, max(1, _s.h)), "Part height|In lines, up to 256.");
    _y += 58;
    ui_heading(_fx, _y, "On the screen: left, top");
    var _ndx = ui_stepper("scr_dx", _fx, _y + 18, _half, _e.dx, 0, BD_W - _e.w, "Place left|Where the part goes across the screen, in steps of 16 pixels. The rest of the screen is the sheet's colour 0.");
    var _ndy = ui_stepper("scr_dy", _fx + _half + 8, _y + 18, _half, _e.dy, 0, BD_H - _e.h, "Place top|The line it starts on. A 320 x 200 picture sits best at 28 (the middle).");
    // steppers step by one: across, a click moves a whole 16-pixel step the way it was clicked
    var _chg = false;
    if (_nsx != _e.sx) { _nsx = _e.sx + sign(_nsx - _e.sx) * 16; _chg = true; }
    if (_nw != _e.w) { _nw = _e.w + sign(_nw - _e.w) * 16; _chg = true; }
    if (_ndx != _e.dx) { _ndx = _e.dx + sign(_ndx - _e.dx) * 16; _chg = true; }
    if (_nsy != _e.sy || _nh != _e.h || _ndy != _e.dy) { _chg = true; }
    if (_chg)
    {
        undo_mark("scrpart" + string(scr_sel));
        _e.sx = _nsx;
        _e.sy = _nsy;
        _e.w = _nw;
        _e.h = _nh;
        _e.dx = _ndx;
        _e.dy = _ndy;
        screen_fit(_s, _e);
        proj_dirty = true;
    }
    _y += 58;
    if (ui_button("scr_whole", _fx, _y, _half, 30, "Fill screen", "Fill screen|The part becomes a whole 320 x 256 screen (or as much of the sheet as there is) from its top-left, placed at the top-left.", BTN_GHOST))
    {
        undo_mark("scrwhole" + string(current_time));
        _e.w = BD_W;
        _e.h = BD_H;
        _e.dx = 0;
        _e.dy = 0;
        screen_fit(_s, _e);
        proj_dirty = true;
    }
    if (ui_button("scr_centre", _fx + _half + 8, _y, _half, 30, "Centre", "Centre|Puts the part in the middle of the screen.", BTN_GHOST))
    {
        undo_mark("scrcentre" + string(current_time));
        _e.dx = ((BD_W - _e.w) div 32) * 16;
        _e.dy = (BD_H - _e.h) div 2;
        screen_fit(_s, _e);
        proj_dirty = true;
    }

    // ---------------- centre: the screen as the Amiga shows it ----------------
    ui_panel(_cx1, _y1, _cx2, _y2, "Preview: " + screen_names()[scr_sel]);
    var _pw = _cx2 - _cx1 - 32;
    var _ph = _y2 - _y1 - 50 - 80;
    var _sc = max(1, floor(min(_pw / BD_W, _ph / BD_H) * 4) / 4);
    var _vx = floor((_cx1 + _cx2 - BD_W * _sc) / 2);
    var _vy = _y1 + 54;
    ui_rrect(_vx - 6, _vy - 6, _vx + BD_W * _sc + 6, _vy + BD_H * _sc + 6, 10, c_black, c_black, 0.35);
    var _surf = screens_sheet_surface(_s);
    var _shown = (_e.on && _has);
    if (_shown)
    {
        var _bg = screens_col(_s, 0);
        draw_rectangle_colour(_vx, _vy, _vx + BD_W * _sc - 1, _vy + BD_H * _sc - 1, _bg, _bg, _bg, _bg, false);
        gpu_set_texfilter(false);
        if (surface_exists(_surf)) { draw_surface_part_ext(_surf, _e.sx, _e.sy, _e.w, _e.h, _vx + _e.dx * _sc, _vy + _e.dy * _sc, _sc, _sc, c_white, 1); }
        gpu_set_texfilter(true);
        if (_e.text) { screens_text_draw(proj, scr_sel, _vx, _vy, _sc, screens_col(_s, _e.col), _bg); }
    }
    else
    {
        draw_rectangle_colour(_vx, _vy, _vx + BD_W * _sc - 1, _vy + BD_H * _sc - 1, c_black, c_black, c_black, c_black, false);
        var _why = "This screen is text, as before: switch on 'Show a picture' (left).";
        if (!_has) { _why = "Import a picture sheet (left) to give the title and end screens pictures."; }
        ui_text_wrap(_vx + 24, _vy + BD_H * _sc / 2 - 20, _why, global.TH.text_dim, BD_W * _sc - 48, global.f_body, 1);
    }
    ui_register("scr_preview", _vx, _vy, _vx + BD_W * _sc, _vy + BD_H * _sc, "Preview|The screen as the Amiga shows it: the part of the sheet in its place, colour 0 round it, and the text when 'Text over it' is on (the title and messages come from the Levels and Home pages).");
    var _note = "Title: before the game. Lose: game over. Level complete: between levels (instead of the LEVEL card). Game complete: the game is won. Each waits for fire.";
    ui_text_wrap(_cx1 + 16, _vy + BD_H * _sc + 18, _note, global.TH.text_faint, _cx2 - _cx1 - 32, global.f_small, 1);

    // ---------------- right: the sheet, each screen's part outlined ----------------
    var _rx = _x2 - _rw;
    ui_panel(_rx, _y1, _x2, _y2, "Sheet");
    if (!_has || !surface_exists(_surf))
    {
        ui_text_wrap(_rx + 20, _y1 + 60, "No sheet yet. Import one picture holding your screens' pictures: one screen, or several side by side and one under another.", global.TH.text_dim, _rw - 40, global.f_small, 1);
        return;
    }
    var _gw = _rw - 40;
    var _ssc = min(_gw / _s.w, (_y2 - _y1 - 120) / _s.h);
    var _gx = _rx + 20 + floor((_gw - _s.w * _ssc) / 2);
    var _gy = _y1 + 54;
    gpu_set_texfilter(true);
    draw_surface_ext(_surf, _gx, _gy, _ssc, _ssc, 0, c_white, 1);
    draw_set_alpha(0.6);
    draw_rectangle_colour(_gx - 1, _gy - 1, _gx + _s.w * _ssc, _gy + _s.h * _ssc, global.TH.panel_edge, global.TH.panel_edge, global.TH.panel_edge, global.TH.panel_edge, true);
    draw_set_alpha(1);
    var _hot = ui_register("scr_sheet", _gx, _gy, _gx + _s.w * _ssc, _gy + _s.h * _ssc, "Sheet|The whole picture. Each screen's part is outlined with its number; drag the picked one (bright) to choose what it shows, or click another to pick it.");
    for (var k = 0; k < SCREEN_COUNT; k++)
    {
        var _q = _s.list[k];
        if (!_q.on && k != scr_sel) { continue; }
        var _qx = _gx + _q.sx * _ssc;
        var _qy = _gy + _q.sy * _ssc;
        var _qc = global.TH.text_faint;
        if (k == scr_sel) { _qc = global.TH.accent; }
        draw_rectangle_colour(_qx, _qy, _qx + _q.w * _ssc - 1, _qy + _q.h * _ssc - 1, _qc, _qc, _qc, _qc, true);
        ui_text(_qx + 3, _qy + 2, string(k + 1), _qc, fa_left, fa_top, global.f_small, 1);
        if (_hot && ui_pressed && !scr_drag && point_in_rectangle(ui_mx, ui_my, _qx, _qy, _qx + _q.w * _ssc, _qy + _q.h * _ssc) && (k == scr_sel || !point_in_rectangle(ui_mx, ui_my, _gx + _e.sx * _ssc, _gy + _e.sy * _ssc, _gx + (_e.sx + _e.w) * _ssc, _gy + (_e.sy + _e.h) * _ssc)))
        {
            ui_take_click();
            scr_sel = k;
            scr_drag = true;
            scr_drag_dx = ui_mx - _qx;
            scr_drag_dy = ui_my - _qy;
            undo_mark("scrdrag" + string(current_time));
        }
    }
    if (scr_drag)
    {
        if (!ui_held) { scr_drag = false; }
        else
        {
            var _de = _s.list[scr_sel];
            _de.sx = round((ui_mx - scr_drag_dx - _gx) / _ssc / 16) * 16;
            _de.sy = round((ui_my - scr_drag_dy - _gy) / _ssc);
            screen_fit(_s, _de);
            proj_dirty = true;
        }
    }
    var _pe = _s.list[scr_sel];
    ui_text_wrap(_rx + 20, _gy + _s.h * _ssc + 14, "Screen " + string(scr_sel + 1) + ": " + string(_pe.w) + " x " + string(_pe.h) + " from (" + string(_pe.sx) + ", " + string(_pe.sy) + ")", global.TH.text_dim, _gw, global.f_small, 1);
}

/// The Screens tab's Import... once a file is picked (file_pick): the sheet from it, and the
/// screen picked shows it when it is the first import
function screens_import_file(_f, _unused)
{
    var _s = proj.screens;
    var _e = _s.list[scr_sel];
    var _first = !screens_any(proj);
    undo_mark("scrimp" + string(current_time));
    var _err = screens_import(_s, _f, machine_cur().aga, scr_imp_depth, clamp(bd_dither, 0, 2));
    if (_err == "")
    {
        if (_first) { _e.on = true; }
        proj_dirty = true;
        toast("Sheet imported: " + string(_s.w) + " x " + string(_s.h) + ", " + string(1 << _s.depth) + " colours", 0);
    }
    else { toast(_err, 1); }
}
