/// ADAM - Build workspace

function build_log_add(_text, _kind)
{
    array_push(build_log, { text : _text, kind : _kind });
    if (array_length(build_log) > 200) { array_delete(build_log, 0, 1); }
}

/// Asks where to save the .adf (file dialog, named after the game) and stores it
/// in out_path and the settings ini. Returns false when the dialog is cancelled.
function build_choose_output()
{
    var _name = string_replace_all(proj.name, " ", "_");
    var _p = get_save_filename("Amiga disk image|*.adf", _name + ".adf");
    if (_p == "") { return false; }
    if (string_lower(filename_ext(_p)) != ".adf") { _p += ".adf"; }
    out_path = _p;
    settings_save();
    return true;
}

/// True when God mode is on with something ticked
function god_on()
{
    return god_mode && (god_lives || god_skip);
}

/// The H_FLAGS bits of a God mode test copy (engine.s H_FLAGS)
function god_flags()
{
    var _f = 0;
    if (!god_mode) { return 0; }
    if (god_lives) { _f |= 2; }
    if (god_skip) { _f |= 4; }
    return _f;
}

/// _run: play it in FS-UAE. _start: a test copy that starts on this level (Levels page Test,
/// 0 = the real start). _god: God mode applies (Build and play; never for a game played from Home)
function build_ws_build(_run, _start = 0, _god = true)
{
    // Build & play with no disk chosen yet (an example, a new game): play a test
    // disk from the temp folder straight away. Build on its own asks where to save.
    var _path = out_path;
    var _test = false;
    var _tf = 0;
    if (_run && _god) { _tf = god_flags(); }
    if (_run && _start > 0) { _tf |= clamp(_start, 1, LEVEL_MAX) << 8; }
    if (_tf != 0)
    {
        // a test copy never overwrites the disk you chose
        _path = temp_directory + "adam_test.adf";
        _test = true;
    }
    else if (_path == "")
    {
        if (_run)
        {
            _path = temp_directory + "adam_test.adf";
            _test = true;
        }
        else
        {
            if (!build_choose_output()) { return; }
            _path = out_path;
        }
    }
    var _t0 = current_time;
    build_tflags = _tf;
    var _ok = build_adf(_path);
    build_tflags = 0;
    if (_ok)
    {
        build_log_add(build_msg + "  (" + string(current_time - _t0) + " ms)", 0);
        if (_tf != 0)
        {
            var _what = "Test copy";
            if (_start > 0) { _what += ", starting on level " + string(_start); }
            if ((_tf & 2) != 0) { _what += ", lives never run out"; }
            if ((_tf & 4) != 0) { _what += ", F8 ends the level"; }
            build_log_add(_what + " - your own disk is not changed. Build makes the real game.", 0);
        }
        else if (_test) { build_log_add("Test disk in the temp folder - press Build to save the disk where you want it.", 0); }
        for (var i = 0; i < array_length(build_warnings); i++) { build_log_add(build_warnings[i], 1); }
        toast("Build complete!", 0);
        build_make_listing();
        if (_run) { launch_fsuae(_path); }
    }
    else
    {
        build_log_add(build_msg, 2);
        toast("Build failed - see the log", 2);
    }
}

/// Checklist mark centred on (_x, _y): _kind 0 green tick, 1 warning "!",
/// 2 error "!", anything else an accent "!" (information)
function draw_check(_x, _y, _kind)
{
    var _c = global.TH.accent2;
    if (_kind == 0) { _c = make_colour_rgb(95, 211, 140); }
    if (_kind == 1) { _c = global.TH.warn; }
    if (_kind == 2) { _c = global.TH.danger; }
    draw_circle_colour(_x, _y, 10, _c, merge_colour(_c, c_black, 0.25), false);
    if (_kind == 0)
    {
        draw_line_width_colour(_x - 5, _y, _x - 1, _y + 4, 2, c_white, c_white);
        draw_line_width_colour(_x - 1, _y + 4, _x + 5, _y - 4, 2, c_white, c_white);
    }
    else
    {
        draw_line_width_colour(_x, _y - 5, _x, _y + 1, 2, c_white, c_white);
        draw_circle_colour(_x, _y + 5, 1.5, c_white, c_white, false);
    }
}

/// Path row: label, inset path text and a button. Returns true when the button is pressed.
function build_path_row(_id, _x, _y, _w, _label, _value, _empty, _btn, _help)
{
    ui_heading(_x, _y, _label);
    var _v = _value;
    if (_v == "") { _v = _empty; }
    ui_inset(_x, _y + 18, _x + _w - 96, _y + 50, 8);
    ui_text(_x + 10, _y + 34, ui_text_fit(_v, global.f_small, _w - 120), global.TH.text_dim, fa_left, fa_middle, global.f_small, 1);
    return ui_button(_id, _x + _w - 88, _y + 18, 88, 32, _btn, _help, BTN_NORMAL);
}

/// Draws the Build page in the rect (_x1, _y1)-(_x2, _y2): left column with the
/// checklist, God mode, FS-UAE / Kickstart / joystick settings and the chip RAM
/// bar (from the last build); right panel with the build log and listing.
function ws_build_draw(_x1, _y1, _x2, _y2)
{
    var _lw = min(500, floor((_x2 - _x1) * 0.42));
    ui_panel(_x1, _y1, _x1 + _lw, _y2, "Build your game");
    var _fx = _x1 + 20;
    var _fw = _lw - 40;
    var _y = _y1 + 58;
    var _m = machine_cur();

    // checklist
    var _na = array_length(proj.actors);
    var _nr = array_length(proj.rules);
    var _has_player = false;
    for (var i = 0; i < _na; i++)
    {
        if (proj.actors[i].role == 0 || proj.actors[i].role == 6) { _has_player = true; }
    }
    var _lose = false;
    var _end = false;
    for (var r = 0; r < _nr; r++)
    {
        if (rule_has_act(proj.rules[r], 1)) { _lose = true; }
        if (rule_has_act(proj.rules[r], 9) || rule_has_act(proj.rules[r], 10) || rule_has_act(proj.rules[r], 17)) { _end = true; }
    }
    var _alloc = actors_alloc_channels();
    var _conf = 0;
    for (var c = 0; c < array_length(_alloc.conflict); c++)
    {
        if (_alloc.conflict[c]) { _conf += 1; }
    }
    var _items = [];
    var _kinds = [];
    array_push(_items, "Target: " + _m.name + " (" + _m.chipset + ", " + _m.ram_label + ")");
    array_push(_kinds, 0);
    // a 512KB-chip A500 is not the target, so a big game only warns (see A500_512K_CHIP_KB)
    if (build_ok && !_m.aga)
    {
        if (build_size > (A500_512K_CHIP_KB - OS_RESERVE_KB) * 1024) { array_push(_items, "Last build is too big for a 512KB chip A500 (fine on 1MB)"); array_push(_kinds, 1); }
        else { array_push(_items, "Last build also fits a 512KB chip A500"); array_push(_kinds, 0); }
    }
    if (_has_player) { array_push(_items, "There is a Player actor for the joystick"); array_push(_kinds, 0); }
    else { array_push(_items, "No Player actor - set one on the Actors page"); array_push(_kinds, 1); }
    var _nspr = 0;
    var _nbob = 0;
    for (var c2 = 0; c2 < array_length(_alloc.chan); c2++)
    {
        if (_alloc.att[c2]) { _nspr += 2; }         // a 16-colour one is two joined
        else if (_alloc.chan[c2] >= 0) { _nspr += 1; }
        else if (!proj.tiles_on) { _nbob += 1; }
    }
    var _sline = string(_nspr) + " of 8 hardware sprites used";
    if (_nbob > 0) { _sline += ", plus " + string(_nbob) + " BOB(s)"; }
    array_push(_items, _sline);
    if (_na > 0) { array_push(_kinds, 0); } else { array_push(_kinds, 1); }
    var _bmax = bobs_max(_m, proj.depth);
    if (bobs_load() > _bmax)
    {
        array_push(_items, string(_nbob) + " BOBs is a lot for the " + _m.short_name + " at " + string(1 << proj.depth) + " colours - about " + string(_bmax) + " small ones keep it smooth (big BOBs count as several), more and the game slows down");
        array_push(_kinds, 1);
    }
    if (_na > array_length(_alloc.chan))
    {
        array_push(_items, string(_na - array_length(_alloc.chan)) + " actor(s) left off the disk (" + string(array_length(_alloc.chan)) + " is the most)");
        array_push(_kinds, 1);
    }
    if (_conf > 0) { array_push(_items, string(_conf) + " actor(s) shown in other sprite colours than their own (Actors page)"); array_push(_kinds, 1); }
    array_push(_items, string(_nr) + " rule(s)");
    if (_nr > 0) { array_push(_kinds, 0); } else { array_push(_kinds, 1); }
    if (_end) { array_push(_items, "The game can end (game over or win)"); array_push(_kinds, 0); }
    else { array_push(_items, "Nothing ends the game yet - add a Game over or You win rule"); array_push(_kinds, 1); }
    if (proj.levels_on)
    {
        array_push(_items, string(array_length(proj.levels)) + " level(s) with hills");
        array_push(_kinds, 0);
        var _gl = false;
        for (var g = 0; g < _nr; g++)
        {
            if (rule_has_act(proj.rules[g], 17)) { _gl = true; }
        }
        if (proj.goal_on && _gl) { array_push(_items, "Collect " + string(proj.goal) + " " + string_lower(proj.goal_label) + " to finish each level"); array_push(_kinds, 0); }
        else { array_push(_items, "Nothing finishes a level - add a 'Count towards the level goal' rule"); array_push(_kinds, 1); }
    }
    if (proj.show_lives && !_lose) { array_push(_items, "Lives are shown but no rule takes a life away"); array_push(_kinds, 1); }
    if (build_ok && build_disk2 != "") { array_push(_items, "Two disks: " + filename_name(build_disk2) + " holds level music or maps (FS-UAE puts it in DF1)"); array_push(_kinds, 0); }

    // long checklist lines wrap instead of being cut short; the column scrolls
    // when it is taller than the panel (a 760-high window, a long checklist)
    draw_set_font(global.f_body);
    var _ih = [];
    var _content = 12 + 22;
    for (var k0 = 0; k0 < array_length(_items); k0++)
    {
        var _ihk = 28;
        if (ui_sw(_items[k0]) > _fw - 34) { _ihk = max(28, ceil(ui_sh_ext(_items[k0], _fw - 34)) + 10); }
        array_push(_ih, _ihk);
        _content += _ihk;
    }
    _content += 10 + 54 + 62 + 60 + 36 + 40 + 132 + 68 + 20 + 34 + 16 + 12 + 22 + 5 * 32 + 34 + 6;   // + the Keys panel
    if (god_mode)
    {
        _content += 60;
        if (!god_on()) { _content += 24; }
    }
    var _sx1 = _x1 + 2;
    var _sy1 = _y1 + 46;
    var _sx2 = _x1 + _lw - 2;
    var _sy2 = _y2 - 8;
    var _soff = ui_scroll_begin("build_left", _sx1, _sy1, _sx2, _sy2, _content);
    _y = _sy1 + 12 - _soff;

    ui_heading(_fx, _y, "Checklist");
    _y += 22;
    for (var k = 0; k < array_length(_items); k++)
    {
        draw_check(_fx + 10, _y + 11, _kinds[k]);
        if (_ih[k] > 28)
        {
            ui_text_wrap(_fx + 30, _y + 2, _items[k], global.TH.text, _fw - 34, global.f_body, 1);
        }
        else
        {
            ui_text(_fx + 30, _y + 11, ui_text_fit(_items[k], global.f_body, _fw - 34), global.TH.text, fa_left, fa_middle, global.f_body, 1);
        }
        _y += _ih[k];
    }
    _y += 10;

    if (ui_button("build_adf", _fx, _y, _fw, 46, "Build .ADF disk   (Ctrl+B)", "Build|Turns your project into a bootable Amiga floppy disk image (.ADF). It runs in FS-UAE, WinUAE, on a Gotek or written to a real disk.", BTN_ACCENT))
    {
        build_ws_build(false);
    }
    _y += 54;
    var _rst = BTN_ON;
    if (os_type != os_windows && os_type != os_macosx) { _rst = BTN_GHOST; }
    if (ui_button("build_run", _fx, _y, _fw, 46, "Build and play in FS-UAE   (F5)", "Build and play|Builds the disk and boots it in FS-UAE as a stock " + _m.name + ". Pick keyboard or gamepad under Joystick below. F5 or the Build & play button at the top does this from any page.", _rst))
    {
        build_ws_build(true);
    }
    _y += 62;

    if (build_path_row("build_outpath", _fx, _y, _fw, "Disk file", out_path, "(you will be asked the first time you build)", "Change", "Disk file|Choose where the .ADF file is saved."))
    {
        build_choose_output();
    }
    _y += 60;
    var _two = ui_toggle("build_disk2", _fx, _y, "Level music and maps on a second disk", proj.disk2_music, "Second disk|Puts the songs your levels start with, and the levels' own tile maps (Tiles page), on disk 2 (" + "<name>_disk2.adf, next to the game disk), leaving the game disk more room - only one level's map is in chip RAM at a time. The game asks for disk 2 the first time a level needs it - or reads it from a second drive (DF1) - while the level card is up. ADAM does this by itself when a game does not fit on one disk or in chip RAM. Songs a 'play music' rule plays, and level 1's map, stay on the game disk.");
    if (_two != proj.disk2_music)
    {
        proj.disk2_music = _two;
        proj_dirty = true;
        mem_mark_stale();
    }
    _y += 32;
    var _s25 = ui_toggle("build_steady25", _fx, _y, "A steady 25 frames a second", proj.steady25, "A steady 25 frames a second|For a busy game that cannot keep up 50 frames a second (many BOBs on an Amiga 500 / 600): every frame then takes two screen frames, so the game moves at one even pace instead of speeding up whenever the screen empties. Everything moves half as far in a second, so set speeds and timers for it. Leave it off for games that keep up.");
    if (_s25 != proj.steady25)
    {
        proj.steady25 = _s25;
        proj_dirty = true;
    }
    _y += 32;
    var _pz = ui_toggle("build_pause", _fx, _y, "P pauses the game", proj.pause_on, "P pauses the game|The player can press P on the Amiga's keyboard: the game, its music and its sounds stop, and PAUSED shows at the top or bottom, where the score is. P again carries on. On for new games. It does not work when P is one of the keys below.");
    if (_pz != proj.pause_on)
    {
        proj.pause_on = _pz;
        proj_dirty = true;
    }
    _y += 36;
    _y += keys_panel(_fx, _y, _fw) + 6;
    // God mode: Build and play (F5) makes a test copy (build_tflags); Build always the real game
    var _gm = ui_toggle("build_god", _fx, _y, "God mode while testing", god_mode, "God mode|For testing: Build and play (and F5) make a copy of the game with the choices ticked below, in the temp folder. Build .ADF always makes the real game, and games played from Home are never in God mode.");
    if (_gm != god_mode)
    {
        god_mode = _gm;
        settings_save();
    }
    _y += 34;
    if (god_mode)
    {
        var _gx = _fx + 24;
        var _gl = ui_toggle("build_god_lives", _gx, _y, "Lives never run out", god_lives, "Lives never run out|'Lose a life' rules still do everything else (send the player home, take items away), but the lives never go down - no game over from losing lives.");
        if (_gl != god_lives)
        {
            god_lives = _gl;
            settings_save();
        }
        _y += 30;
        var _gs = ui_toggle("build_god_skip", _gx, _y, "Skip a level with F8", god_skip, "Skip a level with F8|Pressing F8 in FS-UAE ends the level as if its goal were met, so the next level starts (after the last one, or in a game with no levels, the game is won).");
        if (_gs != god_skip)
        {
            god_skip = _gs;
            settings_save();
        }
        _y += 30;
        if (!god_on()) { ui_text(_gx, _y + 2, "Nothing ticked: Build and play makes the real game.", global.TH.text_faint, fa_left, fa_top, global.f_small, 1); _y += 24; }
    }
    _y += 6;
    // Emulator for Build and play: FS-UAE, AMULET, or vAmiga on a Mac
    ui_heading(_fx, _y, "Emulator");
    var _emu_w = min(240, _fw - 90);
    ui_text(_fx, _y + 40, "Play in", global.TH.text, fa_left, fa_middle, global.f_body, 1);
    var _ec = ui_dropdown("build_emu", _fx + _fw - _emu_w - 96, _y + 24, _emu_w, 32, global.EMU_NAMES, emu_choice, "Emulator|Where Build and play runs your game. FS-UAE: the free emulator ADAM has always used. AMULET: Polytricity's Amiga emulator - it stays open and boots each new build at once. vAmiga (Mac): uses the Amiga and Kickstart set up in vAmiga itself.");
    if (_ec != emu_choice)
    {
        emu_choice = _ec;
        settings_save();
    }
    if (ui_button("build_amulet", _fx + _fw - 88, _y + 24, 88, 32, "Find", "Find AMULET|Point ADAM at AMULET.exe (AMULET.app on a Mac) if it is not found by itself. Right-click clears it.", BTN_NORMAL))
    {
        var _af = "AMULET|AMULET.exe";
        if (os_type == os_macosx) { _af = "AMULET|*.app"; }
        var _a = get_open_filename(_af, "");
        if (_a != "")
        {
            amulet_path = _a;
            emu_choice = 1;
            settings_save();
        }
    }
    if (ui_hot == "build_amulet" && ui_rpressed)
    {
        amulet_path = "";
        settings_save();
    }
    _y += 40;
    // FS-UAE: the user's own copy, ADAM's test copy, or an install found on disk
    var _btn_w = 88;
    var _row_w = _fw - _btn_w - 8;
    // the button left of Find: "Get FS-UAE" (opens fs-uae.net in Windows release builds, downloads it on a Mac),
    // "Get test copy" in dev builds, "Re-download" once there is one - sized for
    // the longest label, so none is cut short
    draw_set_font(global.f_bold);
    var _get_w = max(108, ceil(max(ui_sw("Get FS-UAE"), ui_sw("Get test copy"), ui_sw("Re-download"))) + 28);
    _row_w -= _get_w + 8;
    ui_inset(_fx, _y + 18, _fx + _row_w, _y + 50, 8);
    if (fsuae_dl_id >= 0)
    {
        var _t = 0;
        if (fsuae_dl_total > 0) { _t = clamp(fsuae_dl_got / fsuae_dl_total, 0, 1); }
        ui_rrect(_fx + 4, _y + 22, _fx + 4 + (_row_w - 8) * _t, _y + 46, 6, global.TH.accent2, merge_colour(global.TH.accent2, c_black, 0.3), 1);
        ui_text(_fx + 10, _y + 34, ui_text_fit("Downloading FS-UAE...  " + string(round(_t * 100)) + "%", global.f_small, _row_w - 20), global.TH.text, fa_left, fa_middle, global.f_small, 1);
    }
    else
    {
        var _src = fsuae_source_label();
        var _scol = global.TH.text_dim;
        if (_src == "")
        {
            // short: the box is only about 200 px wide at 1280 (the buttons say the rest)
            _src = "(not found - Get it, or Find it)";
            if (ADAM_DEV_TOOLS) { _src = "(not found - Get test copy)"; }
            if (os_type == os_macosx) { _src = "(not yet - Build & play gets it)"; }
            _scol = global.TH.warn;
        }
        ui_text(_fx + 10, _y + 34, ui_text_fit(_src, global.f_small, _row_w - 20), _scol, fa_left, fa_middle, global.f_small, 1);
    }
    if (ui_button("build_fsuae", _fx + _fw - _btn_w, _y + 18, _btn_w, 32, "Find", "Find FS-UAE|Point ADAM at your own fs-uae.exe (free from fs-uae.net). Your choice always wins over the FS-UAE that comes with ADAM. Right-click clears it.", BTN_NORMAL))
    {
        var _filter = "FS-UAE|fs-uae.exe;fs-uae";
        if (os_type == os_macosx) { _filter = "FS-UAE|*.app;fs-uae"; }
        var _v = get_open_filename(_filter, "");
        if (_v != "")
        {
            fsuae_path = _v;
            settings_save();
        }
    }
    if (ui_hot == "build_fsuae" && ui_rpressed)
    {
        fsuae_path = "";
        settings_save();
        if (fsuae_bundled_exe() != "") { toast("Using the FS-UAE that comes with ADAM", 0); }
        else { toast("Using ADAM's test copy or an installed FS-UAE", 0); }
    }
    var _lt = ui_toggle("build_light", _fx, _y + 56, "Light emulator mode", fsuae_light, "Light emulator mode|Runs FS-UAE without syncing to your monitor and without smoothing. Much lighter on your PC; turn it off for the smoothest scrolling.");
    if (_lt != fsuae_light)
    {
        fsuae_light = _lt;
        settings_save();
    }
    ui_text(_fx, _y + 106, "Joystick", global.TH.text, fa_left, fa_middle, global.f_body, 1);
    var _pad_w = min(240, _fw - 90);
    var _pd = ui_dropdown("build_pad", _fx + _fw - _pad_w, _y + 90, _pad_w, 32, global.FSUAE_PAD_NAMES, fsuae_pad, "Joystick|What plays the Amiga joystick in FS-UAE. Keyboard: the keys you chose under Keys (cursor keys, WASD, space and shift unless you change them). Gamepad: your USB or Bluetooth controller (FS-UAE picks the first one it finds); the keys work as well.");
    if (_pd != fsuae_pad)
    {
        fsuae_pad = _pd;
        settings_save();
    }
    if (os_type == os_macosx)
    {
        // a Mac downloads ADAM's own FS-UAE (any build)
        var _mst = BTN_GHOST;
        if (fsuae_exe() == "") { _mst = BTN_ACCENT; }
        var _mlab = "Get FS-UAE";
        if (fsuae_bundled_exe() != "") { _mlab = "Re-download"; }
        if (ui_button("build_fsuae_mac", _fx + _fw - _btn_w - 8 - _get_w, _y + 18, _get_w, 32, _mlab, "Get FS-UAE|Downloads " + FSUAE_BUNDLED_VERSION + ", the free Amiga emulator that plays your games, from its official release (the right one for your Mac, about 6 MB) into ADAM's own folder. Build & play does this by itself the first time. An FS-UAE you picked with Find is used instead.", _mst))
        {
            fsuae_download("");
        }
    }
    else if (!ADAM_DEV_TOOLS)
    {
        var _gst = BTN_GHOST;
        if (fsuae_exe() == "") { _gst = BTN_ACCENT; }
        if (ui_button("build_fsuae_web", _fx + _fw - _btn_w - 8 - _get_w, _y + 18, _get_w, 32, "Get FS-UAE", "Get FS-UAE|Opens fs-uae.net, where you can download FS-UAE - the free Amiga emulator that plays your games on your computer. Install it and ADAM finds it by itself; if you put it somewhere unusual, use Find.", _gst))
        {
            url_open(FSUAE_HOME_URL);
        }
    }
    if (ADAM_DEV_TOOLS && os_type != os_macosx)
    {
        var _glab = "Get test copy";
        if (file_exists(fsuae_test_exe())) { _glab = "Re-download"; }
        if (ui_button("build_fsuae_get", _fx + _fw - _btn_w - 8 - _get_w, _y + 18, _get_w, 32, _glab, "FS-UAE test copy|Developer convenience: downloads the official FS-UAE 3.1.66 for Windows into ADAM's save folder, so Build and play works straight away. 'Build and play' fetches it by itself when no FS-UAE is found.", BTN_GHOST))
        {
            fsuae_download("");
        }
    }
    _y += 132;
    if (build_path_row("build_kick", _fx, _y, _fw, "Kickstart ROM for the " + _m.short_name + " (optional)", kick_path_cur(), "(none - FS-UAE uses its free AROS ROM)", "Find", "Kickstart ROM|Optional, and only for testing on your PC - players don't need one. ADAM games boot on FS-UAE's built-in AROS ROM, but your own Kickstart is the most authentic test. Each Amiga remembers its own ROM (e.g. 1.3 for the A500, 3.1 for the A1200). Right-click clears it."))
    {
        var _k = get_open_filename("Kickstart ROM|*.rom;*.bin;*.a500;*.a600;*.a1200|All files|*.*", "");
        if (_k != "")
        {
            kick_path_set(_k);
        }
    }
    if (ui_hot == "build_kick" && ui_rpressed)
    {
        kick_path_set("");
    }
    _y += 68;

    // chip memory bar
    ui_heading(_fx, _y, "Chip RAM used (after last build)");
    _y += 20;
    ui_inset(_fx, _y, _fx + _fw, _y + 26, 8);
    if (build_ok)
    {
        var _range = max(1, build_chip_free);
        var _iw = _fw - 4;
        var _ew = build_engine_size / _range * _iw;
        var _pw = build_plane_size / _range * _iw;
        var _sw = build_sound_size / _range * _iw;
        var _rest = max(0, build_size - build_engine_size - build_plane_size - build_sound_size);
        var _ow = _rest / _range * _iw;
        var _bx = _fx + 2;
        ui_rrect(_bx, _y + 2, _bx + _ew, _y + 24, 4, global.TH.accent, global.TH.accent_dark, 1);
        _bx += _ew;
        ui_rrect(_bx, _y + 2, _bx + _pw, _y + 24, 4, global.TH.accent2, merge_colour(global.TH.accent2, c_black, 0.3), 1);
        _bx += _pw;
        ui_rrect(_bx, _y + 2, _bx + _sw, _y + 24, 4, global.TH.warn, merge_colour(global.TH.warn, c_black, 0.3), 1);
        _bx += _sw;
        ui_rrect(_bx, _y + 2, _bx + _ow, _y + 24, 4, make_colour_rgb(95, 211, 140), make_colour_rgb(60, 150, 100), 1);
        var _mem_help = "Chip RAM|Blue: the ADAM engine (about " + string(ceil(build_engine_size / 1024)) + " KB, including the ProTracker music player). Orange: the backdrop (the original, a copy with the hills, and the screen). Yellow: sound samples and music. Green: sprites, rules and the rest. The full bar is the chip RAM left free on a stock " + _m.name + ".";
        if (!_m.aga)
        {
            // red tick: the most that fits an A500 with only 512KB of chip RAM
            var _kx = _fx + 2 + min(1, (A500_512K_CHIP_KB - OS_RESERVE_KB) * 1024 / _range) * _iw;
            draw_line_width_colour(_kx, _y - 2, _kx, _y + 28, 2, global.TH.danger, global.TH.danger);
            _mem_help += " The red tick is about " + string(A500_512K_CHIP_KB - OS_RESERVE_KB) + " KB: games past it will not run on an A500 with only 512KB of chip RAM (it shows a red screen).";
        }
        ui_register("build_mem", _fx, _y, _fx + _fw, _y + 26, _mem_help);
        _y += 34;
        ui_text(_fx, _y, ui_text_fit("Engine   Backdrop   Sound & music   Other    " + string(ceil(build_size / 1024)) + " KB of about " + string(build_chip_free div 1024) + " KB", global.f_small, _fw), global.TH.text_faint, fa_left, fa_top, global.f_small, 1);
    }
    else
    {
        ui_text(_fx + 12, _y + 13, "Build to see the memory map", global.TH.text_faint, fa_left, fa_middle, global.f_small, 1);
    }
    ui_scroll_end("build_left", _sx1, _sy1, _sx2, _sy2, _content);

    // ---------------- log / listing ----------------
    var _rx = _x1 + _lw + 12;
    ui_panel(_rx, _y1, _x2, _y2, "Build log");
    var _sa = ui_toggle("build_showasm", _x2 - 300, _y1 + 12, "Show the 68000 engine", build_show_asm, "68000 engine|For the curious: shows the assembly language source of the engine your game runs on. ADAM never writes code - it adds your game as data after the engine.");
    if (_sa != build_show_asm)
    {
        build_show_asm = _sa;
        if (_sa && array_length(build_listing) == 0) { build_make_listing(); }
    }
    var _lx1 = _rx + 14;
    var _ly1 = _y1 + 52;
    var _lx2 = _x2 - 14;
    var _ly2 = _y2 - 12;
    ui_inset(_lx1, _ly1, _lx2, _ly2, 10);
    if (build_show_asm)
    {
        var _n = array_length(build_listing);
        var _content = _n * 18 + 20;
        var _off = ui_scroll_begin("build_asm", _lx1, _ly1, _lx2, _ly2, _content);
        var _first = max(0, floor((_off - 10) / 18));
        var _last = min(_n, _first + ceil((_ly2 - _ly1) / 18) + 2);
        for (var l = _first; l < _last; l++)
        {
            var _line = build_listing[l];
            var _col = global.TH.text_dim;
            var _c1 = string_char_at(_line, 1);
            if (_c1 != " " && _c1 != "") { _col = global.TH.accent; }
            if (_c1 == ";") { _col = global.TH.text_faint; }
            ui_text(_lx1 + 56, _ly1 + 10 + l * 18 - _off, string_replace_all(_line, "\t", "    "), _col, fa_left, fa_top, global.f_small, 1);
            ui_text(_lx1 + 46, _ly1 + 10 + l * 18 - _off, string(l + 1), global.TH.text_faint, fa_right, fa_top, global.f_small, 0.6);
        }
        ui_scroll_end("build_asm", _lx1, _ly1, _lx2, _ly2, _content);
    }
    else
    {
        var _ln = array_length(build_log);
        if (_ln == 0)
        {
            ui_text_wrap(_lx1 + 16, _ly1 + 16, "Nothing built yet. Press 'Build .ADF disk' and your game becomes a bootable Amiga floppy for the " + _m.name + ". Messages and tips will appear here.", global.TH.text_faint, _lx2 - _lx1 - 32, global.f_body, 1);
        }
        var _ly = _ly1 + 14;
        for (var m = max(0, _ln - 30); m < _ln; m++)
        {
            var _e = build_log[m];
            draw_check(_lx1 + 22, _ly + 10, _e.kind);
            ui_text(_lx1 + 42, _ly + 10, ui_text_fit(_e.text, global.f_body, _lx2 - _lx1 - 56), global.TH.text, fa_left, fa_middle, global.f_body, 1);
            _ly += 28;
            if (_ly > _ly2 - 20) { break; }
        }
    }
}

// ---------------------------------------------------------------- keyboard keys of the game

/// Every key a game can use: [GML key code, Amiga raw key code, name]. The Amiga keyboard
/// sends raw codes (US layout positions); the engine compares them with proj.keys.
function key_tab_make()
{
    var _t = [];
    var _num = [0x0a, 0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x07, 0x08, 0x09];   // 0 .. 9
    for (var _i = 0; _i < 10; _i++)
    {
        array_push(_t, [ord("0") + _i, _num[_i], chr(ord("0") + _i)]);
    }
    var _let = "QWERTYUIOPASDFGHJKLZXCVBNM";
    var _raw = [0x10, 0x11, 0x12, 0x13, 0x14, 0x15, 0x16, 0x17, 0x18, 0x19,
                0x20, 0x21, 0x22, 0x23, 0x24, 0x25, 0x26, 0x27, 0x28,
                0x31, 0x32, 0x33, 0x34, 0x35, 0x36, 0x37];
    for (var _j = 0; _j < 26; _j++)
    {
        array_push(_t, [ord(string_char_at(_let, _j + 1)), _raw[_j], string_char_at(_let, _j + 1)]);
    }
    array_push(_t, [vk_up, 0x4c, "Cursor up"]);
    array_push(_t, [vk_down, 0x4d, "Cursor down"]);
    array_push(_t, [vk_left, 0x4f, "Cursor left"]);
    array_push(_t, [vk_right, 0x4e, "Cursor right"]);
    array_push(_t, [vk_space, 0x40, "Space"]);
    array_push(_t, [vk_enter, 0x44, "Return"]);
    array_push(_t, [vk_tab, 0x42, "Tab"]);
    array_push(_t, [vk_lshift, 0x60, "Left shift"]);
    array_push(_t, [vk_rshift, 0x61, "Right shift"]);
    array_push(_t, [vk_lcontrol, 0x63, "Ctrl"]);
    array_push(_t, [vk_rcontrol, 0x63, "Ctrl"]);
    array_push(_t, [vk_lalt, 0x64, "Left Alt"]);
    array_push(_t, [vk_ralt, 0x65, "Right Alt"]);
    array_push(_t, [189, 0x0b, "-"]);
    array_push(_t, [187, 0x0c, "="]);
    array_push(_t, [219, 0x1a, "["]);
    array_push(_t, [221, 0x1b, "]"]);
    array_push(_t, [186, 0x29, ";"]);
    array_push(_t, [222, 0x2a, "'"]);
    array_push(_t, [188, 0x38, ","]);
    array_push(_t, [190, 0x39, "."]);
    array_push(_t, [191, 0x3a, "/"]);
    array_push(_t, [220, 0x0d, "\\"]);
    for (var _f = 0; _f < 10; _f++)
    {
        array_push(_t, [vk_f1 + _f, 0x50 + _f, "F" + string(_f + 1)]);
    }
    var _pad = [0x0f, 0x1d, 0x1e, 0x1f, 0x2d, 0x2e, 0x2f, 0x3d, 0x3e, 0x3f];
    for (var _p = 0; _p < 10; _p++)
    {
        array_push(_t, [vk_numpad0 + _p, _pad[_p], "Pad " + string(_p)]);
    }
    return _t;
}

/// The name of an Amiga raw key code ("-" = none)
function key_name(_raw)
{
    if (_raw < 0 || _raw > 127) { return "-"; }
    for (var _i = 0; _i < array_length(global.KEY_TAB); _i++)
    {
        if (global.KEY_TAB[_i][1] == _raw) { return global.KEY_TAB[_i][2]; }
    }
    return "-";
}

/// Is P, the pause key (engine.s PAUSE_KEY), one of game _p's own keys?
function pause_key_taken(_p)
{
    for (var i = 0; i < array_length(_p.keys); i++)
    {
        if (_p.keys[i] == 0x19) { return true; }
    }
    return false;
}

/// The Keys panel of the Build page: up, down, left, right, fire and button 2, two keys each. Click a
/// key, press the new one (Escape cancels, Backspace / Delete or a right-click clears it).
/// Returns the height used.
function keys_panel(_fx, _y, _fw)
{
    var _y0 = _y;
    ui_heading(_fx, _y, "Keys");
    _y += 22;
    if (key_cap >= 0)
    {
        if (ui_focus != "key_cap") { key_cap = -1; }       // clicked somewhere else
        else
        {
            if (keyboard_check_pressed(vk_escape)) { key_cap = -1; }
            else if (keyboard_check_pressed(vk_backspace) || keyboard_check_pressed(vk_delete))
            {
                proj.keys[key_cap] = 255;
                proj_dirty = true;
                key_cap = -1;
            }
            else
            {
                for (var _i = 0; _i < array_length(global.KEY_TAB); _i++)
                {
                    if (keyboard_check_pressed(global.KEY_TAB[_i][0]))
                    {
                        proj.keys[key_cap] = global.KEY_TAB[_i][1];
                        proj_dirty = true;
                        key_cap = -1;
                        break;
                    }
                }
            }
            if (key_cap < 0) { ui_focus = ""; }
        }
    }
    var _bw = floor((_fw - 82) / 2) - 4;
    for (var _r = 0; _r < KEYS_COUNT / 2; _r++)
    {
        ui_text(_fx, _y + 15, global.KEY_ROWS[_r], global.TH.text, fa_left, fa_middle, global.f_body, 1);
        for (var _k = 0; _k < 2; _k++)
        {
            var _slot = _r * 2 + _k;
            var _lab = key_name(proj.keys[_slot]);
            var _st = BTN_NORMAL;
            if (key_cap == _slot) { _lab = "press a key..."; _st = BTN_ACCENT; }
            var _bid = "build_key" + string(_slot);
            if (ui_button(_bid, _fx + 82 + _k * (_bw + 8), _y, _bw, 30, _lab, "Key|Click, then press the key you want for " + global.KEY_ROWS[_r] + ". Escape cancels, Backspace, Delete or a right-click leaves it empty. The game reads the Amiga keyboard itself, so this works the same on a real Amiga, in FS-UAE and in AMULET. In a game with a space bar menu (tools or items) Space opens the menu, so use another key for fire. Button 2 is the joystick's second button (blue on a CD32 pad), for games that use it: a 'Second button is pressed' rule, or 'Jumps with' on the Actors page.", _st))
            {
                key_cap = _slot;
                ui_focus = "key_cap";
            }
            if (ui_hot == _bid && ui_rpressed)
            {
                proj.keys[_slot] = 255;
                proj_dirty = true;
            }
        }
        _y += 32;
    }
    if (ui_button("build_keys_reset", _fx, _y, 150, 28, "Default keys", "Default keys|Cursor keys or W A S D to move, Space or left shift to fire, X or Return for button 2.", BTN_NORMAL))
    {
        proj.keys = keys_default();
        proj_dirty = true;
        key_cap = -1;
    }
    _y += 34;
    return _y - _y0;
}
