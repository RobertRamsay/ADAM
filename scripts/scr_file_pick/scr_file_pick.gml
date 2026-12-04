/// ADAM - asking the user for a file.
/// Windows and macOS: the system's own Open / Save box (get_open_filename /
/// get_save_filename). Linux: GameMaker's Linux runner has none - both return ""
/// at once without showing anything - so ADAM draws its own box: the folder's
/// sub-folders and the files the filter lets through, a path line, and a name
/// line (fpick_draw). State fpick_* in obj_app Create.
///
/// Every place that asks for a file calls file_pick with a function to run on the
/// answer; with the system box it runs before file_pick returns, as before.

/// True where GameMaker shows the system's file boxes
function file_dialogs_native()
{
    return os_type != os_linux;
}

/// Asks for a file. _save: a Save box (else Open). _filter: GameMaker's
/// "Name|*.png;*.jpg|Name 2|*.wav" form. _default: the file name offered (Save).
/// _title: the box's title (ADAM's own box). _func(_path, _arg) runs with the file
/// chosen; it does not run when the box is cancelled.
function file_pick(_save, _filter, _default, _title, _func, _arg)
{
    if (file_dialogs_native())
    {
        var _p = "";
        if (_save) { _p = get_save_filename(_filter, _default); }
        else { _p = get_open_filename(_filter, _default); }
        if (_p != "") { _func(_p, _arg); }
        return;
    }
    fpick_active = true;
    fpick_anim = 0;
    fpick_save = _save;
    fpick_title = _title;
    fpick_func = _func;
    fpick_arg = _arg;
    fpick_pats = fpick_patterns(_filter);
    fpick_name = "";
    if (_save) { fpick_name = filename_name(_default); }
    var _dir = fpick_lastdir;
    if (_dir == "" || !directory_exists(_dir)) { _dir = environment_get_variable("HOME"); }
    if (_dir == "" || !directory_exists(_dir)) { _dir = "/"; }
    fpick_go(_dir);
    ui_popup_open = false;
    ui_focus = "";
}

/// The filter's patterns, lower case: { all (a *.* pattern), exts [".png" ...],
/// names ["fs-uae" ...] (patterns that are whole file names) }
function fpick_patterns(_filter)
{
    var _out = { all : false, exts : [], names : [] };
    var _parts = string_split(_filter, "|");
    for (var i = 1; i < array_length(_parts); i += 2)
    {
        var _pp = string_split(_parts[i], ";");
        for (var k = 0; k < array_length(_pp); k++)
        {
            var _q = string_lower(string_trim(_pp[k]));
            if (_q == "") { continue; }
            if (_q == "*.*" || _q == "*") { _out.all = true; }
            else if (string_copy(_q, 1, 2) == "*.") { array_push(_out.exts, string_delete(_q, 1, 1)); }
            else { array_push(_out.names, _q); }
        }
    }
    if (array_length(_out.exts) == 0 && array_length(_out.names) == 0) { _out.all = true; }
    return _out;
}

/// Does file name _n pass the filter?
function fpick_match(_n)
{
    if (fpick_pats.all) { return true; }
    var _l = string_lower(_n);
    for (var i = 0; i < array_length(fpick_pats.names); i++)
    {
        if (_l == fpick_pats.names[i]) { return true; }
    }
    var _e = string_lower(filename_ext(_n));
    for (var k = 0; k < array_length(fpick_pats.exts); k++)
    {
        if (_e == fpick_pats.exts[k]) { return true; }
    }
    return false;
}

/// Shows folder _dir: reads its sub-folders and the files that pass the filter
/// (hidden ones left out), folders first, each in name order
function fpick_go(_dir)
{
    var _d = _dir;
    while (string_length(_d) > 1 && string_char_at(_d, string_length(_d)) == "/") { _d = string_copy(_d, 1, string_length(_d) - 1); }
    if (_d == "") { _d = "/"; }
    fpick_dir = _d;
    fpick_pathtext = _d;
    fpick_sel = -1;
    var _base = _d;
    if (_base != "/") { _base += "/"; }
    var _dirs = [];
    var _files = [];
    var _n = file_find_first(_base + "*", fa_directory);
    while (_n != "")
    {
        if (string_char_at(_n, 1) != ".")
        {
            if (directory_exists(_base + _n)) { array_push(_dirs, _n); }
            else if (fpick_match(_n)) { array_push(_files, _n); }
        }
        _n = file_find_next();
    }
    file_find_close();
    var _cmp = function(_a, _b)
    {
        var _la = string_lower(_a);
        var _lb = string_lower(_b);
        if (_la < _lb) { return -1; }
        if (_la > _lb) { return 1; }
        return 0;
    };
    array_sort(_dirs, _cmp);
    array_sort(_files, _cmp);
    fpick_list = [];
    for (var i = 0; i < array_length(_dirs); i++) { array_push(fpick_list, { name : _dirs[i], dir : true }); }
    for (var k = 0; k < array_length(_files); k++) { array_push(fpick_list, { name : _files[k], dir : false }); }
    if (ds_map_exists(ui_scroll, "fpick_list")) { ds_map_replace(ui_scroll, "fpick_list", 0); }
}

/// The folder above the one shown
function fpick_up()
{
    if (fpick_dir == "/") { return; }
    var _p = string_last_pos("/", fpick_dir);
    if (_p <= 1) { fpick_go("/"); }
    else { fpick_go(string_copy(fpick_dir, 1, _p - 1)); }
}

/// _name as a full path: as it is when it starts with / (or ~/), else in the folder shown
function fpick_full(_name)
{
    if (string_char_at(_name, 1) == "/") { return _name; }
    if (string_copy(_name, 1, 2) == "~/") { return environment_get_variable("HOME") + string_delete(_name, 1, 1); }
    if (fpick_dir == "/") { return "/" + _name; }
    return fpick_dir + "/" + _name;
}

/// Open / Save button (or Enter): a folder named goes into that folder; else the file
/// is the answer (Open: it must be there; Save: asks first before replacing one)
function fpick_ok()
{
    var _name = string_trim(fpick_name);
    if (_name == "" && fpick_sel >= 0 && fpick_sel < array_length(fpick_list))
    {
        if (fpick_list[fpick_sel].dir)
        {
            fpick_go(fpick_full(fpick_list[fpick_sel].name));
            return;
        }
        _name = fpick_list[fpick_sel].name;
    }
    if (_name == "") { return; }
    var _path = fpick_full(_name);
    if (directory_exists(_path))
    {
        fpick_name = "";
        fpick_go(_path);
        return;
    }
    if (!fpick_save)
    {
        if (!file_exists(_path))
        {
            toast("There is no file " + filename_name(_path) + " there", 1);
            return;
        }
        fpick_finish(_path);
        return;
    }
    if (!directory_exists(filename_dir(_path)))
    {
        toast("There is no folder " + filename_dir(_path), 1);
        return;
    }
    if (file_exists(_path))
    {
        // the confirm box is drawn over this one; this one closes first
        fpick_active = false;
        confirm_open("Replace " + filename_name(_path) + "?", "There is already a file with that name in " + filename_dir(_path) + ". Saving replaces it.", "Replace", "Cancel", true, fpick_replace_yes, { path : _path, func : fpick_func, arg : fpick_arg });
        return;
    }
    fpick_finish(_path);
}

/// Confirm callback of a Save over an existing file: _c = { path, func, arg }
function fpick_replace_yes(_c)
{
    fpick_lastdir = filename_dir(_c.path);
    _c.func(_c.path, _c.arg);
}

/// Closes the box and gives the caller its file
function fpick_finish(_path)
{
    fpick_active = false;
    fpick_lastdir = filename_dir(_path);
    ui_focus = "";
    fpick_func(_path, fpick_arg);
}

/// ADAM's own file box, drawn over the page while fpick_active (Linux)
function fpick_draw(_gw, _gh)
{
    if (!fpick_active) { return; }
    fpick_anim = lerp(fpick_anim, 1, 0.2);
    var _a = fpick_anim;
    var _was_editing = (ui_focus != "");
    ui_force_input = true;

    draw_set_alpha(0.6 * _a);
    draw_rectangle_colour(0, 0, _gw, _gh, c_black, c_black, global.TH.bg_bot, global.TH.bg_bot, false);
    draw_set_alpha(1);

    var _w = min(860, _gw - 80);
    var _h = min(620, _gh - 60);
    var _x1 = floor((_gw - _w) / 2);
    var _y1 = floor((_gh - _h) / 2) + round((1 - _a) * 16);
    var _x2 = _x1 + _w;
    var _y2 = _y1 + _h;
    ui_panel(_x1, _y1, _x2, _y2, "");
    ui_text(_x1 + 24, _y1 + 30, ui_text_fit(fpick_title, global.f_title, _w - 48), c_white, fa_left, fa_middle, global.f_title, _a);

    // the folder: a path line (type a folder or a file and press Go), Up and Home
    var _py = _y1 + 58;
    ui_heading(_x1 + 24, _py, "Folder");
    var _bw = 70;
    var _fw = _w - 48 - 3 * (_bw + 8);
    fpick_pathtext = ui_textfield("fpick_path", _x1 + 24, _py + 18, _fw, 32, fpick_pathtext, 400, "Folder|The folder shown. Type a folder (or a whole file path) and press Go.");
    var _go = ui_button("fpick_go", _x1 + 24 + _fw + 8, _py + 18, _bw, 32, "Go", "Go|Shows the folder typed on the left (or picks the file typed there).", BTN_NORMAL);
    if (ui_focus == "fpick_path" && keyboard_check_pressed(vk_enter)) { _go = true; }
    if (_go)
    {
        var _t = string_trim(fpick_pathtext);
        if (string_copy(_t, 1, 1) == "~") { _t = environment_get_variable("HOME") + string_delete(_t, 1, 1); }
        if (directory_exists(_t)) { fpick_go(_t); }
        else if (file_exists(_t) || fpick_save)
        {
            fpick_name = _t;
            fpick_ok();
            ui_force_input = false;
            return;
        }
        else { toast("There is no folder " + _t, 1); }
    }
    if (ui_button("fpick_up", _x1 + 24 + _fw + 8 + _bw + 8, _py + 18, _bw, 32, "Up", "Up|The folder this one is in.", BTN_NORMAL)) { fpick_up(); }
    if (ui_button("fpick_home", _x2 - 24 - _bw, _py + 18, _bw, 32, "Home", "Home|Your home folder.", BTN_NORMAL)) { fpick_go(environment_get_variable("HOME")); }

    // the list: folders (with a /) then the files the filter lets through
    var _ly1 = _py + 62;
    var _ly2 = _y2 - 22 - 36 - 16 - 50;
    ui_inset(_x1 + 24, _ly1, _x2 - 24, _ly2, 8);
    var _rowh = 30;
    var _n = array_length(fpick_list);
    var _content = _n * _rowh + 8;
    var _off = ui_scroll_begin("fpick_list", _x1 + 26, _ly1 + 2, _x2 - 26, _ly2 - 2, _content);
    var _open = -1;
    for (var i = 0; i < _n; i++)
    {
        var _ry = _ly1 + 6 + i * _rowh - _off;
        if (_ry < _ly1 - _rowh || _ry > _ly2) { continue; }
        var _e = fpick_list[i];
        var _hot = ui_register("fpick_row_" + string(i), _x1 + 30, _ry, _x2 - 44, _ry + _rowh - 2, "");
        if (fpick_sel == i) { ui_rrect(_x1 + 30, _ry, _x2 - 44, _ry + _rowh - 2, 6, global.TH.accent, global.TH.accent_dark, 0.9); }
        else if (_hot) { ui_rrect(_x1 + 30, _ry, _x2 - 44, _ry + _rowh - 2, 6, global.TH.btn_hot_top, global.TH.btn_hot_bot, 0.6); }
        var _label = _e.name;
        var _col = global.TH.text;
        if (_e.dir)
        {
            _label += "/";
            _col = global.TH.accent2;
            if (fpick_sel == i) { _col = c_white; }
        }
        ui_text(_x1 + 42, _ry + _rowh / 2 - 1, ui_text_fit(_label, global.f_body, _w - 100), _col, fa_left, fa_middle, global.f_body, _a);
        if (_hot && ui_pressed)
        {
            ui_take_click();
            if (fpick_click == i && current_time - fpick_click_t < 400) { _open = i; }
            fpick_click = i;
            fpick_click_t = current_time;
            fpick_sel = i;
            if (!_e.dir) { fpick_name = _e.name; }
        }
    }
    if (_n == 0)
    {
        var _empty = "No folders or files that fit here";
        if (fpick_save) { _empty = "No folders here - type a name below to save in this one"; }
        ui_text(_x1 + 42, _ly1 + 22, _empty, global.TH.text_faint, fa_left, fa_middle, global.f_body, _a);
    }
    ui_scroll_end("fpick_list", _x1 + 26, _ly1 + 2, _x2 - 26, _ly2 - 2, _content);

    // the name, and the buttons
    var _ny = _ly2 + 12;
    ui_heading(_x1 + 24, _ny, "File name");
    fpick_name = ui_textfield("fpick_name", _x1 + 24, _ny + 18, _w - 48, 32, fpick_name, 255, "File name|The file to open or save, in the folder shown (or a whole path).");
    var _by = _y2 - 22 - 36;
    var _oklabel = "Open";
    if (fpick_save) { _oklabel = "Save"; }
    var _ok = ui_button("fpick_ok", _x2 - 24 - 120, _by, 120, 36, _oklabel, _oklabel + "|Or press Enter. A folder chosen opens that folder.", BTN_ACCENT);
    var _no = ui_button("fpick_cancel", _x2 - 24 - 120 - 10 - 110, _by, 110, 36, "Cancel", "Cancel|Goes back without a file. Esc does the same.", BTN_NORMAL);
    ui_text(_x1 + 24, _by + 18, ui_text_fit("Double-click a folder to open it, a file to pick it.   Enter = " + _oklabel + "   Esc = Cancel", global.f_small, _w - 48 - 250), global.TH.text_faint, fa_left, fa_middle, global.f_small, _a);

    if (keyboard_check_pressed(vk_escape) && !_was_editing) { _no = true; }
    if (keyboard_check_pressed(vk_enter) && ui_focus != "fpick_path") { _ok = true; }
    ui_force_input = false;

    if (_no)
    {
        fpick_active = false;
        ui_focus = "";
        return;
    }
    if (_open >= 0)
    {
        var _oe = fpick_list[_open];
        if (_oe.dir)
        {
            fpick_go(fpick_full(_oe.name));
            return;
        }
        fpick_name = _oe.name;
        _ok = true;
    }
    if (_ok) { fpick_ok(); }
}
