/// ADAM - levels: hills made from a seed (then hand-shaped), goal counter, title

#macro LEVEL_MAX 10

/// Rolling hills from a seed. Same maths as ADAM's example generator, so a
/// seed always gives the same hills. Returns 320 ground heights.
function terrain_generate(_seed, _hilly, _base)
{
    var _st = _seed & 0x7fffffff;
    var _lo = [45, 20, 9];
    var _hi = [70, 30, 14];
    var _amp = [14, 7, 3];
    var _f = [0, 0, 0];
    var _ph = [0, 0, 0];
    var _a = [0, 0, 0];
    for (var k = 0; k < 3; k++)
    {
        _st = (_st * 1103515245 + 12345) mod 2147483648;
        var _r1 = _st / 2147483648;
        _st = (_st * 1103515245 + 12345) mod 2147483648;
        var _r2 = _st / 2147483648;
        _f[k] = 1 / (_lo[k] + _r1 * (_hi[k] - _lo[k]));
        _ph[k] = _r2 * 6.283185307179586;
        _a[k] = _amp[k] * _hilly / 100;
    }
    var _out = array_create(BD_W, 200);
    for (var x0 = 0; x0 < BD_W; x0++)
    {
        var _y = _base;
        for (var t = 0; t < 3; t++) { _y += sin(x0 * _f[t] + _ph[t]) * _a[t]; }
        _out[x0] = clamp(floor(_y + 0.5), 100, 240);
    }
    return _out;
}

/// A new level struct: hills from _seed with hilly 60 (%) and base 200 (ground
/// line, pixels from the top), heights = terrain_generate's 320 heights.
/// Written per level into the game block (G_*) by adam_data_block_raw.
function level_new(_seed)
{
    return { seed : _seed, hilly : 60, base : 200, heights : terrain_generate(_seed, 60, 200) };
}

/// Dropdown labels "Level 1".."Level N" for proj.levels, or "(no levels)"
function level_names()
{
    var _n = [];
    for (var i = 0; i < array_length(proj.levels); i++) { array_push(_n, "Level " + string(i + 1)); }
    if (array_length(_n) == 0) { array_push(_n, "(no levels)"); }
    return _n;
}

/// Heights of the level shown in the editors, or undefined
function level_heights_shown()
{
    if (!proj.levels_on || !proj.hills_on || proj.tiles_on || array_length(proj.levels) == 0) { return undefined; }
    return proj.levels[clamp(lvl_sel, 0, array_length(proj.levels) - 1)].heights;
}

/// The colour the engine paints at (x, y) below a ground top _h
function terrain_colour(_x, _y, _h)
{
    var _d = _y - _h;
    if (_d < 2) { return proj.terrain_cols[0]; }
    if (_d < 10) { return proj.terrain_cols[1]; }
    var _t = (_x * 97 + _y * 57) & 0xffff;
    if ((((_t * _t) >> 7) & 31) == 0) { return proj.terrain_cols[3]; }
    return proj.terrain_cols[2];
}

/// Index surface of the selected level's hills (clear above the ground)
function terrain_surface()
{
    var _h = level_heights_shown();
    if (is_undefined(_h)) { return -1; }
    var _key = string(lvl_sel) + "|" + string(proj.terrain_cols) + "|" + string(terr_version);
    if (!surface_exists(terr_surf))
    {
        terr_surf = surface_create(BD_W, BD_H);
        terr_key = "";
    }
    if (_key != terr_key)
    {
        var _buf = buffer_create(BD_W * BD_H * 4, buffer_fixed, 1);
        for (var py = 0; py < BD_H; py++)
        {
            for (var px = 0; px < BD_W; px++)
            {
                if (py >= _h[px] && _h[px] < 256) { buffer_write(_buf, buffer_u32, 0xff000000 | terrain_colour(px, py, _h[px])); }
                else { buffer_write(_buf, buffer_u32, 0); }
            }
        }
        buffer_set_surface(_buf, terr_surf, 0);
        buffer_delete(_buf);
        terr_key = _key;
    }
    return terr_surf;
}

/// Draws the hills over the backdrop through the palette shader
function terrain_draw(_x, _y, _scale)
{
    var _s = terrain_surface();
    if (_s == -1) { return; }
    backdrop_shader_begin();
    draw_surface_ext(_s, _x, _y, _scale, _scale, 0, c_white, 1);
    backdrop_shader_end();
}

/// Marks the hills as changed so the preview is rebuilt
function terrain_changed()
{
    terr_version += 1;
    ground_cache_time = -10000;
    proj_dirty = true;
}

/// Draws the Levels page in the rect (_x1, _y1)-(_x2, _y2): level list (add,
/// remove, Levels on / off), the canvas (hills to shape by hand, or the level's
/// tile map in a tile world) and levels_side_panel on the right.
function ws_levels_draw(_x1, _y1, _x2, _y2)
{
    var _lw = 210;
    var _rw = 340;
    var _nl = array_length(proj.levels);

    // ---------------- level list ----------------
    ui_panel(_x1, _y1, _x1 + _lw, _y2, "Levels (" + string(_nl) + " / " + string(LEVEL_MAX) + ")");
    // a tile world has no hills: its levels play on maps (Tiles page 'Map for')
    var _onlbl = "Levels and hills";
    var _onhelp = "Levels|Turn on to make a game of up to 10 levels. Each level has its own hills, made from a seed and shaped by hand. Collecting the goal moves on to the next level.";
    if (proj.tiles_on)
    {
        _onlbl = "Levels";
        _onhelp = "Levels|Turn on to make a game of up to 10 levels. Each level can have a map of its own (Tiles page, 'Map for'), or play on level 1's. Collecting the goal moves on to the next level.";
    }
    var _on = ui_toggle("lvl_on", _x1 + 16, _y1 + 54, _onlbl, proj.levels_on, _onhelp);
    if (_on != proj.levels_on)
    {
        undo_mark("lvlon" + string(current_time));
        proj.levels_on = _on;
        if (_on && array_length(proj.levels) == 0) { array_push(proj.levels, level_new(1000)); }
        terrain_changed();
    }
    var _ly = _y1 + 92;
    for (var i = 0; i < _nl; i++)
    {
        var _ry = _ly + i * 40;
        var _id = "lvl_slot_" + string(i);
        var _slhelp = "|Click to edit this level's hills.";
        if (proj.tiles_on) { _slhelp = "|Click to edit this level's settings. Its map is on the Tiles page ('Map for')."; }
        var _hot = ui_register(_id, _x1 + 10, _ry, _x1 + _lw - 10, _ry + 34, "Level " + string(i + 1) + _slhelp);
        var _tgt = 0;
        if (_hot) { _tgt = 1; }
        var _a = ui_anim_to(_id, _tgt);
        if (lvl_sel == i) { ui_rrect(_x1 + 10, _ry, _x1 + _lw - 10, _ry + 34, 9, global.TH.accent, global.TH.accent_dark, 0.9); }
        else { ui_rrect(_x1 + 10, _ry, _x1 + _lw - 10, _ry + 34, 9, global.TH.btn_hot_top, global.TH.btn_hot_bot, 0.25 + _a * 0.75); }
        // little hill thumbnail (a tile world: a map's worth of tiles - own map or level 1's)
        var _hh = proj.levels[i].heights;
        var _tw2 = 40;
        if (proj.tiles_on)
        {
            var _mc = global.TH.text_faint;
            if (i == 0 || level_map_own(i)) { _mc = global.TH.accent2; }
            ui_rrect(_x1 + 18, _ry + 7, _x1 + 18 + _tw2, _ry + 27, 4, _mc, merge_colour(_mc, c_black, 0.35), 0.8);
            var _mt = "MAP";
            if (i > 0 && !level_map_own(i)) { _mt = "= 1"; }
            ui_text(_x1 + 18 + _tw2 / 2, _ry + 17, _mt, c_white, fa_center, fa_middle, global.f_small, 1);
        }
        else
        {
            draw_set_colour(pal_col(proj.terrain_cols[1]));
            for (var t = 0; t < _tw2; t++)
            {
                var _hy = (_hh[t * 8] - 100) / 140 * 22;
                draw_line(_x1 + 18 + t, _ry + 6 + _hy, _x1 + 18 + t, _ry + 29);
            }
        }
        ui_text(_x1 + 68, _ry + 11, "Level " + string(i + 1), global.TH.text, fa_left, fa_middle, global.f_bold, 1);
        var _en = 0;
        for (var a = 0; a < array_length(proj.actors); a++)
        {
            if (actor_on_level(proj.actors[a], i + 1)) { _en += 1; }
        }
        var _acol = global.TH.text_dim;
        if (lvl_sel == i) { _acol = global.TH.text; }
        var _atxt = string(_en) + " actors";
        if (_en == 1) { _atxt = "1 actor"; }
        ui_text(_x1 + 68, _ry + 25, _atxt, _acol, fa_left, fa_middle, global.f_small, 1);
        // Test: play from this level straight away (a test copy, God mode as on the Build page)
        if (proj.levels_on && ui_button("lvl_test_" + string(i), _x1 + _lw - 70, _ry + 5, 56, 24, "Test", "Test this level|Plays the game from this level straight away in FS-UAE, with no title screen. It builds a test copy in the temp folder - your own disk is not changed - and the God mode choices on the Build page apply when God mode is on. The score and lives start as at the beginning of the game.", BTN_GHOST))
        {
            build_ws_build(true, i + 1);
        }
        if (_hot && ui_pressed && ui_hot == _id)
        {
            lvl_sel = i;
            ui_take_click();
        }
    }
    lvl_sel = clamp(lvl_sel, 0, max(0, _nl - 1));
    var _by = _y2 - 88;
    var _bw = _lw - 32;
    var _ast = BTN_ACCENT;
    if (_nl >= LEVEL_MAX) { _ast = BTN_GHOST; }
    if (ui_button("lvl_add", _x1 + 16, _by, _bw, 34, "Add level", "Add level|Adds a level after the last one with new hills from the next seed.", _ast))
    {
        if (_nl < LEVEL_MAX)
        {
            undo_mark("lvladd" + string(current_time));
            var _seed = 1000 + _nl * 37;
            var _new = level_new(_seed);
            if (_nl > 0)
            {
                _new.hilly = min(150, proj.levels[_nl - 1].hilly + 8);
                _new.base = proj.levels[_nl - 1].base;
                _new.heights = terrain_generate(_new.seed, _new.hilly, _new.base);
            }
            array_push(proj.levels, _new);
            proj.levels_on = true;
            lvl_sel = _nl;
            terrain_changed();
        }
        else { toast("10 levels is the maximum", 1); }
    }
    if (ui_button("lvl_del", _x1 + 16, _by + 42, _bw, 34, "Remove level", "Remove level|Deletes the selected level. You can Undo this.", BTN_DANGER))
    {
        if (_nl > 1)
        {
            undo_mark_full("lvldel" + string(current_time));      // (actors change too)
            level_remove(lvl_sel);
            lvl_sel = max(0, lvl_sel - 1);
            terrain_changed();
        }
        else { toast("Keep at least one level - or switch levels off", 1); }
    }

    // ---------------- canvas ----------------
    var _cx1 = _x1 + _lw + 12;
    var _cx2 = _x2 - _rw - 12;
    ui_panel(_cx1, _y1, _cx2, _y2, "");
    var _scale = min((_cx2 - _cx1 - 32) / BD_W, (_y2 - _y1 - 80) / BD_H);
    if (_scale >= 2) { _scale = floor(_scale); }
    var _fw = BD_W * _scale;
    var _fh = BD_H * _scale;
    var _fx = floor((_cx1 + _cx2 - _fw) / 2);
    var _fy = floor((_y1 + _y2 - _fh) / 2) - 10;
    ui_rrect(_fx - 6, _fy - 6, _fx + _fw + 6, _fy + _fh + 6, 10, c_black, c_black, 0.35);
    backdrop_draw(_fx, _fy, _scale);
    if (!proj.levels_on || _nl == 0)
    {
        ui_text_wrap(_fx + 20, _fy + 20, "Turn on 'Levels and hills' to give your game up to 10 levels, each with its own ground to walk on.", c_white, _fw - 40, global.f_body, 1);
        levels_side_panel(_x2 - _rw, _y1, _x2, _y2);
        return;
    }
    if (proj.tiles_on)
    {
        // a tile world: the map is the ground (no hills) - say which map this level plays on
        var _own = (lvl_sel == 0 || level_map_own(lvl_sel));
        var _msg = "Level " + string(lvl_sel + 1) + " plays on level 1's map.";
        if (lvl_sel == 0) { _msg = "Level 1 plays on the main map."; }
        else if (_own) { _msg = "Level " + string(lvl_sel + 1) + " plays on a map of its own."; }
        _msg += " In a tile world the map is the ground, so levels have no hills.";
        if (lvl_sel > 0 && !_own) { _msg += " Give it its own map on the Tiles page (Map for)."; }
        var _bw4 = min(_fw - 60, 420);
        var _bx4 = _fx + (_fw - _bw4) / 2;
        var _by4 = _fy + _fh / 2 - 70;
        ui_rrect(_bx4, _by4, _bx4 + _bw4, _by4 + 140, 12, global.TH.panel_top, global.TH.panel_bot, 0.94);
        ui_text_wrap(_bx4 + 20, _by4 + 16, _msg, global.TH.text, _bw4 - 40, global.f_body, 1);
        if (ui_button("lvl_openmap", _bx4 + 20, _by4 + 92, _bw4 - 40, 34, "Open this level's map", "Open this level's map|Goes to the Tiles page with this level's map showing.", BTN_ACCENT))
        {
            tile_page = 0;
            tmap_lvl = lvl_sel;
            tile_map_dirty = true;
            ws_set(WS_TILES);
        }
        levels_side_panel(_x2 - _rw, _y1, _x2, _y2);
        return;
    }
    terrain_draw(_fx, _fy, _scale);
    var _lev = proj.levels[lvl_sel];
    // actors that are on this level
    var _alloc = actors_alloc_channels();
    for (var d = array_length(proj.actors) - 1; d >= 0; d--)
    {
        var _ac = proj.actors[d];
        if (!actor_on_level(_ac, lvl_sel + 1)) { continue; }
        for (var k = actor_place_count(_ac) - 1; k >= 0; k--)
        {
            // the actor, and its copies when they are placed on the map
            var _kxy = actor_copy_xy(_ac, k);
            var _ay = _kxy[1];
            if (_ac.role == 6 || _ac.role == 7 || _ac.role == 8)
            {
                var _bb = sprite_bottom(_ac.sprite);
                _ay = _lev.heights[clamp(_kxy[0] + 8, 0, BD_W - 1)] - _bb - 1;
            }
            draw_sprite_amiga_cols(_ac.sprite, _fx + _kxy[0] * _scale, _fy + _ay * _scale, _scale, actor_cols_from(_alloc, d), 0.9);
        }
    }
    // shape the ground by drawing the hill line
    var _hot2 = ui_register("lvl_canvas", _fx, _fy, _fx + _fw, _fy + _fh, "Shape the hills|Drag with the left button to draw where the ground is. Right-drag smooths it. Generate on the right makes fresh hills from the seed.");
    if (_hot2 && (ui_pressed || ui_rpressed))
    {
        undo_mark("lvldraw" + string(current_time));
        lvl_drawing = true;
        lvl_last_x = -1;
        ui_take_click();
    }
    if (lvl_drawing)
    {
        if (ui_held || ui_rheld)
        {
            var _mx = clamp(floor((ui_mx - _fx) / _scale), 0, BD_W - 1);
            var _my = clamp(floor((ui_my - _fy) / _scale), 100, 240);
            var _ax = _mx;
            var _bx = _mx;
            if (lvl_last_x >= 0)
            {
                _ax = min(_mx, lvl_last_x);
                _bx = max(_mx, lvl_last_x);
            }
            for (var c = max(0, _ax - 3); c <= min(BD_W - 1, _bx + 3); c++)
            {
                if (ui_held)
                {
                    var _t = 1;
                    if (c < _ax) { _t = 1 - (_ax - c) / 4; }
                    if (c > _bx) { _t = 1 - (c - _bx) / 4; }
                    _lev.heights[c] = round(lerp(_lev.heights[c], _my, _t));
                }
                else
                {
                    var _l = _lev.heights[max(0, c - 2)];
                    var _r = _lev.heights[min(BD_W - 1, c + 2)];
                    _lev.heights[c] = round((_l + _lev.heights[c] * 2 + _r) / 4);
                }
            }
            lvl_last_x = _mx;
            terrain_changed();
        }
        else { lvl_drawing = false; }
    }
    ui_text((_cx1 + _cx2) / 2, _fy + _fh + 22, "Level " + string(lvl_sel + 1) + "  -  drag to draw the ground, right-drag to smooth it", global.TH.text_faint, fa_center, fa_middle, global.f_small, 1);

    levels_side_panel(_x2 - _rw, _y1, _x2, _y2);
}

/// Highest drawn row of a sprite (a platform's top)
function sprite_top(_si)
{
    var _s = proj.sprites[clamp(_si, 0, SPR_COUNT - 1)];
    for (var q = 0; q < _s.w * _s.h; q++)
    {
        if (_s.px[q] != 0) { return q div _s.w; }
    }
    return 0;
}

/// Lowest drawn row of a sprite (feet)
function sprite_bottom(_si)
{
    var _s = proj.sprites[clamp(_si, 0, SPR_COUNT - 1)];
    for (var q = _s.w * _s.h - 1; q >= 0; q--)
    {
        if (_s.px[q] != 0) { return q div _s.w; }
    }
    return _s.h - 1;
}

/// Right-hand "Level settings" panel, from x _px to _x2: hill seed / hilliness /
/// base and hill colours (not in a tile world), the level's music and palette,
/// scrolling backdrop, goal, title and level card settings.
/// _content is worked out by hand so the panel only scrolls when it has to -
/// keep it in step when adding rows.
function levels_side_panel(_px, _y1, _x2, _y2)
{
    ui_panel(_px, _y1, _x2, _y2, "Level settings");
    var _fx = _px + 20;
    var _fw = _x2 - _px - 40;
    var _half = floor((_fw - 12) / 2);
    var _y = _y1 + 56;
    var _nl = array_length(proj.levels);
    // the real height of what is drawn below, so the panel only scrolls when it has to
    var _endnote = "After the last level the Win message (Home page) is shown - make it a big congratulations!";
    draw_set_font(global.f_small);
    var _content = 10 + 174 + 106 + 116 + 226 + 62 + ceil(ui_sh_ext(_endnote, _fw)) + 12;   // (62: the time limit)
    if (proj.levels_on && _nl > 0) { _content += 256; }
    if (proj.levels_on && _nl > 0 && array_length(proj.palettes) > 0) { _content += 62; }
    var _hills = !proj.tiles_on;            // a tile world: the map is the ground (no hill settings)
    if (!_hills)
    {
        _content -= 174 + 42;
        if (proj.levels_on && _nl > 0) { _content -= 194; }
    }
    var _off = ui_scroll_begin("lvl_side", _px + 4, _y1 + 46, _x2 - 4, _y2 - 6, _content);
    _y -= _off;
    if (proj.levels_on && _nl > 0)
    {
        var _lev = proj.levels[lvl_sel];
        if (_hills)
        {
            ui_heading(_fx, _y, "Level " + string(lvl_sel + 1) + " hills");
            _y += 20;
            ui_heading(_fx, _y, "Seed");
            var _ns = ui_stepper("lvl_seed", _fx, _y + 18, _half, _lev.seed, 1, 99999, "Seed|The number the hills grow from. The same seed always gives the same hills. Change it, then press Generate.");
            if (_ns != _lev.seed)
            {
                undo_mark("lvlseed");
                _lev.seed = _ns;
            }
            if (ui_button("lvl_gen", _fx + _half + 12, _y + 18, _half, 30, "Generate", "Generate hills|Replaces this level's ground with fresh hills from the seed, hilliness and height. You can then reshape them by drawing.", BTN_ACCENT))
            {
                undo_mark("lvlgen" + string(current_time));
                _lev.heights = terrain_generate(_lev.seed, _lev.hilly, _lev.base);
                terrain_changed();
            }
            _y += 60;
            ui_heading(_fx, _y, "Hilliness  " + string(_lev.hilly) + "%");
            set_val(_lev, "hilly", ui_slider("lvl_hilly", _fx, _y + 18, _fw, _lev.hilly, 0, 150, "Hilliness|How steep and tall the hills are when you press Generate."), "lvlhilly");
            _y += 52;
            ui_heading(_fx, _y, "Ground height  " + string(256 - _lev.base));
            set_val(_lev, "base", ui_slider("lvl_base", _fx, _y + 18, _fw, _lev.base, 150, 230, "Ground height|Where the middle of the hills sits when you press Generate. Higher numbers here mean lower ground."), "lvlbase");
            _y += 62;
        }
        // Phase 2: the song that starts with this level
        ui_heading(_fx, _y, "Level " + string(lvl_sel + 1) + " music");
        var _mopts = music_song_options();
        var _mcur = clamp(proj.level_song[lvl_sel] + 1, 0, array_length(_mopts) - 1);
        var _mnew = ui_dropdown("lvl_music", _fx, _y + 18, _fw, 30, _mopts, _mcur, "Level music|The song that starts when this level begins. Make songs on the Music page.");
        if (_mnew != _mcur)
        {
            undo_mark("lvlmusic");
            proj.level_song[lvl_sel] = _mnew - 1;
        }
        _y += 62;
        // named palettes (Backdrop page): the colours this level starts with
        if (array_length(proj.palettes) > 0)
        {
            ui_heading(_fx, _y, "Level " + string(lvl_sel + 1) + " palette");
            var _popts = palette_names();
            var _pcur = clamp(proj.level_pal[lvl_sel], 0, array_length(_popts) - 1);
            var _pnew = ui_dropdown("lvl_pal", _fx, _y + 18, _fw, 30, _popts, _pcur, "Level palette|The backdrop colours this level starts with - a night level, a lava level. Make palettes on the Backdrop page (Palettes tab); a rule can switch them during the level (DO 'Switch palette').");
            if (_pnew != _pcur)
            {
                undo_mark("lvlpal");
                proj.level_pal[lvl_sel] = _pnew;
            }
            _y += 62;
        }
    }

    if (_hills)
    {
        ui_heading(_fx, _y, "Hill colours (all levels)");
        _y += 18;
        var _tn = ["Edge", "Grass", "Soil", "Specks"];
        var _th = ["Edge colour|The top line of the ground.", "Grass colour|The band under the edge.", "Soil colour|Everything below the grass.", "Speck colour|Little stones scattered through the soil."];
        // one per row, the name on the left: a half-width drop cut "Colour 12  $0F0" short
        for (var k = 0; k < 4; k++)
        {
            var _cy = _y + k * 38;
            ui_text(_fx, _cy + 15, _tn[k], global.TH.text_faint, fa_left, fa_middle, global.f_small, 1);
            var _v = ui_colour_drop("lvl_col_" + string(k), _fx + 64, _cy, _fw - 64, 30, proj.terrain_cols[k], _th[k]);
            if (_v != proj.terrain_cols[k])
            {
                undo_mark("lvlcol" + string(k));
                proj.terrain_cols[k] = _v;
                terrain_changed();
            }
        }
        _y += 156;
    }

    // the time limit (version 18): seconds the level has, 0 = none. WHEN 'The time runs out'
    // fires at 0; a lost life starts it again. With levels off it is the game's (level 1's).
    var _tli = 0;
    var _tlh = "Time limit";
    if (proj.levels_on && _nl > 0)
    {
        _tli = clamp(lvl_sel, 0, LEVEL_MAX - 1);
        _tlh = "Level " + string(_tli + 1) + " time limit";
    }
    ui_heading(_fx, _y, _tlh + " (seconds, 0 = none)");
    var _tln = ui_stepper("lvl_time", _fx, _y + 18, _half, proj.level_time[_tli], 0, TIME_LIMIT_MAX, "Time limit|Seconds the player has. It counts down from the start of the level (and again after a lost life); at 0 WHEN 'The time runs out' rules fire - lose a life, or game over. Show it with the standard HUD's TIME, or a Time left field on a custom HUD (UI page). Hold Shift for steps of 10.");
    if (_tln != proj.level_time[_tli])
    {
        undo_mark("lvltime");
        proj.level_time[_tli] = _tln;
    }
    _y += 62;

    // a scrolling backdrop (shoot 'em ups): the picture wraps round as the player flies on
    ui_heading(_fx, _y, "Scrolling backdrop");
    _y += 20;
    if (proj.shmup_map)
    {
        // the ship flies up the shoot 'em up map (Tiles page) instead
        ui_register("lvl_scroll_map", _fx, _y, _fx + _half, _y + 30, "Scrolling|The ship flies up the shoot 'em up map made on the Tiles page, once, from the bottom to the top. Pick 'The backdrop' there to scroll the backdrop instead.");
        ui_text(_fx, _y + 15, ui_text_fit("Up the map (Tiles page)", global.f_body, _half), global.TH.text_dim, fa_left, fa_middle, global.f_body, 1);
    }
    else
    {
        set_val(proj, "scroll_dir", ui_dropdown("lvl_scroll", _fx, _y, _half, 30, global.SCROLL_NAMES, clamp(proj.scroll_dir, 0, 4), "Scrolling|The backdrop scrolls past for ever, the way the player flies: up for a vertical shoot 'em up, right for a side-scroller. Draw the backdrop so its left and right (or top and bottom) edges join up. The score bar stays at the top. Flying left or right uses one hardware sprite's time (7 sprites). Not in a tile world. For a level you fly through once, with waves placed along it, make a shoot 'em up map on the Tiles page."), "scrolldir");
    }
    if (proj.scroll_dir > 0 || proj.shmup_map)
    {
        set_val(proj, "scroll_speed", ui_stepper("lvl_sspeed", _fx + _half + 12, _y, _half, proj.scroll_speed, 1, 16, "Scroll speed|In quarter pixels a frame: 4 is one pixel a frame (50 a second), 2 a gentle drift, 8 fast."), "scrollspeed");
    }
    _y += 44;
    if (_hills)
    {
        set_val(proj, "hills_on", ui_toggle("lvl_hills_on", _fx, _y, "Draw the hills", proj.hills_on, "Hills|With levels on, each level's hills are drawn over the backdrop. Turn off for space games and shoot 'em ups (the levels stay)."), "hillson");
        _y += 42;
    }

    ui_heading(_fx, _y, "Level goal");
    _y += 20;
    set_val(proj, "goal_on", ui_toggle("lvl_goal_on", _fx, _y, "Count things to collect", proj.goal_on, "Goal counter|Shows a counter like GEMS 00/20 at the top. The 'Count towards the level goal' action adds one, and so do tiles that count towards it; reaching the target finishes the level (or wins on the last one) - unless a rule uses WHEN 'The level's goal is reached': then that rule decides (show the exit door) and a 'Go to the next level' rule ends the level."), "goalon");
    _y += 34;
    ui_heading(_fx, _y, "Label");
    set_val(proj, "goal_label", string_upper(ui_textfield("lvl_goal_label", _fx, _y + 18, _half, 30, proj.goal_label, 6, "Goal label|The word shown before the counter, e.g. GEMS, STARS or KEYS.")), "goallabel");
    // level 1 (or levels off) sets the number every level uses; another level can have its own
    // (0 = level 1's)
    var _gli = 0;
    var _glh = "How many";
    if (proj.levels_on && _nl > 0)
    {
        _gli = clamp(lvl_sel, 0, LEVEL_MAX - 1);
        _glh = "Level " + string(_gli + 1) + ": how many";
        if (_gli > 0) { _glh += " (0 = level 1's)"; }
    }
    ui_heading(_fx + _half + 12, _y, _glh);
    if (_gli == 0)
    {
        set_val(proj, "goal", ui_stepper("lvl_goal", _fx + _half + 12, _y + 18, _half, proj.goal, 1, 99, "Goal|How many to collect. With levels on this is level 1's number, and every level without a number of its own uses it."), "goal");
    }
    else
    {
        var _gln = ui_stepper("lvl_goal", _fx + _half + 12, _y + 18, _half, proj.level_goal[_gli], 0, 99, "Goal for this level|How many to collect on this level before the goal is reached (the exit door shows, or the level ends). 0 = the same as level 1's (" + string(proj.goal) + ").");
        if (_gln != proj.level_goal[_gli])
        {
            undo_mark("lvlgoal");
            proj.level_goal[_gli] = _gln;
        }
    }
    _y += 62;

    ui_heading(_fx, _y, "Screens");
    _y += 20;
    set_val(proj, "title_on", ui_toggle("lvl_title_on", _fx, _y, "Title screen", proj.title_on, "Title screen|Shows your title in big letters before the game. The player presses fire to start."), "titleon");
    _y += 34;
    ui_heading(_fx, _y, "Title (big letters)");
    set_val(proj, "title1", string_upper(ui_textfield("lvl_title1", _fx, _y + 18, _fw, 30, proj.title1, 18, "Title|Up to 18 letters, shown twice the normal size.")), "title1");
    _y += 56;
    ui_heading(_fx, _y, "Line under the title");
    set_val(proj, "title2", string_upper(ui_textfield("lvl_title2", _fx, _y + 18, _fw, 30, proj.title2, 36, "Subtitle|A line under the title, e.g. PRESS FIRE TO START.")), "title2");
    _y += 56;
    ui_heading(_fx, _y, "Level card word");
    set_val(proj, "lev_text", string_upper(ui_textfield("lvl_levtxt", _fx, _y + 18, _half, 30, proj.lev_text, 10, "Level card|Between levels a card shows this word and the level number, e.g. LEVEL 3. The player presses fire to go on.")), "levtxt");
    _y += 60;
    ui_text_wrap(_fx, _y, _endnote, global.TH.text_faint, _fw, global.f_small, 1);
    ui_scroll_end("lvl_side", _px + 4, _y1 + 46, _x2 - 4, _y2 - 6, _content);
}

/// Removes level _i (0-based): the later levels' music, palette and tile map move up
/// with them, and actors that join (or leave) on a later level do so one level sooner
function level_remove(_i)
{
    undo_list_break("levels", _i);
    array_delete(proj.levels, _i, 1);
    // tile maps: level 1's is the main map, so removing level 1 makes level 2's map the main one
    if (_i == 0 && array_length(proj.level_maps[1]) > 0) { proj.map = proj.level_maps[1]; }
    for (var m = max(_i, 1); m < LEVEL_MAX - 1; m++) { proj.level_maps[m] = proj.level_maps[m + 1]; }
    proj.level_maps[LEVEL_MAX - 1] = [];
    proj.level_maps[0] = [];
    tile_map_dirty = true;
    for (var l = _i; l < LEVEL_MAX - 1; l++)
    {
        proj.level_song[l] = proj.level_song[l + 1];
        proj.level_pal[l] = proj.level_pal[l + 1];
    }
    proj.level_song[LEVEL_MAX - 1] = -1;
    proj.level_pal[LEVEL_MAX - 1] = 0;
    for (var a = 0; a < array_length(proj.actors); a++)
    {
        var _ac = proj.actors[a];
        if (_ac.from_level > _i + 1) { _ac.from_level -= 1; }
        _ac.from_level = max(1, _ac.from_level);
        if (_ac.to_level > _i + 1 && _ac.to_level < LEVEL_MAX) { _ac.to_level -= 1; }
        _ac.to_level = max(_ac.from_level, _ac.to_level);
        if (_ac.lvl_mask != 0)
        {
            // 'On levels' ticks: the removed level's bit goes, later ones move down
            var _mk = _ac.lvl_mask;
            actor_lvl_apply(_ac, (_mk & ((1 << _i) - 1)) | ((_mk >> (_i + 1)) << _i), array_length(proj.levels));
        }
        // its own places on a level move up too; removing level 1 makes level 2's places level 1's
        if (_i == 0 && array_length(_ac.lvl_at[1]) > 0)
        {
            // later levels that started where level 1 did keep that place: they get it as their own
            // before level 2's places become level 1's
            var _np = actor_place_count(_ac);
            for (var m3 = 2; m3 < min(LEVEL_MAX, array_length(proj.levels) + 1); m3++)     // (the levels there were)
            {
                if (array_length(_ac.lvl_at[m3]) > 0) { continue; }
                for (var k3 = 0; k3 < _np; k3++)
                {
                    var _oxy = actor_base_xy(_ac, k3);
                    array_push(_ac.lvl_at[m3], { x : _oxy[0], y : _oxy[1] });
                }
            }
            var _l2 = _ac.lvl_at[1];
            for (var k = 0; k < array_length(_l2); k++) { actor_copy_set_base(_ac, k, _l2[k].x, _l2[k].y); }
        }
        for (var m2 = max(_i, 1); m2 < LEVEL_MAX - 1; m2++) { _ac.lvl_at[m2] = _ac.lvl_at[m2 + 1]; }
        _ac.lvl_at[LEVEL_MAX - 1] = [];
        _ac.lvl_at[0] = [];
        // its own speed on a level the same way; removing level 1 makes level 2's speed its speed,
        // and later levels that went at level 1's keep that speed as their own
        if (_i == 0 && _ac.lvl_spd[1] > 0)
        {
            for (var m4 = 2; m4 < LEVEL_MAX; m4++)
            {
                if (_ac.lvl_spd[m4] == 0) { _ac.lvl_spd[m4] = _ac.speed; }
            }
            _ac.speed = _ac.lvl_spd[1];
        }
        for (var m5 = max(_i, 1); m5 < LEVEL_MAX - 1; m5++) { _ac.lvl_spd[m5] = _ac.lvl_spd[m5 + 1]; }
        _ac.lvl_spd[LEVEL_MAX - 1] = 0;
        _ac.lvl_spd[0] = 0;
        for (var m6 = 1; m6 < LEVEL_MAX; m6++)     // (the same as level 1's again: not its own)
        {
            if (_ac.lvl_spd[m6] == _ac.speed) { _ac.lvl_spd[m6] = 0; }
        }
    }
}

/// True when actor _ac is on level _lv (1..10): its 'On levels' ticks (lvl_mask), else
/// 'Joins on level' .. 'Leaves after level'
function actor_on_level(_ac, _lv)
{
    if (_ac.lvl_mask != 0)
    {
        if (_lv < 1 || _lv > LEVEL_MAX) { return false; }
        return ((_ac.lvl_mask >> (_lv - 1)) & 1) == 1;
    }
    return (_ac.from_level <= _lv && _ac.to_level >= _lv);
}

/// The levels actor _ac is on as bits (bit 0 = level 1), from its ticks or its range
function actor_lvl_bits(_ac)
{
    if (_ac.lvl_mask != 0) { return _ac.lvl_mask; }
    var _m = 0;
    for (var l = _ac.from_level; l <= _ac.to_level; l++) { _m |= (1 << (l - 1)); }
    return _m;
}

/// Puts actor _ac on the levels in _m (bits, bit 0 = level 1). A run of levels with no gap
/// is kept as 'Joins on level' .. 'Leaves after level' (lvl_mask 0), anything else as ticks.
/// _nlev = levels in the game: a run reaching the last one stays to the end (to_level 10).
/// No level at all is not allowed: it keeps level 1.
function actor_lvl_apply(_ac, _m, _nlev)
{
    _m = _m & ((1 << LEVEL_MAX) - 1);
    if (_m == 0) { _m = 1; }
    var _lo = 0;
    while (((_m >> _lo) & 1) == 0) { _lo += 1; }
    var _hi = _lo;
    while (_hi + 1 < LEVEL_MAX && ((_m >> (_hi + 1)) & 1) == 1) { _hi += 1; }
    if ((_m >> (_hi + 1)) == 0)
    {
        _ac.lvl_mask = 0;
        _ac.from_level = _lo + 1;
        if (_hi + 1 >= _nlev) { _ac.to_level = LEVEL_MAX; }
        else { _ac.to_level = _hi + 1; }
    }
    else
    {
        _ac.lvl_mask = _m;
        _ac.from_level = _lo + 1;
        _ac.to_level = LEVEL_MAX;
    }
}
