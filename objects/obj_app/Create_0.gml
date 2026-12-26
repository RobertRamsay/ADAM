/// ADAM - Amiga no-code game maker - app controller
/// Runs once at start. Sets up the display, then gives every obj_app instance
/// variable its first value (Bob's rule: all of them here, never checked with
/// variable_instance_exists), loads settings and the last session's project,
/// runs dev command-line modes (-adam_build, -adam_shots) and opens the
/// machine picker. Each frame after this: Step_0, then Draw_64.

// ---------- display ----------
// 2x anti-aliasing at most: it smooths the rounded corners just as well as
// 8x, and 8x kept eight copies of every screen pixel - about 450 MB of
// graphics memory on a 4K screen (2x: about 210 MB), too much for older cards
app_aa = 0;
if ((display_aa & 2) != 0) { app_aa = 2; }
display_reset(app_aa, true);
draw_set_circle_precision(48);
window_set_min_width(WIN_MIN_W);         // smaller than 1280 x 720 shrinks the interface (ui_scale_for)
window_set_min_height(WIN_MIN_H);
application_surface_draw_enable(false);
gui_w = max(1280, window_get_width());
gui_h = max(720, window_get_height());
display_set_gui_size(gui_w, gui_h);
caption_last = "";
win_w = 0;
win_h = 0;
startup_frames = 0;
ui_scale_pref = 0;
start_fullscreen = true;
wsave_x = -1;
wsave_y = -1;
wsave_w = -1;
wsave_h = -1;
wsave_timer = 0;
global.UI_SCALE_NAMES = ["Auto (fits your screen)", "100%", "125%", "150%", "175%", "200%", "250%", "300%"];
global.UI_SCALE_VALUES = [0, 1, 1.25, 1.5, 1.75, 2, 2.5, 3];
global.GRID_SIZES = [4, 8, 16, 32];          // the snap grid's steps in pixels (grid_size)
global.GRID_NAMES = ["4 px", "8 px", "16 px", "32 px"];
global.pro_preview = ADAM_PRO;  // edition the editor acts as; Shift+F12 flips it in dev builds (pro_preview_toggle)

// ---------- systems ----------
theme_init();
machine_defs_init();
project_defs_init();
music_defs_init();
patch_defs_init();
font_init();
pixel_sprite_init();
boing_init();
examples_init();
community_init();      // community games (only in builds made with release_build.ps1 -Community)
find_init();
vars_init();                // the Variables tab (scr_vars)
dialog_edit_init();         // the panel message boxes are typed in (scr_dialog)

// ---------- UI state ----------
ui_mx = 0;
ui_my = 0;
ui_pressed = false;
ui_pressed_raw = false;
ui_held = false;
ui_repeat_id = "";
ui_repeat_next = 0;
ui_repeat_seen = false;
ui_released = false;
ui_rpressed = false;
ui_rheld = false;
ui_wheel = 0;
ui_input_ok = true;
ui_force_input = false;
ui_hot = "";
ui_hot_prev = "";
ui_hot_time = 0;
ui_hot_rect = [];
ui_help_title = "";
ui_help_body = "";
ui_rects = ds_map_create();
ui_anim = ds_map_create();
ui_anim_k = 0.22;           // ui_anim_to's step this frame (0.22 at 60 fps; more when frames are slower)
ui_scroll = ds_map_create();
ui_focus = "";
ui_tf_id = "";              // the text field being typed in, as ui_text_type knows it
ui_tf_head = "";            // its text before the caret
ui_tf_tail = "";            // its text after the caret
ui_tf_seen = 0;             // ui_frame_no when it was last typed in or clicked
ui_frame_no = 0;            // counts the frames drawn (ui_frame_begin)
ui_key_add = "";            // ui_keys_read: the letters typed since the last frame
ui_key_del = 0;             // and how many letters Backspace took away before them
ui_key_last = "";           // keyboard_string as it was then
ui_key_still = 0;           // when it last changed (current_time)
ui_tf_from = 0;             // the first letter (ui_textarea: line) it shows
ui_key_held = -1;           // ui_key_repeat: the key held, and when it counts again
ui_key_next = 0;
ui_focus_claimed = false;
ui_drag_id = "";
ui_clip = [0, 0, 0, 0];
ui_clip_on = false;
ui_popup_open = false;
ui_popup_id = "";
ui_popup_kind = 0;
ui_popup_x = 0;
ui_popup_y = 0;
ui_popup_w = 0;
ui_popup_opts = [];
ui_popup_index = 0;
ui_popup_anchor_y = 0;
ui_popup_scroll = 0;
ui_popup_rect = [0, 0, 0, 0];
ui_popup_result_id = "";
ui_popup_result = 0;

help_alpha = 0;
help_last_rect = [];
help_last_title = "";
help_last_body = "";
toasts = [];

// ---------- machine picker ----------
machine_pick_active = false;
machine_pick_launch = false;
machine_pick_anim = 0;
machine_pick_index = 0;
last_machine = "A1200";

// ---------- about & licences screen (Track D) ----------
about_active = false;
about_anim = 0;
about_text = "";
about_page = 0;             // 0 = licences, 1 = ADAM Pro (which edition)

// ---------- workspaces ----------
ws = WS_HOME;
ws_seen = array_create(WS_COUNT, false);
helpers_on = true;
auto_tutorials = true;
tut_offer_on = false;       // "Show me around?" card for a page seen for the first time
tut_offer_tab = 0;          // page it offers (-1 = the guided tour)
tut_offer_anim = 0;
tut_offer_rect = [0, 0, 0, 0];
fsuae_path = "";
kick_paths = array_create(array_length(global.MACHINES), "");  // Kickstart ROM per machine ("" = FS-UAE's AROS)
fsuae_light = true;
fsuae_pad = 0;              // FS-UAE joystick: 0 keyboard (the game's own keys, Build page), 1 gamepad
key_cap = -1;               // Build page Keys: the slot (0..9) waiting for a key press, -1 = none
global.KEY_TAB = key_tab_make();   // [GML key code, Amiga raw code, name] for every key a game can use
global.KEY_ROWS = ["Up", "Down", "Left", "Right", "Fire", "Button 2"];
emu_choice = 0;             // Build and play runs in: 0 FS-UAE, 1 AMULET, 2 vAmiga (Mac only)
amulet_path = "";           // AMULET.exe / AMULET.app the user chose ("" = look for it)
god_mode = false;           // Build page: Build and play makes a test copy with the choices below
god_lives = true;           //     the lives never run out (H_FLAGS bit 1)
god_skip = true;            //     F8 ends the level (H_FLAGS bit 2)
build_tflags = 0;           // test copy bits OR'd into H_FLAGS while a test disk is written (0 = the real game)
global.FSUAE_PAD_NAMES = ["Keyboard", "Gamepad"];
global.EMU_NAMES = ["FS-UAE", "AMULET"];
if (os_type == os_macosx) { global.EMU_NAMES = ["FS-UAE", "AMULET", "vAmiga"]; }
app_focused = true;
#macro IDLE_AFTER 2          // seconds without mouse or keys before the editor eases off
#macro IDLE_FPS 20           // frames a second while idle (60 while in use, 10 behind another window)
app_fps = 60;               // the speed last set with game_set_speed (Step)
idle_time = 0;              // seconds since the mouse moved or a key or button was down
idle_mx = 0;                // the mouse in the window last frame
idle_my = 0;
logo_quit_k = 0;            // top-left ball fading into the quit X (0 ball - 1 X)
confirm_active = false;     // "Are you sure?" panel (scr_confirm)
// ADAM's own file box (scr_file_pick; Linux, where GameMaker has no system file boxes)
fpick_active = false;       // the box is up
fpick_anim = 0;             // 0..1 as it slides in
fpick_save = false;         // a Save box (else Open)
fpick_title = "";
fpick_func = -1;            // runs as fpick_func(path, fpick_arg) with the file chosen
fpick_arg = 0;
fpick_pats = { all : true, exts : [], names : [] };   // the filter (fpick_patterns)
fpick_dir = "";             // the folder shown
fpick_pathtext = "";        // the Folder line as typed
fpick_name = "";            // the File name line
fpick_list = [];            // { name, dir } of the folder shown
fpick_sel = -1;             // the row picked
fpick_click = -1;           // the row clicked last and when (double-click)
fpick_click_t = 0;
fpick_lastdir = "";         // the folder of the last file chosen (the next box starts there)
confirm_anim = 0;
confirm_title = "";
confirm_body = "";
confirm_yes = "";
confirm_no = "";
confirm_danger = false;
confirm_func = app_quit_now;  // run with confirm_arg when the answer is yes
confirm_arg = 0;
out_path = "";

// backdrop
backdrop_gfx_init();
bd_tool = 0;
bd_sel = 1;
bd_brush = 1;
bd_zoom = 0;
bd_pan_x = 0;
bd_pan_y = 0;
bd_panning = false;
bd_pan_mx = 0;
bd_pan_my = 0;
bd_drawing = false;
bd_paint_v = 0;
bd_line_x = 0;
bd_line_y = 0;
bd_text_on = false;
bd_text_x = 0;
bd_text_y = 0;
bd_text_start_x = 0;
bd_show_actors = true;
bd_show_hud = true;
bd_dither = 1;              // picture import: 0 none, 1 smooth (Floyd-Steinberg), 2 pattern (Bayer)
bd_pattern = 0;             // ADAM Pro: index into BD_PATTERN_LEVELS (0 = solid)
bd_grad_to = 0;             // ADAM Pro: gradient tool's end colour
bd_grad_range = false;      // ADAM Pro: gradient goes through the palette colours in between
bd_panel = 0;
bd_pview = 0;               // Palettes tab: the palette being edited / shown (0 = the main one)
bd_cyc_sel = 0;             // Cycling tab: the cycle being edited
bd_cyc_play = true;         //   and whether the picture moves there
global.CYCLE_RATES = [3, 4, 5, 6, 8, 10, 12, 16, 25, 50];   // frames a step, 50 a second (engine.s CY_RATE)
bd_pal_look = 0;            // its Quick look drop-down
// 8 x 8 Bayer matrix for ordered dithering (values 0-63)
global.BAYER8 = [
     0, 32,  8, 40,  2, 34, 10, 42,
    48, 16, 56, 24, 50, 18, 58, 26,
    12, 44,  4, 36, 14, 46,  6, 38,
    60, 28, 52, 20, 62, 30, 54, 22,
     3, 35, 11, 43,  1, 33,  9, 41,
    51, 19, 59, 27, 49, 17, 57, 25,
    15, 47,  7, 39, 13, 45,  5, 37,
    63, 31, 55, 23, 61, 29, 53, 21
];
global.BD_PATTERN_LEVELS = [64, 48, 32, 16, 8];
global.BD_PATTERN_NAMES = ["Solid", "75%", "50%", "25%", "12%"];
bd_show_hills = true;
terr_surf = -1;
terr_key = "";
terr_version = 0;
lvl_sel = 0;
lvl_drawing = false;
lvl_last_x = -1;
sky_stop = 0;

// sprites
spr_sel = 0;
spr_pen = 1;
spr_drawing = false;
spr_last_x = 0;             // last cell painted in this stroke (strokes are joined up)
spr_last_y = 0;
spr_clip = "";
spr_onion = 0;              // onion skin: 0 off, 1 the frame before, 2 before and after
spr_surf = [];
for (var i = 0; i < SPR_COUNT; i++) { array_push(spr_surf, array_create(SPR16_COLS, -1)); }
spr_dirty = array_create(SPR_COUNT, true);
spr_used = array_create(SPR_COUNT, 0);      // the pens each sprite uses (bit pen), true while spr_dirty is false
// importing a picture or a sprite sheet (spr_import_*, Sprites page)
spr_imp_on = false;         // the import view is open
spr_imp_spr = -1;           // the picture as a GameMaker sprite (the preview), -1 = none
spr_imp_px = [];            // its pixels, 0xAARRGGBB, row by row
spr_imp_w = 0;
spr_imp_h = 0;
spr_imp_name = "";          // the file's name (the sprites are named after it)
spr_imp_cw = SPR_W;         // cell size in the picture
spr_imp_ch = SPR_H;
spr_imp_mx = 0;             // margin left / top
spr_imp_my = 0;
spr_imp_gx = 0;             // spacing between cells across / down
spr_imp_gy = 0;
spr_imp_n = 0;              // how many cells to import, 0 = all
spr_imp_key = 0;            // see-through: 0 the picture's own, 1 also the top-left colour
spr_imp_cols = 0;           // colours: 0 one set for all, 1 each sprite its own, 2 the picture's own colour numbers
spr_imp_16 = false;         // make 16-colour sprites (15 and see-through) instead of 3-colour ones
spr_imp_ix = [];            // an indexed picture's colour number a pixel (row by row), [] = not indexed
spr_imp_ipal = [];          // and its palette ($RRGGBB)
spr_imp_skip = true;        // leave out empty cells
spr_imp_cells = [];         // the preview's cells [x, y, used], worked out when the settings change
spr_imp_ckey = "";          // the settings they were worked out for

// actors
sel_actor = 0;
near_map = ds_map_create();     // pal_nearest_kept: a colour -> its nearest backdrop colour,
near_pal = [];                  // for this palette
near_cyc = "";                  // with these colour cycles
near_ncol = 0;                  // and this many colours

// Tiles page
tile_page = 0;              // 0 = Map, 1 = Tile set, 2 = Tools
tile_sel = 1;               // tile picked
tile_pen = 1;               // colour the tile editor draws with
tile_tool = 0;              // map: 0 paint, 1 box, 2 pick, 3 stamp, 4 spawn (shoot 'em up map)
tile_stamp = { name : "", w : 0, h : 0, cells : [] };    // the Stamp tool's block of cells (w 0 = none yet: drag a box to copy one)
tile_spawn_sel = -1;        // the spawner picked (Spawn tool)
tile_spawn_drag = false;    // dragging it
tile_spawn_dx = 0;          // where it was grabbed
tile_spawn_dy = 0;
tile_spawn_act = -1;        // the actor a new spawner sends out (-1: the first flyer)
tile_zoom = 2;              // map view: 0.25, 0.5, 1, 2, 3 or 4
tile_camx = 0;              // map pixel at the top left of the map view
tile_camy = 0;
tile_drawing = false;       // a stroke on the tile editor
tile_painting = false;      // a stroke on the map
tile_paint_v = 0;
tile_box_c = 0;             // where a box started
tile_box_r = 0;
tile_pan = false;           // moving the map view
tile_pan_mx = 0;
tile_pan_my = 0;
tile_pan_cx = 0;
tile_pan_cy = 0;
tile_drag_actor = -1;       // actor being dragged on the map
tile_drag_copy = 0;         // which of its places: 0 the actor, k its copy k (copies placed on the map)
tile_drag_dx = 0;
tile_drag_dy = 0;
tile_atlas_surf = -1;       // index pictures of the tiles side by side
tile_atlas_buf = -1;
tile_atlas_dirty = true;
tile_map_surf = -1;         // the part of the map in view, drawn from the atlas (a cache)
tile_map_dirty = true;
tmap_lvl = 0;               // Tiles page: the level whose map is shown (0 = level 1, the main map; tmap())
tile_cam_lvl = 0;           // Tiles page: the level the view was last placed for (a new one moves the view to the player)
tile_view_mx = 0;           // map pixel at the top left of that cache
tile_view_my = 0;

// UI page (ADAM Pro custom HUD)
ui_sel_field = 0;           // the field picked
ui_edit_tab = 0;            // 0 = panel frame editor, 1 = font editor, 2 = the picked field's icon, 3 = the panel picture
ui_icon_pic = 0;            // icon editor: 0 the icon, 1 a repeat field's empty picture
ui_pic_drag = false;        // Panel picture tab: dragging the strip's box on the Screens sheet
ui_pic_dx = 0;              // where in the box the mouse took hold
ui_pic_dy = 0;
ui_pen = 1;                 // colour the frame editor draws with
ui_font_char = 33;          // character the font editor draws ('A')
ui_drawing = false;         // a stroke on the frame or font editor
ui_drag_field = -1;         // field being dragged on the preview
ui_drag_dx = 0;
ui_drag_dy = 0;
ui_prev_surf = -1;          // the preview: backdrop + panel + fields (index surface)
ui_prev_buf = -1;
ui_prev_key = "";           // what it was drawn from
ui_prev_tick = 0;
ui_page_tab = 0;            // 0 = custom HUD, 1 = loading screen (ADAM Pro), 2 = title / end screens (scr_screens)
scr_sel = 0;                // Screens tab: the screen picked (0 title, 1 lose, 2 level complete, 3 game complete)
scr_imp_depth = 4;          // Screens tab: bitplanes a true-colour picture is cut down to on import
scr_sheet_surf = -1;        // the sheet in its colours (screens_sheet_surface)
scr_sheet_px = [];          // what scr_sheet_surf was made from (the arrays themselves) ...
scr_sheet_pal = [];
scr_sheet_key = "";         // ... its size and the machine
scr_drag = false;           // dragging the picked screen's part on the sheet
scr_drag_dx = 0;
scr_drag_dy = 0;
ls_surf_empty = -1;         // loading screen preview: the picture with the empty bar (RGB)
ls_surf_full = -1;          // ... and with the full bar
ls_buf = -1;
ls_key = "";                // what the preview was drawn from
ls_prog = 1;                // preview progress 0..1
ls_playing = false;         // Play: the bar fills like a real load
ls_piece = 1;               // piece being drawn: 0 left cap, 1 middle tile, 2 right cap
ls_pen = 1;                 // colour the piece editor draws with
ls_drawing = false;         // a stroke on the piece editor
ls_drag = 0;                // bar on the preview: 0 none, 1 moving, 2 resizing
ls_drag_dx = 0;
ls_drag_dy = 0;
ls_pic = { pixels : [], pal : [0, 0], depth : 1, ncol : 2 };  // loadscr_picture() the preview was drawn from
ls_pc = { left : [], mid : [], right : [] };                   // the bar pieces it was drawn with
ls_pic_surfs = [];          // the preview's pictures at a percentage: { surf, x, y, w, h, thr }
ls_psel = 0;                // the picture picked on the Loading screen tab
ls_pdrag = false;           // dragging it on the preview
ls_pdrag_dx = 0;
ls_pdrag_dy = 0;

// Animate page
anim_sel = 0;               // 0 Idle, 1 Walk, 2 Jump, 3 Fall
anim_slot = 0;              // selected frame; the one after the last adds a frame
anim_t0 = 0;                // current_time the preview started
anim_face_left = false;     // preview the frames turned round
anim_test = false;          // drive the preview with arrow keys / WASD / gamepad
anim_test_source = 0;       // 0 = keyboard, 1 = gamepad
anim_test_entry = -1;       // animation the test is playing
anim_test_t0 = 0;           // current_time it started
anim_test_dir = 2;          // 8 directions: last way it moved (0 N .. 7 NW)
anim_test_face = false;     // last moved left
anim_click_id = "";         // double-click: the control clicked last, and when
anim_click_time = 0;
anim_click_added = false;   // that click added a frame (a double-click takes it back)
anim_lib_tab = 0;           // right panel: 0 the sprite bank, 1 the animation library
anim_drag_armed = false;    // an animation was pressed: it is dragged once the mouse moves
anim_drag_on = false;
anim_drag_x0 = 0;
anim_drag_y0 = 0;
anim_drag_frames = [];      // what is dragged: frames, speed, how it plays, turned round, colours, name
anim_drag_rate = 8;
anim_drag_mode = 0;
anim_drag_flip = false;
anim_drag_cols = [0, 0, 0];
anim_drag_label = "";
anim_drag_src = -1;         // the joystick slot it came from (-1 = the library)
anim_drop_k = -1;           // the slot it is over this frame (-1 = none)
act_drag = false;
act_camx = 0;                // tile world: the screen of the map the Actors stage shows
act_camy = 0;
act_drag_dx = 0;
act_drag_dy = 0;
act_drag_copy = 0;           // the place being dragged: 0 the actor itself, k its copy k (actor_copy_xy)
grid_on = false;             // Actors stage / Tiles map: show a grid and snap dragged actors to it (settings ini [ui] grid)
grid_size = 8;               // its step in pixels, one of global.GRID_SIZES (settings ini [ui] grid_size)
grid_drag_mx = 0;            // where the mouse was pressed to drag an actor (grid_drag_start)
grid_drag_my = 0;
grid_drag_moved = false;     // the mouse has moved since: the actor follows it (grid_drag_live)
logic_resort = false;
logic_reveal = -1;          // rule struct to scroll into view next frame (-1 = none)
logic_tab = 0;              // Logic page: 0 = rules, 1 = items and recipes, 2 = variables
logic_drag_item = -1;       // Items tab: the item being dragged onto a recipe slot (-1 = none)
ground_cache = array_create(BD_W, 256);
ground_cache_time = -10000;

// sound
snd_sel = 0;
preview_sound = -1;
preview_buffer = -1;
preview_inst = -1;
preview_source = {};
preview_render = {};
preview_duration = 0;
preview_loop_start = 0;
preview_loop_end = 0;
preview_note_end = 0;
snd_jam_note = -1;
snd_jam_key = -1;
snd_jam_mouse = false;
snd_cache = {};
snd_cache_count = 0;
snd_patch_tab = 0;                    // Patch editor tab: 0 Osc, 1 Filter, 2 Amp, 3 Mod, 4 FX
snd_patch_osc = 0;                    // oscillator shown on the Osc tab
snd_patch_content_h = 0;              // height of the tab's settings last frame (scroll region)
snd_synth_content_h = 0;              // height of the synth settings last frame (scroll region)
snd_patch_last = array_create(SFX_MAX, 0);  // last render of each patch sound, kept while a slider is dragged
snd_drag = -1;                        // Sound page: sound pressed in the list (dragged onto a folder), -1 = none
snd_drag_y0 = 0;
snd_dragging = false;
snd_ungrouped_open = true;            // the "No folder" header is open

// music (Phase 2 Track B)
mus_song = 0;                // song being edited
mus_cat = 0;                 // library category shown (5 = Mine)
mus_group_selected = -1;
mus_group_hover = -2;        // -2 no drop target, -1 Ungrouped
mus_ungrouped_open = true;
mus_brush = [-1, -1];        // [0, library loop] or [1, song loop] painted on the timeline
mus_scroll_bar = 0;          // first bar shown on the timeline
mus_cursor_bar = 0;          // Play starts from this bar
mus_play_mode = 2;           // 0 current bar, 1 four bars, 2 song
mus_play_bar = 0;            // original song bar where the preview range starts
mus_hover = [-1, -1];        // [lane, bar] under the mouse
mus_hsb_grab = 0;
mus_edit = -1;               // song loop open in the step editor
mus_edit_cell = [-1, -1];    // [lane, bar] that was double-clicked
mus_click_time = 0;
mus_click_cell = [-1, -1];
mus_painting = false;
mus_erasing = false;
mus_paint_tag = "";
mus_stroke_cell = [0, 0];    // [lane, bar] last painted / rubbed out (strokes are joined up)
mus_drag_arm = false;
mus_drag = false;
mus_drag_src = [-1, -1];
mus_drag_mx = 0;
mus_drag_my = 0;
mus_lib_click_loop = -1;
mus_lib_click_time = 0;
mus_ed_mode = 1;
mus_ed_painting = false;
mus_ed_rclear = false;
mus_ed_tag = "";
mus_ed_note_drag = false;
mus_ed_note_copy = false;
mus_ed_note_group = false;
mus_ed_resize_step = -1;
mus_ed_resize_changed = false;
mus_ed_note_glide = false;
mus_ed_note_glide_end = [-1, -1];
mus_ed_note_src = [-1, -1];
mus_ed_note_pitch = 0;
mus_ed_note_inst = 0;
mus_ed_note_moved = false;
mus_ed_note_last = [-1, -1];
mus_ed_note_preview_pitch = -1;
mus_ed_alt_preview_step = -1;
mus_ed_alt_preview_row = -1;
mus_ed_note_fx = 0;
mus_ed_note_fxp = 0;
mus_ed_note_arp = 0;
mus_ed_fx_step = 0;
mus_ed_fx_drag = false;
mus_ed_fx_src = -1;
mus_ed_fx_end = -1;
mus_ed_selected = array_create(MUS_STEPS, false);
mus_ed_select_drag = false;
mus_ed_select_start = [0, 0];
mus_ed_select_end = [0, 0];
mus_ed_select_ref = {};
mus_ed_clip = { notes : [], drums : false };
mus_ed_resolution = 16;
mus_ed_keys_hover = false;   // mouse over the melodic step editor: 1-4 pick the snap instead of a page
mus_rev = 0;                 // bumped on every music edit
mus_warnings = [];
mus_inst_cache = {};
mus_size_ref = {};
mus_size_rev = -1;
mus_size_bytes = 0;
mus_size_warn = [];
mus_pl = {};                 // preview player state
mus_playing = false;
mus_play_what = "";
mus_play_song = -1;
mus_play_ref = {};
mus_play_rev = 0;
mus_play_rebuild_t = 0;
mus_ord_bar = [];
mus_queue = -1;
mus_queue_inst = -1;
mus_bufs = [];
mus_dead_bufs = [];
mus_frames_queued = 0;
mus_play_t0 = 0;

// build
build_log = [];
build_listing = [];
build_warnings = [];
build_ok = false;
build_disk2 = "";           // the last build's disk 2 (.adf), "" = a one-disk game
build_stamp = -1;           // current_time of the last good build (lessons check it)
build_msg = "";
build_size = 0;
build_engine_size = 0;
build_plane_size = 0;
build_sound_size = 0;
build_chip_free = 1;

// memory bar (bottom of the screen): the game measured again a moment after each change
mem_ok = false;
mem_stale = true;
mem_stale_time = 0;
mem_proj_ref = undefined;   // the project last measured (a new or loaded project re-measures)
mem_machine = "";
mem_size = 0;
mem_plane_size = 0;
mem_sound_size = 0;
mem_chip_free = 1;
mem_disk_free = 1;
mem_engine_size = mem_engine_bytes();
build_show_asm = false;
launch_pending = "";
launch_timer = 0;
launch_machine = "";          // machine id FS-UAE plays launch_pending on ("" = the project's; community games set their own)
fsuae_dl_id = -1;
fsuae_dl_zip = "";
fsuae_dl_got = 0;
fsuae_dl_total = 0;
fsuae_dl_then_run = "";

// ---------- tutorials, lessons + settings ----------
tut_init();
les_active = false;         // a lesson (scr_lessons) is running
les_id = 0;
les_steps = [];
les_index = 0;
les_anim = 0;
les_done_t = -1;            // current_time when this step's task was done, -1 = not yet
les_step_t = 0;             // current_time when this step began
les_check_timer = 0;
les_card_rect = [0, 0, 0, 0];
les_done = array_create(16, false); // lessons finished (saved in the settings) - room for up to 16 entries in les_defs
les_defs = [];
lessons_init();
for (var _ld = array_length(les_done); _ld < array_length(les_defs); _ld++) { array_push(les_done, false); }
update_check_on = true;      // look for a newer ADAM at start-up (scr_update; Home > Game settings)
update_req = -1;
update_latest = "";
update_url = "";
update_notes = "";
update_card_on = false;
update_card_anim = 0;
update_card_rect = [0, 0, 0, 0];
home_set_h = 0;              // height of the Home page settings (they scroll in a short window)
home_shots = [];              // Example games list: each example's screenshot sprite (-1 = none), loaded on first use
home_shots_aga = false;       // ... for the A1200 (its own versions) when true
home_ex_click = -1;           // Example games: the row clicked last and when (a second click = build and play)
home_ex_click_t = 0;
home_comm = false;            // Home page: true = the Example games panel lists community games (Community button)
example_last = -1;            // the example loaded last (example_load_now), -1 = none
whatsnew_active = false;    // "What's new" panel (scr_whatsnew)
whatsnew_manual = false;    // opened from the Learn ADAM menu (just Close)
whatsnew_anim = 0;
whatsnew_seen = "";         // version whose notes were dismissed with "Don't show again"
settings_first_run = false; // no settings file yet: a brand-new user
// 'Submit your game' and crash reports (scr_report)
submit_active = false;      // the Submit your game form is up
submit_anim = 0;
submit_vals = array_create(SUBMIT_FIELDS, "");   // what was typed: title, made by, link, contact, note
submit_agree = false;       // 'I understand: my whole game will be open for everyone'
submit_state = 0;           // 0 filling in, 1 sending, 2 sent
submit_req = -1;            // the http request while sending
submit_msg = "";            // the last problem or result
submit_msg_good = false;
submit_last = -REPORT_GAP_MS;   // current_time of the last submission (one a minute)
crash_ask = true;           // ask to send the error report after a crash ([ui] crash_ask)
crash_active = false;       // the 'Send an error report?' question is up
crash_anim = 0;
crash_text = "";            // the report the last run left
crash_note = "";            // what the user adds
crash_state = 0;            // 0 asking, 1 sending, 2 sent
crash_req = -1;
crash_msg = "";
crash_msg_good = false;
settings_load();
crash_init();               // error handler; picks up a crash left by the last run

// ---------- project ----------
proj = project_new();
proj_dirty = false;
undo_stacks = [];
redo_stacks = [];
undo_last_tag = "";
undo_last_time = 0;
undo_seq = 0;                // identities handed out to entries of the lists other pages point into (undo_lists)
undo_ids = {};               //   list name -> the identity of each entry
undo_era = {};               //   list name -> a new number each time an entry is deleted
undo_clear_all();
autosave_timer = 0;

// restore the last session
var _keep_path = proj_path;
var _auto = autosave_path();
if (file_exists(_auto))
{
    var _txt = file_read_text(_auto);
    if (_txt != "")
    {
        try
        {
            proj = project_from_loaded(json_parse(_txt));
            toast("Welcome back - your last session was restored", 0);
        }
        catch (_e)
        {
            proj = project_new();
        }
    }
}
proj_path = _keep_path;
project_after_change();

// Track C: packed project files - dev-only round-trip check (IDE Output window)
if (ADAM_DEV_TOOLS) { project_pack_selftest(); }

// Phase 2 Track C: MOD export/import - dev-only round-trip check (IDE Output window),
// also leaves game_save_id + "adam_selftest.mod" to open in OpenMPT / ProTracker
if (ADAM_DEV_TOOLS) { mod_selftest(); }
if (ADAM_DEV_TOOLS) { music_glide_selftest(); }
if (ADAM_DEV_TOOLS) { music_scope_selftest(); }
if (ADAM_DEV_TOOLS) { music_library_effect_selftest(); }
if (ADAM_DEV_TOOLS) { music_notes_clipboard_selftest(); }
if (ADAM_DEV_TOOLS) { sfx_preview_selftest(); }
if (ADAM_DEV_TOOLS) { patch_selftest(); }
if (ADAM_DEV_TOOLS) { loadscr_selftest(); }
if (ADAM_DEV_TOOLS) { report_selftest(); }
if (ADAM_DEV_TOOLS) { music_sample_loop_volume_selftest(); }
if (ADAM_DEV_TOOLS) { music_sampler_controls_selftest(); }

// lessons: every step check() runs once on a new project and each example (IDE Output window)
if (ADAM_DEV_TOOLS) { lessons_selftest(); }

// dev: -adam_build in.adam out.adf builds a disk without the UI, then quits
if (ADAM_DEV_TOOLS) { dev_cli_build(); }

// dev: -adam_shots in.adam outdir saves a PNG of every page, then quits
shot_on = false;
shot_dir = "";
shot_i = 0;
shot_wait = 0;
shot_w = 1920;
shot_h = 1080;
shot_surf = -1;
shot_sx = 1;
shot_sy = 1;
// -adam_prof (with -adam_shots): time each page instead of saving pictures
prof_on = false;
prof_step_t0 = 0;
prof_step_us = 0;
prof_page_us = 0;
prof_rest_us = 0;
prof_n = 0;
prof_report = "";
shot_pages = [
    { ws : WS_HOME,     panel : 0, name : "home" },
    { ws : WS_BACKDROP, panel : 0, name : "backdrop" },
    { ws : WS_BACKDROP, panel : 1, name : "copper_sky" },
    { ws : WS_TILES,    panel : 0, name : "tiles" },
    { ws : WS_UI,       panel : 0, name : "ui" },
    { ws : WS_UI,       panel : 1, name : "loading_screen" },
    { ws : WS_UI,       panel : 2, name : "screens" },
    { ws : WS_LEVELS,   panel : 0, name : "levels" },
    { ws : WS_SPRITES,  panel : 0, name : "sprites" },
    { ws : WS_ACTORS,   panel : 0, name : "actors" },
    { ws : WS_ANIMATE,  panel : 0, name : "animate" },
    { ws : WS_LOGIC,    panel : 0, name : "logic" },
    { ws : WS_LOGIC,    panel : 1, name : "logic_items" },
    { ws : WS_SOUND,    panel : 0, name : "sound" },
    { ws : WS_MUSIC,    panel : 0, name : "music" },
    { ws : WS_BUILD,    panel : 0, name : "build" }
];
// -adam_shots_tut: pages with one of their tutorial steps showing (devlog pictures)
shot_tut_on = false;
shot_tut_pages = [
    { ws : WS_LOGIC,   panel : 1, name : "tut_items",    tut : "item_add" },
    { ws : WS_LOGIC,   panel : 0, name : "tut_anddo",    tut : "rule_0_anddo" },
    { ws : WS_ACTORS,  panel : 0, name : "tut_shots",    tut : "act_role" },
    { ws : WS_ACTORS,  panel : 0, name : "tut_bob",      tut : "act_bob" },
    { ws : WS_TILES,   panel : 0, name : "tut_tools",    tut : "tile_tab_2" },
    { ws : WS_ANIMATE, panel : 0, name : "tut_hitdie",   tut : "anim_tab_21" },
    { ws : WS_SOUND,   panel : 0, name : "tut_patch",    tut : "snd_kind_2" },
    { ws : WS_MUSIC,   panel : 0, name : "tut_notes",    tut : "mus_grid" }
];
if (ADAM_DEV_TOOLS) { dev_cli_shots(); }

// pick the Amiga before anything else (the Home tutorial follows it)
machine_pick_open(true);

// a newer ADAM on itch.io? (a card shows if so)
if (!shot_on) { update_check_start(); }
