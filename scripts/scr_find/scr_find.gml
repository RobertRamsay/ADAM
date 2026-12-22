/// ADAM - Global Feature Finder (Ctrl+F): fuzzy-search any workspace, sub-tab, lesson,
/// example game or live project item (actor, sound, item, palette), jump straight to it
/// and highlight the matching control.

#macro ADAM_FIND_MAX 12
#macro ADAM_FIND_QMAX 44

function find_init()
{
    find_open = false;
    find_q = "";
    find_sel = 0;
    find_res = [];
    find_res_q = undefined;
    find_age = 0;
    find_hl_id = "";
    find_hl_t = 0;
    find_static = undefined;
}

function find_toggle()
{
    if (find_open)
    {
        find_open = false;
        return;
    }
    find_open = true;
    find_q = "";
    find_sel = 0;
    find_res_q = undefined;
    find_age = 0;
    keyboard_string = "";
    ui_focus = "";
    ui_popup_open = false;
}

function find_build_static()
{
    var _l = [];
    // Home
    array_push(_l, { title : "Home: Project settings, lives, health & Example games", ws : WS_HOME, sub_k : "home", sub_v : 0, target : "tab_0", keys : "home project new open save lives health hud example games studio" });
    array_push(_l, { title : "Home -> Community games & Submit your game", ws : WS_HOME, sub_k : "home", sub_v : 1, target : "tab_0", keys : "community games submit share discord" });
    array_push(_l, { title : "Home -> Studio settings (updates, helpers, UI scale)", ws : WS_HOME, sub_k : "home", sub_v : 0, target : "home_updates", keys : "studio settings updates helpers tutorials scale crash" });
    array_push(_l, { title : "Switch target Amiga (A500/600 OCS vs A1200 AGA)", ws : -2, sub_k : "", sub_v : 0, target : "top_machine", keys : "machine amiga a500 a600 a1200 ocs ecs aga chip ram" });

    // Backdrop
    array_push(_l, { title : "Backdrop: 320x256 Pixel painter, Bayer dithers & IFF/PNG import", ws : WS_BACKDROP, sub_k : "bd", sub_v : 0, target : "tab_1", keys : "backdrop paint brush line box fill gradient dither bayer import iff png bmp gif palette ground" });
    array_push(_l, { title : "Backdrop -> Copper Sky gradient & Named Palettes", ws : WS_BACKDROP, sub_k : "bd", sub_v : 1, target : "tab_1", keys : "copper sky gradient sunset neon lava palette fade named" });

    // Tiles
    array_push(_l, { title : "Tiles -> World Map, Stamps & Shmup Spawners", ws : WS_TILES, sub_k : "tile", sub_v : 0, target : "tab_10", keys : "tiles map world scroll fixed shmup spawner stamp snap grid level map" });
    array_push(_l, { title : "Tiles -> Tile Set, Animated Tiles & Tile Properties", ws : WS_TILES, sub_k : "tile", sub_v : 1, target : "tab_10", keys : "tileset animated tile solid diggable ladder bouncy spring touch hurts goal" });
    array_push(_l, { title : "Tiles -> Player Tools & Weapons (Dig, Build, Place, Sword)", ws : WS_TILES, sub_k : "tile", sub_v : 2, target : "tab_10", keys : "tools weapon pickaxe dig hammer build place sword" });

    // Levels
    array_push(_l, { title : "Levels: Up to 10 levels, procedural hills, goal & time limit", ws : WS_LEVELS, sub_k : "", sub_v : 0, target : "tab_7", keys : "levels terrain hills seed sculpt goal time limit title test level" });

    // Sprites
    array_push(_l, { title : "Sprites & BOBs: Pixel editor, onion skin & Sheet Importer", ws : WS_SPRITES, sub_k : "", sub_v : 0, target : "tab_2", keys : "sprites bob hardware sprite onion skin flip shift import sheet png iff" });

    // Actors
    array_push(_l, { title : "Actors: Placement, roles, hitboxes, columns & sprite pairs", ws : WS_ACTORS, sub_k : "", sub_v : 0, target : "tab_3", keys : "actors player enemy patrol chaser hopper flyer option platform solid column carry throw shoot colour pairs snap grid" });

    array_push(_l, { title : "Actors -> This is a boss (name, health bar, boss music)", ws : WS_ACTORS, sub_k : "", sub_v : 0, target : "act_boss", keys : "boss health bar energy hits toughness name music end of level guardian" });

    // Animate
    array_push(_l, { title : "Animate: 8-dir & With Fire 3x3 joysticks, Hit/Die & Test mode", ws : WS_ANIMATE, sub_k : "", sub_v : 0, target : "tab_9", keys : "animate animation idle walk jump fall fire hit die 8-dir joystick library test" });

    // UI
    array_push(_l, { title : "UI -> Custom HUD (9-slice frame, font, field icons, panel strip)", ws : WS_UI, sub_k : "ui", sub_v : 0, target : "tab_11", keys : "ui hud custom frame 9-slice font icon repeat hearts panel picture score lives health" });
    array_push(_l, { title : "UI -> Variables, health & boss bars on the HUD", ws : WS_UI, sub_k : "ui", sub_v : 0, target : "ui_add", keys : "hud variable variables show number gold bar fill energy fuel mana health bar boss bar icons" });
    array_push(_l, { title : "UI -> Loading Screen (progress bar & milestone sprites, Pro)", ws : WS_UI, sub_k : "ui", sub_v : 1, target : "tab_11", keys : "loading screen progress bar milestone sprites loadscr pro" });
    array_push(_l, { title : "UI -> Title, Lose, Level & Game Complete Screens", ws : WS_UI, sub_k : "ui", sub_v : 2, target : "tab_11", keys : "screens title game over win level complete sheet crop" });

    // Logic
    array_push(_l, { title : "Logic -> WHEN / IF / DO Rules & Collapsible Groups", ws : WS_LOGIC, sub_k : "logic", sub_v : 0, target : "tab_4", keys : "logic rules when if do and group trigger action counter position above below" });
    array_push(_l, { title : "Logic -> DO Show a message / Ask a question (dialogue boxes)", ws : WS_LOGIC, sub_k : "logic", sub_v : 0, target : "tab_4", keys : "dialogue dialog message box text speech talk npc story question choice choices answer branch typewriter" });
    array_push(_l, { title : "Logic -> Variables (named numbers: gold, choice, random)", ws : WS_LOGIC, sub_k : "logic", sub_v : 2, target : "logic_tab_vars", keys : "variable variables number name remember flag gold keep value random dice set add take becomes compare start" });
    array_push(_l, { title : "Logic -> Items, Inventory & Crafting Recipes", ws : WS_LOGIC, sub_k : "logic", sub_v : 1, target : "tab_4", keys : "items inventory recipes crafting space menu key door" });

    // Sound & Music
    array_push(_l, { title : "Sound: Paula Chip Synth, WAV Sampler & 3-Osc Patch Synth", ws : WS_SOUND, sub_k : "", sub_v : 0, target : "tab_5", keys : "sound sfx paula synth wav sample crunch patch osc unison chorus echo filter folders" });
    array_push(_l, { title : "Music: 4-Channel Loop Arranger, 32-Step Piano Roll & .MOD I/O", ws : WS_MUSIC, sub_k : "", sub_v : 0, target : "tab_8", keys : "music song mod protracker ptplayer loop arranger piano roll drum swing glide vibrato chord" });

    // Build
    array_push(_l, { title : "Build: Bootable .ADF, Disk 2, Checklist, God Mode & Emulators", ws : WS_BUILD, sub_k : "", sub_v : 0, target : "tab_6", keys : "build play f5 adf floppy disk 2 fsuae amulet vamiga god mode steady 25fps keyboard keys 68000 ram" });

    // What's new & About
    array_push(_l, { title : "What's New in ADAM", ws : -3, sub_k : "", sub_v : 0, target : "", keys : "whats new changelog release notes version update" });
    return _l;
}

function find_score(_hay, _q)
{
    var _h = string_lower(_hay);
    var _ql = string_lower(string_trim(_q));
    if (_ql == "") { return 10; }
    var _words = string_split(_ql, " ", true);
    var _tot = 0;
    for (var i = 0; i < array_length(_words); i++)
    {
        var _w = _words[i];
        var _p = string_pos(_w, _h);
        if (_p > 0)
        {
            var _bonus = 24;
            if (_p == 1) { _bonus = 44; }
            _tot += _bonus - min(_p, 18);
        }
        else
        {
            var _len = string_length(_w);
            var _pos = 1;
            var _ok = true;
            for (var k = 1; k <= _len; k++)
            {
                var _ch = string_char_at(_w, k);
                var _sub = string_copy(_h, _pos, string_length(_h) - _pos + 1);
                var _fp = string_pos(_ch, _sub);
                if (_fp <= 0)
                {
                    _ok = false;
                    break;
                }
                _pos += _fp;
            }
            if (!_ok) { return 0; }
            _tot += _len * 3;
        }
    }
    return _tot;
}

function find_refresh()
{
    if (is_undefined(find_static)) { find_static = find_build_static(); }
    var _pool = [];
    for (var i = 0; i < array_length(find_static); i++)
    {
        array_push(_pool, find_static[i]);
    }
    // Interactive lessons
    for (var li = 0; li < array_length(les_defs); li++)
    {
        var _ld = les_defs[li];
        var _ln = _ld[$ "name"];
        if (is_string(_ln))
        {
            array_push(_pool, { title : "Lesson: " + _ln, ws : -4, sub_k : "les", sub_v : li, target : "", keys : "lesson tutorial course learn " + _ln });
        }
    }
    // Live project items: actors, sounds, items
    if (is_array(proj.actors))
    {
        for (var a = 0; a < array_length(proj.actors); a++)
        {
            var _an = proj.actors[a][$ "name"];
            if (!is_string(_an) || _an == "") { _an = "Actor " + string(a + 1); }
            array_push(_pool, { title : "Actor: " + _an, ws : WS_ACTORS, sub_k : "act", sub_v : a, target : "", keys : "actor " + _an });
        }
    }
    if (is_array(proj.sfx))
    {
        for (var s = 0; s < array_length(proj.sfx); s++)
        {
            var _sn = proj.sfx[s][$ "name"];
            if (!is_string(_sn) || _sn == "") { continue; }
            array_push(_pool, { title : "Sound: " + _sn, ws : WS_SOUND, sub_k : "snd", sub_v : s, target : "", keys : "sound sfx " + _sn });
        }
    }
    if (!is_undefined(proj[$ "items"]) && is_array(proj.items))
    {
        for (var it = 0; it < array_length(proj.items); it++)
        {
            var _in = proj.items[it][$ "name"];
            if (!is_string(_in) || _in == "") { continue; }
            array_push(_pool, { title : "Item: " + _in, ws : WS_LOGIC, sub_k : "logic", sub_v : 1, target : "", keys : "item inventory " + _in });
        }
    }

    var _scored = [];
    for (var i = 0; i < array_length(_pool); i++)
    {
        var _it = _pool[i];
        var _sc = find_score(_it.title + " " + _it.keys, find_q);
        if (_sc > 0) { array_push(_scored, { item : _it, sc : _sc }); }
    }
    find_res = [];
    var _lim = min(ADAM_FIND_MAX, array_length(_scored));
    for (var k = 0; k < _lim; k++)
    {
        var _best = k;
        for (var j = k + 1; j < array_length(_scored); j++)
        {
            if (_scored[j].sc > _scored[_best].sc) { _best = j; }
        }
        var _tmp = _scored[k];
        _scored[k] = _scored[_best];
        _scored[_best] = _tmp;
        array_push(find_res, _scored[k].item);
    }
    find_sel = clamp(find_sel, 0, max(0, array_length(find_res) - 1));
    find_res_q = find_q;
}

function find_jump(_it)
{
    find_open = false;
    if (_it.ws == -2)
    {
        machine_pick_open(false);
        return;
    }
    if (_it.ws == -3)
    {
        whatsnew_open(true);
        return;
    }
    if (_it.ws == -4)
    {
        lesson_start(_it.sub_v);
        return;
    }
    ws_set(_it.ws);
    if (_it.sub_k == "home") { home_comm = (_it.sub_v == 1); }
    else if (_it.sub_k == "bd") { bd_panel = _it.sub_v; }
    else if (_it.sub_k == "tile") { tile_page = _it.sub_v; }
    else if (_it.sub_k == "ui") { ui_page_tab = _it.sub_v; }
    else if (_it.sub_k == "logic") { logic_tab = _it.sub_v; }
    else if (_it.sub_k == "act") { sel_actor = clamp(_it.sub_v, 0, max(0, array_length(proj.actors) - 1)); }
    else if (_it.sub_k == "snd") { snd_sel = clamp(_it.sub_v, 0, max(0, array_length(proj.sfx) - 1)); }
    find_hl_id = _it.target;
    find_hl_t = 90;
    toast("Find: " + _it.title, 0);
}

function find_badge_name(_it)
{
    if (_it.ws == -2) { return "Machine"; }
    if (_it.ws == -3) { return "Studio"; }
    if (_it.ws == -4) { return "Lesson"; }
    if (_it.ws >= 0 && _it.ws < WS_COUNT) { return ws_name(_it.ws); }
    return "Studio";
}

function find_draw(_gw, _gh)
{
    // Pulsing highlight ring on the target control
    if (find_hl_t > 0)
    {
        find_hl_t -= 1;
        if (find_hl_id != "" && ds_map_exists(ui_rects, find_hl_id))
        {
            var _r = ui_rects[? find_hl_id];
            if (is_array(_r) && array_length(_r) >= 4)
            {
                var _a = 0.45 + 0.55 * abs(sin(find_hl_t * 0.2));
                var _pad = 3 + floor(sin(find_hl_t * 0.2) * 2);
                ui_rrect_line(_r[0] - _pad, _r[1] - _pad, _r[2] + _pad, _r[3] + _pad, 8, global.TH.warn, _a, 2);
            }
        }
    }
    if (!find_open) { return; }
    find_age += 1;

    if (keyboard_check_pressed(vk_escape))
    {
        find_open = false;
        return;
    }
    if (keyboard_check_pressed(vk_backspace))
    {
        if (string_length(find_q) > 0) { find_q = string_delete(find_q, string_length(find_q), 1); }
        keyboard_string = "";
    }
    else if (keyboard_string != "")
    {
        var _add = "";
        for (var c = 1; c <= string_length(keyboard_string); c++)
        {
            var _o = ord(string_char_at(keyboard_string, c));
            if (_o >= 32 && _o <= 126) { _add += string_char_at(keyboard_string, c); }
        }
        keyboard_string = "";
        if (_add != "")
        {
            find_q = string_copy(find_q + _add, 1, ADAM_FIND_QMAX);
            find_sel = 0;
        }
    }
    if (find_res_q != find_q) { find_refresh(); }

    var _nr = array_length(find_res);
    if (_nr > 0)
    {
        if (keyboard_check_pressed(vk_down)) { find_sel = (find_sel + 1) mod _nr; }
        if (keyboard_check_pressed(vk_up)) { find_sel = (find_sel - 1 + _nr) mod _nr; }
        if (keyboard_check_pressed(vk_enter))
        {
            find_jump(find_res[find_sel]);
            return;
        }
    }

    var _w = min(640, _gw - 60);
    var _row_h = 34;
    var _h = 92 + max(1, _nr) * _row_h + 14;
    var _x1 = floor((_gw - _w) * 0.5);
    var _y1 = 86;
    var _x2 = _x1 + _w;
    var _y2 = _y1 + _h;

    draw_set_alpha(0.55);
    draw_rectangle_colour(0, 0, _gw, _gh, c_black, c_black, c_black, c_black, false);
    draw_set_alpha(1);

    ui_rrect(_x1, _y1 + 4, _x2, _y2 + 4, 12, c_black, c_black, 0.45);
    ui_rrect(_x1, _y1, _x2, _y2, 12, global.TH.panel_top, global.TH.panel_bot, 1);
    ui_rrect_rim(_x1, _y1, _x2, _y2, 12, global.TH.rim_top, global.TH.rim_bot, 0.9);
    ui_rrect_line(_x1, _y1, _x2, _y2, 12, global.TH.accent, 0.85, 1);

    ui_text(_x1 + 18, _y1 + 22, "Find (Ctrl+F)", c_white, fa_left, fa_middle, global.f_bold, 1);
    ui_text(_x2 - 18, _y1 + 22, "Enter: jump   Esc: close", global.TH.muted, fa_right, fa_middle, global.f_small, 1);

    // Search field
    var _ix1 = _x1 + 16;
    var _iy1 = _y1 + 40;
    var _ix2 = _x2 - 16;
    var _iy2 = _iy1 + 34;
    ui_inset(_ix1, _iy1, _ix2, _iy2, 6);
    ui_rrect_line(_ix1, _iy1, _ix2, _iy2, 6, global.TH.accent, 0.85, 1);
    var _shown = find_q;
    var _col = c_white;
    if (_shown == "")
    {
        _shown = "Type a page, feature, lesson, actor, sound or item...";
        _col = global.TH.muted;
    }
    else if ((current_time div 420) mod 2 == 0)
    {
        _shown += "_";
    }
    ui_text(_ix1 + 12, (_iy1 + _iy2) * 0.5, _shown, _col, fa_left, fa_middle, global.f_body, 1);

    // Results
    var _ly = _iy2 + 12;
    if (_nr == 0)
    {
        ui_text(_ix1 + 12, _ly + 16, "No matching features or items.", global.TH.muted, fa_left, fa_middle, global.f_body, 1);
    }
    else
    {
        for (var i = 0; i < _nr; i++)
        {
            var _it = find_res[i];
            var _ry1 = _ly + i * _row_h;
            var _ry2 = _ry1 + _row_h - 3;
            var _hot = point_in_rectangle(ui_mx, ui_my, _ix1, _ry1, _ix2, _ry2);
            if (_hot) { find_sel = i; }
            if (i == find_sel)
            {
                ui_rrect(_ix1, _ry1, _ix2, _ry2, 6, global.TH.btn_top, global.TH.btn_bot, 1);
                ui_rrect_line(_ix1, _ry1, _ix2, _ry2, 6, global.TH.accent, 0.9, 1);
            }
            ui_text(_ix1 + 12, (_ry1 + _ry2) * 0.5, _it.title, c_white, fa_left, fa_middle, global.f_body, 1);
            ui_text(_ix2 - 12, (_ry1 + _ry2) * 0.5, find_badge_name(_it), global.TH.accent2, fa_right, fa_middle, global.f_small, 1);
            if (_hot && ui_pressed_raw && find_age > 1)
            {
                find_jump(_it);
                return;
            }
        }
    }

    if (ui_pressed_raw && find_age > 1 && !point_in_rectangle(ui_mx, ui_my, _x1, _y1, _x2, _y2))
    {
        find_open = false;
    }
}
