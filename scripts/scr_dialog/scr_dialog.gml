/// ADAM - message boxes: DO 45 'Show a message' and DO 46 'Ask a question'
///
/// A DO line's text is typed in the panel below (dialog_edit_open, from the Logic page), cut
/// into lines and pages here, and written to the disk by dialog_block: one DB_* block for the
/// game (colours, room for the box) and a DR_* record per line. The engine's act_dialog types
/// it out with the game stood still. Only a game that has such a line has any of it.
/// adf_reference.py dialog_layout / dialog_size / dialog_colours are the same (keep in step).

#macro DLG_COLS 36              // letters a line (engine.s DL_COL: columns 2..37)
#macro DLG_ROWS 4               // lines a page
#macro DLG_ANS 4                // answers a question can have
#macro DLG_ANS_LEN 34           // letters in an answer
#macro DLG_TEXT_MAX 288         // letters in a message
#macro DLG_CHOICES_MAX 144      // letters in all the answers, with their slashes
#macro DLG_FILL 0x101020        // the box's colour

/// Is DO action _act a message box (45 show a message, 46 ask a question)?
function do_is_dialog(_act)
{
    return _act == 45 || _act == 46;
}

/// DO line _d from a loaded project with its text made safe (older files have none)
function dialog_from_loaded(_d)
{
    if (!is_string(_d.text)) { _d.text = ""; }
    if (!is_string(_d.choices)) { _d.choices = ""; }
    _d.text = string_copy(_d.text, 1, DLG_TEXT_MAX);
    _d.choices = string_copy(_d.choices, 1, DLG_CHOICES_MAX);
    return _d;
}

/// _text cut into pages of up to DLG_ROWS lines of DLG_COLS letters, between words: an array
/// of arrays of strings, at least one page (with no lines when there is no text)
function dialog_pages(_text)
{
    var _lines = [];
    var _cur = "";
    var _words = string_split(_text, " ", true);
    for (var i = 0; i < array_length(_words); i++)
    {
        var _w = _words[i];
        while (string_length(_w) > DLG_COLS)        // a word longer than a line is cut
        {
            if (_cur != "")
            {
                array_push(_lines, _cur);
                _cur = "";
            }
            array_push(_lines, string_copy(_w, 1, DLG_COLS));
            _w = string_delete(_w, 1, DLG_COLS);
        }
        if (_w == "") { continue; }
        if (_cur == "") { _cur = _w; }
        else if (string_length(_cur) + 1 + string_length(_w) > DLG_COLS)
        {
            array_push(_lines, _cur);
            _cur = _w;
        }
        else { _cur += " " + _w; }
    }
    if (_cur != "") { array_push(_lines, _cur); }
    var _pages = [];
    for (var k = 0; k < array_length(_lines); k++)
    {
        if ((k mod DLG_ROWS) == 0) { array_push(_pages, []); }
        array_push(_pages[array_length(_pages) - 1], _lines[k]);
    }
    if (array_length(_pages) == 0) { array_push(_pages, []); }
    return _pages;
}

/// The answers in _choices, typed with a / between them: every one that is not empty
function dialog_answers_typed(_choices)
{
    var _out = [];
    var _parts = string_split(_choices, "/", true);
    for (var i = 0; i < array_length(_parts); i++)
    {
        var _t = string_trim(_parts[i]);
        if (_t != "") { array_push(_out, _t); }
    }
    return _out;
}

/// The answers of DO line _d as the game shows them: up to DLG_ANS, cut to DLG_ANS_LEN
/// letters; YES / NO when none are typed. [] for a message
function dialog_answers(_d)
{
    if (_d.act != 46) { return []; }
    var _typed = dialog_answers_typed(_d.choices);
    var _out = [];
    for (var i = 0; i < min(DLG_ANS, array_length(_typed)); i++) { array_push(_out, string_copy(_typed[i], 1, DLG_ANS_LEN)); }
    if (array_length(_out) == 0) { _out = ["YES", "NO"]; }
    return _out;
}

/// { h : the box's height in lines (DR_H), ansy : the line in it of the first answer (DR_ANSY) }
function dialog_size(_pages, _ans)
{
    var _n = array_length(_pages[array_length(_pages) - 1]);
    var _ansy = 8 + _n * 10;
    if (_n > 0) { _ansy += 4; }
    var _end = 18;
    for (var i = 0; i < array_length(_pages); i++) { _end = max(_end, 8 + array_length(_pages[i]) * 10); }
    if (array_length(_ans) > 0) { _end = max(_end, _ansy + array_length(_ans) * 10); }
    return { h : _end + 6, ansy : _ansy };
}

/// The colour of the text (0xRRGGBB): project _p's message colour, or white when that would be
/// hard to read on the box
function dialog_ink(_p)
{
    var _c = rgb_machine(_p.pal[clamp(_p.msg_colour, 0, (1 << _p.depth) - 1)]);
    if (rgb_r(_c) * 30 + rgb_g(_c) * 59 + rgb_b(_c) * 11 >= 11000) { return _c; }
    return 0xffffff;
}

/// Character code _o (of a capital) as the game's font has it: anything it lacks is a ?. The font
/// stops at 95 (_); the engine would show ` { | } ~ as other signs
function dialog_code(_o)
{
    if (_o < 32 || _o > 95) { return 63; }
    return _o;
}

/// Writes _s in capitals, without a 0
function dialog_put(_b, _s)
{
    var _u = string_upper(_s);
    for (var i = 1; i <= string_length(_u); i++) { buffer_write(_b, buffer_u8, dialog_code(ord(string_char_at(_u, i)))); }
}

/// Before DO line _d is written (adf_do_line): remembers where its target word goes, when it is
/// a message box - the long there becomes the offset of its record
function dialog_note(_list, _b, _d)
{
    if (do_is_dialog(_d.act)) { array_push(_list, { pos : buffer_tell(_b) + 2, line : _d }); }
}

/// The message boxes of the data block (engine.s DB_* / DR_*; adf_reference.py '# message
/// boxes'): _list = dialog_note's. Returns { fix : where DB_COP and DB_PIX go, cop : bytes for
/// the copper list, pix : bytes for the box's picture } - both in cleared memory after the
/// data - or undefined when the game has none
function dialog_block(_b, _p, _list, _sky, _aga)
{
    if (array_length(_list) == 0) { return undefined; }
    buf_align(_b, 8);
    var _box = buffer_tell(_b);
    be32(_b, DLG_FILL);
    be32(_b, dialog_ink(_p));
    be32(_b, 0);
    be32(_b, 0);
    var _hmax = 0;
    for (var i = 0; i < array_length(_list); i++)
    {
        var _d = _list[i].line;
        buf_align(_b, 8);
        poke32(_b, _list[i].pos, buffer_tell(_b));
        var _pages = dialog_pages(_d.text);
        var _ans = dialog_answers(_d);
        var _sz = dialog_size(_pages, _ans);
        _hmax = max(_hmax, _sz.h);
        be32(_b, _box);
        be16(_b, _sz.h);
        // DR_VAR: the variable + 1 that takes the answer, 0 = the counter; DR_NANS
        if (_d.act == 46) { buffer_write(_b, buffer_u8, _d.vr + 1); }
        else { buffer_write(_b, buffer_u8, 0); }
        buffer_write(_b, buffer_u8, array_length(_ans));
        be16(_b, _sz.ansy);
        for (var g = 0; g < array_length(_pages); g++)
        {
            if (g > 0) { buffer_write(_b, buffer_u8, 12); }
            for (var n = 0; n < array_length(_pages[g]); n++)
            {
                if (n > 0) { buffer_write(_b, buffer_u8, 10); }
                dialog_put(_b, _pages[g][n]);
            }
        }
        buffer_write(_b, buffer_u8, 0);
        for (var a = 0; a < array_length(_ans); a++)
        {
            dialog_put(_b, _ans[a]);
            buffer_write(_b, buffer_u8, 0);
        }
    }
    buf_align(_b, 8);
    // the copper list: the engine's own (a sky has a WAIT and its colours on each line) and
    // the box's changes; the picture: DL_ONES bytes, then a plane of 40 bytes a line
    var _cop = 1024;
    if (_sky)
    {
        _cop = 3072;
        if (_aga) { _cop = 6144; }
    }
    return { fix : _box + 8, cop : _cop, pix : 64 + _hmax * 40 };
}

/// What will not show as typed in message box line _d: an array of short sentences
function dialog_problems(_d)
{
    var _out = [];
    var _ans = [];
    if (_d.act == 46)
    {
        _ans = dialog_answers_typed(_d.choices);
        if (array_length(_ans) == 0) { array_push(_out, "No answers are typed - it asks YES or NO."); }
        if (array_length(_ans) > DLG_ANS) { array_push(_out, "Only the first " + string(DLG_ANS) + " answers fit."); }
        for (var i = 0; i < min(DLG_ANS, array_length(_ans)); i++)
        {
            if (string_length(_ans[i]) > DLG_ANS_LEN)
            {
                array_push(_out, "Answer " + string(i + 1) + " is cut to " + string(DLG_ANS_LEN) + " letters.");
            }
        }
    }
    else if (string_trim(_d.text) == "") { array_push(_out, "The message is empty."); }
    var _all = string_upper(_d.text);
    if (_d.act == 46) { _all += string_upper(_d.choices); }
    for (var k = 1; k <= string_length(_all); k++)
    {
        if (dialog_code(ord(string_char_at(_all, k))) != ord(string_char_at(_all, k)))
        {
            array_push(_out, "The Amiga font has no '" + string_char_at(_all, k) + "' - it shows a ? (accents and symbols: use plain letters).");
            break;
        }
    }
    return _out;
}

/// Build page warnings about the message boxes in _rules (the rules on the disk)
function dialog_warnings(_rules, _warn)
{
    var _asks = false;
    var _counts = false;
    var _reads = false;
    for (var r = 0; r < array_length(_rules); r++)
    {
        var _ru = _rules[r];
        if (_ru.when == 21) { _reads = true; }
        for (var f = 0; f < array_length(_ru.ifs); f++)
        {
            if (_ru.ifs[f].kind == 2) { _reads = true; }
        }
        if (rule_has_act(_ru, 32)) { _counts = true; }
        for (var m = -1; m < array_length(_ru.more); m++)
        {
            var _d = _ru;
            if (m >= 0) { _d = _ru.more[m]; }
            if (!do_is_dialog(_d.act)) { continue; }
            var _what = "Message";
            if (_d.act == 46)
            {
                if (_d.vr == VAR_NONE) { _asks = true; }        // (into a variable: vars_warnings)
                _what = "Question";
            }
            var _pr = dialog_problems(_d);
            for (var i = 0; i < array_length(_pr); i++) { array_push(_warn, _what + " '" + string_copy(_d.text, 1, 24) + "': " + _pr[i]); }
        }
    }
    if (_asks && !_reads) { array_push(_warn, "A question's answer goes in the counter, but no rule looks at it - add a rule with an IF line 'The counter is 1' (the first answer), 2, 3..."); }
    if (_asks && _counts) { array_push(_warn, "'Ask a question' puts the answer in the same counter that 'Add one to the counter' uses - each question starts it again from 0."); }
}

// ---------------------------------------------------------------------------
// The panel the text is typed in (Logic page), with the box as the Amiga shows it
// ---------------------------------------------------------------------------

/// The state of the panel (obj_app Create)
function dialog_edit_init()
{
    dlg_active = false;         // the panel is up
    dlg_anim = 0;
    dlg_line = undefined;       // the DO line being typed (part of proj.rules)
    dlg_page = 0;               // the page the preview shows
    dlg_seen = "";              // the text the preview was last made for
}

/// Opens the panel on DO line _d (act 45 or 46)
function dialog_edit_open(_d)
{
    dlg_active = true;
    dlg_anim = 0;
    dlg_line = _d;
    dlg_page = 0;
    dlg_seen = _d.text;
    ui_popup_open = false;
    ui_focus = "";
}

/// The box at _x, _y as it looks on the Amiga, _k screen pixels to one of its own (320 wide)
function dialog_preview(_x, _y, _k, _pages, _page, _ans)
{
    var _sz = dialog_size(_pages, _ans);
    var _ink = amiga_col(dialog_ink(proj));
    var _font = global.FONT8;
    if (proj.ui.on && pro_on()) { _font = ui_font_bytes(proj.ui); }
    px_rect(_x, _y, 320 * _k, _sz.h * _k, amiga_col(DLG_FILL));
    px_rect(_x + 4 * _k, _y + 2 * _k, 312 * _k, _k, _ink);
    px_rect(_x + 4 * _k, _y + (_sz.h - 3) * _k, 312 * _k, _k, _ink);
    px_rect(_x + 4 * _k, _y + 2 * _k, _k, (_sz.h - 5) * _k, _ink);
    px_rect(_x + 315 * _k, _y + 2 * _k, _k, (_sz.h - 5) * _k, _ink);
    var _rows = _pages[_page];
    for (var i = 0; i < array_length(_rows); i++) { dialog_preview_text(_x, _y, _k, _font, _rows[i], 2, 8 + i * 10, _ink); }
    if (_page == array_length(_pages) - 1 && array_length(_ans) > 0)
    {
        for (var a = 0; a < array_length(_ans); a++) { dialog_preview_text(_x, _y, _k, _font, _ans[a], 4, _sz.ansy + a * 10, _ink); }
        dialog_preview_text(_x, _y, _k, _font, ">", 2, _sz.ansy, _ink);
    }
    else { dialog_preview_text(_x, _y, _k, _font, ">", 38, _sz.h - 13, _ink); }
}

/// _s in the game's font at column _col, line _ln of the preview
function dialog_preview_text(_x, _y, _k, _font, _s, _col, _ln, _ink)
{
    var _u = string_upper(_s);
    for (var i = 1; i <= string_length(_u); i++)
    {
        var _c = dialog_code(ord(string_char_at(_u, i)));
        for (var r = 0; r < 8; r++)
        {
            var _bits = _font[(_c - 32) * 8 + r];
            var _from = -1;                 // a run of set pixels is one rectangle
            for (var b = 0; b <= 8; b++)
            {
                var _on = (b < 8 && (_bits & (128 >> b)) != 0);
                if (_on && _from < 0) { _from = b; }
                if (!_on && _from >= 0)
                {
                    px_rect(_x + ((_col + i - 1) * 8 + _from) * _k, _y + (_ln + r) * _k, (b - _from) * _k, _k, _ink);
                    _from = -1;
                }
            }
        }
    }
}

/// The panel, drawn over the page while dlg_active
function dialog_edit_draw(_gw, _gh)
{
    if (!dlg_active) { return; }
    dlg_anim = lerp(dlg_anim, 1, 0.2);
    var _a = dlg_anim;
    var _d = dlg_line;
    var _ask = (_d.act == 46);
    ui_force_input = true;

    draw_set_alpha(0.6 * _a);
    draw_rectangle_colour(0, 0, _gw, _gh, c_black, c_black, global.TH.bg_bot, global.TH.bg_bot, false);
    draw_set_alpha(1);

    var _w = min(720, _gw - 60);
    var _tw = _w - 48;
    var _k = max(1, floor(_tw / 320));
    var _rows = 3;                          // lines of the message's box: all of its letters
    var _th = 18 + _rows * 18 + 14 + 8;
    var _fields = _th;
    if (_ask) { _fields += 58; }
    // room for the biggest box, so the panel keeps its size while you type
    var _ph = 64 * _k;
    if (_ask) { _ph = 98 * _k; }
    var _h = 20 + 34 + 10 + _fields + 24 + _ph + 10 + 40 + 36 + 20;
    var _x1 = floor((_gw - _w) / 2);
    var _y1 = max(8, floor((_gh - _h) / 2)) + round((1 - _a) * 16);
    var _x2 = _x1 + _w;
    var _y2 = _y1 + _h;
    var _title = "Show a message";
    if (_ask) { _title = "Ask a question"; }
    ui_panel(_x1, _y1, _x2, _y2, "");
    ui_text(_x1 + 24, _y1 + 20 + 17, _title, c_white, fa_left, fa_middle, global.f_title, _a);

    var _foc = -1;
    if (ui_focus == "dlg_text") { _foc = 0; }
    if (ui_focus == "dlg_choices") { _foc = 1; }
    var _cy = _y1 + 20 + 34 + 10;
    var _lab = "Message (" + string(string_length(_d.text)) + " of " + string(DLG_TEXT_MAX) + " letters)";
    if (_ask) { _lab = "Question (" + string(string_length(_d.text)) + " of " + string(DLG_TEXT_MAX) + " letters, or none)"; }
    ui_label(_x1 + 24, _cy, _lab);
    var _nt = ui_textarea("dlg_text", _x1 + 24, _cy + 18, _tw, _rows, _d.text, DLG_TEXT_MAX, "What it says|Up to " + string(DLG_COLS) + " letters a line and " + string(DLG_ROWS) + " lines a page. ADAM cuts it between words, and what does not fit goes on the next page. Click anywhere in it to change it there; the arrow keys, Home, End and Delete work too.");
    set_val(_d, "text", _nt, "dlgtext");
    _cy += _th;
    if (_ask)
    {
        ui_label(_x1 + 24, _cy, "Answers, with a / between them (up to " + string(DLG_ANS) + ")");
        var _nc = ui_textfield("dlg_choices", _x1 + 24, _cy + 18, _tw, 32, _d.choices, DLG_CHOICES_MAX, "Answers|For example: Yes / No, or Sword / Shield / Potion / Nothing. The player picks one with up and down, then fire. The variable picked on the rule card (or the counter) becomes 1 for the first, 2 for the second and so on, for IF lines on the rules below it. A shop: put the rule for 'not enough gold' above the one that pays, and end both with 'Set a variable' choice to 0 (the quick recipe 'A shop' has all of it).");
        set_val(_d, "choices", _nc, "dlgchoices");
        _cy += 58;
        if (_foc >= 0 && keyboard_check_pressed(vk_tab))
        {
            if (_foc == 0)
            {
                ui_focus = "dlg_choices";
                keyboard_string = _d.choices;
            }
            else
            {
                ui_focus = "dlg_text";
                keyboard_string = _d.text;
            }
        }
    }

    // the box as the game shows it: the page being typed, or the one picked
    var _pages = dialog_pages(_d.text);
    var _np = array_length(_pages);
    if (dlg_seen != _d.text)
    {
        dlg_seen = _d.text;
        dlg_page = _np - 1;
        if (ui_focus == "dlg_text") { dlg_page = min(dlg_page, array_length(dialog_pages(keyboard_string)) - 1); }     // where the caret is
    }
    dlg_page = clamp(dlg_page, 0, _np - 1);
    ui_label(_x1 + 24, _cy + 2, "On the Amiga: page " + string(dlg_page + 1) + " of " + string(_np));
    if (_np > 1)
    {
        if (ui_button("dlg_prev", _x2 - 24 - 60, _cy - 4, 28, 24, "<", "Page before|Shows the page before this one.", BTN_GHOST)) { dlg_page = max(0, dlg_page - 1); }
        if (ui_button("dlg_next", _x2 - 24 - 28, _cy - 4, 28, 24, ">", "Next page|Shows the next page. In the game fire turns the page.", BTN_GHOST)) { dlg_page = min(_np - 1, dlg_page + 1); }
    }
    _cy += 24;
    var _ans = dialog_answers(_d);
    dialog_preview(_x1 + floor((_w - 320 * _k) / 2), _cy, _k, _pages, dlg_page, _ans);
    _cy += _ph + 10;

    var _pr = dialog_problems(_d);
    if (array_length(_pr) > 0) { ui_text_wrap(_x1 + 24, _cy, _pr[0], global.TH.warn, _tw, global.f_small, _a); }
    else { ui_text_wrap(_x1 + 24, _cy, "The game stands still while the box is up; the music plays on. The card's next DO lines happen after it.", global.TH.text_faint, _tw, global.f_small, _a); }

    var _by = _y2 - 20 - 36;
    var _close = ui_button("dlg_done", _x2 - 24 - 120, _by, 120, 36, "Done", "Done|Closes this panel. The text is already in the rule; Undo takes it back.", BTN_ACCENT);
    if (_foc < 0 && (keyboard_check_pressed(vk_escape) || keyboard_check_pressed(vk_enter))) { _close = true; }
    if (ui_pressed && !point_in_rectangle(ui_mx, ui_my, _x1, _y1, _x2, _y2))
    {
        ui_take_click();
        _close = true;
    }
    ui_force_input = false;
    if (_close)
    {
        dlg_active = false;
        dlg_line = undefined;
        ui_focus = "";
    }
}
