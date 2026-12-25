/// Free everything
/// Runs once when obj_app is destroyed (the app closing): stops sound
/// previews and frees surfaces, caches and ds_maps made in Create_0.
/// Other_3 (game end) has already saved the session.

sfx_preview_stop();
music_preview_free();
spr_cache_free();
spr_import_close();
backdrop_gfx_free();
tiles_gfx_free();
ui_gfx_free();
ds_map_destroy(ui_rects);
ds_map_destroy(ui_anim);
ds_map_destroy(ui_scroll);
ds_map_destroy(near_map);
if (sprite_exists(global.spr_px)) { sprite_delete(global.spr_px); }
if (sprite_exists(global.spr_boing_red)) { sprite_delete(global.spr_boing_red); }
if (sprite_exists(global.spr_boing_white)) { sprite_delete(global.spr_boing_white); }
theme_free();
theme_grain_free();
