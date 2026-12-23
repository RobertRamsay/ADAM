/// Window sizing, autosave, shortcuts, emulator launch
/// Runs every frame before Draw GUI (Draw_64), in this order: full screen /
/// window placement on frame 2, dev page shots, remember the window, slow
/// down to 10 fps while another window (FS-UAE) has the focus, interface
/// scale (global.ui_scale, gui_w / gui_h, global.ui_sx / ui_sy), autosave
/// every 30 s, delayed FS-UAE launch, memory bar re-measure, Music preview
/// streaming, keyboard shortcuts (shortcuts_step), window caption.
/// Mouse clicks on controls are not handled here: the widgets read them
/// while they draw in Draw_64.

if (prof_on) { prof_step_t0 = get_timer(); }

// full-screen window on launch (done a frame late so the runner has a window)
startup_frames += 1;
if (startup_frames == 2)
{
    if (start_fullscreen) { window_set_fullscreen(true); }
    else
    {
        // put the window back where it was last time (kept on screen)
        if (wsave_w >= 640 && wsave_h >= 400)
        {
            var _dw = display_get_width();
            var _dh = display_get_height();
            var _rw = min(wsave_w, _dw);
            var _rh = min(wsave_h, _dh);
            var _rx = clamp(wsave_x, 0, max(0, _dw - _rw));
            var _ry = clamp(wsave_y, 0, max(0, _dh - _rh));
            window_set_rectangle(_rx, _ry, _rw, _rh);
        }
    }
}

// dev: page screenshots (-adam_shots) - keeps its own window size, saves nothing
dev_shots_step();

// remember the window: full screen or not, and its size and place when windowed
if (startup_frames > 10 && !shot_on)
{
    wsave_timer += 1;
    if (wsave_timer >= 30)
    {
        wsave_timer = 0;
        var _changed = false;
        var _fsnow = window_get_fullscreen();
        if (_fsnow != start_fullscreen)
        {
            start_fullscreen = _fsnow;
            _changed = true;
        }
        if (!_fsnow && window_get_width() > 0)
        {
            var _wx = window_get_x();
            var _wy = window_get_y();
            var _ww2 = window_get_width();
            var _wh2 = window_get_height();
            if (_wx != wsave_x || _wy != wsave_y || _ww2 != wsave_w || _wh2 != wsave_h)
            {
                wsave_x = _wx;
                wsave_y = _wy;
                wsave_w = _ww2;
                wsave_h = _wh2;
                _changed = true;
            }
        }
        if (_changed) { settings_save(); }
    }
}
if (keyboard_check_pressed(vk_f11))
{
    window_set_fullscreen(!window_get_fullscreen());
}
if (keyboard_check_pressed(vk_f12) && keyboard_check(vk_shift))
{
    pro_preview_toggle();
}
if (keyboard_check_pressed(vk_f9) && keyboard_check(vk_shift))
{
    update_preview_toggle();
}

// step right back while another window (FS-UAE) has the focus, so the
// emulator gets the CPU and GPU instead of ADAM redrawing at full speed
var _focus = window_has_focus();
if (prof_on) { _focus = true; }     // dev profiling runs at full speed in the background
if (_focus != app_focused)
{
    app_focused = _focus;
    // back from another program while full screen: some graphics cards lose
    // the screen meanwhile and show black, so set it up afresh (the backdrop,
    // sprite and hill images are rebuilt by themselves when they are missing)
    if (_focus && window_get_fullscreen()) { display_reset(app_aa, true); }
}
// and while nobody touches the mouse or keys (and nothing plays) ease off to
// IDLE_FPS: the screen looks the same, the fans stay quiet. Animations run by
// the clock, so they keep their pace (a little less smooth). The first move
// of the mouse or a key brings back 60 at once.
var _wmx = window_mouse_get_x();
var _wmy = window_mouse_get_y();
var _busy = (_wmx != idle_mx || _wmy != idle_my);
idle_mx = _wmx;
idle_my = _wmy;
if (mouse_check_button(mb_any) || mouse_wheel_up() || mouse_wheel_down() || keyboard_check(vk_anykey)) { _busy = true; }
if (mus_playing || ls_playing || machine_pick_active || prof_on) { _busy = true; }
if (preview_inst != -1 && audio_is_playing(preview_inst)) { _busy = true; }
if (_busy) { idle_time = 0; }
else { idle_time += delta_time / 1000000; }
var _fps = 60;
if (!_focus) { _fps = 10; }
else if (idle_time > IDLE_AFTER) { _fps = IDLE_FPS; }
if (var_test_on) { _fps = 60; }     // dev: -adam_vartest
if (_fps != app_fps)
{
    app_fps = _fps;
    game_set_speed(_fps, gamespeed_fps);
}

// interface scale for HD / QHD / 4K
var _ww = window_get_width();
var _wh = window_get_height();
if (_ww > 0 && _wh > 0)
{
    var _s = ui_scale_for(_ww, _wh);
    if (ui_scale_pref > 0) { _s = ui_scale_fixed(ui_scale_pref, _ww, _wh); }
    var _scale_changed = (_s != global.ui_scale);
    if (_scale_changed)
    {
        global.ui_scale = _s;
        fonts_load(_s);
    }
    if (_scale_changed || _ww != win_w || _wh != win_h)
    {
        win_w = _ww;
        win_h = _wh;
        gui_w = round(_ww / _s);
        gui_h = round(_wh / _s);
        display_set_gui_size(gui_w, gui_h);
        global.ui_sx = _ww / gui_w;
        global.ui_sy = _wh / gui_h;
    }
}

// autosave every 30 s while there are unsaved changes (Other_3 saves at game end too)
autosave_timer += delta_time / 1000000;
if (autosave_timer > 30)
{
    autosave_timer = 0;
    if (proj_dirty)
    {
        file_write_text(autosave_path(), project_to_json(proj));
    }
}

// FS-UAE starts a moment after the old copy was closed
if (launch_timer > 0)
{
    launch_timer -= 1;
    if (launch_timer == 0 && launch_pending != "")
    {
        launch_fsuae_now(launch_pending);
        launch_pending = "";
    }
}

// memory bar: measure again a moment after a change, never in the middle of a stroke
if (mem_proj_ref != proj || mem_machine != proj.machine)
{
    if (!mem_stale) { mem_mark_stale(); }
}
if (mem_stale && !mouse_check_button(mb_left) && !mouse_check_button(mb_right) && current_time - mem_stale_time > 400)
{
    mem_measure();
}

// Music page preview: keep Paula's four channels streaming
music_preview_step();

shortcuts_step();

// window caption: edition, version, project name, machine, * = unsaved
var _edition = "Lite";
if (pro_edition()) { _edition = "Pro"; }
var _cap = "ADAM " + _edition + " " + ADAM_VERSION + " - " + proj.name + "  (" + machine_cur().name + ")";
if (proj_dirty) { _cap += " *"; }
if (update_latest != "") { _cap += "  [Update " + update_latest + " available]"; }
if (_cap != caption_last)
{
    caption_last = _cap;
    window_set_caption(_cap);
}

if (prof_on) { prof_step_us += get_timer() - prof_step_t0; }
