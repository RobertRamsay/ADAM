/// ADAM - hover helper lines, help bubbles, status bar, toasts
/// The help text comes from ui_register (scr_ui_widgets): the hovered
/// control's "Title|Body" string is split into ui_help_title / ui_help_body
/// each frame. The status bar always shows it; the bubble only appears after
/// the mouse has rested on one control for 0.35 s (ui_hot_time).

/// Hover help bubble with guide lines round the hovered control and a curved
/// leader line to it. Drawn last in Draw_64 so nothing covers it. Shown only
/// when helpers are on (Home page setting), no tutorial or popup is up, nothing
/// is being dragged and the control has a body text. The bubble goes right of
/// the control, else left, else below / above; it fades out using the last
/// shown rect and text (help_last_*). _gw / _gh = GUI size in UI pixels.
function ui_help_draw(_gw, _gh)
{
    var _show = false;
    if (helpers_on && !tut_active && !ui_popup_open && ui_hot != "" && ui_drag_id == "" && ui_hot_time > 0.35 && ui_help_body != "")
    {
        _show = true;
    }
    var _tgt = 0;
    if (_show) { _tgt = 1; }
    help_alpha = lerp(help_alpha, _tgt, 0.2);
    if (_show)
    {
        help_last_rect = ui_hot_rect;
        help_last_title = ui_help_title;
        help_last_body = ui_help_body;
    }
    if (help_alpha < 0.02 || array_length(help_last_rect) != 4) { return; }

    var _r = help_last_rect;
    var _a = help_alpha;
    var _col = global.TH.accent;

    // alignment guide lines through the hovered control
    var _top = 64;
    var _bot = _gh - 40;
    ui_dotted_line(0, _r[1] - 3, _gw, _r[1] - 3, _col, 0.22 * _a, 4);
    ui_dotted_line(0, _r[3] + 3, _gw, _r[3] + 3, _col, 0.22 * _a, 4);
    ui_dotted_line(_r[0] - 3, _top, _r[0] - 3, _bot, _col, 0.22 * _a, 4);
    ui_dotted_line(_r[2] + 3, _top, _r[2] + 3, _bot, _col, 0.22 * _a, 4);
    ui_rrect_line(_r[0] - 3, _r[1] - 3, _r[2] + 3, _r[3] + 3, 10, _col, 0.9 * _a, 2);

    // bubble
    var _bw = 300;
    draw_set_font(global.f_body);
    var _th = ui_sh_ext(help_last_body, _bw - 28);
    var _bh = _th + 52;
    var _cy = (_r[1] + _r[3]) * 0.5;
    var _bx = _r[2] + 60;
    var _side = 1;
    if (_bx + _bw > _gw - 12)
    {
        _bx = _r[0] - 60 - _bw;
        _side = -1;
    }
    if (_bx < 12)
    {
        _bx = clamp((_r[0] + _r[2]) * 0.5 - _bw * 0.5, 12, _gw - _bw - 12);
        _side = 0;
    }
    var _by = clamp(_cy - _bh * 0.5, 70, _gh - 50 - _bh);
    if (_side == 0)
    {
        _by = _r[3] + 40;
        if (_by + _bh > _gh - 50) { _by = _r[1] - 40 - _bh; }
        // a tall, wide control (a whole panel) has room neither below nor above: keep it on screen
        _by = clamp(_by, 8, _gh - 8 - _bh);
    }

    var _sx = _r[2] + 3;
    var _sy = _cy;
    var _ex = _bx;
    var _ey = _by + _bh * 0.5;
    if (_side == -1)
    {
        _sx = _r[0] - 3;
        _ex = _bx + _bw;
    }
    if (_side == 0)
    {
        _sx = (_r[0] + _r[2]) * 0.5;
        _sy = _r[3] + 3;
        _ex = _bx + _bw * 0.5;
        _ey = _by;
        if (_by < _r[1])
        {
            _sy = _r[1] - 3;
            _ey = _by + _bh;
        }
    }
    ui_leader(_sx, _sy, _ex, _ey, _col, _a);

    ui_shadow(_bx, _by, _bx + _bw, _by + _bh, 12, _a * 1.4);
    ui_rrect(_bx, _by, _bx + _bw, _by + _bh, 12, global.TH.btn_top, global.TH.panel_bot, 0.97 * _a);
    ui_rrect_line(_bx, _by, _bx + _bw, _by + _bh, 12, _col, 0.8 * _a, 1);
    ui_rrect(_bx, _by, _bx + 5, _by + _bh, 3, global.TH.accent, global.TH.accent_dark, _a);
    ui_text(_bx + 16, _by + 12, ui_text_fit(help_last_title, global.f_bold, _bw - 28), c_white, fa_left, fa_top, global.f_bold, _a);
    ui_text_wrap(_bx + 16, _by + 36, help_last_body, global.TH.text_dim, _bw - 28, global.f_body, _a);
}

/// Status bar along the bottom 34 UI pixels: the hovered control's help on
/// the left ("Title  -  Body", cut to fit), the memory bar (mem_bar_draw), then
/// project name | machine | Saved / Unsaved changes on the right.
function ui_status_bar(_gw, _gh)
{
    var _y = _gh - 34;
    ui_rrect(0, _y, _gw, _gh + 20, 0, global.TH.bar_bot, global.TH.bg_bot, 1);
    draw_line_colour(0, _y - 1, _gw, _y - 1, c_black, c_black);
    draw_line_colour(0, _y, _gw * 0.5, _y, global.TH.rim_bot, global.TH.panel_edge);
    draw_line_colour(_gw * 0.5, _y, _gw, _y, global.TH.panel_edge, global.TH.rim_bot);
    var _hx = 16;
    var _uw = update_bar_draw(12, _y + 5, 24);
    if (_uw > 0) { _hx = 12 + _uw + 12; }
    var _msg = "Hover over anything to see what it does. F1 starts this page's tutorial.";
    if (ui_help_title != "")
    {
        _msg = ui_help_title;
        if (ui_help_body != "") { _msg += "  -  " + ui_help_body; }
    }
    var _dirty = "Saved";
    if (proj_dirty) { _dirty = "Unsaved changes"; }
    // a long game name (up to 32 letters) is cut so it cannot push the help text away
    var _right = ui_text_fit(proj.name, global.f_small, 180) + "  |  " + machine_cur().name + "  |  " + _dirty;
    draw_set_font(global.f_small);
    var _rw = ui_sw(_right);
    // memory bar, just left of the project name (shorter in a narrow window)
    var _mw = 200;
    if (_gw < 1600) { _mw = 140; }
    var _mx = _gw - 16 - _rw - 28 - _mw;
    mem_bar_draw(_mx, _y + 11, _mw, 12);
    // mem_bar_draw puts its "Memory ... KB (..%)" label 10 px left of the bar: keep clear of the widest one
    var _mlw = ui_sw("Memory  0000 / 0000 KB  (100%)") + 10;
    var _help_w = max(80, _mx - _mlw - _hx - 20);
    ui_text(_hx, _y + 17, ui_text_fit(_msg, global.f_small, _help_w), global.TH.text_dim, fa_left, fa_middle, global.f_small, 1);
    ui_text(_gw - 16, _y + 17, _right, global.TH.text_faint, fa_right, fa_middle, global.f_small, 1);
}

/// Shows a short message in the bottom-right corner for 3.5 s.
/// _kind: 0 = done / info (TH.accent2 orange dot), 1 = warning (TH.warn
/// yellow), 2 = error (TH.danger red).
function toast(_text, _kind)
{
    array_push(toasts, { text : _text, life : 3.5, kind : _kind, a : 0 });
}

/// Draws the toasts made by toast(), newest at the bottom, stacked upwards
/// from just above the status bar; counts their life down (seconds) and
/// removes the expired ones. Fades each in, and out over its last half second.
function toasts_draw(_gw, _gh)
{
    var _y = _gh - 50;
    // stack above a card in the bottom-right corner (tour offer, new version, lesson),
    // which is drawn later and would hide the toast
    var _cards = [tut_offer_rect, update_card_rect, les_card_rect];
    for (var c = 0; c < array_length(_cards); c++)
    {
        var _rc = _cards[c];
        if (_rc[2] > _gw * 0.5 && _rc[1] - 4 < _y)
        {
            _y = _rc[1] - 4;
        }
    }
    var _dt = delta_time / 1000000;
    for (var i = array_length(toasts) - 1; i >= 0; i--)
    {
        var _t = toasts[i];
        _t.life -= _dt;
        if (_t.life <= 0)
        {
            array_delete(toasts, i, 1);
            continue;
        }
        _t.a = lerp(_t.a, min(1, _t.life * 2), 0.25);
        var _txt = ui_text_fit(_t.text, global.f_bold, _gw - 40 - 48);
        draw_set_font(global.f_bold);
        var _w = ui_sw(_txt) + 48;
        var _h = 40;
        var _x = _gw - 20 - _w;
        _y -= _h + 8;
        var _c = global.TH.accent2;
        if (_t.kind == 1) { _c = global.TH.warn; }
        if (_t.kind == 2) { _c = global.TH.danger; }
        ui_shadow(_x, _y, _x + _w, _y + _h, 12, _t.a);
        ui_rrect(_x, _y, _x + _w, _y + _h, 12, global.TH.btn_top, global.TH.panel_bot, _t.a);
        ui_rrect_line(_x, _y, _x + _w, _y + _h, 12, _c, 0.8 * _t.a, 1);
        draw_set_alpha(_t.a);
        draw_circle_colour(_x + 18, _y + _h * 0.5, 5, _c, _c, false);
        draw_set_alpha(1);
        ui_text(_x + 32, _y + _h * 0.5, _txt, global.TH.text, fa_left, fa_middle, global.f_bold, _t.a);
    }
}

/// Section heading inside panels
function ui_heading(_x, _y, _str)
{
    ui_text(_x, _y, string_upper(_str), global.TH.text_faint, fa_left, fa_top, global.f_small, 1);
}
