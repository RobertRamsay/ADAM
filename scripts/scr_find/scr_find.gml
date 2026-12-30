/// ADAM - Global Feature Finder (Ctrl+F): finds any page, setting, WHEN, DO, lesson, example game
/// or thing of the project (actor, sound, variable ...), opens it and lights up its control.
/// The order of the results (find_score) is the same rule in all of Polytricity's engines.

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
    find_hl_alt = "";           // lit up instead when that control is not on the page
    find_hl_scroll = "";        // the scrolling panel it is in, until it is in view
    find_hl_try = 0;
    find_hl_name = "";          // what is said when only that is there ("" = something was said already)
    find_mx = -1;               // the mouse picks a result only when it moves
    find_my = -1;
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
    find_mx = ui_mx;
    find_my = ui_my;
    ui_focus = "";
    ui_popup_open = false;
}

/// One entry of the finder's list. _name = what it is called (what is typed is compared with this
/// first), _note = a few words about it, _keys = more words to find it by. It opens page _ws (-2 the
/// machine picker, -3 What's new, -4 a lesson), its part _sub_k / _sub_v (find_jump), and lights up
/// control _target
function find_put(_l, _name, _note, _ws, _sub_k, _sub_v, _target, _keys)
{
    var _t = _name;
    if (_note != "") { _t += "  -  " + _note; }
    array_push(_l, { name : _name, title : _t, ws : _ws, sub_k : _sub_k, sub_v : _sub_v, target : _target, keys : _keys });
}

/// What is always there: the pages and their parts, every WHEN and DO, the lessons and examples
function find_build_static()
{
    var _l = [];
    find_put(_l, "Home page", "lives, score line, game over and win messages, example games", WS_HOME, "home", 0, "tab_0", "home project settings start studio");
    find_put(_l, "New project", "start an empty game", WS_HOME, "home", 0, "home_new", "create blank fresh game");
    find_put(_l, "Open a project", "a .adam file", WS_HOME, "home", 0, "home_open", "load file");
    find_put(_l, "Save the project", ctrl_name() + "+S", WS_HOME, "home", 0, "home_save", "write file save as");
    find_put(_l, "Example games", "finished games to play and take apart", WS_HOME, "home", 0, "home_example", "examples samples demo load");
    find_put(_l, "Community games", "games made by other people", WS_HOME, "home", 1, "home_comm", "shared discord");
    find_put(_l, "Submit your game", "show it to the community", WS_HOME, "home", 1, "home_submit", "share send discord");
    find_put(_l, "Game name", "", WS_HOME, "home", 0, "home_name", "title rename call it");
    find_put(_l, "Lives at start", "", WS_HOME, "home", 0, "home_lives", "how many tries lose a life");
    find_put(_l, "Score / lives row", "which text row the standard HUD is on", WS_HOME, "home", 0, "home_hudrow", "hud position top bottom score line standard");
    find_put(_l, "Health a life starts with", "energy the player loses before a life goes", WS_HOME, "home", 0, "home_health", "hp energy hit points damage hurt hearts");
    find_put(_l, "Show score", "", WS_HOME, "home", 0, "home_showscore", "points hud");
    find_put(_l, "Show lives", "", WS_HOME, "home", 0, "home_showlives", "hud");
    find_put(_l, "Score colour", "", WS_HOME, "home", 0, "home_hudcol", "hud text color");
    find_put(_l, "Message colour", "game over, win and message boxes", WS_HOME, "home", 0, "home_msgcol", "text color dialog box");
    find_put(_l, "Actors stay out of the HUD", "they turn round or stop at its edge", WS_HOME, "home", 0, "home_hudkeep", "sprites over score overlap bounce panel top edge border keep behind");
    find_put(_l, "High scores", "the five best, with three letters each", WS_HOME, "home", 0, "home_hiscore", "hiscore table best top five name initials letters leaderboard record");
    find_put(_l, "Game over message", "", WS_HOME, "home", 0, "home_over", "lose text end");
    find_put(_l, "Win message", "", WS_HOME, "home", 0, "home_win", "you win text end finish");
    find_put(_l, "Interface size", "bigger or smaller buttons and text", WS_HOME, "home", 0, "home_scale", "ui scale zoom 4k font big small");
    find_put(_l, "Start full screen", "F11 switches at any time", WS_HOME, "home", 0, "home_fullscreen", "fullscreen window");
    find_put(_l, "Hover help bubbles", "", WS_HOME, "home", 0, "home_helpers", "tips tooltips helpers");
    find_put(_l, "Offer page tutorials", "", WS_HOME, "home", 0, "home_autotut", "tour lessons learn");
    find_put(_l, "Check for updates", "", WS_HOME, "home", 0, "home_updates", "new version download");
    find_put(_l, "Machine", "switch between the Amiga 500/600 and the Amiga 1200", -2, "", 0, "top_machine", "amiga a500 a600 a1200 ocs ecs aga chip ram target");
    find_put(_l, "Backdrop page", "paint the 320 x 256 picture", WS_BACKDROP, "bd", 0, "bd_tab_paint", "background paint draw picture brush line box fill dither ground");
    find_put(_l, "Import a picture", "PNG, IFF, BMP or GIF for the backdrop", WS_BACKDROP, "bd", 0, "bd_import", "load image iff ilbm png bmp gif backdrop");
    find_put(_l, "Import a palette", "the colours of a .pal file or a PNG", WS_BACKDROP, "bd", 0, "bd_palimport", "load colours colors pal png gpl hex act vpl jasc gimp lospec aseprite swatches");
    find_put(_l, "Gradient tool", "dithered blends", WS_BACKDROP, "bd", 0, "bd_tool_6", "dither bayer blend shade");
    find_put(_l, "Number of colours", "of the backdrop", WS_BACKDROP, "bd", 0, "bd_depth", "bitplanes depth 16 32 64 128 palette");
    find_put(_l, "Copper sky", "a smooth gradient behind the backdrop", WS_BACKDROP, "bd", 1, "bd_tab_sky", "sunset raster rainbow gradient color neon lava");
    find_put(_l, "Colour cycling", "moving water, lava and lights from a few colours", WS_BACKDROP, "bd", 3, "bd_tab_cyc", "color cycle animated palette water waterfall lava fire lights deluxe paint range rainbow neon");
    find_put(_l, "Palettes", "extra colours for night, a red alert, each level", WS_BACKDROP, "bd", 2, "bd_tab_pals", "palette switch fade named night colours colors");
    find_put(_l, "Tile map", "draw the world: tile worlds and shoot 'em up maps", WS_TILES, "tile", 0, "tile_tab_0", "tiles page world map level scroll platform");
    find_put(_l, "The game plays on", "the backdrop, a tile world or a shoot 'em up map", WS_TILES, "tile", 0, "tile_world", "switch tile world on shmup map scrolling");
    find_put(_l, "Tile size", "8, 16, 32 or 64 pixels", WS_TILES, "tile", 0, "tile_size", "tiles");
    find_put(_l, "Map size", "", WS_TILES, "tile", 0, "tile_mw", "width height world bigger tiles");
    find_put(_l, "Snap grid", "4, 8, 16 or 32 pixels", WS_TILES, "tile", 0, "tile_grid", "align position tiles actors");
    find_put(_l, "Tile set", "draw the tiles and say what each one does", WS_TILES, "tile", 1, "tile_tab_1", "tiles tileset solid");
    find_put(_l, "Solid tiles", "walls and floors", WS_TILES, "tile", 1, "tile_solid", "wall floor block collide");
    find_put(_l, "Ladder tiles", "", WS_TILES, "tile", 1, "tile_ladder", "climb rope vine");
    find_put(_l, "Bouncy tiles", "springs", WS_TILES, "tile", 1, "tile_bounce", "spring trampoline jump");
    find_put(_l, "When touched", "tiles that are taken or hurt: gems, coins, spikes", WS_TILES, "tile", 1, "tile_touch", "collect gem coin gold spikes lava hurt damage pickup");
    find_put(_l, "Animated tiles", "water, torches (Pro)", WS_TILES, "tile", 1, "tile_anim_n", "animation water fire frames");
    find_put(_l, "Tools and weapons", "dig, build, a sword", WS_TILES, "tile", 2, "tile_tab_2", "pickaxe shovel sword weapon dig mine build place hammer");
    find_put(_l, "Levels page", "up to 10 levels, hills, goal, title screen", WS_LEVELS, "", 0, "lvl_on", "stages worlds rooms");
    find_put(_l, "Hills", "grown from a seed and shaped by hand", WS_LEVELS, "", 0, "lvl_seed", "terrain ground landscape seed sculpt");
    find_put(_l, "Level goal", "collect so many to finish the level", WS_LEVELS, "", 0, "lvl_goal_on", "target collect count gems win finish exit");
    find_put(_l, "Time limit", "seconds for each level", WS_LEVELS, "", 0, "lvl_time", "timer countdown clock seconds hurry");
    find_put(_l, "Title text", "the title screen's words", WS_LEVELS, "", 0, "lvl_title_on", "start screen name press fire");
    find_put(_l, "Scrolling", "a shoot 'em up that flies past the backdrop", WS_LEVELS, "", 0, "lvl_scroll", "scroll shmup side scroller vertical horizontal move camera");
    find_put(_l, "Level music", "the song of this level", WS_LEVELS, "", 0, "lvl_music", "song tune play");
    find_put(_l, "Level palette", "the colours this level starts with", WS_LEVELS, "", 0, "lvl_pal", "night colours colors");
    find_put(_l, "Sprites page", "draw the pictures of actors", WS_SPRITES, "", 0, "spr_name", "pixel editor draw picture character bob onion skin");
    find_put(_l, "Import a sprite sheet", "PNG, GIF, BMP or IFF", WS_SPRITES, "", 0, "spr_import", "pictures sheet cells load image");
    find_put(_l, "16-colour sprites", "15 colours and see-through, as a hardware sprite or a BOB", WS_SPRITES, "", 0, "spr_c16", "sixteen 16 color colours attached joined hardware sprite palette more colourful");
    find_put(_l, "Sprite size", "up to 32 x 32, 64 x 64 in Pro", WS_SPRITES, "", 0, "spr_w", "width height big large bob");
    find_put(_l, "Actors page", "place the player, enemies and pickups", WS_ACTORS, "", 0, "act_add", "characters cast objects things");
    find_put(_l, "Behaviour", "player, chaser, patrol, hopper, shot, flyer ...", WS_ACTORS, "", 0, "act_role", "role move enemy ai platform player joystick chase");
    find_put(_l, "Speed", "of an actor, also on each level", WS_ACTORS, "", 0, "act_speed", "fast slow quick");
    find_put(_l, "Places on each level", "start somewhere else on level 2 and later", WS_ACTORS, "", 0, "act_stage", "position levels start");
    find_put(_l, "Copies of an actor", "a wave, a pool of shots", WS_ACTORS, "foe", 0, "act_copies", "clone many duplicate swarm");
    find_put(_l, "Solid actor", "a wall or a crate", WS_ACTORS, "foe", 0, "act_solid", "block obstacle wall crate door");
    find_put(_l, "Can be stood on", "moving platforms and lifts", WS_ACTORS, "foe", 0, "act_standon", "platform lift elevator ride");
    find_put(_l, "Reaches the floor", "pillars and columns", WS_ACTORS, "foe", 0, "act_column", "pillar column piston");
    find_put(_l, "Pick up and throw", "an actor the player can carry", WS_ACTORS, "foe", 0, "act_carry", "carry rock throw lift");
    find_put(_l, "Fires by itself", "enemies that shoot", WS_ACTORS, "foe", 0, "act_fire", "shoot enemy bullets gun fire attack");
    find_put(_l, "Jumps with the second button", "a platform player: fire is free for shooting", WS_ACTORS, "plat", 0, "act_jumpbtn", "two 2 button jump blue cd32 pad gamepad fire shoot");
    find_put(_l, "Second button keys", "the keyboard keys for button 2", WS_BUILD, "", 0, "build_key10", "two 2 button keys controls cd32 pad");
    find_put(_l, "Collision box", "trim it at the sides and the top", WS_ACTORS, "", 0, "act_boxside", "hitbox hit box size");
    find_put(_l, "Toughness", "hits it takes", WS_ACTORS, "foe", 0, "act_hits", "health hp energy strong hit points damage enemy");
    find_put(_l, "This is a boss", "its name and a health bar on the HUD", WS_ACTORS, "boss", 0, "act_boss", "boss energy bar guardian end of level big enemy fight health hits");
    find_put(_l, "Boss name", "on its health bar", WS_ACTORS, "boss", 0, "act_bossname", "bar title guardian");
    find_put(_l, "Boss music", "a song that starts with the boss", WS_ACTORS, "boss", 0, "act_bosssong", "fight theme tune song guardian");
    find_put(_l, "Animate page", "idle, walk, jump, fall, fire, hit and die", WS_ANIMATE, "", 0, "anim_preview", "animation frames animate walk run cycle");
    find_put(_l, "8 directions", "a picture for each way the joystick goes", WS_ANIMATE, "", 0, "anim_mid_0", "eight directions turn joystick");
    find_put(_l, "Test an animation", "with the joystick", WS_ANIMATE, "", 0, "anim_test", "try play preview");
    find_put(_l, "Custom HUD", "a panel with its own frame, font and fields", WS_UI, "ui", 0, "ui_on", "hud status bar score panel frame 9-slice");
    find_put(_l, "HUD fields", "score, lives, health, a variable, a boss bar, text", WS_UI, "hud", -1, "ui_add", "add field show number score lives time level");
    find_put(_l, "Variable on the HUD", "show gold, keys or fuel as a number or a bar", WS_UI, "hud", -1, "ui_add", "gold money coins show number display counter field");
    find_put(_l, "Health bar on the HUD", "the player's health as a bar that empties", WS_UI, "hud", -1, "ui_add", "energy hp life bar fill meter hearts");
    find_put(_l, "Bar on the HUD", "for health, a variable or a boss", WS_UI, "hud", -1, "ui_add", "fill meter gauge fuel mana energy progress");
    find_put(_l, "Boss bar on the HUD", "the boss's name and the hits it has left", WS_UI, "hud", -1, "ui_add", "boss health energy bar field guardian");
    find_put(_l, "Icons on the HUD", "hearts for lives, a coin before the score", WS_UI, "hud", -1, "ui_etab_2", "icon hearts picture repeat symbol");
    find_put(_l, "Panel frame", "metal, wood, stone, neon, parchment", WS_UI, "hud", -1, "ui_style", "border window hud 9-slice");
    find_put(_l, "Font", "the letters of the HUD and messages", WS_UI, "hud", -1, "ui_font", "text letters bold italic typeface");
    find_put(_l, "Panel picture", "your own art behind the HUD", WS_UI, "hud", -1, "ui_etab_3", "image hud background");
    find_put(_l, "Loading screen", "a picture and a loading bar while the disk loads (Pro)", WS_UI, "ui", 1, "ls_on", "load progress boot");
    find_put(_l, "Title and end screens", "pictures for the title, game over, level complete and win", WS_UI, "ui", 2, "scr_which", "screen title game over win complete picture");
    find_put(_l, "Rules", "WHEN something happens, DO something", WS_LOGIC, "logic", 0, "logic_tab_rules", "logic page if event action trigger code program");
    find_put(_l, "Add a rule", "", WS_LOGIC, "logic", 0, "logic_add", "new when do logic");
    find_put(_l, "Rule groups", "folders for rules", WS_LOGIC, "logic", 0, "logic_addgroup", "folder organise tidy logic");
    find_put(_l, "Quick recipes", "ready-made rules", WS_LOGIC, "logic", 0, "logic_tpl_0", "template ready made example rules enemy pickup");
    find_put(_l, "A shop", "quick recipe: a question, 'not enough gold' and paying", WS_LOGIC, "logic", 0, "logic_tpl_6", "shop buy sell price merchant pay money gold store trade question");
    find_put(_l, "IF lines", "a rule that only works when something is true", WS_LOGIC, "logic", 0, "logic_add", "condition if check only when position above below counter compare");
    find_put(_l, "Items", "keys, coins and tools the player carries", WS_LOGIC, "logic", 1, "logic_tab_items", "inventory item carry key door bag");
    find_put(_l, "Recipes", "make one item from two others", WS_LOGIC, "logic", 1, "recipe_add", "craft crafting combine items");
    find_put(_l, "Variables", "numbers with names: gold, keys, the answer to a question", WS_LOGIC, "logic", 2, "logic_tab_vars", "variable gold money coins counter flag remember number value score store");
    find_put(_l, "Add a variable", "", WS_LOGIC, "logic", 2, "var_add", "new variable gold number named");
    find_put(_l, "Sound page", "design sound effects", WS_SOUND, "", 0, "snd_preview", "sfx effect noise synth paula");
    find_put(_l, "Import a sound", "WAV files", WS_SOUND, "", 0, "snd_kind_1", "sample wav record load");
    find_put(_l, "New sound", "", WS_SOUND, "", 0, "snd_add", "add effect sfx");
    find_put(_l, "Patch synth", "3 oscillators, filter, echo", WS_SOUND, "", 0, "snd_kind_2", "instrument synthesizer patch chorus");
    find_put(_l, "Music page", "songs from loops or your own notes", WS_MUSIC, "", 0, "mus_play", "song tune tracker compose melody");
    find_put(_l, "New song", "", WS_MUSIC, "", 0, "mus_new", "add music tune");
    find_put(_l, "Import a MOD", "ProTracker songs", WS_MUSIC, "", 0, "mus_import", "protracker openmpt tracker mod file load");
    find_put(_l, "Export a MOD", "", WS_MUSIC, "", 0, "mus_export", "protracker save song");
    find_put(_l, "Song speed", "beats a minute", WS_MUSIC, "", 0, "mus_bpm", "tempo bpm beat");
    find_put(_l, "Where the music plays", "a song for each level", WS_MUSIC, "", 0, "mus_lvl_0", "level music theme");
    find_put(_l, "Build page", "make the disk (.ADF) and play it", WS_BUILD, "", 0, "build_adf", "export compile floppy disk adf");
    find_put(_l, "Build & play", "F5", WS_BUILD, "", 0, "build_run", "run test start emulator launch fs-uae");
    find_put(_l, "Play the game", "F5", WS_BUILD, "", 0, "top_play", "run test start emulator launch");
    find_put(_l, "Emulator", "FS-UAE or AMULET, and where it is", WS_BUILD, "", 0, "build_emu", "fsuae winuae kickstart rom amulet");
    find_put(_l, "God mode", "test without losing lives", WS_BUILD, "", 0, "build_god", "cheat invincible test skip level");
    find_put(_l, "Keyboard keys", "which keys move and fire", WS_BUILD, "", 0, "build_keys_reset", "controls keys wasd cursor joystick remap");
    find_put(_l, "Joystick or pad", "", WS_BUILD, "", 0, "build_pad", "controller gamepad cd32");
    find_put(_l, "P pauses the game", "", WS_BUILD, "", 0, "build_pause", "pause stop freeze wait break key");
    find_put(_l, "A steady 25 frames a second", "", WS_BUILD, "", 0, "build_steady25", "slow fps speed smooth frame rate");
    find_put(_l, "Level music on a second disk", "", WS_BUILD, "", 0, "build_disk2", "two disks disk 2 memory space");
    find_put(_l, "What's new", "the changes in this ADAM", -3, "", 0, "", "changelog release notes version update news");
    for (var w = 0; w < array_length(global.WHEN_NAMES); w++)
    {
        find_put(_l, global.WHEN_NAMES[w], "a WHEN for a rule", WS_LOGIC, "logic", 0, "logic_add", "when event rule " + find_when_keys(w));
    }
    for (var d = 0; d < array_length(global.DO_NAMES); d++)
    {
        find_put(_l, global.DO_NAMES[d], "a DO for a rule", WS_LOGIC, "logic", 0, "logic_add", "do action rule " + find_do_keys(d));
    }
    for (var li = 0; li < array_length(les_defs); li++)
    {
        find_put(_l, les_defs[li].name, "a lesson", -4, "les", li, "", "lesson tutorial course learn how to");
    }
    for (var e = 0; e < array_length(global.EXAMPLES); e++)
    {
        find_put(_l, global.EXAMPLES[e].name, "an example game", WS_HOME, "home", 0, "home_ex_" + string(e), "example game " + global.EXAMPLES[e].desc);
    }
    return _l;
}

/// More words to find WHEN _w by
function find_when_keys(_w)
{
    switch (_w)
    {
        case 0: return "touch hit collide collision bump";
        case 1: return "button press shoot";
        case 2: return "timer seconds repeat";
        case 3: return "points";
        case 4: return "game over dead";
        case 11: return "bullet laser shot kill enemy boss";
        case 12: return "collect take carry";
        case 13: return "timer time later";
        case 17:
        case 18: return "inventory key door";
        case 21: return "count";
        case 22: return "timer limit";
        case 25: return "gold answer choice number changes reaches";
        case 26: return "two 2 button blue cd32 pad gamepad joystick fire press other";
    }
    return "";
}

/// More words to find DO _d by
function find_do_keys(_d)
{
    switch (_d)
    {
        case 0: return "points";
        case 1: return "die hurt damage";
        case 2: return "sfx noise effect";
        case 5: return "chance anywhere";
        case 6: return "remove kill destroy vanish delete";
        case 7: return "appear";
        case 9: return "end lose";
        case 10: return "end finish victory";
        case 14: return "teleport drop";
        case 16: return "invincible immune shield";
        case 18: return "song tune";
        case 22: return "bullet laser gun fire weapon";
        case 24: return "explosion bang sparkle";
        case 27: return "night colours fade";
        case 28:
        case 29: return "inventory key";
        case 33: return "damage hurt hp energy";
        case 34: return "heal hp energy medicine";
        case 45: return "message box dialog dialogue text talk speech say npc story sign";
        case 46: return "question answer choice choose dialog dialogue box menu yes no shop npc talk branch";
        case 47: return "gold money coins number plus increase";
        case 48: return "gold money coins pay spend subtract minus";
        case 49: return "gold number flag value reset";
        case 50: return "dice roll die chance luck random";
        case 51: return "camera quake earthquake rumble explosion jolt wobble";
    }
    return "";
}

/// Adds the project's own things: actors, sprites, sounds, songs, levels, items, variables,
/// palettes, rule groups, tiles and bosses
function find_add_own(_l)
{
    for (var a = 0; a < array_length(proj.actors); a++)
    {
        find_own(_l, "Actor", proj.actors[a].name, a, WS_ACTORS, "act", a, "act_slot_" + string(a), "");
        if (actor_is_boss(proj.actors[a]) && string_trim(proj.actors[a].boss_name) != "")
        {
            find_own(_l, "Boss", proj.actors[a].boss_name, a, WS_ACTORS, "act", a, "act_boss", proj.actors[a].name);
        }
    }
    for (var p = 0; p < min(spr_bank_size(), array_length(proj.sprites)); p++) { find_own(_l, "Sprite", proj.sprites[p].name, p, WS_SPRITES, "spr", p, "spr_slot_" + string(p), "picture"); }
    for (var s = 0; s < array_length(proj.sfx); s++) { find_own(_l, "Sound", proj.sfx[s].name, s, WS_SOUND, "snd", s, "snd_slot_" + string(s), "sfx"); }
    for (var g = 0; g < array_length(proj.songs); g++) { find_own(_l, "Song", proj.songs[g].name, g, WS_MUSIC, "song", g, "mus_song", "music"); }
    if (proj.levels_on)
    {
        for (var v = 0; v < array_length(proj.levels); v++) { find_own(_l, "Level", "Level " + string(v + 1), v, WS_LEVELS, "lvl", v, "lvl_slot_" + string(v), "stage"); }
    }
    for (var i = 0; i < array_length(proj.items); i++) { find_own(_l, "Item", proj.items[i].name, i, WS_LOGIC, "logic", 1, "item_" + string(i) + "_name", "inventory"); }
    for (var k = 0; k < array_length(proj.vars); k++) { find_own(_l, "Variable", var_name(k), k, WS_LOGIC, "logic", 2, "var_" + string(k) + "_name", "number"); }
    for (var c = 0; c < array_length(proj.palettes); c++) { find_own(_l, "Palette", proj.palettes[c].name, c, WS_BACKDROP, "pal", c + 1, "bd_pal_name", "colours"); }
    for (var r = 0; r < array_length(proj.groups); r++) { find_own(_l, "Rule group", proj.groups[r].name, r, WS_LOGIC, "group", r, "grp_" + string(r) + "_name", "rules"); }
    if (proj.tiles_on)
    {
        for (var t = 1; t < array_length(proj.tiles); t++) { find_own(_l, "Tile", proj.tiles[t].name, t, WS_TILES, "tileset", t, "tile_name", ""); }
    }
}

/// One of the project's own things: _kind number _k + 1, called _name
function find_own(_l, _kind, _name, _k, _ws, _sub_k, _sub_v, _target, _keys)
{
    var _n = _name;
    if (!is_string(_n) || string_trim(_n) == "") { _n = _kind + " " + string(_k + 1); }
    array_push(_l, { name : _n, title : _kind + ": " + _n, ws : _ws, sub_k : _sub_k, sub_v : _sub_v, target : _target, keys : string_lower(_kind) + " " + _keys });
}

/// Is the letter before place _p of _h (lower case) not part of a word?
function find_word_start(_h, _p)
{
    if (_p <= 1) { return true; }
    var _o = ord(string_char_at(_h, _p - 1));
    return !((_o >= 97 && _o <= 122) || (_o >= 48 && _o <= 57));
}

/// Where _w stands in _h at the start of a word, or 0
function find_word_pos(_h, _w)
{
    var _p = string_pos(_w, _h);
    while (_p > 0)
    {
        if (find_word_start(_h, _p)) { return _p; }
        _p = string_pos_ext(_w, _h, _p + 1);
    }
    return 0;
}

/// How well entry _it answers _q (lower case, trimmed, not empty), the same for everything in the
/// list: 5 its name is just that, 4 its name starts with it, 3 a word of its name does, 2 its name
/// has it in it, 1 every word typed is somewhere in its title or keywords, 0 none of these. As a
/// number that also puts shorter names first (5 .. 2) and words that start as typed (1)
function find_score(_it, _q)
{
    var _n = string_lower(string_trim(_it.name));
    var _short = 200 - min(200, string_length(_n));             // (the shorter, the closer to it)
    if (_n == _q) { return 5000; }
    if (string_pos(_q, _n) == 1) { return 4000 + _short; }
    if (find_word_pos(_n, _q) > 0) { return 3000 + _short; }
    if (string_pos(_q, _n) > 0) { return 2000 + _short; }
    var _h = string_lower(_it.title + " " + _it.keys);
    var _words = string_split(_q, " ", true);
    var _starts = 0;
    for (var i = 0; i < array_length(_words); i++)
    {
        if (string_pos(_words[i], _h) == 0) { return 0; }
        if (find_word_pos(_h, _words[i]) > 0) { _starts += 1; }
    }
    return 1000 + floor(700 * _starts / array_length(_words));
}

/// The last resort, when nothing answers: are the letters of _q in the entry's name in that order?
/// The closer together, the more
function find_score_loose(_it, _q)
{
    var _n = string_lower(_it.name);
    var _p = 0;
    var _first = 0;
    for (var i = 1; i <= string_length(_q); i++)
    {
        var _ch = string_char_at(_q, i);
        if (_ch == " ") { continue; }
        var _at = string_pos_ext(_ch, _n, _p + 1);
        if (_at == 0) { return 0; }
        if (_first == 0) { _first = _at; }
        _p = _at;
    }
    return max(1, 500 - (_p - _first));
}

function find_refresh()
{
    if (is_undefined(find_static)) { find_static = find_build_static(); }
    var _pool = [];
    for (var i = 0; i < array_length(find_static); i++) { array_push(_pool, find_static[i]); }
    find_add_own(_pool);
    var _q = string_lower(string_trim(find_q));
    var _scored = [];
    for (var pass = 0; pass < 2 && array_length(_scored) == 0; pass++)
    {
        for (var k = 0; k < array_length(_pool); k++)
        {
            var _sc = 0;
            if (_q == "") { _sc = 1; }
            else if (pass == 0) { _sc = find_score(_pool[k], _q); }
            else { _sc = find_score_loose(_pool[k], _q); }
            if (_sc > 0) { array_push(_scored, { item : _pool[k], sc : _sc }); }
        }
    }
    // the best ADAM_FIND_MAX, equal ones in the order of the list
    find_res = [];
    repeat (min(ADAM_FIND_MAX, array_length(_scored)))
    {
        var _best = -1;
        for (var j = 0; j < array_length(_scored); j++)
        {
            if (_scored[j].sc > 0 && (_best < 0 || _scored[j].sc > _scored[_best].sc)) { _best = j; }
        }
        array_push(find_res, _scored[_best].item);
        _scored[_best].sc = 0;
    }
    find_sel = clamp(find_sel, 0, max(0, array_length(find_res) - 1));
    find_res_q = find_q;
}

/// Opens what entry _it is about: its page, the part of the page, the thing itself, and lights up
/// its control
function find_jump(_it)
{
    find_open = false;
    ui_take_click();
    ui_pressed_raw = false;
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
    if (_it.sub_k == "ui" && _it.sub_v == 1 && !pro_gate("The loading screen")) { return; }
    var _say = "Find: " + _it.name;
    var _bad = 0;
    ws_set(_it.ws);
    find_hl_alt = "tab_" + string(_it.ws);
    switch (_it.sub_k)
    {
        case "home": home_comm = (_it.sub_v == 1); break;
        case "bd": bd_panel = _it.sub_v; break;
        case "pal":
            bd_panel = 2;
            bd_pview = clamp(_it.sub_v, 0, array_length(proj.palettes));
            break;
        case "tile": tile_page = _it.sub_v; break;
        case "tileset":
            tile_page = 1;
            tile_sel = clamp(_it.sub_v, 0, array_length(proj.tiles) - 1);
            break;
        case "ui": ui_page_tab = _it.sub_v; break;
        case "hud":
            ui_page_tab = 0;
            if (string_pos("ui_etab_", _it.target) == 1) { ui_edit_tab = real(string_digits(_it.target)); }
            break;
        case "logic": logic_tab = _it.sub_v; break;
        case "group":
            logic_tab = 0;
            var _up = group_parent_of(proj.groups, _it.sub_v);      // the folders it is in are opened
            for (var o = 0; o < 64 && _up >= 0; o++)
            {
                proj.groups[_up].collapsed = false;
                _up = group_parent_of(proj.groups, _up);
            }
            proj.groups[_it.sub_v].collapsed = false;
            break;
        case "act": sel_actor = clamp(_it.sub_v, 0, max(0, array_length(proj.actors) - 1)); break;
        case "boss":
            var _bo = find_boss_actor(_it.target != "act_boss");
            if (_bo >= 0)
            {
                sel_actor = _bo;
                if (!proj.actors[_bo].boss) { _say = "Switch on 'This is a boss' for " + proj.actors[_bo].name + ", or pick another enemy on the left first"; }
            }
            else
            {
                _say = "Only an enemy can be a boss: add an actor and pick what it does under Behaviour (not a player, shot, option or effect)";
                _bad = 1;
            }
            find_hl_alt = "act_boss";
            break;
        case "plat":                    // a platform player's own settings
            var _pl = -1;
            for (var pq = array_length(proj.actors) - 1; pq >= 0; pq--)
            {
                if (proj.actors[pq].role == 6) { _pl = pq; }
            }
            if (_pl >= 0) { sel_actor = _pl; }
            else
            {
                _say = "For a platform player: set an actor's Behaviour to it first";
                _bad = 1;
            }
            break;
        case "foe":                     // settings the player does not have
            var _fo = find_boss_actor(false);
            if (_fo >= 0) { sel_actor = _fo; }
            else
            {
                _say = "The player has no such setting: add an actor first";
                _bad = 1;
            }
            break;
        case "spr": spr_sel = clamp(_it.sub_v, 0, array_length(proj.sprites) - 1); break;
        case "snd":
            snd_sel = clamp(_it.sub_v, 0, max(0, array_length(proj.sfx) - 1));
            if (proj.sfx[snd_sel].group >= 0) { proj.sound_groups[proj.sfx[snd_sel].group].open = true; }
            else { snd_ungrouped_open = true; }
            break;
        case "song": mus_song = clamp(_it.sub_v, 0, max(0, array_length(proj.songs) - 1)); break;
        case "lvl": lvl_sel = clamp(_it.sub_v, 0, max(0, array_length(proj.levels) - 1)); break;
    }
    if (_it.ws == WS_LEVELS) { find_hl_alt = "lvl_on"; }
    if (_it.sub_k == "tile" || _it.sub_k == "tileset") { find_hl_alt = "tile_tab_" + string(tile_page); }
    if (_it.sub_k == "hud" && !proj.ui.on)
    {
        find_hl_alt = "ui_on";
        if (_it.target == "ui_add") { _say = "Switch on 'Use a custom HUD' first, then add the field with '+ Field'"; }
    }
    if (_it.sub_k == "hud" && proj.ui.on && _it.target == "ui_add" && _it.name != "HUD fields") { _say = "Press '+ Field' and pick it from the list"; }
    find_hl_id = _it.target;
    if (_it.sub_k == "hud" && !proj.ui.on) { find_hl_id = "ui_on"; }
    if (_bad == 1) { find_hl_id = "act_add"; }
    find_hl_t = 150;
    find_hl_scroll = find_scroll_of(find_hl_id);
    find_hl_try = 0;
    find_hl_name = _it.name;
    if (_say != "Find: " + _it.name || _it.sub_k == "boss" || (_it.sub_k == "hud" && !proj.ui.on)) { find_hl_name = ""; }
    if (find_hl_scroll != "") { ds_map_replace(ui_scroll, find_hl_scroll, 0); }
    toast(_say, _bad);
}

/// The actor whose boss settings to show: the selected one when it is or can be a boss, else the
/// first boss, else the first that can be one, else -1. _made: rather one that is a boss already
function find_boss_actor(_made)
{
    var _na = array_length(proj.actors);
    var _can = -1;
    var _is = -1;
    for (var i = _na - 1; i >= 0; i--)
    {
        var _r = proj.actors[i].role;
        if (_r == 0 || _r == 6 || _r == 9 || _r == 11 || _r == 12) { continue; }
        _can = i;
        if (proj.actors[i].boss) { _is = i; }
        if (i == sel_actor && !_made) { return i; }
    }
    if (_is >= 0)
    {
        if (sel_actor < _na && actor_is_boss(proj.actors[sel_actor])) { return sel_actor; }
        return _is;
    }
    return _can;
}

/// The scrolling panel control _id is in (its ui_scroll_begin id), or ""
function find_scroll_of(_id)
{
    if (string_pos("act_slot_", _id) == 1) { return "act_list"; }
    if (_id == "act_add" || _id == "act_stage") { return ""; }
    if (string_pos("act_", _id) == 1) { return "act_props"; }
    if (string_pos("spr_slot_", _id) == 1) { return "spr_list"; }
    if (string_pos("snd_slot_", _id) == 1) { return "snd_list"; }
    if (string_pos("item_", _id) == 1 || _id == "recipe_add") { return "item_list"; }
    if (string_pos("grp_", _id) == 1) { return "logic_list"; }
    if (string_pos("home_ex_", _id) == 1) { return "home_examples"; }
    if (string_pos("lvl_", _id) == 1 && string_pos("lvl_slot_", _id) == 0) { return "lvl_side"; }
    if (string_pos("build_", _id) == 1) { return "build_left"; }
    if (string_pos("bd_", _id) == 1)
    {
        if (string_pos("bd_pal", _id) == 1) { return "bd_pals"; }
        if (string_pos("bd_tab", _id) == 0) { return "bd_tools"; }
    }
    if (_id == "home_name" || _id == "home_lives" || _id == "home_hudrow" || _id == "home_health" || _id == "home_showscore" || _id == "home_hiscore" || _id == "home_hudkeep" || _id == "home_showlives" || _id == "home_hudcol" || _id == "home_msgcol" || _id == "home_over" || _id == "home_win") { return "home_set"; }
    return "";
}

/// Brings the control a result lights up into view: lists only draw the rows in view, so an
/// unknown one is looked for a screenful at a time. When it is not there at all (a setting this
/// game does not have) the tab or switch it is under lights up
function find_reveal()
{
    var _r = ui_rects[? find_hl_id];
    if (is_undefined(_r))
    {
        find_hl_try += 1;
        if (find_hl_try <= 2) { return; }
        var _view = 0;
        if (find_hl_scroll != "" && !is_undefined(ui_scroll[? find_hl_scroll + "_y1"]))
        {
            _view = ui_scroll[? find_hl_scroll + "_y2"] - ui_scroll[? find_hl_scroll + "_y1"];
            var _max = max(0, ui_scroll[? find_hl_scroll + "_ch"] - _view);
            var _was = ui_scroll[? find_hl_scroll];
            if (_was < _max)
            {
                ds_map_replace(ui_scroll, find_hl_scroll, min(_max, _was + max(40, _view * 0.8)));
                find_hl_t = max(find_hl_t, 120);
                return;
            }
            ds_map_replace(ui_scroll, find_hl_scroll, 0);
        }
        find_hl_scroll = "";
        find_hl_id = find_hl_alt;
        if (find_hl_name != "") { toast("'" + find_hl_name + "' is on this page, but this game does not use it as it is set up now", 0); }
        return;
    }
    if (find_hl_scroll == "" || is_undefined(ui_scroll[? find_hl_scroll + "_y1"])) { return; }
    var _y1 = ui_scroll[? find_hl_scroll + "_y1"];
    var _y2 = ui_scroll[? find_hl_scroll + "_y2"];
    if (_r[1] < _y1 + 4 || _r[3] > _y2 - 4)
    {
        ds_map_replace(ui_scroll, find_hl_scroll, max(0, ui_scroll[? find_hl_scroll] + _r[1] - _y1 - (_y2 - _y1) * 0.35));
    }
    find_hl_scroll = "";                // (once: then the wheel is the user's)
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
        find_reveal();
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
    if (ui_key_del > 0)
    {
        find_q = string_copy(find_q, 1, max(0, string_length(find_q) - ui_key_del));
        find_sel = 0;
    }
    if (ui_key_add != "" && find_age > 1)       // (not the F of the Ctrl+F that opened it)
    {
        var _add = "";
        for (var c = 1; c <= string_length(ui_key_add); c++)
        {
            var _o = ord(string_char_at(ui_key_add, c));
            if (_o >= 32 && _o <= 126) { _add += string_char_at(ui_key_add, c); }
        }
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

    ui_text(_x1 + 18, _y1 + 22, "Find (" + ctrl_name() + "+F)", c_white, fa_left, fa_middle, global.f_bold, 1);
    ui_text(_x2 - 18, _y1 + 22, "Enter: jump   Esc: close", global.TH.text_dim, fa_right, fa_middle, global.f_small, 1);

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
        _shown = "Type a page, a feature, a lesson, an actor, a sound, a variable...";
        _col = global.TH.text_dim;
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
        ui_text(_ix1 + 12, _ly + 16, "No matching features or items.", global.TH.text_dim, fa_left, fa_middle, global.f_body, 1);
    }
    else
    {
        for (var i = 0; i < _nr; i++)
        {
            var _it = find_res[i];
            var _ry1 = _ly + i * _row_h;
            var _ry2 = _ry1 + _row_h - 3;
            var _hot = point_in_rectangle(ui_mx, ui_my, _ix1, _ry1, _ix2, _ry2);
            if (_hot && (ui_mx != find_mx || ui_my != find_my)) { find_sel = i; }
            if (i == find_sel)
            {
                ui_rrect(_ix1, _ry1, _ix2, _ry2, 6, global.TH.btn_top, global.TH.btn_bot, 1);
                ui_rrect_line(_ix1, _ry1, _ix2, _ry2, 6, global.TH.accent, 0.9, 1);
            }
            draw_set_font(global.f_small);
            var _bw = ui_sw(find_badge_name(_it));
            ui_text(_ix1 + 12, (_ry1 + _ry2) * 0.5, ui_text_fit(_it.title, global.f_body, _ix2 - _ix1 - 40 - _bw), c_white, fa_left, fa_middle, global.f_body, 1);
            ui_text(_ix2 - 12, (_ry1 + _ry2) * 0.5, find_badge_name(_it), global.TH.accent2, fa_right, fa_middle, global.f_small, 1);
            if (_hot && ui_pressed_raw && find_age > 1)
            {
                find_jump(_it);
                return;
            }
        }
    }

    find_mx = ui_mx;
    find_my = ui_my;
    if (ui_pressed_raw && find_age > 1 && !point_in_rectangle(ui_mx, ui_my, _x1, _y1, _x2, _y2))
    {
        find_open = false;
    }
}
