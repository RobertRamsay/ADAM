/// ADAM - Actors workspace (cast + stage) and hardware sprite channel allocation

function actor_names()
{
    var _n = [];
    for (var i = 0; i < array_length(proj.actors); i++) { array_push(_n, proj.actors[i].name); }
    if (array_length(_n) == 0) { array_push(_n, "(no actors yet)"); }
    return _n;
}

/// Names for sprite drop-downs: the bank, or all 128 when a Pro project opened in
/// ADAM Lite uses sprites past the Lite bank (those are marked Pro)
function sprite_names()
{
    var _n = [];
    var _count = spr_bank_size();
    if (_count < SPR_COUNT && spr_used_past(_count)) { _count = SPR_COUNT; }
    for (var i = 0; i < _count; i++)
    {
        var _nm = string(i + 1) + ": " + proj.sprites[i].name;
        if (i >= spr_bank_size()) { _nm += "  (Pro)"; }
        array_push(_n, _nm);
    }
    return _n;
}

/// True when an actor uses a sprite slot at or past _n (as its sprite, second frame or a frame)
function spr_used_past(_n)
{
    for (var a = 0; a < array_length(proj.actors); a++)
    {
        var _ac = proj.actors[a];
        if (_ac.sprite >= _n || _ac.anim_sprite >= _n) { return true; }
        for (var k = 0; k < array_length(_ac.anims); k++)
        {
            var _fr = _ac.anims[k].frames;
            for (var f = 0; f < array_length(_fr); f++)
            {
                if (_fr[f] >= _n) { return true; }
            }
        }
    }
    return false;
}

/// Colour key of a sprite design as the machine shows it
function sprite_colour_key(_si)
{
    return colour_list_key(proj.sprites[clamp(_si, 0, SPR_COUNT - 1)].cols);
}

/// The key of a list of colours (sprite_colour_key)
function colour_list_key(_c)
{
    var _k = "";
    for (var i = 0; i < array_length(_c); i++)
    {
        if (i > 0) { _k += ","; }
        _k += string(rgb_machine(_c[i]));
    }
    return _k;
}

/// True when actor _ac's sprite has 16 colours
function actor_is16(_ac)
{
    return spr_is16(proj.sprites[clamp(_ac.sprite, 0, SPR_COUNT - 1)]);
}

/// Counts actors onto the hardware sprites: a 16-colour one takes a whole pair, the others
/// one sprite. _pairs = whole pairs there are, _sprites = sprites in all (hw_sprites_new)
function hw_sprites_new(_single)
{
    if (_single) { return { pairs : 3, sprites : 7, n16 : 0, n3 : 0 }; }    // sprite 8's time is taken
    return { pairs : 4, sprites : 8, n16 : 0, n3 : 0 };
}

/// Puts one more actor (16 colours when _is16) on the hardware sprites _h; false = no room
function hw_sprites_add(_h, _is16)
{
    var _a = _h.n16;
    var _b = _h.n3;
    if (_is16) { _a += 1; }
    else { _b += 1; }
    if (_a > _h.pairs || _a * 2 + _b > _h.sprites) { return false; }
    _h.n16 = _a;
    _h.n3 = _b;
    return true;
}

#macro ACT_MAX_SPR 8        // the Amiga's hardware sprites
#macro ACT_MAX_TILE 7       // a tile world: the scrolling display's early fetch (DDFSTRT $30) takes sprite 7's DMA
#macro ACT_MAX_ALL 32       // actors the engine can run (MAX_ACT in engine.s) - the rest are BOBs, ADAM Pro

// Blitter time per BOB per bitplane each frame: the cookie-cut (24 lines x 2
// words, 4 cycles a word) plus the wipe (2 cycles a word) = 288 DMA cycles.
#macro BOB_CYCLES_PER_PLANE 288

/// How many BOBs machine _m can draw every frame (50 a second) at _depth
/// bitplanes. A PAL frame has about 70,000 bus cycles; the A500/600 leaves
/// the blitter about 30,000 after the bitplanes and the game, the A1200
/// (64-bit bitplane fetch, faster CPU) about 45,000. Tested: 23 BOBs run
/// smoothly on an A600 at 16 colours and an A1200 at 128.
function bobs_max(_m, _depth)
{
    var _budget = 30000;
    if (_m.aga) { _budget = 45000; }
    return floor(_budget / (BOB_CYCLES_PER_PLANE * max(1, _depth)));
}

/// [width, height] actor _ac takes up on screen: its sprite's size when it is
/// a BOB (ADAM Pro), otherwise a 16 x 24 hardware sprite
function actor_dims(_ac)
{
    var _s = proj.sprites[clamp(_ac.sprite, 0, SPR_COUNT - 1)];
    if (pro_on() && (_ac.bob || spr_is_big(_s))) { return [min(_s.w, lim_spr_w()), min(_s.h, lim_spr_h())]; }   // Lite cuts big ones to 32 x 32
    return [SPR_W, SPR_H];
}

/// How many places of actor _ac are shown (and dragged) on the stage and the map: 1, or
/// all its copies when they are placed on the map (Actors page 'Each copy placed on the map')
function actor_place_count(_ac)
{
    if (_ac.copies_placed && _ac.role != 0 && _ac.role != 6) { return clamp(_ac.copies, 1, COPIES_MAX); }
    return 1;
}

/// The level whose actor places the stages show and drags change: 0 = level 1 (the actor's
/// x / y and copy_at), k = level k + 1 (its lvl_at[k], when it has places of its own there).
/// A tile world: the level whose map the Tiles page shows (tmap_lvl, 'Map for'); else the
/// level picked on the Levels page (lvl_sel). Actors page 'Places on level' sets both.
function place_level()
{
    if (!proj.levels_on) { return 0; }
    var _n = min(LEVEL_MAX, max(1, array_length(proj.levels)));
    if (level_maps_on()) { return clamp(tmap_lvl, 0, _n - 1); }
    return clamp(lvl_sel, 0, _n - 1);
}

/// Shows level _lv + 1's actor places (its hills, in a tile world its map) on the stages
function place_level_set(_lv)
{
    lvl_sel = _lv;
    ground_cache_time = -10000;     // the Actors stage draws this level's hills
    if (level_maps_on() && tmap_lvl != _lv)
    {
        tmap_lvl = _lv;
        tile_map_dirty = true;
    }
}

/// True when actor _ac is on the level the stages show (levels off: always)
function actor_on_place_level(_ac)
{
    if (!proj.levels_on) { return true; }
    return actor_on_level(_ac, place_level() + 1);
}

/// True when actor _ac has places of its own on level _lv + 1 (not level 1's)
function actor_lvl_own(_ac, _lv)
{
    if (_lv <= 0 || _lv >= LEVEL_MAX) { return false; }
    return array_length(_ac.lvl_at[_lv]) > 0;
}

/// Where place _k of actor _ac starts on level _lv + 1: its own place there (lvl_at), else
/// where it starts on level 1 (actor_base_xy). Same in gen_examples disk_project. -> [x, y]
function actor_lvl_xy(_ac, _k, _lv)
{
    if (actor_lvl_own(_ac, _lv))
    {
        var _l = _ac.lvl_at[_lv];
        var _kk = max(0, _k);
        if (_kk < array_length(_l)) { return [_l[_kk].x, _l[_kk].y]; }
    }
    return actor_base_xy(_ac, _k);
}

/// Where place _k of actor _ac starts on the level the stages show (place_level). -> [x, y]
function actor_copy_xy(_ac, _k)
{
    return actor_lvl_xy(_ac, _k, place_level());
}

/// Actor _ac's speed on level _lv + 1: its own speed there (lvl_spd), else its speed (level 1's)
function actor_lvl_speed(_ac, _lv)
{
    if (_lv > 0 && _lv < LEVEL_MAX && _ac.lvl_spd[_lv] > 0) { return _ac.lvl_spd[_lv]; }
    return _ac.speed;
}

/// Sets actor _ac's speed on level _lv + 1 to _v (level 1: its speed; a later level: its own
/// speed there, or none when _v is level 1's speed). True when it changed.
function actor_lvl_speed_set(_ac, _lv, _v)
{
    _v = clamp(_v, 1, 8);
    if (_lv <= 0 || _lv >= LEVEL_MAX)
    {
        if (_ac.speed == _v) { return false; }
        _ac.speed = _v;
        for (var i = 1; i < LEVEL_MAX; i++)     // levels whose own speed is now level 1's: not their own
        {
            if (_ac.lvl_spd[i] == _v) { _ac.lvl_spd[i] = 0; }
        }
        return true;
    }
    var _own = _v;
    if (_v == _ac.speed) { _own = 0; }
    if (_ac.lvl_spd[_lv] == _own) { return false; }
    _ac.lvl_spd[_lv] = _own;
    return true;
}

/// Actor _ac starts on level _lv + 1 where it starts on level 1 again (its own places there go)
function actor_lvl_reset(_ac, _lv)
{
    if (_lv > 0 && _lv < LEVEL_MAX) { _ac.lvl_at[_lv] = []; }
}

/// Where place _k of actor _ac starts on level 1 (and every level without places of its own):
/// 0 = the actor itself, k = its copy k (copy_at[k - 1]; one not placed yet is 24 px right of
/// the actor, kept in the world). Same in gen_examples disk_project. -> [x, y]
function actor_base_xy(_ac, _k)
{
    if (_k <= 0) { return [_ac.x, _ac.y]; }
    if (_k - 1 < array_length(_ac.copy_at))
    {
        var _c = _ac.copy_at[_k - 1];
        return [_c.x, _c.y];
    }
    var _d = actor_dims(_ac);
    return [clamp(_ac.x + 24 * _k, 0, max(0, world_w() - _d[0])), _ac.y];
}

/// The world moved under actor _ac's placed copies and its own places on later levels: each
/// goes _ddx across, kept in 0.._xmax / 0.._ymax (the actor itself is moved by the caller)
function actor_copies_shift(_ac, _ddx, _xmax, _ymax)
{
    for (var k = 0; k < array_length(_ac.copy_at); k++)
    {
        _ac.copy_at[k].x = clamp(_ac.copy_at[k].x + _ddx, 0, max(0, _xmax));
        _ac.copy_at[k].y = clamp(_ac.copy_at[k].y, 0, max(0, _ymax));
    }
    for (var lv = 1; lv < LEVEL_MAX; lv++)
    {
        var _l = _ac.lvl_at[lv];
        for (var j = 0; j < array_length(_l); j++)
        {
            _l[j].x = clamp(_l[j].x + _ddx, 0, max(0, _xmax));
            _l[j].y = clamp(_l[j].y, 0, max(0, _ymax));
        }
    }
}

/// Moves place _k of actor _ac (0 the actor, k its copy k) to (_px, _py) on the level the
/// stages show (place_level). On a level after the first the actor first gets places of its
/// own there (a copy of level 1's), so level 1 and the other levels keep theirs.
function actor_copy_set(_ac, _k, _px, _py)
{
    var _lv = place_level();
    if (_lv <= 0)
    {
        actor_copy_set_base(_ac, _k, _px, _py);
        return;
    }
    if (array_length(_ac.lvl_at[_lv]) == 0)
    {
        var _sxy = actor_base_xy(_ac, _k);
        if (_sxy[0] == _px && _sxy[1] == _py) { return; }      // not moved yet: still level 1's place
        toast(_ac.name + " starts here on level " + string(_lv + 1) + " only - level 1 keeps its place", 0);
    }
    var _n = max(actor_place_count(_ac), _k + 1);
    while (array_length(_ac.lvl_at[_lv]) < _n)
    {
        var _bxy = actor_base_xy(_ac, array_length(_ac.lvl_at[_lv]));
        array_push(_ac.lvl_at[_lv], { x : _bxy[0], y : _bxy[1] });
    }
    var _e = _ac.lvl_at[_lv][max(0, _k)];
    _e.x = _px;
    _e.y = _py;
}

// ---------------------------------------------------------------------------
// Snap grid (Actors stage and Tiles map): grid_on / grid_size, saved in the settings ini.
// Dragged actors snap their top-left corner to it; Ctrl held places them anywhere. The
// Start X / Y steppers are never snapped.
// ---------------------------------------------------------------------------

/// World coordinate _v on the grid (as it is when the grid is off or Ctrl is held)
function grid_snap(_v)
{
    if (!grid_on || keyboard_check(vk_control)) { return _v; }
    return round(_v / grid_size) * grid_size;
}

/// Starts a drag at the mouse: the actor only moves once the mouse has moved, so a click
/// on an actor off the grid does not snap it (nor give it a place of its own on a level)
function grid_drag_start()
{
    grid_drag_mx = ui_mx;
    grid_drag_my = ui_my;
    grid_drag_moved = false;
}

/// True once the mouse has moved 3 pixels or more since grid_drag_start
function grid_drag_live()
{
    if (!grid_drag_moved && point_distance(ui_mx, ui_my, grid_drag_mx, grid_drag_my) >= 3) { grid_drag_moved = true; }
    return grid_drag_moved;
}

/// Grid lines every _step world pixels over a view of the world drawn at (_dx, _dy), world
/// pixel (_ox, _oy) at its top-left, _vw x _vh world pixels at _scale. Every 4th line a
/// little brighter. Nothing when the lines would be under 4 screen pixels apart.
function grid_draw(_dx, _dy, _ox, _oy, _vw, _vh, _scale, _step, _alpha)
{
    if (_step * _scale < 4) { return; }
    var _x2 = _dx + _vw * _scale;
    var _y2 = _dy + _vh * _scale;
    var _gx = ceil(_ox / _step) * _step;
    while (_gx <= _ox + _vw)
    {
        var _sx = _dx + (_gx - _ox) * _scale;
        var _a = _alpha;
        if ((_gx div _step) mod 4 == 0) { _a = _alpha * 2; }
        draw_set_alpha(_a);
        draw_line_colour(_sx, _dy, _sx, _y2, c_white, c_white);
        _gx += _step;
    }
    var _gy = ceil(_oy / _step) * _step;
    while (_gy <= _oy + _vh)
    {
        var _sy = _dy + (_gy - _oy) * _scale;
        var _b = _alpha;
        if ((_gy div _step) mod 4 == 0) { _b = _alpha * 2; }
        draw_set_alpha(_b);
        draw_line_colour(_dx, _sy, _x2, _sy, c_white, c_white);
        _gy += _step;
    }
    draw_set_alpha(1);
}

/// Width of grid_controls
function grid_controls_w()
{
    draw_set_font(global.f_body);
    return 54 + ui_sw("Grid") + 10 + 86;
}

/// The Grid switch and its size, at (_x, _y), 30 high; _where = "stage" or "map" (help text)
function grid_controls(_id, _x, _y, _where)
{
    var _gh = "Grid|Shows a grid over the " + _where + "; actors you drag snap to it (their top-left corner). Hold Ctrl while dragging to place one anywhere, or type any position in Start X / Y (Actors page).";
    if (_where == "map") { _gh += " The tile cells are outlined too."; }
    var _was = grid_on;
    grid_on = ui_toggle(_id, _x, _y + 3, "Grid", grid_on, _gh);
    var _gi = max(0, array_get_index(global.GRID_SIZES, grid_size));
    var _ni = ui_dropdown(_id + "_size", _x + grid_controls_w() - 86, _y, 86, 30, global.GRID_NAMES, _gi, "Grid size|How far apart the grid lines are, in Amiga pixels.");
    if (_ni != _gi)
    {
        grid_size = global.GRID_SIZES[_ni];
        grid_on = true;
    }
    if (_was != grid_on || _ni != _gi) { settings_save(); }
}

/// Moves place _k of actor _ac to (_px, _py) on level 1 (and every level without places of its own)
function actor_copy_set_base(_ac, _k, _px, _py)
{
    if (_k <= 0)
    {
        _ac.x = _px;
        _ac.y = _py;
        return;
    }
    while (array_length(_ac.copy_at) < _k)
    {
        var _xy = actor_base_xy(_ac, array_length(_ac.copy_at) + 1);
        array_push(_ac.copy_at, { x : _xy[0], y : _xy[1] });
    }
    _ac.copy_at[_k - 1].x = _px;
    _ac.copy_at[_k - 1].y = _py;
}

/// Blitter time of this project's BOBs, counted in 16 x 24 BOBs (a 32 x 32
/// one counts as 2, a 64 x 64 one as about 6.7): each costs height x (width
/// in words + 1) words x 6 cycles per plane
function bobs_load()
{
    var _bob = actors_bob_flags();
    var _cyc = 0;
    for (var i = 0; i < array_length(_bob); i++)
    {
        if (_bob[i])
        {
            var _s = proj.sprites[clamp(proj.actors[i].sprite, 0, SPR_COUNT - 1)];
            _cyc += min(_s.h, lim_spr_h()) * (min(_s.w, lim_spr_w()) div 16 + 1) * 6;
        }
    }
    return _cyc / BOB_CYCLES_PER_PLANE;
}

/// True when the backdrop scrolls left or right (not in a tile world): the fine
/// scroll fetches one word early and takes sprite 7's time, as in a tile world
function scroll_across(_p)
{
    return !_p.tiles_on && !_p.shmup_map && (_p.scroll_dir == 2 || _p.scroll_dir == 4);
}

/// True when the backdrop scrolls (a shoot 'em up; not in a tile world), or the ship
/// flies up a shoot 'em up map (Tiles page)
function scroll_on_disk(_p)
{
    return !_p.tiles_on && (_p.scroll_dir > 0 || _p.shmup_map);
}

/// The disk's actors as disk_expand counts them: each actor of _p, then its copies, up to
/// .lim (a tile world 7, else the edition's 12 / 32). In a tile world a 16-colour sprite takes
/// two places. -> { first (per actor: its first disk actor, -1 = not on the disk), used
/// (places taken), lim }
function actors_disk_places(_p)
{
    var _lim = lim_actors();
    if (_p.tiles_on) { _lim = ACT_MAX_TILE; }
    var _first = [];
    var _used = 0;
    var _hw = hw_sprites_new(true);
    for (var i = 0; i < array_length(_p.actors); i++)
    {
        var _f = -1;
        var _is16 = spr_is16(_p.sprites[clamp(_p.actors[i].sprite, 0, SPR_COUNT - 1)]);
        for (var k = 0; k < clamp(_p.actors[i].copies, 1, COPIES_MAX); k++)
        {
            if (_used >= _lim) { break; }
            if (_p.tiles_on && !hw_sprites_add(_hw, _is16)) { break; }
            if (_f < 0) { _f = _used; }
            _used += 1;
        }
        array_push(_first, _f);
    }
    if (_p.tiles_on) { _used = _hw.n16 * 2 + _hw.n3; }
    return { first : _first, used : _used, lim : _lim };
}

/// After adding an actor: a warning when the newest one does not fit on the disk
function actor_disk_toast()
{
    var _dp = actors_disk_places(proj);
    var _n = array_length(_dp.first);
    if (_n == 0 || _dp.first[_n - 1] >= 0) { return; }
    var _t = "Not on the disk: it takes " + string(_dp.lim) + " actors (copies count)";
    if (proj.tiles_on) { _t = "Not on the disk: a tile world takes " + string(_dp.lim) + " actors (copies count)"; }
    toast(_t, 1);
}

/// How many actors go on the disk: up to 12 in ADAM Lite, 32 in ADAM Pro
function actors_on_disk()
{
    if (proj.tiles_on) { return min(ACT_MAX_TILE, array_length(proj.actors)); }    // tile world: hardware sprites only, not sprite 7
    return min(lim_actors(), array_length(proj.actors));
}

/// For each actor on the disk, true when it is drawn as a BOB (blitter object)
/// instead of a hardware sprite: every actor set to BOB, a sprite too big for one, a column,
/// and any that finds no hardware sprite left (8, a 16-colour one takes two).
function actors_bob_flags()
{
    var _n = actors_on_disk();
    var _out = array_create(_n, false);
    if (!pro_on() || proj.tiles_on) { return _out; }
    var _hw = hw_sprites_new(scroll_across(proj));   // (the fine scroll takes sprite 7's time)
    for (var i = 0; i < _n; i++)
    {
        var _s = proj.sprites[clamp(proj.actors[i].sprite, 0, SPR_COUNT - 1)];
        if (proj.actors[i].bob || proj.actors[i].column || spr_is_big(_s)) { _out[i] = true; }
        else { _out[i] = !hw_sprites_add(_hw, spr_is16(_s)); }
    }
    return _out;
}

/// The line columns stand on (actor setting 'Reaches the floor'): 256, or the top of a HUD
/// in the bottom half of the screen, or of the boss row above the standard one (engine v_colbot)
function col_floor()
{
    if (proj.ui.on && pro_on())
    {
        if (proj.ui.bottom) { return 256 - proj.ui.rows * 8; }
        return 256;
    }
    if (proj.hud_row >= 16)
    {
        if (boss_count(proj.actors, array_length(proj.actors)) > 0) { return proj.hud_row * 8 - 8; }
        return proj.hud_row * 8;
    }
    return 256;
}

/// Does game _p show a HUD at all?
function hud_shows(_p)
{
    if (_p.ui.on) { return true; }
    if (_p.show_score || _p.show_lives || _p.goal_on || _p.health > 0) { return true; }
    for (var i = 0; i < array_length(_p.level_time); i++)
    {
        if (_p.level_time[i] > 0) { return true; }
    }
    return (boss_count(_p.actors, array_length(_p.actors)) > 0);
}

/// [first, last + 1]: the lines actors that keep out of the HUD have on the screen (engine hud_area)
function hud_area()
{
    if (!proj.hud_keep || !hud_shows(proj)) { return [0, 256]; }
    var _boss = 0;
    if (boss_count(proj.actors, array_length(proj.actors)) > 0) { _boss = 1; }
    var _own = (proj.ui.on && pro_on());
    if (scroll_on_disk(proj))
    {
        if (_own) { return [proj.ui.rows * 8, 256]; }
        return [8 + _boss * 8, 256];
    }
    if (proj.tiles_on) { return [0, 256]; }
    if (_own)
    {
        if (proj.ui.bottom) { return [0, 256 - proj.ui.rows * 8]; }
        return [proj.ui.rows * 8, 256];
    }
    if (proj.hud_row < 4) { return [(proj.hud_row + 1 + _boss) * 8, 256]; }
    if (proj.hud_row >= 28) { return [0, (proj.hud_row - _boss) * 8]; }
    return [0, 256];
}

/// The Amiga's 8 sprites are 4 pairs and each pair shares one set of 3 colours.
/// Puts actors whose colours match on the same pair. Returns
/// { chan[], conflict[], pair_cols[4], owner[4] }; chan is -1 for a BOB, owner[p] = the actor
/// whose colours pair p shows (-1 = an empty pair).
/// First hands pairs out in cast order (what every earlier version did); when that leaves an
/// actor in another set's colours, plans instead (actors_alloc_planned): whole pairs to the
/// colour sets with two or more actors, a lone actor on the single sprite of a tile world.
/// The plan is used only when it leaves fewer actors in the wrong colours, so a cast that
/// already fitted keeps the same sprites (MightyAxle, Dec 2026: 4 platforms + 3 singles in a
/// tile world put the Player on a whole pair and a platform in the Player's colours).
/// 16-colour actors come first: each takes a whole pair (att[i] true, chan[i] its even sprite),
/// and all of them share pal16, 15 colours that are also the other pairs' (spr16_palette), so
/// pair_cols are then cut from it. pal16 is [] without any.
function actors_alloc_channels()
{
    var _na = actors_on_disk();
    var _bob = actors_bob_flags();
    var _keys = array_create(_na, "");
    var _cap = [2, 2, 2, 2];             // actors per colour pair
    var _single = (proj.tiles_on || scroll_across(proj));
    if (_single) { _cap[3] = 1; }        // a tile world (or a backdrop scrolling across) loses sprite 7 (the second of pair 3)
    var _att = array_create(_na, false);
    var _skip = array_create(_na, false);       // not for the 3-colour pairs: a BOB, 16 colours
    var _apair = array_create(_na, -1);
    var _hw = hw_sprites_new(_single);
    var _n16 = 0;
    for (var i = 0; i < _na; i++)
    {
        if (_bob[i]) { _skip[i] = true; }
        else if (!hw_sprites_add(_hw, actor_is16(proj.actors[i]))) { _skip[i] = true; }     // (a tile world: not on the disk)
        else if (actor_is16(proj.actors[i]))
        {
            _att[i] = true;
            _skip[i] = true;
            _apair[i] = _n16;
            _cap[_n16] = 0;
            _n16 += 1;
        }
        else { _keys[i] = sprite_colour_key(proj.actors[i].sprite); }
    }
    var _r = actors_alloc_greedy(_na, _skip, _keys, _cap);
    var _bad = 0;
    for (var j = 0; j < _na; j++)
    {
        if (_r.conflict[j]) { _bad += 1; }
    }
    if (_bad > 0)
    {
        var _r2 = actors_alloc_planned(_na, _skip, _keys, _cap);
        var _bad2 = 0;
        for (var k = 0; k < _na; k++)
        {
            if (_r2.conflict[k]) { _bad2 += 1; }
        }
        if (_bad2 < _bad) { _r = _r2; }
    }
    var _pc = [];
    for (var q = 0; q < 4; q++)
    {
        if (_r.owner[q] >= 0) { array_push(_pc, proj.sprites[proj.actors[_r.owner[q]].sprite].cols); }
        else { array_push(_pc, [0, 0, 0]); }
    }
    var _pal16 = [];
    if (_n16 > 0)
    {
        for (var a = 0; a < _na; a++)
        {
            if (!_att[a]) { continue; }
            _r.chan[a] = _apair[a] * 2;
            _r.owner[_apair[a]] = a;
        }
        _pal16 = spr16_palette(_att, _r.owner);
        for (var q2 = 0; q2 < 4; q2++) { _pc[q2] = [_pal16[q2 * 4], _pal16[q2 * 4 + 1], _pal16[q2 * 4 + 2]]; }
        for (var c = 0; c < _na; c++)
        {
            if (_att[c]) { _r.conflict[c] = !spr16_all_in(proj.actors[c], _pal16); }
            else if (_r.chan[c] >= 0) { _r.conflict[c] = (_keys[c] != colour_list_key(_pc[_r.chan[c] div 2])); }
        }
    }
    return { chan : _r.chan, conflict : _r.conflict, pair_cols : _pc, owner : _r.owner, att : _att, pal16 : _pal16 };
}

/// The sprite slots actor _ac can show: its sprite, a second frame, its animations' frames
function actor_sprites_all(_ac)
{
    var _out = [clamp(_ac.sprite, 0, SPR_COUNT - 1)];
    if (_ac.anim_sprite >= 0 && _ac.anim_sprite < SPR_COUNT && _ac.anim_sprite != _out[0]) { array_push(_out, _ac.anim_sprite); }
    for (var k = 0; k < array_length(_ac.anims); k++)
    {
        var _fr = _ac.anims[k].frames;
        for (var f = 0; f < array_length(_fr); f++)
        {
            var _si = clamp(_fr[f], 0, SPR_COUNT - 1);
            if (!array_contains(_out, _si)) { array_push(_out, _si); }
        }
    }
    return _out;
}

/// The colours (as the machine shows them) that actor _ac's pictures really use, each once
function actor_cols_used(_ac)
{
    var _out = [];
    var _all = actor_sprites_all(_ac);
    for (var i = 0; i < array_length(_all); i++)
    {
        var _use = spr_pens_used(_all[i]);
        var _c = proj.sprites[_all[i]].cols;
        for (var p = 1; p <= array_length(_c); p++)
        {
            if (((_use >> p) & 1) == 0) { continue; }
            var _rgb = rgb_machine(_c[p - 1]);
            if (!array_contains(_out, _rgb)) { array_push(_out, _rgb); }
        }
    }
    return _out;
}

/// The one set of 15 colours (pens 1-15 = Amiga colours 17-31) that every 16-colour hardware
/// sprite shows. Pens 1-3, 5-7, 9-11 and 13-15 are also the four pairs' 3 colours, so a pair
/// with ordinary sprites on it (_owner[p], not in _att) picks its places first: its own colours
/// when the 16-colour sprites use them too or leave a colour free, else the nearest of theirs.
/// The 16-colour sprites' colours, in cast order, fill the rest. (As spr16_palette in gen_examples.py.)
function spr16_palette(_att, _owner)
{
    var _want = [];                     // the colours the 16-colour sprites use, at most 15
    for (var i = 0; i < array_length(_att); i++)
    {
        if (!_att[i]) { continue; }
        var _u = actor_cols_used(proj.actors[i]);
        for (var k = 0; k < array_length(_u); k++)
        {
            if (array_length(_want) < SPR16_COLS && !array_contains(_want, _u[k])) { array_push(_want, _u[k]); }
        }
    }
    var _free = SPR16_COLS - array_length(_want);
    var _pal = array_create(SPR16_COLS, -1);
    for (var p = 0; p < 4; p++)
    {
        if (_owner[p] < 0 || _att[_owner[p]]) { continue; }
        var _c = proj.sprites[clamp(proj.actors[_owner[p]].sprite, 0, SPR_COUNT - 1)].cols;
        for (var c = 0; c < 3; c++)
        {
            var _rgb = rgb_machine(_c[c]);
            var _at = array_get_index(_want, _rgb);
            if (_at < 0 && _free > 0)
            {
                _free -= 1;
                _pal[p * 4 + c] = _rgb;
                continue;
            }
            if (_at < 0) { _at = rgb_nearest_in(_want, _rgb); }
            _pal[p * 4 + c] = _want[_at];
            array_delete(_want, _at, 1);
        }
    }
    for (var s = 0; s < SPR16_COLS; s++)
    {
        if (_pal[s] >= 0) { continue; }
        if (array_length(_want) > 0)
        {
            _pal[s] = _want[0];
            array_delete(_want, 0, 1);
        }
        else { _pal[s] = 0; }
    }
    return _pal;
}

/// True when every colour actor _ac's pictures use is in the shared set _pal16
function spr16_all_in(_ac, _pal16)
{
    var _u = actor_cols_used(_ac);
    for (var i = 0; i < array_length(_u); i++)
    {
        if (!array_contains(_pal16, _u[i])) { return false; }
    }
    return true;
}

/// actors_alloc_channels' first try: each actor in cast order joins a pair of its colours with
/// room, else takes an empty pair, else shares any pair with room (in that pair's colours).
/// _keys[i] = actor i's colour key, _cap[p] = actors pair p holds (0 = a 16-colour sprite has
/// it). _bob[i] true = leave actor i out. Returns { chan, conflict, owner }.
function actors_alloc_greedy(_na, _bob, _keys, _cap)
{
    var _chan = array_create(_na, -1);
    var _conf = array_create(_na, false);
    var _key = ["", "", "", ""];
    var _used = [0, 0, 0, 0];
    var _owner = [-1, -1, -1, -1];
    for (var i = 0; i < _na; i++)
    {
        if (_bob[i]) { continue; }
        var _k = _keys[i];
        var _p = -1;
        for (var a = 0; a < 4; a++)
        {
            if (_p < 0 && _used[a] == 1 && _cap[a] > 1 && _key[a] == _k) { _p = a; }
        }
        for (var b = 0; b < 4; b++)
        {
            if (_p < 0 && _used[b] == 0 && _cap[b] > 0) { _p = b; }
        }
        for (var c = 0; c < 4; c++)
        {
            if (_p < 0 && _used[c] < _cap[c]) { _p = c; _conf[i] = true; }
        }
        if (_p < 0) { continue; }       // (more sprite actors than sprites: actors_on_disk prevents it)
        if (_used[_p] == 0)
        {
            _key[_p] = _k;
            _owner[_p] = i;
        }
        _chan[i] = _p * 2 + _used[_p];
        _used[_p] += 1;
    }
    return { chan : _chan, conflict : _conf, owner : _owner };
}

/// actors_alloc_channels' plan: colour sets (first seen first). While they need more pairs than
/// there are, the two sets with an odd number of actors whose colours are closest
/// (actor_cols_dist) share (the second is shown in the first's colours). Then the sets in order
/// of how many actors they have, most first (a tie keeps cast order), take empty whole pairs two
/// actors at a time; one left over takes the single sprite if it is free, else an empty pair.
/// Actors still without a pair share any pair with room. Same arguments and result as
/// actors_alloc_greedy.
function actors_alloc_planned(_na, _bob, _keys, _cap)
{
    var _chan = array_create(_na, -1);
    var _conf = array_create(_na, false);
    var _used = [0, 0, 0, 0];
    var _owner = [-1, -1, -1, -1];
    var _sets = [];                      // { key, acts[] } in the order the colours first appear
    for (var i = 0; i < _na; i++)
    {
        if (_bob[i]) { continue; }
        var _found = -1;
        for (var s = 0; s < array_length(_sets); s++)
        {
            if (_found < 0 && _sets[s].key == _keys[i]) { _found = s; }
        }
        if (_found < 0)
        {
            array_push(_sets, { key : _keys[i], acts : [] });
            _found = array_length(_sets) - 1;
        }
        array_push(_sets[_found].acts, i);
    }
    var _c2 = 0;                         // whole pairs and single sprites there are
    var _c1 = 0;
    for (var p = 0; p < 4; p++)
    {
        if (_cap[p] == 2) { _c2 += 1; }
        else if (_cap[p] == 1) { _c1 += 1; }
    }
    while (true)
    {
        var _whole = 0;
        var _odd = 0;
        for (var s1 = 0; s1 < array_length(_sets); s1++)
        {
            var _n = array_length(_sets[s1].acts);
            _whole += _n div 2;
            _odd += _n mod 2;
        }
        if (_whole <= _c2 && _whole + _odd <= _c2 + _c1) { break; }
        var _ba = -1;                    // the closest two sets with an actor over
        var _bb = -1;
        var _bd = -1;
        for (var sa = 0; sa < array_length(_sets); sa++)
        {
            if ((array_length(_sets[sa].acts) mod 2) == 0) { continue; }
            for (var sb = sa + 1; sb < array_length(_sets); sb++)
            {
                if ((array_length(_sets[sb].acts) mod 2) == 0) { continue; }
                var _d = actor_cols_dist(_sets[sa].acts[0], _sets[sb].acts[0]);
                if (_bd < 0 || _d < _bd)
                {
                    _bd = _d;
                    _ba = sa;
                    _bb = sb;
                }
            }
        }
        if (_ba < 0) { break; }          // (cannot happen with 7 or 8 sprite actors)
        for (var m = 0; m < array_length(_sets[_bb].acts); m++) { array_push(_sets[_ba].acts, _sets[_bb].acts[m]); }
        array_delete(_sets, _bb, 1);
    }
    var _order = [];                     // set numbers, most actors first (stable)
    for (var s2 = 0; s2 < array_length(_sets); s2++)
    {
        var _at = array_length(_order);
        for (var o = array_length(_order) - 1; o >= 0; o--)
        {
            if (array_length(_sets[_order[o]].acts) < array_length(_sets[s2].acts)) { _at = o; }
        }
        array_insert(_order, _at, s2);
    }
    for (var n = 0; n < array_length(_order); n++)
    {
        var _acts = _sets[_order[n]].acts;
        var _left = array_length(_acts);
        var _ai = 0;
        while (_left > 0)
        {
            var _p = -1;
            if (_left >= 2)
            {
                for (var a = 0; a < 4; a++)
                {
                    if (_p < 0 && _used[a] == 0 && _cap[a] == 2) { _p = a; }
                }
            }
            for (var b = 0; b < 4; b++)
            {
                if (_p < 0 && _used[b] == 0 && _cap[b] == 1) { _p = b; }
            }
            for (var c = 0; c < 4; c++)
            {
                if (_p < 0 && _used[c] == 0 && _cap[c] > 0) { _p = c; }
            }
            if (_p < 0) { break; }       // no empty pair left: the rest share below
            _owner[_p] = _acts[_ai];
            while (_left > 0 && _used[_p] < _cap[_p])
            {
                _chan[_acts[_ai]] = _p * 2 + _used[_p];
                _used[_p] += 1;
                _ai += 1;
                _left -= 1;
            }
        }
    }
    for (var i2 = 0; i2 < _na; i2++)     // actors with no pair of their own colours
    {
        if (_bob[i2] || _chan[i2] >= 0) { continue; }
        for (var d = 0; d < 4; d++)
        {
            if (_chan[i2] < 0 && _used[d] < _cap[d])
            {
                _chan[i2] = d * 2 + _used[d];
                _used[d] += 1;
            }
        }
    }
    for (var i3 = 0; i3 < _na; i3++)     // shown in another set's colours
    {
        if (_bob[i3] || _chan[i3] < 0) { continue; }
        _conf[i3] = (_keys[i3] != _keys[_owner[_chan[i3] div 2]]);
    }
    return { chan : _chan, conflict : _conf, owner : _owner };
}

/// How different actors _a's and _b's sprite colours look: the sum of the squared red, green
/// and blue differences of their 3 colours (0 = the same)
function actor_cols_dist(_a, _b)
{
    var _ca = proj.sprites[proj.actors[_a].sprite].cols;
    var _cb = proj.sprites[proj.actors[_b].sprite].cols;
    var _d = 0;
    for (var k = 0; k < 3; k++)
    {
        var _va = _ca[k];
        var _vb = _cb[k];
        var _dr = ((_va >> 16) & 0xff) - ((_vb >> 16) & 0xff);
        var _dg = ((_va >> 8) & 0xff) - ((_vb >> 8) & 0xff);
        var _db = (_va & 0xff) - (_vb & 0xff);
        _d += _dr * _dr + _dg * _dg + _db * _db;
    }
    return _d;
}

/// The actor whose colours actor _i is shown in (the first on its colour pair), -1 = a BOB
function actor_cols_partner(_alloc, _i)
{
    if (_i < 0 || _i >= array_length(_alloc.chan) || _alloc.chan[_i] < 0) { return -1; }
    return _alloc.owner[_alloc.chan[_i] div 2];
}

/// The actors whose sprites have the same 3 colours as actor _i's (itself first): the ones
/// actor_cols_fix changes, as their sprites share its colours
function actor_cols_same(_i)
{
    var _out = [_i];
    var _k = sprite_colour_key(proj.actors[_i].sprite);
    for (var a = 0; a < array_length(proj.actors); a++)
    {
        if (a != _i && sprite_colour_key(proj.actors[a].sprite) == _k) { array_push(_out, a); }
    }
    return _out;
}

/// Actor _i, shown in its partner's colours (colours shared), takes them for real: every
/// sprite with its 3 colours gets the partner's 3, so it and the actors that share them join
/// the partner's colour pair and the warning goes. With 16-colour sprites about: the 3 of
/// their 15 that it is shown in. True when something changed.
function actor_cols_fix(_alloc, _i)
{
    var _pt = actor_cols_partner(_alloc, _i);
    if (_pt < 0 || !_alloc.conflict[_i] || _alloc.att[_i]) { return false; }
    if (_pt == _i && array_length(_alloc.pal16) == 0) { return false; }
    var _to = _alloc.pair_cols[_alloc.chan[_i] div 2];
    var _k = sprite_colour_key(proj.actors[_i].sprite);
    for (var sp = 0; sp < SPR_COUNT; sp++)
    {
        var _used = false;
        for (var a = 0; a < array_length(proj.actors); a++)
        {
            if (proj.actors[a].sprite == sp) { _used = true; }
        }
        if (!_used || sprite_colour_key(sp) != _k) { continue; }
        for (var c = 0; c < 3; c++) { proj.sprites[sp].cols[c] = _to[c]; }
    }
    return true;
}

/// Hover help for actor _i shown in its partner's colours: why, and how to fix it
function actor_cols_why(_alloc, _i)
{
    var _pt = actor_cols_partner(_alloc, _i);
    var _pn = "another actor";
    if (_pt >= 0) { _pn = proj.actors[_pt].name; }
    if (_i < array_length(_alloc.att) && array_length(_alloc.pal16) > 0)
    {
        if (_alloc.att[_i]) { return "Some of its colours are changed: all the 16-colour hardware sprites share one set of 15 colours, and yours use more between them. Give them the same colours on the Sprites page, or draw one as a BOB. On the Amiga it looks just as it does here."; }
        return "Shown in other colours: 16-colour sprites use the hardware sprites' whole palette (15 colours), so the ordinary sprites take 3 of those. On the Amiga it looks just as it does here. Use fewer colours in the 16-colour sprites, draw one as a BOB, or click 'Use the colours shown' (under its settings).";
    }
    var _t = "Shown in " + _pn + "'s colours. The Amiga's hardware sprites come in pairs, and both sprites of a pair show the same 3 colours, so there are only ";
    if (proj.tiles_on || scroll_across(proj)) { _t += "4 colour sets for sprites here (3 pairs and one single sprite)"; }
    else { _t += "4 colour sets for sprites (4 pairs)"; }
    _t += ". Your actors use more, so this one borrows " + _pn + "'s - on the Amiga it looks just as it does here. Select it and click 'Use " + _pn + "'s colours' (under its settings), or give it the same 3 colours as another actor on the Sprites page.";
    return _t;
}

/// The colours actor _i will really have on the Amiga
function actor_shown_cols(_i)
{
    return actor_cols_from(actors_alloc_channels(), _i);
}

/// Draws and runs the Actors page inside (_x1, _y1)-(_x2, _y2), in UI pixels: the cast list with
/// Add / Duplicate / Remove on the left, the stage (backdrop or a screen of the tile world, actors at
/// their start, ground line, platform tops, patrol range) in the middle, and the selected actor's
/// settings on the right. Settings are proj.actors[sel_actor] fields; the disk writer (adam_data_block,
/// scr_adf) turns each into the 68-byte A_* actor record. Sprite channels and BOBs come from
/// actors_alloc_channels, worked out again every frame.
function ws_actors_draw(_x1, _y1, _x2, _y2)
{
    var _lw = 240;
    var _rw = 320;
    var _na = array_length(proj.actors);
    sel_actor = clamp(sel_actor, 0, max(0, _na - 1));
    var _alloc = actors_alloc_channels();
    var _amax = lim_actors();
    var _dplaces = actors_disk_places(proj);    // which actors (and copies) fit on the disk

    // ---------------- cast list ----------------
    // the title counts places on the disk (copies take one each): a tile world takes 7
    var _ctitle = "Cast  (" + string(_na) + " / " + string(_amax) + ")";
    // ("... on the disk)" was cut off at 240 px: 'Cast  (7 / 7 on the di')
    if (proj.tiles_on || _dplaces.used > _na) { _ctitle = "Cast  (disk " + string(_dplaces.used) + " / " + string(_dplaces.lim) + ")"; }
    ui_panel(_x1, _y1, _x1 + _lw, _y2, _ctitle);
    var _ly = _y1 + 54;
    var _rowh = 58;
    var _by = _y2 - 130;        // top of the three buttons under the list (42 apart)
    var _lcontent = _na * _rowh + 8;
    var _loff = ui_scroll_begin("act_list", _x1 + 6, _y1 + 50, _x1 + _lw - 6, _by - 8, _lcontent);
    var _role_short = ["Player", "Bouncer", "Patrol L-R", "Patrol U-D", "Chaser", "Still", "Platform player", "Hopper", "Faller", "Shot", "Flyer", "Option", "Effect"];
    for (var i = 0; i < _na; i++)
    {
        var _ac = proj.actors[i];
        var _ry = _ly + i * _rowh - _loff;
        if (_ry < _y1 - _rowh || _ry > _by) { continue; }
        var _id = "act_slot_" + string(i);
        var _offdisk = (i >= array_length(_dplaces.first) || _dplaces.first[i] < 0);
        var _rhelp = _ac.name + "|Click to select this actor and change its settings on the right.";
        if (_offdisk)
        {
            _rhelp += " NOT ON THE DISK: the disk takes " + string(_dplaces.lim) + " actors (each copy counts as one)";
            if (proj.tiles_on) { _rhelp += " - a tile world uses hardware sprites only"; }
            _rhelp += ". Rules that name it are left out of the game. Remove an actor, or use fewer copies.";
        }
        else if (i < array_length(_alloc.conflict) && _alloc.conflict[i] && array_length(_alloc.pal16) > 0) { _rhelp += " " + actor_cols_why(_alloc, i); }
        else if (i < array_length(_alloc.conflict) && _alloc.conflict[i])
        {
            _rhelp += " COLOURS SHARED: the Amiga's 8 hardware sprites come in 4 pairs, and both sprites of a pair show the same 3 colours. ADAM pairs actors whose sprites use the same 3 colours, but there are more different colour sets than pairs, so this one is shown in its partner's colours (as on the stage). Select it and use the 'Use ... colours' button under its settings, or give it the same 3 colours as another actor";
            if (proj.tiles_on) { _rhelp += " (a tile world has 3 pairs and one single sprite: 4 colour sets for its 7 actors)"; }
            else { _rhelp += ", or make it a BOB (ADAM Pro), which uses the backdrop's colours"; }
            _rhelp += ".";
        }
        var _hot = ui_register(_id, _x1 + 10, _ry, _x1 + _lw - 10, _ry + _rowh - 6, _rhelp);
        var _tgt = 0;
        if (_hot) { _tgt = 1; }
        var _a = ui_anim_to(_id, _tgt);
        if (sel_actor == i)
        {
            ui_rrect(_x1 + 10, _ry, _x1 + _lw - 10, _ry + _rowh - 6, 10, global.TH.accent, global.TH.accent_dark, 0.9);
        }
        else
        {
            ui_rrect(_x1 + 10, _ry, _x1 + _lw - 10, _ry + _rowh - 6, 10, global.TH.btn_hot_top, global.TH.btn_hot_bot, 0.25 + _a * 0.75);
        }
        ui_rrect(_x1 + 16, _ry + 5, _x1 + 50, _ry + _rowh - 11, 6, pal_col(0), pal_col(0), 1);
        var _ts = proj.sprites[clamp(_ac.sprite, 0, SPR_COUNT - 1)];
        var _tsc = min(1, SPR_H / max(_ts.w, _ts.h));
        var _ralpha = 1;
        if (_offdisk) { _ralpha = 0.4; }
        draw_sprite_amiga_cols(_ac.sprite, _x1 + 33 - _ts.w * _tsc / 2, _ry + 7 + (SPR_H - _ts.h * _tsc) / 2, _tsc, actor_cols_from(_alloc, i), _ralpha);
        ui_text(_x1 + 60, _ry + 16, ui_text_fit(_ac.name, global.f_bold, _lw - 84), global.TH.text, fa_left, fa_middle, global.f_bold, _ralpha);
        var _sub = _role_short[clamp(_ac.role, 0, 12)];
        var _subc = global.TH.text_dim;
        if (i < array_length(_alloc.conflict))
        {
            // "Platform player  -  colours shared!" (227 px) never fitted the 160 px here: the warning gets the line
            if (_alloc.conflict[i])
            {
                _sub = "Colours shared!";
                if (array_length(_alloc.pal16) > 0) { _sub = "Colours changed!"; }
                _subc = global.TH.warn;
            }
            if (_alloc.chan[i] < 0 && !proj.tiles_on) { _sub += "  -  BOB"; }
        }
        if (_offdisk)
        {
            _sub = "Not on the disk";
            _subc = global.TH.warn;
        }
        ui_text(_x1 + 60, _ry + 35, ui_text_fit(_sub, global.f_small, _lw - 80), _subc, fa_left, fa_middle, global.f_small, 1);
        if (_hot && ui_pressed)
        {
            sel_actor = i;
            ui_take_click();
        }
    }
    ui_scroll_end("act_list", _x1 + 6, _y1 + 50, _x1 + _lw - 6, _by - 8, _lcontent);
    var _bw = _lw - 32;
    var _st = BTN_ACCENT;
    if (_na >= _amax) { _st = BTN_GHOST; }
    var _addhelp = "Add actor|Adds a new actor, up to " + string(_amax) + ". The first 8 can be hardware sprites; the rest are BOBs, drawn by the blitter. New actors start in the middle of the screen.";
    if (!pro_edition()) { _addhelp += " (ADAM Lite: 12 - the 8 hardware sprites, the rest BOBs; ADAM Pro: up to " + string(ACT_MAX_ALL) + ".)"; }
    if (ui_button("act_add", _x1 + 16, _by, _bw, 34, "Add actor", _addhelp, _st))
    {
        if (_na < _amax)
        {
            undo_mark("actadd" + string(current_time));
            var _n = actor_new("Actor " + string(_na + 1));
            _n.sprite = min(_na, SPR_COUNT - 1);
            if (_na == 0) { _n.role = 0; _n.name = "Player"; }
            array_push(proj.actors, _n);
            sel_actor = _na;
            actor_disk_toast();
        }
        else
        {
            lim_toast("A game has up to " + string(_amax) + " actors", "up to " + string(ACT_MAX_ALL));
        }
    }
    if (ui_button("act_dup", _x1 + 16, _by + 42, _bw, 34, "Duplicate", "Duplicate|Makes a copy of the selected actor, slightly to the side.", BTN_NORMAL))
    {
        if (_na > 0 && _na < _amax)
        {
            undo_mark("actdup" + string(current_time));
            var _cp = struct_overlay(actor_new(""), json_parse(json_stringify(proj.actors[sel_actor])));
            _cp.name = _cp.name + " 2";
            var _cpxm = world_w() - actor_dims(_cp)[0];
            _cp.x = min(_cpxm, _cp.x + 30);
            actor_copies_shift(_cp, 30, _cpxm, world_h() - actor_dims(_cp)[1]);
            array_push(proj.actors, _cp);
            sel_actor = _na;
            actor_disk_toast();
        }
    }
    if (ui_button("act_del", _x1 + 16, _by + 84, _bw, 34, "Remove", "Remove actor|Deletes the selected actor. Rules that used it will point at the first actor instead. You can Undo this.", BTN_DANGER))
    {
        if (_na > 0)
        {
            undo_mark("actdel" + string(current_time));
            actor_remove(sel_actor);
            sel_actor = max(0, sel_actor - 1);
            _na = array_length(proj.actors);
            _alloc = actors_alloc_channels();
        }
    }

    // ---------------- stage ----------------
    var _cx1 = _x1 + _lw + 12;
    var _cx2 = _x2 - _rw - 12;
    ui_panel(_cx1, _y1, _cx2, _y2, "");
    // one 320 x 256 screen, as big as fits (whole numbers from 2x up); _ox / _oy below = the world
    // pixel at the stage's top-left, so screen = _fx + (world x - _ox) * _scale
    var _scale = min((_cx2 - _cx1 - 32) / BD_W, (_y2 - _y1 - 70) / BD_H);
    if (_scale >= 2) { _scale = floor(_scale); }
    var _fw = BD_W * _scale;
    var _fh = BD_H * _scale;
    var _fx = floor((_cx1 + _cx2 - _fw) / 2);
    var _fy = floor((_y1 + _y2 - _fh) / 2) - 10;
    ui_rrect(_fx - 6, _fy - 6, _fx + _fw + 6, _fy + _fh + 6, 10, c_black, c_black, 0.35);
    // tile world: the stage is a screen of the map, round the selected actor
    var _ox = 0;
    var _oy = 0;
    if (proj.tiles_on)
    {
        // the camera follows the selected actor, but stays still while one is dragged
        // (else the stage would slide away under the mouse)
        if (!act_drag && _na > 0)
        {
            var _cxy = actor_copy_xy(proj.actors[sel_actor], 0);
            act_camx = clamp(_cxy[0] + 8 - BD_W div 2, 0, world_w() - BD_W);
            act_camy = clamp(_cxy[1] + 12 - 136, 0, world_h() - BD_H);
        }
        _ox = act_camx;
        _oy = act_camy;
        tile_map_draw(_fx, _fy, _ox, _oy, BD_W, BD_H, _scale);
        // the tiles only set the scene here: dimmed half way to the background colour
        // (colour 0) so the actors stand out; the Tiles page and the game show them in full
        var _bg = pal_col(0);
        draw_set_alpha(0.5);
        draw_rectangle_colour(_fx, _fy, _fx + _fw - 1, _fy + _fh - 1, _bg, _bg, _bg, _bg, false);
        draw_set_alpha(1);
    }
    else
    {
        backdrop_draw(_fx, _fy, _scale);
        terrain_draw(_fx, _fy, _scale);
        _ox = -shmup_xoff();                // a shoot 'em up map: x is across its play area
    }
    // the ground line that walkers, hoppers and fallers stand on; worked out at most every 400 ms
    // (the Backdrop page and Levels page set ground_cache_time to -10000 to force it)
    if (!proj.tiles_on && current_time - ground_cache_time > 400)
    {
        ground_cache = ground_table_cached(proj);
        var _lh = level_heights_shown();
        if (!is_undefined(_lh)) { ground_cache = _lh; }
        ground_cache_time = current_time;
    }
    var _gtab = ground_cache;
    draw_set_alpha(0.55);
    for (var gl = 0; gl < BD_W - 1 && !proj.tiles_on; gl++)
    {
        if (_gtab[gl] < 256 && _gtab[gl + 1] < 256 && (gl div 3) mod 2 == 0)
        {
            draw_line_width_colour(_fx + gl * _scale, _fy + _gtab[gl] * _scale, _fx + (gl + 1) * _scale, _fy + _gtab[gl + 1] * _scale, 2, global.TH.warn, global.TH.warn);
        }
    }
    draw_set_alpha(1);
    var _sxo = shmup_xoff();                // a shoot 'em up map: the sides outside the play area
    if (_sxo > 0)
    {
        draw_set_alpha(0.55);
        draw_rectangle_colour(_fx, _fy, _fx + _sxo * _scale - 1, _fy + _fh - 1, c_black, c_black, c_black, c_black, false);
        draw_rectangle_colour(_fx + _fw - _sxo * _scale, _fy, _fx + _fw - 1, _fy + _fh - 1, c_black, c_black, c_black, c_black, false);
        draw_set_alpha(1);
    }
    if (grid_on)
    {
        ui_scissor(_fx, _fy, _fw, _fh);
        grid_draw(_fx, _fy, _ox, _oy, BD_W, BD_H, _scale, grid_size, 0.12);
        ui_scissor_reset();
    }

    var _sthelp = "Stage|Drag actors to set where they start. Hidden actors are drawn faded.";
    if (proj.tiles_on) { _sthelp = "Stage|A screen of the tile world round the selected actor: drag actors to set where they start. To place them anywhere on the map, use the Map on the Tiles page."; }
    ui_register("act_stage", _fx, _fy, _fx + _fw, _fy + _fh, _sthelp);
    // which actor is under the mouse: searched from actor 0 up, first hit wins. Actors are
    // drawn highest number first (actor 0 in front), so where two overlap this picks the
    // one in front, as on the Amiga.
    var _hover = -1;
    var _hover_k = 0;            // which of its places: 0 the actor, k its copy k
    if (ui_hit(_fx, _fy, _fx + _fw, _fy + _fh))
    {
        for (var h = 0; h < _na && _hover < 0; h++)
        {
            if (!actor_on_place_level(proj.actors[h])) { continue; }
            var _hd = actor_dims(proj.actors[h]);
            for (var hk = 0; hk < actor_place_count(proj.actors[h]); hk++)
            {
                var _hxy = actor_copy_xy(proj.actors[h], hk);
                var _hx = _fx + (_hxy[0] - _ox) * _scale;
                var _hy = _fy + (_hxy[1] - _oy) * _scale;
                if (point_in_rectangle(ui_mx, ui_my, _hx, _hy, _hx + _hd[0] * _scale, _hy + _hd[1] * _scale))
                {
                    _hover = h;
                    _hover_k = hk;
                    break;
                }
            }
        }
    }
    if (_hover >= 0 && ui_pressed)
    {
        sel_actor = _hover;
        act_drag = true;
        act_drag_copy = _hover_k;
        var _gxy = actor_copy_xy(proj.actors[_hover], _hover_k);
        act_drag_dx = ui_mx - (_fx + (_gxy[0] - _ox) * _scale);
        act_drag_dy = ui_my - (_fy + (_gxy[1] - _oy) * _scale);
        undo_mark("actdrag" + string(current_time));
        grid_drag_start();
        ui_take_click();
    }
    if (!ui_held) { act_drag = false; }
    // dragging: keep the grab offset, snap to the grid (grid_snap), clamp so the whole
    // actor stays in the world
    if (act_drag && _na > 0 && grid_drag_live())
    {
        var _ad = proj.actors[sel_actor];
        var _dd = actor_dims(_ad);
        if (act_drag_copy >= actor_place_count(_ad)) { act_drag_copy = 0; }
        actor_copy_set(_ad, act_drag_copy, clamp(grid_snap(round((ui_mx - act_drag_dx - _fx) / _scale) + _ox), 0, world_w() - _dd[0]), clamp(grid_snap(round((ui_my - act_drag_dy - _fy) / _scale) + _oy), 0, world_h() - _dd[1]));
        proj_dirty = true;
    }
    // draw back to front: lower channels are in front on the Amiga. Clipped to the stage, so
    // an actor partly off it does not spill over the panel round it.
    ui_scissor(_fx, _fy, _fw, _fh);
    for (var d = _na - 1; d >= 0; d--)
    {
        var _ac2 = proj.actors[d];
        if (!actor_on_place_level(_ac2)) { continue; }
        var _a2xy = actor_copy_xy(_ac2, 0);
        var _dx = _fx + (_a2xy[0] - _ox) * _scale;
        var _dy = _fy + (_a2xy[1] - _oy) * _scale;
        var _dd2 = actor_dims(_ac2);
        var _alpha = 1;
        if (!_ac2.visible) { _alpha = 0.4; }
        var _frame_spr = actor_preview_sprite(_ac2);
        for (var dk = actor_place_count(_ac2) - 1; dk >= 1; dk--)
        {
            // its copies placed on the map, each with its number
            var _kxy = actor_copy_xy(_ac2, dk);
            var _kx = _fx + (_kxy[0] - _ox) * _scale;
            var _ky = _fy + (_kxy[1] - _oy) * _scale;
            draw_sprite_amiga_cols(_frame_spr, _kx, _ky, _scale, actor_cols_from(_alloc, d), _alpha);
            ui_text(_kx + 2, _ky + 1, string(dk + 1), c_white, fa_left, fa_top, global.f_small, 0.8);
        }
        if (_dx < _fx - _dd2[0] * _scale || _dy < _fy - _dd2[1] * _scale || _dx > _fx + _fw || _dy > _fy + _fh) { continue; }
        draw_sprite_amiga_cols(_frame_spr, _dx, _dy, _scale, actor_cols_from(_alloc, d), _alpha);
        if (_ac2.column && !proj.tiles_on)
        {
            // a column: its last drawn row goes on down to the bottom of the screen
            var _cb = sprite_bottom(_frame_spr) + 1;
            var _cfl = col_floor();
            if (_a2xy[1] + _cb > _cfl)
            {
                // a tall picture: cut off at the floor (redrawn over by the backdrop strip below it)
                _cb = max(0, _cfl - _a2xy[1]);
            }
            var _crows = _cfl - (_a2xy[1] + _cb);
            if (_crows > 0) { draw_sprite_column_cols(_frame_spr, max(0, sprite_bottom(_frame_spr)), _dx, _dy + _cb * _scale, _scale, _crows, actor_cols_from(_alloc, d), _alpha); }
        }
    }
    // platforms: their tops (what is stood on) in a bright line
    for (var pq = 0; pq < _na; pq++)
    {
        var _pa = proj.actors[pq];
        if (!(_pa.stand_on || _pa.solid) || _pa.role == 0 || _pa.role == 6 || _pa.role == 9) { continue; }
        if (!actor_on_place_level(_pa)) { continue; }
        var _pd = actor_dims(_pa);
        var _paxy = actor_copy_xy(_pa, 0);
        var _ptx = _fx + (_paxy[0] - _ox) * _scale;
        var _pty = _fy + (_paxy[1] + sprite_top(_pa.sprite) - _oy) * _scale;
        draw_set_alpha(0.85);
        draw_line_width_colour(_ptx, _pty - 1, _ptx + _pd[0] * _scale, _pty - 1, 2, global.TH.accent2, global.TH.accent2);
        draw_set_alpha(1);
    }
    // the selected patroller: where it goes (ghosts at both ends, joined by a dotted line)
    if (_na > 0)
    {
        var _sa = proj.actors[sel_actor];
        var _saxy = actor_copy_xy(_sa, 0);
        if (_sa.role >= 1 && _sa.role <= 3 && actor_on_place_level(_sa))
        {
            var _sd = actor_dims(_sa);
            var _sdiag = (_sa.diagonal && (_sa.role == 2 || _sa.role == 3));
            for (var ax = 0; ax < 2; ax++)
            {
                var _across = (ax == 0);
                if (_sdiag)
                {
                    // one sloping line: the ends of its diagonal (act_diag_ends)
                    if (!_across) { continue; }
                    var _de = act_diag_ends(_sa);
                    var _da = _fx + (_de[0] - _ox) * _scale;
                    var _db = _fy + (_de[1] - _oy) * _scale;
                    var _dc = _fx + (_de[2] - _ox) * _scale;
                    var _dd = _fy + (_de[3] - _oy) * _scale;
                    ui_dotted_line(_da + _sd[0] * _scale / 2, _db + _sd[1] * _scale / 2, _dc + _sd[0] * _scale / 2, _dd + _sd[1] * _scale / 2, global.TH.accent, 0.8, 6);
                    ui_rrect_line(_da, _db, _da + _sd[0] * _scale, _db + _sd[1] * _scale, 4, global.TH.accent, 0.45, 1);
                    ui_rrect_line(_dc, _dd, _dc + _sd[0] * _scale, _dd + _sd[1] * _scale, 4, global.TH.accent, 0.45, 1);
                    continue;
                }
                if (_across && _sa.role == 3) { continue; }
                if (!_across && _sa.role == 2) { continue; }
                var _rg = act_patrol_range(_sa, _across);
                var _x0 = _saxy[0];
                var _y0 = _saxy[1];
                var _x1r = _saxy[0];
                var _y1r = _saxy[1];
                if (_across) { _x0 = _rg[0]; _x1r = _rg[1]; }
                else { _y0 = _rg[0]; _y1r = _rg[1]; }
                var _ga = _fx + (_x0 - _ox) * _scale;
                var _gb = _fy + (_y0 - _oy) * _scale;
                var _gc = _fx + (_x1r - _ox) * _scale;
                var _gd = _fy + (_y1r - _oy) * _scale;
                ui_dotted_line(_ga + _sd[0] * _scale / 2, _gb + _sd[1] * _scale / 2, _gc + _sd[0] * _scale / 2, _gd + _sd[1] * _scale / 2, global.TH.accent, 0.8, 6);
                ui_rrect_line(_ga, _gb, _ga + _sd[0] * _scale, _gb + _sd[1] * _scale, 4, global.TH.accent, 0.45, 1);
                ui_rrect_line(_gc, _gd, _gc + _sd[0] * _scale, _gd + _sd[1] * _scale, 4, global.TH.accent, 0.45, 1);
            }
        }
    }
    ui_scissor_reset();
    // selection box and name over the selected actor, a thin box (and hover help) on the hovered one
    for (var d2 = 0; d2 < _na; d2++)
    {
        var _ac3 = proj.actors[d2];
        if (!actor_on_place_level(_ac3)) { continue; }
        var _a3xy = actor_copy_xy(_ac3, 0);
        var _ex = _fx + (_a3xy[0] - _ox) * _scale;
        var _ey = _fy + (_a3xy[1] - _oy) * _scale;
        var _ed = actor_dims(_ac3);
        if (_ex < _fx - _ed[0] * _scale || _ey < _fy - _ed[1] * _scale || _ex > _fx + _fw || _ey > _fy + _fh) { continue; }
        if (d2 == sel_actor)
        {
            for (var ek = 1; ek < actor_place_count(_ac3); ek++)
            {
                // its copies: a thinner box round each
                var _exy = actor_copy_xy(_ac3, ek);
                var _kex = _fx + (_exy[0] - _ox) * _scale;
                var _key = _fy + (_exy[1] - _oy) * _scale;
                if (_kex < _fx || _key < _fy || _kex + _ed[0] * _scale > _fx + _fw || _key + _ed[1] * _scale > _fy + _fh) { continue; }
                ui_rrect_line(_kex - 3, _key - 3, _kex + _ed[0] * _scale + 3, _key + _ed[1] * _scale + 3, 6, global.TH.accent, 0.7, 1);
            }
            ui_rrect_line(_ex - 4, _ey - 4, _ex + _ed[0] * _scale + 4, _ey + _ed[1] * _scale + 4, 6, global.TH.accent, 1, 2);
            // its collision box (what touches, walls and platforms use), dotted
            var _hb = actor_hitbox(_ac3);
            var _hx0 = _ex + _hb[0] * _scale;
            var _hy0 = _ey + _hb[1] * _scale;
            var _hx1 = _ex + (_hb[2] + 1) * _scale;
            var _hy1 = _ey + (_hb[3] + 1) * _scale;
            ui_dotted_line(_hx0, _hy0, _hx1, _hy0, c_white, 0.8, 4);
            ui_dotted_line(_hx1, _hy0, _hx1, _hy1, c_white, 0.8, 4);
            ui_dotted_line(_hx1, _hy1, _hx0, _hy1, c_white, 0.8, 4);
            ui_dotted_line(_hx0, _hy1, _hx0, _hy0, c_white, 0.8, 4);
            ui_text(_ex, _ey - 8, _ac3.name, c_white, fa_left, fa_bottom, global.f_small, 1);
        }
        else
        {
            if (d2 == _hover)
            {
                ui_rrect_line(_ex - 3, _ey - 3, _ex + _ed[0] * _scale + 3, _ey + _ed[1] * _scale + 3, 6, c_white, 0.7, 1);
                ui_help_title = _ac3.name;
                ui_help_body = "Drag to move where this actor starts.";
                if (_hover_k > 0) { ui_help_title = _ac3.name + " (copy " + string(_hover_k + 1) + ")"; }
            }
        }
        if (d2 < array_length(_alloc.conflict) && _alloc.conflict[d2])
        {
            // shown in another actor's colours: a warning badge on its top right corner, and why
            var _wbx = min(_ex + _ed[0] * _scale, _fx + _fw - 9);
            var _wby = max(_ey, _fy + 9);
            draw_circle_colour(_wbx, _wby, 8, global.TH.warn, global.TH.warn, false);
            ui_text(_wbx, _wby, "!", c_black, fa_center, fa_middle, global.f_bold, 1);
            if (d2 == _hover || ui_hit(_wbx - 9, _wby - 9, _wbx + 9, _wby + 9))
            {
                ui_help_title = _ac3.name + " - colours shared";
                ui_help_body = actor_cols_why(_alloc, d2);
            }
        }
    }
    if (act_drag && _na > 0)
    {
        var _ag = proj.actors[sel_actor];
        var _agd = actor_dims(_ag);
        var _agxy = actor_copy_xy(_ag, act_drag_copy);
        var _gx = _fx + (_agxy[0] - _ox + _agd[0] div 2) * _scale;
        var _gy = _fy + (_agxy[1] - _oy + _agd[1] div 2) * _scale;
        ui_dotted_line(_fx, _gy, _fx + _fw, _gy, global.TH.warn, 0.7, 5);
        ui_dotted_line(_gx, _fy, _gx, _fy + _fh, global.TH.warn, 0.7, 5);
        var _txt = "X " + string(_agxy[0]) + "   Y " + string(_agxy[1]);
        draw_set_font(global.f_small);
        var _tw = ui_sw(_txt) + 20;
        ui_rrect(_gx + 14, _gy + 14, _gx + 14 + _tw, _gy + 38, 10, global.TH.btn_top, global.TH.btn_bot, 0.95);
        ui_text(_gx + 24, _gy + 26, _txt, global.TH.warn, fa_left, fa_middle, global.f_small, 1);
    }
    // under the stage: the grid at the right, 'Places on level' (or a hint) to its left
    var _gcw = grid_controls_w();
    var _gcx = _fx + _fw - _gcw;
    grid_controls("act_grid", _gcx, _fy + _fh + 10, "stage");
    var _nlv = 0;
    if (proj.levels_on) { _nlv = min(LEVEL_MAX, array_length(proj.levels)); }
    if (_nlv >= 2)
    {
        // which level's places the stage shows: each actor can start somewhere else on each level
        var _plv = place_level();
        var _rowy = _fy + _fh + 10;
        var _rbw = 150;
        var _rw0 = 120 + 8 + 110 + 12 + _rbw;
        var _rx = max(_fx, min(floor((_cx1 + _cx2 - _rw0) / 2), _gcx - 16 - _rw0));
        ui_text(_rx, _rowy + 15, "Places on level", global.TH.text_dim, fa_left, fa_middle, global.f_small, 1);
        var _nplv = ui_stepper("act_plvl", _rx + 128, _rowy, 110, _plv + 1, 1, _nlv, "Places on level|The stage shows where actors start on this level, and only the actors on it. Drag one here on level 2 or later and it starts there on this level only - level 1 and the other levels keep their places. An actor you have not moved on a level starts where it does on level 1. (In a tile world this also picks the map shown: Tiles page 'Map for'.)") - 1;
        if (_nplv != _plv) { place_level_set(_nplv); }
        if (_na > 0)
        {
            var _sel = proj.actors[sel_actor];
            var _bx = _rx + 128 + 110 + 12;
            if (actor_lvl_own(_sel, _plv))
            {
                if (ui_button("act_plvl1", _bx, _rowy, _rbw, 30, "Same as level 1", "Same as level 1|" + _sel.name + " starts on level " + string(_plv + 1) + " where it starts on level 1 again (its own place here goes). You can Undo this.", BTN_GHOST))
                {
                    undo_mark("actplvl1" + string(current_time));
                    actor_lvl_reset(_sel, _plv);
                    proj_dirty = true;
                }
            }
            else if (_plv > 0)
            {
                ui_text(_bx, _rowy + 15, "(" + _sel.name + ": as level 1)", global.TH.text_faint, fa_left, fa_middle, global.f_small, 1);
            }
        }
    }
    else
    {
        ui_text((_fx + _gcx - 16) / 2, _fy + _fh + 25, ui_text_fit("Drag actors to place them. Behaviour, speed and picture are on the right.", global.f_small, _gcx - 16 - _fx), global.TH.text_faint, fa_center, fa_middle, global.f_small, 1);
    }

    // ---------------- properties ----------------
    var _px = _x2 - _rw;
    ui_panel(_px, _y1, _x2, _y2, "Actor settings");
    var _fx2 = _px + 20;
    var _fw2 = _rw - 40;
    if (_na == 0)
    {
        ui_text_wrap(_fx2, _y1 + 60, "No actors yet. Press 'Add actor' to create your player. The first actor you add is set up as the player for you.", global.TH.text_dim, _fw2, global.f_body, 1);
        return;
    }
    var _s = proj.actors[sel_actor];
    // scrolls when the window is too short for every setting (last frame's height, kept in ui_scroll)
    var _sy1 = _y1 + 46;
    var _sy2 = _y2 - 6;
    var _sh = ds_map_find_value(ui_scroll, "act_props_h");
    if (is_undefined(_sh)) { _sh = 0; }
    var _soff = ui_scroll_begin("act_props", _px + 4, _sy1, _x2 - 4, _sy2, _sh);
    var _y = _y1 + 56 - _soff;
    ui_heading(_fx2, _y, "Name");
    set_val(_s, "name", ui_textfield("act_name", _fx2, _y + 18, _fw2, 32, _s.name, 20, "Actor name|Used in the Logic page so your rules read nicely, e.g. 'Hero touches Ghost'."), "actname");
    _y += 62;
    ui_heading(_fx2, _y, "Sprite");
    set_val(_s, "sprite", ui_dropdown("act_sprite", _fx2, _y + 18, _fw2, 32, sprite_names(), _s.sprite, "Sprite|Which picture this actor uses. Draw them on the Sprites page. The picture's colours come with it."), "actsprite");
    _y += 62;
    ui_heading(_fx2, _y, "Behaviour");
    set_val(_s, "role", ui_dropdown("act_role", _fx2, _y + 18, _fw2, 32, global.ROLE_NAMES, _s.role, "Behaviour|How this actor moves on its own. Pick 'Player' for the one the joystick controls."), "actrole");
    _y += 58;
    var _rdesc = [
        "Moves with a joystick in port 2. Stops at the edges of the screen.",
        "Moves diagonally and bounces off every edge like a ball.",
        "Moves left and right, turning around at the screen edges - or after the distance set under Patrols.",
        "Moves up and down, turning around at the top and bottom - or after the distance set under Patrols. With 'Can be stood on' it is a lift.",
        "Always heads towards the player. Speed 1 is gentle, 3 is scary!",
        "Stays where you put it. Great for pickups, doors and goals.",
        "Walks left and right on the ground and jumps with fire (or up). Follows the hills - set your ground colours on the Backdrop page.",
        "Hops along the ground on its own: it squats, springs up and drifts left or right in the air. Jump over it or run under it. Give it a second sprite and that one is shown while it squats.",
        "Falls until it lands on the ground, then stays there. Use 'Move actor to another actor' to drop it from a cloud.",
        "A laser, bullet or bomb. Hidden until a rule with DO 'Shoot' fires it from another actor, then it flies straight at its speed and vanishes when it hits something or leaves the screen. For rapid fire, add a few shots in a row with the same picture: the rule uses the next free one. Score hits with WHEN 'Thrown or shot actor hits'.",
        "A shoot 'em up enemy. It flies in from an edge of the screen and crosses it in a pattern: straight, a wave, a zigzag, drifting at the player, moving with the scenery (a gun turret on the ground) or coming in and staying (a boss). Place a few in a row and they fly in as a formation. Hidden flyers wait until a rule shows them.",
        "A multiple (Gradius style): it follows the player's trail and fires a shot of its own every time the player shoots. Hidden until DO 'Power up the player' with 'Add an option'. Give it a shot actor in the rule that shoots: the option fires the next free one.",
        "An explosion, sparkle or puff of smoke. Hidden until DO 'Set off an effect' places it on an actor; it plays its Idle animation once (make it on the Animate page) and vanishes, drifting with the scenery. Add a few with the same picture for many explosions at once."
    ];
    var _desc = _rdesc[clamp(_s.role, 0, 12)];
    draw_set_font(global.f_small);
    var _dh = max(50, ceil(ui_sh_ext(_desc, _fw2 - 20)) + 14);
    ui_rrect(_fx2, _y, _fx2 + _fw2, _y + _dh, 8, global.TH.inset_top, global.TH.inset_bot, 0.8);
    ui_text_wrap(_fx2 + 10, _y + 7, _desc, global.TH.text_dim, _fw2 - 20, global.f_small, 1);
    _y += _dh + 12;
    var _half = floor((_fw2 - 12) / 2);
    // (on the level the stage shows: level 2 or later can have a speed of its own, as places do)
    var _splv = place_level();
    var _sphead = "Speed";
    if (_splv > 0) { _sphead = "Speed (level " + string(_splv + 1) + ")"; }
    ui_heading(_fx2, _y, _sphead);
    var _sptip = "Speed|Pixels moved every frame (50 frames per second). 1 is slow, 8 is very fast.";
    if (proj.levels_on && array_length(proj.levels) >= 2)
    {
        _sptip += " This is the speed on the level the stage shows ('Places on level' under it): set it on level 2 or later and that level has a speed of its own. Set it back to level 1's speed and it goes at level 1's speed again.";
    }
    var _nspd = ui_stepper("act_speed", _fx2, _y + 18, _half, actor_lvl_speed(_s, _splv), 1, 8, _sptip);
    if (_nspd != actor_lvl_speed(_s, _splv))
    {
        undo_mark("actspeed");
        actor_lvl_speed_set(_s, _splv, _nspd);
        proj_dirty = true;
    }
    ui_heading(_fx2 + _half + 12, _y, "Visible at start");
    set_val(_s, "visible", ui_toggle("act_vis", _fx2 + _half + 12, _y + 22, "Shown", _s.visible, "Visible at start|Hidden actors can be shown later with the 'Show actor' action in Logic."), "actvis");
    _y += 62;
    if (_s.role == 6)
    {
        ui_heading(_fx2, _y, "Jump strength");
        set_val(_s, "jump_strength", ui_stepper("act_jump", _fx2, _y + 18, _half, _s.jump_strength, 1, 15, "Jump strength|How high the platform player jumps. 1 is lowest, 5 is the usual jump, and 15 is highest."), "actjump");
        ui_heading(_fx2 + _half + 12, _y, "Jumps with");
        set_val(_s, "jump_btn", ui_dropdown("act_jumpbtn", _fx2 + _half + 12, _y + 18, _half, 32, ["Fire", "Button 2"], _s.jump_btn, "Jumps with|Up always jumps too. Fire: one button does everything. Button 2: the joystick's second button jumps, so fire is free for shooting, a sword or digging. Button 2 is the blue button of a CD32 pad, or X and Return on the keyboard (change them on the Build page, Keys). Players with a one-button joystick can still jump with up."), "actjumpbtn");
        _y += 62;
    }
    // a diagonal patrol uses both start directions: they pick which diagonal it moves along
    var _diag = (_s.diagonal && (_s.role == 2 || _s.role == 3));
    if (_s.role == 2 || _s.role == 3)
    {
        set_val(_s, "diagonal", ui_toggle("act_diag", _fx2, _y, "Diagonal", _s.diagonal, "Diagonal|Moves at 45 degrees - across and up or down at the same time - back and forth along one line. 'Starts moving left' and 'Starts moving up' pick which diagonal. It turns round after its patrol distance (measured across), at the top or bottom of the screen, and at walls in a tile world. Can be stood on: a sloping lift."), "actdiag");
        _y += 32;
    }
    if (_s.role == 1 || _s.role == 2 || _diag)
    {
        set_val(_s, "start_left", ui_toggle("act_left", _fx2, _y, "Starts moving left", _s.start_left, "Start direction|Whether this actor starts heading left instead of right."), "actleft");
        _y += 32;
    }
    if (_s.role == 1 || _s.role == 3 || _diag)
    {
        set_val(_s, "start_up", ui_toggle("act_up", _fx2, _y, "Starts moving up", _s.start_up, "Start direction|Whether this actor starts heading up instead of down."), "actup");
        _y += 32;
    }
    if (_s.role >= 1 && _s.role <= 3)
    {
        ui_heading(_fx2, _y, "Patrols (8-pixel steps)");
        set_val(_s, "patrol", ui_stepper("act_patrol", _fx2, _y + 18, _half, _s.patrol, 0, PATROL_MAX, "Patrol distance|How far it goes from where it starts before turning back, in steps of 8 pixels, the way it starts moving (4 = 32 pixels). 0 = right across the screen (or until a wall in a tile world). Hold Shift for steps of 10."), "actpatrol");
        var _ptxt = "edge to edge";
        if (_s.patrol > 0) { _ptxt = string(_s.patrol * 8) + " pixels"; }
        ui_text(_fx2 + _half + 12, _y + 34, _ptxt, global.TH.text_dim, fa_left, fa_middle, global.f_body, 1);
        _y += 62;
        if (!_diag)
        {
            set_val(_s, "ease", ui_toggle("act_ease", _fx2, _y, "Eases in and out", _s.ease, "Eases in and out|It slows down near each end of its patrol and is fastest in the middle, like a swing or a piston on a crank - a rising column is easier to stop at the top or bottom. Its speed is the middle speed."), "actease");
            _y += 32;
        }
    }
    if (_s.role == 9)
    {
        ui_heading(_fx2, _y, "Flies");
        set_val(_s, "aim", ui_dropdown("act_aim", _fx2, _y + 18, _fw2, 32, global.AIM_NAMES, clamp(_s.aim, 0, 6), "Which way it flies|'The way the shooter moves': the player shoots the way the joystick points (or it last moved; a platform player the way it faces). Up / Down / Left / Right: always that way - a rocket's laser goes up. 'At the player': an enemy aims straight at the player. 'Homing missile': it steers at the nearest enemy it can hit (one a WHEN 'Thrown or shot actor hits' rule names) - the player fires as many as DO 'Power up the player' with 'Homing missiles' gave it (none to start with); give it 8-direction animations so it turns as it flies."), "actaim");
        _y += 62;
    }
    if (_s.role == 10)
    {
        ui_heading(_fx2, _y, "Flight pattern");
        set_val(_s, "pattern", ui_dropdown("act_pat", _fx2, _y + 18, _fw2, 32, global.PATTERN_NAMES, clamp(_s.pattern, 0, 5), "Flight pattern|Straight: across the screen in a line. Wave: weaves either side of the line it came in on. Zigzag: from side to side, edge to edge. Homing: drifts towards the player. Moves with the scenery: a turret or a gun on the ground (put it on a wall). Comes in and stays: flies in to where you placed it, then patrols across - a boss."), "actpat");
        _y += 62;
        ui_heading(_fx2, _y, "Comes in from");
        set_val(_s, "enter", ui_dropdown("act_enter", _fx2, _y + 18, _half, 32, global.EDGE_NAMES, clamp(_s.enter, 0, 3), "Comes in from|The edge it flies in from, a screen away from where you placed it - so flyers placed in a row keep their formation. A side-scroller's enemies come from the right, a vertical one's from the top."), "actenter");
        set_val(_s, "comeback", ui_toggle("act_comeback", _fx2 + _half + 12, _y + 22, "Comes back", _s.comeback, "Comes back|When it leaves the far edge it flies in again at a new place. Off: it hides until a rule shows it again (waves)."), "actcomeback");
        _y += 62;
    }
    if (_s.role != 0 && _s.role != 6 && _s.role != 9 && _s.role != 11 && _s.role != 12)
    {
        ui_heading(_fx2, _y, "Toughness (hits)");
        set_val(_s, "hits", ui_stepper("act_hits", _fx2, _y + 18, _half, _s.hits, 1, 99, "Toughness|How many shots it takes before WHEN 'Thrown or shot actor hits' fires. Each hit before that flashes it white. 1 for small fry, 40 for a boss."), "acthits");
        _y += 62;
        // a boss: its name and hits on the HUD, music of its own
        set_val(_s, "boss", ui_toggle("act_boss", _fx2, _y, "This is a boss", _s.boss, "This is a boss|While it is on the screen the HUD shows its name and a bar of the hits it has left. The bar goes when it is hidden, or a second after it leaves the view. One boss shows at a time: the first to come on."), "actboss");
        _y += 34;
        if (_s.boss)
        {
            ui_heading(_fx2, _y, "Name on the bar");
            set_val(_s, "boss_name", ui_textfield("act_bossname", _fx2, _y + 18, _fw2, 32, _s.boss_name, BOSS_NAME_LEN, "Name on the bar|Up to " + string(BOSS_NAME_LEN) + " letters. Leave it empty to use the actor's name."), "actbossname");
            _y += 62;
            ui_heading(_fx2, _y, "Boss music");
            var _bsn = ["- keep playing -"];
            var _bsl = logic_song_names();
            for (var bs = 0; bs < array_length(_bsl); bs++) { array_push(_bsn, _bsl[bs]); }
            var _bsi = _s.boss_song + 1;
            if (_bsi >= array_length(_bsn)) { _bsi = 0; }
            var _bsq = ui_dropdown("act_bosssong", _fx2, _y + 18, _fw2, 32, _bsn, _bsi, "Boss music|A song from the Music page that starts with its bar. Another boss with a song changes it, one without keeps it. When no boss is left the level's own song starts again (silence when the level has none), unless a 'Play music' or 'Stop music' rule has changed the music during the fight.");
            if (_bsq != _bsi) { set_val(_s, "boss_song", _bsq - 1, "actbosssong"); }
            _y += 58;
            var _bmsg2 = "Its bar is in the row next to the standard HUD. For a place, colours and a size of its own, use a custom HUD (UI page) with a Boss bar field.";
            var _badd = (proj.ui.on && ui_field_find(proj.ui, UI_F_BOSS) < 0);
            if (proj.ui.on)
            {
                _bmsg2 = "Its bar is in the HUD's Boss bar field (UI page).";
                if (_badd) { _bmsg2 = "Your custom HUD has no Boss bar field yet, so the bar does not show."; }
            }
            draw_set_font(global.f_small);
            var _bmh = ceil(ui_sh_ext(_bmsg2, _fw2 - 4));
            var _bmc = global.TH.text_dim;
            if (_badd) { _bmc = global.TH.warn; }
            ui_text_wrap(_fx2 + 2, _y, _bmsg2, _bmc, _fw2 - 4, global.f_small, 1);
            _y += _bmh + 10;
            if (_badd)
            {
                if (ui_button("act_bossfield", _fx2, _y, _fw2, 32, "Put a Boss bar on the HUD", "Boss bar|Adds the field to your custom HUD, where there is room (one row more when there is none). Move it on the UI page.", BTN_ACCENT)) { boss_field_add(); }
                _y += 42;
            }
        }
    }
    if (_s.role != 0 && _s.role != 6)
    {
        ui_heading(_fx2, _y, "Copies on the disk");
        set_val(_s, "copies", ui_stepper("act_copies", _fx2, _y + 18, _half, _s.copies, 1, COPIES_MAX, "Copies|How many of this actor go on the disk - a pool of shots for rapid fire, a wave of enemies a spawner sends out, explosions that can go off at once. Rules name the actor and mean every copy of it (the one that touched, was hit... is the one the rule changes). Copies after the first start hidden, unless 'Each copy placed on the map' is on. Each copy is an actor on the disk (up to " + string(lim_actors()) + ")."), "actcopies");
        _y += 62;
        if (_s.copies > 1)
        {
            set_val(_s, "copies_placed", ui_toggle("act_cplaced", _fx2, _y, "Each copy placed on the map", _s.copies_placed, "Each copy placed on the map|On: every copy starts shown, in a place of its own - drag the copies on the stage or on the Tiles page map (they are numbered). Ten gems or a row of spikes from one actor, and one rule 'WHEN Player touches Gem' works for every gem (the one touched is the one hidden). Off: copies start hidden and wait for a spawner, a Shoot or a Spawn rule."), "actcplaced");
            _y += 34;
        }
    }
    if (_s.role != 0 && _s.role != 6 && _s.role != 9 && _s.role != 11 && _s.role != 12)
    {
        // it fires by itself: which shot, how, how often
        ui_heading(_fx2, _y, "Fires by itself");
        var _fids = [-1];
        var _fnames = ["(no - only rules make it fire)"];
        for (var fa = 0; fa < _na; fa++)
        {
            if (proj.actors[fa].role == 9 || fa == _s.fire)
            {
                array_push(_fids, fa);
                array_push(_fnames, proj.actors[fa].name);
            }
        }
        var _fcur = 0;
        for (var fq = 0; fq < array_length(_fids); fq++)
        {
            if (_fids[fq] == _s.fire) { _fcur = fq; }
        }
        var _fsel = ui_dropdown("act_fire", _fx2, _y + 18, _fw2, 32, _fnames, _fcur, "Fires by itself|While it is on the screen it fires this Shot actor every so often - no rule needed. Give the shot Copies so several can fly at once, and make WHEN 'Thrown or shot actor hits' rules for when it hits the player.");
        set_val(_s, "fire", _fids[_fsel], "actfire");
        _y += 58;
        if (_s.fire >= 0)
        {
            ui_heading(_fx2, _y, "How it fires");
            set_val(_s, "fire_pat", ui_dropdown("act_fpat", _fx2, _y + 18, _fw2, 32, global.FIRE_PAT_NAMES, clamp(_s.fire_pat, 0, 4), "How it fires|The shot's own aim: the way set on the shot. At the player: straight at the player. Three at the player: a spread of three. Ring of 8: in every direction (a boss). Fan of three: a spread the shot's own way."), "actfpat");
            _y += 58;
            ui_heading(_fx2, _y, "Every (50ths of a second)");
            set_val(_s, "fire_rate", ui_stepper("act_frate", _fx2, _y + 18, _half, _s.fire_rate, 10, 500, "Fire rate|50ths of a second between volleys, give or take a little (50 = once a second). Hold Shift for steps of 10."), "actfrate");
            _y += 62;
        }
    }
    _y += 6;
    // start position in world pixels (written into the actor record); the top limit keeps the whole picture in the world
    var _sd = actor_dims(_s);
    // (on the level the stage shows: level 2 or later gives it a place of its own there)
    var _sxy = actor_copy_xy(_s, 0);
    var _slv = "";
    if (place_level() > 0) { _slv = " (level " + string(place_level() + 1) + ")"; }
    ui_heading(_fx2, _y, "Start X" + _slv);
    var _nsx = ui_stepper("act_x", _fx2, _y + 18, _half, _sxy[0], 0, world_w() - _sd[0], "Start X|Horizontal start position in pixels (0 = left edge, " + string(world_w() - _sd[0]) + " = right edge) on the level the stage shows ('Places on level' under it). Hold Shift for steps of 10.");
    ui_heading(_fx2 + _half + 12, _y, "Start Y");
    var _nsy = ui_stepper("act_y", _fx2 + _half + 12, _y + 18, _half, _sxy[1], 0, world_h() - _sd[1], "Start Y|Vertical start position (0 = top, " + string(world_h() - _sd[1]) + " = bottom) on the level the stage shows. Hold Shift for steps of 10.");
    if (_nsx != _sxy[0] || _nsy != _sxy[1])
    {
        undo_mark("actxy");
        actor_copy_set(_s, 0, _nsx, _nsy);
        proj_dirty = true;
    }
    _y += 66;

    // levels
    if (proj.levels_on)
    {
        ui_heading(_fx2, _y, "Joins on level");
        // (the steppers set a run of levels: they clear 'On levels' ticks with a gap in them)
        if (set_val(_s, "from_level", ui_stepper("act_from", _fx2, _y + 18, _half, _s.from_level, 1, LEVEL_MAX, "Joins on level|The first level this actor appears on - add an extra enemy every level."), "actfrom")) { _s.lvl_mask = 0; }
        if (_s.to_level < _s.from_level) { _s.to_level = _s.from_level; }
        ui_heading(_fx2 + _half + 12, _y, "Leaves after level");
        if (set_val(_s, "to_level", ui_stepper("act_to", _fx2 + _half + 12, _y + 18, _half, _s.to_level, _s.from_level, LEVEL_MAX, "Leaves after level|The last level this actor appears on. Joins on 2 and leaves after 2 = only on level 2, so each level can have actors of its own (a room of its own in a tile world). 10 = it stays to the end."), "actto")) { _s.lvl_mask = 0; }
        _y += 62;
        // On levels: one switch per level, so an actor can skip levels (3, 4 and 6)
        ui_heading(_fx2, _y, "On levels");
        var _nlev = clamp(array_length(proj.levels), 1, LEVEL_MAX);
        var _lbits = actor_lvl_bits(_s) & ((1 << _nlev) - 1);   // (levels the game has)
        // two rows of 5 (ten in one row left '10' too narrow: it showed '1...')
        var _lgap = 6;
        var _lper = 5;
        var _lbw = floor((_fw2 - (_lper - 1) * _lgap) / _lper);
        for (var lv = 0; lv < _nlev; lv++)
        {
            var _lon = ((_lbits >> lv) & 1) == 1;
            var _lst = BTN_GHOST;
            if (_lon) { _lst = BTN_ACCENT; }
            if (ui_button("act_lvl_" + string(lv), _fx2 + (lv mod _lper) * (_lbw + _lgap), _y + 18 + (lv div _lper) * 34, _lbw, 30, string(lv + 1), "On levels|Click a level to put this actor on it or take it off. It can skip levels - only on levels 3, 4 and 6, say. 'Joins on level' and 'Leaves after level' set a run of levels with no gap.", _lst))
            {
                if ((_lbits ^ (1 << lv)) == 0)
                {
                    toast("An actor is on one level at least - remove it on the left instead", 1);
                }
                else
                {
                    undo_mark("actlvls" + string(current_time));
                    actor_lvl_apply(_s, _lbits ^ (1 << lv), _nlev);
                    proj_dirty = true;
                }
            }
        }
        _y += 60 + ((_nlev - 1) div _lper) * 34;
        ui_heading(_fx2, _y, "+1 speed every");
        set_val(_s, "faster_every", ui_stepper("act_fast", _fx2, _y + 18, _half, _s.faster_every, 0, LEVEL_MAX, "Faster on later levels|0 = never. 3 = one step faster on levels 4, 7 and 10."), "actfast");
        _y += 62;
    }

    // animations made on the Animate page replace the two-frame animation
    if (anims_used(_s))
    {
        var _nfr = 0;
        for (var ae = 0; ae < ANIM_COUNT; ae++) { _nfr += array_length(_s.anims[ae].frames); }
        ui_heading(_fx2, _y, "Animation");
        ui_text(_fx2, _y + 26, ui_text_fit(string(_nfr) + " frames on the Animate page", global.f_body, _fw2), global.TH.text_dim, fa_left, fa_middle, global.f_body, 1);
        if (ui_button("act_goanim", _fx2, _y + 42, _fw2, 32, "Open the Animate page", "Animate page|Idle, walk, jump and fall animations (6 frames each in ADAM Lite, 16 in ADAM Pro), for this actor.", BTN_NORMAL))
        {
            ws_set(WS_ANIMATE);
        }
        _y += 84;
    }
    // two-frame animation
    else
    {
        ui_heading(_fx2, _y, "Animation (second frame)");
        var _anames = ["(none - one frame)"];
        var _sn = sprite_names();
        for (var an = 0; an < array_length(_sn); an++) { array_push(_anames, _sn[an]); }
        var _na2 = ui_dropdown("act_anim", _fx2, _y + 18, _fw2, 32, _anames, _s.anim_sprite + 1, "Animation|Pick a second sprite and the actor flips between the two - a walk cycle, flapping wings or a twinkle. Use the same colours as the first frame (copy and paste on the Sprites page, then change a few pixels).") - 1;
        set_val(_s, "anim_sprite", _na2, "actanim");
        _y += 58;
        if (_s.anim_sprite >= 0)
        {
            ui_heading(_fx2, _y, "Frames each");
            set_val(_s, "anim_rate", ui_stepper("act_arate", _fx2, _y + 18, _half, _s.anim_rate, 2, 30, "Animation speed|How many 50ths of a second each frame stays on screen. 6 is a brisk walk, 15 a slow blink."), "actarate");
            _y += 58;
            set_val(_s, "anim_moving", ui_toggle("act_amove", _fx2, _y, "Only when moving", _s.anim_moving, "Only when moving|The actor shows its first frame while standing still - perfect for walk cycles."), "actamove");
            _y += 34;
        }
    }

    // collision box: pixels off the sides and the top of its drawn pixels (dotted on the stage)
    ui_heading(_fx2, _y, "Collision box: trim sides / top");
    set_val(_s, "box_side", ui_stepper("act_boxside", _fx2, _y + 18, _half, _s.box_side, 0, BOX_TRIM_MAX, "Trim sides|Pixels taken off the left and the right of its collision box (the dotted box on the stage). Touches, walls and platforms use the box, so trim arms, hair or a tail that should not count - a fairer game. 0 = every drawn pixel counts."), "actboxside");
    set_val(_s, "box_top", ui_stepper("act_boxtop", _fx2 + _half + 8, _y + 18, _half, _s.box_top, 0, BOX_TRIM_MAX, "Trim top|Pixels taken off the top of its collision box (the dotted box on the stage), e.g. for a hat or ears. The feet always count. On something that can be stood on, this lowers where things stand."), "actboxtop");
    _y += 62;

    // sprite or BOB (ADAM Pro)
    var _boblabel = "Draw as a BOB";
    if (!pro_on()) { _boblabel = "Draw as a BOB  (Pro)"; }
    var _bobv = ui_toggle("act_bob", _fx2, _y, _boblabel, _s.bob && pro_on(), "Draw as a BOB|A BOB (blitter object) is drawn into the backdrop by the Amiga's blitter instead of being a hardware sprite. A 16-colour sprite can be either: as a BOB it takes the backdrop's colours and none of the 8 sprites. BOBs use the nearest backdrop colours and do not take one of the 8 sprites, so a game can have up to 32 actors. Actors after the 8th sprite become BOBs anyway. Part of ADAM Pro.");
    if (_bobv != (_s.bob && pro_on()))
    {
        if (feature_gate("BOBs")) { set_val(_s, "bob", _bobv, "actbob"); }
    }
    _y += 34;
    if (_s.role != 0 && _s.role != 6 && _s.role != 9)
    {
        set_val(_s, "carry", ui_toggle("act_carry", _fx2, _y, "Can be carried", _s.carry, "Can be carried|The player picks it up by touching it and pressing fire - it rides on the player's head - and fire again throws it the way the player faces, in an arc. Make rules with WHEN 'Thrown actor hits actor' (knock out an enemy, break a box) and 'Player picks up actor'. A rock, a barrel, a bomb, a key."), "actcarry");
        _y += 34;
        set_val(_s, "solid", ui_toggle("act_solid", _fx2, _y, "Solid (a wall)", _s.solid, "Solid|A wall, block or locked door: the player (joystick or platform) cannot walk, jump or fall into it - it stops against its side, bumps its head on its bottom and stands on its top. The player stopped against it still touches it, so 'Actor touches actor' rules work (a key opens a door: Hide actor). Hide it and the way is clear. Costs one actor; for many walls use solid tiles in a tile world."), "actsolid");
        _y += 34;
        set_val(_s, "stand_on", ui_toggle("act_standon", _fx2, _y, "Can be stood on (a platform)", _s.stand_on, "Can be stood on|A moving platform: a platform player (and hoppers, fallers and thrown things) landing on its top stands on it and rides along - jump up through it from below. Make it Patrol left-right or Patrol up-down and set how far it patrols for a lift or a ferry. Its top is the top of its drawn pixels, so draw a flat sprite."), "actstandon");
        _y += 34;
        if (!proj.tiles_on)
        {
            set_val(_s, "column", ui_toggle("act_column", _fx2, _y, "Reaches the floor (a column)", _s.column, "Reaches the floor|A pillar, piston or tree trunk: the bottom row of its picture goes on down to the bottom of the screen. The platform player must jump over its side. Always a BOB. Make it Patrol up-down to rise and sink, and 'Can be stood on' to stand on its top. A column that is stopped (DO 'Stop actor where it is') is drawn into the backdrop and costs nothing; moving ones take blitter time, so keep a few moving at once on an A500. For backdrop games with a fixed screen."), "actcolumn");
            _y += 34;
        }
    }
    var _yend = _y;     // bottom of the settings, for the scroll height below

    // hardware sprite channel (read-only: what actors_alloc_channels gave it)
    var _hw = false;
    var _isbob = false;
    if (sel_actor < array_length(_alloc.chan))
    {
        if (_alloc.chan[sel_actor] >= 0) { _hw = true; }
        else { _isbob = true; }
    }
    var _sel16 = (_na > 0 && actor_is16(_s));
    if (_isbob)
    {
        ui_heading(_fx2, _y, "Amiga BOB");
        var _bmsg = "Drawn by the blitter in the nearest backdrop colours (shown on the stage).";
        if (!_s.bob)
        {
            if (spr_is_big(proj.sprites[clamp(_s.sprite, 0, SPR_COUNT - 1)])) { _bmsg = "Its sprite is bigger than a hardware sprite (16 x 24), so this actor is drawn as a BOB by the blitter, in the nearest backdrop colours."; }
            else { _bmsg = "All 8 hardware sprites are taken, so this actor is drawn as a BOB by the blitter, in the nearest backdrop colours."; }
        }
        if (_sel16)
        {
            _bmsg = "16 colours, as a BOB: drawn by the blitter, each colour in the nearest of the backdrop's (shown on the stage). It takes none of the 8 hardware sprites.";
            if (!_s.bob && !_s.column && !spr_is_big(proj.sprites[clamp(_s.sprite, 0, SPR_COUNT - 1)]) && !proj.tiles_on)
            {
                _bmsg = "16 colours: there is no pair of hardware sprites left for it (it needs two joined together), so it is drawn as a BOB, each colour in the nearest of the backdrop's.";
            }
        }
        if (proj.tiles_on) { _bmsg = "Not on the disk: a tile world has 7 hardware sprites and no BOBs, and a 16-colour sprite takes two of them (up to 3 fit)."; }
        draw_set_font(global.f_small);
        var _bh = max(48, ceil(ui_sh_ext(_bmsg, _fw2 - 20)) + 14);
        ui_rrect(_fx2, _y + 18, _fx2 + _fw2, _y + 18 + _bh, 8, global.TH.inset_top, global.TH.inset_bot, 0.8);
        ui_text_wrap(_fx2 + 10, _y + 24, _bmsg, global.TH.text_dim, _fw2 - 20, global.f_small, 1);
        _yend = _y + 18 + _bh;
    }
    if (_hw)
    {
        // the 4 colour pairs: each pair's 3 colours and the actors on it, so the limit can be
        // seen - an actor on a pair whose colours are not its own is in warning colour
        ui_heading(_fx2, _y, "Sprite colour pairs");
        var _single = (proj.tiles_on || scroll_across(proj));
        var _pmsg = "The Amiga's hardware sprites come in pairs, and both sprites of a pair show the same 3 colours: 4 colour sets for all your sprite actors.";
        if (_single) { _pmsg = "The Amiga's hardware sprites come in pairs, and both sprites of a pair show the same 3 colours. Here there are 3 pairs and one single sprite: 4 colour sets for your 7 actors."; }
        if (array_length(_alloc.pal16) > 0)
        {
            var _n16 = 0;
            for (var n6 = 0; n6 < array_length(_alloc.att); n6++)
            {
                if (_alloc.att[n6]) { _n16 += 1; }
            }
            var _m16 = 4;
            if (_single) { _m16 = 3; }
            _pmsg = "A 16-colour sprite is two hardware sprites joined, so it takes a whole pair: " + string(_n16) + " of at most " + string(_m16) + " used. They all share one set of 15 colours, and the other sprites take theirs from it too.";
            if (_sel16) { _pmsg += " Want more of them? 'Draw as a BOB' uses the backdrop's colours and no hardware sprite."; }
        }
        draw_set_font(global.f_small);
        var _pmh = ceil(ui_sh_ext(_pmsg, _fw2 - 4));
        ui_text_wrap(_fx2 + 2, _y + 20, _pmsg, global.TH.text_dim, _fw2 - 4, global.f_small, 1);
        var _py = _y + 26 + _pmh;
        var _selp = _alloc.chan[sel_actor] div 2;
        for (var pr = 0; pr < 4; pr++)
        {
            var _rowh2 = 30;
            var _rx1 = _fx2;
            var _rx2 = _fx2 + _fw2;
            ui_rrect(_rx1, _py, _rx2, _py + _rowh2, 6, global.TH.inset_top, global.TH.inset_bot, 0.8);
            if (pr == _selp) { ui_rrect_line(_rx1, _py, _rx2, _py + _rowh2, 6, global.TH.accent, 1, 2); }
            var _plab = "Pair " + string(pr + 1);
            if (_single && pr == 3) { _plab = "Single"; }
            ui_text(_rx1 + 8, _py + _rowh2 / 2, _plab, global.TH.text_dim, fa_left, fa_middle, global.f_small, 1);
            var _sx = _rx1 + 58;
            if (_alloc.owner[pr] >= 0 && _alloc.att[_alloc.owner[pr]])
            {
                for (var s6 = 0; s6 < SPR16_COLS; s6++)     // the shared 15, two rows
                {
                    var _c6 = amiga_col(_alloc.pal16[s6]);
                    var _x6 = _sx + (s6 mod 8) * 6;
                    var _y6 = _py + 8 + (s6 div 8) * 7;
                    draw_rectangle_colour(_x6, _y6, _x6 + 5, _y6 + 6, _c6, _c6, _c6, _c6, false);
                }
            }
            else if (_alloc.owner[pr] >= 0)
            {
                for (var sc = 0; sc < 3; sc++)
                {
                    var _cc = amiga_col(_alloc.pair_cols[pr][sc]);
                    ui_rrect(_sx + sc * 17, _py + 8, _sx + sc * 17 + 14, _py + 22, 3, _cc, _cc, 1);
                }
            }
            else
            {
                ui_text(_sx, _py + _rowh2 / 2, "empty", global.TH.text_faint, fa_left, fa_middle, global.f_small, 1);
            }
            // the actors on it, the ones in borrowed colours in warning colour
            var _nx = _sx + 58;
            var _nmax = _rx2 - 8;
            var _first = true;
            draw_set_font(global.f_small);
            for (var ai = 0; ai < array_length(_alloc.chan); ai++)
            {
                if (_alloc.chan[ai] < 0 || _alloc.chan[ai] div 2 != pr) { continue; }
                var _nm = proj.actors[ai].name;
                if (!_first) { _nm = ", " + _nm; }
                var _nw = string_width(_nm);
                if (_nx + _nw > _nmax)
                {
                    ui_text(_nx, _py + _rowh2 / 2, "...", global.TH.text_dim, fa_left, fa_middle, global.f_small, 1);
                    break;
                }
                var _ncol = global.TH.text;
                if (_alloc.conflict[ai]) { _ncol = global.TH.warn; }
                ui_text(_nx, _py + _rowh2 / 2, _nm, _ncol, fa_left, fa_middle, global.f_small, 1);
                _nx += _nw;
                _first = false;
            }
            var _ptip = _plab + "|";
            if (_alloc.owner[pr] >= 0 && _alloc.att[_alloc.owner[pr]]) { _ptip += "Both sprites joined into one with 16 colours (15 and see-through)."; }
            else if (_alloc.owner[pr] >= 0 && array_length(_alloc.pal16) > 0) { _ptip += "Its 3 colours, out of the 15 the 16-colour sprites use. Actors in yellow are shown in other colours than their own."; }
            else if (_alloc.owner[pr] >= 0) { _ptip += "Shows " + proj.actors[_alloc.owner[pr]].name + "'s 3 colours. Actors in yellow have other colours of their own, so they are shown in these."; }
            else { _ptip += "No actor on it yet."; }
            ui_register("act_pair" + string(pr), _rx1, _py, _rx2, _py + _rowh2, _ptip);
            _py += _rowh2 + 4;
        }
        _yend = _py;
        if (_alloc.conflict[sel_actor])
        {
            // shown in its partner's colours: say so, and offer to make them its own
            var _pt = actor_cols_partner(_alloc, sel_actor);
            var _ptn = "its partner";
            if (_pt >= 0) { _ptn = proj.actors[_pt].name; }
            var _cmsg = _s.name + " is shown in " + _ptn + "'s colours, as on the stage. That is how it will look on the Amiga.";
            var _blab = "Use " + _ptn + "'s colours";
            if (_alloc.att[sel_actor]) { _cmsg = "The 16-colour sprites use more than 15 colours between them, so some of " + _s.name + "'s are changed, as on the stage. Give them the same colours, or draw one as a BOB."; }
            else if (array_length(_alloc.pal16) > 0)
            {
                _cmsg = _s.name + " is shown in 3 of the 16-colour sprites' colours, as on the stage. That is how it will look on the Amiga.";
                _blab = "Use the colours shown";
            }
            draw_set_font(global.f_small);
            var _cmh = ceil(ui_sh_ext(_cmsg, _fw2 - 4));
            ui_text_wrap(_fx2 + 2, _py + 2, _cmsg, global.TH.warn, _fw2 - 4, global.f_small, 1);
            _py += _cmh + 10;
            if (_pt >= 0 && !_alloc.att[sel_actor])
            {
                var _same = actor_cols_same(sel_actor);
                var _btip = _blab + "|Gives " + _s.name + "'s sprite " + _ptn + "'s 3 colours (what the stage shows now), so it joins " + _ptn + "'s colour pair and the warning goes.";
                if (array_length(_alloc.pal16) > 0) { _btip = _blab + "|Gives " + _s.name + "'s sprite the 3 colours the stage shows now, so the warning goes."; }
                if (array_length(_same) > 1)
                {
                    _btip += " These actors have the same colours, so they change too: ";
                    for (var sm = 1; sm < array_length(_same); sm++)
                    {
                        if (sm > 1) { _btip += ", "; }
                        _btip += proj.actors[_same[sm]].name;
                    }
                    _btip += ".";
                }
                _btip += " You can Undo this.";
                if (ui_button("act_colfix", _fx2, _py, _fw2, 32, ui_text_fit(_blab, global.f_bold, _fw2 - 24), _btip, BTN_NORMAL))
                {
                    undo_mark_full("actcolfix" + string(current_time));
                    actor_cols_fix(_alloc, sel_actor);
                    proj_dirty = true;
                }
                _py += 40;
            }
            _yend = _py;
        }
    }
    // the content height measured this frame, used by ui_scroll_begin next frame
    ds_map_replace(ui_scroll, "act_props_h", _yend + _soff - _sy1 + 12);
    ui_scroll_end("act_props", _px + 4, _sy1, _x2 - 4, _sy2, _sh);
}

/// Where actor _a patrols (engine.s pat_lim): [low end, high end] of its x (_across) or y,
/// from where it starts the way it starts moving; edge to edge when its patrol is 0
function act_patrol_range(_a, _across)
{
    var _d = actor_dims(_a);
    var _axy = actor_copy_xy(_a, 0);    // where it starts on the level the stage shows
    var _start = _axy[0];
    var _back = _a.start_left;
    var _max = world_w() - _d[0];
    if (!_across)
    {
        _start = _axy[1];
        _back = _a.start_up;
        _max = world_h() - _d[1];
    }
    var _min = 0;
    if (!_across && !_a.column)
    {
        var _ha = hud_area();           // (it turns at the HUD's edge)
        _min = _ha[0];
        _max -= 256 - _ha[1];
    }
    var _lo = _min;
    var _hi = _max;
    if (_a.patrol > 0)
    {
        var _dist = _a.patrol * 8;
        if (_back)
        {
            _lo = max(0, _start - _dist);
            _hi = min(_start, _max);
        }
        else
        {
            _lo = _start;
            _hi = min(_start + _dist, _max);
        }
        _lo = max(_lo, _min);
        _hi = max(_hi, _min);
    }
    return [_lo, _hi];
}

/// Where a diagonal patrol goes (engine.s move_actors .diag): [x0, y0, x1, y1], the two
/// ends of its line. Its x range is act_patrol_range across; y follows at 45 degrees
/// (down while going right when start_left = start_up), and the line stops at the top
/// and bottom, where the engine turns it round.
function act_diag_ends(_a)
{
    var _d = actor_dims(_a);
    var _rg = act_patrol_range(_a, true);
    var _ha = hud_area();
    var _ymin = _ha[0];
    var _ymax = world_h() - _d[1] - 256 + _ha[1];
    var _k = -1;
    if (_a.start_left == _a.start_up) { _k = 1; }
    var _out = [];
    var _axy = actor_copy_xy(_a, 0);
    for (var e = 0; e < 2; e++)
    {
        var _ex = _rg[e];
        var _ey = _axy[1] + _k * (_ex - _axy[0]);
        if (_ey < _ymin)
        {
            _ex += _k * (_ymin - _ey);
            _ey = _ymin;
        }
        if (_ey > _ymax)
        {
            _ex -= _k * (_ey - _ymax);
            _ey = _ymax;
        }
        array_push(_out, _ex);
        array_push(_out, _ey);
    }
    return _out;
}

/// Colours for actor _i from an allocation result
function actor_cols_from(_alloc, _i)
{
    if (_i >= array_length(_alloc.chan)) { return proj.sprites[proj.actors[_i].sprite].cols; }
    if (_alloc.chan[_i] < 0)
    {
        if (proj.tiles_on) { return proj.sprites[proj.actors[_i].sprite].cols; }    // no BOBs: it is not on the disk
        return actor_bob_cols(_i);
    }
    if (_alloc.att[_i]) { return _alloc.pal16; }
    return _alloc.pair_cols[_alloc.chan[_i] div 2];
}

/// The backdrop colours a BOB actor's 3 (or 15) sprite colours become (as adam_data_block maps them)
function actor_bob_cols(_i)
{
    var _ncol = 1 << clamp(proj.depth, 1, machine_cur().max_depth);
    var _sc = proj.sprites[clamp(proj.actors[_i].sprite, 0, SPR_COUNT - 1)].cols;
    var _out = [];
    for (var c = 0; c < array_length(_sc); c++)
    {
        array_push(_out, proj.pal[pal_nearest_kept(_sc[c], _ncol)]);
    }
    return _out;
}

/// pal_nearest for the editor's previews, which ask for the same colours every frame: the
/// answers are kept until the backdrop palette, its number of colours or its cycles change
function pal_nearest_kept(_rgb, _ncol)
{
    var _cyk = "";
    for (var i = 0; i < array_length(proj.cycles); i++) { _cyk += string(proj.cycles[i].from) + "-" + string(proj.cycles[i].to) + " "; }
    if (near_ncol != _ncol || near_cyc != _cyk || !array_equals(near_pal, proj.pal))
    {
        near_cyc = _cyk;
        near_ncol = _ncol;
        near_pal = [];
        array_copy(near_pal, 0, proj.pal, 0, array_length(proj.pal));
        ds_map_clear(near_map);
    }
    var _c = near_map[? _rgb];
    if (is_undefined(_c))
    {
        _c = pal_nearest(proj, _rgb, _ncol);
        near_map[? _rgb] = _c;
    }
    return _c;
}

/// An actor's collision box in its sprite's pixels, [x0, y0, x1, y1]: the box round the drawn
/// pixels of its first picture, less box_side off each side and box_top off the top (as the
/// disk writer makes A_BX0 .. A_BY1)
function actor_hitbox(_ac)
{
    var _s = proj.sprites[clamp(_ac.sprite, 0, SPR_COUNT - 1)];
    var _dd = actor_dims(_ac);
    var _bx0 = 99;
    var _by0 = 99;
    var _bx1 = -1;
    var _by1 = -1;
    for (var qy = 0; qy < _dd[1]; qy++)
    {
        for (var qx = 0; qx < _dd[0]; qx++)
        {
            if (spr_get(_s, qx, qy) != 0)
            {
                _bx0 = min(_bx0, qx);
                _bx1 = max(_bx1, qx);
                _by0 = min(_by0, qy);
                _by1 = max(_by1, qy);
            }
        }
    }
    if (_bx1 < 0) { return [0, 0, _dd[0] - 1, _dd[1] - 1]; }
    var _tsd = min(clamp(_ac.box_side, 0, BOX_TRIM_MAX), max(0, (_bx1 - _bx0 - 1) div 2));
    var _ttp = min(clamp(_ac.box_top, 0, BOX_TRIM_MAX), max(0, _by1 - _by0 - 1));
    return [_bx0 + _tsd, _by0 + _ttp, _bx1 - _tsd, _by1];
}

/// Dev (-adam_shots in.adam outdir -adam_lvtest): checks actors' own places on each level on
/// proj and writes PASS / FAIL lines to _file. proj needs levels on, at least 3 levels, and
/// actor 0 with places of its own on levels 2 and 3 (tools/reference/out/level_places). Runs
/// the functions the stages, Start X / Y and 'Same as level 1' use; proj is put back after.
function lvl_places_selftest(_file)
{
    var _keep = json_stringify(proj);
    var _out = [];
    var _a = proj.actors[0];
    if (!actor_lvl_own(_a, 1) || !actor_lvl_own(_a, 2))
    {
        array_push(_out, "FAIL actor 0 needs places of its own on levels 2 and 3");
        lvt_write(_file, _out);
        return;
    }
    var _b0 = [_a.x, _a.y];
    var _l2 = [_a.lvl_at[1][0].x, _a.lvl_at[1][0].y];
    var _l3 = [_a.lvl_at[2][0].x, _a.lvl_at[2][0].y];
    // which level the stages show
    place_level_set(0);
    var _xy = actor_copy_xy(_a, 0);
    lvt_check(_out, "level 1 shown: place_level() 0", place_level() == 0);
    lvt_check(_out, "level 1: actor 0 at its x / y", _xy[0] == _b0[0] && _xy[1] == _b0[1]);
    place_level_set(1);
    _xy = actor_copy_xy(_a, 0);
    lvt_check(_out, "level 2 shown: place_level() 1", place_level() == 1);
    if (level_maps_on()) { lvt_check(_out, "tile world: Tiles map follows (tmap_lvl 1)", tmap_lvl == 1); }
    else { lvt_check(_out, "Levels page follows (lvl_sel 1)", lvl_sel == 1); }
    lvt_check(_out, "level 2: actor 0 at its level 2 place", _xy[0] == _l2[0] && _xy[1] == _l2[1]);
    place_level_set(2);
    _xy = actor_copy_xy(_a, 0);
    lvt_check(_out, "level 3: actor 0 at its level 3 place", _xy[0] == _l3[0] && _xy[1] == _l3[1]);
    // a drag (or Start X / Y) on level 2 moves only level 2's place
    place_level_set(1);
    actor_copy_set(_a, 0, _l2[0] + 16, _l2[1]);
    lvt_check(_out, "drag on level 2 moves level 2's place", _a.lvl_at[1][0].x == _l2[0] + 16);
    lvt_check(_out, "drag on level 2 keeps level 1's place", _a.x == _b0[0] && _a.y == _b0[1]);
    lvt_check(_out, "drag on level 2 keeps level 3's place", _a.lvl_at[2][0].x == _l3[0] && _a.lvl_at[2][0].y == _l3[1]);
    // an actor with no place of its own on level 2
    var _c = proj.actors[array_length(proj.actors) - 1];
    actor_lvl_reset(_c, 1);
    var _cb = actor_base_xy(_c, 0);
    actor_copy_set(_c, 0, _cb[0], _cb[1]);
    lvt_check(_out, "click without moving: no place of its own", !actor_lvl_own(_c, 1));
    actor_copy_set(_c, 0, _cb[0] + 32, _cb[1]);
    _xy = actor_copy_xy(_c, 0);
    lvt_check(_out, "first move on level 2: a place of its own", actor_lvl_own(_c, 1) && _xy[0] == _cb[0] + 32);
    lvt_check(_out, "first move on level 2: level 1 kept", _c.x == _cb[0] && _c.y == _cb[1]);
    actor_lvl_reset(_c, 1);
    _xy = actor_copy_xy(_c, 0);
    lvt_check(_out, "Same as level 1: back to level 1's place", !actor_lvl_own(_c, 1) && _xy[0] == _cb[0] && _xy[1] == _cb[1]);
    // a drag on level 1 moves level 1's place only
    place_level_set(0);
    actor_copy_set(_a, 0, _b0[0] + 8, _b0[1]);
    lvt_check(_out, "drag on level 1 moves level 1's place", _a.x == _b0[0] + 8);
    lvt_check(_out, "drag on level 1 keeps level 2's place", _a.lvl_at[1][0].x == _l2[0] + 16);
    // the stage shows only the level's actors
    var _f = _c.from_level;
    _c.from_level = 2;
    place_level_set(0);
    var _on1 = actor_on_place_level(_c);
    place_level_set(1);
    var _on2 = actor_on_place_level(_c);
    _c.from_level = _f;
    lvt_check(_out, "an actor joining on level 2 is not on level 1's stage", !_on1 && _on2);
    // 'On levels' switches: a run with no gap stays a range, a gap is kept as bits
    var _kf = [_c.from_level, _c.to_level, _c.lvl_mask];
    actor_lvl_apply(_c, 0x0c, 10);
    lvt_check(_out, "On levels 3, 4: a range 3..4", _c.lvl_mask == 0 && _c.from_level == 3 && _c.to_level == 4);
    actor_lvl_apply(_c, 0x2c, 10);
    lvt_check(_out, "On levels 3, 4, 6: bits", _c.lvl_mask == 0x2c && actor_on_level(_c, 4) && !actor_on_level(_c, 5) && actor_on_level(_c, 6) && !actor_on_level(_c, 7));
    actor_lvl_apply(_c, 0x06, 3);
    lvt_check(_out, "On levels 2, 3 of 3: to the end", _c.lvl_mask == 0 && _c.from_level == 2 && _c.to_level == LEVEL_MAX);
    _c.from_level = _kf[0];
    _c.to_level = _kf[1];
    _c.lvl_mask = _kf[2];
    // the disk: version 26, LG_POS table = each level's place, A_LAST = $8000 | bits
    var _ka = [_a.from_level, _a.to_level, _a.lvl_mask];
    _a.lvl_mask = 0x2c;
    // speed on a level (version 26): level 3 its own, level 2 set to level 1's = not its own
    var _kspd = [_a.speed, _a.lvl_spd];
    _a.lvl_spd = array_create(LEVEL_MAX, 0);
    _a.speed = 2;
    actor_lvl_speed_set(_a, 2, 7);
    actor_lvl_speed_set(_a, 1, 2);
    lvt_check(_out, "speed: level 3 its own 7, level 2 as level 1", actor_lvl_speed(_a, 2) == 7 && _a.lvl_spd[2] == 7 && _a.lvl_spd[1] == 0 && actor_lvl_speed(_a, 1) == 2);
    var _r = adam_data_block(proj);
    _a.from_level = _ka[0];
    _a.to_level = _ka[1];
    _a.lvl_mask = _ka[2];
    var _bf = _r.buf;
    var _ver = (buffer_peek(_bf, 4, buffer_u8) << 8) | buffer_peek(_bf, 5, buffer_u8);
    var _lg = peek32(_bf, 116);
    var _pos = peek32(_bf, _lg + 52);
    lvt_check(_out, "disk: version 26", _ver == 26);
    var _alast = peek32(_bf, 40) + 70;
    var _alv = (buffer_peek(_bf, _alast, buffer_u8) << 8) | buffer_peek(_bf, _alast + 1, buffer_u8);
    lvt_check(_out, "disk: actor 0 A_LAST = $802c (got " + string(_alv) + ")", _alv == 0x802c);
    lvt_check(_out, "disk: LG_POS table written", _pos > 0);
    var _spdt = peek32(_bf, _lg + 56);
    lvt_check(_out, "disk: LG_SPD table written", _spdt > 0);
    if (_spdt > 0)
    {
        lvt_check(_out, "disk: actor 0 speed on levels 1..3 = 0, 0, 7", buffer_peek(_bf, _spdt, buffer_u8) == 0 && buffer_peek(_bf, _spdt + 1, buffer_u8) == 0 && buffer_peek(_bf, _spdt + 2, buffer_u8) == 7);
    }
    if (_pos > 0)
    {
        var _want = [[_b0[0] + 8, _b0[1]], [_l2[0] + 16, _l2[1]], [_l3[0], _l3[1]]];
        for (var lv = 0; lv < 3; lv++)
        {
            var _o = _pos + lv * 4;
            var _dx = (buffer_peek(_bf, _o, buffer_u8) << 8) | buffer_peek(_bf, _o + 1, buffer_u8);
            var _dy = (buffer_peek(_bf, _o + 2, buffer_u8) << 8) | buffer_peek(_bf, _o + 3, buffer_u8);
            lvt_check(_out, "disk: actor 0 on level " + string(lv + 1) + " at " + string(_want[lv][0]) + ", " + string(_want[lv][1]) + " (got " + string(_dx) + ", " + string(_dy) + ")", _dx == _want[lv][0] && _dy == _want[lv][1]);
        }
    }
    buffer_delete(_bf);
    // save and load
    var _re = project_from_loaded(json_parse(json_stringify(proj)));
    lvt_check(_out, "save and load keeps the level places", _re.actors[0].lvl_at[1][0].x == _l2[0] + 16 && _re.actors[0].lvl_at[2][0].x == _l3[0]);
    lvt_check(_out, "save and load keeps the level speeds", _re.actors[0].lvl_spd[2] == 7 && _re.actors[0].lvl_spd[1] == 0);
    actor_lvl_speed_set(_a, 0, 7);
    lvt_check(_out, "speed: level 1 set to 7, level 3's own 7 goes", _a.lvl_spd[2] == 0 && actor_lvl_speed(_a, 2) == 7);
    _a.speed = _kspd[0];
    _a.lvl_spd = _kspd[1];
    // the world moves under the actors: level places move too
    actor_copies_shift(_a, 16, 99999, 99999);
    lvt_check(_out, "world shift moves level places", _a.lvl_at[1][0].x == _l2[0] + 32 && _a.lvl_at[2][0].x == _l3[0] + 16);
    if (proj.tiles_on)
    {
        var _p2 = _a.lvl_at[1][0].x;
        var _s0 = proj.tile_size;
        tile_set_size(_s0 * 2);
        lvt_check(_out, "tile size x2 doubles level places", _a.lvl_at[1][0].x == _p2 * 2);
        tile_set_size(_s0);
    }
    // removing level 1: level 2's places become level 1's, level 3's become level 2's
    var _q2 = [_a.lvl_at[1][0].x, _a.lvl_at[1][0].y];
    var _q3 = [_a.lvl_at[2][0].x, _a.lvl_at[2][0].y];
    // and an actor with a place of its own on level 2 only: level 3 started where level 1 does
    actor_lvl_reset(_c, 1);
    actor_lvl_reset(_c, 2);
    var _cb2 = actor_base_xy(_c, 0);
    place_level_set(1);
    actor_copy_set(_c, 0, _cb2[0] + 40, _cb2[1]);
    level_remove(0);
    var _c3 = actor_lvl_xy(_c, 0, 1);
    lvt_check(_out, "remove level 1: an actor's own level 2 place is level 1's", _c.x == _cb2[0] + 40 && _c.y == _cb2[1]);
    lvt_check(_out, "remove level 1: a level that used level 1's place keeps it (" + string(_c3[0]) + ", " + string(_c3[1]) + ")", _c3[0] == _cb2[0] && _c3[1] == _cb2[1]);
    lvt_check(_out, "remove level 1: level 2's place is level 1's", _a.x == _q2[0] && _a.y == _q2[1]);
    lvt_check(_out, "remove level 1: level 3's place is level 2's", actor_lvl_own(_a, 1) && _a.lvl_at[1][0].x == _q3[0] && _a.lvl_at[1][0].y == _q3[1]);
    lvt_check(_out, "remove level 1: level 3 has no place of its own", !actor_lvl_own(_a, 2));
    // put everything back
    proj = project_from_loaded(json_parse(_keep));
    project_after_change();
    place_level_set(0);
    lvt_write(_file, _out);
}

/// lvl_places_selftest: one PASS / FAIL line
function lvt_check(_out, _name, _cond)
{
    if (_cond) { array_push(_out, "PASS " + _name); }
    else { array_push(_out, "FAIL " + _name); }
}

/// lvl_places_selftest: the lines to _file, a count at the end
function lvt_write(_file, _out)
{
    var _fails = 0;
    var _f = file_text_open_write(_file);
    for (var i = 0; i < array_length(_out); i++)
    {
        if (string_pos("FAIL", _out[i]) == 1) { _fails += 1; }
        file_text_write_string(_f, _out[i]);
        file_text_writeln(_f);
    }
    file_text_write_string(_f, string(array_length(_out) - _fails) + " passed, " + string(_fails) + " failed");
    file_text_writeln(_f);
    file_text_close(_f);
}
