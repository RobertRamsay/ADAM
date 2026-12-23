/// ADAM - UI page (Lite and Pro): a custom HUD for the game - a panel strip at the
/// top or bottom of the screen (1 to 6 text rows), drawn with a 9-slice frame
/// (24 x 24 pixels: corners, edges and a fill that repeats), a font style (or
/// a font drawn here) and the fields: score, lives, goal, the tile carried,
/// the level and plain text, each with its own place, colour and shadow.
///
/// Engine side: data block version 7, H_UI / UI_* / F_* in engine.s. The same
/// rules are in tools/reference/ui_ref.py (font styles, frame presets, panel).

#macro UI_ROWS_MAX 6
#macro UI_LABEL_MAX 19
#macro UI_ICON_MAX 40       // places of a repeat field, columns of a bar (engine.s F_IMAX)
#macro UI_F_HEALTH 8        // field types named in more than one place (ui_field_types)
#macro UI_F_VAR 11
#macro UI_F_BOSS 12
#macro BOSS_NAME_LEN 16     // letters of a boss's name on its bar (engine.s BO_NAME)

/// Names of the HUD font styles, in the order of ui.font_style (0..5; 5 = Custom,
/// the 512 bytes in ui.font). ui_font_bytes makes the others from global.FONT8;
/// ui_ref.font_bytes in tools/reference does the same.
function ui_font_styles()
{
    return ["ADAM", "Bold", "Thin", "Italic", "Bold italic", "Custom (drawn here)"];
}

/// Names of the frame presets (ui.style), each drawn by ui_frame_rgb (= ui_ref.frame_rgb).
function ui_frame_styles()
{
    return ["Metal", "Wood", "Stone", "Neon", "Parchment", "Window"];
}

/// Names of the HUD field types, in the order of field.type. On disk this is
/// the F_* type word the engine's HUD drawer switches on (engine.s, H_UI).
function ui_field_types()
{
    return ["Text", "Score", "Lives", "Goal", "Tile carried", "Level", "Tool", "Item count", "Health", "Time left", "Counter", "Variable", "Boss bar"];
}

/// The custom HUD of a new project: off (the standard HUD is used)
function ui_new()
{
    return {
        on : false,                         // use the custom HUD
        bottom : false,                     // the panel at the bottom (a tile world always has it at the top)
        rows : 1,                           // text rows, 8 lines each
        frame_on : true,                    // draw the 9-slice frame
        style : "Metal",                    // the preset the frame came from ("Custom" once drawn on)
        frame : array_create(576, 0),       // 24 x 24 colour numbers, 0 = see-through
        font_style : 0,                     // ui_font_styles()
        font : [],                          // 64 x 8 bytes when font_style is Custom
        fields : [],                        // ui_field_new()
        pic_src : 0,                        // the strip's picture: 0 the backdrop's rows, 1 a part of the Screens sheet
        pic_sx : 0,                         // that part's top-left in the sheet (320 wide, rows x 8 high)
        pic_sy : 0
    };
}

/// A new HUD field of type _type (ui_field_types index): column 1, row 0 of the panel,
/// colour 1, numbers use the label colour, no shadow, 5 digits, no icon.
/// Icon (version 28): icon / icon_empty = 16 x 16 colour numbers (0 = see-through; an
/// 8 x 8 icon is the top-left corner); icon_repeat = the number as icon_max places of
/// icons (the empty picture where there are none; ui_field_can_repeat types only).
function ui_field_new(_type)
{
    return {
        type : _type, label : "", col : 1, row : 0, colour : 1, number_colour : -1, shadow : -1, digits : 5,
        item : 0,                           // type 7's item
        vr : VAR_NONE,                      // type 11's variable (its place in proj.vars, VAR_GONE = deleted)
        bar_on : false,                     // health or a variable as a bar (a boss's always is one)
        bar_w : 10,                         // the bar's text columns, 1..UI_ICON_MAX
        bar_full : 100,                     // the variable's value that fills it (health: what a life starts with)
        bar_back : 0,                       // colour of the empty part, 0 = see-through
        icon_on : false,                    // an icon before the label, or (icon_repeat) in place of the number
        icon_size : 16,                     // 8 or 16 pixels
        icon : array_create(256, 0),
        icon_empty : array_create(256, 0),
        icon_repeat : false,
        icon_max : 3                        // a repeat field's places, 1..UI_ICON_MAX
    };
}

/// True when a field of type _type can show its number as a row of icons
/// (lives, goal, level, item count, health, counter, variable; ui_ref.REPEAT_TYPES)
function ui_field_can_repeat(_type)
{
    return (_type == 2 || _type == 3 || _type == 5 || _type == 7 || _type == 8 || _type == 10 || _type == UI_F_VAR);
}

/// True when a field of type _type can show its number as a bar that fills up
function ui_field_can_bar(_type)
{
    return (_type == UI_F_HEALTH || _type == UI_F_VAR);
}

/// Is field _fd drawn as a bar (version 30)? A boss's hits always are
function ui_field_is_bar(_fd)
{
    return (_fd.type == UI_F_BOSS || (_fd.bar_on && ui_field_can_bar(_fd.type)));
}

/// The number that fills field _fd's bar: health what a life starts with, a boss 0 = its own hits
function ui_bar_full(_fd)
{
    if (_fd.type == UI_F_BOSS) { return 0; }
    if (_fd.type == UI_F_HEALTH) { return clamp(proj.health, 1, HEALTH_MAX); }
    return clamp(_fd.bar_full, 1, VAR_TOP);
}

/// One column of field _fd's bar as an icon picture, its first _fill (0..8) pixels filled
function ui_bar_cell(_fd, _fill)
{
    var _pix = array_create(256, 0);
    var _fc = _fd.colour;
    if (_fd.number_colour >= 0) { _fc = _fd.number_colour; }
    for (var _py = 1; _py < 7; _py++)
    {
        for (var _px = 0; _px < 8; _px++)
        {
            if (_px < _fill) { _pix[_py * 16 + _px] = _fc; }
            else { _pix[_py * 16 + _px] = _fd.bar_back; }
        }
    }
    return _pix;
}

/// Field _fd's bar for the disk (bytes; [] = it has none): engine.s F_BAR, the full value (a
/// word), then the column with 0 to 8 pixels filled (ui_ref.bar_bytes)
function ui_bar_disk(_fd, _ncol, _depth)
{
    var _out = [];
    if (!ui_field_is_bar(_fd)) { return _out; }
    var _full = ui_bar_full(_fd);
    array_push(_out, _full >> 8, _full & 255);
    for (var k = 0; k <= 8; k++) { ui_icon_cells(_out, ui_bar_cell(_fd, k), false, _ncol, _depth); }
    return _out;
}

/// A field's icon as the disk has it: { on, big, rep, places, mode } (F_IMODE = mode,
/// F_IMAX = places, or a bar's columns); ui_ref.field_icon
function ui_field_icon_disk(_fd)
{
    var _r = { on : false, big : false, rep : false, places : 0, mode : 0 };
    if (ui_field_is_bar(_fd))
    {
        _r.mode = 8;
        _r.places = clamp(_fd.bar_w, 1, UI_ICON_MAX);
    }
    if (!_fd.icon_on || _fd.type == UI_F_BOSS) { return _r; }
    _r.on = true;
    _r.big = (_fd.icon_size == 16);
    _r.rep = (_fd.icon_repeat && ui_field_can_repeat(_fd.type) && !ui_field_is_bar(_fd));
    if (_r.rep) { _r.places = clamp(_fd.icon_max, 1, UI_ICON_MAX); }
    if (_r.rep) { _r.mode = _r.mode | 1; }
    if (_r.big) { _r.mode = _r.mode | 2; }
    return _r;
}

/// One icon picture (_pix: 256 colour numbers) as the engine's 8 x 8 cells (engine.s
/// F_ICON; 1 cell, or 4 for 16 x 16: top left, top right, bottom left, bottom right),
/// each 8 mask bytes then _depth x 8 plane bytes, pushed onto _out (ui_ref.icon_cells)
function ui_icon_cells(_out, _pix, _big, _ncol, _depth)
{
    var _nc = 1;
    if (_big) { _nc = 4; }
    for (var c = 0; c < _nc; c++)
    {
        var _ox = (c mod 2) * 8;
        var _oy = (c div 2) * 8;
        for (var _ly = 0; _ly < 8; _ly++)
        {
            var _m = 0;
            for (var k = 0; k < 8; k++)
            {
                if (_pix[(_oy + _ly) * 16 + _ox + k] != 0) { _m = _m | (0x80 >> k); }
            }
            array_push(_out, _m);
        }
        for (var pl = 0; pl < _depth; pl++)
        {
            for (var _ly2 = 0; _ly2 < 8; _ly2++)
            {
                var _pb = 0;
                for (var k2 = 0; k2 < 8; k2++)
                {
                    var _v = _pix[(_oy + _ly2) * 16 + _ox + k2];
                    if (_v != 0 && ((min(_v, _ncol - 1) >> pl) & 1) != 0) { _pb = _pb | (0x80 >> k2); }
                }
                array_push(_out, _pb);
            }
        }
    }
}

/// A field's icon block for the disk (bytes; [] = no icon): the icon, and for a repeat
/// field its empty picture after it (ui_ref.icon_bytes)
function ui_icon_disk(_fd, _ncol, _depth)
{
    var _out = [];
    var _io = ui_field_icon_disk(_fd);
    if (!_io.on) { return _out; }
    ui_icon_cells(_out, _fd.icon, _io.big, _ncol, _depth);
    if (_io.rep) { ui_icon_cells(_out, _fd.icon_empty, _io.big, _ncol, _depth); }
    return _out;
}

/// Text columns a field's icons take: before the label (lead) and in place of the number (row)
function ui_field_icon_cols(_fd)
{
    var _r = { lead : 0, row : 0 };
    var _io = ui_field_icon_disk(_fd);
    if (!_io.on) { return _r; }
    var _w = 1;
    if (_io.big) { _w = 2; }
    if (_io.rep) { _r.row = _w * _io.places; }
    else { _r.lead = _w; }
    return _r;
}

/// The number a repeat field shows as icons in the preview (sample values, as ui_field_parts)
function ui_field_icon_sample(_fd)
{
    switch (_fd.type)
    {
        case 2: return 3;
        case 3: return 5;
        case 5: return 1;
        case 7:
            if (_fd.item >= array_length(proj.items)) { return 0; }
            return min(proj.items[_fd.item].max, 2);
        case 8: return proj.health;
        case 10: return 2;
        case UI_F_VAR:
            if (!var_ok(_fd.vr)) { return 0; }
            return proj.vars[_fd.vr].start;
        case UI_F_BOSS: return 2;
    }
    return 0;
}

/// Pixels field _fd's bar is filled in the preview, as engine.s ui_bar works them out. A variable
/// that starts at 0 is shown half full, a boss (its hits are 0 here) at two thirds
function ui_bar_sample(_fd)
{
    var _w = clamp(_fd.bar_w, 1, UI_ICON_MAX) * 8;
    if (_fd.type == UI_F_BOSS) { return floor(_w * 2 / 3); }
    var _v = ui_field_icon_sample(_fd);
    var _full = ui_bar_full(_fd);
    if (_v == 0 && _fd.type == UI_F_VAR) { _v = _full / 2; }
    if (_v <= 0) { return 0; }
    return max(1, floor(min(_v, _full) * _w / _full));
}

/// The custom HUD of a loaded project, made safe
function ui_from_loaded(_raw)
{
    var _u = ui_new();
    if (!is_struct(_raw)) { return _u; }
    struct_overlay(_u, _raw);
    if (!is_bool(_u.on)) { _u.on = (is_numeric(_u.on) && _u.on != 0); }
    if (!is_bool(_u.bottom)) { _u.bottom = (is_numeric(_u.bottom) && _u.bottom != 0); }
    if (!is_bool(_u.frame_on)) { _u.frame_on = (is_numeric(_u.frame_on) && _u.frame_on != 0); }
    if (!is_numeric(_u.rows)) { _u.rows = 1; }
    _u.rows = clamp(floor(_u.rows), 1, UI_ROWS_MAX);
    if (!is_string(_u.style)) { _u.style = "Metal"; }
    if (!is_array(_u.frame) || array_length(_u.frame) != 576) { _u.frame = array_create(576, 0); }
    for (var i = 0; i < 576; i++)
    {
        if (!is_numeric(_u.frame[i])) { _u.frame[i] = 0; }
        _u.frame[i] = clamp(floor(_u.frame[i]), 0, PAL_MAX - 1);
    }
    if (!is_numeric(_u.font_style)) { _u.font_style = 0; }
    _u.font_style = clamp(floor(_u.font_style), 0, 5);
    if (!is_array(_u.font) || array_length(_u.font) != 512) { _u.font = []; }
    if (_u.font_style == 5 && array_length(_u.font) != 512) { _u.font_style = 0; }
    if (!is_numeric(_u.pic_src)) { _u.pic_src = 0; }
    _u.pic_src = clamp(floor(_u.pic_src), 0, 1);
    if (!is_numeric(_u.pic_sx)) { _u.pic_sx = 0; }
    if (!is_numeric(_u.pic_sy)) { _u.pic_sy = 0; }
    _u.pic_sx = clamp(floor(_u.pic_sx), 0, SHEET_W_MAX);
    _u.pic_sy = clamp(floor(_u.pic_sy), 0, SHEET_H_MAX);
    var _fl = [];
    if (is_array(_u.fields))
    {
        for (var f = 0; f < min(16, array_length(_u.fields)); f++)
        {
            var _src = _u.fields[f];
            if (!is_struct(_src)) { continue; }
            var _fd = struct_overlay(ui_field_new(0), _src);
            if (!is_numeric(_fd.type)) { _fd.type = 0; }
            _fd.type = clamp(floor(_fd.type), 0, UI_F_BOSS);
            if (!is_numeric(_fd.item)) { _fd.item = 0; }
            _fd.item = clamp(floor(_fd.item), 0, ITEM_MAX - 1);
            if (!is_numeric(_fd.vr)) { _fd.vr = VAR_NONE; }     // (vars_fix_hud checks which one)
            if (!is_bool(_fd.bar_on)) { _fd.bar_on = (is_numeric(_fd.bar_on) && _fd.bar_on != 0); }
            if (!is_numeric(_fd.bar_w)) { _fd.bar_w = 10; }
            _fd.bar_w = clamp(floor(_fd.bar_w), 1, UI_ICON_MAX);
            if (!is_numeric(_fd.bar_full)) { _fd.bar_full = 100; }
            _fd.bar_full = clamp(floor(_fd.bar_full), 1, VAR_TOP);
            if (!is_numeric(_fd.bar_back)) { _fd.bar_back = 0; }
            _fd.bar_back = clamp(floor(_fd.bar_back), 0, PAL_MAX - 1);
            if (!is_string(_fd.label)) { _fd.label = ""; }
            _fd.label = string_upper(string_copy(_fd.label, 1, UI_LABEL_MAX));
            if (!is_numeric(_fd.col)) { _fd.col = 0; }
            _fd.col = clamp(floor(_fd.col), 0, 39);
            if (!is_numeric(_fd.row)) { _fd.row = 0; }
            _fd.row = clamp(floor(_fd.row), 0, UI_ROWS_MAX - 1);
            if (!is_numeric(_fd.colour)) { _fd.colour = 1; }
            _fd.colour = clamp(floor(_fd.colour), 0, PAL_MAX - 1);
            if (!is_numeric(_fd.number_colour)) { _fd.number_colour = -1; }
            _fd.number_colour = clamp(floor(_fd.number_colour), -1, PAL_MAX - 1);
            if (!is_numeric(_fd.shadow)) { _fd.shadow = -1; }
            _fd.shadow = clamp(floor(_fd.shadow), -1, PAL_MAX - 1);
            if (!is_numeric(_fd.digits)) { _fd.digits = 5; }
            _fd.digits = clamp(floor(_fd.digits), 1, 6);
            if (!is_bool(_fd.icon_on)) { _fd.icon_on = (is_numeric(_fd.icon_on) && _fd.icon_on != 0); }
            if (!is_bool(_fd.icon_repeat)) { _fd.icon_repeat = (is_numeric(_fd.icon_repeat) && _fd.icon_repeat != 0); }
            if (!is_numeric(_fd.icon_size) || _fd.icon_size != 8) { _fd.icon_size = 16; }
            if (!is_numeric(_fd.icon_max)) { _fd.icon_max = 3; }
            _fd.icon_max = clamp(floor(_fd.icon_max), 1, UI_ICON_MAX);
            _fd.icon = ui_icon_from_loaded(_fd.icon);
            _fd.icon_empty = ui_icon_from_loaded(_fd.icon_empty);
            array_push(_fl, _fd);
        }
    }
    _u.fields = _fl;
    return _u;
}

/// An icon picture from a loaded project, made safe: 256 colour numbers
function ui_icon_from_loaded(_raw)
{
    var _out = array_create(256, 0);
    if (!is_array(_raw)) { return _out; }
    for (var i = 0; i < min(256, array_length(_raw)); i++)
    {
        if (is_numeric(_raw[i])) { _out[i] = clamp(floor(_raw[i]), 0, PAL_MAX - 1); }
    }
    return _out;
}

/// The font the HUD is drawn with: 64 characters (32..95) x 8 rows of 8 pixels
function ui_font_bytes(_u)
{
    var _st = _u.font_style;
    if (_st == 5 && array_length(_u.font) == 512) { return _u.font; }
    var _out = array_create(512, 0);
    for (var c = 0; c < 64; c++)
    {
        for (var i = 0; i < 8; i++)
        {
            var _r = global.FONT8[c * 8 + i];
            if (_st == 1 || _st == 4) { _r = (_r | (_r >> 1)) & 255; }
            if (_st == 2) { _r = _r & ~(_r >> 1) & 255; }
            if (_st == 3 || _st == 4)
            {
                if (i < 3) { _r = _r >> 1; }
                else if (i >= 5) { _r = (_r << 1) & 255; }
            }
            _out[c * 8 + i] = _r;
        }
    }
    return _out;
}

/// Colour (0xRRGGBB) of pixel (_x, _y) of a frame preset's 24 x 24 picture, or -1 = see-through
function ui_frame_rgb(_style, _x, _y)
{
    var _d = min(_x, _y, 23 - _x, 23 - _y);
    var _lt = (min(_x, _y) <= min(23 - _x, 23 - _y));     // the top / left side: the lit bevel
    var _mx = _x mod 8;
    var _my = _y mod 8;
    switch (_style)
    {
        case "Metal":
            if (_d == 0) { return 0x202430; }
            if (_d == 1)
            {
                if (_lt) { return 0xd0d8e8; }
                return 0x404858;
            }
            if ((_x == 4 || _x == 19) && (_y == 4 || _y == 19)) { return 0xe8f0ff; }
            if ((_x == 5 || _x == 20) && (_y == 5 || _y == 20)) { return 0x303440; }
            if ((_mx + _my) mod 4 != 0) { return 0x687080; }
            return 0x5c6474;
        case "Wood":
            if (_d == 0) { return 0x301808; }
            if (_d == 1)
            {
                if (_lt) { return 0xb07840; }
                return 0x583018;
            }
            if ((_my * 3 + _mx div 3) mod 7 == 0) { return 0x6a3c1c; }
            return 0x8a5228;
        case "Stone":
            if (_d == 0) { return 0x282830; }
            if (_d == 1)
            {
                if (_lt) { return 0x9c9ca8; }
                return 0x48484f;
            }
            var _off = 0;
            if ((_y div 4) mod 2 == 1) { _off = 4; }
            if (_y mod 4 == 3 || (_mx + _off) mod 8 == 7) { return 0x4a4a52; }
            return 0x7a7a84;
        case "Neon":
            if (_d == 0) { return 0xc020d0; }
            if (_d == 2) { return 0x40f0ff; }
            return 0x100820;
        case "Parchment":
            if (_d <= 1) { return 0x704018; }
            if (_d == 2) { return 0xa07040; }
            if ((_x * 7 + _y * 13) mod 11 == 0) { return 0xd4c08c; }
            return 0xecdcaa;
        case "Window":
            if (_d == 0) { return 0xffffff; }
            if (_d == 1) { return 0x6080b0; }
            return -1;
    }
    return -1;
}

/// A frame preset in the project's own colours (the nearest backdrop colours)
function ui_frame_preset(_style)
{
    var _ncol = 1 << clamp(proj.depth, 1, machine_cur().max_depth);
    var _out = array_create(576, 0);
    for (var _py = 0; _py < 24; _py++)
    {
        for (var _px = 0; _px < 24; _px++)
        {
            var _c = ui_frame_rgb(_style, _px, _py);
            if (_c >= 0) { _out[_py * 24 + _px] = pal_nearest(proj, _c, _ncol); }
        }
    }
    return _out;
}

/// First text row of the panel on the screen (32 rows of 8 lines). A tile world and a
/// scrolling game always have it at the top (the copper split; scr_adf writes it so), so
/// the panel picture and the preview use the backdrop's top rows there too.
function ui_row0(_u)
{
    if (_u.bottom && !proj.tiles_on && !scroll_on_disk(proj)) { return 32 - _u.rows; }
    return 0;
}

/// The HUD strip as the Amiga shows it before any text: the backdrop's rows, or
/// (pic_src 1) a full-width part of the Screens sheet (ui_panel_sheet), with the
/// 9-slice frame on top (0 in the frame lets what is under it through). _p = the project
/// (pixels, pal, screens), _ncol its colours. Twin: ui_ref.panel_pixels.
function ui_panel_pixels(_u, _p, _ncol)
{
    var _h = _u.rows * 8;
    var _y0 = ui_row0(_u) * 8;
    var _out = array_create(320 * _h, 0);
    array_copy(_out, 0, _p.pixels, _y0 * 320, 320 * _h);
    ui_panel_sheet(_u, _p, _ncol, _out);
    if (!_u.frame_on) { return _out; }
    for (var _py = 0; _py < _h; _py++)
    {
        var _fy = 8 + _py;
        if (_h >= 16)
        {
            if (_py < 8) { _fy = _py; }
            else if (_py >= _h - 8) { _fy = 16 + _py - (_h - 8); }
            else { _fy = 8 + (_py - 8) mod 8; }
        }
        for (var _px = 0; _px < 320; _px++)
        {
            var _fx = 8 + (_px - 8) mod 8;
            if (_px < 8) { _fx = _px; }
            else if (_px >= 312) { _fx = 16 + _px - 312; }
            var _v = _u.frame[_fy * 24 + _fx];
            if (_v != 0) { _out[_py * 320 + _px] = _v; }
        }
    }
    return _out;
}

/// True when the HUD strip shows a part of the Screens sheet (picked, and there is one)
function ui_panel_from_sheet(_u, _p)
{
    return (_u.pic_src == 1 && screens_has_sheet(_p.screens));
}

/// Keeps the HUD's part of the Screens sheet inside it: 320 wide (the whole sheet when it
/// is narrower) and the panel's height, from (pic_sx, pic_sy)
function ui_pic_fit(_u, _s)
{
    _u.pic_sx = clamp(_u.pic_sx, 0, max(0, _s.w - BD_W));
    _u.pic_sy = clamp(_u.pic_sy, 0, max(0, _s.h - _u.rows * 8));
}

/// Copies the HUD's part of the Screens sheet into panel picture _out (320 x rows x 8),
/// each sheet colour as the nearest backdrop colour (sheet colour 0 stays colour 0);
/// outside the sheet the backdrop stays. Nothing when the strip shows the backdrop.
function ui_panel_sheet(_u, _p, _ncol, _out)
{
    if (!ui_panel_from_sheet(_u, _p)) { return; }
    var _s = _p.screens;
    var _h = _u.rows * 8;
    var _sx = clamp(_u.pic_sx, 0, max(0, _s.w - BD_W));
    var _sy = clamp(_u.pic_sy, 0, max(0, _s.h - _h));
    var _cmap = array_create(array_length(_s.pal), 0);
    for (var c = 1; c < array_length(_s.pal); c++) { _cmap[c] = pal_nearest(_p, _s.pal[c], _ncol); }
    var _rh = min(_h, _s.h - _sy);
    var _rw = min(BD_W, _s.w - _sx);
    for (var _py = 0; _py < _rh; _py++)
    {
        var _src = (_sy + _py) * _s.w + _sx;
        for (var _px = 0; _px < _rw; _px++) { _out[@ _py * 320 + _px] = _cmap[_s.px[_src + _px]]; }
    }
}

/// Fields like the standard HUD (score, goal, lives; the tile carried when digging)
function ui_default_fields()
{
    var _f = [];
    var _hc = clamp(proj.hud_colour, 1, max(1, pal_count() - 1));
    if (proj.show_score)
    {
        var _s = ui_field_new(1);
        _s.label = "SCORE ";
        _s.col = 1;
        _s.colour = _hc;
        array_push(_f, _s);
    }
    if (proj.goal_on)
    {
        var _g = ui_field_new(3);
        _g.col = 15;
        _g.colour = _hc;
        array_push(_f, _g);
    }
    if (proj.tiles_on && proj.tile_dig)
    {
        var _t = ui_field_new(4);
        _t.col = 24;
        _t.colour = _hc;
        array_push(_f, _t);
    }
    if (proj.show_lives)
    {
        var _l = ui_field_new(2);
        _l.label = "LIVES ";
        _l.col = 31;
        _l.digits = 1;
        _l.colour = _hc;
        array_push(_f, _l);
    }
    return _f;
}

/// Sample text before the number, and the number itself (as the Amiga draws them)
function ui_field_parts(_f)
{
    var _lab = _f.label;
    switch (_f.type)
    {
        case 0: return [_lab, ""];
        case 1: return [_lab, string_replace_all(string_format(1230 mod power(10, _f.digits), _f.digits, 0), " ", "0")];
        case 2: return [_lab, string_replace_all(string_format(3, _f.digits, 0), " ", "0")];
        case 3:
            if (!proj.goal_on) { return ["", ""]; }
            if (_lab == "") { _lab = string_upper(proj.goal_label) + " "; }
            return [_lab, "05/" + string_replace_all(string_format(proj.goal mod 100, 2, 0), " ", "0")];
        case 4:
            if (!(proj.tiles_on && proj.tile_dig)) { return ["", ""]; }
            var _tn = "DIRT";
            if (array_length(proj.tiles) > 1) { _tn = string_copy(proj.tiles[1].name + "    ", 1, 4); }
            return [_lab + _tn + " ", "03"];
        case 5: return [_lab, string_replace_all(string_format(1, _f.digits, 0), " ", "0")];
        case 6:
            if (!(proj.tiles_on && proj.tile_dig) || array_length(proj.tools) == 0) { return ["", ""]; }
            return [_lab + string_copy(proj.tools[0].name + "        ", 1, 8), ""];
        case 7:
            if (_f.item >= array_length(proj.items)) { return ["", ""]; }
            if (_lab == "") { _lab = proj.items[_f.item].name + " "; }
            return [_lab, string_replace_all(string_format(min(proj.items[_f.item].max, 2) mod power(10, _f.digits), _f.digits, 0), " ", "0")];
        case 8:
            if (proj.health <= 0) { return ["", ""]; }
            return [_lab, string_replace_all(string_format(proj.health mod power(10, _f.digits), _f.digits, 0), " ", "0")];
        case 9:
            if (proj.level_time[0] <= 0) { return ["", ""]; }     // only on a level with a time limit
            return [_lab, string_replace_all(string_format(proj.level_time[0] mod power(10, _f.digits), _f.digits, 0), " ", "0")];
        case 10: return [_lab, string_repeat("0", _f.digits)];
        case UI_F_VAR:
            if (!var_ok(_f.vr)) { return ["", ""]; }        // empty until one is picked
            return [_lab, string_replace_all(string_format(proj.vars[_f.vr].start mod power(10, _f.digits), _f.digits, 0), " ", "0")];
        case UI_F_BOSS: return [string_copy(boss_sample_name() + string_repeat(" ", BOSS_NAME_LEN + 1), 1, boss_name_cols(proj.actors)), ""];
    }
    return [_lab, ""];
}

function ui_field_text(_f)
{
    var _parts = ui_field_parts(_f);
    if (_f.type == UI_F_VAR && !var_ok(_f.vr)) { return "nothing - pick a variable"; }
    if (_f.type == UI_F_BOSS) { return "a boss's name and the hits it has left, while one is about"; }
    if (ui_field_is_bar(_f)) { return _parts[0] + "(a bar, full at " + string(ui_bar_full(_f)) + ")"; }
    if (ui_field_icon_disk(_f).rep) { return _parts[0] + "(" + string(ui_field_icon_sample(_f)) + " of " + string(_f.icon_max) + " icons)"; }
    return _parts[0] + _parts[1];
}

/// Text columns a field takes on the HUD: its icons, label and number or bar
function ui_field_cols(_f)
{
    var _parts = ui_field_parts(_f);
    var _ic = ui_field_icon_cols(_f);
    if (_parts[0] == "" && _parts[1] == "" && _f.type != 0) { return _ic.lead; }
    if (ui_field_is_bar(_f)) { return _ic.lead + string_length(_parts[0]) + clamp(_f.bar_w, 1, UI_ICON_MAX); }
    if (_ic.row > 0) { return _ic.lead + string_length(_parts[0]) + _ic.row; }
    return _ic.lead + string_length(_parts[0]) + string_length(_parts[1]);
}

/// Draws icon picture _pix (16 x 16 colour numbers, 0 = see-through) into a 320 x 256
/// index buffer at text column _col, row _row: 8 x 8 (top-left corner) or 16 x 16;
/// as engine.s draw_icon, columns from 40 on and rows from _rmax on are left out
function ui_icon_into(_buf, _pix, _big, _col, _row, _rmax)
{
    var _n = 8;
    if (_big) { _n = 16; }
    for (var _py = 0; _py < _n; _py++)
    {
        if (_row + (_py div 8) >= _rmax) { break; }
        for (var _px = 0; _px < _n; _px++)
        {
            if (_col + (_px div 8) >= 40) { continue; }
            var _v = _pix[_py * 16 + _px];
            if (_v == 0) { continue; }
            buffer_poke(_buf, ((_row * 8 + _py) * 320 + _col * 8 + _px) * 4, buffer_u32, 0xff000000 | _v);
        }
    }
}

/// Draws text into a 320 x 256 index buffer the way engine.s draw_char does:
/// whole 8 x 8 cells, the shadow one pixel down and right inside the cell
function ui_text_into(_buf, _font, _str, _col, _row, _colour, _shadow)
{
    var _n = string_length(_str);
    for (var k = 0; k < _n; k++)
    {
        var _cx = _col + k;
        if (_cx >= 40) { break; }
        var _c = ord(string_upper(string_char_at(_str, k + 1)));
        if (_c < 32 || _c > 95) { _c = 32; }
        var _g = (_c - 32) * 8;
        for (var i = 0; i < 8; i++)
        {
            var _gb = _font[_g + i];
            var _sb = 0;
            if (_shadow >= 0 && i > 0) { _sb = _font[_g + i - 1] >> 1; }
            var _ly = _row * 8 + i;
            for (var b = 0; b < 8; b++)
            {
                var _m = 0x80 >> b;
                var _o = (_ly * 320 + _cx * 8 + b) * 4;
                if ((_gb & _m) != 0) { buffer_poke(_buf, _o, buffer_u32, 0xff000000 | _colour); }
                else if ((_sb & _m) != 0) { buffer_poke(_buf, _o, buffer_u32, 0xff000000 | _shadow); }
            }
        }
    }
}

/// The preview: the backdrop with the panel and the fields on it, as an index surface
function ui_preview_surface()
{
    var _u = proj.ui;
    ui_prev_tick += 1;
    if (!surface_exists(ui_prev_surf))
    {
        ui_prev_surf = surface_create(BD_W, BD_H);
        ui_prev_key = "";
    }
    // the key (the HUD with its icons, the sheet's size and colours, the palette) is long, so it
    // is only made when something may have changed: a frame with mouse or key input, once a
    // second (a change made elsewhere), or when there is no picture yet
    var _input = mouse_check_button(mb_any) || mouse_check_button_released(mb_any) || keyboard_check(vk_anykey) || keyboard_check_released(vk_anykey);
    var _key = ui_prev_key;
    if (_input || ui_prev_key == "" || (ui_prev_tick mod 60) == 0)
    {
        _key = json_stringify(_u) + "|" + string(proj.screens.w) + "x" + string(proj.screens.h) + json_stringify(proj.screens.pal) + json_stringify(proj.pal) + json_stringify(proj.vars) + string(proj.health) + boss_sample_name() + "|" + string(proj.tiles_on) + string(proj.goal_on) + string(proj.goal) + proj.goal_label + "|" + string(ui_prev_tick div 60);
    }
    if (_key != ui_prev_key)
    {
        ui_prev_key = _key;
        if (!buffer_exists(ui_prev_buf)) { ui_prev_buf = buffer_create(BD_W * BD_H * 4, buffer_fixed, 1); }
        buffer_seek(ui_prev_buf, buffer_seek_start, 0);
        for (var i = 0; i < BD_W * BD_H; i++) { buffer_write(ui_prev_buf, buffer_u32, 0xff000000 | proj.pixels[i]); }
        var _r0 = ui_row0(_u);
        if (_u.on)
        {
            var _pp = ui_panel_pixels(_u, proj, pal_count());
            for (var q = 0; q < array_length(_pp); q++) { buffer_poke(ui_prev_buf, (_r0 * 8 * 320 + q) * 4, buffer_u32, 0xff000000 | _pp[q]); }
            var _font = ui_font_bytes(_u);
            for (var f = 0; f < array_length(_u.fields); f++)
            {
                var _fd = _u.fields[f];
                if (_fd.row >= _u.rows) { continue; }
                var _parts = ui_field_parts(_fd);
                var _number_colour = _fd.colour;
                if (_fd.number_colour >= 0) { _number_colour = _fd.number_colour; }
                // icons (version 28), as engine.s ui_hud: one before the label, or a row
                // of them in place of the number (the empty picture where there are none)
                var _io = ui_field_icon_disk(_fd);
                var _iw = 1;
                if (_io.big) { _iw = 2; }
                var _rmax = _r0 + _u.rows;
                var _tc = _fd.col;
                if (_io.on && !_io.rep)
                {
                    if (_parts[0] != "" || _parts[1] != "" || _fd.type == 0) { ui_icon_into(ui_prev_buf, _fd.icon, _io.big, _tc, _r0 + _fd.row, _rmax); }
                    _tc += _iw;
                }
                ui_text_into(ui_prev_buf, _font, _parts[0], _tc, _r0 + _fd.row, _fd.colour, _fd.shadow);
                _tc += string_length(_parts[0]);
                if (ui_field_is_bar(_fd))
                {
                    if (_parts[0] == "" && _parts[1] == "") { continue; }        // not shown in this game
                    var _fill = ui_bar_sample(_fd);
                    for (var bc = 0; bc < _io.places; bc++)
                    {
                        ui_icon_into(ui_prev_buf, ui_bar_cell(_fd, clamp(_fill - bc * 8, 0, 8)), false, _tc, _r0 + _fd.row, _rmax);
                        _tc += 1;
                    }
                    continue;
                }
                if (_io.rep)
                {
                    if (_parts[0] == "" && _parts[1] == "") { continue; }        // not shown in this game
                    var _have = ui_field_icon_sample(_fd);
                    for (var ic = 0; ic < _io.places; ic++)
                    {
                        if (ic < _have) { ui_icon_into(ui_prev_buf, _fd.icon, _io.big, _tc, _r0 + _fd.row, _rmax); }
                        else { ui_icon_into(ui_prev_buf, _fd.icon_empty, _io.big, _tc, _r0 + _fd.row, _rmax); }
                        _tc += _iw;
                    }
                    continue;
                }
                ui_text_into(ui_prev_buf, _font, _parts[1], _tc, _r0 + _fd.row, _number_colour, _fd.shadow);
            }
        }
        buffer_set_surface(ui_prev_buf, ui_prev_surf, 0);
    }
    return ui_prev_surf;
}

/// Frees the UI page's preview surface and buffer (and the loading screen page's
/// graphics). Safe to call when they do not exist; ui_preview_surface remakes them.
function ui_gfx_free()
{
    if (surface_exists(ui_prev_surf)) { surface_free(ui_prev_surf); }
    if (buffer_exists(ui_prev_buf)) { buffer_delete(ui_prev_buf); }
    loadscr_gfx_free();
    screens_gfx_free();
}

/// The tabs at the top of the left panel: Custom HUD / Loading screen (ADAM Pro) / Screens
/// (title and end screen pictures, scr_screens)
function ui_page_tabs(_x1, _y1, _lw)
{
    var _tw = 58;
    var _tw3 = 76;
    var _tw2 = _lw - 32 - 12 - _tw - _tw3;
    var _lab = "Loading";
    if (!pro_edition()) { _lab = "Load (Pro)"; }
    if (ui_tab("ui_page_0", _x1 + 16, _y1 + 10, _tw, 30, "HUD", ui_page_tab == 0, "Custom HUD|Your own panel, font and fields for the game's score, lives and so on."))
    {
        ui_page_tab = 0;
    }
    if (ui_tab("ui_page_1", _x1 + 16 + _tw + 6, _y1 + 10, _tw2, 30, _lab, ui_page_tab == 1, "Loading screen (ADAM Pro)|A picture shown while the game loads, with a loading bar made of a left cap, a repeating middle and a right cap."))
    {
        if (pro_gate("The loading screen")) { ui_page_tab = 1; }
    }
    if (ui_tab("ui_page_2", _x1 + 16 + _tw + 6 + _tw2 + 6, _y1 + 10, _tw3, 30, "Screens", ui_page_tab == 2, "Title and end screens|Pictures for the title screen, game over (lose), level complete and game complete, cut from one picture sheet (an IFF or PNG) with its own colours."))
    {
        ui_page_tab = 2;
    }
    draw_line_colour(_x1 + 14, _y1 + 46, _x1 + _lw - 14, _y1 + 46, global.TH.panel_edge, global.TH.panel_edge);
}

/// Switches the custom HUD on, starting from fields like the standard HUD and a metal frame
function ui_switch_on()
{
    var _u = proj.ui;
    _u.on = true;
    if (array_length(_u.fields) == 0) { _u.fields = ui_default_fields(); }
    var _blank = true;
    for (var i = 0; i < 576; i++)
    {
        if (_u.frame[i] != 0) { _blank = false; }
    }
    if (_blank) { _u.frame = ui_frame_preset(_u.style); }
    if (_u.rows < 2 && _u.frame_on) { _u.rows = 2; }
    ui_sel_field = 0;
}

/// Draws the UI page in the work area (_x1, _y1) - (_x2, _y2), UI pixels. Tab 1
/// (Loading screen, Pro) hands the whole page to loadscr_page_draw. Tab 0: left panel
/// (on / place / rows / frame / font / field list), centre (preview, frame or font
/// editor), right (the picked field ui_sel_field). Changes go into proj.ui, which
/// adam_data_block writes as the H_UI block.
function ws_ui_draw(_x1, _y1, _x2, _y2)
{
    var _lw = 270;
    var _rw = 300;
    var _u = proj.ui;
    var _cx1 = _x1 + _lw + 12;
    var _cx2 = _x2 - _rw - 12;
    var _nf = array_length(_u.fields);
    // (a field may have gone since last frame: undo, or another project)
    ui_sel_field = clamp(ui_sel_field, 0, max(0, _nf - 1));
    var _pro = pro_edition();
    if (!_pro && ui_page_tab == 1) { ui_page_tab = 0; }
    if (ui_page_tab == 1)
    {
        loadscr_page_draw(_x1, _y1, _x2, _y2, _lw, _rw);
        return;
    }
    if (ui_page_tab == 2)
    {
        screens_page_draw(_x1, _y1, _x2, _y2, _lw, _rw);
        return;
    }

    // ---------------- left: the panel, the frame, the font, the fields ----------------
    ui_panel(_x1, _y1, _x1 + _lw, _y2, "");
    ui_page_tabs(_x1, _y1, _lw);
    var _fx = _x1 + 16;
    var _fw = _lw - 32;
    var _y = _y1 + 58;
    var _on = ui_toggle("ui_on", _fx, _y, "Use a custom HUD", _u.on, "Custom HUD|Replaces the standard one-line HUD with your own panel, font and fields. Switch it off to go back to the standard HUD (your design is kept).");
    if (_on != _u.on)
    {
        undo_mark("uion" + string(current_time));
        if (_on) { ui_switch_on(); }
        else { _u.on = false; }
    }
    _y += 36;
    var _half = floor((_fw - 8) / 2);
    ui_heading(_fx, _y, "Where");
    ui_heading(_fx + _half + 8, _y, "Height (rows)");
    var _pos = 0;
    if (_u.bottom) { _pos = 1; }
    var _np = ui_dropdown("ui_pos", _fx, _y + 18, _half, 30, ["Top", "Bottom"], _pos, "Where|The panel's place on the screen. A tile world or a scrolling game always has it at the top (the picture scrolls below it).");
    if (_np != _pos) { set_val(_u, "bottom", (_np == 1), "uipos"); }
    set_val(_u, "rows", ui_stepper("ui_rows", _fx + _half + 8, _y + 18, _half, _u.rows, 1, UI_ROWS_MAX, "Height|Text rows of 8 lines: 1 is a slim strip, 2 room for a frame round one line of text, up to 6. Fields on rows below the panel are not shown."), "uirows");
    if (_u.bottom && proj.tiles_on) { ui_text(_fx, _y + 52, "Tile world: shown at the top", global.TH.warn, fa_left, fa_top, global.f_small, 1); }
    else if (_u.bottom && scroll_on_disk(proj)) { ui_text(_fx, _y + 52, "Scrolling game: shown at the top", global.TH.warn, fa_left, fa_top, global.f_small, 1); }
    _y += 76;                               // room for that line (20 px) above the toggle
    set_val(_u, "frame_on", ui_toggle("ui_frame_on", _fx, _y, "Panel frame", _u.frame_on, "Panel frame|Draws the 9-slice frame: corners, edges and a fill that stretch to the panel's size. Off: the backdrop shows behind the text."), "uiframeon");
    _y += 32;
    ui_heading(_fx, _y, "Frame style");
    var _styles = ui_frame_styles();
    var _si = -1;
    for (var s = 0; s < array_length(_styles); s++)
    {
        if (_styles[s] == _u.style) { _si = s; }
    }
    var _snames = [];
    for (var s2 = 0; s2 < array_length(_styles); s2++) { array_push(_snames, _styles[s2]); }
    var _shown = _si;
    if (_si < 0)
    {
        array_push(_snames, "Custom (drawn)");
        _shown = array_length(_snames) - 1;
    }
    var _ns = ui_dropdown("ui_style", _fx, _y + 18, _fw, 30, _snames, _shown, "Frame style|A ready-made frame in your game's colours (the nearest backdrop colours). Then draw on it below to make it your own.");
    if (_ns != _shown && _ns < array_length(_styles))
    {
        undo_mark("uistyle" + string(current_time));
        _u.style = _styles[_ns];
        _u.frame = ui_frame_preset(_u.style);
    }
    _y += 58;
    ui_heading(_fx, _y, "Font");
    var _font_names = ui_font_styles();
    if (!_pro) { _font_names[5] = "Custom (Pro)"; }
    var _nfs = ui_dropdown("ui_font", _fx, _y + 18, _fw, 30, _font_names, _u.font_style, "Font|The letters the HUD uses (and the game's messages). Custom (Pro): draw your own on the Font tab below.");
    if (_nfs != _u.font_style && (_nfs != 5 || pro_gate("Drawing your own font")))
    {
        undo_mark("uifont" + string(current_time));
        if (_nfs == 5 && array_length(_u.font) != 512) { _u.font = ui_font_bytes(_u); }
        _u.font_style = _nfs;
    }
    _y += 58;
    ui_heading(_fx, _y, "Fields (" + string(_nf) + ")");
    _y += 18;
    var _types = ui_field_types();
    var _listh = max(60, _y2 - 60 - _y);
    var _rowh = 30;
    var _content = _nf * _rowh + 4;
    var _off = ui_scroll_begin("ui_fields", _fx - 4, _y, _fx + _fw + 4, _y + _listh, _content);
    for (var f = 0; f < _nf; f++)
    {
        var _fy = _y + f * _rowh - _off;
        if (_fy < _y - _rowh || _fy > _y + _listh) { continue; }
        var _fd = _u.fields[f];
        var _hot = ui_register("ui_field_" + string(f), _fx, _fy, _fx + _fw, _fy + _rowh - 4, "Field|Click to change it on the right, or drag it on the preview.");
        if (ui_sel_field == f) { ui_rrect(_fx, _fy, _fx + _fw, _fy + _rowh - 4, 6, global.TH.accent, global.TH.accent_dark, 0.9); }
        else if (_hot) { ui_rrect(_fx, _fy, _fx + _fw, _fy + _rowh - 4, 6, global.TH.btn_hot_top, global.TH.btn_hot_bot, 0.6); }
        ui_rrect(_fx + 6, _fy + 6, _fx + 20, _fy + _rowh - 10, 3, pal_col(_fd.colour), pal_col(_fd.colour), 1);
        var _ft = _types[_fd.type];
        var _ftc = global.TH.text;
        if (_fd.type == UI_F_VAR)
        {
            _ft += ": " + var_name(_fd.vr);
            if (!var_ok(_fd.vr)) { _ftc = global.TH.warn; }
        }
        else if (_fd.label != "" && _fd.type != UI_F_BOSS) { _ft += ": " + _fd.label; }
        ui_text(_fx + 28, _fy + (_rowh - 4) / 2, ui_text_fit(_ft, global.f_small, _fw - 36), _ftc, fa_left, fa_middle, global.f_small, 1);
        if (_hot && ui_pressed)
        {
            ui_take_click();
            ui_sel_field = f;
        }
    }
    ui_scroll_end("ui_fields", _fx - 4, _y, _fx + _fw + 4, _y + _listh, _content);
    var _add = ui_menu_button("ui_add", _fx, _y2 - 46, floor((_fw - 8) / 2), 32, "+ Field", _types, "Add a field|Score, lives, the level goal, the tile the player carries, the level number, one of your variables, a boss's bar, or a line of text.", BTN_NORMAL);
    if (_add >= 0 && _nf < 16)
    {
        undo_mark("uiadd" + string(current_time));
        var _nfd = ui_field_new(_add);
        _nfd.colour = clamp(proj.hud_colour, 1, max(1, pal_count() - 1));
        if (_add == 0) { _nfd.label = "TEXT"; }
        if (_add == 1) { _nfd.label = "SCORE "; }
        if (_add == 2)
        {
            _nfd.label = "LIVES ";
            _nfd.digits = 1;
        }
        if (_add == 5)
        {
            _nfd.label = "LEVEL ";
            _nfd.digits = 2;
        }
        if (_add == UI_F_VAR)
        {
            _nfd.vr = var_default(VAR_NONE);        // (makes the first one when there is none)
            _nfd.digits = 3;
        }
        _nfd.bar_back = pal_nearest(proj, 0x303030, max(2, pal_count()));
        if (_add == UI_F_BOSS)
        {
            _nfd.number_colour = pal_nearest(proj, 0xe03030, max(2, pal_count()));
            _nfd.bar_w = 16;
        }
        // where there is room (for a health or variable bar too, when there is), else on a new row
        var _nfw = ui_field_cols(_nfd);
        var _at = undefined;
        if (ui_field_can_bar(_add)) { _at = ui_place_find(_u, max(_nfw, string_length(_nfd.label) + _nfd.bar_w)); }
        if (is_undefined(_at)) { _at = ui_place_find(_u, _nfw); }
        if (is_undefined(_at) && _u.rows < UI_ROWS_MAX)
        {
            _u.rows += 1;
            _at = { col : 1, row : _u.rows - 1 };
            toast("The HUD was full: it is one row higher now", 0);
        }
        if (is_undefined(_at))
        {
            _at = { col : 1, row : 0 };
            toast("The HUD is full - drag the new field to where you want it", 1);
        }
        _nfd.col = _at.col;
        _nfd.row = _at.row;
        array_push(_u.fields, _nfd);
        ui_sel_field = array_length(_u.fields) - 1;
    }
    var _dst = BTN_DANGER;
    if (_nf == 0) { _dst = BTN_GHOST; }
    if (ui_button("ui_del", _fx + floor((_fw - 8) / 2) + 8, _y2 - 46, floor((_fw - 8) / 2), 32, "Remove", "Remove field|Takes the picked field off the HUD. You can Undo this.", _dst) && _nf > 0)
    {
        undo_mark("uidel" + string(current_time));
        array_delete(_u.fields, ui_sel_field, 1);
        ui_sel_field = max(0, ui_sel_field - 1);
    }
    _nf = array_length(_u.fields);          // a field was just added or removed
    ui_sel_field = clamp(ui_sel_field, 0, max(0, _nf - 1));

    // ---------------- centre: the preview, then the frame / font editors ----------------
    ui_panel(_cx1, _y1, _cx2, _y2, "Preview");
    var _pw = _cx2 - _cx1 - 32;
    var _ph = floor((_y2 - _y1) * 0.5);
    // preview scale in half steps (1, 1.5, 2...), so it fits in half the page's height
    var _sc = max(1, floor(min(_pw / BD_W, (_ph - 10) / BD_H) * 2) / 2);
    var _vx = floor((_cx1 + _cx2 - BD_W * _sc) / 2);
    var _vy = _y1 + 50;
    ui_rrect(_vx - 6, _vy - 6, _vx + BD_W * _sc + 6, _vy + BD_H * _sc + 6, 10, c_black, c_black, 0.35);
    var _ps = ui_preview_surface();
    backdrop_shader_begin();
    draw_surface_ext(_ps, _vx, _vy, _sc, _sc, 0, c_white, 1);
    backdrop_shader_end();
    var _r0 = ui_row0(_u);
    ui_register("ui_preview", _vx, _vy, _vx + BD_W * _sc, _vy + BD_H * _sc, "Preview|The game screen with your HUD, using sample values. Drag a field to move it (it snaps to the 8 x 8 text grid).");
    if (_u.on)
    {
        // the panel's outline, and the fields: click to pick, drag to move
        // ui_drag_dx / dy: where in the field the mouse took hold, so it does not jump;
        // it snaps to whole 8 x 8 text cells, rows kept inside the panel
        draw_set_alpha(0.5);
        draw_rectangle_colour(_vx, _vy + _r0 * 8 * _sc, _vx + BD_W * _sc - 1, _vy + (_r0 + _u.rows) * 8 * _sc - 1, global.TH.accent2, global.TH.accent2, global.TH.accent2, global.TH.accent2, true);
        draw_set_alpha(1);
        var _hov = -1;
        for (var f2 = 0; f2 < _nf; f2++)
        {
            var _fd2 = _u.fields[f2];
            var _len = max(1, min(40 - _fd2.col, ui_field_cols(_fd2)));
            var _rx1 = _vx + _fd2.col * 8 * _sc;
            var _ry1 = _vy + (_r0 + _fd2.row) * 8 * _sc;
            var _rx2 = _rx1 + _len * 8 * _sc;
            var _ry2 = _ry1 + 8 * _sc;
            if (ui_field_icon_disk(_fd2).big && _fd2.row + 1 < _u.rows) { _ry2 += 8 * _sc; }
            if (point_in_rectangle(ui_mx, ui_my, _rx1, _ry1, _rx2, _ry2) && ui_drag_field < 0) { _hov = f2; }
            if (f2 == ui_sel_field) { draw_rectangle_colour(_rx1 - 1, _ry1 - 1, _rx2, _ry2, global.TH.accent, global.TH.accent, global.TH.accent, global.TH.accent, true); }
            else if (f2 == _hov) { draw_rectangle_colour(_rx1 - 1, _ry1 - 1, _rx2, _ry2, c_white, c_white, c_white, c_white, true); }
        }
        if (_hov >= 0 && ui_pressed)
        {
            ui_take_click();
            ui_sel_field = _hov;
            ui_drag_field = _hov;
            ui_drag_dx = ui_mx - (_vx + _u.fields[_hov].col * 8 * _sc);
            ui_drag_dy = ui_my - (_vy + (_r0 + _u.fields[_hov].row) * 8 * _sc);
            undo_mark("uidrag" + string(current_time));
        }
        if (ui_drag_field >= 0)
        {
            if (!ui_held || ui_drag_field >= _nf) { ui_drag_field = -1; }
            else
            {
                var _df = _u.fields[ui_drag_field];
                _df.col = clamp(round((ui_mx - ui_drag_dx - _vx) / (8 * _sc)), 0, 39);
                _df.row = clamp(round((ui_my - ui_drag_dy - _vy) / (8 * _sc)) - _r0, 0, _u.rows - 1);
                proj_dirty = true;
            }
        }
    }

    // editors: the frame (24 x 24, 9-slice) or the font
    var _ey = _vy + BD_H * _sc + 18;
    if (_u.on)
    {
        var _etabs = ["Panel frame", "Font", "Field icon", "Panel picture"];
        if (!_pro) { _etabs[1] = "Font (Pro)"; }
        var _ehelp = ["Panel frame|Draw the frame: the 3 x 3 squares of 8 x 8 pixels are the corners, the edges (repeated along the panel) and the fill (repeated inside). Right-click: see-through.", "Font|Draw the letters: pick a character, then draw it. The first change makes the font Custom.", "Field icon|A small picture for the field picked on the left: before its label (a heart before the lives), or in place of its number - one icon a life, a point of health and so on.", "Panel picture|What the strip shows under the frame and fields: the backdrop's rows, or a 320-wide part of the Screens tab's picture sheet."];
        for (var et = 0; et < 4; et++)
        {
            if (ui_tab("ui_etab_" + string(et), _cx1 + 16 + et * 130, _ey, 124, 30, _etabs[et], ui_edit_tab == et, _ehelp[et]))
            {
                if (et != 1 || pro_gate("Drawing your own font")) { ui_edit_tab = et; }
            }
        }
        _ey += 40;
        var _eh = _y2 - 16 - _ey;
        if (ui_edit_tab == 0) { ui_frame_editor(_cx1 + 16, _ey, _cx2 - 16, _ey + _eh); }
        else if (ui_edit_tab == 2) { ui_icon_editor(_cx1 + 16, _ey, _cx2 - 16, _ey + _eh); }
        else if (ui_edit_tab == 3) { ui_pic_editor(_cx1 + 16, _ey, _cx2 - 16, _ey + _eh); }
        else if (_pro) { ui_font_editor(_cx1 + 16, _ey, _cx2 - 16, _ey + _eh); }
        else
        {
            ui_text_wrap(_cx1 + 16, _ey, "Drawing your own font comes with ADAM Pro. Choose a built-in font on the left, or use the Panel frame tab to draw your frame.", global.TH.text_dim, _cx2 - _cx1 - 32, global.f_body, 1);
        }
    }

    // ---------------- right: the picked field ----------------
    var _rx = _x2 - _rw;
    ui_panel(_rx, _y1, _x2, _y2, "Field");
    var _gx = _rx + 20;
    var _gw = _rw - 40;
    var _gy = _y1 + 56;
    if (!_u.on || _nf == 0)
    {
        var _msg = "Add a field on the left.";
        if (!_u.on) { _msg = "Switch on 'Use a custom HUD' on the left to design your own."; }
        ui_text_wrap(_gx, _gy, _msg, global.TH.text_dim, _gw, global.f_body, 1);
        return;
    }
    // the picked field's settings; set_val calls undo_mark(tag) only when the value really changes
    var _sf = _u.fields[ui_sel_field];
    // scrolls when the window is too short for every setting (as the Actors page: last frame's height)
    var _sy1 = _y1 + 46;
    var _sy2 = _y2 - 6;
    var _sh = ds_map_find_value(ui_scroll, "ui_props_h");
    if (is_undefined(_sh)) { _sh = 0; }
    var _soff = ui_scroll_begin("ui_props", _rx + 4, _sy1, _x2 - 4, _sy2, _sh);
    _gy -= _soff;
    ui_heading(_gx, _gy, "Shows");
    set_val(_sf, "type", ui_dropdown("ui_ftype", _gx, _gy + 18, _gw, 30, ui_field_types(), _sf.type, "Shows|Text: just the label. Score, Lives, Level: the label then the number. Goal: the label (or the goal's name) and 'got / needed'. Tile carried: the tile's name and how many (tile worlds where the player digs). Tool: the label then the tool in use (8 letters; tile worlds with tools - Tiles page, Tools tab). Item count: the label (or the item's name) and how many the player carries (Logic page, Items tab). Health: the player's health (Home page). Time left: the level's time limit counting down (Levels page). Counter: the number 'Add one to the counter' rules count up. Variable: one of the named numbers your rules change (Logic page, Variables tab), as digits, a bar or a row of icons. Boss bar: the name of the boss that is about and a bar of the hits it has left; empty when there is none (Actors page, 'This is a boss')."), "uiftype");
    _gy += 58;
    if (_sf.type == 7)
    {
        ui_heading(_gx, _gy, "Item");
        set_val(_sf, "item", logic_item_drop("ui_fitem", _gx, _gy + 18, _gw - 38, _sf.item, "Item|Which item's count the field shows. Make items on the Logic page (Items tab)."), "uifitem");
        _gy += 58;
    }
    if (_sf.type == UI_F_VAR)
    {
        ui_heading(_gx, _gy, "Variable");
        var_pick(_sf, "vr", "ui_fvar", _gx, _gy + 18, _gw, "Variable|Which number the field shows. It keeps showing that one when you rename it. Name variables and set what they start with on the Logic page (Variables tab).", false);
        _gy += 58;
    }
    var _boss = (_sf.type == UI_F_BOSS);
    var _bar = ui_field_is_bar(_sf);
    if (!_boss)                             // (a boss bar's label is the boss's name)
    {
    ui_heading(_gx, _gy, "Label (up to " + string(UI_LABEL_MAX) + " letters)");
    // each field has its own label box: picking another field drops the typing in the old one
    var _lid = "ui_flabel" + string(ui_sel_field);
    if (string_pos("ui_flabel", ui_focus) == 1 && ui_focus != _lid) { ui_focus = ""; }
    var _nl = ui_textfield(_lid, _gx, _gy + 18, _gw, 32, _sf.label, UI_LABEL_MAX, "Label|Drawn before the value, e.g. 'SCORE ' (end it with a space). For Text it is the whole text.");
    set_val(_sf, "label", string_upper(_nl), "uiflabel" + string(ui_sel_field));
    _gy += 62;
    }
    var _gh = floor((_gw - 10) / 2);
    ui_heading(_gx, _gy, "Column (0-39)");
    ui_heading(_gx + _gh + 10, _gy, "Row (0-" + string(_u.rows - 1) + ")");
    set_val(_sf, "col", ui_stepper("ui_fcol", _gx, _gy + 18, _gh, _sf.col, 0, 39, "Column|Where the field starts across the screen, in 8-pixel steps (or drag it on the preview)."), "uifcol");
    set_val(_sf, "row", ui_stepper("ui_frow", _gx + _gh + 10, _gy + 18, _gh, _sf.row, 0, _u.rows - 1, "Row|Which text row of the panel."), "uifrow");
    _gy += 58;
    if (ui_field_can_bar(_sf.type))
    {
        var _nbar = ui_toggle("ui_fbar", _gx, _gy, "Show it as a bar", _sf.bar_on, "Show it as a bar|A bar that fills up in place of the digits. For a row of icons use Repeat on the Field icon tab.");
        if (_nbar != _sf.bar_on)
        {
            undo_mark("uifbar" + string(current_time));
            _sf.bar_on = _nbar;
            proj_dirty = true;
        }
        _gy += 32;
        _bar = _sf.bar_on;
    }
    if (_bar)
    {
        ui_heading(_gx, _gy, "Bar length");
        set_val(_sf, "bar_w", ui_stepper("ui_fbarw", _gx, _gy + 18, _gh, _sf.bar_w, 1, UI_ICON_MAX, "Bar length|In 8-pixel columns, after the label."), "uifbarw");
        if (_sf.type == UI_F_VAR)
        {
            ui_heading(_gx + _gh + 10, _gy, "Full at");
            set_val(_sf, "bar_full", ui_stepper("ui_fbarfull", _gx + _gh + 10, _gy + 18, _gh, _sf.bar_full, 1, VAR_TOP, "Full at|The value that fills the bar. Anything above it shows a full bar. Hold Shift for steps of 10."), "uifbarfull");
        }
        else if (!_boss)
        {
            ui_heading(_gx + _gh + 10, _gy, "Full at");
            ui_text(_gx + _gh + 10, _gy + 33, string(proj.health) + " (Home page)", global.TH.text_dim, fa_left, fa_middle, global.f_small, 1);
        }
        _gy += 58;
        ui_heading(_gx, _gy, "Empty part's colour");
        set_val(_sf, "bar_back", ui_colour_drop("ui_fbarback", _gx, _gy + 18, _gw, 30, clamp(_sf.bar_back, 0, pal_count() - 1), "Empty part's colour|The part of the bar that is not filled. Colour 0 is see-through: the panel shows. The filled part uses the number colour."), "uifbarback");
        _gy += 58;
    }
    var _numhead = "Separate number colour";
    if (_bar) { _numhead = "Separate bar colour"; }
    ui_heading(_gx, _gy, "Label colour");
    set_val(_sf, "colour", ui_colour_drop("ui_fcolour", _gx, _gy + 18, _gw, 30, clamp(_sf.colour, 0, pal_count() - 1), "Label colour|The label's colour. Numbers use it too unless they have their own colour."), "uifcolour");
    _gy += 58;
    if (_sf.type != 0 && _sf.type != 6)
    {
        var _separate = ui_toggle("ui_fnumon", _gx, _gy, _numhead, _sf.number_colour >= 0, "Number colour|Give the numbers (or the bar) their own backdrop colour. Switch off to use the label colour.");
        if (_separate && _sf.number_colour < 0) { set_val(_sf, "number_colour", _sf.colour, "uifnumon"); }
        if (!_separate && _sf.number_colour >= 0) { set_val(_sf, "number_colour", -1, "uifnumon"); }
        _gy += 32;
        if (_separate)
        {
            set_val(_sf, "number_colour", ui_colour_drop("ui_fnumcol", _gx, _gy, _gw, 30, clamp(_sf.number_colour, 0, pal_count() - 1), "Number colour|The backdrop palette colour used for the number."), "uifnumcol");
            _gy += 40;
        }
    }
    var _shon = ui_toggle("ui_fshadow", _gx, _gy, "Shadow", _sf.shadow >= 0, "Shadow|A shadow one pixel down and to the right, in its own colour - it makes text stand out on a busy panel.");
    if (_shon != (_sf.shadow >= 0))
    {
        undo_mark("uifsh" + string(current_time));
        if (_shon) { _sf.shadow = pal_nearest(proj, 0x101010, max(2, pal_count())); }
        else { _sf.shadow = -1; }
    }
    _gy += 32;
    if (_sf.shadow >= 0)
    {
        set_val(_sf, "shadow", ui_colour_drop("ui_fshcol", _gx, _gy, _gw, 30, clamp(_sf.shadow, 0, pal_count() - 1), "Shadow colour|The shadow's colour."), "uifshcol");
        _gy += 40;
    }
    if ((_sf.type == 1 || _sf.type == 2 || _sf.type == 5 || _sf.type >= 7) && !_bar && !ui_field_icon_disk(_sf).rep)       // a repeat field shows icons, a bar no digits
    {
        ui_heading(_gx, _gy, "Digits");
        set_val(_sf, "digits", ui_stepper("ui_fdig", _gx, _gy + 18, _gh, _sf.digits, 1, 6, "Digits|How many digits the number has, with leading zeros (score up to 99999)."), "uifdig");
        _gy += 58;
    }
    ui_text_wrap(_gx, _gy + 8, "Shows: " + ui_field_text(_sf), global.TH.text_faint, _gw, global.f_small, 1);
    ds_map_replace(ui_scroll, "ui_props_h", _gy + 48 + _soff - _sy1);
    ui_scroll_end("ui_props", _rx + 4, _sy1, _x2 - 4, _sy2, _sh);
}

/// The 24 x 24 frame, magnified, with the 9-slice lines, and the colours to draw with
function ui_frame_editor(_x1, _y1, _x2, _y2)
{
    var _u = proj.ui;
    var _ncol = pal_count();
    var _pcols = 16;
    var _pcell = min(22, floor((_x2 - _x1 - (_pcols - 1) * 4) / _pcols));
    var _prow = ceil(_ncol / _pcols);
    var _ps = max(3, floor(min((_x2 - _x1) * 0.5, _y2 - _y1 - 10) / 24));
    var _gx = _x1;
    var _gy = _y1;
    var _gw = _ps * 24;
    ui_rrect(_gx - 4, _gy - 4, _gx + _gw + 4, _gy + _gw + 4, 6, pal_col(0), pal_col(0), 1);
    for (var _py = 0; _py < 24; _py++)
    {
        for (var _px = 0; _px < 24; _px++)
        {
            var _v = _u.frame[_py * 24 + _px];
            if (_v != 0) { draw_rectangle_colour(_gx + _px * _ps, _gy + _py * _ps, _gx + (_px + 1) * _ps - 1, _gy + (_py + 1) * _ps - 1, pal_col(_v), pal_col(_v), pal_col(_v), pal_col(_v), false); }
        }
    }
    draw_set_alpha(0.6);
    for (var l = 1; l < 3; l++)
    {
        draw_line_colour(_gx + l * 8 * _ps, _gy, _gx + l * 8 * _ps, _gy + _gw, c_white, c_white);
        draw_line_colour(_gx, _gy + l * 8 * _ps, _gx + _gw, _gy + l * 8 * _ps, c_white, c_white);
    }
    draw_set_alpha(1);
    var _hot = ui_register("ui_frame_canvas", _gx, _gy, _gx + _gw - 1, _gy + _gw - 1, "Frame|Left-click draws with the colour picked, right-click makes a pixel see-through. Corners stay put; the edges repeat along the panel and the fill repeats inside.");
    if (_hot)
    {
        var _hx = clamp(floor((ui_mx - _gx) / _ps), 0, 23);
        var _hy = clamp(floor((ui_my - _gy) / _ps), 0, 23);
        draw_rectangle_colour(_gx + _hx * _ps, _gy + _hy * _ps, _gx + (_hx + 1) * _ps - 1, _gy + (_hy + 1) * _ps - 1, c_white, c_white, c_white, c_white, true);
        if (ui_pressed || ui_rpressed)
        {
            ui_take_click();
            undo_mark("uiframe" + string(current_time));
            ui_drawing = true;
        }
        if (ui_drawing)
        {
            var _nv = -1;
            if (ui_held) { _nv = ui_pen; }
            if (ui_rheld) { _nv = 0; }
            if (_nv >= 0 && _u.frame[_hy * 24 + _hx] != _nv)
            {
                _u.frame[_hy * 24 + _hx] = _nv;
                _u.style = "Custom";
                proj_dirty = true;
            }
        }
    }
    if (!ui_held && !ui_rheld) { ui_drawing = false; }
    var _px2 = _gx + _gw + 24;
    ui_heading(_px2, _y1, "Colour " + string(ui_pen));
    // 8 across, or 16 across for the A1200's bigger palettes (128 colours 8 across ran far below the panel)
    var _fc = 8;
    if (_ncol > 32) { _fc = 16; }
    var _frows = ceil(_ncol / _fc);
    var _fcell = min(_pcell, floor((_x2 - _px2 - (_fc - 1) * 4) / _fc), floor((_y2 - _y1 - 18 + 4) / _frows) - 4);
    ui_pen = clamp(ui_palette_grid("ui_frame_pal", _px2, _y1 + 18, max(8, _fcell), _fc, ui_pen, "Colour|The backdrop colour to draw with."), 0, _ncol - 1);
}

/// The picked field's icon (version 28): on / size / repeat and its places on the left,
/// the picture (or a repeat field's empty picture, ui_icon_pic 1) magnified in the
/// middle, the colours to draw with on the right. Colour 0 is see-through.
function ui_icon_editor(_x1, _y1, _x2, _y2)
{
    var _u = proj.ui;
    var _nf = array_length(_u.fields);
    if (_nf == 0)
    {
        ui_text_wrap(_x1, _y1, "Add a field on the left, then give it an icon here.", global.TH.text_dim, _x2 - _x1, global.f_body, 1);
        return;
    }
    var _sf = _u.fields[ui_sel_field];
    if (_sf.type == UI_F_BOSS)
    {
        ui_text_wrap(_x1, _y1, "A boss bar has no icon: it shows the boss's name and its bar.", global.TH.text_dim, _x2 - _x1, global.f_body, 1);
        return;
    }
    var _lw = 180;
    var _y = _y1;
    set_val(_sf, "icon_on", ui_toggle("ui_icon_on", _x1, _y, "Show an icon", _sf.icon_on, "Icon|Shows a small picture with this field: before its label, or (Repeat) one for each life, point of health and so on."), "uiiconon");
    _y += 34;
    var _szi = 1;
    if (_sf.icon_size == 8) { _szi = 0; }
    var _nsz = ui_dropdown("ui_icon_size", _x1, _y, _lw, 30, ["8 x 8 (one row)", "16 x 16 (two rows)"], _szi, "Icon size|8 x 8 pixels fits one text row. 16 x 16 takes two columns and two rows - give the panel a row below the field.");
    if (_nsz != _szi)
    {
        var _sz = 16;
        if (_nsz == 0) { _sz = 8; }
        set_val(_sf, "icon_size", _sz, "uiiconsize");
    }
    _y += 38;
    var _isbar = ui_field_is_bar(_sf);
    var _can = (ui_field_can_repeat(_sf.type) && !_isbar);
    if (_can)
    {
        set_val(_sf, "icon_repeat", ui_toggle("ui_icon_rep", _x1, _y, "Repeat", _sf.icon_repeat, "Repeat|Shows the number as a row of icons instead of digits: 3 lives = 3 hearts. The places after them show the Empty picture (leave it blank to show nothing)."), "uiiconrep");
        _y += 34;
        if (_sf.icon_repeat)
        {
            ui_text(_x1, _y + 15, "Places", global.TH.text_dim, fa_left, fa_middle, global.f_small, 1);
            set_val(_sf, "icon_max", ui_stepper("ui_icon_max", _x1 + 60, _y, _lw - 60, _sf.icon_max, 1, UI_ICON_MAX, "Places|The most icons shown (lives above this show this many). The HUD keeps this much room."), "uiiconmax");
            _y += 38;
        }
    }
    else
    {
        var _rtext = "Repeat: lives, goal, level, item count, health, counter and variable fields.";
        if (_isbar) { _rtext = "Repeat: switch 'Show it as a bar' off first."; }
        ui_text_wrap(_x1, _y, _rtext, global.TH.text_faint, _lw, global.f_small, 1);
        _y += 34;
    }
    var _rep = (_can && _sf.icon_repeat);
    if (!_rep) { ui_icon_pic = 0; }
    var _big = (_sf.icon_size == 16);
    if (_big && _sf.row + 1 >= _u.rows) { ui_text_wrap(_x1, _y, "16 x 16: the panel has no row below this field - only the top half shows.", global.TH.warn, _lw, global.f_small, 1); }
    else if (_big && _sf.icon_on)
    {
        var _ov = ui_icon_overlap(_u, ui_sel_field);
        if (_ov >= 0)
        {
            var _tnames = ui_field_types();
            ui_text_wrap(_x1, _y, "16 x 16: the icon's bottom half covers the " + _tnames[_u.fields[_ov].type] + " field on the row below - move one of them.", global.TH.warn, _lw, global.f_small, 1);
        }
    }

    // the picture (or the empty one) to draw on
    var _cx = _x1 + _lw + 20;
    var _cy = _y1;
    if (_rep)
    {
        if (ui_tab("ui_icon_pic0", _cx, _cy, 70, 28, "Icon", ui_icon_pic == 0, "Icon|The picture for each one there is.")) { ui_icon_pic = 0; }
        if (ui_tab("ui_icon_pic1", _cx + 76, _cy, 70, 28, "Empty", ui_icon_pic == 1, "Empty|The picture for the places with none (a lost life). Blank = nothing there.")) { ui_icon_pic = 1; }
        _cy += 36;
    }
    var _key = "icon";
    if (ui_icon_pic == 1) { _key = "icon_empty"; }
    var _pix = _sf[$ _key];
    var _n = 8;
    if (_big) { _n = 16; }
    var _ps = max(4, floor(min((_x2 - _cx) * 0.45, _y2 - _cy - 40) / _n));
    var _gw = _ps * _n;
    ui_rrect(_cx - 4, _cy - 4, _cx + _gw + 4, _cy + _gw + 4, 6, make_colour_rgb(22, 24, 30), make_colour_rgb(22, 24, 30), 1);
    for (var _py = 0; _py < _n; _py++)
    {
        for (var _px = 0; _px < _n; _px++)
        {
            var _v = _pix[_py * 16 + _px];
            if (_v != 0) { draw_rectangle_colour(_cx + _px * _ps, _cy + _py * _ps, _cx + (_px + 1) * _ps - 1, _cy + (_py + 1) * _ps - 1, pal_col(_v), pal_col(_v), pal_col(_v), pal_col(_v), false); }
        }
    }
    if (_big)
    {
        draw_set_alpha(0.4);
        draw_line_colour(_cx + 8 * _ps, _cy, _cx + 8 * _ps, _cy + _gw, c_white, c_white);
        draw_line_colour(_cx, _cy + 8 * _ps, _cx + _gw, _cy + 8 * _ps, c_white, c_white);
        draw_set_alpha(1);
    }
    var _hot = ui_register("ui_icon_canvas", _cx, _cy, _cx + _gw - 1, _cy + _gw - 1, "Icon|Left-click draws with the colour picked, right-click makes a pixel see-through (the panel shows).");
    if (_hot)
    {
        var _hx = clamp(floor((ui_mx - _cx) / _ps), 0, _n - 1);
        var _hy = clamp(floor((ui_my - _cy) / _ps), 0, _n - 1);
        draw_rectangle_colour(_cx + _hx * _ps, _cy + _hy * _ps, _cx + (_hx + 1) * _ps - 1, _cy + (_hy + 1) * _ps - 1, c_white, c_white, c_white, c_white, true);
        if (ui_pressed || ui_rpressed)
        {
            ui_take_click();
            undo_mark("uiicon" + string(current_time));
            ui_drawing = true;
            if (!_sf.icon_on) { _sf.icon_on = true; }      // drawing one switches it on
        }
        if (ui_drawing)
        {
            var _nv = -1;
            if (ui_held) { _nv = ui_pen; }
            if (ui_rheld) { _nv = 0; }
            if (_nv >= 0 && _pix[_hy * 16 + _hx] != _nv)
            {
                ui_icon_set(_sf, _hy * 16 + _hx, _nv);
                proj_dirty = true;
            }
        }
    }
    if (!ui_held && !ui_rheld) { ui_drawing = false; }
    var _by = _cy + _gw + 10;
    var _bw = floor((_gw - 6) / 2);
    if (ui_button("ui_icon_clear", _cx, _by, max(60, _bw), 28, "Clear", "Clear|Makes the whole picture see-through.", BTN_GHOST))
    {
        undo_mark("uiiconclr" + string(current_time));
        for (var i = 0; i < 256; i++) { ui_icon_set(_sf, i, 0); }
        proj_dirty = true;
    }
    if (_rep && ui_icon_pic == 1)
    {
        if (ui_button("ui_icon_copy", _cx + max(60, _bw) + 6, _by, max(80, _bw), 28, "Copy icon", "Copy icon|Starts the empty picture from the icon: then draw it darker, or as an outline.", BTN_GHOST))
        {
            undo_mark("uiiconcpy" + string(current_time));
            array_copy(_sf.icon_empty, 0, _sf.icon, 0, 256);
            proj_dirty = true;
        }
    }

    // the colours
    var _ncol = pal_count();
    var _px2 = _cx + _gw + 24;
    ui_heading(_px2, _y1, "Colour " + string(ui_pen));
    var _fc = 8;
    if (_ncol > 32) { _fc = 16; }
    var _frows = ceil(_ncol / _fc);
    var _fcell = min(22, floor((_x2 - _px2 - (_fc - 1) * 4) / _fc), floor((_y2 - _y1 - 18 + 4) / _frows) - 4);
    ui_pen = clamp(ui_palette_grid("ui_icon_pal", _px2, _y1 + 18, max(8, _fcell), _fc, ui_pen, "Colour|The backdrop colour to draw with. Colour 0 is see-through in an icon."), 0, _ncol - 1);
}

/// The HUD strip's picture: the backdrop's rows, or a full-width part of the Screens
/// sheet (the one picture the title and end screens are cut from). Left: the choice and
/// the part's place; right: the sheet with the part outlined, drag it.
function ui_pic_editor(_x1, _y1, _x2, _y2)
{
    var _u = proj.ui;
    var _s = proj.screens;
    var _has = screens_has_sheet(_s);
    var _lw = 200;
    var _y = _y1;
    ui_heading(_x1, _y, "The strip shows");
    var _nsrc = ui_dropdown("ui_pic_src", _x1, _y + 18, _lw, 30, ["Backdrop", "Screens sheet"], _u.pic_src, "Panel picture|The backdrop's rows: paint the strip on the Backdrop page. Part of the Screens sheet: the picture you imported on the Screens tab (title and end screens) - pick a 320-wide strip of it here. Its colours become the nearest backdrop colours.");
    if (_nsrc != _u.pic_src)
    {
        set_val(_u, "pic_src", _nsrc, "uipicsrc");
        if (_has) { ui_pic_fit(_u, _s); }
    }
    _y += 58;
    if (_u.pic_src == 0)
    {
        ui_text_wrap(_x1, _y, "Paint the top (or bottom) " + string(_u.rows * 8) + " lines on the Backdrop page. A tile world or scroller shows the backdrop's top lines here.", global.TH.text_faint, _lw, global.f_small, 1);
        return;
    }
    if (!_has)
    {
        ui_text_wrap(_x1, _y, "No sheet yet: import one on the Screens tab. One picture can hold your title, end screens and HUD.", global.TH.warn, _lw, global.f_small, 1);
        if (ui_button("ui_pic_goscr", _x1, _y + 50, _lw, 30, "Open the Screens tab", "Screens|Import the picture sheet there.", BTN_NORMAL)) { ui_page_tab = 2; }
        return;
    }
    var _h = _u.rows * 8;
    var _gh = floor((_lw - 8) / 2);
    ui_heading(_x1, _y, "From X");
    ui_heading(_x1 + _gh + 8, _y, "From Y");
    set_val(_u, "pic_sx", ui_stepper("ui_pic_sx", _x1, _y + 18, _gh, _u.pic_sx, 0, max(0, _s.w - BD_W), "From X|The strip's left edge in the sheet (or drag it on the right)."), "uipicsx");
    set_val(_u, "pic_sy", ui_stepper("ui_pic_sy", _x1 + _gh + 8, _y + 18, _gh, _u.pic_sy, 0, max(0, _s.h - _h), "From Y|The strip's top in the sheet (or drag it on the right)."), "uipicsy");
    ui_pic_fit(_u, _s);
    _y += 58;
    var _info = "320 x " + string(_h) + " (the panel's " + string(_u.rows) + " rows).";
    if (_s.w < BD_W) { _info += " The sheet is narrower: the backdrop shows on the right."; }
    if (_u.frame_on) { _info += " The frame is drawn over it - switch Panel frame off to see only your picture."; }
    ui_text_wrap(_x1, _y, _info, global.TH.text_faint, _lw, global.f_small, 1);

    // the sheet, the part outlined
    var _gx0 = _x1 + _lw + 20;
    var _gw = _x2 - _gx0;
    var _surf = screens_sheet_surface(_s);
    if (!surface_exists(_surf)) { return; }
    var _ssc = max(0.05, min(_gw / _s.w, (_y2 - _y1) / _s.h));     // (never 0: the drag divides by it)
    var _gx = _gx0;
    var _gy = _y1;
    gpu_set_texfilter(true);
    draw_surface_ext(_surf, _gx, _gy, _ssc, _ssc, 0, c_white, 1);
    gpu_set_texfilter(false);
    var _qx = _gx + _u.pic_sx * _ssc;
    var _qy = _gy + _u.pic_sy * _ssc;
    var _qw = min(BD_W, _s.w) * _ssc;
    var _qh = min(_h, _s.h) * _ssc;
    draw_rectangle_colour(_qx, _qy, _qx + _qw - 1, _qy + _qh - 1, global.TH.accent, global.TH.accent, global.TH.accent, global.TH.accent, true);
    var _hot = ui_register("ui_pic_sheet", _gx, _gy, _gx + _s.w * _ssc, _gy + _s.h * _ssc, "Sheet|The Screens tab's picture. Drag the box to choose the strip the HUD shows.");
    if (_hot && ui_pressed)
    {
        ui_take_click();
        undo_mark("uipicdrag" + string(current_time));
        ui_pic_drag = true;
        if (point_in_rectangle(ui_mx, ui_my, _qx, _qy, _qx + _qw, _qy + _qh))
        {
            ui_pic_dx = ui_mx - _qx;
            ui_pic_dy = ui_my - _qy;
        }
        else
        {
            ui_pic_dx = _qw / 2;            // a click elsewhere: the box jumps there
            ui_pic_dy = _qh / 2;
        }
    }
    if (ui_pic_drag)
    {
        if (!ui_held) { ui_pic_drag = false; }
        else
        {
            _u.pic_sx = round((ui_mx - ui_pic_dx - _gx) / _ssc);
            _u.pic_sy = round((ui_my - ui_pic_dy - _gy) / _ssc);
            ui_pic_fit(_u, _s);
            proj_dirty = true;
        }
    }
}

/// The first other field on the row below field _k that its 16 x 16 icons' bottom halves
/// cover (-1 = none): an icon before the label takes 2 columns from its column, a repeat
/// row 2 columns a place after the label (as engine.s ui_hud)
function ui_icon_overlap(_u, _k)
{
    var _f = _u.fields[_k];
    var _io = ui_field_icon_disk(_f);
    if (!_io.on || !_io.big) { return -1; }
    var _c0 = _f.col;
    var _c1 = _f.col + 2;
    if (_io.rep)
    {
        var _parts = ui_field_parts(_f);
        _c0 = _f.col + string_length(_parts[0]);
        _c1 = _c0 + 2 * _io.places;
    }
    for (var i = 0; i < array_length(_u.fields); i++)
    {
        if (i == _k) { continue; }
        var _o = _u.fields[i];
        if (_o.row != _f.row + 1) { continue; }
        var _o1 = _o.col + max(1, ui_field_cols(_o));
        if (_o.col < _c1 && _o1 > _c0) { return i; }
    }
    return -1;
}

/// Sets pixel _i of the picture the icon editor shows (ui_icon_pic 0 the icon, 1 empty)
function ui_icon_set(_sf, _i, _v)
{
    if (ui_icon_pic == 1) { _sf.icon_empty[_i] = _v; }
    else { _sf.icon[_i] = _v; }
}

/// The font: a grid of the 64 characters, and the picked one magnified to draw on
function ui_font_editor(_x1, _y1, _x2, _y2)
{
    var _u = proj.ui;
    var _font = ui_font_bytes(_u);
    var _cs = max(14, min(24, floor((_x2 - _x1) * 0.5 / 16)));
    for (var c = 0; c < 64; c++)
    {
        var _cx = _x1 + (c mod 16) * (_cs + 2);
        var _cy = _y1 + (c div 16) * (_cs + 2);
        var _hot = ui_register("ui_char_" + string(c), _cx, _cy, _cx + _cs, _cy + _cs, "Character|Click to draw it on the right.");
        var _bg = make_colour_rgb(22, 24, 30);
        if (c == ui_font_char) { _bg = global.TH.accent_dark; }
        else if (_hot) { _bg = make_colour_rgb(44, 48, 58); }
        draw_rectangle_colour(_cx, _cy, _cx + _cs - 1, _cy + _cs - 1, _bg, _bg, _bg, _bg, false);
        var _pp = max(1, floor((_cs - 4) / 8));
        for (var i = 0; i < 8; i++)
        {
            for (var b = 0; b < 8; b++)
            {
                if ((_font[c * 8 + i] & (0x80 >> b)) != 0) { draw_rectangle_colour(_cx + 2 + b * _pp, _cy + 2 + i * _pp, _cx + 2 + (b + 1) * _pp - 1, _cy + 2 + (i + 1) * _pp - 1, c_white, c_white, c_white, c_white, false); }
            }
        }
        if (_hot && ui_pressed)
        {
            ui_take_click();
            ui_font_char = c;
        }
    }
    var _ex = _x1 + 16 * (_cs + 2) + 24;
    var _ps = max(6, floor(min(_x2 - _ex, _y2 - _y1 - 54) / 8));     // room for the help below it (2 lines)
    ui_rrect(_ex - 4, _y1 - 4, _ex + 8 * _ps + 4, _y1 + 8 * _ps + 4, 6, make_colour_rgb(22, 24, 30), make_colour_rgb(22, 24, 30), 1);
    for (var i2 = 0; i2 < 8; i2++)
    {
        for (var b2 = 0; b2 < 8; b2++)
        {
            var _set = ((_font[ui_font_char * 8 + i2] & (0x80 >> b2)) != 0);
            var _col = make_colour_rgb(40, 44, 54);
            if (_set) { _col = c_white; }
            draw_rectangle_colour(_ex + b2 * _ps + 1, _y1 + i2 * _ps + 1, _ex + (b2 + 1) * _ps - 1, _y1 + (i2 + 1) * _ps - 1, _col, _col, _col, _col, false);
        }
    }
    // 270 px of text: wrapped, as only 262 px fit beside the character grid at 1280 wide
    ui_text_wrap(_ex, _y1 + 8 * _ps + 12, "'" + chr(32 + ui_font_char) + "'  - left-click draws, right-click rubs out", global.TH.text_dim, max(60, _x2 - _ex), global.f_small, 1);
    var _hot2 = ui_register("ui_font_canvas", _ex, _y1, _ex + 8 * _ps - 1, _y1 + 8 * _ps - 1, "Character|Left-click sets a pixel, right-click clears it. The first change makes the font Custom (starting from the style you had).");
    if (_hot2)
    {
        var _hb = clamp(floor((ui_mx - _ex) / _ps), 0, 7);
        var _hr = clamp(floor((ui_my - _y1) / _ps), 0, 7);
        if (ui_pressed || ui_rpressed)
        {
            ui_take_click();
            undo_mark("uifontdraw" + string(current_time));
            if (_u.font_style != 5)
            {
                _u.font = ui_font_bytes(_u);
                _u.font_style = 5;
            }
            ui_drawing = true;
        }
        if (ui_drawing && _u.font_style == 5)
        {
            var _k = ui_font_char * 8 + _hr;
            var _m = 0x80 >> _hb;
            var _old = _u.font[_k];
            if (ui_held) { _u.font[_k] = _old | _m; }
            if (ui_rheld) { _u.font[_k] = _old & ~_m & 255; }
            if (_u.font[_k] != _old) { proj_dirty = true; }
        }
    }
    if (!ui_held && !ui_rheld) { ui_drawing = false; }
}

// ---------------------------------------------------------------------------
// Bosses (version 30): an actor marked 'This is a boss' shows its name and hits left in a
// Boss bar field while it is about. Twin: adf_reference.py boss_*, engine.s boss_tick
// ---------------------------------------------------------------------------

/// Is _ac a boss? Only the behaviours that have a toughness can be (not the player, a shot, an
/// option or an effect)
function actor_is_boss(_ac)
{
    return (_ac.boss && _ac.role != 0 && _ac.role != 6 && _ac.role != 9 && _ac.role != 11 && _ac.role != 12);
}

/// The name on boss _ac's bar, as the disk has it: its own, or the actor's
function boss_bar_name(_ac)
{
    var _n = string_trim(_ac.boss_name);
    if (_n == "") { _n = string_trim(_ac.name); }
    if (_n == "") { _n = "BOSS"; }
    return string_upper(string_copy(_n, 1, BOSS_NAME_LEN));
}

/// Text columns the Boss bar field keeps for the name: the longest one in _acts and a space
function boss_name_cols(_acts)
{
    var _w = 0;
    for (var i = 0; i < array_length(_acts); i++)
    {
        if (actor_is_boss(_acts[i])) { _w = max(_w, string_length(boss_bar_name(_acts[i]))); }
    }
    if (_w == 0) { _w = 4; }
    return _w + 1;
}

/// The first boss's name, for the preview
function boss_sample_name()
{
    for (var i = 0; i < array_length(proj.actors); i++)
    {
        if (actor_is_boss(proj.actors[i])) { return boss_bar_name(proj.actors[i]); }
    }
    return "BOSS";
}

/// How many of the first _na actors in _acts are bosses
function boss_count(_acts, _na)
{
    var _n = 0;
    for (var i = 0; i < min(_na, array_length(_acts)); i++)
    {
        if (actor_is_boss(_acts[i])) { _n += 1; }
    }
    return _n;
}

/// The place in HUD _u's list of the first field of type _type that shows, or -1
function ui_field_find(_u, _type)
{
    for (var i = 0; i < array_length(_u.fields); i++)
    {
        if (_u.fields[i].type == _type && _u.fields[i].row < _u.rows) { return i; }
    }
    return -1;
}

/// A new Boss bar field in the game's colours, _cols columns of bar
function boss_field_new(_p, _ncol, _cols)
{
    var _f = ui_field_new(UI_F_BOSS);
    _f.colour = clamp(_p.hud_colour, 1, max(1, _ncol - 1));
    _f.number_colour = pal_nearest(_p, 0xe03030, max(2, _ncol));
    _f.bar_back = pal_nearest(_p, 0x303030, max(2, _ncol));
    _f.bar_w = _cols;
    return _f;
}

/// The HUD block of a game with a boss and the standard HUD (UI_FLAGS bit 2): the standard HUD
/// draws itself, and the boss's bar is in the row under it, or over it when it is low on the
/// screen (a tile world or a scrolling game: always at the top, one row more)
function boss_std_ui(_p, _ncol)
{
    var _u = ui_new();
    _u.on = true;
    _u.rows = 2;
    _u.frame_on = false;
    var _f = boss_field_new(_p, _ncol, 16);
    _f.row = 1;
    if (!_p.tiles_on && !scroll_on_disk(_p) && _p.hud_row >= 16) { _f.row = -1; }
    array_push(_u.fields, _f);
    return _u;
}

/// Is column _c, row _r of HUD _u with _need columns after it free of fields?
function ui_place_free(_u, _c, _r, _need)
{
    if (_c + _need > 40) { return false; }
    for (var i = 0; i < array_length(_u.fields); i++)
    {
        var _f = _u.fields[i];
        var _tall = 1;
        if (ui_field_icon_disk(_f).big) { _tall = 2; }
        if (_r < _f.row || _r >= _f.row + _tall) { continue; }
        if (_c <= _f.col + ui_field_cols(_f) && _f.col <= _c + _need) { return false; }     // (a column between them)
    }
    return true;
}

/// The first free place for _need columns on HUD _u, top row first: { col, row }, or undefined
function ui_place_find(_u, _need)
{
    for (var r = 0; r < _u.rows; r++)
    {
        for (var c = 1; c + _need <= 40; c++)
        {
            if (ui_place_free(_u, c, r, _need)) { return { col : c, row : r }; }
        }
    }
    return undefined;
}

/// Puts a Boss bar field on the custom HUD (Actors page button): on the first row with room, a
/// new row when there is none
function boss_field_add()
{
    var _u = proj.ui;
    if (array_length(_u.fields) >= 16)
    {
        toast("The HUD has 16 fields already - take one off on the UI page", 1);
        return;
    }
    undo_mark_full("bossfield" + string(current_time));
    var _f = boss_field_new(proj, pal_count(), 16);
    var _need = ui_field_cols(_f);
    var _r = _u.rows - 1;
    var _c = -1;
    while (_r >= 0 && _c < 0)
    {
        // after the last field on the row
        var _end = 1;
        for (var i = 0; i < array_length(_u.fields); i++)
        {
            if (_u.fields[i].row == _r) { _end = max(_end, _u.fields[i].col + ui_field_cols(_u.fields[i]) + 1); }
        }
        if (_end + _need <= 40) { _c = _end; }
        else { _r -= 1; }
    }
    if (_c < 0)
    {
        _c = 1;
        _r = _u.rows - 1;
        if (_u.rows < UI_ROWS_MAX)
        {
            _u.rows += 1;
            _r += 1;
        }
    }
    _f.col = _c;
    _f.row = _r;
    array_push(_u.fields, _f);
    proj_dirty = true;
    toast("A Boss bar is on the HUD - move it on the UI page", 0);
}

/// Writes the boss table (engine.s BO_*) of the disk's actors
function boss_table(_b, _p, _acts, _na)
{
    var _ns = min(ADF_SONGS_MAX, array_length(_p.songs));
    be16(_b, boss_count(_acts, _na));
    for (var i = 0; i < _na; i++)
    {
        var _ac = _acts[i];
        if (!actor_is_boss(_ac)) { continue; }
        be16(_b, i);
        var _s = _ac.boss_song;
        if (_s < 0 || _s >= _ns) { _s = -1; }
        be16(_b, _s & 0xffff);
        buf_fixed_text(_b, boss_bar_name(_ac), 18);
    }
}

/// Build page warnings about the HUD's variables and bars, and about bosses. _acts / _rules: the
/// disk's, _na: how many actors
function hud_boss_warnings(_p, _acts, _na, _rules, _warn)
{
    var _u = _p.ui;
    var _nb = boss_count(_acts, _na);
    var _types = ui_field_types();
    for (var i = 0; i < array_length(_u.fields) && _u.on; i++)
    {
        var _f = _u.fields[i];
        if (_f.type < UI_F_VAR && !ui_field_is_bar(_f)) { continue; }
        var _what = "The " + _types[_f.type] + " field on the HUD";
        if (_f.row >= _u.rows)
        {
            array_push(_warn, _what + " is on row " + string(_f.row) + ", below the panel, so it does not show (UI page).");
            continue;
        }
        if (_f.type == UI_F_VAR && !var_ok(_f.vr)) { array_push(_warn, _what + " has no variable (deleted, or not picked) - it stays empty (UI page)."); }
        if (_f.col + ui_field_cols(_f) > 40) { array_push(_warn, _what + " has no room: it goes past the right edge of the screen (UI page)."); }
        if (_f.type == UI_F_BOSS && _nb == 0) { array_push(_warn, "The HUD has a Boss bar, but no actor is a boss - switch on 'This is a boss' on the Actors page."); }
    }
    if (_nb == 0) { return; }
    if (_u.on && ui_field_find(_u, UI_F_BOSS) < 0) { array_push(_warn, "There is a boss, but the custom HUD has no Boss bar field to show it (UI page, or the button under 'This is a boss' on the Actors page)."); }
    var _last = -1;
    for (var a = 0; a < _na; a++)
    {
        var _ac = _acts[a];
        if (!actor_is_boss(_ac) || _ac.disk_type == _last) { continue; }       // (once for all its copies)
        _last = _ac.disk_type;
        if (_ac.hits <= 1) { array_push(_warn, "The boss '" + _ac.name + "' goes down with one hit, so its bar is only ever full - give it more Toughness (Actors page)."); }
        var _dies = false;
        for (var r = 0; r < array_length(_rules); r++)
        {
            var _rb = _rules[r].b;
            if (_rules[r].when == 11 && _rb >= 0 && _rb < _na && _acts[_rb].disk_type == _last) { _dies = true; }
        }
        if (!_dies) { array_push(_warn, "Nothing happens when the boss '" + _ac.name + "' is worn down, and its bar fills up again - make a rule WHEN 'Thrown or shot actor hits' it, DO hide it."); }
    }
}
