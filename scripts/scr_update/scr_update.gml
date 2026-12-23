/// ADAM - "a new version is out" check.
///
/// At start-up ADAM fetches latest.json from the public repo (one small GET,
/// nothing about the user is sent) and, when its version is newer than
/// ADAM_VERSION, shows a pulsing card in the bottom-right corner on every page
/// and keeps a pulsing update badge in the bottom status bar for the whole
/// session, both linking to the itch.io page. Off with Home > Studio >
/// "Check for updates".
/// latest.json is updated (and pushed) only AFTER a release is on itch.io -
/// see docs/RELEASE.md. It holds:
///   { "version" : "1.0.2", "lite_url" : "https://...", "pro_url" : "https://...",
///     "notes" : "One line about what is new" }

#macro ADAM_UPDATE_URL "https://raw.githubusercontent.com/RobertRamsay/ADAM/main/latest.json"

/// Starts the check (from Create, after the settings are loaded)
function update_check_start()
{
    if (!update_check_on) { return; }
    if (ADAM_UPDATE_URL == "") { return; }
    update_req = http_get(ADAM_UPDATE_URL);
}

/// True when version string _a is newer than _b ("1.0.10" > "1.0.9")
function version_newer(_a, _b)
{
    var _pa = string_split(_a, ".");
    var _pb = string_split(_b, ".");
    var _n = max(array_length(_pa), array_length(_pb));
    for (var i = 0; i < _n; i++)
    {
        var _va = 0;
        var _vb = 0;
        if (i < array_length(_pa))
        {
            var _da = string_digits(_pa[i]);
            if (_da != "") { _va = real(_da); }
        }
        if (i < array_length(_pb))
        {
            var _db = string_digits(_pb[i]);
            if (_db != "") { _vb = real(_db); }
        }
        if (_va > _vb) { return true; }
        if (_va < _vb) { return false; }
    }
    return false;
}

/// Dev tool (ADAM_DEV_TOOLS): Shift+F9 toggles a preview of the "new version"
/// card and pulsing status-bar badge without touching latest.json.
function update_preview_toggle()
{
    if (!ADAM_DEV_TOOLS) { return; }
    if (update_latest != "")
    {
        update_latest = "";
        update_url = "";
        update_notes = "";
        update_card_on = false;
        update_card_rect = [0, 0, 0, 0];
        toast("Dev: update preview off", 0);
    }
    else
    {
        update_latest = "9.9.9";
        update_url = ADAM_PRO_URL;
        update_notes = "Preview of the new-version alert: this pulsing card appears on every page, and the flashing badge stays in the bottom bar.";
        update_card_on = true;
        update_card_anim = 0;
        toast("Dev: previewing update alert (Shift+F9 to clear)", 0);
    }
}

/// Async HTTP event: the reply to update_check_start
function update_async()
{
    if (update_req < 0) { return; }
    if (async_load[? "id"] != update_req) { return; }
    if (async_load[? "status"] == 1) { return; }
    update_req = -1;
    if (async_load[? "status"] != 0 || async_load[? "http_status"] != 200) { return; }   // offline: say nothing
    var _data = undefined;
    try
    {
        _data = json_parse(async_load[? "result"]);
    }
    catch (_e)
    {
        return;
    }
    if (!is_struct(_data)) { return; }
    var _ver = _data[$ "version"];
    if (!is_string(_ver)) { return; }
    if (!version_newer(_ver, ADAM_VERSION)) { return; }
    var _url = _data[$ "lite_url"];
    if (pro_edition()) { _url = _data[$ "pro_url"]; }
    if (!is_string(_url) || _url == "") { _url = ADAM_PRO_URL; }
    var _notes = _data[$ "notes"];
    if (!is_string(_notes)) { _notes = ""; }
    update_latest = _ver;
    update_url = _url;
    update_notes = _notes;
    update_card_on = true;
    update_card_anim = 0;
}

/// Pulsing badge in the bottom status bar, shown on every page for the whole
/// session once a newer version is found (even after clicking "Not now" on
/// the corner card). Returns its drawn width in UI pixels, or 0 when hidden.
function update_bar_draw(_x, _y, _h)
{
    if (update_latest == "") { return 0; }
    var _lab = "New: ADAM " + update_latest;
    draw_set_font(global.f_bold);
    var _w = 24 + ceil(ui_sw(_lab)) + 12;
    var _r = _h * 0.5;
    var _help = "ADAM " + update_latest + " is available|A newer version of ADAM is out on itch.io. Click to view what is new and download it.";
    var _hot = ui_register("bar_update", _x, _y, _x + _w, _y + _h, _help);
    var _htgt = 0;
    if (_hot) { _htgt = 1; }
    var _ha = ui_anim_to("bar_update", _htgt);
    var _pulse = 0.5 + 0.5 * sin(current_time / 280);
    var _k = max(_pulse, _ha);

    ui_glow(_x, _y, _x + _w, _y + _h, _r, global.TH.accent2, 0.35 + 0.65 * _k);
    var _ct = merge_colour(make_colour_rgb(255, 196, 110), c_white, 0.08 + 0.28 * _k);
    var _cb = merge_colour(make_colour_rgb(200, 96, 14), global.TH.accent2, 0.15 + 0.45 * _k);
    var _oy = 0;
    if (_hot && ui_held)
    {
        _oy = 1;
        _ct = merge_colour(_ct, c_black, 0.15);
        _cb = merge_colour(_cb, c_black, 0.1);
    }
    ui_rrect(_x, _y + 1, _x + _w, _y + _h + 1, _r, c_black, c_black, 0.4);
    ui_rrect(_x, _y + _oy, _x + _w, _y + _h + _oy, _r, _ct, _cb, 1);
    ui_rrect_line(_x, _y + _oy, _x + _w, _y + _h + _oy, _r, merge_colour(global.TH.warn, c_white, 0.4 * _k), 0.7 + 0.3 * _k, 1);
    // flashing beacon dot
    var _dx = _x + 12;
    var _dy = _y + _h * 0.5 + _oy;
    draw_circle_colour(_dx, _dy, 3.2 + _pulse * 1.1, c_white, global.TH.warn, false);
    ui_text(_x + 22, _dy, _lab, make_colour_rgb(34, 18, 4), fa_left, fa_middle, global.f_bold, 1);

    if (_hot && ui_pressed)
    {
        ui_take_click();
        if (update_card_on || tut_offer_on || tut_active || les_active)
        {
            url_open(update_url);
        }
        else
        {
            update_card_on = true;
            update_card_anim = 0;
        }
    }
    return _w;
}

/// The card, bottom right. Drawn over every page (not just Home); the page
/// stays usable and only clicks on the card are taken (see ui_frame_begin).
/// Waits while a bigger panel or the tour offer is up.
function update_card_draw(_gw, _gh)
{
    if (!update_card_on || tut_offer_on || tut_active || les_active || machine_pick_active || about_active || whatsnew_active || confirm_active || submit_active || crash_active || dlg_active)
    {
        update_card_rect = [0, 0, 0, 0];
        return;
    }
    update_card_anim = lerp(update_card_anim, 1, 0.15);
    var _a = update_card_anim;
    var _pulse = 0.5 + 0.5 * sin(current_time / 280);
    var _w = 380;
    var _body = "A new version of ADAM is ready to download on itch.io.";
    if (update_notes != "") { _body = update_notes; }
    draw_set_font(global.f_body);
    var _bh = ceil(ui_sh_ext(_body, _w - 40));
    var _h = 20 + 26 + 8 + _bh + 16 + 34 + 18;
    var _x1 = _gw - _w - 20;
    var _y1 = _gh - 46 - _h - 14 + round((1 - _a) * 20);
    var _x2 = _x1 + _w;
    var _y2 = _y1 + _h;
    update_card_rect = [_x1, _y1, _x2, _y2];
    ui_force_input = true;
    var _pr = global.TH.radius + 2;
    ui_glow(_x1, _y1, _x2, _y2, _pr, global.TH.accent2, (0.4 + 0.6 * _pulse) * _a);
    ui_panel(_x1, _y1, _x2, _y2, "");
    var _rim = merge_colour(global.TH.accent2, global.TH.warn, _pulse);
    ui_rrect_line(_x1, _y1, _x2, _y2, _pr, _rim, (0.55 + 0.45 * _pulse) * _a, 2);
    draw_boing(_x1 + 20, _y1 + 20, 26, _a);
    ui_text(_x1 + 56, _y1 + 33, ui_text_fit("ADAM " + update_latest + " is out", global.f_title, _w - 56 - 20), merge_colour(c_white, global.TH.warn, 0.35 * _pulse), fa_left, fa_middle, global.f_title, _a);
    ui_text_wrap(_x1 + 20, _y1 + 20 + 26 + 8, _body, global.TH.text, _w - 40, global.f_body, _a);
    var _by = _y2 - 18 - 34;
    var _close = false;
    ui_glow(_x2 - 20 - 120, _by, _x2 - 20, _by + 34, global.TH.radius, global.TH.warn, (0.3 + 0.55 * _pulse) * _a);
    if (ui_button("update_get", _x2 - 20 - 120, _by, 120, 34, "Get it", "Get it|Opens the ADAM page on itch.io, where the new version is. Install it over this one - your projects are kept.", BTN_ON))
    {
        url_open(update_url);
        _close = true;
    }
    if (ui_button("update_later", _x2 - 20 - 120 - 10 - 110, _by, 110, 34, "Not now", "Not now|Hides this card for now. The flashing update badge in the bottom bar stays so you can open it anytime. Turn the check off on Home > Studio.", BTN_NORMAL)) { _close = true; }
    ui_force_input = false;
    if (_close)
    {
        update_card_on = false;
        update_card_rect = [0, 0, 0, 0];
    }
}
