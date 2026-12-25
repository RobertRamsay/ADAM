; ============================================================================
;  ADAM runtime engine  -  Polytricity 2026
;
;  A fixed, data-driven 68000 engine.  ADAM never generates code: it appends
;  the game data block (header, palette, backdrop, actors, rules, sounds)
;  straight after this binary and the engine reads it at data_start.
;
;  Position independent - loaded anywhere in chip RAM by the ADAM bootblock.
;  Assemble:  vasmm68k_mot -Fbin -pic -m68000 -no-opt -o engine.bin engine.s
;
;  Registers held for the whole run:
;     a4 = data_start (game data block)
;     a5 = V          (engine variables)
;     a6 = $dff000    (custom chips)
;
;  Music and sound effects are played by Frank Wille's ptplayer (public
;  domain, ptplayer/ptplayer.asm, included near the end). It runs from CIA-B
;  timer interrupts (level 6), so the engine runs in supervisor mode with only
;  the EXTER interrupt enabled. Sound effects go through _mt_playfx, which
;  mixes them into the music on the same 4 Paula channels.
; ============================================================================
;
;  MAP OF THIS FILE (search for the label to jump there)
;     equates         H_* header, BI_*, IT_*/RC_*, D2_*, PS_*, SC_*/MP_*/SP_*,
;                     UI_*/F_*, T_*/TL_*/TP_*/TA_*/TR_*, M_*, A_*, AN_*, R_*, G_*,
;                     constants, then the engine variables (v_*, rsset)
;     start-up        start, in_super (take over the machine), game_restart
;                     (new game, title), level_next / level_card / level_start,
;                     mainloop (wait_vbl + frame, for ever)
;     display         init_display, bob_plain, set_bpl, wait_vbl
;     game state      restore_backdrop, work_fresh, level_heights, draw_terrain,
;                     init_palette, init_actors, power_apply, clear_latches,
;                     clear_state, setcol
;     one frame       frame (the order everything runs in each frame), read_key,
;                     tool_menu / menu_* (space bar menu), read_joy
;     actors          move_actors (every role), jumped, ground_y, physics /
;                     phys_core, place_sprites (hardware sprites, animations)
;     scrolling       scroll_on / scroll_off / scroll_tick, map_tick / map_line
;                     (shoot 'em up map), spawn_tick, scroll_show
;     flyers          fly_start .. fly_move, sine64; options trail_reset ..
;                     act_power; effects act_effect; hit_masks
;     tile world      tiles_start, tile_anim, tiles_on / tiles_off, cam_follow,
;                     cam_window, draw_cell, cop_scroll, box_solid, tile_phys,
;                     tile_dig, dig_px / place_px / ptile_core, ladders
;     sprites off     hide_sprites
;     BOBs            bwait / bgo, bob_flip, bob_draw
;     collisions      touch_pair, touch_any
;     rules           run_rules (every WHEN), run_when_rules, rule_next,
;                     fire_action, do_action + acttab (every DO -> act_*)
;     items           act_igive .. items_clear, act_anim, anim_ended
;     copies / types  ctx_actor, ctx_val, type_of .. touch_types, act_spawn
;     shooting        foe_fire, aim_player, missile_steer, carry_tick /
;                     carry_follow / throw_hits (pick up and throw), shot_hits,
;                     act_shoot, vol_tab, shot_aim, shoot_one, overlap_pair
;     simple DOs      act_music .. act_win, platforms pat_lim / plat_*,
;                     stop_fall, level_skip
;     end / text      end_screen, wait_fire, the engine's texts and font, message boxes
;                     act_dialog / dl_*, variables vars_reset .. act_vrnd, level_text, centre_text, big_text
;     helpers         actor_rec, rand
;     palettes        pal_ncol, level_pal, pal_switch, pal_tick; colour cycling: cyc_* (after setcol)
;     copper sky      build_grad, rgb12
;     music / disk 2  init_music, music_play, disk2_init .. decode_track (own
;                     floppy loader), music_stop, level_music, play_sfx
;     HUD / text      draw_text, draw_char, two_digits, draw_hud, ui_panel_blit,
;                     ui_hud (custom HUD), hud_digging, on_screen, tools and
;                     weapons (tool_kind, weapon_tick, strike_mask, strike_test)
;     data            strings, font, ptplayer (included), chip data: null_spr,
;                     copper list, V (variables), stack, data_start
;
;  Conventions: d7 = actor index, d5 = actor index << ACTV_SHIFT (offset of its
;  v_* record from a5), a2 = its actor record (A_*) on the disk, a3 = a rule
;  (R_*). Most routines say which registers they keep in their movem lines;
;  where there is no movem, assume the registers they use are changed.
; ============================================================================

; ptplayer options (see ptplayer/ptplayer.readme): the default single-section
; CIA-B version, with the word at address 0 used for idling channels (the
; engine clears it), so sound effects need no leading zero word.
NULL_IS_CLEARED equ 1

; ---------------- game data header (offsets from data_start) ----------------
H_MAGIC     equ 0
H_VERSION   equ 4
H_FLAGS     equ 6          ; bit 0 = AGA machine; test copies (God mode, Test a level): bit 1 lives never
                           ; run out, bit 2 F8 ends the level; high byte = the level to start on (0 = title, level 1);
                           ; bit 3 = a steady 25 frames a second (mainloop: every frame takes two);
                           ; bit 4 = 16-colour sprites (version 31): H_SPRCOL goes on with 3 longs more;
                           ; bit 5 = P pauses the game (pause_tick); bit 6 = high scores (hi_scores);
                           ; bit 7 = actors keep out of the HUD (hud_area, hud_keep)
H_DEPTH     equ 8          ; backdrop bitplanes 1..8
H_NACT      equ 10
H_NRULE     equ 12
H_LIVES     equ 14
H_SHOWSC    equ 16
H_SHOWLV    equ 18
H_HUDROW    equ 20         ; text row 0..31
H_HUDCOL    equ 22         ; palette index
H_MSGCOL    equ 24         ; palette index
H_PLAYER    equ 26         ; actor index or -1
H_GAME      equ 28         ; offset: levels / goal / title block, 0 = single screen
H_PAL       equ 32         ; offset: palette, (1<<depth) longs $00RRGGBB
H_PLANES    equ 36         ; offset: pristine backdrop, depth * 10240 bytes
H_ACTORS    equ 40         ; offset: actor records
H_RULES     equ 44         ; offset: rule records
H_SFX       equ 48         ; offset: sound entries (one per sound, up to 64; length 0 = not on the disk)
H_TOVER     equ 52         ; offset: game over text (0 terminated)
H_TWIN      equ 56         ; offset: win text (0 terminated)
H_SPRCOL    equ 60         ; offset: 4 sprite pairs x 3 longs $00RRGGBB (H_FLAGS bit 4: then colours 20, 24, 28)
H_DISP      equ 64         ; offset: display bitplanes (depth * 10240 bytes)
H_GRAD      equ 68         ; offset: 256 copper sky colours ($0RGB words), 0 = none; AGA: + 256 words of low nibbles
H_GROUND    equ 72         ; offset: 320 ground heights (words), 0 = none
H_WORK      equ 76         ; offset: backdrop + terrain copy (depth * 10240 bytes)
H_MUSIC     equ 80         ; offset: music table, 0 = no music
H_DISP2     equ 84         ; offset: second display buffer for BOBs (depth * 10240 + 8), 0 = no BOBs
H_BACK      equ 88         ; offset: BOB background - backdrop + hills + HUD (depth * 10240 + 8), 0 = no BOBs
H_TILES     equ 92         ; offset: tile world, 0 = none (version 6)
H_UI        equ 96         ; offset: custom HUD (ADAM Pro UI editor), 0 = the standard HUD (version 7)
H_SCROLL    equ 100        ; offset: scrolling backdrop (shoot 'em ups), 0 = it stands still (version 9)
H_PALS      equ 104        ; offset: named palettes, 0 = none (version 11)
H_DISK2     equ 108        ; offset: disk 2 block, 0 = a one-disk game (version 12)
H_ITEMS     equ 112        ; offset: items and recipes, 0 = none (version 13)
H_LOGIC     equ 116        ; offset: health and time limits (LG_*), 0 = neither (version 18)
H_SCREENS   equ 120        ; offset: title / end screen pictures (SS_*), 0 = text only (version 27)
HDR_SIZE    equ 124

; logic block (version 18): what a life starts with and each level's time limit
LG_HEALTH   equ 0          ; health a life starts with, 0 = no health (DO 33 / 34)
LG_TIME     equ 2          ; 10 words: seconds each level has, 0 = no time limit (WHEN 22)
LG_KEYS     equ 22         ; 10 raw key codes (version 21): up, down, left, right, fire - two keys each; $ff = none
LG_GOAL     equ 32         ; 10 words (version 23): things to collect on each level (the goal counter / WHEN 24)
LG_POS      equ 52         ; long (version 24): offset of the level places table (LP_*), 0 = every level uses A_X / A_Y
LG_VARS     equ 60         ; VAR_MAX words (version 29, only then): the value each variable starts a new game with
LG_SPD      equ 56         ; long (version 26): offset of the level speeds table (LSP_*), 0 = every level uses A_SPD
LG_BOSS     equ 76         ; long (version 30): offset of the boss table (BO_*), 0 = no bosses
LG_KEY2     equ 80         ; 2 raw key codes (version 32, only then): the second button's keys; $ff = none
                           ;   then a word: 1 = nothing uses the second button (a version 33 block without one)
LG_CYC      equ 84         ; long (version 33, only then): offset of the colour cycles (CY_*)
LG_SIZE     equ 60
; boss table: a word (how many, up to MAX_ACT), then for each, in actor order:
BO_ACT      equ 0          ; word: the actor
BO_SONG     equ 2          ; word: the song that starts when it becomes the boss on the HUD, -1 = none
BO_NAME     equ 4          ; 18 bytes: up to 16 letters, 0 ends it
BO_SIZE     equ 22
BOSS_LINGER equ 50         ; frames its bar stays after it goes out of view (it may be only at the edge)
LP_SIZE     equ 40         ; level places: per disk actor 10 x (x word, y word), where it starts on levels 1..10
LSP_SIZE    equ 10         ; level speeds: per disk actor 10 bytes, its speed on levels 1..10 (0 = A_SPD)

; a BOB frame (version 14): this header, then the mask and the planes (A_BSIZE's size);
; bob_draw only blits the part where something is drawn
BI_Y0       equ 0          ; first row with a pixel
BI_NH       equ 2          ; rows from there with pixels, 0 = an empty frame
BI_WX       equ 4          ; first word column with a pixel
BI_NW       equ 6          ; word columns from there
BI_LAST     equ 8          ; rightmost pixel, counted from the left of word BI_WX
BI_ZERO     equ 10         ; bit p: plane p has no pixel set (drawn D = ~AC)
BI_FULL     equ 12         ; bit p: plane p is set wherever the mask is (drawn D = A + C)
BI_SIZE     equ 16

; items block (H_ITEMS): IT_N items of IT_SIZE bytes, then IT_NR recipes of RC_SIZE bytes
IT_N        equ 0
IT_NR       equ 2
IT_RECS     equ 4
IT_ACT      equ 0          ; the actor picked up as it (a disk actor, its copies too), -1 = none
IT_USE      equ 2          ; byte: using it 0 uses it up, 1 keeps it, 2 uses up one of IT_USES uses
IT_FLAGS    equ 3          ; byte: bit 0 kept on the next level, bit 1 lost with a life
IT_USES     equ 4
IT_CARRY    equ 6          ; the most the player carries
IT_START    equ 8          ; carried when the game starts
IT_NAME     equ 10         ; 8 letters, 0 terminated (10 bytes)
IT_SIZE     equ 20
RC_A        equ 0          ; item + item make RC_N of item RC_OUT
RC_B        equ 2
RC_OUT      equ 4
RC_FLAGS    equ 6          ; byte: bit 0 RC_A is kept, bit 1 RC_B is kept
RC_N        equ 7          ; byte
RC_SIZE     equ 8
ITEM_MAX    equ 16
DROP_GAP    equ 24         ; DO 31: a dropped item comes out this far beside the player
MENU_MAX    equ 40        ; space bar menu entries: tools, items carried, recipes that can be made
IF_LINE     equ $8000      ; a rule line with this bit in its act word is an IF line:
                           ; act = IF_LINE + 0 has / 1 uses / 2 has none / 3 has at least, target = n, value = item
IF_POS      equ $0040      ; with IF_LINE: a position line (version 18) - act = IF_LINE + IF_POS +
                           ; 0 above / 1 below / 2 level with / 3 left of / 4 right of, target = margin
                           ; in pixels, value = actor a (low byte) | actor b (high byte)
IF_CNT      equ $0020      ; with IF_LINE: a counter line (version 19) - act = IF_LINE + IF_CNT +
                           ; 0 is n / 1 is at least n / 2 is below n, target = n (the counter as the
                           ; frame started, v_cnt0)

; variables (version 29: a data block has version 29 only when a rule uses one, else 28 and
; nothing of this): VAR_MAX numbers 0..VAR_TOP that keep their value until a new game starts
; (LG_VARS). WHEN 25: R_A = the variable, R_B = how it is compared (VC_*), R_N = with what.
; DO 47 add / 48 take / 49 set: target = the variable, value = n. DO 50 set to a random number:
; target and value are one long, variable << 28 | from << 14 | to (from <= to).
IF_VAR      equ $0010      ; with IF_LINE: a variable line - act = IF_LINE + IF_VAR + VC_*,
                           ; target = n, value = the variable
VAR_MAX     equ 8
VAR_TOP     equ 9999
VC_IS       equ 0          ; is / 1 is at least / 2 is below / 3 is not / 4 is at most / 5 is more than

; DO 51 shake the screen: target = tenths of a second (1..50), value = X << 8 | Y, pixels
; (0..SHAKE_MAX each). No version change, no header field.
HI_N        equ 5          ; high scores kept (v_hitab)
HI_SIZE     equ 8
SHAKE_MAX   equ 8          ; never more than the smallest HUD strip's lines, or the 16 spare pixels
                           ; of a tile world's picture / 2 (shake_tick)

; message boxes (DO 45 show a message / DO 46 ask a question): the target and value words of
; the DO line are one long, the offset of its DR_* record (no header field: a game without
; one has nothing of this on the disk). ADAM has already cut the text into lines and pages.
DR_BOX      equ 0          ; long: offset of the game's DB_* block
DR_H        equ 4          ; word: lines the box is high
DR_VAR      equ 6          ; byte: where a question's answer goes: 0 the counter, else a variable + 1
DR_NANS     equ 7          ; byte: answers 1..4 (a question), 0 = a message
DR_ANSY     equ 8          ; word: the line in the box of the first answer (the rest DL_LINE apart)
DR_TEXT     equ 10         ; the text: 10 = next line, 12 = next page, 0 = the end; then each
                           ; answer, 0 terminated
DB_FILL     equ 0          ; long: the box's colour $00RRGGBB (COLOR01 inside the box)
DB_INK      equ 4          ; long: the text's (COLOR03)
DB_COP      equ 8          ; long: offset of the copper list with the box in it (cleared memory)
DB_PIX      equ 12         ; long: offset of the box's picture (cleared memory): DL_ONES bytes, then
                           ; the biggest box's lines x 40 bytes. One plane for every machine and depth
DB_SIZE     equ 16
DL_ONES     equ 64         ; plane 1 = one line of set bits shown again and again
DL_TOP      equ 8          ; the first text line in the box
DL_LINE     equ 10         ; lines from one row of text to the next
DL_COL      equ 2          ; text columns 2..37 (36 letters a line)
DL_WAIT     equ 10         ; frames before a press counts

; disk 2 (version 12): level songs that did not go on the game disk. A song's
; music table offset with bit 31 set is a byte offset on disk 2 (a track start).
; Disk 2's first sector holds 'ADM2' and D2_ID. The engine reads it itself (the
; OS is gone): raw MFM tracks by disk DMA from DF1 or DF0, decoded here.
D2_ID       equ 0          ; long: the id disk 2 must carry
D2_RAW      equ 4          ; long: offset (cleared memory after the data) of the raw track buffer
D2_BUF      equ 8          ; long: offset of the song buffer (the biggest disk 2 song, whole tracks)
D2_MAP      equ 12         ; long: offset of the map buffer (a level's tile map, whole tracks), 0 = no
                           ; maps on disk 2 (version 17: a level map table entry with bit 31 set is a
                           ; byte offset on disk 2, read at the level card by map_fetch)
TRK_BYTES   equ 5632       ; 11 sectors of 512
RAW_WORDS   equ 6400       ; read a whole turn of the disk and a bit (12800 bytes)

; named palettes (version 11): each changes some of the backdrop colours of the
; main palette (H_PAL); DO 27 switches to one, fading over some frames, and each
; level can start with one. Palette 0 = the main palette.
PS_N        equ 0          ; word: named palettes
PS_LEVEL    equ 2          ; 10 bytes: the palette each level starts with
PS_OFFS     equ 12         ; PS_N longs: offset of each palette - a word count, then
                           ; { colour index word, 0 word, $00RRGGBB long } each
; colour cycling (version 33, LG_CYC): a word count (up to CYC_MAX), then these: a run of
; backdrop colours whose colours move one place on every CY_RATE frames, round and round
CYC_MAX     equ 4
CY_LO       equ 0          ; the first colour (never 0)
CY_N        equ 2          ; how many (2 or more)
CY_RATE     equ 4          ; frames for a step
CY_BACK     equ 6          ; 0 = up the palette, 1 = down it
CY_SIZE     equ 8
PAL_FADE    equ 128        ; colours a palette can change (the A1200 backdrop's 128)

; title and end screens (version 27, H_SCREENS): one picture sheet with its own
; depth and palette; each of the 4 screens (0 title, 1 lose = game over, 2 level
; complete, 3 game complete) copies a part of it into a 320 x 256 buffer (cleared
; memory after the data) and shows that on its own copper list (scr_cop) with the
; sheet's colours (scr_open / scr_close). Without an entry the screen is text, as
; before. Parts are whole words across (16-pixel steps).
SS_DEPTH    equ 0          ; word: the sheet's bitplanes, 1..5 (A1200 1..8)
SS_BPR      equ 2          ; word: bytes in a sheet line (even)
SS_H        equ 4          ; word: sheet lines
SS_BUFPL    equ 6          ; word: buffer planes = the larger of SS_DEPTH and H_DEPTH (text is drawn into it)
SS_PAL      equ 8          ; long: offset of its palette, 1 << SS_DEPTH longs $00RRGGBB
SS_IMG      equ 12         ; long: offset of the sheet, SS_DEPTH planes of SS_BPR x SS_H bytes
SS_BUF      equ 16         ; long: offset of the screen buffer, SS_BUFPL planes of PLANE_SIZE (cleared memory)
SS_BCON     equ 20         ; word: BPLCON0 for SS_DEPTH planes (ADAM works it out)
SS_ENT      equ 24         ; 4 entries of SE_SIZE: title, lose, level complete, game complete
SE_FLAGS    equ 0          ; word: bit 0 = shown, bit 1 = the screen's text drawn over it
SE_SX       equ 2          ; word: the part's left edge in the sheet, in bytes (even)
SE_SY       equ 4          ; word: its top line in the sheet
SE_WB       equ 6          ; word: its width in bytes (even, 2..40)
SE_H        equ 8          ; word: its height in lines (1..256)
SE_DX       equ 10         ; word: where it goes on the screen, in bytes (even)
SE_DY       equ 12         ; word: and the line
SE_COL      equ 14         ; byte: text colour (a colour of the sheet)
SE_SONG     equ 15         ; byte: song to play while it shows, $ff = none
SE_SIZE     equ 16

; scrolling backdrop (version 9): the 320 x 256 picture (backdrop + hills) loops
; endlessly up, right, down or left behind the actors, under a HUD strip at the
; top (copper split at v_hudlines, as in a tile world). The picture is kept
; twice in each buffer, so moving it is only new bitplane pointers (and the fine
; scroll across): vertically 640 lines of 40 bytes - 64 spare lines, the picture
; at line 64 and again at 320, 64 spare; across 384 lines of 96 bytes - 64 spare
; lines, then lines of 8 spare bytes, the picture at byte 8 and again at 48, 8
; spare. The spare edges take BOBs that are partly off the screen.
SC_DIR      equ 0          ; the way the player flies: 1 up (the picture moves down), 2 right,
                           ; 3 down, 4 left
SC_SPEED    equ 2          ; quarter pixels a frame, 1..16
SC_BUF      equ 4          ; long offset: the buffers (cleared memory after the data), SC_NBUF of
                           ; depth x SCR_PLV (up / down) or SCR_PLH (across) + 16 bytes each
SC_NBUF     equ 8          ; 1, or 3 with BOBs: two displays and the background they are wiped from
SC_MAP      equ 12         ; long offset: a map that scrolls past once (MP_*; flying up), 0 = the
                           ; picture loops (version 10)
SC_SIZE     equ 16
SCR_PLV     equ 25600      ; bytes per plane of a scroll buffer: 640 lines x 40 (up / down)
SCR_PLH     equ 36864      ;                                     384 lines x 96 (across)
SCR_MARG    equ 64         ; spare pixels / lines before the first copy of the picture

; scrolling map (version 10, flying up): MP_COLS tiles of 16 x 16 across (12..20, even; the
; play area, in the middle of the screen - the sides stay black, so there is less to fetch
; and draw) and MP_H down. It scrolls past once, from its bottom to its top, then stops
; (WHEN 15: the boss). Each map line is drawn as it comes into view: map line y goes to ring
; line y & 255 of the picture, in both copies, in every scroll buffer (lines MP_COLS x 2
; bytes). Actor x is across the play area (0 = its left edge). Spawners bring the waves on.
MP_H        equ 0          ; rows of tiles (at least 16)
MP_NT       equ 2          ; tile pictures
MP_IMG      equ 4          ; long offset: NT x depth planes x 16 lines x 2 bytes
MP_MAP      equ 8          ; long offset: H x COLS cells (bytes, or words: MP_FLAGS), the top row first
MP_NSP      equ 12         ; spawners
MP_FLAGS    equ 14         ; bit 0 = map cells are words (more than 256 tiles), else bytes
MP_SP       equ 16         ; long offset: NSP x SP_SIZE, in the order they go off
MP_COLS     equ 20         ; tiles across: the play area (12..20, even)
MP_SIZE     equ 24
SP_TRIG     equ 0          ; it goes off when the view's top (map pixel line) reaches this
SP_X        equ 2          ; where the first one starts on the screen
SP_Y        equ 4
SP_ACT      equ 6          ; the actor (its copies come out in turn)
SP_N        equ 8          ; how many, one after another
SP_GAP      equ 10         ; frames between them
SP_PAT      equ 12         ; byte: flight pattern 0..5, $ff = the actor's own
SP_EDGE     equ 13         ; byte: the edge it comes in from, 0 top 1 right 2 bottom 3 left
SP_DX       equ 14         ; each next one starts this many pixels further along its edge
SP_SIZE     equ 16
SPQ_MAX     equ 8          ; waves going out at once

; custom HUD (UI_*): a panel strip of ROWS text rows at the top or bottom, its
; picture (the backdrop with the panel frame baked in), a font and the fields
UI_FLAGS    equ 0          ; bit 0 on, bit 1 at the bottom (the top in a tile world), bit 2 (version 30) the
                           ; standard HUD in its own row, with the fields as well (a boss bar next to it)
UI_ROWS     equ 2          ; height in text rows (8 lines each), 1..6
UI_NF       equ 4          ; number of fields
UI_FONT     equ 8          ; long offset: 64 x 8 bytes font (characters 32..95), 0 = the built-in one
UI_PANEL    equ 12         ; long offset: panel picture, depth planes x ROWS x 8 lines x 40 bytes, 0 = none
UI_FIELDS   equ 16         ; NF x F_SIZE bytes (F_*)
F_TYPE      equ 0          ; 0 text, 1 score, 2 lives, 3 goal, 4 tile carried, 5 level, 6 tool,
                           ; 7 item count, 8 health, 9 time left, 10 counter, and (version 30)
                           ; 11 variable (F_DIGITS high byte = which, 255 none), 12 boss: its name
                           ; (F_DIGITS columns) and a bar of the hits it has left
F_COL       equ 2          ; text column 0..39
F_ROW       equ 4          ; row in the panel
F_COLOUR    equ 6
F_SHADOW    equ 8          ; shadow colour (down and right one pixel), -1 = none
F_DIGITS    equ 10         ; digits of the number
F_LABEL     equ 12         ; 20 bytes: label before the value, or the text (0 ends it)
F_NUMCOLOUR equ 32         ; number colour, -1 uses F_COLOUR
F_BAR       equ 32         ; (IM_BAR, in place of F_NUMCOLOUR) word: from the UI block to the bar's
                           ; BR_FULL (word: the value of a full bar, 0 = the boss's), then 9 cells as
                           ; F_ICON's: 0 to 8 pixels filled
F_ICON      equ 34         ; long offset: the field's icon (version 28), 0 = none. Cells of 8 x 8:
                           ; 8 mask bytes (1 = the icon's pixel, 0 = the panel shows), then
                           ; H_DEPTH x 8 plane bytes; 1 cell, or 4 (16 x 16: top left, top right,
                           ; bottom left, bottom right). A repeat field: its 'empty' picture next.
F_IMODE     equ 38         ; byte: bit 0 repeat (the icon value times, up to F_IMAX, the rest
                           ; empty; no number), bit 1 16 x 16 (two columns, two rows),
                           ; bit 3 a bar in place of the number (version 30)
F_IMAX      equ 39         ; byte: a repeat field's places or a bar's columns, 1..40
F_SIZE      equ 40
IM_REPEAT   equ 0          ; F_IMODE bits (draw_icon also takes IM_NOLOW in d4)
IM_BIG      equ 1
IM_NOLOW    equ 2          ; draw_icon: leave out a 16 x 16 icon's bottom half (the panel's last row)
IM_BAR      equ 3

; tile world (version 6): a map of 16 x 16 tiles that scrolls both ways
; behind the actors, with a HUD strip at the top of the screen
T_W         equ 0          ; map width in tiles (at least T_NCOL)
T_H         equ 2          ; map height in tiles (at least T_NROW)
T_NT        equ 4          ; tile types 1..512 (tile 0 is empty air: colour 0, the sky shows)
T_FLAGS     equ 6          ; bit 0 = the player digs (fire + direction) and places tiles (fire);
                           ; bit 2 = a map per level: T_MAP -> 10 longs, level n's map (0 = level 1's) (v16);
                           ; bit 1 = map cells are words (more than 256 tile types), else bytes
                           ; bit 3 = fixed screen: play within the top-left 320 x 256 pixels
T_IMG       equ 8          ; long offset: tile pictures, NT x depth planes x S lines x S/8 bytes
T_MAP       equ 12         ; long offset: the map as designed, W x H cells
T_WMAP      equ 16         ; long offset: the map as played (memory cleared at load, after the data)
T_BUF       equ 20         ; long offset: the scrolling picture, depth planes (cleared memory)
T_BUFPL     equ 24         ; long: bytes per plane of the scrolling picture (2 x T_RING)
T_SIZE      equ 28         ; tile size S in pixels: 8, 16, 32 or 64
T_SHIFT     equ 30         ; log2 S: 3..6
T_LINE      equ 32         ; bytes per line of the scrolling picture: NCOL x S / 8
T_NCOL      equ 34         ; tiles across the scrolling picture: 320 / S + 2
T_NROW      equ 36         ; tiles down it: 256 / S + 2
T_NTOOL     equ 38         ; tools in the space bar menu, 0 = none (fire + direction digs, fire places)
T_RING      equ 40         ; long: NROW x S x LINE - the picture is a ring this big, kept twice
T_ANIM      equ 44         ; long offset: animated tiles (TA_*), 0 = none (version 15)
T_PROPS     equ 48         ; NT x 8 bytes (TP_*), then NT x 4 bytes of names for the HUD,
                           ; then NTOOL x 12 bytes of tools (TL_*)
TL_ACT      equ 0          ; byte: flags - bit 0 = Auto (a weapon swings by itself at whatever it may strike)
                           ; byte +1: what fire does: 0 dig (pickaxe), 1 build with the tile carried (hammer),
                           ; 2 put tile TL_TILE where the player stands (ladder, torch), 3 weapon (sword)
TL_TILE     equ 2          ; the tile it puts down; a weapon: its reach in pixels
TL_NAME     equ 4          ; 8 bytes, 0 ends it early
TL_SIZE     equ 12
TP_FLAGS    equ 0          ; byte: bit 0 solid, bit 1 can be dug, bit 2 counts towards the level goal,
                           ; bit 3 ladder (a platform player climbs it), bit 4 taken when the player
                           ; touches it (as if dug: points, sound, goal, leaves TP_BECOMES), bit 6 hurts
                           ; (touch_tiles); bit 7 bouncy (a platform player landing on it springs
                           ; up, tile_bounce);
                           ; bit 5 (set by the engine) = its picture changed, redraw it in view
TP_SOUND    equ 1          ; byte: sound 0..63, $ff = none
TP_HARD     equ 2          ; frames of digging it takes
TP_POINTS   equ 4          ; score for digging it
TP_BECOMES  equ 6          ; the tile left behind when it is dug
; animated tiles (version 15, ADAM Pro): a tile type that shows other tile
; types' pictures in turn. The map and the physics keep the tile type; only
; the picture draw_cell draws changes. The block is in the data, and the
; engine writes into it as the game runs (TA_PICS, TR_CNT..TR_DIR)
TA_N        equ 0          ; animated tile types, 1..TILE_ANIM_MAX
TA_PICS     equ 4          ; NT words: the picture each tile type shows now (written 0..NT-1),
                           ; then TA_N records (TR_*)
TR_TILE     equ 0          ; the animated tile type
TR_RATE     equ 2          ; frames each picture shows, 1..250
TR_MODE     equ 4          ; byte: 0 loop, 1 ping-pong
TR_NFR      equ 5          ; byte: pictures 2..8
TR_FR       equ 6          ; 8 words: the pictures (tile types) in order
TR_CNT      equ 22         ; frames until the next picture
TR_STEP     equ 24         ; the picture showing (0..NFR - 1)
TR_DIR      equ 26         ; ping-pong: +1 / -1
TR_SIZE     equ 28
TANIM_DRAW  equ 16         ; redraws a frame, in eighths of a tile size (8 tiles of 16, 2 of 64)
HUD_LINES   equ 8          ; the standard HUD strip above a tile world (v_hudlines: the custom one)
;  The scrolling picture is 22 x 18 tiles round the camera. Tile (c, r) is at
;  buf + r * 16 * 44 + (c + 1) * 2: moving right one tile only moves the
;  bitplane pointers on by 2 bytes, and the new column on the right lands on
;  the memory the column that just left on the left used (one line down), so
;  scrolling across the whole map needs only W x 2 bytes more. Moving down
;  works the same way with whole lines. Each step draws one new column or row.

; music table (offsets from data_start like every header long)
M_NSONGS    equ 0          ; word: number of songs 0..4
M_LEVEL     equ 4          ; 10 bytes: song per level, $ff = none (single screen: entry 0)
M_SONGS     equ 16         ; nsongs x { long offset of the MOD bytes, long length }

; actor record
A_X         equ 0
A_Y         equ 2
A_ROLE      equ 4
A_SPD       equ 6
A_VIS       equ 8
A_LEFT      equ 10
A_UP        equ 12         ; a shot (role 9): its aim - 0 the way the shooter goes, 1 up, 2 down,
                           ; 3 left, 4 right, 5 at the player, 6 a homing missile (seeks the
                           ; nearest thing it can hit; the player fires v_miss of them)
A_BX0       equ 14
A_BY0       equ 16
A_BX1       equ 18
A_BY1       equ 20
A_SPR       equ 22         ; long offset of this actor's hardware sprite block
A_CHAN      equ 26         ; hardware sprite channel 0..7 (colour pair = channel / 2); bit 3 (CHAN_ATT, version 31) =
                           ; a 16-colour sprite: two attached sprites, this even channel and the next; every
                           ; image is then two sprite blocks, the odd sprite's ATT_OFF bytes after the even one's
A_SPR2      equ 28         ; long offset of a hopper's crouch frame, 0 = none
A_CARRY     equ 32         ; bit 0 = the player can pick it up (fire) and throw it (fire again);
                           ; bit 1 = it can be stood on (a moving platform, plat_stand);
                           ; bit 2 = a patrol (role 2 / 3) goes diagonally (CARRY_DIAG, move_actors .diag);
                           ; bit 3 = a column: its last row goes on to the floor, its sides are walls (CARRY_COL);
                           ; bit 4 = a patrol slows down at its ends and is fastest in the middle (CARRY_EASE);
                           ; bit 5 = solid: a wall to the player (CARRY_SOLID, solid_walls; bit 1 is set too);
                           ; byte 0 = a patrol's distance / 8 from where it starts (pat_lim), 0 = edge to edge
A_AMODE     equ 34         ; animation flags: bit 0 = 8 directions (table has 12 entries),
                           ; bit 1 = Fire animations for the player (table has 21 entries),
                           ; bit 2 = Hit and Die: two more entries after those (DO 26)
A_FROM      equ 36         ; first level this actor appears on (1..10)
A_FAST      equ 38         ; +1 speed every N levels, 0 = never
A_BOB       equ 40         ; 1 = BOB: A_SPR / A_SPR2 / frames are BOB images, A_CHAN is unused
A_XMAX      equ 42         ; furthest right it goes: 320 - width
A_YMAX      equ 44         ; furthest down it goes: 256 - height
A_BSIZE     equ 46         ; BOB: BLTSIZE (height << 6) | (width in words + 1), 0 for a sprite
A_ANIM      equ 48         ; long offset of the animation table, 0 = one frame (A_SPR)
A_PAT       equ 52         ; a flyer (role 10): 0 straight, 1 wave, 2 zigzag, 3 homes in on the player,
                           ; 4 moves with the scenery, 5 flies in to its place, then patrols across (a boss)
A_ENTER     equ 54         ; a flyer: byte +1 = the edge it comes in from: 0 top, 1 right, 2 bottom, 3 left;
                           ; byte 0 bit 0 = it comes back in when it has flown off the far edge
A_HP        equ 56         ; hits a shot needs to destroy it (1 = one); until then it flashes and WHEN 11 waits
A_RANK      equ 58         ; an option (role 11): 1 = the first behind the player, 2 the next ...
A_TYPE      equ 60         ; the first of its copies (itself when it has none). Rules, spawners and
                           ; shots name the first; a rule acts on the copy that made it fire (v10)
A_FIRE      equ 62         ; the shot it fires by itself, -1 = none
A_FRATE     equ 64         ; frames between its volleys
A_FPAT      equ 66         ; its volley: 0 the shot's own aim, 1 at the player, 2 three at the
                           ; player, 3 a ring of 8, 4 three fanned the shot's own way
A_JUMP      equ 68         ; platform player launch speed, in 1/16 pixels per frame
A_LAST      equ 70         ; last level this actor appears on (A_FROM..10; v21), or (v25) bit 15
                           ; set: bits 0..9 = the levels it is on (bit 0 = level 1), A_FROM unused
A_OFF       equ 72         ; set by init_actors at each level start: 1 = not on this level
                           ; (before A_FROM or after A_LAST, or its bit clear), 0 = on it. Written as 0.
ACT_SIZE    equ 74
CHAN_ATT    equ 3          ; bit in A_CHAN + 1: a 16-colour sprite (two attached hardware sprites)
CARRY_DIAG  equ 2          ; bit in A_CARRY + 1 (the low byte): a diagonal patrol
CARRY_COL   equ 3          ; bit in A_CARRY + 1: a column - a BOB that reaches the floor (col_*)
CARRY_EASE  equ 4          ; bit in A_CARRY + 1: a patrol eases in and out at its ends (ease_step)
CARRY_JUMP2 equ 6          ; bit in A_CARRY + 1: the platform player jumps with the second button, not fire (version 32)
CARRY_SOLID equ 5          ; bit in A_CARRY + 1: a wall the player stops against (solid_walls)

; animation table (data block version 8; version 5 introduced animations): 4 entries - 0 Idle (standing still),
; 1 Walk (moving), 2 Jump (in the air going up), 3 Fall (in the air coming
; down; Jump and Fall only for platform players, hoppers and fallers). ADAM
; fills empty animations in from the others, so every entry has 1..16 frames.
; With 8 directions (A_AMODE bit 0) 8 more follow: 4 N, 5 NE, 6 E, 7 SE, 8 S,
; 9 SW, 10 W, 11 NW, used instead of Walk; ADAM bakes any turning round into
; their frames. An entry with mode 3 ('stand facing') shows frame 1 of the
; direction the actor last moved in.
; With Fire animations (A_AMODE bit 1) 9 more follow: 12 Fire (no direction),
; 13..20 Fire + N .. NW. While the player holds fire they are picked from the
; joystick direction instead of the movement (digging, shooting, swinging).
AN_N        equ 0          ; number of frames 1..16
AN_RATE     equ 2          ; 50ths of a second per frame (2..30)
AN_MODE     equ 4          ; 0 = loop, 1 = once (stays on the last), 2 = ping-pong, 3 = stand facing (8 directions)
AN_RIGHT    equ 8          ; 16 longs: frame offsets facing right
AN_LEFT     equ 72         ; 16 longs: facing left (the same frames when not flipped)
ANIM_SIZE   equ 136

; BOB image (ADAM Pro): 16, 32, 48 or 64 pixels wide (w words) and h lines -
; w x h mask words, then depth x w x h words of bitplanes

; rule record
R_WHEN      equ 0
R_A         equ 2
R_B         equ 4
R_N         equ 6
R_ACT       equ 8
R_TGT       equ 10
R_VAL       equ 12
R_NAND      equ 14         ; AND DO lines that follow this rule (8 bytes each: act, target, value, 0)
RULE_SIZE   equ 16
AND_SIZE    equ 8
RULES_MAX   equ 128        ; rules (cards) on the disk - one latch each

; game block (levels, goal, title)
G_NLEVELS   equ 0          ; number of levels, 0 = no levels
G_TERRAIN   equ 2          ; 1 = draw the hills from the height maps
G_COLS      equ 4          ; 4 words: edge, grass, soil, speck colour
G_GOAL      equ 12         ; things to collect per level, 0 = no goal counter
G_TITLE     equ 14         ; 1 = title screen
G_LABEL     equ 16         ; 8 bytes, e.g. "GEMS"
G_TITLE1    equ 24         ; 40 bytes, big title line
G_TITLE2    equ 64         ; 40 bytes, small line under it
G_LEVTXT    equ 104        ; 16 bytes, e.g. "LEVEL"
G_HEIGHTS   equ 120        ; nlevels x 320 words

PLANE_SIZE  equ 10240      ; 320 x 256 / 8
SPR_H       equ 24
ATT_OFF     equ SPR_H*4+8  ; from an attached pair's even sprite block to its odd one
SFX_PERIOD  equ 322        ; ~11015 Hz on PAL
SCORE_MAX   equ 99999
; v_hudq: which HUD fields changed (bit = custom HUD field type); hud_q redraws only their digits
HQ_SCORE    equ 1<<1
HQ_LIVES    equ 1<<2
HQ_GOAL     equ 1<<3
HQ_TILE     equ 1<<4
HQ_ITEMS    equ 1<<7
HQ_HEALTH   equ 1<<8
HQ_TIME     equ 1<<9
HQ_COUNT    equ 1<<10
HQ_VAR      equ 1<<11       ; only variable v_hudvar's fields
HQ_BOSS     equ 1<<12
GRAVITY     equ 4          ; 1/16 pixel per frame per frame
MAX_FALL    equ 96
HOP_SQUAT   equ 14         ; frames a hopper crouches before it jumps
HOP_JUMP    equ 52         ; hopper jump speed (+8 per speed step)
HOP_GRAVITY equ 2
SAFE_TIME   equ 150        ; 3 seconds of flashing immunity
MOMENT      equ 25         ; 'show for a moment' = half a second
SWING_TIME  equ 14         ; a weapon swing lasts this many frames
SWING_COOL  equ 22         ; and the next can start this many frames after it began
THROW_VX    equ 4          ; a throw: pixels a frame across
THROW_VY    equ 44         ; and up (1/16 pixels a frame), then gravity brings it down
HIT_MAX     equ 8          ; thrown-actor and shot hits remembered in a frame (WHEN 11)
ROLE_SHOT   equ 9          ; a shot: hidden until a Shoot rule fires it, flies straight, hides when it
                           ; hits something or leaves the screen
SHOT_FLY    equ 3          ; v_thr of a shot in flight
ROLE_FLY    equ 10         ; a flyer: comes in from an edge and flies across the screen (shoot 'em up waves)
ROLE_OPT    equ 11         ; an option (multiple): hidden until a Power up rule adds it, then it follows
                           ; the player's trail and fires a shot whenever the player does
ROLE_FX     equ 12         ; an effect: hidden until DO 24 sets it off, plays its Idle animation once
                           ; where it was set off, then hides (explosions, sparks)
OPT_GAP     equ 10         ; trail steps between the player and each option
POWER_MAX   equ 3          ; firepower 0 one shot, 1 two side by side, 2 three spread, 3 four
HIT_FLASH   equ 8          ; frames a tough actor flashes white when a shot hits it
MISS_MAX    equ 2          ; homing missiles the player can fire at once

; ---------------- engine variables (offsets from V) ----------------
; Per-actor state is one ACTV_SIZE record per actor, starting at V. a5 =
; V+128, so a field is v_xx(a5,Dn) with Dn = actor * ACTV_SIZE (actor << ACTV_SHIFT):
; the field offsets (-128..-1) fit the signed 8-bit displacement and the
; index register carries the actor. Scalars follow the MAX_ACT records.
MAX_ACT     equ 32
ACTV_SIZE   equ 128
ACTV_SHIFT  equ 7
            rsset   -128
v_ax        rs.w 1
v_ay        rs.w 1
v_spd       rs.w 1
v_vis       rs.w 1
v_dx        rs.w 1
v_dy        rs.w 1
v_px        rs.w 1
v_py        rs.w 1
v_vy        rs.w 1         ; vertical speed in 1/16 pixels per frame
v_ysub      rs.w 1
v_tmr       rs.w 1
v_gnd       rs.w 1         ; 1 = standing on the ground
v_squat     rs.w 1         ; hopper squat countdown before a jump
v_life      rs.w 1         ; frames until a 'shown for a moment' actor hides
v_safe      rs.w 1         ; frames of flashing immunity left
v_fofs      rs.l 1         ; offset of the frame shown now (bob_draw draws it)
v_aset      rs.w 1         ; animation playing: 0 Idle, 1 Walk, 2 Jump, 3 Fall, -1 = none yet
v_astart    rs.w 1         ; v_anim when it started
v_face      rs.w 1         ; 1 = facing left
v_dir       rs.w 1         ; 8 directions: last direction moved, 0 N .. 7 NW
v_ox        rs.w 1         ; where it was at the start of this frame (tile walls)
v_oy        rs.w 1
v_thr       rs.w 1         ; thrown: 0 no, 1 flying, 2 flying but spent (it hit something), 3 a shot flying
v_tvx       rs.w 1         ; thrown: pixels a frame across
v_tvy       rs.w 1         ; a shot: pixels a frame down
v_owner     rs.w 1         ; a shot: the actor that fired it (it never hits that one)
v_pool      rs.w 1         ; a shot: the actor the Shoot rule names (WHEN 11 hits report this one)
v_mdx       rs.w 1         ; the way it last moved: -1 / 0 / 1 across (a shot's aim 0)
v_mdy       rs.w 1         ;                        -1 / 0 / 1 down
v_base      rs.w 1         ; a flyer: the line across it weaves round (wave), where it came in
v_hp        rs.w 1         ; shot hits it can still take (A_HP)
v_hitf      rs.w 1         ; frames of the white hit flash left
v_spd0      rs.w 1         ; its speed at the level start (the player: before speed power-ups)
v_pat       rs.w 1         ; a flyer: its pattern (A_PAT, or its spawner's)
v_edge      rs.w 1         ; a flyer: byte +1 its edge, bit 8 = it comes back (A_ENTER, or its spawner's)
v_ftmr      rs.w 1         ; frames until it fires by itself again
v_xsub      rs.w 1         ; a shot: 1/16 pixels owed across (v_ysub: down)
v_aplay     rs.w 1         ; DO 26: playing Hit (0) or Die (1) once, -1 = none
v_aendk     rs.w 1         ; which one it finished (WHEN 16)
v_ael       rs.w 1         ; its animation: 50ths counted since it started (place_sprites)
v_arem      rs.w 1         ;   50ths into this step
v_astep     rs.w 1         ;   steps since it started
v_afr       rs.w 1         ;   steps into its cycle (loop: n, ping-pong: 2n - 2)
v_onp       rs.w 1         ; standing on actor n - 1 that can be stood on (plat_stand), 0 = not
v_plx       rs.w 1         ; an actor that can be stood on: where it was before move_actors
v_ply       rs.w 1
v_hold      rs.w 1         ; DO 36: stuck to actor n - 1 (it rides with it), 0 = free
v_hox       rs.w 1         ; and where it sits from that actor's corner
v_hoy       rs.w 1
v_still     rs.w 1         ; DO 41: 1 = stopped where it is (move_actors leaves it), DO 42: 0
v_stamp     rs.w 1         ; a column drawn into the background (col_stamp), at v_stx / v_sty
v_stx       rs.w 1
v_sty       rs.w 1
            ifgt    __RS-(-128+ACTV_SIZE)
            fail    "per-actor variables do not fit in ACTV_SIZE"
            endc
            rsset   -128+MAX_ACT*ACTV_SIZE
v_anim      rs.w 1
v_joyprev   rs.w 1
v_jumped    rs.l 1         ; bit per actor that jumped this frame
v_aended    rs.l 1         ; bit per actor that finished its Hit / Die this frame (WHEN 16)
v_level     rs.w 1         ; 1..10
v_goal      rs.w 1
v_work      rs.l 1
v_game      rs.l 1         ; game block address, 0 = none
v_text      rs.b 32
v_gradfix   rs.w 1
v_joy       rs.w 1
v_fcount    rs.w 1
v_sectick   rs.w 1
v_lives     rs.w 1
v_score     rs.l 1
v_bg        rs.l 1
v_pfade     rs.w 1         ; palette fade: frames left, 0 = none
v_pftot     rs.w 1         ; and how many it takes
v_palout    rs.w 1         ; 1 = v_colhi / v_collo have colours the registers do not (pal_flush)
v_d2song    rs.w 1         ; disk 2: the song in the buffer, -1 = none
v_d2map     rs.l 1         ; disk 2: the level map in the map buffer (its table entry, bit 31 set), -1 = none
v_d2drv     rs.w 1         ; the drive disk 2 was last found in, -1 = not yet
v_dcyl      rs.w 4         ; each drive's head: cylinder, -1 = not known
v_curpal    rs.l PAL_FADE  ; the backdrop colours shown now
v_frompal   rs.l PAL_FADE  ; a fade goes from these ...
v_tgtpal    rs.l PAL_FADE  ; ... to these
v_cyc       rs.l 1         ; colour cycles: their list (CY_*, after its count), 0 = none
v_cycnum    rs.w 1         ;   how many
v_cycw      rs.w CYC_MAX   ;   frames until each one's next step
v_cyco      rs.w CYC_MAX   ;   how many places it has moved
v_cycmap    rs.b PAL_FADE  ;   1 = this colour is in one: only cyc_put sets it
v_colhi     rs.w PAL_FADE  ; what each backdrop colour's register holds, or is to hold: $0RGB
v_collo     rs.w PAL_FADE  ;   and the low nibbles (AGA)
v_rand      rs.l 1
v_logic     rs.l 1         ; logic block address (LG_*), 0 = none
v_counter   rs.w 1         ; DO 32 adds one, WHEN 21 fires at n and starts it again
v_cnt0      rs.w 1         ; the counter when run_rules started this frame (IF counter lines)
v_health    rs.w 1         ; health left (LG_HEALTH a life), 0 = no health
v_tleft     rs.w 1         ; seconds of the level's time limit left, 0 = none / ran out
v_tout      rs.w 1         ; 1 for the frame the time ran out (WHEN 22)
v_gdone     rs.w 1         ; 1 = the level's goal is reached and WHEN 24 rules decide (0 at level start)
v_music     rs.l 1         ; music table address, 0 = no music
v_song      rs.w 1         ; song playing, -1 = none
v_sfx       rs.b 12        ; ptplayer sfx structure: ptr.l len.w per.w vol.w cha.b pri.b
v_disp      rs.l 1
v_digits    rs.b 8
v_opaque    rs.w 1
v_font      rs.l 1         ; the font text is drawn with
v_shadow    rs.w 1         ; shadow colour of the text drawn now, -1 = none
v_ui        rs.l 1         ; custom HUD block, 0 = the standard HUD
v_hudrow0   rs.w 1         ; text row of the HUD on the normal display
v_hudlines  rs.w 1         ; lines of the HUD strip above a tile world
v_latch     rs.w RULES_MAX
v_disp2     rs.l 1         ; BOBs: second display buffer, 0 = no BOBs (one display, v_disp)
v_back      rs.l 1         ; BOBs: backdrop + hills + HUD, copied back where a BOB was
v_dd2       rs.l 1         ; v_disp2 - v_disp (0 without BOBs): text goes to both displays
v_ddk       rs.l 1         ; v_back - v_disp  (0 without BOBs): and into the background
v_draw      rs.l 1         ; BOBs: the display being drawn (not on screen)
v_bobbuf    rs.w 1         ; 0 = v_draw is v_disp, 1 = v_disp2
v_drawn     rs.w 1         ; 1 = v_draw is ready to show
v_bobn      rs.w 2         ; BOBs drawn into each display
v_bobold    rs.w 4*MAX_ACT ; where they were (byte offset in a plane, BLTSIZE), to wipe them
v_tiles     rs.l 1         ; tile world block, 0 = none
v_wmap      rs.l 1         ; the map as played
v_tbuf      rs.l 1         ; scrolling picture, plane 0
v_tbufpl    rs.l 1         ; bytes per plane of it
v_timg      rs.l 1         ; tile pictures
v_tbytes    rs.w 1         ; bytes per tile picture (depth x S x S / 8)
v_tsz       rs.w 1         ; tile size S (8, 16, 32, 64)
v_tsh       rs.w 1         ; log2 S
v_tline     rs.w 1         ; bytes per line of the scrolling picture
v_tncol     rs.w 1         ; tiles across it
v_tnrow     rs.w 1         ; tiles down it
v_tring     rs.w 1         ; its ring size in bytes (one copy)
v_tcell     rs.w 1         ; 1 when map cells are words
v_tw        rs.w 1
v_th        rs.w 1
v_tplayw    rs.w 1         ; playable tile counts (rendering and map storage keep v_tw/v_th)
v_tplayh    rs.w 1
v_tfixed    rs.w 1
v_camx      rs.w 1         ; camera: map pixel at the top left of the screen
v_camy      rs.w 1
v_tx0       rs.w 1         ; tiles drawn in the scrolling picture: NCOL x NROW from here
v_ty0       rs.w 1
v_tmode     rs.w 1         ; 1 while the tile world is on screen
v_ttouch    rs.w 1         ; 1 when a tile type is taken when touched or hurts (tiles_on; touch_tiles)
v_tbx0      rs.w 1         ; touch_tiles: the player's box less a pixel all round (map pixels)
v_tbx1      rs.w 1
v_tby0      rs.w 1
v_tby1      rs.w 1
v_tbs       rs.w 1         ; touch_tiles: the tile size in pixels
v_tanim     rs.l 1         ; animated tiles (TA_*), 0 = none
v_tpic      rs.l 1         ; their TA_PICS: tile type -> picture, 0 = none
v_tarow     rs.w 1         ; animated tiles: next row of the view to redraw, -1 = none
v_csplit    rs.l 1         ; copper moves at the HUD split: the bitplane pointers
v_ccon      rs.l 1         ;   and the value word of its BPLCON1 (fine scroll)
v_hudrow    rs.w 1         ; text row of the HUD
v_sel       rs.w 1         ; tile the player places (the last one dug)
v_digt      rs.w 1         ; frames spent digging v_digc
v_digc      rs.l 1         ; map cell being dug, -1 = none
v_inv       rs.w 512       ; tiles the player carries
v_key       rs.w 1         ; key pressed this frame: $100 + raw key code, 0 = none
v_kslots    rs.w 1         ; bit i = the key LG_KEYS[i] is down (read_key / key_note); 10, 11 = LG_KEY2
v_btn2      rs.w 1         ; 1 = the game uses the second button (version 32)
v_tool      rs.w 1         ; tool in use (T_NTOOL > 0)
v_menu      rs.w 1         ; 1 while the tool menu is open (the game waits)
v_msel      rs.w 1         ; tool picked in the menu
v_fwait     rs.w 1         ; 1 = fire chose a tool: it does nothing until let go
v_swing     rs.w 1         ; frames of the player's weapon swing left (Fire animation)
v_swcool    rs.w 1         ; frames until the weapon can swing again
v_struck    rs.l 1         ; bit per actor the player's weapon struck this frame (WHEN 10)
v_sbox      rs.w 4         ; the swing's reach: left, right, top, bottom (map pixels)
v_carry     rs.w 1         ; actor the player carries, -1 = none
v_picked    rs.w 1         ; actor picked up this frame, -1 = none (WHEN 12)
v_hitn      rs.w 1         ; thrown-actor hits this frame
v_hits      rs.b 2*HIT_MAX ; each: thrown actor, actor it hit
v_hitmask   rs.l MAX_ACT   ; per shot actor: bit per actor a WHEN 11 rule names it hitting (0 = any)
v_sblk      rs.l 1         ; scrolling backdrop block, 0 = none
v_scr       rs.w 1         ; the way it scrolls now (SC_DIR), 0 = not scrolling
v_sacc      rs.w 1         ; quarter pixels owed
v_spos      rs.w 1         ; the view's place in the picture: 0..255 down / 0..319 across
v_dpos      rs.w 1         ; BOBs: v_spos when v_draw was drawn (bob_flip shows it there)
v_sdx       rs.w 1         ; how far the scenery moved this frame, across
v_sdy       rs.w 1         ;                                       down
v_sbuf      rs.l 1         ; first scroll buffer
v_shbuf     rs.l 1         ; the buffer the split shows, and where (scroll_show)
v_shpos     rs.w 1
v_aimx      rs.w 1         ; act_shoot: the way the volley flies, -1 / 0 / 1 across
v_aimy      rs.w 1         ;                                              down
v_vside     rs.w 1         ; shoot_one: pixels to the side of the aim it starts
v_vspr      rs.w 1         ;            -1 / 0 / 1: it veers to that side (spread)
v_bzero     rs.w 1         ; bob_draw: planes drawn empty under the mask (D = ~AC)
v_bfull     rs.w 1         ;           planes drawn solid under the mask (D = A + C)
v_sstride   rs.l 1         ; bytes from one scroll buffer to the next
v_split     rs.w 1         ; 1 = the copper switches bitplanes under the HUD strip (tile world, scrolling)
v_smod      rs.w 1         ; the modulo below the split
v_bob       rs.w 1         ; 1 = BOBs are drawn now
v_bufa      rs.l 1         ; BOBs: the two displays taken in turn
v_bufb      rs.l 1
v_bpr       rs.w 1         ; BOB displays: bytes per line
v_plsz      rs.l 1         ;               bytes per plane
v_bx0       rs.w 1         ; pixel in the BOB display at the screen's top left (scrolling)
v_by0       rs.w 1
v_ltime     rs.w 1         ; seconds since the level started (WHEN 13)
v_power     rs.w 1         ; firepower 0..POWER_MAX (kept from level to level)
v_pspd      rs.w 1         ; speed power-ups the player has
v_nopt      rs.w 1         ; options the player has
v_trn       rs.w 1         ; the player's trail: the newest entry
v_trail     rs.l 64        ; x, y words
v_map       rs.l 1         ; scrolling map block, 0 = none
v_mimg      rs.l 1         ; its tile pictures
v_mmap      rs.l 1         ; its map
v_tbm       rs.w 1         ; bytes a tile picture (depth x 32)
v_mword     rs.w 1         ; 1 = map cells are words
v_mcols     rs.w 1         ; the map's tiles across
v_arec      rs.l MAX_ACT   ; each actor's record (actor_rec reads it: no multiply)
v_vismask   rs.l 1         ; move_actors: bit per actor shown when it started (shot_hits)
v_platall   rs.l 1         ; bit per actor that can be stood on (A_CARRY bit 1)
v_platm     rs.l 1         ;   ... of those, the ones shown this frame (plat_save)
v_colall    rs.l 1         ; bit per column actor (A_CARRY CARRY_COL; col_walls)
v_solall    rs.l 1         ; bit per solid actor (A_CARRY CARRY_SOLID; solid_walls)
v_swb       rs.w 4         ; solid_walls: the wall being tested - left, right, top, bottom
v_hudkeep   rs.w 1         ; 1 = actors keep out of the HUD: between these two lines
v_ytop      rs.w 1         ;   0, or the line under a HUD at the top
v_ybot      rs.w 1         ;   256, or the first line of one at the bottom
v_colbot    rs.w 1         ; the line columns stand on: 256, or the top of a HUD in the bottom half (and of
                           ;   the boss row above the standard one)
v_bext      rs.w 1         ; bob_blit: rows of column under the frame
v_bnh       rs.w 1         ;           rows of the frame drawn
v_bline     rs.w 1         ;           bytes per image line
v_bwds      rs.w 1         ;           words the blit covers
v_boff      rs.l 1         ;           byte offset of the first word drawn
v_hbx0      rs.w 1         ; shot_hits: the shot's box
v_hbx1      rs.w 1
v_hby0      rs.w 1
v_hby1      rs.w 1
v_pw        rs.w 1         ; the play area's width in pixels (320, or a map's MP_COLS x 16)
v_xoff      rs.w 1         ; its left edge on the screen (sprites)
v_sbpr      rs.w 1         ; scroll buffers: bytes per line
v_splsz     rs.l 1         ;                 bytes per plane
v_ddfs      rs.w 1         ; a narrow map: DDFSTRT / DDFSTOP under the HUD split (0 = full width)
v_ddfe      rs.w 1
v_spn       rs.w 1         ; the next spawner to go off
v_spq       rs.l 2*SPQ_MAX ; waves going out: spawner address, then words left, frames to the next
v_mend      rs.w 1         ; 1 = the map has scrolled to its top (WHEN 15)
v_miss      rs.w 1         ; homing missiles the player fires at once (0..MISS_MAX)
v_aprec     rs.w 1         ; shoot_one: 1 = fly v_avx / v_avy, not v_aimx / v_aimy
v_avx       rs.w 1         ;            1/16 pixels a frame across
v_avy       rs.w 1         ;                                down
v_rta       rs.w 1         ; the rule firing: its actors a / b
v_rtb       rs.w 1
v_cta       rs.w 1         ; the copies of them that made it fire, -1 = none
v_ctb       rs.w 1
v_ptm       rs.l 1         ; a bit for every actor that touches the player now (ptouch_mask)
v_ptok      rs.w 1         ; 0 = v_ptm is not made yet (or a DO has run since), 1 = made, -1 = not usable
v_vbn       rs.w 1         ; vertical blanks since this frame started (vb_poll; the 25 frames a second lock)
v_hudq      rs.w 1         ; draw_hud: 0 = everything, else HQ_* bits = only those fields' digits (hud_q)
v_spalt     rs.w 1         ; DO 25: the way the next one breaks off
v_items     rs.l 1         ; items block, 0 = none
v_icnt      rs.w ITEM_MAX  ; how many of each item the player carries
v_iuse      rs.w ITEM_MAX  ; uses left on the one in use (IT_USE 2)
v_igot      rs.w 1         ; bit per item the player got this frame
v_igotp     rs.w 1         ; ... last frame (WHEN 17 sees these)
v_useit     rs.w 1         ; item picked in the space bar menu to use (WHEN 18), -1 = none
v_uspent    rs.w 1         ; 1 = that use has been spent (one WHEN 18 rule spends it)
v_mn        rs.w 1         ; space bar menu entries
v_ment      rs.b 2*MENU_MAX ; each: kind (0 tool, 1 item, 2 recipe), number
v_bcon0     rs.w 1         ; the game's BPLCON0 (init_display; scr_close puts it back)
v_lcdone    rs.w 1         ; 1 = level_next: a level was just finished (level_card shows screen 2)
v_scron     rs.w 1         ; 1 = a title / end screen is showing (scr_open .. scr_close)
v_scrsong   rs.w 1         ; 1 = it started a song (scr_close stops it)
v_scrdisp   rs.l 1         ; while it shows: v_disp, v_work, v_dd2, v_ddk, H_DEPTH and
v_scrwork   rs.l 1         ; H_MSGCOL kept here (the text routines draw into its buffer)
v_scrdd2    rs.l 1
v_scrddk    rs.l 1
v_scrdep    rs.w 1
v_scrcol    rs.w 1
v_var       rs.w VAR_MAX   ; the variables
v_vlat      rs.b RULES_MAX/8 ; bit per rule: a WHEN 25 that has had its chance (fired, or an IF line said no)
                           ;   this game and has not been false since
v_dlpre     rs.w 1         ; 1 while the 'game starts' rules run (no level on the screen yet)
v_dlpix     rs.l 1         ; a message box: its text plane (act_dialog)
v_dlprev    rs.w 1         ;   v_joy at the last dl_input
v_dlwait    rs.w 1         ;   frames until a press counts
v_dlt       rs.w 4         ;   beam lines where dl_cop changes the copper list
v_dlpad     rs.w 1         ;   bytes fetched before the screen's left edge (fine scroll: 2, else 0)
v_hudvar    rs.w 1         ; HQ_VAR: the variable that changed
v_barpx     rs.w 16        ; per HUD field: the pixels its bar was drawn with, -1 = draw every column
v_bosstab   rs.l 1         ; the boss table (BO_*), 0 = none
v_boss      rs.w 1         ; the boss on the HUD: its place in the table, -1 = none
v_bosname   rs.w 1         ;   the one whose name is drawn
v_bosshp    rs.w 1         ;   the hits it has left, as drawn
v_bossful   rs.w 1         ;   and starts with
v_bossoff   rs.w 1         ;   frames until its bar goes when it is out of view
v_bossmet   rs.l 1         ; bit per boss: it has been on the screen and is still shown (the fight is on)
v_bossmus   rs.w 1         ; the boss song that was started, -1 = none
v_bossrul   rs.w 1         ;   1 = a rule has played or stopped music since: its choice stays
v_hitab     rs.b HI_SIZE*HI_N ; the high scores, best first: score (long, 0 = nobody yet), 3 letters, 0
v_hiname    rs.b 4         ;   the last name entered, 0 = none yet
v_hirep     rs.w 1         ;   frames until a held up / down moves on by itself
v_paused    rs.w 1         ; 1 = the game is paused (pause_tick)
v_pmus      rs.w 1         ;   1 = pausing stopped the music (it was not paused by a rule already)
v_paud      rs.w 1         ;   the audio channels that were playing (DMACON bits 0..3)
v_shake     rs.w 1         ; DO 51 shake the screen: frames left, 0 = still
v_shlen     rs.w 1         ;   frames it lasts
v_shampx    rs.w 1         ;   pixels it moves across at first (SHAKE_MAX at most)
v_shampy    rs.w 1         ;   lines it moves down at first
v_shcur     rs.w 1         ;   both together, as now (it dies away)
v_shax      rs.w 1         ;   how far across it is now, before the side is chosen (shake_camx, scroll_show)
v_shx       rs.w 1         ;   pixels right (- left) the picture (or the play area under a HUD strip) is now
v_shy       rs.w 1         ;   lines down
V_SIZE      rs.b 0

; ============================================================================
; Entered from the bootblock in user mode with the OS still running.
start:
            move.l  4.w,a6                  ; ExecBase
            moveq   #0,d0                   ; vector base: 0 on a 68000
            btst    #0,297(a6)              ; AttnFlags AFF_68010 (set on 68010 and up)
            beq.s   .vbr
            lea     get_vbr(pc),a5
            jsr     -30(a6)                 ; Supervisor(get_vbr) -> d0 = VBR
.vbr        move.l  d0,d7
            moveq   #0,d6                   ; CIA timers: NTSC clock unless PAL
            cmp.b   #50,530(a6)             ; VBlankFrequency
            bne.s   .ntsc
            moveq   #1,d6
.ntsc       lea     in_super(pc),a5
            jsr     -30(a6)                 ; Supervisor(in_super) - never returns

; d0 = VBR (68010 and up only - runs in supervisor mode)
get_vbr:    dc.l    $4e7a0801               ; movec vbr,d0
            rte

; Supervisor mode from here on. The OS is never returned to, so the
; exception frame Supervisor() left on the system stack is simply dropped.
in_super:   move.w  #$2700,sr               ; mask all CPU interrupts while taking over
            lea     start(pc),a5            ; (V is too far for a PC-relative lea)
            add.l   #V+128-start,a5
            lea     -128(a5),a7
            add.l   #stack_top-V,a7
            lea     -128(a5),a4
            add.l   #data_start-V,a4
            lea     $dff000,a6
            move.w  #$7fff,$9a(a6)          ; INTENA  - all interrupts off
            move.w  #$7fff,$9c(a6)          ; INTREQ  - clear pending
            move.w  #$7fff,$96(a6)          ; DMACON  - all DMA off
            clr.l   $0.w                    ; idle word for ptplayer (NULL_IS_CLEARED)
            move.l  #$2a5b7c19,v_rand(a5)
            move.l  d7,a0                   ; VBR
            move.l  d6,d0                   ; PAL flag
            lea     start(pc),a1            ; level 6 vector, CIA-B timers A and B
            add.l   #_mt_install-start,a1   ; (more than 32 KB on: out of bsr's reach)
            jsr     (a1)
            move.w  #$c000,$9a(a6)          ; INTENA master on (only EXTER is enabled)
            move.w  #$2000,sr               ; supervisor, CPU interrupts allowed
            bsr     init_music_l
            bsr     disk2_init_l
            bsr     init_display
            bsr     hit_masks

; A new game (and where end_screen comes back to after game over / win).
; Resets the stack (anything on it is dropped), score, lives, power-ups,
; items and the palette, clears the screen of sprites, shows the title
; screen (G_TITLE) and waits for fire, runs WHEN 5 'game starts' rules, then
; falls into level_card for level 1 (or the H_FLAGS high byte level of a test
; copy). Never returns.
game_restart:
            lea     -128(a5),a7             ; a5 = V+128 (stack_top is too far for a PC-relative lea)
            add.l   #stack_top-V,a7
            bsr     music_stopn             ; silence: music and effects
            move.w  #1,v_level(a5)
            bsr     init_palette
            bsr     clear_state
            bsr     items_reset             ; what the player carries at the start
            bsr     vars_reset              ; the variables' start values
            move.l  #0,v_score(a5)
            move.w  H_LIVES(a4),v_lives(a5)
            move.w  #0,v_power(a5)          ; a new game: no power-ups
            move.w  #0,v_pspd(a5)
            move.w  #0,v_nopt(a5)
            move.w  #0,v_miss(a5)
            move.w  #0,v_lcdone(a5)
            bsr     health_fill             ; a new game: full health
            bsr     scroll_off
            bsr     tiles_off
            bsr     hide_sprites
            bsr     restore_backdrop
            moveq   #0,d0                   ; a test copy can start on a later level, with no title
            move.b  H_FLAGS(a4),d0
            beq.s   .title
            move.w  d0,v_level(a5)
            bra.s   .notitle
.title      moveq   #0,d0                   ; title screen: a picture (screen 0) ...
            bsr     scr_open
            tst.w   d0
            bmi.s   .oldt
            beq.s   .tw
            bsr     title_text              ; ... with the title text over it
.tw         bsr     wait_fire
            bsr     scr_close
            bra.s   .notitle
.oldt       bsr     title_text              ; ... or the title text over the backdrop
            tst.w   d0
            beq.s   .notitle
            bsr     wait_fire
.notitle    bsr     level_offs              ; who is on the starting level, for these rules
            move.w  #1,v_dlpre(a5)          ; (a message box then has no level behind it)
            moveq   #5,d0                   ; 'the game starts' rules
            bsr     run_when_rules
            bra.s   level_card

; The title text (G_TITLE1 in big letters, G_TITLE2 under it) in the message colour,
; when the game has one: d0 = 1 drawn, 0 none. Called by game_restart.
title_text: move.l  v_game(a5),d0
            beq.s   .r
            move.l  d0,a0
            moveq   #0,d0
            tst.w   G_TITLE(a0)
            beq.s   .r
            lea     G_TITLE1(a0),a0
            moveq   #72,d2
            bsr     big_text_l
            move.l  v_game(a5),a0
            lea     G_TITLE2(a0),a0
            moveq   #16,d2
            bsr     centre_text_l
            moveq   #1,d0
.r          rts

; next level: show which one is coming, then play it
level_next: addq.w  #1,v_level(a5)
            bsr     items_level             ; items not kept on the next level are gone
            move.w  #1,v_lcdone(a5)         ; a level was finished: its 'level complete' screen
level_card: lea     -128(a5),a7             ; a5 = V+128 (stack_top is too far for a PC-relative lea)
            add.l   #stack_top-V,a7
            bsr     scroll_off
            bsr     tiles_off
            bsr     hide_sprites
            bsr     restore_backdrop
            bsr     level_disk2_l           ; this level's song from disk 2, if it lives there
            tst.w   v_lcdone(a5)            ; a level was just finished: screen 2 (level
            beq.s   .card                   ; complete), when there is a picture, instead of the card
            move.w  #0,v_lcdone(a5)
            moveq   #2,d0
            bsr     scr_open
            tst.w   d0
            bmi.s   .card
            beq.s   .lcw
            bsr     level_text              ; its text: the card's ("LEVEL 3", press fire)
            lea     v_text(a5),a0
            moveq   #88,d2
            bsr     big_text_l
            lea     str_fire(pc),a0
            moveq   #16,d2
            bsr     centre_text_l
.lcw        bsr     wait_fire
            bsr     scr_close
            bsr     restore_backdrop
            bra.s   level_start
.card       move.l  v_game(a5),d0
            beq.s   level_start
            move.l  d0,a0
            cmp.w   #2,G_NLEVELS(a0)        ; only show cards when there are levels
            blt.s   level_start
            bsr     level_text              ; "LEVEL 3" in big letters
            lea     v_text(a5),a0
            moveq   #88,d2
            bsr     big_text_l
            lea     str_fire(pc),a0
            moveq   #16,d2
            bsr     centre_text_l
            bsr     wait_fire
            bsr     restore_backdrop
; Level v_level starts (also straight from level_card when there are no level
; cards): its palette, every actor back to its place (init_actors), rule latches
; cleared, goal counter and level clock at 0, tile world / scrolling backdrop
; set up, HUD drawn, sprites placed, its song, then WHEN 7 'level starts'
; rules. Falls into mainloop.
level_start:
            move.w  #0,v_dlpre(a5)
            bsr     level_pal_l             ; this level's palette, at once
            bsr     init_actors
            bsr     boss_hush               ; (a boss's song does not go on into this level)
            bsr     boss_reset
            bsr     clear_latches
            move.w  #0,v_goal(a5)
            move.w  #0,v_gdone(a5)
            move.w  #0,v_ltime(a5)
            move.w  #0,v_counter(a5)        ; the counter starts again each level
            bsr     time_reset              ; the level's time limit
            move.w  #-1,v_useit(a5)
            bsr     trail_reset
            bsr     tiles_start
            bsr     scroll_on
            bsr     draw_hud_l              ; (draw_hud itself is past bsr range)
            bsr     place_sprites
            bsr     level_music_l           ; this level's song, before its rules
            moveq   #7,d0                   ; 'a level starts' rules
            bsr     run_when_rules
; The game loop: one frame each time round, 50 a second (PAL). It is left only
; by a jump out of a rule: level_next / level_skip (via act_goal), act_over /
; act_win (end_screen -> game_restart), each of which resets the stack.
; With H_FLAGS bit 3 (the game's 'steady 25 frames a second' setting) every frame
; takes two screen frames, also the ones that would fit in one: a busy game that
; cannot keep up 50 a second then moves at one even pace instead of speeding up
; whenever the screen empties. vb_poll counts the vertical blanks a frame took.
mainloop:
            bsr     wait_vbl
            btst    #3,H_FLAGS+1(a4)
            beq.s   .go
            bsr     vb_poll
            cmp.w   #2,v_vbn(a5)            ; it took two already
            bhs.s   .two
            bsr     wait_vbl                ; it fitted in one: wait the second
.two        move.w  #0,v_vbn(a5)
            move.w  #$0020,$9c(a6)          ; INTREQ: VERTB clear (no interrupt uses it: vb_poll reads it)
.go         bsr     frame
            bra     mainloop

; counts a vertical blank that has come since the last call (INTREQR VERTB, set by the
; hardware every frame) in v_vbn. Called by mainloop and between the stages of frame,
; which are never a whole screen frame apart. Keeps all registers.
vb_poll:    btst    #5,$1f(a6)
            beq.s   .r
            move.w  #$0020,$9c(a6)
            addq.w  #1,v_vbn(a5)
.r          rts

; ============================================================================
;  display set-up
; ============================================================================
; Once, at start-up: turns the data block's offsets into addresses in the
; engine variables (v_work, v_game, font / custom HUD, tile world v_t*, BOB
; displays, scrolling buffers / map), points every sprite channel at its
; actor's first image (null_spr for unused channels), sets the display
; registers for a 320 x 256 PAL screen (OCS / ECS, or AGA with FMODE 3), starts
; the copper list and turns on bitplane, copper, blitter and sprite DMA.
; In: a4, a5, a6. Changes d0-d7, a0-a2. Called by in_super.
init_display:
            move.l  H_WORK(a4),d0
            add.l   a4,d0
            move.l  d0,v_work(a5)
            moveq   #0,d0
            move.l  H_GAME(a4),d1
            beq.s   .nog
            move.l  d1,d0
            add.l   a4,d0
.nog        move.l  d0,v_game(a5)
            moveq   #0,d0                       ; logic block (health, time limits)
            move.l  H_LOGIC(a4),d1
            beq.s   .nolg
            move.l  d1,d0
            add.l   a4,d0
.nolg       move.l  d0,v_logic(a5)
            bsr     boss_reset              ; no boss on the HUD
            move.l  #0,v_bosstab(a5)
            move.w  #0,v_btn2(a5)
            cmp.w   #32,H_VERSION(a4)
            blo.s   .nob2
            move.l  d0,a0
            tst.w   LG_KEY2+2(a0)
            bne.s   .nob2
            move.w  #1,v_btn2(a5)
            move.w  #$ff00,$34(a6)          ; POTGO: the button lines pulled high (a press pulls one low)
.nob2       cmp.w   #30,H_VERSION(a4)
            blo.s   .nobos
            move.l  d0,a0
            move.l  LG_BOSS(a0),d1
            beq.s   .nobos
            add.l   a4,d1
            move.l  d1,v_bosstab(a5)
.nobos      bsr     cyc_init
            lea     font(pc),a0                 ; text: the built-in font, no shadow
            move.l  a0,v_font(a5)
            move.w  #-1,v_shadow(a5)
            move.l  #0,v_ui(a5)
            move.w  H_HUDROW(a4),v_hudrow0(a5)
            move.w  #HUD_LINES,v_hudlines(a5)
            move.l  H_UI(a4),d1                 ; custom HUD (ADAM Pro): its font, its height
            ; (v_hudlines = rows x 8) and its row: 0 at the top, 32 - rows at the bottom
            beq.s   .noui
            lea     0(a4,d1.l),a0
            btst    #0,UI_FLAGS+1(a0)
            beq.s   .noui
            move.l  a0,v_ui(a5)
            move.l  UI_FONT(a0),d1
            beq.s   .uif
            add.l   a4,d1
            move.l  d1,v_font(a5)
.uif        move.w  UI_ROWS(a0),d1
            lsl.w   #3,d1
            move.w  d1,v_hudlines(a5)
            btst    #2,UI_FLAGS+1(a0)       ; (the standard HUD too: its own row)
            bne.s   .noui
            move.w  #0,v_hudrow0(a5)
            btst    #1,UI_FLAGS+1(a0)
            beq.s   .noui
            moveq   #32,d1
            sub.w   UI_ROWS(a0),d1
            move.w  d1,v_hudrow0(a5)
.noui       move.l  #0,v_tiles(a5)          ; tile world
            move.w  #0,v_tmode(a5)
            move.l  #0,v_tanim(a5)
            move.l  #0,v_tpic(a5)
            move.w  #-1,v_tarow(a5)
            move.w  v_hudrow0(a5),v_hudrow(a5)
            move.w  #256,v_colbot(a5)       ; columns stand on line 256, or on a HUD at the bottom
            move.w  v_hudrow0(a5),d1
            cmp.w   #16,d1
            blo.s   .cbt
            move.l  v_ui(a5),d2             ; (with the standard HUD low on the screen a boss's bar
            beq.s   .cb8                    ; has the row above it: they end above that)
            move.l  d2,a0
            btst    #2,UI_FLAGS+1(a0)
            beq.s   .cb8
            subq.w  #1,d1
.cb8        lsl.w   #3,d1
            move.w  d1,v_colbot(a5)
.cbt        bsr     hud_area
            move.l  H_TILES(a4),d1
            beq     .notile
            lea     0(a4,d1.l),a0
            move.l  a0,v_tiles(a5)
            move.w  T_W(a0),v_tw(a5)
            move.w  T_H(a0),v_th(a5)
            move.l  T_IMG(a0),d1
            add.l   a4,d1
            move.l  d1,v_timg(a5)
            move.l  T_WMAP(a0),d1
            add.l   a4,d1
            move.l  d1,v_wmap(a5)
            move.l  T_BUF(a0),d1
            add.l   a4,d1
            move.l  d1,v_tbuf(a5)
            move.l  T_BUFPL(a0),v_tbufpl(a5)
            move.w  T_SIZE(a0),v_tsz(a5)
            move.w  T_SHIFT(a0),d2
            move.w  d2,v_tsh(a5)
            move.w  T_W(a0),v_tplayw(a5)
            move.w  T_H(a0),v_tplayh(a5)
            btst    #3,T_FLAGS+1(a0)
            beq.s   .tfollow
            move.w  #1,v_tfixed(a5)
            move.w  #320,d1
            lsr.w   d2,d1
            move.w  d1,v_tplayw(a5)
            move.w  #256,d1
            lsr.w   d2,d1
            move.w  d1,v_tplayh(a5)
.tfollow
            move.w  T_LINE(a0),v_tline(a5)
            move.w  T_NCOL(a0),v_tncol(a5)
            move.w  T_NROW(a0),v_tnrow(a5)
            move.w  T_RING+2(a0),v_tring(a5)
            moveq   #0,d1
            btst    #1,T_FLAGS+1(a0)
            beq.s   .tc1
            moveq   #1,d1
.tc1        move.w  d1,v_tcell(a5)
            move.w  H_DEPTH(a4),d1          ; depth x S x S / 8 bytes a tile
            add.w   d2,d2                   ; = depth << (2 x shift - 3)
            subq.w  #3,d2
            lsl.w   d2,d1
            move.w  d1,v_tbytes(a5)
            move.l  T_ANIM(a0),d1           ; animated tiles
            beq.s   .notile
            add.l   a4,d1
            move.l  d1,v_tanim(a5)
            addq.l  #TA_PICS,d1
            move.l  d1,v_tpic(a5)
.notile
            move.l  H_DISP(a4),d0
            add.l   a4,d0
            move.l  d0,v_disp(a5)
            move.l  d0,v_draw(a5)
            moveq   #0,d1                   ; BOBs: second display and background
            moveq   #0,d2
            move.l  #0,v_disp2(a5)
            move.l  #0,v_back(a5)
            move.l  H_DISP2(a4),d3
            beq.s   .nobob
            move.l  H_BACK(a4),d4
            beq.s   .nobob
            add.l   a4,d3
            add.l   a4,d4
            move.l  d3,v_disp2(a5)
            move.l  d4,v_back(a5)
            move.l  d3,d1
            sub.l   d0,d1
            move.l  d4,d2
            sub.l   d0,d2
.nobob      move.l  d1,v_dd2(a5)            ; draw_char writes text at v_disp and also at
            move.l  d2,v_ddk(a5)            ; these offsets from it (0 = the same byte again)
            bsr     set_bpl                 ; bitplane pointers
            bsr     bob_plain               ; BOBs (if any) in the normal display
            move.w  #0,v_split(a5)
            move.w  #0,v_scr(a5)
            move.w  #320,v_pw(a5)           ; the play area: the whole screen
            move.w  #0,v_xoff(a5)
            move.w  #0,v_ddfs(a5)
            move.l  #0,v_sblk(a5)           ; scrolling backdrop
            move.l  #0,v_map(a5)
            move.l  H_SCROLL(a4),d1
            beq     .nosc
            lea     0(a4,d1.l),a0
            move.l  a0,v_sblk(a5)
            move.l  SC_BUF(a0),d1
            add.l   a4,d1
            move.l  d1,v_sbuf(a5)
            ; a scroll buffer = depth planes of d2 bytes + 16 spare bytes (v_sstride)
            move.w  #SCR_PLV,d2             ; a buffer: depth planes + 16 spare bytes
            move.w  #40,v_sbpr(a5)
            btst    #0,SC_DIR+1(a0)
            bne.s   .plv
            move.w  #SCR_PLH,d2
            move.w  #96,v_sbpr(a5)
.plv        move.l  SC_MAP(a0),d1           ; a map: lines of MP_COLS words
            beq.s   .pls
            move.w  MP_COLS(a4,d1.l),d2
            add.w   d2,d2
            move.w  d2,v_sbpr(a5)
            mulu    #640,d2
.pls        and.l   #$ffff,d2
            move.l  d2,v_splsz(a5)
            move.w  H_DEPTH(a4),d1
            mulu    d2,d1
            add.l   #16,d1
            move.l  d1,v_sstride(a5)
            move.l  SC_MAP(a0),d1           ; a map that scrolls past
            beq.s   .nosc
            lea     0(a4,d1.l),a1
            move.l  a1,v_map(a5)
            move.w  MP_COLS(a1),v_mcols(a5)
            move.l  MP_IMG(a1),d1
            add.l   a4,d1
            move.l  d1,v_mimg(a5)
            move.l  MP_MAP(a1),d1
            add.l   a4,d1
            move.l  d1,v_mmap(a5)
            moveq   #1,d1
            and.w   MP_FLAGS(a1),d1
            move.w  d1,v_mword(a5)
            move.w  H_DEPTH(a4),d1
            lsl.w   #5,d1                   ; a 16 x 16 tile: depth x 16 lines x 2 bytes
            move.w  d1,v_tbm(a5)
.nosc

            lea     cop_spr-V-128(a5),a0          ; sprite pointers: all null first
            lea     null_spr-V-128(a5),a1
            move.l  a1,d0
            swap    d0
            moveq   #7,d7
.null       move.w  d0,2(a0)                ; SPRxPTH value (high word)
            swap    d0
            move.w  d0,6(a0)                ; SPRxPTL value (low word)
            swap    d0
            addq.l  #8,a0
            dbf     d7,.null
            move.w  H_NACT(a4),d6           ; then each actor on its channel
            beq.s   .sprdone
            subq.w  #1,d6
            move.l  H_ACTORS(a4),d0
            lea     0(a4,d0.l),a2
.spr        tst.w   A_BOB(a2)               ; BOBs use no sprite channel
            bne.s   .sprnx
            lea     cop_spr-V-128(a5),a0
            move.w  A_CHAN(a2),d1
            and.w   #7,d1
            lsl.w   #3,d1
            add.w   d1,a0
            move.l  A_SPR(a2),d0
            add.l   a4,d0
            swap    d0
            move.w  d0,2(a0)
            swap    d0
            move.w  d0,6(a0)
            btst    #CHAN_ATT,A_CHAN+1(a2)  ; 16 colours: the odd sprite of the pair too
            beq.s   .sprnx
            add.l   #ATT_OFF,d0
            swap    d0
            move.w  d0,10(a0)
            swap    d0
            move.w  d0,14(a0)
.sprnx      lea     ACT_SIZE(a2),a2
            dbf     d6,.spr
.sprdone
            ; display window: lines $2c..$12c, pixels $81..$1c1 = 320 x 256; data
            ; fetch $38..$d0 = 20 words a line (low res)
            move.w  #$2c81,$8e(a6)          ; DIWSTRT
            move.w  #$2cc1,$90(a6)          ; DIWSTOP  (320 x 256 PAL)
            move.w  #$0038,$92(a6)          ; DDFSTRT
            move.w  #$00d0,$94(a6)          ; DDFSTOP
            move.w  #$0000,$102(a6)         ; BPLCON1
            move.w  #$0024,$104(a6)         ; BPLCON2  - sprites in front
            move.w  #$0000,$108(a6)         ; BPL1MOD
            move.w  #$0000,$10a(a6)         ; BPL2MOD

            move.w  H_DEPTH(a4),d0          ; BPLCON0
            cmp.w   #8,d0
            bne.s   .not8
            move.w  #$0010,d1               ; 8 planes = BPU3 (AGA)
            bra.s   .bpu
.not8       move.w  d0,d1                   ; BPU2..0 = depth, in bits 14-12
            lsl.w   #8,d1
            lsl.w   #4,d1
.bpu        or.w    #$0200,d1               ; COLOR on
            btst    #0,H_FLAGS+1(a4)
            beq.s   .ocs
            or.w    #$0001,d1               ; ECSENA for BPLCON3 on AGA
            move.w  d1,v_bcon0(a5)          ; (scr_close puts it back after a title / end screen)
            move.w  d1,$100(a6)
            move.w  #$0003,$1fc(a6)         ; FMODE   - 64-bit bitplane fetch, sprites stay 16 wide
            move.w  #$00b8,$94(a6)          ; DDFSTOP - 5 fetches of 64 pixels
            move.w  #$0224,$104(a6)         ; BPLCON2 - KILLEHB: 6 planes are 64 real colours, not half-brite
            move.w  #$0c00,$106(a6)         ; BPLCON3
            move.w  #$00ff,$10c(a6)         ; BPLCON4 - sprite colours 240-255
            lea     cop_ddf-V-128(a5),a0    ; the same fetch from the top of every frame: under a HUD
            move.l  #$00920038,(a0)+        ; strip the copper changes it (build_grad .asplit)
            move.l  #$009400b8,(a0)+
            move.l  #$01fc0003,(a0)
            bra.s   .cop
.ocs        move.w  d1,v_bcon0(a5)
            move.w  d1,$100(a6)
.cop        lea     copper-V-128(a5),a0
            move.l  a0,$80(a6)              ; COP1LC
            move.w  d0,$88(a6)              ; COPJMP1 strobe
            move.w  #$83e0,$96(a6)          ; DMAEN BPLEN COPEN BLTEN SPREN
            move.w  #$8040,$9c(a6)          ; INTREQ: BLIT set = "no blit running" (see bwait)
            rts

; BOBs in the normal display (not scrolling): the two displays, their background,
; and the text offsets that write the HUD into all three
bob_plain:  movem.l d0-d1,-(sp)
            move.l  v_disp(a5),v_bufa(a5)
            move.l  v_disp2(a5),v_bufb(a5)
            move.w  #0,v_bob(a5)
            moveq   #0,d0
            moveq   #0,d1
            tst.l   v_disp2(a5)
            beq.s   .n
            move.w  #1,v_bob(a5)
            move.l  H_BACK(a4),d0
            add.l   a4,d0
            move.l  d0,v_back(a5)
            sub.l   v_disp(a5),d0
            move.l  v_disp2(a5),d1
            sub.l   v_disp(a5),d1
.n          move.l  d1,v_dd2(a5)
            move.l  d0,v_ddk(a5)
            move.w  #40,v_bpr(a5)
            move.l  #PLANE_SIZE,v_plsz(a5)
            move.w  #0,v_bx0(a5)
            move.w  #0,v_by0(a5)
            movem.l (sp)+,d0-d1
            rts

; d0 = bitplane memory -> copper bitplane pointers
set_bpl:    movem.l d0/d7/a0,-(sp)
            lea     cop_bpl-V-128(a5),a0
            moveq   #7,d7
.b          swap    d0
            move.w  d0,2(a0)
            swap    d0
            move.w  d0,6(a0)
            add.l   #PLANE_SIZE,d0
            addq.l  #8,a0
            dbf     d7,.b
            movem.l (sp)+,d0/d7/a0
            rts

; ============================================================================
;  wait for the bottom of the frame (line 300)
;  Checks 'line 300 or later' rather than 'line 300 exactly': a music
;  interrupt can take longer than one raster line, and must not make the
;  game miss a frame.
; ============================================================================
wait_vbl:
.w1         move.l  $04(a6),d0              ; still at the bottom: wait for the next frame
            and.l   #$1ff00,d0
            cmp.l   #$12c00,d0
            bhs.s   .w1
.w2         move.l  $04(a6),d0              ; then wait for line 300
            and.l   #$1ff00,d0
            cmp.l   #$12c00,d0
            blo.s   .w2
            rts

; ============================================================================
;  game state
; ============================================================================
restore_backdrop:
            bsr     work_fresh              ; backdrop + this level's hills
            bsr     ui_panel_blit_l         ; the custom HUD panel over them
            move.l  v_work(a5),a0           ; work copy -> screen
            move.l  v_disp(a5),a1
            bsr.s   copy_planes
            tst.l   v_disp2(a5)
            beq.s   .r
            move.l  v_work(a5),a0           ; BOBs: -> background and the second display
            move.l  v_back(a5),a1
            bsr.s   copy_planes
            move.l  v_work(a5),a0
            move.l  v_disp2(a5),a1
            bsr.s   copy_planes
            move.l  #0,v_bobn(a5)           ; nothing to wipe in either display
            move.l  v_disp(a5),d0           ; show the first, draw into the second
            bsr     set_bpl
            move.l  v_disp2(a5),v_draw(a5)
            move.w  #1,v_bobbuf(a5)
            move.w  #0,v_drawn(a5)
.r          rts

; the original backdrop -> the work copy, with this level's hills
work_fresh: move.l  H_PLANES(a4),d0
            lea     0(a4,d0.l),a0
            move.l  v_work(a5),a1
            move.w  H_DEPTH(a4),d7
            mulu    #PLANE_SIZE/4,d7
            subq.l  #1,d7
.cp         move.l  (a0)+,(a1)+
            dbf     d7,.cp
            bra     draw_terrain

; a0 -> a1, depth bitplanes
copy_planes:
            move.w  H_DEPTH(a4),d7
            mulu    #PLANE_SIZE/4,d7
            subq.l  #1,d7
.cp         move.l  (a0)+,(a1)+
            dbf     d7,.cp
            rts

; a0 -> this level's 320 height words (needs a game block with terrain)
level_heights:
            move.l  v_game(a5),a0
            move.w  v_level(a5),d0
            subq.w  #1,d0
            mulu    #640,d0
            lea     G_HEIGHTS(a0,d0.l),a0
            rts

; paints the hills: edge, grass, then soil with specks, down to the bottom
draw_terrain:
            movem.l d0-d7/a0-a3,-(sp)
            move.l  v_game(a5),d0
            beq     .out
            move.l  d0,a3
            tst.w   G_TERRAIN(a3)
            beq     .out
            bsr     level_heights
            move.l  a0,a2                   ; heights
            moveq   #0,d4                   ; column
.col        move.w  (a2)+,d5                ; top of the ground
            cmp.w   #256,d5
            bhs     .ncol
.row        move.w  d5,d6
            sub.w   -2(a2),d6               ; depth below the edge
            move.w  G_COLS(a3),d3           ; edge
            cmp.w   #2,d6
            blt.s   .pix
            move.w  G_COLS+2(a3),d3         ; grass
            cmp.w   #10,d6
            blt.s   .pix
            move.w  G_COLS+4(a3),d3         ; soil, with the odd speck
            move.w  d4,d0                   ; scattered specks: (x*97 + y*57)^2
            mulu    #97,d0
            move.w  d5,d1
            mulu    #57,d1
            add.w   d1,d0
            mulu    d0,d0
            lsr.l   #7,d0
            and.w   #31,d0
            bne.s   .pix
            move.w  G_COLS+6(a3),d3
.pix        move.w  d5,d0                   ; plot (d4, d5) in colour d3
            mulu    #40,d0
            move.w  d4,d1
            lsr.w   #3,d1
            add.w   d1,d0
            move.l  v_work(a5),a1
            add.l   d0,a1
            move.w  d4,d1
            not.w   d1
            and.w   #7,d1                   ; bit number
            move.w  H_DEPTH(a4),d7
            subq.w  #1,d7
            moveq   #0,d2                   ; plane
.pl         btst    d2,d3
            beq.s   .clr
            bset    d1,(a1)
            bra.s   .nx
.clr        bclr    d1,(a1)
.nx         add.l   #PLANE_SIZE,a1
            addq.w  #1,d2
            dbf     d7,.pl
            addq.w  #1,d5
            cmp.w   #256,d5
            blt     .row
.ncol       addq.w  #1,d4
            cmp.w   #320,d4
            blt     .col
.out        movem.l (sp)+,d0-d7/a0-a3
            rts

; Sets every colour register from the main palette (H_PAL, 1 << depth longs
; $00RRGGBB) and the 4 sprite pairs' 3 colours each (H_SPRCOL) - colours 17..31
; on OCS / ECS, 241..255 on AGA (BPLCON4 moves the sprites up there). Also
; copies the main palette into v_curpal (where a palette fade starts) and
; colour 0 into v_bg, and stops any fade (v_pfade 0).
; In: a4, a5. Changes d0-d6, a0, a2. Called by game_restart.
init_palette:
            bsr     cyc_reset
            move.w  #0,v_pfade(a5)          ; the colours shown now: the main palette
            bsr     pal_ncol                ; d5 = colours a palette can change (at most PAL_FADE)
            move.l  H_PAL(a4),d0
            lea     0(a4,d0.l),a2
            lea     v_curpal(a5),a0
            bra.s   .cc
.cp         move.l  (a2)+,(a0)+
.cc         dbf     d5,.cp
            move.l  H_PAL(a4),d0
            lea     0(a4,d0.l),a2
            move.l  (a2),v_bg(a5)
            move.w  H_DEPTH(a4),d6
            moveq   #1,d5
            lsl.w   d6,d5                   ; colour count
            moveq   #0,d0
.pal        move.l  (a2)+,d1
            bsr     setcol
            addq.w  #1,d0
            cmp.w   d5,d0
            blt.s   .pal

            move.l  H_SPRCOL(a4),d0         ; sprite pair colours
            lea     0(a4,d0.l),a2
            moveq   #16,d4                  ; d4 = colour 0 of pair 0 (never shown: transparent)
            btst    #0,H_FLAGS+1(a4)        ; AGA machine?
            beq.s   .base
            move.w  #240,d4
.base       moveq   #3,d6                   ; 4 pairs
.pair       moveq   #2,d5                   ; 3 colours each
            move.w  d4,d0
            addq.w  #1,d0
.pc         move.l  (a2)+,d1
            bsr     setcol
            addq.w  #1,d0
            dbf     d5,.pc
            addq.w  #4,d4
            dbf     d6,.pair
            btst    #4,H_FLAGS+1(a4)        ; 16-colour sprites: the colours between the pairs' too
            beq.s   .r
            sub.w   #12,d4                  ; (20, 24, 28; AGA 244, 248, 252)
            moveq   #2,d5
.mid        move.w  d4,d0
            move.l  (a2)+,d1
            bsr     setcol
            addq.w  #4,d4
            dbf     d5,.mid
.r          rts

; A_OFF of every actor for v_level (1 = not on it: before A_FROM or after A_LAST, 0 = on it).
; init_actors sets it at each level start; game_restart calls this first, so WHEN 5 'game
; starts' rules (run before the first level card) see the level the game starts on. Keeps
; the registers. (Placed after a routine that ends in rts: nothing runs into it - in 1.3.5
; it sat after in_super, which runs on into game_restart, and every game stopped there.)
level_offs: movem.l d0-d1/a0,-(sp)
            move.w  H_NACT(a4),d1
            beq.s   .r
            move.l  H_ACTORS(a4),d0
            lea     0(a4,d0.l),a0
            subq.w  #1,d1
.lp         bsr     lvl_off
            move.w  d0,A_OFF(a0)
            lea     ACT_SIZE(a0),a0
            dbf     d1,.lp
.r          movem.l (sp)+,d0-d1/a0
            rts

; a0 = an actor record -> d0.w = 1 when it is not on level v_level, 0 when it is:
; A_FROM..A_LAST, or (A_LAST bit 15 set, v25) A_LAST's bit v_level - 1. Keeps the rest.
lvl_off:    move.w  v_level(a5),d0
            tst.w   A_LAST(a0)
            bmi.s   .mask
            cmp.w   A_FROM(a0),d0
            blt.s   .off
            cmp.w   A_LAST(a0),d0
            bgt.s   .off
.on         moveq   #0,d0
            rts
.mask       move.l  d1,-(sp)
            move.w  A_LAST(a0),d1
            subq.w  #1,d0
            btst    d0,d1
            movem.l (sp)+,d1                ; (movem leaves the flags alone)
            bne.s   .on
.off        moveq   #1,d0
            rts

; Where each actor starts on level v_level (version 24, an actor's own place on each level -
; Actors / Tiles page): copies its x, y for this level from the logic block's LG_POS table
; (LP_SIZE bytes per disk actor, a word pair per level) into A_X / A_Y, which everything
; after it uses (init_actors, DO 4 home, patrol ranges, a lost life). No table = every level
; uses A_X / A_Y as written. Keeps the registers. Called by init_actors.
level_place:
            movem.l d0-d2/a0-a1,-(sp)
            move.l  v_logic(a5),d0
            beq.s   .r
            move.l  d0,a0
            move.l  LG_POS(a0),d0
            beq.s   .r
            lea     0(a4,d0.l),a1           ; the table
            move.w  v_level(a5),d1
            subq.w  #1,d1
            cmp.w   #9,d1
            bls.s   .l
            moveq   #0,d1
.l          lsl.w   #2,d1
            add.w   d1,a1                   ; this level's pair of the first actor
            move.l  H_ACTORS(a4),d0
            lea     0(a4,d0.l),a0
            move.w  H_NACT(a4),d2
            beq.s   .r
            subq.w  #1,d2
.lp         move.w  (a1),A_X(a0)
            move.w  2(a1),A_Y(a0)
            lea     LP_SIZE(a1),a1
            lea     ACT_SIZE(a0),a0
            dbf     d2,.lp
.r          movem.l (sp)+,d0-d2/a0-a1
            rts

; Actor d7's own speed on level v_level (version 26, Actors page Speed on level 2 or later):
; d0 = the logic block's LG_SPD table byte (LSP_SIZE bytes per disk actor, one per level)
; when it is not 0; else d0 is left as it is (A_SPD). Keeps the other registers. Called by
; init_actors (A_FAST still adds to it).
level_speed:
            movem.l d1-d2/a0,-(sp)
            move.l  v_logic(a5),d1
            beq.s   .r
            move.l  d1,a0
            move.l  LG_SPD(a0),d1
            beq.s   .r
            lea     0(a4,d1.l),a0           ; the table
            move.w  v_level(a5),d1
            subq.w  #1,d1
            cmp.w   #9,d1
            bls.s   .l
            moveq   #0,d1
.l          move.w  d7,d2
            mulu    #LSP_SIZE,d2
            add.w   d2,d1                   ; this actor's byte for this level
            moveq   #0,d2
            move.b  0(a0,d1.w),d2
            beq.s   .r
            move.w  d2,d0
.r          movem.l (sp)+,d1-d2/a0
            rts

; Every actor back to its start for the level: fills v_arec (the address of
; each actor's A_* record, all MAX_ACT of them), then for each actor on the
; disk sets its v_* state from its record - place, speed (A_SPD + 1 every
; A_FAST levels, at most 8), shown or not (A_VIS; hidden off levels A_FROM..A_LAST, A_OFF),
; direction, animation, toughness (A_HP), flyer pattern and edge. Shots,
; options and effects start hidden; flyers go off screen (fly_start). Builds
; v_platall (actors that can be stood on). Ends with power_apply.
; In: a4, a5. Changes d0-d2, d5-d7, a0, a2 (and whatever fly_start / opt_add
; change). Called by level_start.
init_actors:
            bsr     level_place             ; A_X / A_Y = where each actor starts on this level
            movem.l d0-d1/a0-a1,-(sp)       ; the record of each actor, once
            move.l  H_ACTORS(a4),d0
            lea     0(a4,d0.l),a0
            lea     v_arec(a5),a1
            moveq   #MAX_ACT-1,d1
.ar         move.l  a0,(a1)+
            lea     ACT_SIZE(a0),a0
            dbf     d1,.ar
            movem.l (sp)+,d0-d1/a0-a1
            move.w  H_NACT(a4),d6
            beq     .done
            move.l  H_ACTORS(a4),d0
            lea     0(a4,d0.l),a2
            moveq   #0,d7
            move.l  #0,v_platall(a5)
            move.l  #0,v_platm(a5)
            move.l  #0,v_colall(a5)
            move.l  #0,v_solall(a5)
.a          move.w  d7,d5
            lsl.w   #ACTV_SHIFT,d5
            btst    #1,A_CARRY+1(a2)        ; it can be stood on
            beq.s   .npl
            move.l  v_platall(a5),d0
            bset    d7,d0
            move.l  d0,v_platall(a5)
.npl        btst    #CARRY_COL,A_CARRY+1(a2) ; a column (its sides are walls)
            beq.s   .ncl
            move.l  v_colall(a5),d0
            bset    d7,d0
            move.l  d0,v_colall(a5)
.ncl        btst    #CARRY_SOLID,A_CARRY+1(a2) ; solid: a wall to the player
            beq.s   .nsl
            move.l  v_solall(a5),d0
            bset    d7,d0
            move.l  d0,v_solall(a5)
.nsl        move.w  #0,v_onp(a5,d5.w)
            move.w  #0,v_stamp(a5,d5.w)     ; not in the background (restore_backdrop wiped it)
            move.w  #0,v_hold(a5,d5.w)      ; not stuck to anything (DO 36)
            move.w  #0,v_still(a5,d5.w)     ; not stopped (DO 41)
            move.w  A_X(a2),v_ax(a5,d5.w)
            move.w  A_Y(a2),v_ay(a5,d5.w)
            move.w  A_SPD(a2),d0            ; faster on later levels
            bsr     level_speed             ; (or its own speed on this level)
            move.w  A_FAST(a2),d1
            beq.s   .spd
            moveq   #0,d2
            move.w  v_level(a5),d2
            subq.w  #1,d2
            divu    d1,d2
            add.w   d2,d0
            cmp.w   #8,d0
            ble.s   .spd
            moveq   #8,d0
.spd        move.w  d0,v_spd(a5,d5.w)
            move.w  A_VIS(a2),v_vis(a5,d5.w)
            move.l  a0,-(sp)                ; on this level (A_FROM..A_LAST, or its bit)?
            move.l  a2,a0
            bsr     lvl_off
            move.l  (sp)+,a0
            move.w  d0,A_OFF(a2)
            beq.s   .here
            move.w  #0,v_vis(a5,d5.w)       ; not on this level: hidden, and left alone
.here       move.w  A_LEFT(a2),v_dx(a5,d5.w)
            move.w  A_UP(a2),v_dy(a5,d5.w)
            move.w  A_X(a2),v_px(a5,d5.w)
            move.w  A_Y(a2),v_py(a5,d5.w)
            move.w  #0,v_vy(a5,d5.w)
            move.w  #0,v_ysub(a5,d5.w)
            move.w  #0,v_tmr(a5,d5.w)
            move.w  #0,v_gnd(a5,d5.w)
            move.w  #0,v_squat(a5,d5.w)
            move.w  #0,v_life(a5,d5.w)
            move.w  #0,v_safe(a5,d5.w)
            move.l  A_SPR(a2),v_fofs(a5,d5.w)
            move.w  #-1,v_aset(a5,d5.w)
            move.w  #-1,v_aplay(a5,d5.w)
            move.w  A_X(a2),v_ox(a5,d5.w)
            move.w  A_Y(a2),v_oy(a5,d5.w)
            move.w  A_LEFT(a2),v_face(a5,d5.w)
            move.w  #0,v_thr(a5,d5.w)
            move.w  #0,v_tvx(a5,d5.w)
            move.w  #0,v_tvy(a5,d5.w)
            move.w  #-1,v_carry(a5)         ; (a scalar, not per actor: nothing is carried)
            move.w  #1,v_mdx(a5,d5.w)       ; last moved: right, or left when it starts moving left
            move.w  #0,v_mdy(a5,d5.w)
            move.w  #2,v_dir(a5,d5.w)       ; facing east, or west when it starts moving left
            tst.w   A_LEFT(a2)
            beq.s   .east
            move.w  #6,v_dir(a5,d5.w)
            move.w  #-1,v_mdx(a5,d5.w)
.east       cmp.w   #ROLE_SHOT,A_ROLE(a2)   ; shots wait, hidden, for a Shoot rule
            bne.s   .notshot
            move.w  #0,v_vis(a5,d5.w)
.notshot    move.w  A_HP(a2),d0             ; shot hits it can take
            bne.s   .hp
            moveq   #1,d0
.hp         move.w  d0,v_hp(a5,d5.w)
            move.w  #0,v_hitf(a5,d5.w)
            move.w  v_spd(a5,d5.w),v_spd0(a5,d5.w)
            move.w  A_PAT(a2),v_pat(a5,d5.w)
            move.w  A_ENTER(a2),v_edge(a5,d5.w)
            move.w  A_FRATE(a2),d0          ; its first volley a while after it comes on
            lsr.w   #1,d0
            move.w  d0,v_ftmr(a5,d5.w)
            move.w  #0,v_xsub(a5,d5.w)
            move.w  A_ROLE(a2),d0
            cmp.w   #ROLE_OPT,d0            ; options and effects wait, hidden
            beq.s   .wait
            cmp.w   #ROLE_FX,d0
            beq.s   .wait
            cmp.w   #ROLE_FLY,d0            ; flyers wait off the screen
            bne.s   .nx
            bsr     fly_start
            bra.s   .nx
.wait       move.w  #0,v_vis(a5,d5.w)
.nx         lea     ACT_SIZE(a2),a2
            addq.w  #1,d7
            cmp.w   d6,d7
            blt     .a
            bsr     power_apply             ; power-ups carry on to the next level
.done       rts

; the player's power-ups at a level start: its extra speed and its options
power_apply:
            movem.l d0-d2/d5,-(sp)
            move.w  H_PLAYER(a4),d5
            bmi.s   .opt
            cmp.w   H_NACT(a4),d5
            bhs.s   .opt
            lsl.w   #ACTV_SHIFT,d5
            move.w  v_spd(a5,d5.w),d0
            add.w   v_pspd(a5),d0
            cmp.w   #8,d0
            ble.s   .s
            moveq   #8,d0
.s          move.w  d0,v_spd(a5,d5.w)
.opt        move.w  v_nopt(a5),d2
            moveq   #0,d1
            bra.s   .lc
.l          bsr     opt_add
            beq.s   .full
            addq.w  #1,d1
.lc         dbf     d2,.l
.full       move.w  d1,v_nopt(a5)           ; (a level with fewer options: the ones it has)
            movem.l (sp)+,d0-d2/d5
            rts

; Clears the latch word of every rule (v_latch, one per rule card), so rules
; that fire once per touch / score / time can fire again. Changes d7, a0.
; Called by level_start and clear_state.
clear_latches:
            lea     v_latch(a5),a0
            move.w  #RULES_MAX-1,d7
.l          move.w  #0,(a0)+
            dbf     d7,.l
            rts

; A new game: the frame / second counters at 0, the copper sky back to its
; full gradient (v_gradfix -1 undoes a DO 8 background colour), latches
; cleared, and the random seed stirred with the beam position (VHPOSR) so each
; game differs. Changes d0, d1, d7, a0. Called by game_restart.
clear_state:
            move.w  #0,v_fcount(a5)
            move.w  #0,v_sectick(a5)
            move.w  #-1,v_gradfix(a5)
            move.w  #-1,d1                  ; -1 = the sky as designed, not one colour
            bsr     build_grad
            bsr     clear_latches
            move.w  $06(a6),d0              ; VHPOSR into the random seed
            eor.w   d0,v_rand+2(a5)
            tst.l   v_rand(a5)
            bne.s   .r
            move.l  #$2a5b7c19,v_rand(a5)
.r          rts

; ============================================================================
;  colour register write
;  d0.w = colour index 0..255   d1.l = $00RRGGBB
; ============================================================================
setcol:
            cmp.w   #PAL_FADE,d0
            bhs.s   .nt
            bsr     coltab                  ; (so that pal_flush writes the same again)
.nt         movem.l d0-d4,-(sp)
            move.w  d0,d2
            and.w   #31,d2
            add.w   d2,d2
            add.w   #$180,d2                ; COLORxx register offset
            move.l  d1,d3                   ; high nibbles -> $0RGB
            lsr.l   #8,d3
            lsr.l   #4,d3
            and.w   #$0f00,d3
            move.w  d3,d4
            move.l  d1,d3
            lsr.l   #8,d3
            and.w   #$00f0,d3
            or.w    d3,d4
            move.l  d1,d3
            lsr.l   #4,d3
            and.w   #$000f,d3
            or.w    d3,d4
            btst    #0,H_FLAGS+1(a4)
            bne.s   .aga
            move.w  d4,0(a6,d2.w)
            bra.s   .done
.aga        tst.l   H_GRAD(a4)              ; the copper sky writes BPLCON3 on every
            beq.s   .bank                   ; line: hold the copper while we use it
            move.w  #$0080,$96(a6)          ; DMACON: copper off (it keeps its place)
.bank       move.w  d0,d3                   ; bank select
            lsr.w   #5,d3
            and.w   #7,d3
            ror.w   #3,d3
            or.w    #$0c00,d3
            move.w  d3,$106(a6)
            move.w  d4,0(a6,d2.w)           ; high nibbles
            move.l  d1,d4                   ; low nibbles
            lsr.l   #8,d4
            and.w   #$0f00,d4
            move.l  d1,d0
            lsr.l   #4,d0
            and.w   #$00f0,d0
            or.w    d0,d4
            move.w  d1,d0
            and.w   #$000f,d0
            or.w    d0,d4
            or.w    #$0200,d3               ; LOCT
            move.w  d3,$106(a6)
            move.w  d4,0(a6,d2.w)
            move.w  #$0c00,$106(a6)
            tst.l   H_GRAD(a4)
            beq.s   .done
            move.w  #$8080,$96(a6)          ; copper on again
.done       movem.l (sp)+,d0-d4
            rts

; Many colours at once (palette fades, colour cycling) are worked out first, into v_colhi /
; v_collo, and pal_flush then writes them all in a few lines at the start of the next frame.
; With setcol for each the copper was held for a third of a screen on AGA with a copper sky:
; past the top of the frame, so the bitplane pointers came late and the picture rolled down.
; coltab: backdrop colour d0.w (0..PAL_FADE - 1) = d1 ($00RRGGBB), for pal_flush. Keeps all registers
coltab:     movem.l d0/d2-d3/a0,-(sp)
            lea     v_colhi(a5),a0
            add.w   d0,d0
            add.w   d0,a0
            move.l  d1,d2
            lsr.l   #8,d2
            move.w  d2,d3
            and.w   #$00f0,d3               ; green
            lsr.w   #4,d2
            and.w   #$0f00,d2               ; red
            or.w    d3,d2
            move.w  d1,d3
            lsr.w   #4,d3
            and.w   #$000f,d3               ; blue
            or.w    d3,d2
            move.w  d2,(a0)
            move.l  d1,d2
            lsr.l   #8,d2
            and.w   #$0f00,d2               ; the same of the low nibbles
            move.w  d1,d3
            lsr.w   #4,d3
            and.w   #$00f0,d3
            or.w    d3,d2
            move.w  d1,d3
            and.w   #$000f,d3
            or.w    d3,d2
            move.w  d2,v_collo-v_colhi(a0)
            move.w  #1,v_palout(a5)
            movem.l (sp)+,d0/d2-d3/a0
            rts

; Writes the backdrop colours to their registers when some have changed. Not colour 0: with a
; copper sky it is the border's too, and what changes it writes it. Called just after wait_vbl
; (frame, wait_fire ...). Nothing while a title / end screen's picture has its own colours.
; Keeps all registers
pal_flush:  tst.w   v_palout(a5)
            beq     .r
            tst.w   v_scron(a5)
            bne     .r
            movem.l d0-d5/a0-a2,-(sp)
            move.w  #0,v_palout(a5)
            bsr     pal_ncol                ; d5 = colours
            lea     v_colhi(a5),a0
            btst    #0,H_FLAGS+1(a4)
            bne.s   .aga
            addq.l  #2,a0
            lea     $182(a6),a1
            subq.w  #2,d5
            bmi.s   .out
.o          move.w  (a0)+,(a1)+
            dbf     d5,.o
            bra.s   .out
.aga        tst.l   H_GRAD(a4)              ; the copper sky writes BPLCON3 too
            beq.s   .nh
            move.w  #$0080,$96(a6)
.nh         move.w  #$0c00,d3               ; BPLCON3: bank 0
            moveq   #2,d2                   ; d2 = the bank's first colour x 2 (0 is left out)
.bank       moveq   #32,d4
            cmp.w   d4,d5
            bhs.s   .n
            move.w  d5,d4
.n          sub.w   d4,d5
            move.w  d2,d0
            lsr.w   #1,d0
            sub.w   d0,d4
            subq.w  #1,d4                   ; d4 = colours of this bank - 1
            move.w  d3,$106(a6)
            lea     $180(a6),a1
            add.w   d2,a1
            lea     0(a0,d2.w),a2
            move.w  d4,d0
.h          move.w  (a2)+,(a1)+
            dbf     d0,.h
            move.w  d3,d0
            or.w    #$0200,d0               ; LOCT
            move.w  d0,$106(a6)
            lea     $180(a6),a1
            add.w   d2,a1
            lea     v_collo-v_colhi(a0),a2
            add.w   d2,a2
.l          move.w  (a2)+,(a1)+
            dbf     d4,.l
            lea     64(a0),a0
            moveq   #0,d2
            add.w   #$2000,d3
            tst.w   d5
            bne.s   .bank
            move.w  #$0c00,$106(a6)
            tst.l   H_GRAD(a4)
            beq.s   .out
            move.w  #$8080,$96(a6)
.out        movem.l (sp)+,d0-d5/a0-a2
.r          rts

; ----------------------------------------------------------------------------
; Colour cycling (version 33, LG_CYC; Backdrop page, Cycling tab): the colours of a run of
; palette numbers move round, as Deluxe Paint's. v_curpal keeps every colour in its own place
; (fades and named palettes work on that); only the colour registers are moved, by v_cyco
; places, so pal_tick leaves v_cycmap's colours to cyc_put. pal_flush writes them next frame.
; ----------------------------------------------------------------------------
; Once, from init_display: the list and v_cycmap. Changes d1, d2, a0, a1
cyc_init:   move.l  #0,v_cyc(a5)
            lea     v_cycmap(a5),a1
            moveq   #PAL_FADE/4-1,d1
.clr        move.l  #0,(a1)+
            dbf     d1,.clr
            cmp.w   #33,H_VERSION(a4)
            blo.s   .r
            move.l  v_logic(a5),a0
            move.l  LG_CYC(a0),d1
            beq.s   .r
            lea     0(a4,d1.l),a0
            move.w  (a0)+,d1
            beq.s   .r
            move.w  d1,v_cycnum(a5)
            move.l  a0,v_cyc(a5)
            subq.w  #1,d1
.lp         lea     v_cycmap(a5),a1
            add.w   CY_LO(a0),a1
            move.w  CY_N(a0),d2
            subq.w  #1,d2
.m          move.b  #1,(a1)+
            dbf     d2,.m
            addq.l  #CY_SIZE,a0
            dbf     d1,.lp
.r          rts

; every colour in its own place again (init_palette has just written them so). Keeps all registers
cyc_reset:  tst.l   v_cyc(a5)
            beq.s   .r
            movem.l d1/a0-a2,-(sp)
            move.l  v_cyc(a5),a0
            lea     v_cycw(a5),a1
            lea     v_cyco(a5),a2
            move.w  v_cycnum(a5),d1
            subq.w  #1,d1
.lp         move.w  CY_RATE(a0),(a1)+
            move.w  #0,(a2)+
            addq.l  #CY_SIZE,a0
            dbf     d1,.lp
            movem.l (sp)+,d1/a0-a2
.r          rts

; Each frame (frame, wait_fire): the cycles whose time has come move a step. They stand still
; while the game does (pause, space bar menu, a message box) and while a title / end screen's
; picture shows its own colours. Keeps all registers
cyc_tick:   tst.l   v_cyc(a5)
            beq.s   .r
            tst.w   v_paused(a5)
            bne.s   .r
            tst.w   v_menu(a5)
            bne.s   .r
            tst.w   v_scron(a5)
            bne.s   .r
            movem.l d0-d7/a0-a2,-(sp)
            move.l  v_cyc(a5),a2
            move.w  v_cycnum(a5),d7
            subq.w  #1,d7
            moveq   #0,d6                   ; d6 = 2 x the cycle's number
.lp         lea     v_cycw(a5),a0
            subq.w  #1,0(a0,d6.w)
            bgt.s   .nx
            move.w  CY_RATE(a2),0(a0,d6.w)
            lea     v_cyco(a5),a0
            move.w  0(a0,d6.w),d0
            addq.w  #1,d0
            cmp.w   CY_N(a2),d0
            blo.s   .in
            moveq   #0,d0
.in         move.w  d0,0(a0,d6.w)
            bsr.s   cyc_put
.nx         addq.l  #CY_SIZE,a2
            addq.w  #2,d6
            dbf     d7,.lp
            movem.l (sp)+,d0-d7/a0-a2
.r          rts

; all of them again from v_curpal (pal_tick has changed it). Keeps all registers
cyc_all:    tst.l   v_cyc(a5)
            beq.s   .r
            movem.l d0-d4/d6-d7/a0-a2,-(sp)
            move.l  v_cyc(a5),a2
            move.w  v_cycnum(a5),d7
            subq.w  #1,d7
            moveq   #0,d6
.lp         bsr.s   cyc_put
            addq.l  #CY_SIZE,a2
            addq.w  #2,d6
            dbf     d7,.lp
            movem.l (sp)+,d0-d4/d6-d7/a0-a2
.r          rts

; the colours of cycle a2 (d6 = 2 x its number) where they are now. Changes d0-d4, a0, a1
cyc_put:    move.w  CY_LO(a2),d0            ; d0 = register, d3 = the place in the run it shows
            move.w  CY_N(a2),d2
            lea     v_cyco(a5),a0
            move.w  0(a0,d6.w),d3
            tst.w   CY_BACK(a2)
            bne.s   .go
            neg.w   d3                      ; up: colour 0 of the run is d3 places on
            beq.s   .go
            add.w   d2,d3
.go         lea     v_curpal(a5),a1
            move.w  d0,d1
            lsl.w   #2,d1
            add.w   d1,a1
            move.w  d2,d4
            subq.w  #1,d4
.c          move.w  d3,d1
            lsl.w   #2,d1
            move.l  0(a1,d1.w),d1
            bsr     coltab
            addq.w  #1,d0
            addq.w  #1,d3
            cmp.w   d2,d3
            blo.s   .nw
            moveq   #0,d3
.nw         dbf     d4,.c
            rts

; d0.w = backdrop colour -> d1 = $00RRGGBB in its register now (dl_cop). Keeps the others
cyc_shown:  movem.l d0/d2-d3/d6-d7/a0-a2,-(sp)
            tst.l   v_cyc(a5)
            beq.s   .get
            move.l  v_cyc(a5),a2
            lea     v_cyco(a5),a0
            move.w  v_cycnum(a5),d7
            subq.w  #1,d7
.lp         move.w  (a0)+,d3
            move.w  d0,d2
            sub.w   CY_LO(a2),d2
            cmp.w   CY_N(a2),d2             ; (unsigned: below the run too)
            bhs.s   .nx
            tst.w   CY_BACK(a2)
            bne.s   .dn
            sub.w   d3,d2
            bpl.s   .in
            add.w   CY_N(a2),d2
            bra.s   .in
.dn         add.w   d3,d2
            cmp.w   CY_N(a2),d2
            blo.s   .in
            sub.w   CY_N(a2),d2
.in         add.w   CY_LO(a2),d2
            move.w  d2,d0
            bra.s   .get
.nx         addq.l  #CY_SIZE,a2
            dbf     d7,.lp
.get        lea     v_curpal(a5),a0
            lsl.w   #2,d0
            move.l  0(a0,d0.w),d1
            movem.l (sp)+,d0/d2-d3/d6-d7/a0-a2
            rts

; ============================================================================
;  one frame of game
; ============================================================================
frame:
            bsr     pal_flush               ; the colours the last frame worked out
            bsr     bob_flip                ; BOBs: show last frame's drawing (copper idle here too)
            bsr     shake_tick              ; DO 51: the display's next jolt
            bsr     pal_tick                ; a palette fading in
            bsr     cyc_tick                ; cycling colours: their next step
            addq.w  #1,v_anim(a5)
            move.l  #0,v_jumped(a5)
            move.l  #0,v_aended(a5)
            move.l  #0,v_struck(a5)
            move.w  #0,v_hitn(a5)
            bsr     read_joy
            bsr     read_key
            bsr     key_joy                 ; the keys count as the stick and button
            btst    #2,H_FLAGS+1(a4)        ; God mode: F8 ends the level
            beq.s   .nof8
            cmp.w   #$157,v_key(a5)
            beq     level_skip
.nof8       bsr     pause_tick              ; P: the game waits, silent, until P again
            bne     .wait
            bsr     tool_menu               ; space bar: the tool menu - the game waits while it is open
            bne     .wait
            move.w  v_igot(a5),v_igotp(a5)  ; items got last frame: WHEN 17 sees them now
            move.w  #0,v_igot(a5)
            move.w  #0,v_sectick(a5)
            move.w  #0,v_tout(a5)
            addq.w  #1,v_fcount(a5)
            cmp.w   #50,v_fcount(a5)
            blt.s   .f1
            move.w  #0,v_fcount(a5)
            move.w  #1,v_sectick(a5)
            addq.w  #1,v_ltime(a5)
            bsr     time_tick               ; the time limit: a second less
.f1         bsr     boss_tick               ; a boss's bar, as the last frame left it
            bsr     scroll_tick             ; scrolling backdrop: the scenery moves on
            bsr     spawn_tick              ; a scrolling map's spawners
            bsr     carry_tick              ; fire picks up / throws
            bsr     move_actors
            bsr     vb_poll
            bsr     plat_carry              ; riders move with the platforms they stand on
            bsr     stick_follow            ; actors stuck to another (DO 36) ride with it
            bsr     carry_follow            ; what the player carries rides on its head
            bsr     opt_follow              ; options follow the player's trail
            move.w  v_joy(a5),v_joyprev(a5)
            bsr     cam_follow              ; tile world: camera, new tiles, scroll
            bsr     cam_window
            bsr     tile_anim               ; animated tiles: next pictures, redrawn in view
            bsr     cop_scroll
            bsr     place_sprites
            bsr     vb_poll
            bsr     bob_draw
            bsr     vb_poll
            bsr     item_tick               ; the player picks up items it touches
            bsr     touch_tiles             ; tile world: tiles taken or hurting when touched
            bsr     run_rules
.wait       rts

; keyboard: CIA-A serial port, read each frame (no interrupt). v_key = $100 + the
; raw code of a key pressed this frame ($140 = space), 0 = none
; Up to 4 codes a frame (the keyboard queues the rest). Every code also goes to key_note,
; which keeps v_kslots (which of the 10 LG_KEYS keys are down) for key_joy / fire_down.
read_key:   move.w  #0,v_key(a5)
            btst    #3,$bfed01              ; SP: a key code came in (reading clears it)
            beq.s   .r
            movem.l d0-d3,-(sp)
            moveq   #3,d3
.nx         moveq   #0,d0                   ; (reading the ICR above cleared SP: the code is waiting)
            move.b  $bfec01,d0
            bset    #6,$bfee01              ; handshake: hold KDAT low a moment
            not.b   d0
            ror.b   #1,d0                   ; bit 7 set = let go
            moveq   #3,d1                   ; 3 raster lines (the keyboard wants 85 us)
.w1         move.b  $06(a6),d2
.w2         cmp.b   $06(a6),d2
            beq.s   .w2
            dbf     d1,.w1
            bclr    #6,$bfee01
            bsr     key_note
            tst.b   d0
            bmi.s   .nk
            move.w  d0,v_key(a5)
            or.w    #$100,v_key(a5)
.nk         btst    #3,$bfed01              ; another one already queued?
            beq.s   .done
            dbf     d3,.nx
.done       movem.l (sp)+,d0-d3
.r          rts

; one key code in d0 (bit 7 = let go): sets / clears its bits in v_kslots. Space also
; opens the menu in a game that has one, so there it is not a fire key.
key_note:   movem.l d0-d5/a0,-(sp)
            move.l  v_logic(a5),d1
            beq     .out
            move.l  d1,a0
            lea     LG_KEYS(a0),a0
            moveq   #0,d4
            tst.b   d0
            bpl.s   .mk
            moveq   #1,d4                   ; let go
.mk         and.b   #$7f,d0
            move.w  v_kslots(a5),d5
            moveq   #0,d1
.sl         cmp.b   0(a0,d1.w),d0
            bne.s   .ns
            tst.w   d4
            bne.s   .rel
            cmp.b   #$40,d0
            bne.s   .set
            cmp.w   #8,d1
            blt.s   .set
            bsr     menu_any
            bne.s   .ns
.set        bset    d1,d5
            bra.s   .ns
.rel        bclr    d1,d5
.ns         addq.w  #1,d1
            cmp.w   #10,d1
            blt.s   .sl
            tst.w   v_btn2(a5)              ; the second button's two keys: bits 10 and 11
            beq.s   .nb2
            move.l  v_logic(a5),a0
            lea     LG_KEY2(a0),a0
            moveq   #0,d1
.s2         cmp.b   0(a0,d1.w),d0
            bne.s   .n2
            moveq   #10,d2
            add.w   d1,d2
            bset    d2,d5
            tst.w   d4
            beq.s   .n2
            bclr    d2,d5
.n2         addq.w  #1,d1
            cmp.w   #2,d1
            blt.s   .s2
.nb2        move.w  d5,v_kslots(a5)
.out        movem.l (sp)+,d0-d5/a0
            rts

; the keys down -> v_joy bits (0 up, 1 down, 2 left, 3 right, 4 fire, 5 second button): called after read_key
key_joy:    movem.l d0-d3,-(sp)
            move.w  v_kslots(a5),d0
            beq.s   .r
            moveq   #0,d1
            moveq   #0,d2
.l          move.w  d0,d3
            and.w   #3,d3
            beq.s   .n
            bset    d2,d1
.n          lsr.w   #2,d0
            addq.w  #1,d2
            cmp.w   #6,d2
            blt.s   .l
            or.w    d1,v_joy(a5)
.r          movem.l (sp)+,d0-d3
            rts

; d0.w <> 0 (Z clear) when the fire button or a fire key is down
fire_down:  moveq   #0,d0
            btst    #7,$bfe001
            bne.s   .k
            moveq   #1,d0
.k          move.w  v_kslots(a5),-(sp)
            and.w   #$300,(sp)
            beq.s   .nk
            moveq   #1,d0
.nk         addq.l  #2,sp
            tst.w   d0
            rts

; the space bar menu (a tile world with tools, or a game with items): space opens it in
; the HUD row, left / right choose, fire or space take it - a tool, an item to use (WHEN 18)
; or a recipe to make. Z clear while it is open (the game waits)
tool_menu:  movem.l d1-d3/a0,-(sp)
            bsr     menu_any
            beq     .none
            tst.w   v_fwait(a5)             ; fire chose a tool: ignore it until let go
            beq.s   .fw
            move.w  v_joy(a5),d2
            btst    #4,d2
            bne.s   .fh
            move.w  #0,v_fwait(a5)
            bra.s   .fw
.fh         and.w   #$ffef,v_joy(a5)
.fw         tst.w   v_menu(a5)
            bne.s   .open
            cmp.w   #$140,v_key(a5)
            bne     .none
            bsr     menu_build
            move.w  v_mn(a5),d1
            beq     .none                   ; nothing in it now
            move.w  #1,v_menu(a5)
            move.w  #0,v_msel(a5)
            move.w  v_tool(a5),d2           ; the tool in use (tools come first)
            cmp.w   d1,d2
            bhs.s   .sel
            tst.b   v_ment(a5)
            bne.s   .sel
            move.w  d2,v_msel(a5)
.sel        bsr     menu_draw
            bra     .yes
.open       move.w  v_mn(a5),d1
            move.w  v_joy(a5),d2            ; newly pressed
            move.w  v_joyprev(a5),d3
            not.w   d3
            and.w   d3,d2
            btst    #2,d2
            beq.s   .m1
            subq.w  #1,v_msel(a5)           ; left
            bpl.s   .md
            move.w  d1,v_msel(a5)
            subq.w  #1,v_msel(a5)
            bra.s   .md
.m1         btst    #3,d2
            beq.s   .m2
            addq.w  #1,v_msel(a5)           ; right
            cmp.w   v_msel(a5),d1
            bhi.s   .md
            move.w  #0,v_msel(a5)
.md         bsr     menu_draw
            bra.s   .yes
.m2         btst    #4,d2
            beq.s   .m3
            move.w  #1,v_fwait(a5)
            bra.s   .take
.m3         cmp.w   #$140,v_key(a5)
            bne.s   .yes
.take       bsr     menu_take
            move.w  #0,v_menu(a5)
            bsr     menu_clear
            bsr     draw_hud
.yes        move.w  v_joy(a5),v_joyprev(a5)
            movem.l (sp)+,d1-d3/a0
            moveq   #1,d0
            rts
.none       movem.l (sp)+,d1-d3/a0
            moveq   #0,d0
            rts

; Z clear when the game can have a space bar menu: a tile world with tools, or items
menu_any:   movem.l d0/a0,-(sp)
            moveq   #0,d0
            tst.w   v_tmode(a5)
            beq.s   .it
            move.l  v_tiles(a5),a0
            tst.w   T_NTOOL(a0)
            bne.s   .yes
.it         move.l  v_items(a5),d0
            beq.s   .o
            move.l  d0,a0
            moveq   #0,d0
            tst.w   IT_N(a0)
            beq.s   .o
.yes        moveq   #1,d0
.o          tst.w   d0
            movem.l (sp)+,d0/a0
            rts

; the menu's entries now (v_ment, v_mn): the tools, the items the player carries, then the
; recipes it can make
menu_build: movem.l d0-d2/a0-a1,-(sp)
            lea     v_ment(a5),a1
            moveq   #0,d1                   ; entries
            tst.w   v_tmode(a5)
            beq.s   .items
            move.l  v_tiles(a5),a0
            move.w  T_NTOOL(a0),d2
            moveq   #0,d0
            bra.s   .tc
.t          move.b  #0,(a1)+
            move.b  d0,(a1)+
            addq.w  #1,d1
            addq.w  #1,d0
.tc         dbf     d2,.t
.items      move.l  v_items(a5),d0
            beq.s   .o
            move.l  d0,a0
            move.w  IT_N(a0),d2
            moveq   #0,d0
            lea     v_icnt(a5),a0
            bra.s   .ic
.i          tst.w   (a0)+
            beq.s   .in
            cmp.w   #MENU_MAX,d1
            bhs.s   .o
            move.b  #1,(a1)+
            move.b  d0,(a1)+
            addq.w  #1,d1
.in         addq.w  #1,d0
.ic         dbf     d2,.i
            move.l  v_items(a5),a0
            move.w  IT_NR(a0),d2
            moveq   #0,d0
            bra.s   .rc
.r          move.l  a0,-(sp)
            bsr     recipe_can
            move.l  (sp)+,a0
            beq.s   .rn
            cmp.w   #MENU_MAX,d1
            bhs.s   .o
            move.b  #2,(a1)+
            move.b  d0,(a1)+
            addq.w  #1,d1
.rn         addq.w  #1,d0
.rc         dbf     d2,.r
.o          move.w  d1,v_mn(a5)
            movem.l (sp)+,d0-d2/a0-a1
            rts

; the entry picked (v_msel): take the tool, use the item (WHEN 18 rules see it), or make the recipe
menu_take:  movem.l d0-d1/a0,-(sp)
            move.w  v_msel(a5),d0
            cmp.w   v_mn(a5),d0
            bhs.s   .o
            add.w   d0,d0
            lea     v_ment(a5),a0
            moveq   #0,d1
            move.b  1(a0,d0.w),d1           ; its number
            move.b  0(a0,d0.w),d0           ; its kind
            beq.s   .tool
            cmp.b   #1,d0
            beq.s   .item
            move.w  d1,d0
            bsr     recipe_make
            bra.s   .o
.item       move.w  d1,v_useit(a5)
            move.w  #0,v_uspent(a5)
            bra.s   .o
.tool       move.w  d1,v_tool(a5)
            move.l  #-1,v_digc(a5)
.o          movem.l (sp)+,d0-d1/a0
            rts

; the HUD row as the menu. With items: the entry picked, '< USE KEY 2 >'; with tools only:
; each tool's name, the one picked in the message colour
menu_draw:  movem.l d0-d7/a0-a1,-(sp)
            bsr     menu_clear
            move.l  v_items(a5),d0
            beq.s   .tools
            move.l  d0,a0
            tst.w   IT_N(a0)
            bne     menu_entry
.tools
            move.w  #-1,v_shadow(a5)
            move.l  v_tiles(a5),a1
            move.w  T_NTOOL(a1),d7
            move.w  T_NT(a1),d0
            mulu    #12,d0
            lea     T_PROPS(a1,d0.l),a1     ; the tools
            move.w  v_hudrow(a5),d2
            moveq   #0,d1
            moveq   #0,d6
.t          move.w  H_HUDCOL(a4),d3
            moveq   #' ',d0
            cmp.w   v_msel(a5),d6
            bne.s   .mk
            move.w  H_MSGCOL(a4),d3
            moveq   #'>',d0
.mk         bsr     draw_char
            addq.w  #1,d1
            lea     TL_NAME(a1),a0
            moveq   #7,d5
.c          moveq   #0,d0
            move.b  (a0)+,d0
            beq.s   .e
            bsr     draw_char
            addq.w  #1,d1
            dbf     d5,.c
.e          addq.w  #1,d1
            lea     TL_SIZE(a1),a1
            addq.w  #1,d6
            cmp.w   d7,d6
            blt.s   .t
            movem.l (sp)+,d0-d7/a0-a1
            rts

; (menu_draw with items, its registers saved) the entry picked, centred in the message
; colour: '< PICKAXE >', '< USE KEY 2 >', '< MAKE TORCH >'
menu_entry: lea     v_text(a5),a1
            move.b  #'<',(a1)+
            move.b  #' ',(a1)+
            move.w  v_msel(a5),d0
            cmp.w   v_mn(a5),d0
            bhs     .end
            add.w   d0,d0
            lea     v_ment(a5),a0
            moveq   #0,d6
            move.b  1(a0,d0.w),d6           ; its number
            move.b  0(a0,d0.w),d7           ; its kind
            bne.s   .ni
            move.l  v_tiles(a5),a0          ; a tool: its name
            move.w  T_NT(a0),d0
            mulu    #12,d0
            lea     T_PROPS(a0,d0.l),a0
            move.w  d6,d0
            mulu    #TL_SIZE,d0
            add.l   d0,a0
            lea     TL_NAME(a0),a0
            moveq   #8,d1
            bsr     copyn
            bra.s   .end
.ni         cmp.b   #1,d7
            bne.s   .rcp
            lea     str_use(pc),a0          ; an item: its name and how many
            moveq   #8,d1
            bsr     copyn
            move.w  d6,d0
            bsr     item_rec
            beq.s   .end
            lea     IT_NAME(a0),a0
            moveq   #8,d1
            bsr     copyn
            move.b  #' ',(a1)+
            lea     v_icnt(a5),a0
            add.w   d6,d6
            moveq   #0,d0
            move.w  0(a0,d6.w),d0
            divu    #10,d0
            tst.w   d0
            beq.s   .units
            add.b   #'0',d0
            move.b  d0,(a1)+
.units      swap    d0
            add.b   #'0',d0
            move.b  d0,(a1)+
            bra.s   .end
.rcp        lea     str_make(pc),a0         ; a recipe: what it makes
            moveq   #8,d1
            bsr     copyn
            move.w  d6,d0
            bsr     recipe_rec
            beq.s   .end
            move.w  RC_OUT(a0),d0
            bsr     item_rec
            beq.s   .end
            lea     IT_NAME(a0),a0
            moveq   #8,d1
            bsr     copyn
.end        move.b  #' ',(a1)+
            move.b  #'>',(a1)+
            move.b  #0,(a1)
            lea     v_text(a5),a0
            move.l  a1,d1
            sub.l   a0,d1
            neg.w   d1
            add.w   #40,d1
            asr.w   #1,d1
            bpl.s   .col
            moveq   #0,d1
.col        move.w  v_hudrow(a5),d2
            move.w  H_MSGCOL(a4),d3
            move.w  #-1,v_shadow(a5)
            bsr     draw_text
            movem.l (sp)+,d0-d7/a0-a1
            rts

; copies up to d1 letters from a0 to a1 (stops at a 0; a1 moves on)
copyn:      movem.l d0-d1/a0,-(sp)
            bra.s   .lc
.c          move.b  (a0)+,d0
            beq.s   .e
            move.b  d0,(a1)+
.lc         dbf     d1,.c
.e          movem.l (sp)+,d0-d1/a0
            rts

; the HUD row back to its background (draw_hud then puts the HUD back)
menu_clear: movem.l d0-d3,-(sp)
            move.w  #-1,v_shadow(a5)
            move.w  v_hudrow(a5),d2
            moveq   #0,d3
            moveq   #39,d1
.c          moveq   #' ',d0
            bsr     draw_char
            dbf     d1,.c
            movem.l (sp)+,d0-d3
            rts

; a0 = tile world block -> a1 = the tool in use
tool_rec:   move.w  T_NT(a0),d4
            mulu    #12,d4
            lea     T_PROPS(a0,d4.l),a1
            move.w  v_tool(a5),d4
            mulu    #TL_SIZE,d4
            add.l   d4,a1
            rts

; The joystick in port 2 -> v_joy: bit 0 up, 1 down, 2 left, 3 right, 4 fire, 5 second button.
; JOY1DAT: bit 1 = right, bit 9 = left; down = bit 1 xor bit 0, up = bit 9 xor
; bit 8 (the counter bits). Fire = CIA-A PRA ($bfe001) bit 7, 0 when pressed. The second
; button (a CD32 pad's blue one) = POTGOR bit 14 (pin 9), 0 when pressed; only looked at in a
; game that uses it (v_btn2), and a one-button joystick leaves the line high.
; Changes d0-d2. Called by frame.
read_joy:
            move.w  $0c(a6),d0              ; JOY1DAT (port 2)
            moveq   #0,d2
            btst    #1,d0
            beq.s   .nr
            or.w    #8,d2                   ; right
.nr         btst    #9,d0
            beq.s   .nl
            or.w    #4,d2                   ; left
.nl         move.w  d0,d1
            lsr.w   #1,d1
            eor.w   d0,d1
            btst    #0,d1
            beq.s   .nd
            or.w    #2,d2                   ; down
.nd         btst    #8,d1
            beq.s   .nu
            or.w    #1,d2                   ; up
.nu         btst    #7,$bfe001
            bne.s   .nf
            or.w    #16,d2                  ; fire (port 2)
.nf         tst.w   v_btn2(a5)
            beq.s   .n2
            move.w  $16(a6),d0              ; POTGOR
            btst    #14,d0
            bne.s   .n2
            or.w    #32,d2                  ; the second button
.n2         move.w  d2,v_joy(a5)
            rts

; ============================================================================
;  actor movement
; ============================================================================
; Once a frame: moves every actor by its role (A_ROLE) - 0 player (joystick),
; 1 bouncer (= 2 + 3), 2 / 3 patrol across / up-down between pat_lim's limits
; (or diagonally with CARRY_DIAG, .diag),
; 4 chaser (one pixel a step towards the player, v_spd steps), 6 platform
; player (walk, jump, physics), 7 hopper, 8 faller, 9 shot, 10 flyer (fly_move),
; 11 option (opt_follow moves it), 12 effect (drifts with the scenery). A
; thrown actor (v_thr) or a shot in flight (v_thr = SHOT_FLY) flies instead.
; Counts down v_safe / v_hitf / v_life, keeps v_ox / v_oy (where it was), and in
; a tile world stops non-gravity roles at walls. Actors with A_FIRE fire by
; themselves (foe_fire). Also builds v_vismask first (bit per shown actor).
; Loop registers: d7 = actor, d5 = its offset, a2 = its record, d6 = H_NACT.
; Changes d0-d7, a0, a2 (and the routines it calls). Called by frame.
move_actors:
            move.w  H_NACT(a4),d6
            beq     .done
            moveq   #0,d0                   ; v_vismask: the actors shown now (only shots,
            move.w  d6,d7                   ; options and effects - which no shot hits - come
            subq.w  #1,d7                   ; out while they move)
            move.w  d7,d5
            lsl.w   #ACTV_SHIFT,d5
.vm         add.l   d0,d0
            tst.w   v_vis(a5,d5.w)
            beq.s   .vm0
            addq.l  #1,d0
.vm0        sub.w   #1<<ACTV_SHIFT,d5
            dbf     d7,.vm
            move.l  d0,v_vismask(a5)
            bsr     plat_save               ; where the actors that can be stood on start the frame
            move.l  H_ACTORS(a4),d0
            lea     0(a4,d0.l),a2
            moveq   #0,d7
.loop       move.w  d7,d5
            lsl.w   #ACTV_SHIFT,d5
            tst.w   v_vis(a5,d5.w)          ; a hidden shot, flyer or effect with nothing
            bne.s   .live                   ; counting down: nothing to do (most of a
            move.w  A_ROLE(a2),d0           ; shoot 'em up's actors, most of the time)
            cmp.w   #ROLE_SHOT,d0
            beq.s   .idle
            cmp.w   #ROLE_FLY,d0
            beq.s   .idle
            cmp.w   #ROLE_FX,d0
            bne.s   .live
.idle       tst.w   v_thr(a5,d5.w)
            bne.s   .live
            tst.w   v_life(a5,d5.w)
            bne.s   .live
            tst.w   v_safe(a5,d5.w)
            bne.s   .live
            tst.w   v_hitf(a5,d5.w)
            beq     .adv2
.live       move.w  v_ax(a5,d5.w),v_ox(a5,d5.w)
            move.w  v_ay(a5,d5.w),v_oy(a5,d5.w)
            tst.w   v_safe(a5,d5.w)         ; immunity counts down
            beq.s   .nosafe
            subq.w  #1,v_safe(a5,d5.w)
.nosafe     tst.w   v_hitf(a5,d5.w)         ; the white flash of a hit fades
            beq.s   .nohf
            subq.w  #1,v_hitf(a5,d5.w)
.nohf       tst.w   v_life(a5,d5.w)         ; shown-for-a-moment actors hide again
            beq.s   .nolife
            subq.w  #1,v_life(a5,d5.w)
            bne.s   .nolife
            move.w  #0,v_vis(a5,d5.w)
.nolife     tst.w   A_OFF(a2)               ; not on this level
            bne     .next
            tst.w   v_still(a5,d5.w)        ; stopped by DO 41: it stays where it is
            bne     .adv
            cmp.w   v_carry(a5),d7          ; carried: carry_follow places it
            beq     .adv
            tst.w   v_thr(a5,d5.w)          ; thrown: it flies
            bne     .fly
            move.w  A_ROLE(a2),d0
            beq     .player
            cmp.w   #ROLE_FLY,d0
            beq     .flyer
            cmp.w   #ROLE_FX,d0
            beq     .fx
            cmp.w   #ROLE_OPT,d0            ; options: opt_follow places them
            beq     .adv
            cmp.w   #6,d0
            beq     .platform
            cmp.w   #7,d0
            beq     .hopper
            cmp.w   #8,d0
            beq     .faller
            cmp.w   #4,d0
            beq     .chaser
            cmp.w   #3,d0
            beq.s   .pat
            cmp.w   #2,d0
            bne.s   .npat
.pat        btst    #CARRY_DIAG,A_CARRY+1(a2)
            bne     .diag
            cmp.w   #3,d0
            beq     .vert
            bra     .horiz
.npat       cmp.w   #1,d0
            beq     .horiz
            bra     .next                   ; role 5 (still), a shot not in flight: no move

            ; ---- role 0: moves v_spd pixels a frame the way the stick points
            ; (v_joy bits 0 up, 1 down, 2 left, 3 right), kept on the screen
.player     tst.w   v_tmode(a5)             ; tile world: fire digs / places instead of moving
            beq.s   .pmv
            bsr     weapon_tick
            bsr     tile_dig
            bne     .next
.pmv        move.w  v_spd(a5,d5.w),d1
            move.w  v_joy(a5),d2
            btst    #0,d2
            beq.s   .pu
            move.w  v_ay(a5,d5.w),d0
            sub.w   d1,d0
            bge.s   .pu1
            moveq   #0,d0
.pu1        move.w  d0,v_ay(a5,d5.w)
.pu         btst    #1,d2
            beq.s   .pd
            move.w  v_ay(a5,d5.w),d0
            add.w   d1,d0
            cmp.w   A_YMAX(a2),d0
            ble.s   .pd1
            move.w  A_YMAX(a2),d0
.pd1        move.w  d0,v_ay(a5,d5.w)
.pd         btst    #2,d2
            beq.s   .pl
            move.w  v_ax(a5,d5.w),d0
            sub.w   d1,d0
            bge.s   .pl1
            moveq   #0,d0
.pl1        move.w  d0,v_ax(a5,d5.w)
.pl         btst    #3,d2
            beq.s   .pr
            move.w  v_ax(a5,d5.w),d0
            add.w   d1,d0
            cmp.w   A_XMAX(a2),d0
            ble.s   .pr1
            move.w  A_XMAX(a2),d0
.pr1        move.w  d0,v_ax(a5,d5.w)
.pr         bra     .next

            ; ---- roles 1 / 2: across (v_dx 0 = going right, 1 = left)
.horiz      move.w  A_X(a2),d0              ; d2..d3: where it patrols
            move.w  A_LEFT(a2),d2
            move.w  A_XMAX(a2),d3
            bsr     pat_lim
            move.w  v_spd(a5,d5.w),d1
            move.w  v_ax(a5,d5.w),d0
            btst    #CARRY_EASE,A_CARRY+1(a2)
            beq.s   .hne
            lea     v_xsub(a5,d5.w),a0
            bsr     ease_step               ; d1 = pixels this frame, slower near the ends
.hne
            tst.w   v_dx(a5,d5.w)
            bne.s   .hl
            add.w   d1,d0
            cmp.w   d3,d0
            ble.s   .hs
            move.w  #1,v_dx(a5,d5.w)        ; the end: turn round (where it is, if a rule
            move.w  v_ax(a5,d5.w),d0        ; put it past the end - it walks back in)
            cmp.w   d3,d0
            bge.s   .hs
            move.w  d3,d0
            bra.s   .hs
.hl         sub.w   d1,d0
            cmp.w   d2,d0
            bge.s   .hs
            move.w  #0,v_dx(a5,d5.w)
            move.w  v_ax(a5,d5.w),d0
            cmp.w   d2,d0
            ble.s   .hs
            move.w  d2,d0
.hs         move.w  d0,v_ax(a5,d5.w)
            cmp.w   #1,A_ROLE(a2)           ; bouncer also moves vertically
            bne     .next

            ; ---- roles 1 / 3: up and down (v_dy 0 = going down, 1 = up)
.vert       move.w  A_Y(a2),d0
            move.w  A_UP(a2),d2
            move.w  A_YMAX(a2),d3
            bsr     pat_lim
            move.w  v_spd(a5,d5.w),d1
            move.w  v_ay(a5,d5.w),d0
            btst    #CARRY_EASE,A_CARRY+1(a2)
            beq.s   .vne
            lea     v_ysub(a5,d5.w),a0
            bsr     ease_step
.vne
            tst.w   v_dy(a5,d5.w)
            bne.s   .vu
            add.w   d1,d0
            cmp.w   d3,d0
            ble.s   .vs
            move.w  #1,v_dy(a5,d5.w)        ; (as across)
            move.w  v_ay(a5,d5.w),d0
            cmp.w   d3,d0
            bge.s   .vs
            move.w  d3,d0
            bra.s   .vs
.vu         sub.w   d1,d0
            cmp.w   d2,d0
            bge.s   .vs
            move.w  #0,v_dy(a5,d5.w)
            move.w  v_ay(a5,d5.w),d0
            cmp.w   d2,d0
            ble.s   .vs
            move.w  d2,d0
.vs         move.w  d0,v_ay(a5,d5.w)
            bra     .next

            ; ---- roles 2 / 3 with CARRY_DIAG: at 45 degrees, back and forth along one
            ; line. Across leads (pat_lim on x, v_dx 0 = right, 1 = left, turning as
            ; .horiz); y moves as far as x did - down while going right when A_LEFT =
            ; A_UP (it starts right-down or left-up), else up. A step that would take y
            ; off the top or bottom is not taken: it turns the way y comes back in.
.diag       move.w  A_X(a2),d0
            move.w  A_LEFT(a2),d2
            move.w  A_XMAX(a2),d3
            bsr     pat_lim
            move.w  v_spd(a5,d5.w),d1
            move.w  v_ax(a5,d5.w),d0
            tst.w   v_dx(a5,d5.w)
            bne.s   .dl
            add.w   d1,d0
            cmp.w   d3,d0
            ble.s   .dx
            move.w  #1,v_dx(a5,d5.w)        ; (as across)
            move.w  v_ax(a5,d5.w),d0
            cmp.w   d3,d0
            bge.s   .dx
            move.w  d3,d0
            bra.s   .dx
.dl         sub.w   d1,d0
            cmp.w   d2,d0
            bge.s   .dx
            move.w  #0,v_dx(a5,d5.w)
            move.w  v_ax(a5,d5.w),d0
            cmp.w   d2,d0
            ble.s   .dx
            move.w  d2,d0
.dx         move.w  d0,d1                   ; d1 = how far x moves
            sub.w   v_ax(a5,d5.w),d1
            move.w  A_LEFT(a2),d2
            cmp.w   A_UP(a2),d2
            beq.s   .dy
            neg.w   d1                      ; up while going right
.dy         move.w  d1,d4                   ; d4 = how far y moves
            add.w   v_ay(a5,d5.w),d1        ; d1 = the new y
            cmp.w   v_ytop(a5),d1           ; (further out only: one a rule put out there comes in)
            bge.s   .dyb
            tst.w   d4
            bmi.s   .dt
.dyb        move.w  A_YMAX(a2),d3
            add.w   v_ybot(a5),d3
            sub.w   #256,d3
            cmp.w   d3,d1
            ble.s   .dyk
            tst.w   d4
            bgt.s   .dt
.dyk
            move.w  d0,v_ax(a5,d5.w)
            move.w  d1,v_ay(a5,d5.w)
            bra     .next
.dt         moveq   #0,d0                   ; off the top: the way y grows,
            tst.w   d4                      ; off the bottom: the way it shrinks
            bmi.s   .dt1
            moveq   #1,d0
.dt1        move.w  A_LEFT(a2),d2           ; (y grows going right when A_LEFT = A_UP)
            cmp.w   A_UP(a2),d2
            beq.s   .dt2
            eor.w   #1,d0
.dt2        move.w  d0,v_dx(a5,d5.w)
            bra     .next

            ; ---- role 4: v_spd steps of one pixel towards the player (actor 0 if
            ; there is no player), x and y each step
.chaser     move.w  H_PLAYER(a4),d4
            bge.s   .ct
            moveq   #0,d4
.ct         cmp.w   d7,d4
            beq     .next
            lsl.w   #ACTV_SHIFT,d4
            move.w  v_spd(a5,d5.w),d3
            subq.w  #1,d3
            bmi     .next
.cl         move.w  v_ax(a5,d5.w),d0
            cmp.w   v_ax(a5,d4.w),d0
            beq.s   .cy
            blt.s   .cxi
            subq.w  #1,v_ax(a5,d5.w)
            bra.s   .cy
.cxi        addq.w  #1,v_ax(a5,d5.w)
.cy         move.w  v_ay(a5,d5.w),d0
            cmp.w   v_ay(a5,d4.w),d0
            beq.s   .cn
            blt.s   .cyi
            subq.w  #1,v_ay(a5,d5.w)
            bra.s   .cn
.cyi        addq.w  #1,v_ay(a5,d5.w)
.cn         dbf     d3,.cl
            bra     .next                   ; (it used to run on into the platform player's code)

.platform  tst.w   v_tmode(a5)             ; tile world: fire digs / places instead of walking
            beq.s   .plmv
            bsr     weapon_tick
            bsr     tile_dig
            bne     .pphys
.plmv       move.w  v_spd(a5,d5.w),d1      ; walk left / right
            move.w  v_joy(a5),d2
            btst    #2,d2
            beq.s   .wl
            move.w  v_ax(a5,d5.w),d0
            sub.w   d1,d0
            bge.s   .wl1
            moveq   #0,d0
.wl1        move.w  d0,v_ax(a5,d5.w)
.wl         btst    #3,d2
            beq.s   .wr
            move.w  v_ax(a5,d5.w),d0
            add.w   d1,d0
            cmp.w   A_XMAX(a2),d0
            ble.s   .wr1
            move.w  A_XMAX(a2),d0
.wr1        move.w  d0,v_ax(a5,d5.w)
.wr         tst.w   v_gnd(a5,d5.w)          ; jump: fire or up, just pressed
            beq.s   .pphys
            move.w  v_joyprev(a5),d0        ; d0 = bits pressed this frame, not last
            not.w   d0
            and.w   d2,d0
            moveq   #17,d3                  ; up or fire jumps (only up when fire digs)
            tst.w   v_tmode(a5)
            beq.s   .jk
            move.l  v_tiles(a5),a0
            btst    #0,T_FLAGS+1(a0)
            beq.s   .jk
            moveq   #1,d3
.jk         btst    #CARRY_JUMP2,A_CARRY+1(a2)
            beq.s   .jk1
            moveq   #33,d3                  ; 'Jumps with' the second button: that or up, not fire
.jk1        and.w   d3,d0
            beq.s   .pphys
            move.w  A_JUMP(a2),d0
            neg.w   d0
            move.w  d0,v_vy(a5,d5.w)
            bsr     jumped
.pphys      bsr     col_walls               ; not into the side of a column
            bsr     physics
            bra     .next

            ; ---- role 7: on the ground it waits a random while (v_tmr), crouches
            ; HOP_SQUAT frames (v_squat: the A_SPR2 frame), then jumps; in the air
            ; it drifts across (v_dx) every other frame
.hopper     tst.w   v_gnd(a5,d5.w)
            beq.s   .hair
            tst.w   v_squat(a5,d5.w)        ; crouching, about to spring
            bne.s   .squat
            addq.w  #1,v_tmr(a5,d5.w)
            bsr     rand
            and.w   #31,d0
            add.w   #30,d0
            cmp.w   v_tmr(a5,d5.w),d0
            bgt     .hphys
            move.w  #0,v_tmr(a5,d5.w)
            move.w  #HOP_SQUAT,v_squat(a5,d5.w)
            bra     .hphys
.squat      subq.w  #1,v_squat(a5,d5.w)
            bne     .hphys
            move.w  v_spd(a5,d5.w),d0       ; jump height grows with speed
            mulu    #7,d0
            add.w   #HOP_JUMP,d0
            neg.w   d0
            move.w  d0,v_vy(a5,d5.w)
            bsr     jumped
            bsr     rand
            and.w   #3,d0
            bne     .hphys
            eor.w   #1,v_dx(a5,d5.w)        ; sometimes turn round
            bra     .hphys
.hair       btst    #0,v_anim+1(a5)         ; drift sideways every other frame
            beq     .hphys
            move.w  v_spd(a5,d5.w),d1
            move.w  v_ax(a5,d5.w),d0
            tst.w   v_dx(a5,d5.w)
            bne.s   .hjl
            add.w   d1,d0
            cmp.w   A_XMAX(a2),d0
            ble.s   .hjs
            move.w  A_XMAX(a2),d0
            move.w  #1,v_dx(a5,d5.w)
            bra.s   .hjs
.hjl        sub.w   d1,d0
            bge.s   .hjs
            moveq   #0,d0
            move.w  #0,v_dx(a5,d5.w)
.hjs        move.w  d0,v_ax(a5,d5.w)
.hphys      bsr     physics
            bra     .next

.faller     bsr     physics
            bra     .next

.flyer      tst.w   v_vis(a5,d5.w)          ; hidden: it waits where it is
            beq     .adv
            bsr     fly_move
            bra     .adv

.fx         tst.w   v_vis(a5,d5.w)          ; an effect drifts with the scenery
            beq     .adv
            move.w  v_sdx(a5),d0
            add.w   d0,v_ax(a5,d5.w)
            move.w  v_sdy(a5),d0
            add.w   d0,v_ay(a5,d5.w)
            bra     .adv

            ; ---- thrown (v_thr 1 flying at things, 2 spent): v_tvx pixels a frame
            ; across, gravity down, until it lands
.fly        cmp.w   #SHOT_FLY,v_thr(a5,d5.w)
            beq     .shot
            move.w  v_ax(a5,d5.w),d0        ; across, stopped by the edges
            add.w   v_tvx(a5,d5.w),d0
            bpl.s   .fl0
            moveq   #0,d0
            move.w  #0,v_tvx(a5,d5.w)
.fl0        cmp.w   A_XMAX(a2),d0
            ble.s   .fl1
            move.w  A_XMAX(a2),d0
            move.w  #0,v_tvx(a5,d5.w)
.fl1        move.w  d0,v_ax(a5,d5.w)
            bsr     physics                 ; up and down (and tile walls)
            tst.w   v_tvx(a5,d5.w)          ; a wall stopped it: it drops
            beq.s   .fl2
            move.w  v_ax(a5,d5.w),d0
            cmp.w   v_ox(a5,d5.w),d0
            bne.s   .fl2
            move.w  #0,v_tvx(a5,d5.w)
.fl2        tst.w   v_gnd(a5,d5.w)          ; landed
            beq.s   .fl3
            tst.w   v_vy(a5,d5.w)
            bmi.s   .fl3
            move.w  #0,v_thr(a5,d5.w)
            move.w  #0,v_tvx(a5,d5.w)
            bra     .adv
.fl3        cmp.w   #1,v_thr(a5,d5.w)       ; still flying at things
            bne     .adv
            bsr     throw_hits
            bra     .adv

.shot       cmp.w   #6,A_UP(a2)             ; a homing missile turns towards its target
            bne.s   .shmv
            bsr     missile_steer
.shmv       move.w  v_tvx(a5,d5.w),d0       ; a shot flies straight, 1/16 pixels a frame
            add.w   v_xsub(a5,d5.w),d0
            move.w  d0,d1
            and.w   #15,d1
            move.w  d1,v_xsub(a5,d5.w)
            asr.w   #4,d0
            add.w   v_ax(a5,d5.w),d0
            move.w  v_tvy(a5,d5.w),d1
            add.w   v_ysub(a5,d5.w),d1
            move.w  d1,d2
            and.w   #15,d2
            move.w  d2,v_ysub(a5,d5.w)
            asr.w   #4,d1
            add.w   v_ay(a5,d5.w),d1
            move.w  d0,v_ax(a5,d5.w)
            move.w  d1,v_ay(a5,d5.w)
            tst.w   v_tmode(a5)
            bne.s   .sht
            tst.w   d0                      ; one screen: gone at its edges
            bmi.s   .shend
            cmp.w   A_XMAX(a2),d0
            bgt.s   .shend
            tst.w   d1
            bmi.s   .shend
            cmp.w   A_YMAX(a2),d1
            bgt.s   .shend
            bra.s   .shhit
.sht        bsr     box_solid               ; a tile world: gone in a wall or out of view
            bne.s   .shend
            move.w  d7,d0
            bsr     on_screen
            beq.s   .shend
.shhit      bsr     shot_hits
            beq     .adv
.shend      move.w  #0,v_vis(a5,d5.w)
            move.w  #0,v_thr(a5,d5.w)
            bra     .adv

.next       tst.w   v_hudkeep(a5)
            beq.s   .nhk
            bsr     hud_keep
.nhk        tst.l   v_solall(a5)            ; the player against a solid actor
            beq.s   .nsol
            move.w  A_ROLE(a2),d0
            beq.s   .sol
            cmp.w   #6,d0
            bne.s   .nsol
.sol        bsr     solid_walls
.nsol       tst.w   v_tmode(a5)             ; tile world: walls stop it (gravity roles did it in physics)
            beq.s   .adv
            cmp.w   #6,A_ROLE(a2)
            bge.s   .adv
            btst    #CARRY_DIAG,A_CARRY+1(a2)
            bne.s   .tdg
            bsr     tile_hres
            bsr     tile_vres
            bra.s   .adv
.tdg        bsr     tile_dres               ; a diagonal patrol: back and turn round
.adv        tst.w   A_FIRE(a2)              ; it fires by itself
            bmi.s   .adv2
            bsr     foe_fire
.adv2       lea     ACT_SIZE(a2),a2
            addq.w  #1,d7
            cmp.w   d6,d7
            blt     .loop
.done       rts

; ----------------------------------------------------------------------------
; Actors keep out of the HUD (H_FLAGS bit 7, Home page). hud_area, once from init_display,
; finds the lines they have: v_ytop..v_ybot. A standard HUD counts in the top or bottom four
; rows. Not in a tile world: its sprites go behind the strip. Changes d1, d2, a0
; ----------------------------------------------------------------------------
hud_area:   move.w  #0,v_hudkeep(a5)
            move.w  #0,v_ytop(a5)
            move.w  #256,v_ybot(a5)
            btst    #7,H_FLAGS+1(a4)
            beq.s   .r
            tst.l   H_SCROLL(a4)            ; scrolling: always the strip at the top
            bne.s   .strip
            tst.l   H_TILES(a4)
            bne.s   .r
            moveq   #1,d2                   ; d2 = rows of the standard HUD
            move.w  v_hudrow0(a5),d1
            move.l  v_ui(a5),d0
            beq.s   .std
            move.l  d0,a0
            btst    #2,UI_FLAGS+1(a0)
            bne.s   .two
            tst.w   d1
            bne.s   .low
.strip      move.w  v_hudlines(a5),v_ytop(a5)
            bra.s   .on
.two        moveq   #2,d2                   ; (a boss's bar in the row next to it)
.std        cmp.w   #4,d1
            bhs.s   .nt
            add.w   d2,d1
            lsl.w   #3,d1
            move.w  d1,v_ytop(a5)
            bra.s   .on
.nt         cmp.w   #28,d1
            blo.s   .r
            subq.w  #1,d2
            sub.w   d2,d1
.low        lsl.w   #3,d1
            move.w  d1,v_ybot(a5)
.on         move.w  #1,v_hudkeep(a5)
.r          rts

; a0 = an actor's record -> d1, d2 = the least and most its y can be: 0..A_YMAX, or, for the
; roles that keep out of the HUD (players, bouncers, up-down patrols, chasers, hoppers; fallers
; at the bottom only - they come in from above), v_ytop..; d0 = 0 when it does not
hud_lims:   moveq   #0,d1
            move.w  A_YMAX(a0),d2
            tst.w   v_hudkeep(a5)
            beq.s   .no
            btst    #CARRY_COL,A_CARRY+1(a0) ; a column stands behind it
            bne.s   .no
            move.w  A_ROLE(a0),d0
            cmp.w   #8,d0
            bhi.s   .no
            beq.s   .bot
            cmp.w   #2,d0
            beq.s   .no
            cmp.w   #5,d0
            beq.s   .no
            move.w  v_ytop(a5),d1
.bot        add.w   v_ybot(a5),d2
            sub.w   #256,d2
            moveq   #1,d0
            rts
.no         moveq   #0,d0
            rts

; actor a2 (d5 its offset) after its move: back out of the HUD, and a bouncer or patrol turns
; round. (A diagonal patrol turns in move_actors.) Changes d0-d2
hud_keep:   move.l  a0,-(sp)
            move.l  a2,a0
            bsr.s   hud_lims
            move.l  (sp)+,a0
            tst.w   d0
            beq.s   .r
            btst    #CARRY_DIAG,A_CARRY+1(a2)
            bne.s   .r
            move.w  A_ROLE(a2),d0
            cmp.w   v_ay(a5,d5.w),d1
            ble.s   .bot
            cmp.w   #8,d0
            beq.s   .r
            move.w  d1,v_ay(a5,d5.w)
            cmp.w   #6,d0
            bhs.s   .up
            move.w  #0,v_dy(a5,d5.w)
            rts
.up         tst.w   v_vy(a5,d5.w)           ; a jump stops there
            bpl.s   .r
            move.w  #0,v_vy(a5,d5.w)
            rts
.bot        cmp.w   v_ay(a5,d5.w),d2
            bge.s   .r
            move.w  d2,v_ay(a5,d5.w)
            cmp.w   #6,d0
            bhs.s   .gnd
            move.w  #1,v_dy(a5,d5.w)
.r          rts
.gnd        move.w  #0,v_vy(a5,d5.w)        ; and it stands on one at the bottom
            move.w  #1,v_gnd(a5,d5.w)
            rts

; d7 = actor index -> sets its bit in v_jumped (d5 = actor offset)
jumped:     move.w  #0,v_gnd(a5,d5.w)
            move.l  v_jumped(a5),d0
            bset    d7,d0
            move.l  d0,v_jumped(a5)
            rts

; ground top under the middle of actor d5 -> d2 (256 when there is no ground)
ground_y:   move.l  v_game(a5),d2           ; level hills win over painted ground
            beq.s   .paint
            move.l  d2,a0
            tst.w   G_TERRAIN(a0)
            beq.s   .paint
            move.w  d0,-(sp)
            bsr     level_heights
            move.w  (sp)+,d0
            bra.s   .col
.paint      move.l  H_GROUND(a4),d2
            beq.s   .none
            lea     0(a4,d2.l),a0
.col
            move.w  #320,d1                 ; x + half the width
            sub.w   A_XMAX(a2),d1
            lsr.w   #1,d1
            move.w  v_ax(a5,d5.w),d2
            add.w   d1,d2
            cmp.w   #319,d2
            bls.s   .ok
            move.w  #319,d2
.ok         add.w   d2,d2
            move.w  0(a0,d2.w),d2
            rts
.none       move.w  #256,d2
            rts

; gravity and ground contact for actor d5 (record a2), then platforms it lands on
physics:    bsr     phys_core
            bra     plat_stand

; Gravity without the platforms: v_vy (1/16 pixels a frame) grows by GRAVITY
; (HOP_GRAVITY for a hopper) up to MAX_FALL; v_ysub keeps the fraction, so the
; actor moves v_vy / 16 whole pixels. Then it stands on the ground under its
; middle (ground_y: hills or painted ground) or the screen bottom (A_YMAX),
; setting v_gnd 1, and stops at the top. A tile world uses tile_phys instead.
; In: d5 = actor offset, a2 = its record. Changes d0-d4, a0. Called by physics.
phys_core:  tst.w   v_tmode(a5)
            bne     tile_phys
            move.w  v_vy(a5,d5.w),d0
            cmp.w   #7,A_ROLE(a2)           ; hoppers float down more slowly
            beq.s   .light
            addq.w  #GRAVITY,d0
            bra.s   .g
.light      addq.w  #HOP_GRAVITY,d0
.g
            cmp.w   #MAX_FALL,d0
            ble.s   .v
            move.w  #MAX_FALL,d0
.v          move.w  d0,v_vy(a5,d5.w)
            add.w   v_ysub(a5,d5.w),d0      ; speed + the fraction left from last frame
            move.w  d0,d1
            asr.w   #4,d1                   ; d1 = whole pixels to move
            and.w   #15,d0                  ; the new fraction (sixteenths)
            move.w  d0,v_ysub(a5,d5.w)
            add.w   d1,v_ay(a5,d5.w)
            move.w  v_gnd(a5,d5.w),d4       ; was standing last frame?
            move.w  #0,v_gnd(a5,d5.w)
            bsr     ground_y
            move.w  v_ay(a5,d5.w),d3        ; feet = y + bottom of the drawn pixels
            add.w   A_BY1(a2),d3
            addq.w  #1,d3
            tst.w   d4                      ; walking downhill: stay stuck to the slope
            beq.s   .chk
            addq.w  #6,d3
.chk        cmp.w   d2,d3
            blt.s   .air
            tst.w   v_vy(a5,d5.w)
            bmi.s   .air
            sub.w   A_BY1(a2),d2            ; stand on the ground (follows the hills)
            subq.w  #1,d2
            move.w  d2,v_ay(a5,d5.w)
            move.w  #0,v_vy(a5,d5.w)
            move.w  #0,v_ysub(a5,d5.w)
            move.w  #1,v_gnd(a5,d5.w)
.air        move.w  v_ay(a5,d5.w),d0
            cmp.w   A_YMAX(a2),d0
            ble.s   .top
            move.w  A_YMAX(a2),v_ay(a5,d5.w)
            move.w  #0,v_vy(a5,d5.w)
            move.w  #1,v_gnd(a5,d5.w)
            rts
.top        tst.w   d0
            bge.s   .ok
            move.w  #0,v_ay(a5,d5.w)
            move.w  #0,v_vy(a5,d5.w)
.ok         rts

; ============================================================================
;  write every actor's sprite control words

; ============================================================================
place_sprites:
            move.w  H_NACT(a4),d6
            beq     .done
            move.l  H_ACTORS(a4),d0
            lea     0(a4,d0.l),a2
            moveq   #0,d7
.loop       move.w  d7,d5
            lsl.w   #ACTV_SHIFT,d5
            tst.w   v_vis(a5,d5.w)          ; a hidden BOB (a shot or a wave waiting): no frame to pick
            bne.s   .shown
            tst.w   A_BOB(a2)
            beq.s   .shown
            move.w  v_ax(a5,d5.w),v_px(a5,d5.w)
            move.w  v_ay(a5,d5.w),v_py(a5,d5.w)
            bra     .next
.shown      tst.w   v_swing(a5)             ; the player swinging: it keeps facing the way it struck
            beq.s   .fc
            cmp.w   H_PLAYER(a4),d7
            beq.s   .faced
.fc         move.w  v_ax(a5,d5.w),d0        ; which way it faces
            cmp.w   v_px(a5,d5.w),d0
            beq.s   .faced
            blt.s   .fleft
            move.w  #0,v_face(a5,d5.w)
            bra.s   .faced
.fleft      move.w  #1,v_face(a5,d5.w)
.faced      tst.w   v_vis(a5,d5.w)          ; a hidden sprite (a shot waiting to be fired, a
            bne.s   .pick                   ; capsule not dropped yet) keeps the frame it had:
            tst.w   v_aplay(a5,d5.w)        ; no animation to step (a Hit / Die that is playing
            bpl.s   .pick                   ; still runs to its end)
            move.l  v_fofs(a5,d5.w),d0
            beq.s   .pick                   ; (no frame picked yet)
            move.w  v_anim(a5),d1           ; its animation waits where it is
            sub.w   v_astart(a5,d5.w),d1
            move.w  d1,v_ael(a5,d5.w)
            bra     .frame
.pick       move.l  A_SPR(a2),d0            ; pick the animation frame
            cmp.w   #7,A_ROLE(a2)           ; hoppers show their crouch frame while squatting
            bne.s   .anim
            tst.l   A_SPR2(a2)
            beq.s   .anim
            tst.w   v_squat(a5,d5.w)
            beq.s   .anim
            move.l  A_SPR2(a2),d0
            bra     .frame
.anim       tst.w   v_aplay(a5,d5.w)        ; Hit / Die playing (DO 26)
            bmi.s   .anim2
            move.l  A_ANIM(a2),d1
            beq.s   .apnone
            btst    #2,A_AMODE+1(a2)
            beq.s   .apnone
            moveq   #4,d2                   ; they come after the 4 / 12 / 21 others
            btst    #1,A_AMODE+1(a2)
            beq.s   .apb
            moveq   #21,d2
            bra.s   .apc
.apb        btst    #0,A_AMODE+1(a2)
            beq.s   .apc
            moveq   #12,d2
.apc        add.w   v_aplay(a5,d5.w),d2
            bra     .got
.apnone     bsr     anim_ended              ; none drawn: it ends at once
.anim2      move.l  A_ANIM(a2),d1
            beq     .frame                  ; one frame
            btst    #1,A_AMODE+1(a2)        ; Fire animations: the player holding fire
            beq     .nofire
            cmp.w   H_PLAYER(a4),d7
            bne     .nofire
            tst.w   v_swing(a5)             ; a weapon swing: Fire on its own, the way it faces
            beq.s   .nsw
            moveq   #12,d2
            bra     .got
.nsw        move.w  v_joy(a5),d3
            btst    #4,d3
            beq     .nofire
            bsr     tool_kind               ; d4 = the tool in use (-1 = no tools)
            move.w  d0,d4
            cmp.w   #3,d0                   ; a weapon shows only its swing
            beq     .nofire
            moveq   #1,d0                   ; joystick -> 3 x (up 0, level 1, down 2) + (left 0, centre 1, right 2)
            btst    #0,d3
            beq.s   .fd1
            moveq   #0,d0
.fd1        btst    #1,d3
            beq.s   .fd2
            moveq   #2,d0
.fd2        mulu    #3,d0
            addq.w  #1,d0
            btst    #2,d3
            beq.s   .fd3
            subq.w  #1,d0
            move.w  #1,v_face(a5,d5.w)
.fd3        btst    #3,d3
            beq.s   .fd4
            addq.w  #1,d0
            move.w  #0,v_face(a5,d5.w)
.fd4        moveq   #12,d2                  ; Fire, no direction
            cmp.w   #4,d0
            bne.s   .fdir
            tst.w   d4                      ; tools: fire on its own works the way it faces (Fire + E / W);
            bmi     .got                    ; Fire on its own is the weapon's swing
            moveq   #5,d0
            tst.w   v_face(a5,d5.w)
            beq.s   .fdir
            moveq   #3,d0
.fdir       lea     dir_tab(pc),a0
            moveq   #0,d2
            move.b  0(a0,d0.w),d2
            move.w  d2,v_dir(a5,d5.w)
            add.w   #13,d2
            bra     .got
.nofire     moveq   #0,d2                   ; d2 = animation: 0 Idle
            move.w  A_ROLE(a2),d3
            cmp.w   #6,d3                   ; platform player, hopper, faller: Jump / Fall in the air
            blt.s   .walkq
            tst.w   v_gnd(a5,d5.w)
            bne.s   .walkq
            moveq   #2,d2
            tst.w   v_vy(a5,d5.w)
            blt.s   .got
            moveq   #3,d2
            bra.s   .got
.walkq      move.w  v_ax(a5,d5.w),d3        ; d3 / d4 = how far it moved this frame
            sub.w   v_px(a5,d5.w),d3
            move.w  v_ay(a5,d5.w),d4
            sub.w   v_py(a5,d5.w),d4
            move.w  d3,d0
            or.w    d4,d0
            beq.s   .got                    ; standing still: Idle
            moveq   #1,d2                   ; moving: Walk
            btst    #0,A_AMODE+1(a2)        ; or one of 8 directions
            beq.s   .got
            moveq   #1,d0                   ; d0 = 3 x (up 0, level 1, down 2) + (left 0, still 1, right 2)
            tst.w   d4
            beq.s   .dy0
            bmi.s   .dyn
            moveq   #2,d0
            bra.s   .dy0
.dyn        moveq   #0,d0
.dy0        mulu    #3,d0
            tst.w   d3
            beq.s   .dx0
            bmi.s   .dx1
            addq.w  #2,d0
            bra.s   .dx1
.dx0        addq.w  #1,d0
.dx1        lea     dir_tab(pc),a0
            moveq   #0,d2
            move.b  0(a0,d0.w),d2
            move.w  d2,v_dir(a5,d5.w)
            addq.w  #4,d2
.got        cmp.w   v_aset(a5,d5.w),d2      ; a new animation starts from its first frame
            beq.s   .same
            move.w  d2,v_aset(a5,d5.w)
            move.w  v_anim(a5),v_astart(a5,d5.w)
            move.w  #0,v_ael(a5,d5.w)
            move.w  #0,v_arem(a5,d5.w)
            move.w  #0,v_astep(a5,d5.w)
            move.w  #0,v_afr(a5,d5.w)
.same       mulu    #ANIM_SIZE,d2
            add.l   d2,d1
            lea     0(a4,d1.l),a0           ; a0 = this animation
            cmp.w   #3,AN_MODE(a0)          ; stand facing: first frame of the last direction
            bne.s   .tick
            move.w  v_dir(a5,d5.w),d2
            addq.w  #4,d2
            mulu    #ANIM_SIZE,d2
            move.l  A_ANIM(a2),d1
            add.l   d2,d1
            move.l  AN_RIGHT(a4,d1.l),d0
            bra     .frame
.tick       move.w  AN_RATE(a0),d4          ; d4 = 50ths a step
            bne.s   .rt
            moveq   #8,d4
.rt         move.w  AN_N(a0),d1             ; d1 = its cycle in steps: n (loop), 2n - 2
            cmp.w   #2,AN_MODE(a0)          ; (ping-pong)
            bne.s   .pd
            add.w   d1,d1
            subq.w  #2,d1
.pd         move.w  v_anim(a5),d3           ; the steps, counted as they come (no divide)
            sub.w   v_astart(a5,d5.w),d3    ; d3 = 50ths since it started
            sub.w   v_ael(a5,d5.w),d3       ; d3 = 50ths not counted yet
            beq.s   .cnt
            add.w   d3,v_ael(a5,d5.w)
            cmp.w   #255,d3                 ; (a long gap - the tool menu: it goes on from here)
            bhi.s   .cnt
            subq.w  #1,d3
.u1         addq.w  #1,v_arem(a5,d5.w)
            cmp.w   v_arem(a5,d5.w),d4
            bhi.s   .u2
            move.w  #0,v_arem(a5,d5.w)
            cmp.w   #$7fff,v_astep(a5,d5.w)
            bhs.s   .u3
            addq.w  #1,v_astep(a5,d5.w)
.u3         addq.w  #1,v_afr(a5,d5.w)
            cmp.w   v_afr(a5,d5.w),d1
            bhi.s   .u2
            move.w  #0,v_afr(a5,d5.w)
.u2         dbf     d3,.u1
.cnt        move.w  AN_N(a0),d4             ; frames 1..16
            tst.w   v_aplay(a5,d5.w)        ; Hit / Die: one pass, then it ends on its last frame
            bmi.s   .cnt2
            cmp.w   v_astep(a5,d5.w),d1
            bhi.s   .cnt2
            bsr     anim_ended
            move.w  d4,d3
            subq.w  #1,d3
            bra     .mfi
.cnt2       move.w  AN_MODE(a0),d2
            beq.s   .mloop
            cmp.w   #1,d2
            beq.s   .monce
            cmp.w   #1,d4                   ; ping-pong: 0 1 2 .. n-1 n-2 .. 1
            ble.s   .mf0
            move.w  v_afr(a5,d5.w),d3
            cmp.w   d4,d3
            blt.s   .mfi
            neg.w   d3
            add.w   d1,d3
            bra.s   .mfi
.monce      move.w  v_astep(a5,d5.w),d3     ; once: stays on the last frame
            cmp.w   d4,d3
            blo.s   .mfi
            move.w  d4,d3
            subq.w  #1,d3
            bra.s   .mfi
.mloop      move.w  v_afr(a5,d5.w),d3
            bra.s   .mfi
.mf0        moveq   #0,d3
.mfi        and.w   #15,d3
            lsl.w   #2,d3
            add.w   #AN_RIGHT,d3
            tst.w   v_face(a5,d5.w)
            beq.s   .rgt
            add.w   #AN_LEFT-AN_RIGHT,d3
.rgt        move.l  0(a0,d3.w),d0
.frame      move.l  d0,-(sp)                ; remember the way it moved (a shot's aim 0)
            move.w  v_ax(a5,d5.w),d0
            sub.w   v_px(a5,d5.w),d0
            move.w  v_ay(a5,d5.w),d3
            sub.w   v_py(a5,d5.w),d3
            move.w  d0,d4
            or.w    d3,d4
            beq.s   .mdk
            bsr     sign_w
            move.w  d0,v_mdx(a5,d5.w)
            move.w  d3,d0
            bsr     sign_w
            move.w  d0,v_mdy(a5,d5.w)
.mdk        move.l  (sp)+,d0
            move.w  v_ax(a5,d5.w),v_px(a5,d5.w)
            move.w  v_ay(a5,d5.w),v_py(a5,d5.w)
            move.l  d0,v_fofs(a5,d5.w)      ; BOBs: just note the frame, bob_draw draws it
            tst.w   A_BOB(a2)
            beq.s   .hw
            bra     .next
.hw         lea     0(a4,d0.l),a0           ; a0 = sprite block to show
            move.l  a0,d0                   ; point this channel at it
            lea     cop_spr-V-128(a5),a1
            move.w  A_CHAN(a2),d1
            and.w   #7,d1
            lsl.w   #3,d1
            add.w   d1,a1
            swap    d0
            move.w  d0,2(a1)
            swap    d0
            move.w  d0,6(a1)
            btst    #CHAN_ATT,A_CHAN+1(a2)  ; 16 colours: the next channel shows the odd sprite
            beq.s   .natt
            add.l   #ATT_OFF,d0
            swap    d0
            move.w  d0,10(a1)
            swap    d0
            move.w  d0,14(a1)
.natt       tst.w   v_vis(a5,d5.w)
            beq.s   .hid
            tst.w   v_hitf(a5,d5.w)         ; hit by a shot: it blinks
            beq.s   .nhf
            btst    #1,v_anim+1(a5)
            beq.s   .hid
.nhf        tst.w   v_safe(a5,d5.w)         ; flashing while immune
            beq.s   .show
            btst    #2,v_anim+1(a5)
            beq.s   .show
.hid        move.l  #0,(a0)
            btst    #CHAN_ATT,A_CHAN+1(a2)
            beq     .next
            move.l  #0,ATT_OFF(a0)
            bra     .next
.show       move.w  v_ay(a5,d5.w),d0
            move.w  v_ax(a5,d5.w),d1
            tst.w   v_tmode(a5)             ; tile world: where it is on the screen
            beq.s   .clip
            sub.w   v_camy(a5),d0
            sub.w   v_camx(a5),d1
.clip       cmp.w   #-24,d0                 ; (off the screen: flyers waiting to come in)
            ble     .hid
            cmp.w   #256,d0
            bge     .hid
            cmp.w   #-16,d1
            ble     .hid
            cmp.w   v_pw(a5),d1
            bge     .hid
.scr        add.w   #$2c,d0                 ; VSTART
            add.w   v_shy(a5),d0            ; (a shaking screen: DO 51)
            add.w   v_shx(a5),d1
            add.w   #128,d1                 ; HSTART (a narrow map's play area starts v_xoff in)
            add.w   v_xoff(a5),d1
            move.w  d0,d2
            add.w   #SPR_H,d2               ; VSTOP
            tst.w   v_split(a5)             ; a HUD strip over a moving picture: the sprite goes
            beq.s   .nst                    ; under it, as the BOBs and the tiles do
            move.w  v_hudlines(a5),d3
            add.w   #$2c,d3
            sub.w   d0,d3                   ; d3 = its rows behind the strip
            ble.s   .nst
            cmp.w   #SPR_H,d3
            bge     .hid
            bsr     spr_under
            add.w   d3,d0
.nst        move.w  d0,d3
            lsl.w   #8,d3
            move.w  d1,d4
            lsr.w   #1,d4
            and.w   #$ff,d4
            or.w    d4,d3
            move.w  d3,(a0)                 ; SPRxPOS
            move.w  d2,d3
            lsl.w   #8,d3
            btst    #8,d0
            beq.s   .c1
            or.w    #4,d3
.c1         btst    #8,d2
            beq.s   .c2
            or.w    #2,d3
.c2         btst    #0,d1
            beq.s   .c3
            or.w    #1,d3
.c3         move.w  d3,2(a0)                ; SPRxCTL
            btst    #CHAN_ATT,A_CHAN+1(a2)
            beq.s   .next
            move.w  (a0),ATT_OFF(a0)        ; the odd sprite in the same place, its ATTACH bit set
            or.w    #$80,d3
            move.w  d3,ATT_OFF+2(a0)
.next       lea     ACT_SIZE(a2),a2
            addq.w  #1,d7
            cmp.w   d6,d7
            blt     .loop
.done       rts

; The sprite of actor a2, image a0, without its first d3 rows: copied to its channel's buffer
; (spr_cut), where the copper (a1 = its entry in cop_spr) then finds it. The copper split cannot
; cut a sprite. Returns a0 = the copy, its control words still to be written; keeps the rest
spr_under:  movem.l d0-d2/a1-a3,-(sp)
            move.w  A_CHAN(a2),d2
            move.w  d2,d0
            and.w   #7,d0
            mulu    #ATT_OFF,d0
            lea     spr_cut-V-128(a5),a3
            add.w   d0,a3
            move.l  a3,-(sp)
            moveq   #0,d1                   ; d1 = 1: the odd sprite of a pair still to do
            btst    #CHAN_ATT,d2
            beq.s   .im
            moveq   #1,d1
.im         move.l  a3,d0                   ; the channel shows the copy
            move.w  d0,6(a1)
            swap    d0
            move.w  d0,2(a1)
            move.w  d3,d0
            lsl.w   #2,d0
            lea     4(a0,d0.w),a2
            lea     4(a3),a3
            moveq   #SPR_H,d0               ; the rows left and the 0 long after them
            sub.w   d3,d0
.c          move.l  (a2)+,(a3)+
            dbf     d0,.c
            lea     ATT_OFF(a0),a0
            addq.l  #8,a1
            move.l  (sp),a3
            lea     ATT_OFF(a3),a3
            dbf     d1,.im
            move.l  (sp)+,a0
            movem.l (sp)+,d0-d2/a1-a3
            rts

; ============================================================================
;  scrolling backdrop (version 9, shoot 'em ups)
; ============================================================================
; level start: the picture (backdrop + this level's hills, without the HUD
; panel) twice into each buffer, the HUD strip at the top of the normal
; display, and the copper split under it
scroll_on:  tst.l   v_sblk(a5)
            beq     .r
            movem.l d0-d7/a0-a3,-(sp)
            move.l  v_sblk(a5),a3
            move.w  SC_DIR(a3),v_scr(a5)
            move.w  #0,v_spos(a5)
            move.w  #0,v_dpos(a5)
            move.w  #0,v_sacc(a5)
            move.w  #1,v_split(a5)
            move.w  #0,v_hudrow(a5)
            move.l  v_splsz(a5),v_plsz(a5)
            move.w  v_sbpr(a5),v_bpr(a5)
            tst.l   v_map(a5)               ; a map: its play area in the middle of the screen
            beq.s   .pv
            move.w  v_mcols(a5),d0
            lsl.w   #4,d0
            move.w  d0,v_pw(a5)
            neg.w   d0
            add.w   #320,d0
            lsr.w   #1,d0
            move.w  d0,v_xoff(a5)           ; (20 - cols) x 8 pixels
            move.w  #0,v_ddfs(a5)
            lsr.w   #1,d0                   ; DDF: 8 per word of 16 pixels
            beq.s   .pv
            move.w  d0,d1
            add.w   #$0038,d1
            move.w  d1,v_ddfs(a5)
            neg.w   d0
            add.w   #$00d0,d0
            move.w  d0,v_ddfe(a5)
.pv         bsr     work_fresh
            tst.l   v_map(a5)               ; a map: its first screen, from its bottom
            beq.s   .pic
            bsr     map_start
            bra     .pdone
.pic        move.l  v_sbuf(a5),a1
            move.w  SC_NBUF(a3),d6
            subq.w  #1,d6
.buf        move.l  v_work(a5),a0
            move.l  a1,a2                   ; a2 = this plane
            move.w  H_DEPTH(a4),d5
            subq.w  #1,d5
.pl         btst    #0,v_scr+1(a5)
            beq.s   .acr
            lea     SCR_MARG*40(a2),a3      ; up / down: lines 64.. and 320..
            move.w  #PLANE_SIZE/4-1,d7
.v1         move.l  (a0),(a3)
            move.l  (a0)+,256*40(a3)
            addq.l  #4,a3
            dbf     d7,.v1
            bra.s   .pn
.acr        lea     SCR_MARG*96+8(a2),a3    ; across: lines 64..319, bytes 8.. and 48..
            move.w  #255,d7
.h1         moveq   #9,d4
.h2         move.l  (a0),(a3)
            move.l  (a0)+,40(a3)
            addq.l  #4,a3
            dbf     d4,.h2
            lea     96-40(a3),a3
            dbf     d7,.h1
.pn         add.l   v_plsz(a5),a2
            dbf     d5,.pl
            add.l   v_sstride(a5),a1
            dbf     d6,.buf
.pdone      bsr     ui_panel_blit           ; the HUD panel -> the normal display only
            move.l  v_work(a5),a0
            move.l  v_disp(a5),a1
            bsr     copy_planes
            btst    #0,v_scr+1(a5)
            bne.s   .vert
            move.w  #96-42,v_smod(a5)
            btst    #0,H_FLAGS+1(a4)        ; AGA: the HUD strip stays as the normal display and the
            bne.s   .vfull                  ; copper changes the fetch under it (build_grad .asplit)
            move.w  #$0030,$92(a6)          ; across: one word early for the fine scroll
            move.w  #$00d0,$94(a6)          ; (as a tile world)
            lea     cop_mods-V-128(a5),a0
            move.w  #-2,2(a0)
            move.w  #-2,6(a0)
            move.w  #0,10(a0)
            move.l  v_disp(a5),d0
            subq.l  #2,d0
            bsr     set_bpl
            bra.s   .bobs
.vert       move.w  #0,v_smod(a5)
            tst.w   v_ddfs(a5)              ; a narrow map: the HUD fetches the whole width,
            beq.s   .vfull                  ; the play area (from the split) only its middle
            btst    #0,H_FLAGS+1(a4)
            bne.s   .vfull
            move.w  #$0038,$92(a6)
            move.w  #$00d0,$94(a6)
            lea     cop_ddf-V-128(a5),a0    ; the copper puts the HUD's back each frame
            move.l  #$00920038,(a0)
            move.l  #$009400d0,4(a0)
.vfull      move.l  v_disp(a5),d0
            bsr     set_bpl
.bobs       move.w  #0,v_bob(a5)
            move.l  v_sblk(a5),a3
            cmp.w   #3,SC_NBUF(a3)
            bne.s   .txt
            move.l  v_sbuf(a5),d0           ; BOBs: buffers 0 and 1 are shown in turn,
            move.l  d0,v_bufa(a5)           ; 2 is the background they are wiped from
            add.l   v_sstride(a5),d0
            move.l  d0,v_bufb(a5)
            move.l  d0,v_draw(a5)
            add.l   v_sstride(a5),d0
            move.l  d0,v_back(a5)
            move.w  #1,v_bob(a5)
            move.w  #1,v_bobbuf(a5)
            move.w  #0,v_drawn(a5)
            move.l  #0,v_bobn(a5)
.txt        move.l  #0,v_dd2(a5)            ; text: the HUD strip only
            move.l  #0,v_ddk(a5)
            move.l  v_sbuf(a5),v_shbuf(a5)
            move.w  v_spos(a5),v_shpos(a5)
            move.w  v_spos(a5),v_dpos(a5)
            move.w  v_gradfix(a5),d1
            bsr     build_grad
            move.l  v_sbuf(a5),d0           ; show the first buffer
            move.w  v_spos(a5),d1
            bsr     scroll_show
            movem.l (sp)+,d0-d7/a0-a3
.r          rts

; stepping stones for the start of the engine, which these are more than 32 KB away from
init_music_l:
            bra     init_music
disk2_init_l:
            bra     disk2_init
level_disk2_l:
            bra     level_disk2
draw_hud_l: bra     draw_hud
ui_panel_blit_l:
            bra     ui_panel_blit
level_music_l:
            bra     level_music
wait_vbl_l: bra     wait_vbl
big_text_l: bra     big_text
centre_text_l:
            bra     centre_text
level_pal_l:
            bra     level_pal
restore_backdrop_l:
            bra     restore_backdrop
tool_rec_l: bra     tool_rec

; back to the normal display (title, level cards, messages)
scroll_off: tst.w   v_scr(a5)
            beq     .r
            move.w  #0,v_scr(a5)
            move.w  #0,v_split(a5)
            move.w  #0,v_sdx(a5)
            move.w  #0,v_sdy(a5)
            move.w  #320,v_pw(a5)
            move.w  #0,v_xoff(a5)
            move.w  #0,v_ddfs(a5)
            move.w  v_hudrow0(a5),v_hudrow(a5)
            btst    #0,H_FLAGS+1(a4)
            beq.s   .ocsd
            bsr     wait_vbl                ; AGA: after this frame's split, or it would change the fetch
            move.w  #$0003,$1fc(a6)         ; again (a title / end screen's list does not set it)
            move.w  #$0038,$92(a6)
            move.w  #$00b8,$94(a6)
            bra.s   .ocs
.ocsd       lea     cop_ddf-V-128(a5),a0    ; (copper no-ops again)
            move.l  #$01fe0000,(a0)
            move.l  #$01fe0000,4(a0)
            move.w  #$0038,$92(a6)
            move.w  #$00d0,$94(a6)
.ocs        lea     cop_mods-V-128(a5),a0
            move.w  #0,2(a0)
            move.w  #0,6(a0)
            move.w  #0,10(a0)
            move.l  v_disp(a5),d0
            bsr     set_bpl
            bsr     bob_plain
            move.w  v_gradfix(a5),d1
            bsr     build_grad
.r          rts

; the scenery moves on: v_spos, and v_sdx / v_sdy for the actors that move with it
scroll_tick:
            move.w  #0,v_sdx(a5)
            move.w  #0,v_sdy(a5)
            move.w  v_scr(a5),d1
            beq.s   .r
            move.l  v_sblk(a5),a0
            move.w  v_sacc(a5),d0
            add.w   SC_SPEED(a0),d0
            move.w  d0,d2
            and.w   #3,d2
            move.w  d2,v_sacc(a5)
            lsr.w   #2,d0                   ; d0 = pixels this frame
            beq.s   .r
            tst.l   v_map(a5)
            bne     map_tick
            move.w  v_spos(a5),d2
            cmp.w   #1,d1
            bne.s   .rt
            sub.w   d0,d2                   ; flying up: the picture moves down
            move.w  d0,v_sdy(a5)
            bra.s   .wv
.rt         cmp.w   #2,d1
            bne.s   .dn
            add.w   d0,d2                   ; flying right: it moves left
            neg.w   d0
            move.w  d0,v_sdx(a5)
            bra.s   .wh
.dn         cmp.w   #3,d1
            bne.s   .lf
            add.w   d0,d2                   ; flying down: it moves up
            neg.w   d0
            move.w  d0,v_sdy(a5)
            bra.s   .wv
.lf         sub.w   d0,d2                   ; flying left: it moves right
            move.w  d0,v_sdx(a5)
.wh         tst.w   d2                      ; across: 0..319
            bpl.s   .h1
            add.w   #320,d2
.h1         cmp.w   #320,d2
            blt.s   .set
            sub.w   #320,d2
            bra.s   .set
.wv         and.w   #255,d2                 ; down: 0..255
.set        move.w  d2,v_spos(a5)
.r          rts

; ============================================================================
;  scrolling map (version 10): drawn line by line as the view climbs it
; ============================================================================
; the view moves d0 lines up the map, drawing each line as it comes in; at the top it stops
map_tick:   move.w  v_camy(a5),d2
            sub.w   d0,d2
            bgt.s   .m1
            moveq   #0,d2                   ; the top: the end of the map
            move.w  #1,v_mend(a5)
.m1         move.w  v_camy(a5),d1
            sub.w   d2,d1                   ; d1 = lines it really moves
            beq.s   .r
            move.w  d1,v_sdy(a5)
            move.w  d2,v_camy(a5)
            move.w  d2,d0
            subq.w  #1,d1
.l          bsr     map_line
            addq.w  #1,d0
            dbf     d1,.l
            and.w   #255,d2
            move.w  d2,v_spos(a5)
.r          rts

; level start: the view at the bottom of the map, its first screen drawn, no waves out yet
map_start:  movem.l d0-d1/a0,-(sp)
            move.l  v_map(a5),a0
            move.w  MP_H(a0),d0
            lsl.w   #4,d0
            sub.w   #256,d0
            bpl.s   .h
            moveq   #0,d0
.h          move.w  d0,v_camy(a5)
            and.w   #255,d0
            move.w  d0,v_spos(a5)
            move.w  #0,v_spn(a5)
            move.w  #0,v_mend(a5)
            lea     v_spq(a5),a0
            moveq   #SPQ_MAX*2-1,d1
.q          move.l  #0,(a0)+
            dbf     d1,.q
            move.w  v_camy(a5),d0
            move.w  #255,d1
.l          bsr     map_line
            addq.w  #1,d0
            dbf     d1,.l
            movem.l (sp)+,d0-d1/a0
            rts

; map line d0 (pixels from the top of the map) -> ring line d0 & 255, both copies of the
; picture, every scroll buffer: drawn once (buffer 0, first copy), then copied
map_line:   movem.l d0-d7/a0-a3,-(sp)
            move.w  d0,d1
            lsr.w   #4,d1
            mulu    v_mcols(a5),d1
            tst.w   v_mword(a5)
            beq.s   .bc
            add.l   d1,d1                   ; (word cells)
.bc         move.l  v_mmap(a5),a0
            add.l   d1,a0                   ; a0 = its row of the map
            move.w  d0,d2
            and.w   #15,d2
            add.w   d2,d2                   ; d2 = the line in a tile picture (bytes)
            and.l   #255,d0
            add.w   #SCR_MARG,d0
            mulu    v_bpr(a5),d0            ; d0 = the line in a buffer (bytes)
            move.l  v_sbuf(a5),a2
            add.l   d0,a2                   ; a2 = buffer 0, this line
            move.l  v_plsz(a5),d3           ; d3 = a plane
            move.w  H_DEPTH(a4),d6
            subq.w  #1,d6                   ; d6 = planes - 1
            move.w  v_tbm(a5),d7
            move.l  v_mimg(a5),a1
            add.w   d2,a1                   ; a1 = line d2 of tile 0, plane 0
            move.l  a2,d4
            move.w  v_mcols(a5),d5
            subq.w  #1,d5
.col        moveq   #0,d1
            tst.w   v_mword(a5)
            beq.s   .cb
            move.w  (a0)+,d1
            bra.s   .cw
.cb         move.b  (a0)+,d1
.cw         mulu    d7,d1
            lea     0(a1,d1.l),a3           ; this tile's line, plane 0
            move.l  a2,-(sp)
            move.w  d6,d2
.pl         move.w  (a3),(a2)
            lea     32(a3),a3
            add.l   d3,a2
            dbf     d2,.pl
            move.l  (sp)+,a2
            addq.l  #2,a2
            dbf     d5,.col
            move.l  d4,a2                   ; the line drawn, each plane -> the second copy,
            move.w  v_bpr(a5),d5            ; and both copies in the other buffers
            lsr.w   #2,d5
            subq.w  #1,d5                   ; d5 = longs a line - 1 (an even number of tiles)
            move.w  v_bpr(a5),d7
            mulu    #256,d7                 ; d7 = the second copy, 256 lines on
            move.l  v_sblk(a5),a3
            move.w  SC_NBUF(a3),d4
            subq.w  #1,d4                   ; d4 = buffers - 1
            move.w  d6,d2
.cpl        move.l  a2,a0                   ; a0 = the line in this plane of buffer 0
            move.w  d4,d1
            move.l  a2,a1
            bra.s   .c2
.cbuf       add.l   v_sstride(a5),a1        ; the next buffer: its first copy too
            move.l  a0,a3
            move.l  a1,a2
            move.w  d5,d0
.cw1        move.l  (a3)+,(a2)+
            dbf     d0,.cw1
.c2         move.l  a0,a3                   ; and its second copy
            lea     0(a1,d7.l),a2
            move.w  d5,d0
.cw2        move.l  (a3)+,(a2)+
            dbf     d0,.cw2
            dbf     d1,.cbuf
            move.l  a0,a2
            add.l   d3,a2                   ; the next plane
            dbf     d2,.cpl
            movem.l (sp)+,d0-d7/a0-a3
            rts

; the map's spawners: each goes off when the view reaches it and sends out its wave,
; one every SP_GAP frames
spawn_tick: tst.l   v_map(a5)
            beq     .r
            tst.w   v_scr(a5)
            beq     .r
            movem.l d0-d7/a0-a3,-(sp)
            move.l  v_map(a5),a3
.trig       move.w  v_spn(a5),d0
            cmp.w   MP_NSP(a3),d0
            bhs.s   .run
            lsl.w   #4,d0                   ; x SP_SIZE
            move.l  MP_SP(a3),d1
            add.l   a4,d1
            move.l  d1,a0
            add.w   d0,a0                   ; a0 = the next spawner
            move.w  v_camy(a5),d1
            cmp.w   SP_TRIG(a0),d1
            bgt.s   .run                    ; not reached yet
            addq.w  #1,v_spn(a5)
            lea     v_spq(a5),a1            ; a free place for its wave
            moveq   #SPQ_MAX-1,d2
.q          tst.l   (a1)
            beq.s   .put
            addq.l  #8,a1
            dbf     d2,.q
            bra.s   .trig                   ; (all busy: this wave is lost)
.put        move.l  a0,(a1)
            move.w  SP_N(a0),4(a1)
            move.w  #0,6(a1)
            bra.s   .trig
.run        lea     v_spq(a5),a1
            moveq   #SPQ_MAX-1,d2
.w          tst.l   (a1)
            beq.s   .wn
            tst.w   6(a1)
            beq.s   .go
            subq.w  #1,6(a1)
            bra.s   .wn
.go         move.l  (a1),a0
            move.w  SP_N(a0),d3
            sub.w   4(a1),d3                ; d3 = which one of the wave
            bsr     spawn_one
            move.w  SP_GAP(a0),6(a1)
            subq.w  #1,4(a1)
            bgt.s   .wn
            move.l  #0,(a1)
.wn         addq.l  #8,a1
            dbf     d2,.w
            movem.l (sp)+,d0-d7/a0-a3
.r          rts

; one of a wave: spawner a0, d3 = which one (0 = the first)
spawn_one:  movem.l d0-d7/a0-a2,-(sp)
            move.w  SP_ACT(a0),d4
            cmp.w   H_NACT(a4),d4
            bhs     .out
            move.l  a0,a1                   ; a1 = the spawner
            bsr     free_copy
            beq     .out
            move.w  d4,d5
            lsl.w   #ACTV_SHIFT,d5
            bsr     actor_rec
            move.l  a0,a2                   ; a2 = the actor
            moveq   #0,d0
            move.b  SP_PAT(a1),d0
            cmp.b   #$ff,d0
            bne.s   .p
            move.w  A_PAT(a2),d0
.p          move.w  d0,v_pat(a5,d5.w)
            moveq   #0,d0
            move.b  SP_EDGE(a1),d0
            move.w  d0,v_edge(a5,d5.w)
            move.w  SP_DX(a1),d2            ; along its edge: which one x the spacing
            muls    d3,d2
            move.w  SP_X(a1),d0
            move.w  SP_Y(a1),d1
            btst    #0,SP_EDGE(a1)
            bne.s   .side
            add.w   d2,d0
            bra.s   .pos
.side       add.w   d2,d1
.pos        cmp.w   #4,v_pat(a5,d5.w)       ; on the ground: where its spot on the map is now
            bne.s   .put
            add.w   SP_TRIG(a1),d1
            sub.w   v_camy(a5),d1
.put        bsr     come_out
            move.w  d3,d0                   ; every other one zigzags off the other way
            and.w   #1,d0
            move.w  d0,v_dx(a5,d5.w)
            move.w  d3,d0                   ; each one weaves a quarter wave on from the one
            lsl.w   #4,d0                   ; before, so a wave does not fly one track
            and.w   #63,d0
            move.w  d0,v_tmr(a5,d5.w)
.out        movem.l (sp)+,d0-d7/a0-a2
            rts

; d4 = an actor -> d4 = a copy of it that is not out (Z clear), Z set: all out. Uses d0
free_copy:  movem.l d1-d2/a0,-(sp)
            bsr     actor_rec
            move.w  A_TYPE(a0),d2           ; d2 = its type (the first copy)
            move.w  d2,d4
.l          cmp.w   H_NACT(a4),d4
            bhs.s   .no
            bsr     actor_rec
            cmp.w   A_TYPE(a0),d2
            bne.s   .no
            move.w  d4,d1
            lsl.w   #ACTV_SHIFT,d1
            tst.w   v_vis(a5,d1.w)
            beq.s   .yes
            addq.w  #1,d4
            bra.s   .l
.no         moveq   #0,d0
            bra.s   .o
.yes        moveq   #1,d0
.o          movem.l (sp)+,d1-d2/a0
            tst.w   d0
            rts

; actor d5 / a2 comes out at d0 / d1: shown, unhurt, its animation from the start. A
; flyer starts its pattern there (v_pat / v_edge) and is gone when it leaves
come_out:   move.w  #1,v_vis(a5,d5.w)
            move.w  #0,v_life(a5,d5.w)
            move.w  #0,v_safe(a5,d5.w)
            move.w  #0,v_thr(a5,d5.w)
            move.w  #0,v_hitf(a5,d5.w)
            move.w  #-1,v_aset(a5,d5.w)
            move.w  #-1,v_aplay(a5,d5.w)
            and.w   #$00ff,v_edge(a5,d5.w)
            move.w  d0,-(sp)
            move.w  A_HP(a2),d0
            bne.s   .hp
            moveq   #1,d0
.hp         move.w  d0,v_hp(a5,d5.w)
            move.w  A_FRATE(a2),d0
            lsr.w   #1,d0
            move.w  d0,v_ftmr(a5,d5.w)
            move.w  (sp)+,d0
            cmp.w   #ROLE_FLY,A_ROLE(a2)
            beq     fly_put
            move.w  d0,v_ax(a5,d5.w)
            move.w  d1,v_ay(a5,d5.w)
            move.w  d0,v_px(a5,d5.w)
            move.w  d1,v_py(a5,d5.w)
            move.w  d0,v_ox(a5,d5.w)
            move.w  d1,v_oy(a5,d5.w)
            rts

; d0 = scroll buffer, d1 = the view's place in the picture -> the bitplane
; pointers and fine scroll at the copper split
scroll_show:
            movem.l d0-d4/a0,-(sp)
            move.l  d0,v_shbuf(a5)          ; (build_grad shows it again after a rebuild)
            move.w  d1,v_shpos(a5)
            moveq   #0,d3
            btst    #0,v_scr+1(a5)
            beq.s   .ac
            move.w  d1,d3                   ; up / down: line SCR_MARG + place + the HUD's lines
            add.w   #SCR_MARG,d3
            add.w   v_hudlines(a5),d3
            sub.w   v_shy(a5),d3            ; (a shaking screen: DO 51)
            mulu    v_bpr(a5),d3
            move.w  v_shax(a5),d2           ; no fine scroll but a shake's
            move.w  d2,v_shx(a5)
            bra.s   .ptr
.ac         move.w  d1,d4                   ; across: the screen starts at pixel X0 = SCR_MARG + place
            add.w   #SCR_MARG,d4
            move.w  v_shax(a5),d2           ; a shake: right, or left at the very start of the
            cmp.w   d2,d1                   ; picture (nothing is drawn before it)
            bge.s   .shr
            neg.w   d2
.shr        move.w  d2,v_shx(a5)
            sub.w   d2,d4
            move.w  d4,d2
            and.w   #15,d2
            neg.w   d2
            add.w   #16,d2
            and.w   #15,d2                  ; delay (16 - (X0 & 15)) & 15
            subq.w  #1,d4
            lsr.w   #4,d4
            add.w   d4,d4                   ; first word fetched, one early for the fine scroll
            move.w  v_hudlines(a5),d3
            add.w   #SCR_MARG,d3
            sub.w   v_shy(a5),d3
            mulu    #96,d3
            and.l   #$ffff,d4
            add.l   d4,d3
.ptr        add.l   d0,d3
            move.l  v_csplit(a5),a0
            move.w  H_DEPTH(a4),d4
            subq.w  #1,d4
.p          swap    d3
            move.w  d3,2(a0)
            swap    d3
            move.w  d3,6(a0)
            addq.l  #8,a0
            add.l   v_plsz(a5),d3
            dbf     d4,.p
            move.w  d2,d1                   ; BPLCON1: both playfields
            lsl.w   #4,d1
            or.w    d2,d1
            move.l  v_ccon(a5),a0
            move.w  d1,(a0)
            movem.l (sp)+,d0-d4/a0
            rts

; ============================================================================
;  flyers (role 10): shoot 'em up waves
; ============================================================================
; a flyer (d5, a2) to its start: where it was placed, one screen beyond the edge
; it comes in from, so a group placed on the stage flies in keeping its shape
fly_start:  movem.l d0-d2,-(sp)
            move.w  A_X(a2),d0
            move.w  A_Y(a2),d1
            moveq   #3,d2
            and.b   v_edge+1(a5,d5.w),d2
            bne.s   .r
            sub.w   #256,d1                 ; from the top
            bra.s   .go
.r          cmp.w   #1,d2
            bne.s   .b
            add.w   v_pw(a5),d0             ; from the right
            bra.s   .go
.b          cmp.w   #2,d2
            bne.s   .l
            add.w   #256,d1                 ; from the bottom
            bra.s   .go
.l          sub.w   v_pw(a5),d0             ; from the left
.go         bsr.s   fly_put
            movem.l (sp)+,d0-d2
            rts

; a flyer (d5, a2) to d0 / d1, its pattern starting again there
fly_put:    move.w  d0,v_ax(a5,d5.w)
            move.w  d1,v_ay(a5,d5.w)
            move.w  d0,v_px(a5,d5.w)
            move.w  d1,v_py(a5,d5.w)
            move.w  d0,v_ox(a5,d5.w)
            move.w  d1,v_oy(a5,d5.w)
; the line across a flyer (d5, a2) weaves round becomes where it is now. Its wave
; starts at a phase set by how far along it is (along / speed, the frames it is behind
; a flyer at 0), so a group placed in a row weaves as a snake, each one following the
; one in front along the same track, not all bobbing up and down together
fly_rebase: movem.l d0-d2,-(sp)
            moveq   #1,d2
            and.b   v_edge+1(a5,d5.w),d2        ; from the top or bottom: across is x
            bne.s   .y
            move.w  v_ax(a5,d5.w),v_base(a5,d5.w)
            move.w  v_ay(a5,d5.w),d0        ; d0 = along
            bra.s   .t
.y          move.w  v_ay(a5,d5.w),v_base(a5,d5.w)
            move.w  v_ax(a5,d5.w),d0
.t          moveq   #3,d2
            and.b   v_edge+1(a5,d5.w),d2
            beq.s   .ph                     ; from the top / left it flies to higher along:
            cmp.w   #3,d2                   ; the one behind has less; from the right /
            beq.s   .ph                     ; bottom the one behind has more
            neg.w   d0
.ph         move.w  v_spd(a5,d5.w),d1
            bgt.s   .dv
            moveq   #1,d1
.dv         ext.l   d0
            divs    d1,d0
            and.w   #63,d0
            move.w  d0,v_tmr(a5,d5.w)
            movem.l (sp)+,d0-d2
            rts

; a flyer (d5, a2) comes in again at a random place across, a little beyond its edge
fly_again:  movem.l d0-d4,-(sp)
            moveq   #3,d3
            and.b   v_edge+1(a5,d5.w),d3        ; d3 = its edge
            bsr     fly_lim                 ; d1 / d2 = the room across
            sub.w   d1,d2
            addq.w  #1,d2
            bgt.s   .rm
            moveq   #1,d2
.rm         bsr     rand
            and.l   #$ffff,d0
            divu    d2,d0
            swap    d0
            add.w   d0,d1                   ; d1 = across
            cmp.w   #4,v_pat(a5,d5.w)            ; one that moves with the scenery keeps its lane
            bne.s   .lane
            move.w  v_base(a5,d5.w),d1
.lane
            bsr     rand
            and.w   #63,d0
            move.w  d0,d4                   ; d4 = how far beyond the edge
            tst.w   d3
            bne.s   .r
            move.w  d1,d0                   ; from the top: above it
            move.w  A_YMAX(a2),d1
            sub.w   #256,d1
            sub.w   d4,d1
            bra.s   .go
.r          cmp.w   #1,d3
            bne.s   .b
            move.w  v_pw(a5),d0             ; from the right
            add.w   d4,d0
            bra.s   .go
.b          cmp.w   #2,d3
            bne.s   .l
            move.w  d1,d0                   ; from the bottom
            move.w  #256,d1
            add.w   d4,d1
            bra.s   .go
.l          move.w  A_XMAX(a2),d0           ; from the left
            sub.w   v_pw(a5),d0
            sub.w   d4,d0
.go         bsr     fly_put
            movem.l (sp)+,d0-d4
            rts

; d3 = a flyer's edge (a2) -> d1 / d2 = the least / most its place across can be:
; x 0..A_XMAX, or y under the HUD strip (scrolling) .. A_YMAX
fly_lim:    btst    #0,d3
            bne.s   .y
            moveq   #0,d1
            move.w  A_XMAX(a2),d2
            rts
.y          moveq   #0,d1
            tst.w   v_split(a5)
            beq.s   .y1
            move.w  v_hudlines(a5),d1
.y1         move.w  A_YMAX(a2),d2
            rts

; a flyer coming in to its place (pattern 5) -> d0 = how far it still has to go (0 = there)
fly_rest:   moveq   #3,d0
            and.b   v_edge+1(a5,d5.w),d0
            beq.s   .t
            cmp.w   #1,d0
            beq.s   .r
            cmp.w   #2,d0
            beq.s   .b
            move.w  A_X(a2),d0              ; from the left
            sub.w   v_ax(a5,d5.w),d0
            bra.s   .c
.r          move.w  v_ax(a5,d5.w),d0        ; from the right
            sub.w   A_X(a2),d0
            bra.s   .c
.b          move.w  v_ay(a5,d5.w),d0        ; from the bottom
            sub.w   A_Y(a2),d0
            bra.s   .c
.t          move.w  A_Y(a2),d0              ; from the top
            sub.w   v_ay(a5,d5.w),d0
.c          tst.w   d0
            bpl.s   .x
            moveq   #0,d0
.x          rts

; a shown flyer (d5, d7, a2): along, away from its edge, at its speed; across by
; its pattern. Off the far edge it comes in again (A_ENTER bit 0) or hides.
fly_move:   movem.l d0-d4/a0,-(sp)
            moveq   #3,d3
            and.b   v_edge+1(a5,d5.w),d3        ; d3 = its edge
            move.w  v_pat(a5,d5.w),d4       ; d4 = its pattern
            cmp.w   #4,d4                   ; 4: it moves with the scenery
            bne.s   .own
            move.w  v_sdx(a5),d0
            add.w   d0,v_ax(a5,d5.w)
            move.w  v_sdy(a5),d0
            add.w   d0,v_ay(a5,d5.w)
            bra     .exit
.own        move.w  v_spd(a5,d5.w),d0       ; d0 = how far along this frame
            cmp.w   #5,d4                   ; 5: in to its place, then across (a boss)
            bne.s   .along
            bsr     fly_rest
            tst.w   d0
            beq     .zig                    ; there: it patrols across
            cmp.w   v_spd(a5,d5.w),d0
            ble.s   .along
            move.w  v_spd(a5,d5.w),d0
.along      cmp.w   #1,d3
            beq.s   .gr
            cmp.w   #2,d3
            beq.s   .gb
            cmp.w   #3,d3
            beq.s   .gl
            add.w   d0,v_ay(a5,d5.w)        ; from the top: down
            bra.s   .pat
.gr         sub.w   d0,v_ax(a5,d5.w)        ; from the right: left
            bra.s   .pat
.gb         sub.w   d0,v_ay(a5,d5.w)        ; from the bottom: up
            bra.s   .pat
.gl         add.w   d0,v_ax(a5,d5.w)        ; from the left: right
.pat        cmp.w   #1,d4
            beq.s   .wave
            cmp.w   #2,d4
            beq.s   .zig
            cmp.w   #3,d4
            beq     .home
            bra     .exit                   ; 0 straight (5 still coming in)

.wave       addq.w  #1,v_tmr(a5,d5.w)       ; 1: weaves either side of the line it came in on
            move.w  v_tmr(a5,d5.w),d0
            and.w   #63,d0
            lea     sine64(pc),a0
            move.b  0(a0,d0.w),d0
            ext.w   d0
            add.w   v_base(a5,d5.w),d0
            bra     .set

.zig        bsr     .across                 ; 2 (and a boss in its place): across and back, edge to edge
            move.w  v_spd(a5,d5.w),d2
            tst.w   v_dx(a5,d5.w)
            bne.s   .zl
            add.w   d2,d0
            bsr     fly_lim
            cmp.w   d2,d0
            ble     .set
            move.w  d2,d0
            move.w  #1,v_dx(a5,d5.w)
            bra     .set
.zl         sub.w   d2,d0
            bsr     fly_lim
            cmp.w   d1,d0
            bge     .set
            move.w  d1,d0
            move.w  #0,v_dx(a5,d5.w)
            bra     .set

.home       move.w  d4,-(sp)                ; 3: drifts across towards the player
            move.w  H_PLAYER(a4),d4
            bmi.s   .hn
            cmp.w   H_NACT(a4),d4
            bhs.s   .hn
            bsr     actor_rec               ; a0 = the player's record
            lsl.w   #ACTV_SHIFT,d4
            btst    #0,d3
            bne.s   .hy
            move.w  A_BX0(a0),d1            ; player's middle - its middle, across
            add.w   A_BX1(a0),d1
            sub.w   A_BX0(a2),d1
            sub.w   A_BX1(a2),d1
            asr.w   #1,d1
            add.w   v_ax(a5,d4.w),d1
            sub.w   v_ax(a5,d5.w),d1
            bra.s   .hs
.hy         move.w  A_BY0(a0),d1
            add.w   A_BY1(a0),d1
            sub.w   A_BY0(a2),d1
            sub.w   A_BY1(a2),d1
            asr.w   #1,d1
            add.w   v_ay(a5,d4.w),d1
            sub.w   v_ay(a5,d5.w),d1
.hs         move.w  (sp)+,d4
            bsr     .across
            tst.w   d1
            beq     .exit
            bmi.s   .hm
            addq.w  #1,d0
            bra.s   .set
.hm         subq.w  #1,d0
            bra.s   .set
.hn         move.w  (sp)+,d4
            bra.s   .exit

.set        move.w  d0,-(sp)                ; d0 -> its place across, kept on the screen
            bsr     fly_lim
            move.w  (sp)+,d0
            cmp.w   d1,d0
            bge.s   .s1
            move.w  d1,d0
.s1         cmp.w   d2,d0
            ble.s   .s2
            move.w  d2,d0
.s2         btst    #0,d3
            bne.s   .sy
            move.w  d0,v_ax(a5,d5.w)
            bra.s   .exit
.sy         move.w  d0,v_ay(a5,d5.w)

.exit       cmp.w   #5,d4                   ; a boss never leaves
            beq.s   .out
            tst.w   d3                      ; gone off the far edge?
            bne.s   .xr
            cmp.w   #256,v_ay(a5,d5.w)
            blt.s   .out
            bra.s   .gone
.xr         cmp.w   #1,d3
            bne.s   .xb
            move.w  A_XMAX(a2),d0
            sub.w   v_pw(a5),d0
            cmp.w   v_ax(a5,d5.w),d0
            blt.s   .out
            bra.s   .gone
.xb         cmp.w   #2,d3
            bne.s   .xl
            move.w  A_YMAX(a2),d0
            sub.w   #256,d0
            cmp.w   v_ay(a5,d5.w),d0
            blt.s   .out
            bra.s   .gone
.xl         move.w  v_ax(a5,d5.w),d0
            cmp.w   v_pw(a5),d0
            blt.s   .out
.gone       btst    #0,v_edge(a5,d5.w)      ; it comes back, or it is gone
            beq.s   .hide
            bsr     fly_again
            bra.s   .out
.hide       move.w  #0,v_vis(a5,d5.w)
.out        movem.l (sp)+,d0-d4/a0
            rts

; d0 = its place across now
.across     btst    #0,d3
            bne.s   .ay
            move.w  v_ax(a5,d5.w),d0
            rts
.ay         move.w  v_ay(a5,d5.w),d0
            rts

; 64 steps of a sine wave, amplitude 40 pixels (signed bytes, -40..40): a wave
; flyer (pattern 1) adds sine64[v_tmr & 63] to the line it came in on (v_base).
sine64:     dc.b    0,4,8,12,15,19,22,25,28,31,33,35,37,38,39,40,40,40,39,38,37,35,33,31,28,25,22,19,15,12,8,4
            dc.b    0,-4,-8,-12,-15,-19,-22,-25,-28,-31,-33,-35,-37,-38,-39,-40,-40,-40,-39,-38,-37,-35,-33,-31,-28,-25,-22,-19,-15,-12,-8,-4
            even

; ============================================================================
;  options (role 11) and power-ups
; ============================================================================
; the player's trail all at its place (level start, sent home)
trail_reset:
            movem.l d0-d2/a0,-(sp)
            move.w  H_PLAYER(a4),d0
            bmi.s   .r
            cmp.w   H_NACT(a4),d0
            bhs.s   .r
            lsl.w   #ACTV_SHIFT,d0
            move.w  v_ax(a5,d0.w),d1
            swap    d1
            move.w  v_ay(a5,d0.w),d1
            lea     v_trail(a5),a0
            moveq   #63,d2
.f          move.l  d1,(a0)+
            dbf     d2,.f
.r          movem.l (sp)+,d0-d2/a0
            rts

; d4 = an actor that was moved by a rule: the player's trail starts again where it is
trail_check:
            cmp.w   H_PLAYER(a4),d4
            beq.s   trail_reset
            rts

; options follow the player's trail: the trail takes the player's place whenever it
; moves, and option k sits k x OPT_GAP steps back along it
opt_follow: movem.l d0-d7/a0-a2,-(sp)
            move.w  H_PLAYER(a4),d4
            bmi     .out
            cmp.w   H_NACT(a4),d4
            bhs     .out
            bsr     actor_rec
            move.l  a0,a1                   ; a1 = the player's record
            move.w  d4,d5
            lsl.w   #ACTV_SHIFT,d5
            move.w  v_ax(a5,d5.w),d0
            move.w  v_ay(a5,d5.w),d1
            cmp.w   v_ox(a5,d5.w),d0        ; moved this frame: a new step on the trail
            bne.s   .step
            cmp.w   v_oy(a5,d5.w),d1
            beq.s   .place
.step       move.w  v_trn(a5),d2
            addq.w  #1,d2
            and.w   #63,d2
            move.w  d2,v_trn(a5)
            lsl.w   #2,d2
            lea     v_trail(a5),a0
            move.w  d0,0(a0,d2.w)
            move.w  d1,2(a0,d2.w)
.place      move.w  H_NACT(a4),d6
            move.l  H_ACTORS(a4),d0
            lea     0(a4,d0.l),a2
            moveq   #0,d7
.o          cmp.w   #ROLE_OPT,A_ROLE(a2)
            bne.s   .n
            move.w  d7,d5
            lsl.w   #ACTV_SHIFT,d5
            tst.w   v_vis(a5,d5.w)
            beq.s   .n
            move.w  A_RANK(a2),d2           ; its step on the trail
            mulu    #OPT_GAP,d2
            neg.w   d2
            add.w   v_trn(a5),d2
            and.w   #63,d2
            lsl.w   #2,d2
            lea     v_trail(a5),a0
            move.w  A_BX0(a1),d0            ; centred where the player's middle was
            add.w   A_BX1(a1),d0
            sub.w   A_BX0(a2),d0
            sub.w   A_BX1(a2),d0
            asr.w   #1,d0
            add.w   0(a0,d2.w),d0
            move.w  A_BY0(a1),d1
            add.w   A_BY1(a1),d1
            sub.w   A_BY0(a2),d1
            sub.w   A_BY1(a2),d1
            asr.w   #1,d1
            add.w   2(a0,d2.w),d1
            move.w  d0,v_ax(a5,d5.w)
            move.w  d1,v_ay(a5,d5.w)
.n          lea     ACT_SIZE(a2),a2
            addq.w  #1,d7
            cmp.w   d6,d7
            blt.s   .o
.out        movem.l (sp)+,d0-d7/a0-a2
            rts

; shows the next hidden option -> d0 = 1 (Z clear) when there was one
opt_add:    movem.l d1/d4-d7/a0,-(sp)
            moveq   #0,d7
.f          cmp.w   H_NACT(a4),d7
            bge.s   .none
            move.w  d7,d4
            bsr     actor_rec
            cmp.w   #ROLE_OPT,A_ROLE(a0)
            bne.s   .n
            tst.w   A_OFF(a0)
            bne.s   .n
            move.w  d7,d5
            lsl.w   #ACTV_SHIFT,d5
            tst.w   v_vis(a5,d5.w)
            bne.s   .n
            move.w  #1,v_vis(a5,d5.w)
            moveq   #1,d0
            bra.s   .out
.n          addq.w  #1,d7
            bra.s   .f
.none       moveq   #0,d0
.out        movem.l (sp)+,d1/d4-d7/a0
            tst.w   d0
            rts

; DO 23: a power-up for the player - R_VAL 0 more firepower, 1 more speed,
; 2 one more option (a multiple), 3 loses them all (it was hit)
act_power:  movem.l d0-d7/a0-a2,-(sp)
            move.w  H_PLAYER(a4),d4
            bmi     .out
            cmp.w   H_NACT(a4),d4
            bhs     .out
            move.w  d4,d5
            lsl.w   #ACTV_SHIFT,d5
            move.w  R_VAL(a3),d0
            bne.s   .nfire
            cmp.w   #POWER_MAX,v_power(a5)
            bhs     .out
            addq.w  #1,v_power(a5)
            bra     .out
.nfire      cmp.w   #1,d0
            bne.s   .nspd
            cmp.w   #8,v_spd(a5,d5.w)
            bhs     .out
            addq.w  #1,v_spd(a5,d5.w)
            addq.w  #1,v_pspd(a5)
            bra     .out
.nspd       cmp.w   #2,d0
            bne.s   .nopt
            bsr     opt_add
            beq     .out
            addq.w  #1,v_nopt(a5)
            bra     .out
.nopt       cmp.w   #4,d0                   ; 4: homing missiles (one, then two at a time)
            bne.s   .nmis
            cmp.w   #MISS_MAX,v_miss(a5)
            bhs     .out
            addq.w  #1,v_miss(a5)
            bra     .out
.nmis       cmp.w   #3,d0
            bne     .out
            move.w  #0,v_miss(a5)
            move.w  #0,v_power(a5)          ; lose them all
            move.w  #0,v_pspd(a5)
            move.w  #0,v_nopt(a5)
            move.w  v_spd0(a5,d5.w),v_spd(a5,d5.w)
            moveq   #0,d7
.oh         cmp.w   H_NACT(a4),d7
            bge.s   .out
            move.w  d7,d4
            bsr     actor_rec
            cmp.w   #ROLE_OPT,A_ROLE(a0)
            bne.s   .on
            move.w  d7,d1
            lsl.w   #ACTV_SHIFT,d1
            move.w  #0,v_vis(a5,d1.w)
.on         addq.w  #1,d7
            bra.s   .oh
.out        movem.l (sp)+,d0-d7/a0-a2
            rts

; ============================================================================
;  effects (role 12): explosions and sparks
; ============================================================================
; DO 24: set off effect d4 on actor R_VAL. If it is already going, the next effect
; after it goes instead (a few in a row: several at once); with all of them going
; the one named starts again. It plays its Idle animation once round, then hides.
act_effect: movem.l d0-d7/a0-a2,-(sp)
            cmp.w   H_NACT(a4),d4
            bhs     .out
            bsr     ctx_val
            move.w  d0,d6
            cmp.w   H_NACT(a4),d6
            bhs     .out
            move.w  d4,d3                   ; d3 = the one named
.find       move.w  d4,d5
            lsl.w   #ACTV_SHIFT,d5
            tst.w   v_vis(a5,d5.w)
            beq.s   .got
            addq.w  #1,d4
            cmp.w   H_NACT(a4),d4
            bhs.s   .named
            bsr     actor_rec
            cmp.w   A_TYPE(a0),d3           ; its copies
            beq.s   .find
.named      move.w  d3,d4
            move.w  d4,d5
            lsl.w   #ACTV_SHIFT,d5
.got        bsr     actor_rec
            move.l  a0,a2                   ; a2 = the effect's record
            move.w  d6,d4
            bsr     actor_rec               ; a0 = where it goes off
            lsl.w   #ACTV_SHIFT,d6
            move.w  A_BX0(a0),d0            ; centred on it, kept on the screen
            add.w   A_BX1(a0),d0
            sub.w   A_BX0(a2),d0
            sub.w   A_BX1(a2),d0
            asr.w   #1,d0
            add.w   v_ax(a5,d6.w),d0
            bpl.s   .x0
            moveq   #0,d0
.x0         cmp.w   A_XMAX(a2),d0
            ble.s   .x1
            move.w  A_XMAX(a2),d0
.x1         move.w  A_BY0(a0),d1
            add.w   A_BY1(a0),d1
            sub.w   A_BY0(a2),d1
            sub.w   A_BY1(a2),d1
            asr.w   #1,d1
            add.w   v_ay(a5,d6.w),d1
            bpl.s   .y0
            moveq   #0,d1
.y0         cmp.w   A_YMAX(a2),d1
            ble.s   .y1
            move.w  A_YMAX(a2),d1
.y1         move.w  d0,v_ax(a5,d5.w)
            move.w  d1,v_ay(a5,d5.w)
            move.w  d0,v_px(a5,d5.w)
            move.w  d1,v_py(a5,d5.w)
            move.w  #1,v_vis(a5,d5.w)
            move.w  #-1,v_aset(a5,d5.w)     ; its animation from the first frame
            move.w  #MOMENT,d0              ; shown for its Idle animation once round
            move.l  A_ANIM(a2),d1
            beq.s   .t
            lea     0(a4,d1.l),a0
            move.w  AN_N(a0),d0
            mulu    AN_RATE(a0),d0
            addq.w  #1,d0
.t          move.w  d0,v_life(a5,d5.w)
.out        movem.l (sp)+,d0-d7/a0-a2
            rts

; for each shot actor: the actors a WHEN 11 rule names it hitting (a = b: anything,
; every bit). Shots only stop at those, so they fly through options, pickups and
; explosions. No rule for a shot: 0, it stops at anything (as it always did).
hit_masks:  movem.l d0-d2/d6/a0-a1,-(sp)
            lea     v_hitmask(a5),a1
            moveq   #MAX_ACT-1,d0
.c          move.l  #0,(a1)+
            dbf     d0,.c
            move.w  H_NRULE(a4),d6
            beq.s   .r
            subq.w  #1,d6
            move.l  H_RULES(a4),d0
            lea     0(a4,d0.l),a0
            lea     v_hitmask(a5),a1
.l          cmp.w   #11,R_WHEN(a0)
            bne.s   .n
            move.w  R_A(a0),d1
            cmp.w   #MAX_ACT,d1
            bhs.s   .n
            lsl.w   #2,d1
            move.w  R_B(a0),d2
            cmp.w   R_A(a0),d2
            bne.s   .one
            move.l  #-1,0(a1,d1.w)
            bra.s   .n
.one        cmp.w   #MAX_ACT,d2
            bhs.s   .n
            move.w  d2,d0                   ; every copy of it
            bsr     type_mask
            or.l    d0,0(a1,d1.w)
.n          move.w  R_NAND(a0),d0
            lsl.w   #3,d0
            lea     RULE_SIZE(a0,d0.w),a0
            dbf     d6,.l
.r          movem.l (sp)+,d0-d2/d6/a0-a1
            rts

; ============================================================================
;  tile world (version 6)
; ============================================================================
; level start: a fresh copy of the map, nothing carried, then on screen
tiles_start:
            tst.l   v_tiles(a5)
            beq     .r
            move.l  v_tiles(a5),a0
            move.l  T_MAP(a0),d0
            btst    #2,T_FLAGS+1(a0)        ; a map per level: T_MAP is a table of them
            beq.s   .one
            lea     0(a4,d0.l),a1
            move.l  d5,-(sp)
            bsr     lmap_entry
            move.l  d5,d1
            move.l  (sp)+,d5
            tst.l   d1
            beq.s   .l1                     ; 0: level 1's map
            bpl.s   .mem
            cmp.l   v_d2map(a5),d1          ; on disk 2: from the map buffer (map_fetch)
            bne.s   .l1                     ; (it would not read: level 1's)
            move.l  H_DISK2(a4),d0
            lea     0(a4,d0.l),a0
            move.l  D2_MAP(a0),d0
            bra.s   .one
.mem        move.l  d1,d0
            bra.s   .one
.l1         move.l  (a1),d0
.one        lea     0(a4,d0.l),a0           ; designed map -> map as played
            move.l  v_wmap(a5),a1
            move.w  v_tw(a5),d0
            mulu    v_th(a5),d0
            move.w  v_tcell(a5),d1
            lsl.l   d1,d0                   ; bytes
            addq.l  #3,d0
            lsr.l   #2,d0                   ; longs (both are long aligned)
            subq.l  #1,d0
.cp         move.l  (a0)+,(a1)+
            subq.l  #1,d0
            bpl.s   .cp
            lea     v_inv(a5),a0
            move.w  #511,d0
.ci         move.w  #0,(a0)+
            dbf     d0,.ci
            move.w  #0,v_sel(a5)
            move.w  #0,v_tool(a5)
            move.w  #0,v_menu(a5)
            move.w  #0,v_fwait(a5)
            move.w  #0,v_swing(a5)
            move.w  #0,v_swcool(a5)
            move.w  #0,v_digt(a5)
            move.l  #-1,v_digc(a5)
            bsr     tanim_reset
            bsr     tiles_on
.r          rts

; level start: every animated tile shows its first picture, none waits to be redrawn
tanim_reset:
            move.l  v_tanim(a5),d0
            beq.s   .r
            movem.l d0-d2/a0-a2,-(sp)
            move.l  d0,a0
            move.l  v_tpic(a5),a1
            move.l  v_tiles(a5),a2
            move.w  T_NT(a2),d0
            add.w   d0,d0
            move.w  TA_N(a0),d2
            lea     TA_PICS(a0,d0.w),a0     ; a0 = the first record
            lea     T_PROPS+TP_FLAGS(a2),a2 ; a2 = tile flags, 8 bytes a tile
            subq.w  #1,d2
.l          move.w  TR_RATE(a0),TR_CNT(a0)
            move.w  #0,TR_STEP(a0)
            move.w  #1,TR_DIR(a0)
            move.w  TR_TILE(a0),d0
            add.w   d0,d0
            move.w  TR_FR(a0),0(a1,d0.w)
            add.w   d0,d0
            add.w   d0,d0
            bclr    #5,0(a2,d0.w)
            lea     TR_SIZE(a0),a0
            dbf     d2,.l
            move.w  #-1,v_tarow(a5)
            movem.l (sp)+,d0-d2/a0-a2
.r          rts

; each frame: animated tiles that are due show their next picture, and the
; cells of tiles whose picture changed are redrawn in view - a few rows a
; frame (TANIM_DRAW), so a screen full of water does not drop a frame
tile_anim:  tst.w   v_tmode(a5)
            beq     .r
            move.l  v_tanim(a5),d0
            beq     .r
            movem.l d0-d7/a0-a3,-(sp)
            move.l  d0,a0
            move.l  v_tpic(a5),a1
            move.l  v_tiles(a5),a2
            move.w  T_NT(a2),d0
            add.w   d0,d0
            move.w  TA_N(a0),d7
            lea     TA_PICS(a0,d0.w),a3     ; a3 = the first record
            lea     T_PROPS+TP_FLAGS(a2),a2 ; a2 = tile flags, 8 bytes a tile
            subq.w  #1,d7
            moveq   #0,d6                   ; d6 = 1 when a picture changed
.an         subq.w  #1,TR_CNT(a3)
            bgt.s   .anx
            move.w  TR_RATE(a3),TR_CNT(a3)
            move.w  TR_STEP(a3),d0
            moveq   #0,d1
            move.b  TR_NFR(a3),d1
            tst.b   TR_MODE(a3)
            bne.s   .png
            addq.w  #1,d0                   ; loop
            cmp.w   d1,d0
            blt.s   .set
            moveq   #0,d0
            bra.s   .set
.png        add.w   TR_DIR(a3),d0           ; ping-pong: turns round at either end
            bmi.s   .turn
            cmp.w   d1,d0
            blt.s   .set
.turn       neg.w   TR_DIR(a3)
            add.w   TR_DIR(a3),d0
            add.w   TR_DIR(a3),d0
.set        move.w  d0,TR_STEP(a3)
            add.w   d0,d0
            move.w  TR_FR(a3,d0.w),d0       ; its picture now
            move.w  TR_TILE(a3),d1
            add.w   d1,d1
            move.w  d0,0(a1,d1.w)
            add.w   d1,d1
            add.w   d1,d1
            bset    #5,0(a2,d1.w)           ; redraw its cells
            moveq   #1,d6
.anx        lea     TR_SIZE(a3),a3
            dbf     d7,.an
            tst.w   d6
            beq.s   .scan
            move.w  #0,v_tarow(a5)          ; redraw from the top of the view
.scan       move.w  v_tarow(a5),d4          ; d4 = row of the view
            bmi     .out
            moveq   #TANIM_DRAW,d5          ; d5 = redraws left this frame
            move.w  v_tsz(a5),d6
            lsr.w   #3,d6                   ; d6 = what one costs
.row        cmp.w   v_tnrow(a5),d4
            bge     .done
            move.w  v_ty0(a5),d1
            add.w   d4,d1                   ; d1 = map row
            moveq   #0,d2
            move.w  d1,d2
            mulu    v_tw(a5),d2
            moveq   #0,d0
            move.w  v_tx0(a5),d0            ; d0 = map column
            add.l   d0,d2
            move.l  v_wmap(a5),a0
            add.l   d2,a0
            move.w  v_tncol(a5),d7
            subq.w  #1,d7
            tst.w   v_tcell(a5)
            bne.s   .wc
.cb         moveq   #0,d3                   ; byte cells
            move.b  (a0)+,d3
            lsl.w   #3,d3
            btst    #5,0(a2,d3.w)
            beq.s   .cbn
            bsr     draw_cell
            sub.w   d6,d5
.cbn        addq.w  #1,d0
            dbf     d7,.cb
            bra.s   .rnx
.wc         add.l   d2,a0                   ; word cells
.cw         move.w  (a0)+,d3
            lsl.w   #3,d3
            btst    #5,0(a2,d3.w)
            beq.s   .cwn
            bsr     draw_cell
            sub.w   d6,d5
.cwn        addq.w  #1,d0
            dbf     d7,.cw
.rnx        addq.w  #1,d4
            tst.w   d5
            bgt     .row
            move.w  d4,v_tarow(a5)          ; the rest next frame
            bra.s   .out
.done       move.w  #-1,v_tarow(a5)         ; all redrawn: clear the marks
            move.l  v_tanim(a5),a0
            move.w  TA_N(a0),d7
            subq.w  #1,d7
            move.l  v_tiles(a5),a3
            move.w  T_NT(a3),d0
            add.w   d0,d0
            lea     TA_PICS(a0,d0.w),a3
.clr        move.w  TR_TILE(a3),d0
            lsl.w   #3,d0
            bclr    #5,0(a2,d0.w)
            lea     TR_SIZE(a3),a3
            dbf     d7,.clr
.out        movem.l (sp)+,d0-d7/a0-a3
.r          rts

; the tile world on screen: the HUD strip shows the top lines of the normal
; display, then the copper switches to the scrolling picture
tiles_on:   tst.l   v_tiles(a5)
            beq     .r
            move.w  #1,v_tmode(a5)
            movem.l d0-d1/a0,-(sp)          ; any tile taken when touched, or hurting? (touch_tiles)
            move.w  #0,v_ttouch(a5)
            move.l  v_tiles(a5),a0
            move.w  T_NT(a0),d0
            lea     T_PROPS+TP_FLAGS(a0),a0
            bra.s   .ttc
.tt         move.b  (a0),d1
            and.b   #$50,d1                 ; bits 4 and 6
            beq.s   .ttn
            move.w  #1,v_ttouch(a5)
.ttn        addq.l  #8,a0
.ttc        dbf     d0,.tt
            movem.l (sp)+,d0-d1/a0
            move.w  #0,v_hudrow(a5)
            move.w  #-100,v_tx0(a5)         ; draw the whole picture and the HUD first, while the
            bsr     cam_follow              ; level card's backdrop is still shown (switching
            bsr     cam_window              ; first showed the last level's picture being drawn
            bsr     draw_hud                ; over for a few frames, and no HUD)
            bsr     wait_vbl                ; then switch the display in the vertical blank,
            move.w  #$0100,$96(a6)          ; bitplanes off for that frame (DMACON; tile_blank_end)
            move.w  #1,v_split(a5)
            move.w  v_tline(a5),d0          ; modulo under the split: the picture's line less the 42 bytes fetched
            sub.w   #42,d0
            move.w  d0,v_smod(a5)
            btst    #0,H_FLAGS+1(a4)        ; AGA: the HUD strip stays as the normal display and the
            bne.s   .aga                    ; copper changes the fetch under it (build_grad .asplit)
            move.w  #$0030,$92(a6)          ; DDFSTRT one word early: room for the fine scroll
            move.w  #$00d0,$94(a6)          ; DDFSTOP: 21 words a line
            lea     cop_mods-V-128(a5),a0
            move.w  #-2,2(a0)               ; HUD lines: 21 words fetched, 20 shown
            move.w  #-2,6(a0)
            move.w  #0,10(a0)
            move.l  v_disp(a5),d0
            subq.l  #2,d0
            bsr     set_bpl
.aga        move.w  v_gradfix(a5),d1
            bsr     build_grad
            bsr     cop_scroll
            bsr     tile_blank_end
.r          rts

; back to the normal display (title, level cards, messages)
tiles_off:  tst.w   v_tmode(a5)
            beq     .r
            bsr     wait_vbl                ; switch in the vertical blank with the bitplanes off: changing
            move.w  #$0100,$96(a6)          ; them mid-frame showed a frame of memory (red garbage)
            move.w  #0,v_tmode(a5)
            move.w  #0,v_split(a5)
            move.w  v_hudrow0(a5),v_hudrow(a5)
            move.w  #$0038,$92(a6)
            move.w  #$00d0,$94(a6)
            btst    #0,H_FLAGS+1(a4)
            beq.s   .ocs
            move.w  #$0003,$1fc(a6)
            move.w  #$00b8,$94(a6)
.ocs        lea     cop_mods-V-128(a5),a0
            move.w  #0,2(a0)
            move.w  #0,6(a0)
            move.w  #0,10(a0)
            move.l  v_disp(a5),d0
            bsr     set_bpl
            move.w  v_gradfix(a5),d1
            bsr     build_grad
            bsr     tile_blank_end
.r          rts

; after tiles_on / tiles_off changed the display: the next vertical blank, then the
; bitplanes on again (one frame of colour 0 / the sky instead of a torn one)
tile_blank_end:
            move.l  d0,-(sp)
            bsr     wait_vbl
            move.w  #$8100,$96(a6)          ; DMACON: bitplanes on
            move.l  (sp)+,d0
            rts

; camera on the player, kept inside the map
cam_follow: tst.w   v_tmode(a5)
            beq     .r
            tst.w   v_tfixed(a5)
            bne     .r                      ; camera stays at its initial (0, 0)
            movem.l d0-d4,-(sp)
            move.w  v_tsh(a5),d4
            moveq   #0,d0
            moveq   #0,d1
            move.w  H_PLAYER(a4),d2
            bmi.s   .cl
            lsl.w   #ACTV_SHIFT,d2
            move.w  v_ax(a5,d2.w),d0        ; camera = the player's middle (a 16 x 24 sprite)
            sub.w   #160-8,d0               ; at the middle of the screen across
            move.w  v_ay(a5,d2.w),d1
            sub.w   #136-12,d1              ; and line 136 down (128 + the HUD strip)
.cl         tst.w   d0
            bge.s   .x1
            moveq   #0,d0
.x1         move.w  v_tw(a5),d3
            lsl.w   d4,d3
            sub.w   #320,d3
            cmp.w   d3,d0
            ble.s   .x2
            move.w  d3,d0
.x2         tst.w   d1
            bge.s   .y1
            moveq   #0,d1
.y1         move.w  v_th(a5),d3
            lsl.w   d4,d3
            sub.w   #256,d3
            cmp.w   d3,d1
            ble.s   .y2
            move.w  d3,d1
.y2         move.w  d0,v_camx(a5)
            move.w  d1,v_camy(a5)
            movem.l (sp)+,d0-d4
.r          rts

;  keeps the NCOL x NROW tiles round the camera drawn: one new column / row
; per tile moved, or everything after a jump (level start, an actor sent home)
cam_window: tst.w   v_tmode(a5)
            beq     .r
            movem.l d0-d5,-(sp)
            move.w  v_tsh(a5),d5
            move.w  v_camx(a5),d2           ; d2 / d3 = wanted top-left tile
            lsr.w   d5,d2
            move.w  v_tw(a5),d0
            sub.w   v_tncol(a5),d0
            cmp.w   d0,d2
            ble.s   .a
            move.w  d0,d2
.a          move.w  v_camy(a5),d3
            lsr.w   d5,d3
            move.w  v_th(a5),d0
            sub.w   v_tnrow(a5),d0
            cmp.w   d0,d3
            ble.s   .b
            move.w  d0,d3
.b          move.w  d2,d4
            sub.w   v_tx0(a5),d4
            bpl.s   .c
            neg.w   d4
.c          cmp.w   #1,d4
            bgt.s   .all
            move.w  d3,d4
            sub.w   v_ty0(a5),d4
            bpl.s   .d
            neg.w   d4
.d          cmp.w   #1,d4
            bgt.s   .all
            cmp.w   v_tx0(a5),d2            ; one column
            beq.s   .rows
            bgt.s   .right
            subq.w  #1,v_tx0(a5)            ; moved left: the new column is the first
            move.w  v_tx0(a5),d0
            bsr     draw_col
            bra.s   .rows
.right      addq.w  #1,v_tx0(a5)            ; moved right: the new column is the last
            move.w  v_tx0(a5),d0
            add.w   v_tncol(a5),d0
            subq.w  #1,d0
            bsr     draw_col
.rows       cmp.w   v_ty0(a5),d3            ; one row
            beq.s   .out
            bgt.s   .down
            subq.w  #1,v_ty0(a5)
            move.w  v_ty0(a5),d1
            bsr     draw_row
            bra.s   .out
.down       addq.w  #1,v_ty0(a5)
            move.w  v_ty0(a5),d1
            add.w   v_tnrow(a5),d1
            subq.w  #1,d1
            bsr     draw_row
            bra.s   .out
.all        move.w  d2,v_tx0(a5)            ; everything
            move.w  d3,v_ty0(a5)
            move.w  d3,d1
            move.w  v_tnrow(a5),d4
            subq.w  #1,d4
.al         bsr     draw_row
            addq.w  #1,d1
            dbf     d4,.al
.out        movem.l (sp)+,d0-d5
.r          rts

; d0 = map column: its NROW tiles in the picture
draw_col:   movem.l d1/d4,-(sp)
            move.w  v_ty0(a5),d1
            move.w  v_tnrow(a5),d4
            subq.w  #1,d4
.c          bsr     draw_cell
            addq.w  #1,d1
            dbf     d4,.c
            movem.l (sp)+,d1/d4
            rts

; d1 = map row: its NCOL tiles in the picture
draw_row:   movem.l d0/d4,-(sp)
            move.w  v_tx0(a5),d0
            move.w  v_tncol(a5),d4
            subq.w  #1,d4
.c          bsr     draw_cell
            addq.w  #1,d0
            dbf     d4,.c
            movem.l (sp)+,d0/d4
            rts

; d0 = column, d1 = row -> d2 = map cell (long), d3 = its tile
map_get:    moveq   #0,d2
            move.w  d1,d2
            mulu    v_tw(a5),d2
            moveq   #0,d3
            move.w  d0,d3
            add.l   d3,d2
            move.l  a0,-(sp)
            move.l  v_wmap(a5),a0
            moveq   #0,d3
            tst.w   v_tcell(a5)
            bne.s   .w
            move.b  0(a0,d2.l),d3
            move.l  (sp)+,a0
            rts
.w          add.l   d2,a0
            add.l   d2,a0
            move.w  (a0),d3
            move.l  (sp)+,a0
            rts

; map cell d2 (long) = tile d3
map_put:    move.l  a0,-(sp)
            move.l  v_wmap(a5),a0
            tst.w   v_tcell(a5)
            bne.s   .w
            move.b  d3,0(a0,d2.l)
            move.l  (sp)+,a0
            rts
.w          add.l   d2,a0
            add.l   d2,a0
            move.w  d3,(a0)
            move.l  (sp)+,a0
            rts

; d0 = column, d1 = row: draws that map tile into the scrolling picture.
; The picture is a ring of RING bytes per plane, kept twice (so the display
; never has to wrap): map pixel (x, y) is at ((y x LINE + x / 8 + 2) mod RING)
; and RING bytes further on.
draw_cell:  movem.l d0-d7/a0-a3,-(sp)
            bsr     map_get
            move.l  v_tpic(a5),d4           ; animated tiles: the picture it shows now
            beq.s   .pic
            move.l  d4,a0
            add.w   d3,d3
            move.w  0(a0,d3.w),d3
.pic        mulu    v_tbytes(a5),d3
            move.l  v_timg(a5),a0
            add.l   d3,a0                   ; its picture
            move.w  v_tsh(a5),d4
            moveq   #0,d2
            move.w  d1,d2
            lsl.l   d4,d2                   ; row x S (fits a word: the map is < 32768 pixels)
            mulu    v_tline(a5),d2
            moveq   #0,d5
            move.w  d0,d5
            subq.w  #3,d4
            lsl.l   d4,d5                   ; column x S / 8
            add.l   d5,d2
            addq.l  #2,d2
            divu    v_tring(a5),d2
            clr.w   d2
            swap    d2                      ; d2 = offset in the ring
            moveq   #0,d7
            move.w  v_tring(a5),d7          ; d7 = RING (long)
            move.l  v_tbuf(a5),a1
            move.w  H_DEPTH(a4),d6
            subq.w  #1,d6
            move.w  v_tsz(a5),d0
.pl         move.l  d2,d3
            move.w  d0,d4
            subq.w  #1,d4
.ln         move.l  a1,a2
            add.l   d3,a2
            lea     0(a2,d7.l),a3           ; the second copy
            cmp.w   #16,d0
            beq.s   .w16
            bgt.s   .big
            move.b  (a0),(a2)               ; 8 x 8
            move.b  (a0)+,(a3)
            bra.s   .nx
.w16        move.w  (a0),(a2)
            move.w  (a0)+,(a3)
            bra.s   .nx
.big        cmp.w   #32,d0
            bne.s   .w64
            move.l  (a0),(a2)
            move.l  (a0)+,(a3)
            bra.s   .nx
.w64        move.l  (a0),(a2)+
            move.l  (a0)+,(a3)+
            move.l  (a0),(a2)
            move.l  (a0)+,(a3)
.nx         add.w   v_tline(a5),d3
            cmp.l   d7,d3
            blt.s   .in
            sub.l   d7,d3
.in         dbf     d4,.ln
            add.l   v_tbufpl(a5),a1
            dbf     d6,.pl
            movem.l (sp)+,d0-d7/a0-a3
            rts

; d0 = column, d1 = row: redraws that tile if it is in the picture
redraw_cell:
            move.w  d2,-(sp)
            move.w  d0,d2
            sub.w   v_tx0(a5),d2
            cmp.w   v_tncol(a5),d2
            bcc.s   .r
            move.w  d1,d2
            sub.w   v_ty0(a5),d2
            cmp.w   v_tnrow(a5),d2
            bcc.s   .r
            bsr     draw_cell
.r          move.w  (sp)+,d2
            rts

; the copper moves at the HUD split: bitplane pointers and fine scroll for
; the camera (the picture starts HUD_LINES lines down the screen)
cop_scroll: tst.w   v_tmode(a5)
            beq     .sc
            movem.l d0-d4/a0,-(sp)
            bsr     shake_camx              ; d0 = v_camx (a shaking screen: moved)
            move.w  d0,d1
            and.w   #15,d1
            moveq   #16,d2                  ; delay 16 - (x & 15), 0 when x is a tile edge
            sub.w   d1,d2
            and.w   #15,d2
            add.w   #15,d0                  ; first word fetched: (x + 15) / 16 - 1, +1 for the slack
            lsr.w   #4,d0
            add.w   d0,d0
            moveq   #0,d3
            move.w  v_camy(a5),d3
            add.w   v_hudlines(a5),d3
            sub.w   v_shy(a5),d3            ; (a shaking screen: DO 51; never above the camera's line)
            mulu    v_tline(a5),d3
            ext.l   d0
            add.l   d0,d3
            divu    v_tring(a5),d3          ; where the ring starts on screen
            clr.w   d3
            swap    d3
            cmp.l   #8,d3                   ; the first bytes of copy 1 may be unwritten
            bcc.s   .rs                     ; (a 32 / 64 wide tile line spills into copy 2):
            moveq   #0,d4                   ; show copy 2 there
            move.w  v_tring(a5),d4
            add.l   d4,d3
.rs         add.l   v_tbuf(a5),d3
            move.l  v_csplit(a5),a0
            move.w  H_DEPTH(a4),d4
            subq.w  #1,d4
.p          swap    d3
            move.w  d3,2(a0)
            swap    d3
            move.w  d3,6(a0)
            addq.l  #8,a0
            add.l   v_tbufpl(a5),d3
            dbf     d4,.p
            move.w  d2,d1                   ; BPLCON1: both playfields
            lsl.w   #4,d1
            or.w    d2,d1
            move.l  v_ccon(a5),a0
            move.w  d1,(a0)
            movem.l (sp)+,d0-d4/a0
.r          rts
.sc         tst.w   v_scr(a5)               ; a scrolling backdrop without BOBs: show it now
            beq.s   .r                      ; (with BOBs bob_flip shows each buffer as drawn)
            tst.w   v_bob(a5)
            bne.s   .r
            movem.l d0-d1,-(sp)
            move.l  v_sbuf(a5),d0
            move.w  v_spos(a5),d1
            bsr     scroll_show
            movem.l (sp)+,d0-d1
            rts

; d0 = x, d1 = y (map pixels): Z clear when that point is in a solid tile
; (or off the map: the map's edges are walls)
solid_px:   movem.l d0-d3/a0,-(sp)
            tst.w   d0
            bmi.s   .yes
            tst.w   d1
            bmi.s   .yes
            move.w  v_tsh(a5),d2
            asr.w   d2,d0
            cmp.w   v_tplayw(a5),d0
            bge.s   .yes
            asr.w   d2,d1
            cmp.w   v_tplayh(a5),d1
            bge.s   .yes
            bsr     map_get
            lsl.w   #3,d3
            move.l  v_tiles(a5),a0
            btst    #0,T_PROPS+TP_FLAGS(a0,d3.w)
            bne.s   .yes
            moveq   #0,d2
            bra.s   .out
.yes        moveq   #1,d2
.out        tst.w   d2
            movem.l (sp)+,d0-d3/a0
            rts

; d0 = x, d1 = y for actor a2: Z clear when its box (A_BX0..A_BY1) would be
; in a solid tile - checked at its corners and the middle of its sides
box_solid:  movem.l d0-d4,-(sp)
            move.w  d0,d2
            add.w   A_BX0(a2),d2            ; left
            move.w  d0,d3
            add.w   A_BX1(a2),d3            ; right
            move.w  d1,d4
            add.w   A_BY0(a2),d4            ; top
            add.w   A_BY1(a2),d1            ; bottom
            move.w  d2,d0
            exg     d1,d4
            bsr     solid_px                ; top left
            bne.s   .hit
            move.w  d3,d0
            bsr     solid_px                ; top right
            bne.s   .hit
            exg     d1,d4
            bsr     solid_px                ; bottom right
            bne.s   .hit
            move.w  d2,d0
            bsr     solid_px                ; bottom left
            bne.s   .hit
            add.w   d4,d1                   ; middle of the sides
            asr.w   #1,d1
            bsr     solid_px
            bne.s   .hit
            move.w  d3,d0
            bsr     solid_px
            bne.s   .hit
            moveq   #0,d0
            bra.s   .out
.hit        moveq   #1,d0
.out        tst.w   d0
            movem.l (sp)+,d0-d4
            rts

; actor d5 / a2 moved sideways into a wall: back where it was (turning round)
tile_hres:  movem.l d0-d1,-(sp)
            move.w  v_ax(a5,d5.w),d0
            cmp.w   v_ox(a5,d5.w),d0
            beq.s   .r
            move.w  v_ay(a5,d5.w),d1
            bsr     box_solid
            beq.s   .r
            move.w  v_ox(a5,d5.w),d0        ; stuck in a wall already: let it move
            move.w  v_ay(a5,d5.w),d1
            bsr     box_solid
            bne.s   .r
            move.w  v_ox(a5,d5.w),v_ax(a5,d5.w)
            eor.w   #1,v_dx(a5,d5.w)
.r          movem.l (sp)+,d0-d1
            rts

; the same up and down (actors without gravity)
tile_vres:  movem.l d0-d1,-(sp)
            move.w  v_ay(a5,d5.w),d1
            cmp.w   v_oy(a5,d5.w),d1
            beq.s   .r
            move.w  v_ax(a5,d5.w),d0
            bsr     box_solid
            beq.s   .r
            move.w  v_oy(a5,d5.w),d1
            bsr     box_solid
            bne.s   .r
            move.w  v_oy(a5,d5.w),v_ay(a5,d5.w)
            eor.w   #1,v_dy(a5,d5.w)
.r          movem.l (sp)+,d0-d1
            rts

; a diagonal patrol (CARRY_DIAG) moved into a wall: back where it was in x and y,
; turning round (v_dx) - unless it was in a wall already
tile_dres:  movem.l d0-d1,-(sp)
            move.w  v_ax(a5,d5.w),d0
            move.w  v_ay(a5,d5.w),d1
            bsr     box_solid
            beq.s   .r
            move.w  v_ox(a5,d5.w),d0        ; stuck in a wall already: let it move
            move.w  v_oy(a5,d5.w),d1
            bsr     box_solid
            bne.s   .r
            move.w  v_ox(a5,d5.w),v_ax(a5,d5.w)
            move.w  v_oy(a5,d5.w),v_ay(a5,d5.w)
            eor.w   #1,v_dx(a5,d5.w)
.r          movem.l (sp)+,d0-d1
            rts

; gravity in a tile world: falls pixel by pixel until it lands on a solid
; tile, bumps its head on one going up
tile_phys:  bsr     tile_hres
            cmp.w   #6,A_ROLE(a2)           ; a platform player on a ladder climbs: up / down, no gravity
            bne     .grav
            bsr     on_ladder
            beq     .grav
            move.w  #0,v_vy(a5,d5.w)
            move.w  #0,v_ysub(a5,d5.w)
            move.w  #1,v_gnd(a5,d5.w)
            bsr     snap_col                ; line up with the ladder (so it fits the shaft)
            move.w  v_joy(a5),d2
            btst    #0,d2
            beq.s   .cdn
            move.w  v_ax(a5,d5.w),d0
            move.w  v_ay(a5,d5.w),d1
            sub.w   v_spd(a5,d5.w),d1
            bsr     box_solid
            bne.s   .cr
            move.w  d1,v_ay(a5,d5.w)
            rts
.cdn        btst    #1,d2
            beq.s   .cr
            move.w  v_ax(a5,d5.w),d0
            move.w  v_ay(a5,d5.w),d1
            add.w   v_spd(a5,d5.w),d1
            bsr     box_solid
            bne.s   .cr
            move.w  d1,v_ay(a5,d5.w)
.cr         rts
.grav       move.w  v_vy(a5,d5.w),d0
            cmp.w   #7,A_ROLE(a2)           ; hoppers float down more slowly
            beq.s   .light
            addq.w  #GRAVITY,d0
            bra.s   .g
.light      addq.w  #HOP_GRAVITY,d0
.g          cmp.w   #MAX_FALL,d0
            ble.s   .v
            move.w  #MAX_FALL,d0
.v          move.w  d0,v_vy(a5,d5.w)
            add.w   v_ysub(a5,d5.w),d0
            move.w  d0,d3
            asr.w   #4,d3                   ; d3 = pixels this frame
            and.w   #15,d0
            move.w  d0,v_ysub(a5,d5.w)
            tst.w   d3
            beq.s   .still
            bmi.s   .up
            subq.w  #1,d3
.dl         move.w  v_ax(a5,d5.w),d0
            move.w  v_ay(a5,d5.w),d1
            addq.w  #1,d1
            bsr     box_solid
            bne.s   .land
            addq.w  #1,v_ay(a5,d5.w)
            dbf     d3,.dl
            move.w  #0,v_gnd(a5,d5.w)
            rts
.land       bsr     tile_bounce             ; a springy tile under a platform player: up again
            bne.s   .r
            move.w  #0,v_vy(a5,d5.w)
            move.w  #0,v_ysub(a5,d5.w)
            move.w  #1,v_gnd(a5,d5.w)
            rts
.up         neg.w   d3
            subq.w  #1,d3
.ul         move.w  v_ax(a5,d5.w),d0
            move.w  v_ay(a5,d5.w),d1
            subq.w  #1,d1
            bsr     box_solid
            bne.s   .bump
            subq.w  #1,v_ay(a5,d5.w)
            dbf     d3,.ul
            move.w  #0,v_gnd(a5,d5.w)
            rts
.bump       move.w  #0,v_vy(a5,d5.w)
            move.w  #0,v_ysub(a5,d5.w)
            rts
.still      move.w  v_ax(a5,d5.w),d0
            move.w  v_ay(a5,d5.w),d1
            addq.w  #1,d1
            bsr     box_solid
            beq.s   .air
            bsr     tile_bounce             ; (walked onto one: it springs up too)
            bne.s   .r
            move.w  #1,v_gnd(a5,d5.w)
            tst.w   v_vy(a5,d5.w)
            ble.s   .r
            move.w  #0,v_vy(a5,d5.w)
            move.w  #0,v_ysub(a5,d5.w)
.r          rts
.air        move.w  #0,v_gnd(a5,d5.w)
            rts

; the player (d7, d5 / a2) in a tile world where it digs: fire + a direction
; digs the tile that way (it takes TP_HARD frames), fire alone places the
; tile it carries in front of it. Z clear while fire is held (no walking).
tile_dig:   move.l  v_tiles(a5),a0
            btst    #0,T_FLAGS+1(a0)
            beq     .no
            cmp.w   H_PLAYER(a4),d7
            bne     .no
            move.w  v_joy(a5),d2
            btst    #4,d2
            beq     .off
            movem.l d0-d4/a0-a1,-(sp)
            and.w   #15,d2
            tst.w   T_NTOOL(a0)
            beq     .nt
            bsr     tool_rec                ; tools: fire uses the one picked with space
            moveq   #0,d3
            move.b  TL_ACT+1(a1),d3
            beq     .pick
            cmp.w   #3,d3                   ; a weapon: weapon_tick swings it, the player keeps moving
            bne.s   .nw
            movem.l (sp)+,d0-d4/a0-a1
            bra     .off
.nw         move.w  v_joyprev(a5),d4        ; build / put: once per press
            btst    #4,d4
            bne     .held
            cmp.w   #2,d3
            bne.s   .ham
            move.w  TL_TILE(a1),d3          ; a ladder part, a torch: where it stands
            bsr     ptile_core
            bra     .held
.ham        tst.w   d2                      ; hammer: the tile carried, where fire points
            beq     .place
            btst    #3,d2
            bne.s   .hr
            btst    #2,d2
            bne.s   .hl
            bsr     .midx
            move.w  v_ay(a5,d5.w),d1
            btst    #1,d2
            bne.s   .hd
            add.w   A_BY0(a2),d1            ; above the head
            subq.w  #4,d1
            bra     .put
.hd         add.w   A_BY1(a2),d1            ; under the feet
            addq.w  #4,d1
            bra     .put
.hr         move.w  v_ax(a5,d5.w),d0
            add.w   A_BX1(a2),d0
            addq.w  #4,d0
            bra     .pf
.hl         move.w  v_ax(a5,d5.w),d0
            add.w   A_BX0(a2),d0
            subq.w  #4,d0
            bra     .pf
.pick       tst.w   d2                      ; pickaxe: fire on its own digs the way it faces
            bne.s   .nt
            tst.w   v_face(a5,d5.w)
            bne.s   .left
            bra.s   .right
.nt         tst.w   d2
            beq     .place
            btst    #3,d2
            bne.s   .right
            btst    #2,d2
            bne.s   .left
            move.w  v_ay(a5,d5.w),d1        ; up or down: above the head / under the feet -
            btst    #1,d2                   ; the middle, then each edge (it can stand on two tiles)
            bne.s   .down
            add.w   A_BY0(a2),d1
            subq.w  #4,d1
            bra.s   .vdig
.down       add.w   A_BY1(a2),d1
            addq.w  #4,d1
.vdig       bsr     snap_col                ; straight down / up: line up with the column
            bsr     .midx
            bsr     dig_px
            bne     .held
            move.w  v_ax(a5,d5.w),d0
            add.w   A_BX0(a2),d0
            bsr     dig_px
            bne     .held
            move.w  v_ax(a5,d5.w),d0
            add.w   A_BX1(a2),d0
            bsr     dig_px
            bra     .held
.right      move.w  v_ax(a5,d5.w),d0        ; beside it: the body first, then the feet
            add.w   A_BX1(a2),d0
            addq.w  #4,d0
            bra.s   .side
.left       move.w  v_ax(a5,d5.w),d0
            add.w   A_BX0(a2),d0
            subq.w  #4,d0
.side       bsr     .midy
            bsr     dig_px
            bne.s   .held
            move.w  v_ay(a5,d5.w),d1
            add.w   A_BY1(a2),d1
            subq.w  #2,d1
            bsr     dig_px
            bra.s   .held
.place      move.w  v_joyprev(a5),d3        ; fire just pressed: put a tile down
            btst    #4,d3
            bne.s   .held
            move.w  v_ax(a5,d5.w),d0        ; in front of it, at its feet
            tst.w   v_face(a5,d5.w)
            bne.s   .pl
            add.w   A_BX1(a2),d0
            addq.w  #4,d0
            bra.s   .pf
.pl         add.w   A_BX0(a2),d0
            subq.w  #4,d0
.pf         move.w  v_ay(a5,d5.w),d1
            add.w   A_BY1(a2),d1
            subq.w  #2,d1
.put        move.w  v_sel(a5),d3            ; when it carries one
            beq.s   .held
            add.w   d3,d3
            lea     v_inv(a5),a1
            tst.w   0(a1,d3.w)
            beq.s   .held
            bsr     place_px
.held       movem.l (sp)+,d0-d4/a0-a1
            moveq   #1,d0                   ; Z clear: fire is held
            rts
.off        move.l  #-1,v_digc(a5)          ; fire let go: start again next time
.no         moveq   #0,d0
            rts
.midx       move.w  v_ax(a5,d5.w),d0
            move.w  A_BX0(a2),d3
            add.w   A_BX1(a2),d3
            asr.w   #1,d3
            add.w   d3,d0
            rts
.midy       move.w  v_ay(a5,d5.w),d1
            move.w  A_BY0(a2),d3
            add.w   A_BY1(a2),d3
            asr.w   #1,d3
            add.w   d3,d1
            rts

; d0 / d1 = map pixel -> d0 = column, d1 = row, d2 = cell; Z set when off the map
; (d3 = the tile there)
px_cell:    tst.w   d0
            bmi.s   .off
            tst.w   d1
            bmi.s   .off
            move.w  v_tsh(a5),d2
            asr.w   d2,d0
            cmp.w   v_tplayw(a5),d0
            bge.s   .off
            asr.w   d2,d1
            cmp.w   v_tplayh(a5),d1
            bge.s   .off
            bsr     map_get
            move.w  #1,-(sp)                ; Z clear
            tst.w   (sp)+
            rts
.off        move.w  #0,-(sp)
            tst.w   (sp)+
            rts

; digs at map pixel d0 / d1: Z clear when there was something to dig there
dig_px:     movem.l d0-d4/a0-a1,-(sp)
            bsr     px_cell                 ; d3 = tile
            beq     .none
            move.w  d3,d4
            lsl.w   #3,d4
            move.l  v_tiles(a5),a1
            lea     T_PROPS(a1,d4.w),a1     ; a1 = its properties
            btst    #1,TP_FLAGS(a1)
            beq     .none
            cmp.l   v_digc(a5),d2           ; a new tile: start digging it
            beq.s   .same
            move.l  d2,v_digc(a5)
            move.w  #0,v_digt(a5)
.same       addq.w  #1,v_digt(a5)
            move.w  v_digt(a5),d4
            cmp.w   TP_HARD(a1),d4
            blt     .busy
            move.w  d3,-(sp)
            move.w  TP_BECOMES(a1),d3       ; dug out
            bsr     map_put
            move.w  (sp)+,d3
            move.w  #0,v_digt(a5)
            move.l  #-1,v_digc(a5)
            bsr     redraw_cell
            move.w  d3,v_sel(a5)            ; carried
            move.w  d3,d4
            add.w   d4,d4
            lea     v_inv(a5),a0
            cmp.w   #99,0(a0,d4.w)
            bge.s   .full
            addq.w  #1,0(a0,d4.w)
.full       moveq   #0,d0
            move.w  TP_POINTS(a1),d0        ; score
            beq.s   .nosc
            add.l   v_score(a5),d0
            cmp.l   #SCORE_MAX,d0
            bls.s   .sc
            move.l  #SCORE_MAX,d0
.sc         move.l  d0,v_score(a5)
.nosc       moveq   #0,d0
            move.b  TP_SOUND(a1),d0
            cmp.b   #$ff,d0
            beq.s   .nosnd
            bsr     play_sfx
.nosnd      move.w  #HQ_SCORE|HQ_TILE,v_hudq(a5)   ; the score and the tile carried (act_goal: the goal)
            bsr     hud_q
            btst    #2,TP_FLAGS(a1)         ; counts towards the level goal
            beq.s   .busy
            movem.l (sp)+,d0-d4/a0-a1
            movem.l d0-d7/a0-a3,-(sp)
            bsr     act_goal                ; (may move on to the next level)
            movem.l (sp)+,d0-d7/a0-a3
            moveq   #1,d0
            rts
.busy       movem.l (sp)+,d0-d4/a0-a1
            moveq   #1,d0
            rts
.none       movem.l (sp)+,d0-d4/a0-a1
            moveq   #0,d0
            rts

; Tile world, each frame: the tiles under the player's box (less a pixel all round).
; One taken when touched (TP_FLAGS bit 4) is collected as if dug: it becomes TP_BECOMES,
; its points and sound, and the level goal when it counts towards it (but it is not
; carried). One that hurts (bit 6) costs a life unless the player is still flashing from
; the last: its sound, a life lost, back to the start, SAFE_TIME of flashing immunity.
touch_tiles:
            tst.w   v_tmode(a5)
            beq     .r
            tst.w   v_ttouch(a5)
            beq     .r
            movem.l d0-d7/a0-a3,-(sp)
            move.w  H_PLAYER(a4),d4
            bmi     .o
            cmp.w   H_NACT(a4),d4
            bhs     .o
            move.w  d4,d5
            lsl.w   #ACTV_SHIFT,d5
            tst.w   v_vis(a5,d5.w)
            beq     .o
            bsr     actor_rec
            tst.w   A_OFF(a0)
            bne     .o
            move.w  v_ax(a5,d5.w),d0
            add.w   A_BX0(a0),d0
            addq.w  #1,d0
            move.w  d0,v_tbx0(a5)
            move.w  v_ax(a5,d5.w),d0
            add.w   A_BX1(a0),d0
            subq.w  #1,d0
            move.w  d0,v_tbx1(a5)
            move.w  v_ay(a5,d5.w),d0
            add.w   A_BY0(a0),d0
            addq.w  #1,d0
            move.w  d0,v_tby0(a5)
            move.w  v_ay(a5,d5.w),d0
            add.w   A_BY1(a0),d0
            subq.w  #1,d0
            move.w  d0,v_tby1(a5)
            moveq   #1,d0
            move.w  v_tsh(a5),d1
            lsl.w   d1,d0
            move.w  d0,v_tbs(a5)
            move.w  v_tby0(a5),d7           ; d7 = y, d6 = x: a point in each cell the box covers
.row        move.w  v_tbx0(a5),d6
.col        move.w  d6,d0
            move.w  d7,d1
            bsr     px_cell                 ; d0 / d1 column / row, d2 cell, d3 tile
            beq     .nx
            move.w  d3,d4
            lsl.w   #3,d4
            move.l  v_tiles(a5),a1
            lea     T_PROPS(a1,d4.w),a1     ; a1 = its properties
            btst    #4,TP_FLAGS(a1)
            bne.s   .take
            btst    #6,TP_FLAGS(a1)
            bne     .hurt
.nx         cmp.w   v_tbx1(a5),d6           ; next cell across (the last at the box's edge)
            bge.s   .nrow
            add.w   v_tbs(a5),d6
            cmp.w   v_tbx1(a5),d6
            ble.s   .col
            move.w  v_tbx1(a5),d6
            bra.s   .col
.nrow       cmp.w   v_tby1(a5),d7           ; next row down
            bge     .o
            add.w   v_tbs(a5),d7
            cmp.w   v_tby1(a5),d7
            ble.s   .row
            move.w  v_tby1(a5),d7
            bra.s   .row

.take       move.w  TP_BECOMES(a1),d3       ; collected: what it leaves behind
            bsr     map_put
            bsr     redraw_cell
            movem.l d0-d7/a0-a3,-(sp)
            moveq   #0,d0
            move.w  TP_POINTS(a1),d0        ; score
            beq.s   .tnsc
            add.l   v_score(a5),d0
            cmp.l   #SCORE_MAX,d0
            bls.s   .tsc
            move.l  #SCORE_MAX,d0
.tsc        move.l  d0,v_score(a5)
.tnsc       moveq   #0,d0
            move.b  TP_SOUND(a1),d0
            cmp.b   #$ff,d0
            beq.s   .tnsnd
            bsr     play_sfx
.tnsnd      move.w  #HQ_SCORE,v_hudq(a5)    ; the score (act_goal: the goal)
            bsr     hud_q
            btst    #2,TP_FLAGS(a1)         ; counts towards the level goal
            beq.s   .tng
            bsr     act_goal                ; (may move on to the next level)
.tng        movem.l (sp)+,d0-d7/a0-a3
            bra     .nx

.hurt       tst.w   v_safe(a5,d5.w)         ; still flashing from the last one
            bne     .nx
            moveq   #0,d0
            move.b  TP_SOUND(a1),d0
            cmp.b   #$ff,d0
            beq.s   .hnsnd
            bsr     play_sfx
.hnsnd      bsr     act_loselife
            move.w  H_PLAYER(a4),d4         ; back to the start, flashing a while
            move.w  d4,d5
            lsl.w   #ACTV_SHIFT,d5
            bsr     act_home
            move.w  H_PLAYER(a4),d5
            lsl.w   #ACTV_SHIFT,d5
            move.w  #SAFE_TIME,v_safe(a5,d5.w)
.o          movem.l (sp)+,d0-d7/a0-a3
.r          rts

; puts the tile carried at map pixel d0 / d1 if that place is not solid
place_px:   movem.l d0-d4/a0-a1,-(sp)
            bsr     px_cell
            beq.s   .r
            lsl.w   #3,d3
            move.l  v_tiles(a5),a1
            btst    #0,T_PROPS+TP_FLAGS(a1,d3.w)
            bne.s   .r
            move.w  v_sel(a5),d3
            bsr     map_put
            add.w   d3,d3
            lea     v_inv(a5),a0
            subq.w  #1,0(a0,d3.w)
            bsr     redraw_cell
            move.w  #HQ_TILE,v_hudq(a5)     ; how many of the tile carried
            bsr     hud_q
.r          movem.l (sp)+,d0-d4/a0-a1
            rts

; DO 20: tile world - put tile R_VAL where actor d4 (offset d5) is, at the
; middle of its box, if that place is not solid (a ladder part, a block, a torch)
act_ptile:  tst.w   v_tmode(a5)
            beq     .r
            movem.l d0-d4/a0-a2,-(sp)
            cmp.w   H_NACT(a4),d4
            bcc.s   .out
            move.l  H_ACTORS(a4),d0
            lea     0(a4,d0.l),a2
            mulu    #ACT_SIZE,d4
            add.l   d4,a2                   ; its record (the box)
            move.w  R_VAL(a3),d3
            bsr     ptile_core
.out        movem.l (sp)+,d0-d4/a0-a2
.r          rts

; tile d3 where actor d5 / a2 is: its middle, then its feet, then its head - the
; first place that is not solid and does not have that tile already
ptile_core: movem.l d0-d6/a0,-(sp)
            move.w  d3,d6
            move.l  v_tiles(a5),a0
            cmp.w   T_NT(a0),d6
            bcc.s   .out
            moveq   #2,d4                   ; try its middle, then its feet, then its head
.try        move.w  v_ax(a5,d5.w),d0
            move.w  A_BX0(a2),d1
            add.w   A_BX1(a2),d1
            asr.w   #1,d1
            add.w   d1,d0
            move.w  v_ay(a5,d5.w),d1
            cmp.w   #1,d4
            bne.s   .t2
            add.w   A_BY1(a2),d1            ; feet
            subq.w  #2,d1
            bra.s   .t4
.t2         bcs.s   .t3
            move.w  A_BY0(a2),d2            ; middle
            add.w   A_BY1(a2),d2
            asr.w   #1,d2
            add.w   d2,d1
            bra.s   .t4
.t3         add.w   A_BY0(a2),d1            ; head
            addq.w  #2,d1
.t4         bsr     px_cell                 ; d0 / d1 = column / row, d2 = cell, d3 = tile
            beq.s   .nx
            cmp.w   d6,d3
            beq.s   .nx                     ; that tile is there already
            lsl.w   #3,d3
            move.l  v_tiles(a5),a0
            btst    #0,T_PROPS+TP_FLAGS(a0,d3.w)
            beq.s   .put                    ; nothing solid there
.nx         dbf     d4,.try
            bra.s   .out
.put        move.w  d6,d3
            bsr     map_put
            bsr     redraw_cell
.out        movem.l (sp)+,d0-d6/a0
            rts

; actor d5 / a2: its box middle onto the middle of the tile column it is in,
; if that place is free - climbing a ladder, digging straight up or down
snap_col:   movem.l d0-d4,-(sp)
            move.w  A_BX0(a2),d1
            add.w   A_BX1(a2),d1
            asr.w   #1,d1
            move.w  v_ax(a5,d5.w),d3
            add.w   d1,d3
            move.w  v_tsh(a5),d4
            lsr.w   d4,d3
            lsl.w   d4,d3
            move.w  v_tsz(a5),d2
            lsr.w   #1,d2
            add.w   d2,d3
            sub.w   d1,d3
            move.w  d3,d0
            move.w  v_ay(a5,d5.w),d1
            bsr     box_solid
            bne.s   .r
            move.w  d3,v_ax(a5,d5.w)
.r          movem.l (sp)+,d0-d4
            rts

; Z clear when actor d5 / a2 is on a ladder tile (its feet or its middle)
on_ladder:  movem.l d0-d3/a0,-(sp)
            move.w  v_ax(a5,d5.w),d0
            move.w  A_BX0(a2),d1
            add.w   A_BX1(a2),d1
            asr.w   #1,d1
            add.w   d1,d0
            move.w  d0,-(sp)                ; middle x
            move.w  v_ay(a5,d5.w),d1
            add.w   A_BY1(a2),d1            ; feet
            bsr.s   .lad
            bne.s   .yes
            move.w  (sp),d0
            move.w  v_ay(a5,d5.w),d1
            move.w  A_BY0(a2),d2
            add.w   A_BY1(a2),d2
            asr.w   #1,d2
            add.w   d2,d1                   ; middle
            bsr.s   .lad
.yes        addq.l  #2,sp                   ; (leaves the flags alone)
            movem.l (sp)+,d0-d3/a0
            rts
.lad        bsr     px_cell
            beq.s   .no
            lsl.w   #3,d3
            move.l  v_tiles(a5),a0
            btst    #3,T_PROPS+TP_FLAGS(a0,d3.w)
.no         rts

; a platform player (d5 / a2) landed or stands: a tile under its feet (left, right or middle
; of its box) with TP_FLAGS bit 7 (Tiles page 'Bouncy') springs it up at 1.5 x its jump
; speed (A_JUMP) and plays the tile's sound. Z clear when it bounced. Keeps the registers.
tile_bounce:
            movem.l d0-d3/a0,-(sp)
            cmp.w   #6,A_ROLE(a2)
            bne.s   .no
            move.w  v_ay(a5,d5.w),d1
            add.w   A_BY1(a2),d1
            addq.w  #1,d1                   ; the row under its feet
            move.w  d1,-(sp)
            move.w  v_ax(a5,d5.w),d0
            add.w   A_BX0(a2),d0
            bsr.s   .bt                     ; left
            bne.s   .yes
            move.w  (sp),d1
            move.w  v_ax(a5,d5.w),d0
            add.w   A_BX1(a2),d0
            bsr.s   .bt                     ; right
            bne.s   .yes
            move.w  (sp),d1
            move.w  A_BX0(a2),d0
            add.w   A_BX1(a2),d0
            asr.w   #1,d0
            add.w   v_ax(a5,d5.w),d0
            bsr.s   .bt                     ; middle
            bne.s   .yes
            addq.l  #2,sp
.no         movem.l (sp)+,d0-d3/a0
            move.w  #0,-(sp)                ; Z set: no bounce
            tst.w   (sp)+
            rts
.yes        addq.l  #2,sp
            move.b  T_PROPS+TP_SOUND(a0,d3.w),d0
            cmp.b   #$ff,d0
            beq.s   .ns
            bsr     play_sfx
.ns         move.w  A_JUMP(a2),d0
            move.w  d0,d1
            lsr.w   #1,d1
            add.w   d1,d0
            neg.w   d0
            move.w  d0,v_vy(a5,d5.w)
            move.w  #0,v_ysub(a5,d5.w)
            move.w  #0,v_gnd(a5,d5.w)
            movem.l (sp)+,d0-d3/a0
            move.w  #1,-(sp)                ; Z clear: it bounced
            tst.w   (sp)+
            rts
.bt         bsr     px_cell                 ; d3 = the tile (Z set: off the map)
            beq.s   .btn
            lsl.w   #3,d3
            move.l  v_tiles(a5),a0
            btst    #7,T_PROPS+TP_FLAGS(a0,d3.w)
.btn        rts

; 8 directions from (3 x vertical + horizontal): up-left, up, up-right,
; left, (still), right, down-left, down, down-right
dir_tab:    dc.b    7,0,1,6,0,2,5,4,3
            even

; Hides every hardware-sprite actor by writing 0 to the control long (the
; first long: SPRxPOS / SPRxCTL) of every image it can show - its A_SPR, a
; hopper's A_SPR2, and all 16 right + 16 left frame slots of each animation in
; its table (4, 12 or 21 entries, + 2 with Hit / Die). A zero control word
; means the sprite DMA draws nothing. BOBs are skipped: they go when the
; backdrop is restored. Changes d0-d2, d6, a0-a3.
; Called by game_restart, level_card and end_screen. Ends a shake (DO 51) too.
hide_sprites:
            bsr     shake_off
            lea     spr_cut-V-128(a5),a0    ; the ones partly under the HUD strip
            moveq   #7,d6
.cut        move.l  #0,(a0)
            lea     ATT_OFF(a0),a0
            dbf     d6,.cut
            move.w  H_NACT(a4),d6
            beq     .done
            move.l  H_ACTORS(a4),d0
            lea     0(a4,d0.l),a2
            subq.w  #1,d6
.h          tst.w   A_BOB(a2)               ; BOBs go with the backdrop
            bne.s   .h2
            move.l  A_SPR(a2),d0
            bsr.s   .hide1
            move.l  A_SPR2(a2),d0
            beq.s   .h1
            bsr.s   .hide1
.h1         move.l  A_ANIM(a2),d0           ; and every animation frame
            beq.s   .h2
            lea     0(a4,d0.l),a1
            moveq   #3,d2                   ; 4 animations (12 with 8 directions, 21 with Fire,
            btst    #1,A_AMODE+1(a2)        ; 2 more with Hit and Die)
            beq.s   .hd
            moveq   #20,d2
            bra.s   .hhd
.hd         btst    #0,A_AMODE+1(a2)
            beq.s   .hhd
            moveq   #11,d2
.hhd        btst    #2,A_AMODE+1(a2)
            beq.s   .ha
            addq.w  #2,d2
.ha         lea     AN_RIGHT(a1),a3
            moveq   #31,d1                  ; 16 right + 16 left
.hf         move.l  (a3)+,d0
            bsr.s   .hide1
            dbf     d1,.hf
            lea     ANIM_SIZE(a1),a1
            dbf     d2,.ha
.h2
            lea     ACT_SIZE(a2),a2
            dbf     d6,.h
.done       rts
; the sprite image at data offset d0.l (of actor record a2): its control words, and the odd
; sprite's of a 16-colour one
.hide1      lea     0(a4,d0.l),a0
            move.l  #0,(a0)
            btst    #CHAN_ATT,A_CHAN+1(a2)
            beq.s   .h1r
            move.l  #0,ATT_OFF(a0)
.h1r        rts

; music_stop is just out of bsr range (32 KB) from game_restart: a step on the way
music_stopn:
            bra     music_stop

; ============================================================================
;  BOBs (blitter objects, ADAM Pro)
;  Actors with A_BOB set are drawn into the bitplanes by the blitter instead
;  of using a hardware sprite, so there can be more than 8 and they use the
;  backdrop colours. There are two displays: each frame bob_draw wipes the
;  BOBs out of the one that is not on screen (copying v_back over them) and
;  draws them at their new places; bob_flip shows it at the start of the
;  next frame, so nothing is ever drawn into the picture being shown.
;  Cookie-cut per plane: A = mask, B = image plane, C = D = screen,
;  D = AB + ~AC. Only the rows and word columns of the frame that have pixels
;  are blitted (BI_* header, version 14), one word wider when the shift pushes
;  pixels into the next word (A's last word masked off, BLTALWM = 0). A plane
;  that is empty or solid under the mask needs no B: D = ~AC or D = A + C.
;  (The blitter is what limits a busy shoot 'em up: Starfire spent ~250 lines here.)
; ============================================================================
;
;  Waiting for the blitter: DMACONR's busy flag (BBUSY) only rises once a
;  blit actually starts, and with 7-8 planes on AGA the bitplanes take nearly
;  every bus slot, so a blit can sit queued for a long time while a fast CPU
;  already reads "not busy" and overwrites its registers. So every blit is
;  started with bgo, which clears the BLIT request in INTREQ first, and bwait
;  waits for that request - it is set only when a blit has finished.
;  (INTENA leaves BLIT off, so no interrupt happens; init_display sets the
;  request once so the first bwait does not wait for nothing.)
bwait:      btst    #6,$1f(a6)              ; INTREQR bit 6: a blit has finished
            beq.s   bwait
            rts

; starts the blit set up in the blitter registers: d0.w = BLTSIZE
bgo:        move.w  #$0040,$9c(a6)          ; INTREQ: clear BLIT
            move.w  d0,$58(a6)              ; BLTSIZE - go
            rts

; ----------------------------------------------------------------------------
; Pause (H_FLAGS bit 5, Build page): P stops the game and P again lets it go on. Called by
; frame after the keys are read: Z clear = paused, and frame does nothing more. The clock
; the animations run by stands still too. "PAUSED" is written over the HUD's first row (as
; the space bar menu, which it waits for: no pausing while that is open). A message box and
; the level cards wait for fire anyway and do not look at P.
; Sound: the music waits where it is, as DO 39, and every channel's DMA is off, so a looped
; sound is silent too and goes on afterwards; a sound cut short is over. Changes d0
; ----------------------------------------------------------------------------
PAUSE_KEY   equ $119                        ; v_key: P (raw $19)
pause_tick: btst    #5,H_FLAGS+1(a4)
            beq     .no
            tst.w   v_paused(a5)
            bne.s   .on
            cmp.w   #PAUSE_KEY,v_key(a5)
            bne     .no
            tst.w   v_menu(a5)
            bne     .no
            move.w  #1,v_paused(a5)
            move.w  #0,v_paud(a5)
            move.w  #0,v_pmus(a5)
            movem.l d1-d3/a0,-(sp)
            tst.w   v_song(a5)
            bmi.s   .nomus
            lea     start(pc),a0            ; (_mt_Enable is too far for a PC-relative lea)
            add.l   #_mt_Enable-start,a0
            tst.b   (a0)
            beq.s   .nomus
            move.w  #1,v_pmus(a5)
            bsr     act_pause
.nomus      bsr     menu_clear
            lea     str_paused(pc),a0
            moveq   #17,d1
            move.w  v_hudrow(a5),d2
            move.w  H_MSGCOL(a4),d3
            move.w  #-1,v_shadow(a5)
            bsr     draw_text
            movem.l (sp)+,d1-d3/a0
            bra.s   .stay
.on         cmp.w   #PAUSE_KEY,v_key(a5)
            bne.s   .stay
            move.w  #0,v_paused(a5)
            bsr     menu_clear
            bsr     draw_hud
            move.w  v_paud(a5),d0           ; the sounds
            or.w    #$8000,d0
            move.w  d0,$96(a6)
            tst.w   v_pmus(a5)
            beq.s   .one
            bsr     act_resume
            bra.s   .one
.stay       move.w  $02(a6),d0              ; DMACONR: also a sound that was only just starting
            and.w   #$000f,d0
            or.w    d0,v_paud(a5)
            move.w  #$000f,$96(a6)
.one        subq.w  #1,v_anim(a5)           ; (frame has counted this one)
            move.w  v_joy(a5),v_joyprev(a5)
            moveq   #1,d0
            rts
.no         moveq   #0,d0
            rts

; ----------------------------------------------------------------------------
; Shaking the screen (DO 51): X and Y, 0..SHAKE_MAX pixels each. Nothing is drawn: the display
; itself is moved, v_shy lines down and v_shx pixels right of its place.
;   normal display:  the whole screen, HUD too - the copper moves the display window (cop_diw)
;                    and delays the picture as far (BPLCON1). Down -SHAKE_MAX / 2 .. SHAKE_MAX / 2,
;                    across 0..SHAKE_MAX (left of its place would need another fetch)
;   tile world or scrolling backdrop:  the play area only, at the split (cop_scroll /
;                    scroll_show). 0..SHAKE_MAX lines, only down: the lines that come into view
;                    are the ones the HUD strip (8 lines or more) hides, always drawn, while
;                    under the picture there may be none. Across, right when that much picture
;                    is drawn on the left of the view, else left (two spare columns in a tile
;                    world: one side always has it)
; All of it moves at the very start of the frame, the hardware sprites too (shake_spr):
; place_sprites, which adds v_shx / v_shy as well, can come after the beam has reached them in
; a busy frame - a jolt then tore them off the ground. Actors' places never change.
; ----------------------------------------------------------------------------
; Each frame, after bob_flip: the next step. It waits while the space bar menu is open, as
; the sprites do. Changes nothing
shake_tick: tst.w   v_menu(a5)
            bne     .r
            tst.w   v_paused(a5)
            bne     .r
            tst.w   v_shake(a5)
            bne.s   .on
            tst.w   v_shax(a5)
            bne.s   .on
            tst.w   v_shy(a5)
            beq     .r
.on         movem.l d0-d7/a0-a1,-(sp)
            move.w  v_shx(a5),-(sp)         ; where it was, for the sprites
            move.w  v_shy(a5),-(sp)
            moveq   #0,d1                   ; d1 = lines down, d3 = pixels across
            moveq   #0,d3
            move.w  v_shake(a5),d0
            beq.s   .set                    ; over: back in its place
            subq.w  #1,v_shake(a5)
            moveq   #0,d2
            move.w  v_shlen(a5),d2
            move.w  v_shampx(a5),d4
            bsr     .fade
            move.w  d4,d3
            move.w  v_shampy(a5),d4
            bsr     .fade
            move.w  d4,d1
            move.w  d1,d5
            lsr.w   #1,d5
            add.w   d3,d4
            move.w  d4,v_shcur(a5)
            move.w  v_anim(a5),d4           ; two frames one way, two the other; across a frame
            btst    #1,d4                   ; ahead of down, so with both it goes round
            bne.s   .y
            moveq   #0,d1
.y          addq.w  #1,d4
            btst    #1,d4
            bne.s   .x
            moveq   #0,d3
.x          tst.w   v_split(a5)
            bne.s   .set
            sub.w   d5,d1                   ; the whole screen: as far up as down
.set        cmp.w   v_shax(a5),d3
            bne.s   .go
            cmp.w   v_shy(a5),d1
            beq.s   .out
.go         move.w  d3,v_shax(a5)
            move.w  d1,v_shy(a5)
            tst.w   v_split(a5)
            bne.s   .sc
            move.w  d3,v_shx(a5)
            bsr     shake_diw
            bra.s   .sp
.sc         tst.w   v_scr(a5)
            beq.s   .tw
            move.l  v_shbuf(a5),d0          ; scrolling: the buffer on show again, moved
            move.w  v_shpos(a5),d1
            bsr     scroll_show
            bra.s   .sp
.tw         bsr     cop_scroll              ; a tile world: the camera as it was, moved
.sp         move.w  v_shy(a5),d0
            sub.w   (sp),d0
            move.w  v_shx(a5),d6
            sub.w   2(sp),d6
            bsr.s   shake_spr
.out        addq.l  #4,sp
            movem.l (sp)+,d0-d7/a0-a1
.r          rts
; it dies away: d4 = d4 x frames left (d0) / frames (d2), rounded up
.fade       mulu    d0,d4
            add.l   d2,d4
            subq.l  #1,d4
            divu    d2,d4
            rts

; every hardware sprite on show d0 lines down and d6 pixels right (VSTART / VSTOP / HSTART in its
; control words; 0 = hidden or an unused channel). Changes d1-d5, d7, a0, a1
shake_spr:  lea     cop_spr-V-128(a5),a0
            moveq   #7,d7
.l          move.w  2(a0),d1
            swap    d1
            move.w  6(a0),d1
            move.l  d1,a1
            move.l  (a1),d4
            beq.s   .n
            move.w  d4,d3                   ; d3 = SPRxCTL
            swap    d4
            moveq   #0,d2
            move.b  d4,d2
            add.w   d2,d2
            btst    #0,d3
            beq.s   .h
            addq.w  #1,d2
.h          add.w   d6,d2                   ; d2 = HSTART
            lsr.w   #8,d4                   ; d4 = VSTART
            btst    #2,d3
            beq.s   .a
            add.w   #256,d4
.a          move.w  d3,d5
            lsr.w   #8,d5                   ; d5 = VSTOP
            btst    #1,d3
            beq.s   .b
            add.w   #256,d5
.b          add.w   d0,d4
            add.w   d0,d5
            and.w   #$00f8,d3               ; (ATTACH stays)
            btst    #8,d4
            beq.s   .c
            or.w    #4,d3
.c          btst    #8,d5
            beq.s   .d
            or.w    #2,d3
.d          lsr.w   #1,d2
            bcc.s   .e
            or.w    #1,d3
.e          lsl.w   #8,d5
            or.w    d5,d3
            lsl.w   #8,d4
            move.b  d2,d4
            move.w  d4,(a1)
            move.w  d3,2(a1)
.n          addq.l  #8,a0
            dbf     d7,.l
            rts

; the normal display d1 lines down and d3 pixels right of its place. Changes d1, a0
shake_diw:  move.w  d3,-(sp)
            lea     cop_diw-V-128(a5),a0
            lsl.w   #8,d1
            add.w   d3,d1
            add.w   #$2c81,d1
            move.w  d1,2(a0)                ; DIWSTRT
            add.w   #$2cc1-$2c81,d1
            cmp.w   #6,d3                   ; DIWSTOP: $1c7 is as far right as it goes
            ble.s   .s
            sub.w   d3,d1
            addq.w  #6,d1
.s          move.w  d1,6(a0)
            move.w  d3,d1                   ; BPLCON1: the picture as far
            lsl.w   #4,d1
            or.w    d3,d1
            lea     cop_mods-V-128(a5),a0
            move.w  d1,10(a0)
            move.w  (sp)+,d3
            rts

; no more shaking, at once (a level ends, title and end screens). Changes d1, a0
shake_off:  move.w  d3,-(sp)
            moveq   #0,d1
            moveq   #0,d3
            move.w  d1,v_shake(a5)
            move.w  d1,v_shax(a5)
            move.w  d1,v_shx(a5)
            move.w  d1,v_shy(a5)
            bsr.s   shake_diw
            move.w  (sp)+,d3
            rts

; a tile world's camera across for the display -> d0: v_camx, moved by v_shax to the side where
; that much picture is drawn. Sets v_shx. Changes d1-d3
shake_camx: move.w  v_camx(a5),d0
            move.w  v_shax(a5),d1
            beq.s   .z
            move.w  v_tx0(a5),d2
            move.w  v_tsh(a5),d3
            lsl.w   d3,d2
            neg.w   d2
            add.w   d0,d2                   ; d2 = pixels drawn left of the view
            cmp.w   d1,d2
            bge.s   .z
            neg.w   d1
.z          move.w  d1,v_shx(a5)
            sub.w   d1,d0
            rts

; Start of a frame, BOBs only: if bob_draw finished drawing v_draw last frame
; (v_drawn), show it - new bitplane pointers in the copper list (set_bpl), or in a
; scrolling game at the split, at the place it was drawn for (scroll_show) - and
; make the other buffer (v_bufa / v_bufb) the one to draw into next; v_bobbuf
; says which (0 = a, 1 = b), so bob_draw uses that buffer's list of old places.
; Changes d0, d1. Called by frame (first thing, while the beam is at the bottom).
bob_flip:
            tst.w   v_bob(a5)
            beq.s   .r
            tst.w   v_drawn(a5)
            beq.s   .r
            move.w  #0,v_drawn(a5)
            move.l  v_draw(a5),d0
            tst.w   v_scr(a5)               ; scrolling: at the split, where it was drawn
            beq.s   .pl
            move.w  v_dpos(a5),d1
            bsr     scroll_show
            bra.s   .sw
.pl         bsr     set_bpl
.sw         moveq   #0,d1                   ; draw into the other one next
            move.l  v_bufa(a5),d0
            cmp.l   v_draw(a5),d0
            bne.s   .a
            moveq   #1,d1
            move.l  v_bufb(a5),d0
.a          move.l  d0,v_draw(a5)
            move.w  d1,v_bobbuf(a5)
.r          rts

; Draws all BOBs into v_draw (the display not on screen): first wipes the BOBs
; this buffer had two frames ago (copies v_back over the rectangles kept in
; v_bobold, v_bobn of them), then for each shown BOB actor cuts its frame
; (v_fofs, BI_* header) into each plane by blitter and records its rectangle
; (byte offset + BLTSIZE) for the next wipe. A scrolling game draws at the
; display's place v_spos (v_bx0 / v_by0 = the screen's top left in the buffer).
; Sets v_drawn so bob_flip shows it next frame. Keeps all registers.
; Called by frame, after place_sprites.
bob_draw:
            tst.w   v_bob(a5)
            beq     .r
            movem.l d0-d7/a0-a3,-(sp)
            move.w  #0,v_bx0(a5)            ; the screen's top left in the display
            move.w  #0,v_by0(a5)
            move.w  v_scr(a5),d0
            beq.s   .org
            move.w  v_spos(a5),d1
            move.w  d1,v_dpos(a5)           ; (bob_flip shows it at this place)
            move.w  #SCR_MARG,v_by0(a5)
            btst    #0,d0
            beq.s   .orx
            add.w   d1,v_by0(a5)            ; up / down: SCR_MARG + place lines down
            bra.s   .org
.orx        add.w   #SCR_MARG,d1            ; across: SCR_MARG + place pixels across
            move.w  d1,v_bx0(a5)
.org
            lea     v_bobold(a5),a3         ; a3 = this display's list of old places
            lea     v_bobn(a5),a1           ; a1 = its count
            tst.w   v_bobbuf(a5)
            beq.s   .b0
            lea     MAX_ACT*4(a3),a3
            addq.l  #2,a1
.b0
            move.w  #$8400,$96(a6)          ; DMACON: BLTPRI - the CPU only waits for the blitter here
            move.l  v_plsz(a5),a2           ; a2 = a plane (until the actors)
            ; ---- wipe last time's BOBs: background -> display
            bsr     bwait
            move.l  #$09f00000,$40(a6)      ; BLTCON0/1: D = A
            move.l  #$ffffffff,$44(a6)      ; first / last word masks
            move.w  (a1),d6
            subq.w  #1,d6
            bmi.s   .wiped
            move.l  a3,a0
.wipe       moveq   #0,d4
            move.w  (a0)+,d4                ; byte offset in a plane
            move.w  (a0)+,d5                ; BLTSIZE
            move.w  d5,d0
            and.w   #63,d0
            add.w   d0,d0
            move.w  v_bpr(a5),d1
            sub.w   d0,d1                   ; modulo: the line - blit width in bytes
            move.l  v_back(a5),d2
            add.l   d4,d2
            move.l  v_draw(a5),d3
            add.l   d4,d3
            move.w  H_DEPTH(a4),d7
            subq.w  #1,d7
.ww         btst    #6,$1f(a6)              ; (bwait)
            beq.s   .ww
            move.w  d1,$64(a6)              ; AMOD
            move.w  d1,$66(a6)              ; DMOD
.wpl        btst    #6,$1f(a6)              ; (bwait)
            beq.s   .wpl
            move.l  d2,$50(a6)              ; BLTAPT
            move.l  d3,$54(a6)              ; BLTDPT
            move.w  #$0040,$9c(a6)          ; (bgo)
            move.w  d5,$58(a6)
            add.l   a2,d2
            add.l   a2,d3
            dbf     d7,.wpl
            dbf     d6,.wipe
.wiped      move.w  #0,(a1)

            ; ---- draw every visible BOB where it is now
            move.w  H_NACT(a4),d6
            beq     .done
            move.l  H_ACTORS(a4),d0
            lea     0(a4,d0.l),a2
            moveq   #0,d7
.act        tst.w   A_BOB(a2)
            beq     .nxt
            move.w  d7,d5
            lsl.w   #ACTV_SHIFT,d5
            btst    #CARRY_COL,A_CARRY+1(a2) ; a column standing still is in the background
            beq.s   .ncol
            bsr     col_state
            bne     .nxt
.ncol       tst.w   v_vis(a5,d5.w)
            beq     .nxt
            tst.w   v_safe(a5,d5.w)         ; flashing while immune
            beq.s   .vis
            btst    #2,v_anim+1(a5)
            bne     .nxt
.vis        move.w  v_ax(a5,d5.w),d0        ; on the screen? Partly off only where the display
            move.w  v_ay(a5,d5.w),d1        ; has spare edges (scrolling), else all of it
            tst.w   v_bx0(a5)
            bne.s   .cxs
            tst.w   d0
            bmi     .nxt
            cmp.w   A_XMAX(a2),d0
            bgt     .nxt
            bra.s   .cy
.cxs        move.w  A_XMAX(a2),d2           ; -width
            sub.w   #320,d2
            cmp.w   d2,d0
            ble     .nxt
            cmp.w   #320,d0
            bge     .nxt
.cy         tst.w   v_by0(a5)
            bne.s   .cys
            tst.w   d1
            bmi     .nxt
            cmp.w   A_YMAX(a2),d1
            bgt     .nxt
            bra.s   .in
.cys        move.w  A_YMAX(a2),d2           ; -height
            sub.w   #256,d2
            cmp.w   d2,d1
            ble     .nxt
            cmp.w   #256,d1
            bge     .nxt
.in         add.w   v_bx0(a5),d0            ; d0 / d1 = its pixel in the display
            add.w   v_by0(a5),d1
            movem.l a3,-(sp)
            move.l  v_draw(a5),a3
            bsr     bob_blit                ; -> d0 = byte offset, d4 = BLTSIZE to wipe
            movem.l (sp)+,a3
            beq     .nxt                    ; nothing in this frame
            move.w  (a1),d1                 ; remember it for next time's wipe
            lsl.w   #2,d1
            move.w  d0,0(a3,d1.w)
            move.w  d4,2(a3,d1.w)
            addq.w  #1,(a1)
.nxt        lea     ACT_SIZE(a2),a2
            addq.w  #1,d7
            cmp.w   d6,d7
            blt     .act
.done       bsr     bwait
            move.w  #$0400,$96(a6)          ; DMACON: BLTPRI off
            move.w  #1,v_drawn(a5)
            movem.l (sp)+,d0-d7/a0-a3
.r          rts

; One BOB frame cut into a display: d0.w / d1.w = its top left pixel in the display,
; d5 = the actor's offset, a2 = its record, a3 = the display (plane 0). Draws its frame
; (v_fofs, BI_* header) into each plane; a column (A_CARRY CARRY_COL, not scrolling) then
; has the frame's last drawn row again on every line down to the bottom of the screen
; (A and B read the same row: their modulos take the blit width back off).
; -> d0.l = byte offset of the first word drawn, d4.w = BLTSIZE of all it covered (for the
; wipe), Z set when the frame is empty (nothing drawn). Keeps the other registers.
bob_blit:   movem.l d1-d3/d5-d7/a0-a3,-(sp)
            move.l  v_fofs(a5,d5.w),d2
            lea     0(a4,d2.l),a0           ; a0 = the frame: header, mask, planes
            move.w  BI_NH(a0),d4            ; d4 = rows drawn
            beq     .none
            move.w  d4,v_bnh(a5)
            move.w  BI_ZERO(a0),v_bzero(a5)
            move.w  BI_FULL(a0),v_bfull(a5)
            tst.w   v_hitf(a5,d5.w)         ; hit by a shot: a white flash (colour 1 under the mask)
            beq.s   .nf
            btst    #1,v_anim+1(a5)
            bne.s   .nf
            move.w  #1,v_bfull(a5)
            move.w  #$fffe,v_bzero(a5)
.nf         add.w   BI_Y0(a0),d1            ; the first row drawn
            moveq   #0,d2                   ; a column: the rows under the frame, to line 255
            btst    #CARRY_COL,A_CARRY+1(a2)
            beq.s   .nc
            tst.w   v_by0(a5)
            bne.s   .nc
            move.w  v_colbot(a5),d2
            sub.w   d1,d2                   ; d2 = lines from its first row to the floor
            ble     .none
            cmp.w   d2,d4                   ; a tall picture (up to 256 lines) stops at the
            ble.s   .tall                   ; bottom of the screen
            move.w  d2,d4
            move.w  d4,v_bnh(a5)
.tall       sub.w   d4,d2
.nc         move.w  d2,v_bext(a5)
            move.w  BI_WX(a0),d2
            lsl.w   #4,d2
            add.w   d0,d2                   ; d2 = x of the first word drawn
            mulu    v_bpr(a5),d1
            move.w  d2,d0
            lsr.w   #4,d0
            add.w   d0,d0
            and.l   #$ffff,d0
            add.l   d1,d0                   ; d0 = byte offset in a plane
            move.l  d0,v_boff(a5)
            and.w   #15,d2                  ; d2 = the shift
            move.w  BI_LAST(a0),d3
            add.w   d2,d3
            lsr.w   #4,d3
            addq.w  #1,d3                   ; d3 = words the blit covers (BI_NW, or one more for the shift)
            move.w  d3,v_bwds(a5)
            lsl.w   #6,d4
            or.w    d3,d4                   ; d4 = BLTSIZE
            add.l   d0,a3                   ; a3 = screen, plane 0
            ror.w   #4,d2                   ; shift into bits 15-12
            move.w  d2,d7                   ; d7 = the shift for BLTCON0
            bsr     bwait
            move.w  d2,$42(a6)              ; BLTCON1: B shift
            move.l  #$ffff0000,d0           ; the extra word: A's is dropped
            cmp.w   BI_NW(a0),d3
            bhi.s   .xw
            moveq   #-1,d0                  ; no extra word: all of A
.xw         move.l  d0,$44(a6)
            move.w  A_BSIZE(a2),d0
            move.w  d0,d1
            and.w   #63,d1
            subq.w  #1,d1                   ; d1 = image width in words
            lsr.w   #6,d0
            mulu    d1,d0
            add.l   d0,d0                   ; d0 = bytes per mask / plane
            add.w   d1,d1                   ; d1 = bytes per image line
            move.w  d1,v_bline(a5)
            move.w  BI_Y0(a0),d5
            mulu    d1,d5
            move.w  BI_WX(a0),d6
            add.w   d6,d6
            add.w   d6,d5                   ; d5 = the first word drawn in the mask
            sub.w   d3,d1
            sub.w   d3,d1
            move.w  d1,$64(a6)              ; AMOD: image line - blit width
            move.w  d1,$62(a6)              ; BMOD
            move.w  v_bpr(a5),d1
            sub.w   d3,d1
            sub.w   d3,d1
            move.w  d1,$60(a6)              ; CMOD: display line - blit width
            move.w  d1,$66(a6)              ; DMOD
            lea     BI_SIZE(a0,d5.w),a1     ; a1 = mask (A)
            lea     0(a1,d0.l),a0           ; a0 = image plane 0 (B)
            move.l  d0,a2                   ; a2 = image plane to plane
            movem.l a0/a3,-(sp)             ; (the column part starts from these again)
            bsr.s   .planes
            movem.l (sp)+,a0/a3
            move.w  v_bext(a5),d1           ; a column: the last row again, down to the bottom
            beq.s   .wipe
            move.w  v_bnh(a5),d0
            subq.w  #1,d0
            mulu    v_bline(a5),d0          ; the last drawn row of the mask and the planes
            add.l   d0,a1
            add.l   d0,a0
            move.w  v_bnh(a5),d0
            mulu    v_bpr(a5),d0
            add.l   d0,a3                   ; the screen line under the frame
            move.w  v_bwds(a5),d0
            add.w   d0,d0
            neg.w   d0
            bsr     bwait
            move.w  d0,$64(a6)              ; AMOD / BMOD: back to the same row each line
            move.w  d0,$62(a6)
            lsl.w   #6,d1
            or.w    v_bwds(a5),d1
            move.w  d1,d4
            bsr.s   .planes
.wipe       move.w  v_bnh(a5),d4            ; the rectangle it covered: frame + column
            add.w   v_bext(a5),d4
            lsl.w   #6,d4
            or.w    v_bwds(a5),d4
            move.l  v_boff(a5),d0
            movem.l (sp)+,d1-d3/d5-d7/a0-a3
            tst.w   d4                      ; Z clear: drawn (BLTSIZE is never 0)
            rts
.none       movem.l (sp)+,d1-d3/d5-d7/a0-a3
            moveq   #0,d0                   ; Z set: nothing drawn
            rts
; each plane: a1 = mask, a0 = image plane 0, a2 = image plane to plane, a3 = screen plane 0,
; d4 = BLTSIZE, d7 = the shift (BLTCON0 bits 15-12). Changes d0-d3, d5, d6, a0, a3.
.planes     move.l  v_plsz(a5),d6           ; d6 = display plane to plane
            move.w  v_bzero(a5),d0
            move.w  v_bfull(a5),d2
            move.w  H_DEPTH(a4),d5
            subq.w  #1,d5
            moveq   #0,d3                   ; plane number
.pl         move.w  #$0fca,d1               ; ABCD: D = AB + ~AC
            btst    d3,d2
            beq.s   .p1
            move.w  #$0bfa,d1               ; solid under the mask: ACD, D = A + C
            bra.s   .p2
.p1         btst    d3,d0
            beq.s   .p2
            move.w  #$0b0a,d1               ; empty: ACD, D = ~AC
.p2         or.w    d7,d1
.pq         btst    #6,$1f(a6)              ; (bwait)
            beq.s   .pq
            move.w  d1,$40(a6)              ; BLTCON0
            move.l  a1,$50(a6)              ; A = mask
            move.l  a0,$4c(a6)              ; B = image plane
            move.l  a3,$48(a6)              ; C = screen
            move.l  a3,$54(a6)              ; D = screen
            move.w  #$0040,$9c(a6)          ; (bgo)
            move.w  d4,$58(a6)
            add.l   a2,a0
            add.l   d6,a3
            addq.w  #1,d3
            dbf     d5,.pl
            rts

; ============================================================================
;  columns (actor setting 'Reaches the floor', A_CARRY CARRY_COL): a BOB whose last
;  row goes on down to the bottom of the screen - a pillar, a piston, a tree trunk.
;  One that stands still (DO 41) is drawn once into the background and both displays
;  (col_stamp) and skipped after that, so only moving ones cost blitter time; it comes
;  out of them again (col_unstamp, from the clean work copy) when it moves, hides or is
;  put somewhere else. Its sides are walls to a platform player (col_walls).
; ============================================================================

; bob_draw, a column BOB: d5 = its offset, a2 = its record -> Z clear (d0 = 1) when it is
; in the background (skip it), Z set when bob_draw draws it as usual. Changes d0.
col_state:  tst.w   v_stamp(a5,d5.w)
            beq.s   .free
            tst.w   v_vis(a5,d5.w)          ; stamped: still shown, stopped, in the same place?
            beq.s   .out
            tst.w   v_still(a5,d5.w)
            beq.s   .out
            move.w  v_ax(a5,d5.w),d0
            cmp.w   v_stx(a5,d5.w),d0
            bne.s   .out
            move.w  v_ay(a5,d5.w),d0
            cmp.w   v_sty(a5,d5.w),d0
            beq.s   .in
.out        bsr     col_unstamp
.free       tst.w   v_vis(a5,d5.w)          ; shown and stopped, on a still screen: stamp it
            beq.s   .draw
            tst.w   v_still(a5,d5.w)
            beq.s   .draw
            tst.w   v_safe(a5,d5.w)         ; (not while it blinks)
            bne.s   .draw
            tst.w   v_hitf(a5,d5.w)
            bne.s   .draw
            tst.w   v_scr(a5)
            bne.s   .draw
            tst.w   v_ay(a5,d5.w)
            bmi.s   .draw
            bsr     col_stamp
.in         moveq   #1,d0
            rts
.draw       moveq   #0,d0
            rts

; column d5 (record a2) -> drawn into the background and both displays where it stands
col_stamp:  movem.l d0-d1/d4/a3,-(sp)
            move.l  v_back(a5),a3
            bsr.s   .one
            move.l  v_disp(a5),a3
            bsr.s   .one
            move.l  v_disp2(a5),a3
            bsr.s   .one
            move.w  #1,v_stamp(a5,d5.w)
            move.w  v_ax(a5,d5.w),v_stx(a5,d5.w)
            move.w  v_ay(a5,d5.w),v_sty(a5,d5.w)
            movem.l (sp)+,d0-d1/d4/a3
            rts
.one        move.w  v_ax(a5,d5.w),d0
            move.w  v_ay(a5,d5.w),d1
            bra     bob_blit

; column d5 (record a2) comes out of the background and both displays: its rectangle (from
; where it was stamped down to line 255) copied back from the work copy (backdrop + hills)
col_unstamp:
            movem.l d0-d7/a0-a1,-(sp)
            move.w  #0,v_stamp(a5,d5.w)
            move.w  v_sty(a5,d5.w),d0
            bpl.s   .y0
            moveq   #0,d0
.y0         move.w  v_colbot(a5),d1
            sub.w   d0,d1                   ; d1 = lines
            ble     .r
            mulu    v_bpr(a5),d0
            move.w  v_stx(a5,d5.w),d2
            bpl.s   .x0
            moveq   #0,d2
.x0         lsr.w   #4,d2
            move.w  A_BSIZE(a2),d3
            and.w   #63,d3                  ; d3 = words (the image's, and one for the shift)
            move.w  #20,d4                  ; not past the right edge
            sub.w   d2,d4
            cmp.w   d4,d3
            ble.s   .w
            move.w  d4,d3
.w          add.w   d2,d2
            and.l   #$ffff,d2
            add.l   d2,d0                   ; d0 = byte offset
            lsl.w   #6,d1
            or.w    d3,d1                   ; d1 = BLTSIZE
            move.w  v_bpr(a5),d2
            sub.w   d3,d2
            sub.w   d3,d2                   ; d2 = modulo
            bsr     bwait
            move.l  #$09f00000,$40(a6)      ; D = A
            move.l  #$ffffffff,$44(a6)
            move.w  d2,$64(a6)
            move.w  d2,$66(a6)
            move.l  v_back(a5),a1
            bsr.s   .cp
            move.l  v_disp(a5),a1
            bsr.s   .cp
            move.l  v_disp2(a5),a1
            bsr.s   .cp
            bsr     bwait
            bsr     draw_hud                ; (a HUD at the bottom may have been under it)
.r          movem.l (sp)+,d0-d7/a0-a1
            rts
.cp         move.l  v_work(a5),a0
            add.l   d0,a0
            add.l   d0,a1
            move.w  H_DEPTH(a4),d7
            subq.w  #1,d7
.pl         btst    #6,$1f(a6)              ; (bwait)
            beq.s   .pl
            move.l  a0,$50(a6)
            move.l  a1,$54(a6)
            move.w  #$0040,$9c(a6)
            move.w  d1,$58(a6)
            add.l   v_plsz(a5),a0
            add.l   v_plsz(a5),a1
            dbf     d7,.pl
            rts

; a platform player (d5, record a2) that walked or jumped across into the side of a shown
; column below its top goes back to where it was. An actor already overlapping
; the column can still move out of it.
col_walls:  move.l  v_colall(a5),d0
            beq     .r0
            move.w  v_ax(a5,d5.w),d1
            cmp.w   v_ox(a5,d5.w),d1
            beq     .r0                     ; it did not move across
            movem.l d0-d7/a0,-(sp)
            move.w  v_ay(a5,d5.w),d3
            add.w   A_BY1(a2),d3            ; d3 = its feet
            moveq   #-1,d6
.lp         tst.l   d0
            beq     .out
            addq.w  #1,d6
            lsr.l   #1,d0
            bcc.s   .lp
            move.w  d6,d4
            lsl.w   #ACTV_SHIFT,d4
            cmp.w   d4,d5
            beq.s   .lp
            tst.w   v_vis(a5,d4.w)
            beq.s   .lp
            lea     v_arec(a5),a0
            move.w  d6,d7
            add.w   d7,d7
            add.w   d7,d7
            move.l  0(a0,d7.w),a0           ; a0 = the column's record
            move.w  v_ay(a5,d4.w),d7
            add.w   A_BY0(a0),d7
            cmp.w   d7,d3                   ; its last drawn row is above the top
            blt.s   .lp
            move.w  v_ax(a5,d4.w),d7
            add.w   A_BX0(a0),d7            ; d7 = the column's left
            move.w  v_ax(a5,d5.w),d1
            add.w   A_BX1(a2),d1            ; its right now
            cmp.w   d7,d1
            blt.s   .lp
            move.w  v_ax(a5,d4.w),d2
            add.w   A_BX1(a0),d2            ; d2 = the column's right
            move.w  v_ax(a5,d5.w),d1
            add.w   A_BX0(a2),d1            ; its left now
            cmp.w   d2,d1
            bgt.s   .lp
            move.w  v_ox(a5,d5.w),d1        ; in it now: was it clear of it before?
            add.w   A_BX1(a2),d1
            cmp.w   d7,d1
            blt.s   .wall
            move.w  v_ox(a5,d5.w),d1
            add.w   A_BX0(a2),d1
            cmp.w   d2,d1
            ble     .lp                     ; it was already in front of it
.wall       move.w  v_ox(a5,d5.w),v_ax(a5,d5.w)
.out        movem.l (sp)+,d0-d7/a0
.r0         rts

; a player (role 0) or platform player (role 6) - d5 / d7, record a2 - that moved into a
; shown solid actor (A_CARRY CARRY_SOLID, v_solall) is put against its side, under its
; bottom (a jump stops) or on its top. The wall is the solid's box less a pixel all
; round, so the player stopped against it still touches it (WHEN touches rules fire).
; An actor already in it can move out. Keeps all registers. Called by move_actors.
solid_walls:
            movem.l d0-d6/a0,-(sp)
            move.l  v_solall(a5),d0
            moveq   #-1,d6
.lp         tst.l   d0
            beq     .out
            addq.w  #1,d6
            lsr.l   #1,d0
            bcc.s   .lp
            cmp.w   d6,d7
            beq.s   .lp
            move.w  d6,d4
            lsl.w   #ACTV_SHIFT,d4
            tst.w   v_vis(a5,d4.w)
            beq.s   .lp
            lea     v_arec(a5),a0
            move.w  d6,d1
            add.w   d1,d1
            add.w   d1,d1
            move.l  0(a0,d1.w),a0           ; a0 = the solid's record
            move.w  v_ax(a5,d4.w),d1
            move.w  d1,d2
            add.w   A_BX0(a0),d1
            addq.w  #1,d1
            move.w  d1,v_swb(a5)            ; the wall's left
            add.w   A_BX1(a0),d2
            subq.w  #1,d2
            move.w  d2,v_swb+2(a5)          ; right
            move.w  v_ay(a5,d4.w),d1
            move.w  d1,d2
            add.w   A_BY0(a0),d1
            addq.w  #1,d1
            move.w  d1,v_swb+4(a5)          ; top
            add.w   A_BY1(a0),d2
            subq.w  #1,d2
            move.w  d2,v_swb+6(a5)          ; bottom
            move.w  v_ax(a5,d5.w),d1
            move.w  v_ay(a5,d5.w),d2
            bsr     sw_in
            beq.s   .lp                     ; not in it
            move.w  v_ox(a5,d5.w),d1
            move.w  v_oy(a5,d5.w),d2
            bsr     sw_in
            bne     .lp                     ; in it already: it can move out
            move.w  v_ay(a5,d5.w),d2        ; clear of it before moving across?
            bsr     sw_in
            beq.s   .side
            move.w  v_ax(a5,d5.w),d1        ; clear of it before moving up or down?
            move.w  v_oy(a5,d5.w),d2
            bsr     sw_in
            beq.s   .tb
            move.w  v_ox(a5,d5.w),v_ax(a5,d5.w)  ; a corner: back where it was
            move.w  v_oy(a5,d5.w),v_ay(a5,d5.w)
            bra     .lp
.side       move.w  v_swb(a5),d1            ; going right: its right on the wall's left - 1
            subq.w  #1,d1
            sub.w   A_BX1(a2),d1
            move.w  v_ax(a5,d5.w),d2
            cmp.w   v_ox(a5,d5.w),d2
            bgt.s   .sx
            move.w  v_swb+2(a5),d1          ; going left: its left on the wall's right + 1
            addq.w  #1,d1
            sub.w   A_BX0(a2),d1
.sx         move.w  d1,v_ax(a5,d5.w)
            bra     .lp
.tb         move.w  v_ay(a5,d5.w),d2
            cmp.w   v_oy(a5,d5.w),d2
            bgt.s   .down
            move.w  v_swb+6(a5),d2          ; going up: its head under the wall's bottom
            addq.w  #1,d2
            sub.w   A_BY0(a2),d2
            move.w  d2,v_ay(a5,d5.w)
            tst.w   v_vy(a5,d5.w)           ; a jump stops
            bpl     .lp
            move.w  #0,v_vy(a5,d5.w)
            move.w  #0,v_ysub(a5,d5.w)
            bra     .lp
.down       move.w  v_swb+4(a5),d2          ; going down: its feet on the wall's top
            subq.w  #1,d2
            sub.w   A_BY1(a2),d2
            move.w  d2,v_ay(a5,d5.w)
            cmp.w   #6,A_ROLE(a2)
            bne     .lp
            move.w  #0,v_vy(a5,d5.w)
            move.w  #0,v_ysub(a5,d5.w)
            move.w  #1,v_gnd(a5,d5.w)
            bra     .lp
.out        movem.l (sp)+,d0-d6/a0
            rts

; solid_walls: actor a2 at d1 (x), d2 (y) overlaps the wall in v_swb -> Z clear
; (d3 = 1) when it does. Changes d3.
sw_in:      move.w  d1,d3
            add.w   A_BX0(a2),d3
            cmp.w   v_swb+2(a5),d3          ; its left past the wall's right
            bgt.s   .no
            move.w  d1,d3
            add.w   A_BX1(a2),d3
            cmp.w   v_swb(a5),d3            ; its right before the wall's left
            blt.s   .no
            move.w  d2,d3
            add.w   A_BY0(a2),d3
            cmp.w   v_swb+6(a5),d3          ; its top below the wall's bottom
            bgt.s   .no
            move.w  d2,d3
            add.w   A_BY1(a2),d3
            cmp.w   v_swb+4(a5),d3          ; its bottom above the wall's top
            blt.s   .no
            moveq   #1,d3
            rts
.no         moveq   #0,d3
            rts

; ============================================================================
;  collisions - bounding boxes trimmed to each sprite's drawn pixels
;  touch_pair: d0.w = actor a, d1.w = actor b  -> d0 = 1 and NE when touching
;  touch_any:  d0.w = actor a                  -> any other visible actor
; ============================================================================
touch_pair:
            movem.l d2-d5/a0-a1,-(sp)
            move.w  H_NACT(a4),d2
            cmp.w   d2,d0
            bhs     .no
            cmp.w   d2,d1
            bhs     .no
            move.w  d0,d4                   ; both shown, neither safe (before the records:
            lsl.w   #ACTV_SHIFT,d4          ; most pairs stop here)
            move.w  d1,d5
            lsl.w   #ACTV_SHIFT,d5
            tst.w   v_vis(a5,d4.w)
            beq     .no
            tst.w   v_vis(a5,d5.w)
            beq     .no
            tst.w   v_safe(a5,d4.w)
            bne     .no
            tst.w   v_safe(a5,d5.w)
            bne     .no
            lea     v_arec(a5),a1
            move.w  d0,d2
            add.w   d2,d2
            add.w   d2,d2
            move.l  0(a1,d2.w),a0           ; record a
            move.w  d1,d2
            add.w   d2,d2
            add.w   d2,d2
            move.l  0(a1,d2.w),a1           ; record b
            move.w  v_ax(a5,d4.w),d2        ; a.left > b.right ?
            add.w   A_BX0(a0),d2
            move.w  v_ax(a5,d5.w),d3
            add.w   A_BX1(a1),d3
            cmp.w   d3,d2
            bgt.s   .no
            move.w  v_ax(a5,d5.w),d2        ; b.left > a.right ?
            add.w   A_BX0(a1),d2
            move.w  v_ax(a5,d4.w),d3
            add.w   A_BX1(a0),d3
            cmp.w   d3,d2
            bgt.s   .no
            move.w  v_ay(a5,d4.w),d2        ; a.top > b.bottom ?
            add.w   A_BY0(a0),d2
            move.w  v_ay(a5,d5.w),d3
            add.w   A_BY1(a1),d3
            cmp.w   d3,d2
            bgt.s   .no
            move.w  v_ay(a5,d5.w),d2        ; b.top > a.bottom ?
            add.w   A_BY0(a1),d2
            move.w  v_ay(a5,d4.w),d3
            add.w   A_BY1(a0),d3
            cmp.w   d3,d2
            bgt.s   .no
            moveq   #1,d0
            bra.s   .out
.no         moveq   #0,d0
.out        movem.l (sp)+,d2-d5/a0-a1
            tst.w   d0
            rts

; d0.w = actor a -> d0 = 1 and Z clear when it touches any other actor (shown,
; not safe: touch_pair's rules), else d0 = 0, Z set. Keeps the other registers.
touch_any:
            movem.l d1/d6-d7,-(sp)
            move.w  d0,d6                   ; actor a
            moveq   #0,d7
.t          cmp.w   H_NACT(a4),d7
            bge.s   .none
            cmp.w   d6,d7
            beq.s   .skip
            move.w  d6,d0
            move.w  d7,d1
            bsr     touch_pair
            bne.s   .hit
.skip       addq.w  #1,d7
            bra.s   .t
.none       moveq   #0,d0
            bra.s   .out
.hit        moveq   #1,d0
.out        movem.l (sp)+,d1/d6-d7
            tst.w   d0
            rts

; d0 = an actor a rule names, a1 = a test (d1 = actor -> Z clear when true; it may change
; d0, d2-d4, a0) -> d1 = the first of it and its copies (the actors right after it with
; A_TYPE = d0) that is shown, on this level, and passes the test: Z clear. Z set: none.
; Keeps the other registers. (WHEN 19 / 20)
copy_find:  movem.l d0/d2-d5/a0/a2,-(sp)
            move.w  d0,d5                   ; the type
            move.w  d0,d1
.c          cmp.w   H_NACT(a4),d1
            bhs.s   .no
            cmp.w   d5,d1                   ; the actor named, then its copies
            beq.s   .t
            move.w  d1,d4
            bsr     actor_rec
            cmp.w   A_TYPE(a0),d5
            bne.s   .no
.t          move.w  d1,d2
            lsl.w   #ACTV_SHIFT,d2
            tst.w   v_vis(a5,d2.w)
            beq.s   .n
            move.w  d1,d4
            bsr     actor_rec
            tst.w   A_OFF(a0)
            bne.s   .n
            move.w  d1,-(sp)
            jsr     (a1)
            movem.w (sp)+,d1                ; (movem keeps the flags)
            bne.s   .yes
.n          addq.w  #1,d1
            bra.s   .c
.no         movem.l (sp)+,d0/d2-d5/a0/a2
            move.w  #0,-(sp)                ; Z set
            tst.w   (sp)+
            rts
.yes        movem.l (sp)+,d0/d2-d5/a0/a2
            move.w  #1,-(sp)                ; Z clear
            tst.w   (sp)+
            rts

; WHEN 19 test: d1 = actor -> Z clear when it is at edge R_N(a3) of where it can go:
; 0 left (x 0), 1 right (A_XMAX), 2 top (y 0), 3 bottom (A_YMAX) - the screen, or the
; world in a tile world, or the edge of the HUD for those that keep out of it. Changes d0, d2, d4, a0.
edge_test:  move.w  d1,d4
            bsr     actor_rec
            move.w  d1,d2
            lsl.w   #ACTV_SHIFT,d2
            move.w  R_N(a3),d0
            beq.s   .l
            cmp.w   #1,d0
            beq.s   .r
            cmp.w   #2,d0
            beq.s   .t
            movem.l d1-d2,-(sp)             ; bottom
            bsr     hud_lims
            move.w  d2,d0
            movem.l (sp)+,d1-d2
            cmp.w   v_ay(a5,d2.w),d0
            ble.s   .yes
            bra.s   .no
.t          movem.l d1-d2,-(sp)
            bsr     hud_lims
            move.w  d1,d0
            movem.l (sp)+,d1-d2
            cmp.w   v_ay(a5,d2.w),d0
            bge.s   .yes
            bra.s   .no
.r          move.w  v_ax(a5,d2.w),d0
            cmp.w   A_XMAX(a0),d0
            bge.s   .yes
            bra.s   .no
.l          tst.w   v_ax(a5,d2.w)
            ble.s   .yes
.no         moveq   #0,d0
            rts
.yes        moveq   #1,d0
            rts

; WHEN 20 test: d1 = actor -> Z clear when its box touches the scenery: a solid tile next
; to it (a tile world), else the hills or painted ground under its middle. Changes d0,
; d2-d4, a0.
scen_test:  movem.l d1/d5/a2,-(sp)
            move.w  d1,d4
            bsr     actor_rec
            move.l  a0,a2                   ; a2 = its record, d5 = its variables
            move.w  d1,d5
            lsl.w   #ACTV_SHIFT,d5
            tst.w   v_tmode(a5)
            beq.s   .gnd
            move.w  v_ax(a5,d5.w),d0        ; one pixel left, right, up or down
            move.w  v_ay(a5,d5.w),d1
            subq.w  #1,d0
            bsr     box_solid
            bne.s   .yes
            addq.w  #2,d0
            bsr     box_solid
            bne.s   .yes
            subq.w  #1,d0
            subq.w  #1,d1
            bsr     box_solid
            bne.s   .yes
            addq.w  #2,d1
            bsr     box_solid
            bne.s   .yes
            bra.s   .no
.gnd        bsr     ground_y                ; d2 = the ground's top under its middle
            cmp.w   #256,d2
            bge.s   .no
            move.w  v_ay(a5,d5.w),d0
            add.w   A_BY1(a2),d0
            addq.w  #1,d0                   ; its feet on (or in) the ground
            cmp.w   d2,d0
            bge.s   .yes
.no         movem.l (sp)+,d1/d5/a2
            moveq   #0,d0
            rts
.yes        movem.l (sp)+,d1/d5/a2
            moveq   #1,d0
            rts

; ============================================================================
;  WHEN / DO rules
; ============================================================================
run_rules:
            move.w  #0,v_ptok(a5)               ; what touches the player: not worked out yet
            move.w  v_counter(a5),v_cnt0(a5)    ; IF counter lines see the counter as the frame
            move.w  H_NRULE(a4),d6              ; started (one press moves a sequence one step)
            beq     .done
            move.l  H_RULES(a4),d0
            lea     0(a4,d0.l),a3
            moveq   #0,d7
.r          move.w  d7,d5
            add.w   d5,d5                   ; latch offset
            lea     v_latch(a5),a2
            add.w   d5,a2                   ; a2 = this rule's latch
            move.l  #-1,v_cta(a5)           ; no copies matched yet (v_cta and v_ctb)
            move.w  R_WHEN(a3),d0
            cmp.w   #26,d0
            bhi     .next
            add.w   d0,d0
            move.w  .jt(pc,d0.w),d0
            jmp     .jt(pc,d0.w)
.jt         dc.w    .touch-.jt,.fire-.jt,.timer-.jt,.score-.jt,.lives-.jt,.next-.jt,.jump-.jt,.next-.jt
            dc.w    .hold-.jt,.inview-.jt,.strike-.jt,.thrown-.jt,.pickup-.jt,.ltime-.jt,.auto-.jt,.mapend-.jt
            dc.w    .aend-.jt,.iget-.jt,.iuse-.jt,.atedge-.jt,.scen-.jt,.count-.jt,.tout-.jt,.firedir-.jt
            dc.w    .gdone-.jt,.varis-.jt,.fire2-.jt

.fire2      btst    #5,v_joy+1(a5)          ; the second button pressed: once a press, like WHEN 1
            beq     .clear
            tst.w   (a2)
            bne     .next
            move.w  #1,(a2)
            bsr     fire_action
            bra     .next

.varis      bsr     var_true                ; a variable has become ... n: one chance, as it turns true,
            beq.s   .vno                    ; and again only after it has not been so (var_set clears the
            lea     v_vlat(a5),a0           ; bit as soon as a DO makes it false, also between two looks)
            move.w  d7,d1
            lsr.w   #3,d1
            bset    d7,0(a0,d1.w)           ; (set first: the rule's own DO may make it false again)
            bne     .next
            bsr     fire_action             ; an IF line that says no now has used the chance up too
            bra     .next
.vno        lea     v_vlat(a5),a0
            move.w  d7,d1
            lsr.w   #3,d1
            bclr    d7,0(a0,d1.w)
            bra     .next

.gdone      tst.w   v_gdone(a5)             ; the level's goal is reached (once a level)
            beq     .clear
            bra     .edge

.firedir    move.w  v_joy(a5),d0            ; fire pressed with the stick held way n (0 up,
            btst    #4,d0                   ; 1 down, 2 left, 3 right): once a press, like WHEN 1
            beq     .clear
            move.w  R_N(a3),d1
            and.w   #3,d1
            btst    d1,d0
            beq     .clear
            tst.w   (a2)
            bne     .next
            move.w  #1,(a2)
            bsr     fire_action
            bra     .next

.atedge     lea     edge_test(pc),a1        ; (a copy of) actor a is at edge n (0 left, 1 right,
            bra.s   .findc                  ; 2 top, 3 bottom): once each time it gets there
.scen       lea     scen_test(pc),a1        ; (a copy of) actor a touches the scenery (solid tiles,
.findc      move.w  R_A(a3),d0              ; the hills or painted ground): once a touch
            bsr     copy_find
            beq     .clear
            move.w  d1,v_cta(a5)
            bra     .edge

.count      move.w  v_counter(a5),d0        ; the counter (DO 32) got to n: it starts again
            cmp.w   R_N(a3),d0
            blo     .next
            move.w  #0,v_counter(a5)
            move.w  #HQ_COUNT,v_hudq(a5)
            bsr     hud_q
            bsr     fire_action
            bra     .next

.tout       tst.w   v_tout(a5)              ; the level's time limit ran out this frame
            beq     .next
            bsr     fire_action
            bra     .next

.iget       move.w  v_igotp(a5),d0          ; the player got item n (last frame)
            move.w  R_N(a3),d1
            cmp.w   #ITEM_MAX,d1
            bhs     .next
            btst    d1,d0
            beq     .next
            bsr     fire_action
            bra     .next

.iuse       move.w  v_useit(a5),d0          ; the player used item n (space bar menu) on (a copy of) actor b
            bmi     .next
            cmp.w   R_N(a3),d0
            bne     .next
            move.w  H_PLAYER(a4),d0
            bmi     .next
            move.w  R_B(a3),d1
            bsr     touch_types
            beq     .next
            bsr     fire_action
            beq     .next
            tst.w   v_uspent(a5)            ; the first rule that fires spends it (used up / kept / a use)
            bne     .next
            move.w  #1,v_uspent(a5)
            move.w  R_N(a3),d0
            bsr     item_spend
            bra     .next

.aend       move.l  v_aended(a5),d0         ; (a copy of) actor a finished its Hit / Die this frame:
            beq     .next                   ; n = 0 Hit, 1 Die, 2 either
            move.w  R_A(a3),d1
            bsr     type_bit
            beq     .next
            move.w  R_N(a3),d0
            cmp.w   #2,d0
            bhs.s   .ae
            move.w  d1,d2
            lsl.w   #ACTV_SHIFT,d2
            cmp.w   v_aendk(a5,d2.w),d0
            bne     .next
.ae         move.w  d1,v_cta(a5)
            bsr     fire_action
            bra     .next

.mapend     tst.w   v_mend(a5)              ; the scrolling map has reached its top (once)
            beq     .clear
            bra     .edge

.ltime      tst.w   v_sectick(a5)           ; N seconds into the level (once a level)
            beq     .next
            move.w  v_ltime(a5),d0
            cmp.w   R_N(a3),d0
            bne     .next
            bsr     fire_action
            bra     .next

.auto       btst    #4,v_joy+1(a5)          ; fire held: at once, then every N frames (auto-fire)
            beq     .clear
            tst.w   (a2)
            beq.s   .af
            subq.w  #1,(a2)
            bne     .next
.af         move.w  R_N(a3),(a2)
            bsr     fire_action
            bra     .next

.pickup     move.w  v_picked(a5),d4         ; the player picked (a copy of) actor a up this frame
            bmi     .next
            move.w  d4,d0
            cmp.w   R_A(a3),d4              ; the actor named, or a copy of it
            beq.s   .pka
            bsr     type_of
            cmp.w   R_A(a3),d4
            bne     .next
.pka        move.w  d0,v_cta(a5)
            bsr     fire_action
            bra     .next

.thrown     move.w  v_hitn(a5),d1           ; thrown actor a hit actor b (b = a: anything) this frame
            beq     .next
            subq.w  #1,d1
            lea     v_hits(a5),a0
.th         moveq   #0,d0                   ; each hit it matches fires it (two copies hit at once)
            move.b  (a0)+,d0
            moveq   #0,d2
            move.b  (a0)+,d2
            cmp.w   R_A(a3),d0              ; the actor named, or a copy of it
            beq.s   .tha
            move.w  d0,d4
            bsr     type_of
            cmp.w   R_A(a3),d4
            bne.s   .thn
.tha        move.w  R_B(a3),d4
            cmp.w   R_A(a3),d4
            beq.s   .thy
            cmp.w   d4,d2
            beq.s   .thy
            move.w  d2,d4
            bsr     type_of
            cmp.w   R_B(a3),d4
            bne.s   .thn
.thy        move.w  d0,v_cta(a5)
            move.w  d2,v_ctb(a5)
            movem.l d1/a0,-(sp)
            bsr     fire_action
            movem.l (sp)+,d1/a0
.thn        dbf     d1,.th
            bra     .next

.strike     move.l  v_struck(a5),d0         ; the player's weapon struck (a copy of) actor b this frame
            move.w  R_B(a3),d1
            bsr     type_bit
            beq     .next
            move.w  d1,v_ctb(a5)
            bsr     fire_action
            bra     .next

.inview     tst.w   v_sectick(a5)           ; every N seconds while (a copy of) actor a is on the screen
            beq     .next
            move.w  R_A(a3),d0
            bsr     type_on_screen
            bne.s   .iv
            move.w  R_N(a3),(a2)            ; out of view: ring a second after it comes back
            subq.w  #1,(a2)
            bra     .next
.iv         move.w  d1,v_cta(a5)
            addq.w  #1,(a2)
            move.w  (a2),d0
            cmp.w   R_N(a3),d0
            blt     .next
            move.w  #0,(a2)
            bsr     fire_action
            bra     .next

.hold       move.w  v_joy(a5),d0            ; fire held (stick centred) for N tenths of a second:
            and.w   #$1f,d0                 ; fires once a hold
            cmp.w   #$10,d0
            bne     .clear
            move.w  R_N(a3),d0
            mulu    #5,d0
            cmp.w   (a2),d0
            bls     .next                   ; already fired this hold
            addq.w  #1,(a2)
            cmp.w   (a2),d0
            bne     .next
            bsr     fire_action
            bra     .next

.jump       move.l  v_jumped(a5),d0         ; (a copy of) actor a jumped this frame
            move.w  R_A(a3),d1
            bsr     type_bit
            beq     .next
            move.w  d1,v_cta(a5)
            bsr     fire_action
            bra     .next

.touch      move.w  R_A(a3),d0              ; a copy of a touches a copy of b (b = a: anything)
            move.w  R_B(a3),d1
            cmp.w   H_PLAYER(a4),d0         ; the player touching b (most touch rules): a quick no
            bne.s   .tslow                  ; from the list of what touches the player now, made
            cmp.w   d0,d1                   ; once and again after any DO has run (ptouch_mask)
            beq.s   .tslow
            tst.w   v_ptok(a5)
            bne.s   .tm
            bsr     ptouch_mask
.tm         tst.w   v_ptok(a5)
            bmi.s   .tslow                  ; (the player has copies: the full test)
            move.l  v_ptm(a5),d0
            beq     .clear                  ; nothing touches it at all
            bsr     type_bit                ; a copy of b among them?
            beq     .clear
            move.w  R_A(a3),d0              ; yes: the full test finds the pair (v_cta / v_ctb)
            move.w  R_B(a3),d1
.tslow      bsr     touch_types
            beq.s   .clear
.edge       tst.w   (a2)
            bne     .next
            bsr     fire_action             ; (an IF line said no: try again next frame)
            beq     .next
            move.w  #1,(a2)
            bra     .next
.clear      move.w  #0,(a2)
            bra     .next

.fire       btst    #4,v_joy+1(a5)          ; fire pressed: once a press, even when an IF line
            beq.s   .clear                  ; says no (so holding it down does not let the next
            tst.w   (a2)                    ; rule of a sequence fire as well)
            bne     .next
            move.w  #1,(a2)
            bsr     fire_action
            bra     .next

.timer      tst.w   v_sectick(a5)
            beq     .next
            addq.w  #1,(a2)
            move.w  (a2),d0
            cmp.w   R_N(a3),d0
            blt     .next
            move.w  #0,(a2)
            bsr     fire_action
            bra     .next

.score      tst.w   (a2)
            bne     .next
            moveq   #0,d0
            move.w  R_N(a3),d0
            cmp.l   v_score(a5),d0
            bhi     .next
            bsr     fire_action
            beq     .next
            move.w  #1,(a2)
            bra     .next

.lives      tst.w   v_lives(a5)
            bne     .next
            tst.w   (a2)
            bne     .next
            bsr     fire_action
            beq     .next
            move.w  #1,(a2)

.next       move.w  R_NAND(a3),d0           ; (rule_next)
            lsl.w   #3,d0
            lea     RULE_SIZE(a3,d0.w),a3
            addq.w  #1,d7
            cmp.w   d6,d7
            blt     .r
.done       move.w  #-1,v_useit(a5)         ; a use nothing took is gone
            rts

; runs every rule whose WHEN is d0 (5 = game starts, 7 = level starts)
run_when_rules:
            move.w  d0,d4
            move.w  H_NRULE(a4),d6
            beq.s   .done
            move.l  H_RULES(a4),d0
            lea     0(a4,d0.l),a3
            moveq   #0,d7
.r          cmp.w   R_WHEN(a3),d4
            bne.s   .n
            move.w  d4,-(sp)
            move.l  #-1,v_cta(a5)
            bsr     fire_action
            move.w  (sp)+,d4
.n          bsr     rule_next
            addq.w  #1,d7
            cmp.w   d6,d7
            blt.s   .r
.done       rts

; a3 = a rule -> the next rule (past its AND DO lines)
rule_next:  move.l  d0,-(sp)
            move.w  R_NAND(a3),d0
            lsl.w   #3,d0
            lea     RULE_SIZE(a3,d0.w),a3
            move.l  (sp)+,d0
            rts

; the rule's DO, then each of its AND DO lines (do_action reads R_ACT / R_TGT / R_VAL,
; so a3 points AND_SIZE before each line: its act / target / value sit at 8 / 10 / 12).
; Only when its IF lines all say yes (if_check): d0 = 1, Z clear = it fired, else d0 = 0, Z set.
; (IF lines go to act_none in do_action.)
fire_action:
            move.w  R_A(a3),v_rta(a5)       ; (do_action and IF position lines turn them into
            move.w  R_B(a3),v_rtb(a5)       ; the copies that matched)
            bsr     if_check
            bne.s   .go
            rts
.go         move.w  #0,v_ptok(a5)           ; a DO may move, show or hide anything: what touches
            movem.l d5-d7/a2-a3,-(sp)       ; the player is worked out again when next asked
            move.w  R_NAND(a3),d7
            move.l  a3,a2
            movem.l d7/a2,-(sp)
            bsr     do_action
            movem.l (sp)+,d7/a2
.and        subq.w  #1,d7
            bmi.s   .done
            addq.l  #AND_SIZE,a2
            move.l  a2,a3
            movem.l d7/a2,-(sp)
            bsr     do_action
            movem.l (sp)+,d7/a2
            bra.s   .and
.done       movem.l (sp)+,d5-d7/a2-a3
            moveq   #1,d0
            rts

; One DO: a3 = the rule (or AND_SIZE before an AND DO line). Sets d4 = target
; actor (R_TGT, turned into the copy that made the rule fire by ctx_actor) and
; d5 = d4 << ACTV_SHIFT, then jumps to act_<R_ACT> through acttab. Each act_*
; gets a3 / d4 / d5 and returns with rts (to fire_action). An act word over 31
; (an IF line, IF_LINE $8000) does nothing. Changes d0, d4, d5 and whatever
; the act_* changes (fire_action keeps d5-d7 / a2-a3 for its caller).
do_action:
            move.w  R_TGT(a3),d4            ; target actor (the copy that made the rule fire)
            bsr     ctx_actor
            move.w  d4,d5                   ; -> d5 = offset
            lsl.w   #ACTV_SHIFT,d5
            move.w  R_ACT(a3),d0
            cmp.w   #51,d0
            bhi     act_none
            add.w   d0,d0
            move.w  acttab(pc,d0.w),d0
            jmp     acttab(pc,d0.w)
; jump table, one word per DO number 0..51: offset of act_* from acttab (the
; order must match the DO numbers in CLAUDE.md / scr_ws_logic)
acttab:     dc.w    act_score-acttab
            dc.w    act_loselife-acttab
            dc.w    act_sound-acttab
            dc.w    act_flash-acttab
            dc.w    act_home-acttab
            dc.w    act_random-acttab
            dc.w    act_hide-acttab
            dc.w    act_show-acttab
            dc.w    act_bgcol-acttab
            dc.w    act_over-acttab
            dc.w    act_win-acttab
            dc.w    act_faster-acttab
            dc.w    act_slower-acttab
            dc.w    act_addlife-acttab
            dc.w    act_moveto-acttab
            dc.w    act_moment-acttab
            dc.w    act_safe-acttab
            dc.w    act_goal-acttab
            dc.w    act_music-acttab
            dc.w    act_nomusic-acttab
            dc.w    act_ptile-acttab
            dc.w    act_drop-acttab
            dc.w    act_shoot-acttab
            dc.w    act_power-acttab
            dc.w    act_effect-acttab
            dc.w    act_spawn-acttab
            dc.w    act_anim-acttab
            dc.w    act_pal-acttab
            dc.w    act_igive-acttab
            dc.w    act_itake-acttab
            dc.w    act_make-acttab
            dc.w    act_idrop-acttab
            dc.w    act_count-acttab        ; 32 (version 18)
            dc.w    act_hurt-acttab
            dc.w    act_heal-acttab
            dc.w    act_bounce-acttab
            dc.w    act_stick-acttab
            dc.w    act_letgo-acttab
            dc.w    act_nosfx-acttab
            dc.w    act_pause-acttab
            dc.w    act_resume-acttab       ; 40
            dc.w    act_stop-acttab         ; 41 (version 19)
            dc.w    act_go-acttab
            dc.w    act_again-acttab        ; 43
            dc.w    level_skip-acttab       ; 44 (version 22): go to the next level
            dc.w    act_dialog-acttab       ; 45: show a message
            dc.w    act_dialog-acttab       ; 46: ask a question
            dc.w    act_vadd-acttab         ; 47 (version 29): add to a variable
            dc.w    act_vsub-acttab
            dc.w    act_vset-acttab
            dc.w    act_vrnd-acttab         ; 50
            dc.w    act_shake-acttab        ; 51: shake the screen

; DO that does nothing (also the 'no such actor' way out of the other act_*)
act_none:   rts

; DO 27: switch to palette value (0 = the main one), fading over target frames (0 = at once)
act_pal:    move.w  R_VAL(a3),d0
            move.w  R_TGT(a3),d1
            bra     pal_switch

; DO 51: shake the screen: target = tenths of a second, value = X << 8 | Y, how far across and
; down it moves at first, in pixels. A weaker shake (X + Y) does not cut a stronger one short.
; shake_tick does the work
act_shake:  moveq   #0,d1
            move.b  R_VAL(a3),d1            ; d1 = X
            cmp.w   #SHAKE_MAX,d1
            bls.s   .x
            moveq   #SHAKE_MAX,d1
.x          moveq   #0,d0
            move.b  R_VAL+1(a3),d0          ; d0 = Y
            cmp.w   #SHAKE_MAX,d0
            bls.s   .y
            moveq   #SHAKE_MAX,d0
.y          move.w  d0,d2
            add.w   d1,d2
            beq.s   .r
            tst.w   v_shake(a5)
            beq.s   .go
            cmp.w   v_shcur(a5),d2
            blo.s   .r
.go         move.w  R_TGT(a3),d4
            beq.s   .r
            cmp.w   #50,d4
            bls.s   .n
            moveq   #50,d4
.n          mulu    #5,d4
            move.w  d1,v_shampx(a5)
            move.w  d0,v_shampy(a5)
            move.w  d2,v_shcur(a5)
            move.w  d4,v_shlen(a5)
            move.w  d4,v_shake(a5)
.r          rts

; ============================================================================
;  items: what the player carries (v_icnt), picked up by touching an item's actor,
;  given, taken, made from recipes, used from the space bar menu, checked by IF lines
; ============================================================================

; DO 28: give the player target of item value / DO 29: take them away
act_igive:  move.w  R_VAL(a3),d0
            move.w  R_TGT(a3),d1
            bra     item_give
; (DO 29) d0 = item, d1 = how many to take
act_itake:  move.w  R_VAL(a3),d0
            move.w  R_TGT(a3),d1
            bra     item_take
; DO 30: make recipe value, if the player has what it takes
act_make:   move.w  R_VAL(a3),d0
            bra     recipe_make
; DO 31: the player drops an item value - its actor comes out where the player is
act_idrop:  move.w  R_VAL(a3),d0
            bra     item_drop

; ============================================================================
;  counter, health, time limit, bounce, stick, sound (version 18: DO 32..40,
;  WHEN 19..22, from the C64 tool's logic)
; ============================================================================

; DO 32: one more on the counter (WHEN 21 'the counter reaches n' fires and empties it)
act_count:  cmp.w   #9999,v_counter(a5)
            bhs.s   .r
            addq.w  #1,v_counter(a5)
.r          move.w  #HQ_COUNT,v_hudq(a5)
            bra     hud_q

; DO 33: lose value health; at 0 a life goes (act_loselife fills health up again)
act_hurt:   move.w  v_health(a5),d0
            beq     act_none                ; no health in this game
            move.w  R_VAL(a3),d1
            bne.s   .h
            moveq   #1,d1
.h          sub.w   d1,d0
            ble     act_loselife
            move.w  d0,v_health(a5)
            move.w  #HQ_HEALTH,v_hudq(a5)
            bra     hud_q

; DO 34: add value health, never more than a life starts with
act_heal:   move.l  v_logic(a5),d0
            beq     act_none
            move.l  d0,a0
            move.w  LG_HEALTH(a0),d1
            beq     act_none
            move.w  v_health(a5),d0
            add.w   R_VAL(a3),d0
            cmp.w   d1,d0
            ble.s   .s
            move.w  d1,d0
.s          move.w  d0,v_health(a5)
            move.w  #HQ_HEALTH,v_hudq(a5)
            bra     hud_q

; health a life starts with (LG_HEALTH; 0 = no health) -> v_health
health_fill:
            move.w  #0,v_health(a5)
            move.l  v_logic(a5),d0
            beq.s   .r
            move.l  d0,a0
            move.w  LG_HEALTH(a0),v_health(a5)
.r          rts

; the level's time limit (LG_TIME, 0 = none) -> v_tleft; at a level start and a lost life
time_reset: movem.l d0-d1/a0,-(sp)
            move.w  #0,v_tleft(a5)
            move.w  #0,v_tout(a5)
            move.l  v_logic(a5),d0
            beq.s   .r
            move.l  d0,a0
            move.w  v_level(a5),d1
            subq.w  #1,d1
            cmp.w   #9,d1
            bls.s   .l
            moveq   #0,d1
.l          add.w   d1,d1
            move.w  LG_TIME(a0,d1.w),v_tleft(a5)
.r          movem.l (sp)+,d0-d1/a0
            rts

; d0.w = how many to collect on this level (LG_GOAL; G_GOAL when there is no logic block or the
; level's word is 0). Keeps the other registers.
level_goal: movem.l d1/a0,-(sp)
            moveq   #0,d0
            move.l  v_logic(a5),d1
            beq.s   .g
            move.l  d1,a0
            move.w  v_level(a5),d1
            subq.w  #1,d1
            cmp.w   #9,d1
            bls.s   .l
            moveq   #0,d1
.l          add.w   d1,d1
            move.w  LG_GOAL(a0,d1.w),d0
            bne.s   .r
.g          move.l  v_game(a5),d1
            beq.s   .r
            move.l  d1,a0
            move.w  G_GOAL(a0),d0
.r          movem.l (sp)+,d1/a0
            rts

; Z clear when this level has a time limit (LG_TIME). Keeps the registers.
level_tlimit:
            movem.l d0-d1/a0,-(sp)
            moveq   #0,d0
            move.l  v_logic(a5),d1
            beq.s   .r
            move.l  d1,a0
            move.w  v_level(a5),d1
            subq.w  #1,d1
            cmp.w   #9,d1
            bls.s   .l
            moveq   #0,d1
.l          add.w   d1,d1
            move.w  LG_TIME(a0,d1.w),d0
.r          tst.w   d0
            movem.l (sp)+,d0-d1/a0
            rts

; once a second: the time limit counts down; at 0 v_tout is 1 for this frame (WHEN 22)
time_tick:  tst.w   v_tleft(a5)
            beq.s   .r
            subq.w  #1,v_tleft(a5)
            bne.s   .h
            move.w  #1,v_tout(a5)
.h          move.w  #HQ_TIME,v_hudq(a5)     ; only the time's digits (every second)
            bra     hud_q
.r          rts

; DO 35: target d4 turns round - value 0 left-right, 1 up-down, 2 both. Patrols, bouncers
; and hoppers change the way they go; a shot or thrown actor flies back; others step
; back to where they were at the start of the frame.
act_bounce: cmp.w   H_NACT(a4),d4
            bhs     act_none
            bsr     actor_rec
            move.w  R_VAL(a3),d1            ; d1 bit 0 = across, bit 1 = up-down
            addq.w  #1,d1
            tst.w   v_thr(a5,d5.w)
            beq.s   .role
            btst    #0,d1                   ; flying: its speed turns round
            beq.s   .fy
            neg.w   v_tvx(a5,d5.w)
.fy         btst    #1,d1
            beq.s   .r
            neg.w   v_tvy(a5,d5.w)
.r          rts
.role       move.w  A_ROLE(a0),d0
            beq.s   .back
            cmp.w   #3,d0
            bls.s   .turn                   ; 1 bouncer, 2 / 3 patrols
            cmp.w   #7,d0
            bne.s   .back                   ; (7 hopper)
.turn       btst    #0,d1
            beq.s   .ty
            eor.w   #1,v_dx(a5,d5.w)
.ty         btst    #1,d1
            beq.s   .r
            eor.w   #1,v_dy(a5,d5.w)
            rts
.back       btst    #0,d1
            beq.s   .by
            move.w  v_ox(a5,d5.w),v_ax(a5,d5.w)
.by         btst    #1,d1
            beq.s   .r
            move.w  v_oy(a5,d5.w),v_ay(a5,d5.w)
            rts

; DO 36: target d4 sticks to actor value: it rides with it, where it is now, until DO 37
act_stick:  cmp.w   H_NACT(a4),d4
            bhs     act_none
            bsr     ctx_val                 ; d0 = the actor it sticks to
            cmp.w   H_NACT(a4),d0
            bhs     act_none
            cmp.w   d4,d0
            beq     act_none
            move.w  d0,d1
            addq.w  #1,d1
            move.w  d1,v_hold(a5,d5.w)
            lsl.w   #ACTV_SHIFT,d0
            move.w  v_ax(a5,d5.w),d1
            sub.w   v_ax(a5,d0.w),d1
            move.w  d1,v_hox(a5,d5.w)
            move.w  v_ay(a5,d5.w),d1
            sub.w   v_ay(a5,d0.w),d1
            move.w  d1,v_hoy(a5,d5.w)
            rts

; DO 41: target d4 stops where it is - it does not move (no stick, patrol, gravity or
; jumping) until DO 42 or the level starts again. Something it stands on, or is stuck to,
; still carries it.
act_stop:   cmp.w   H_NACT(a4),d4
            bhs     act_none
            move.w  #1,v_still(a5,d5.w)
            move.w  #0,v_vy(a5,d5.w)
            rts

; DO 42: target d4 moves again (after DO 41)
act_go:     cmp.w   H_NACT(a4),d4
            bhs     act_none
            move.w  #0,v_still(a5,d5.w)
            rts

; DO 43: this level starts again from the start - its card, every actor back in its place,
; the counter at 0 - keeping score, lives and items (a retry after a fall). Leaves the rule
; (and the frame): DO lines after it on the card do not run.
act_again:  bra     level_card

; DO 37: target d4 lets go (moves by itself again)
act_letgo:  cmp.w   H_NACT(a4),d4
            bhs     act_none
            move.w  #0,v_hold(a5,d5.w)
            rts

; after move_actors: each actor stuck to another (v_hold) sits where it stuck to it,
; kept inside where it can go (0..A_XMAX, 0..A_YMAX)
stick_follow:
            movem.l d0-d2/d4/d7/a0,-(sp)
            move.w  H_NACT(a4),d7
            beq.s   .r
            subq.w  #1,d7
.l          move.w  d7,d2
            lsl.w   #ACTV_SHIFT,d2
            move.w  v_hold(a5,d2.w),d0
            beq.s   .n
            move.w  d7,d4
            bsr     actor_rec               ; a0 = its record (d0 is changed)
            move.w  v_hold(a5,d2.w),d0
            subq.w  #1,d0
            lsl.w   #ACTV_SHIFT,d0
            move.w  v_ax(a5,d0.w),d1
            add.w   v_hox(a5,d2.w),d1
            bpl.s   .x0
            moveq   #0,d1
.x0         cmp.w   A_XMAX(a0),d1
            ble.s   .x1
            move.w  A_XMAX(a0),d1
.x1         move.w  d1,v_ax(a5,d2.w)
            move.w  v_ay(a5,d0.w),d1
            add.w   v_hoy(a5,d2.w),d1
            bpl.s   .y0
            moveq   #0,d1
.y0         cmp.w   A_YMAX(a0),d1
            ble.s   .y1
            move.w  A_YMAX(a0),d1
.y1         move.w  d1,v_ay(a5,d2.w)
.n          dbf     d7,.l
.r          movem.l (sp)+,d0-d2/d4/d7/a0
            rts

; DO 38: every sound effect stops at once (the music plays on)
act_nosfx:  movem.l d0-d1/a0-a1,-(sp)
            moveq   #3,d1
.c          move.w  d1,d0
            bsr     _mt_stopfx
            dbf     d1,.c
            movem.l (sp)+,d0-d1/a0-a1
            rts

; DO 39: the music waits (silent) where it is / DO 40: it plays on from there
act_pause:  tst.w   v_song(a5)
            bmi     act_none
            movem.l d0-d1/a0-a1,-(sp)
            lea     _mt_Enable(pc),a0
            sf      (a0)
            moveq   #0,d0
            bsr     _mt_mastervol
            movem.l (sp)+,d0-d1/a0-a1
            rts
act_resume: tst.w   v_song(a5)
            bmi     act_none
            movem.l d0-d1/a0-a1,-(sp)
            moveq   #64,d0
            bsr     _mt_mastervol
            lea     _mt_Enable(pc),a0
            st      (a0)
            movem.l (sp)+,d0-d1/a0-a1
            rts

; d0 = item -> a0 = its record, Z clear; Z set = no such item
item_rec:   movem.l d0-d1,-(sp)
            move.l  v_items(a5),d1
            beq.s   .no
            move.l  d1,a0
            cmp.w   IT_N(a0),d0
            bhs.s   .no
            mulu    #IT_SIZE,d0
            lea     IT_RECS(a0,d0.l),a0
            moveq   #1,d1
            bra.s   .o
.no         moveq   #0,d1
.o          tst.w   d1
            movem.l (sp)+,d0-d1
            rts

; d0 = recipe -> a0 = its record, Z clear; Z set = no such recipe
recipe_rec: movem.l d0-d1,-(sp)
            move.l  v_items(a5),d1
            beq.s   .no
            move.l  d1,a0
            cmp.w   IT_NR(a0),d0
            bhs.s   .no
            lsl.w   #3,d0                   ; RC_SIZE
            move.w  IT_N(a0),d1
            mulu    #IT_SIZE,d1
            add.w   d0,d1
            lea     IT_RECS(a0,d1.l),a0
            moveq   #1,d1
            bra.s   .o
.no         moveq   #0,d1
.o          tst.w   d1
            movem.l (sp)+,d0-d1
            rts

; a3 = a rule -> Z clear (d0 = 1) when its IF lines all say yes; then the 'uses' ones are spent
if_check:   movem.l d1-d3/a0-a1,-(sp)
            moveq   #0,d3                   ; pass 0 checks, pass 1 spends
.pass       move.w  R_NAND(a3),d2
            lea     RULE_SIZE(a3),a0
            bra     .lc
.l          move.w  (a0),d0
            bpl     .nx                     ; a DO line
            btst    #6,d0                   ; IF_POS: where two actors are (checked in pass 0)
            beq     .cnt
            tst.w   d3
            bne     .nx
            bsr     if_pos
            beq     .fail
            bra     .nx
.cnt        btst    #5,d0                   ; IF_CNT: the counter (as the frame started)
            bne.s   .cntr
            btst    #4,d0                   ; IF_VAR: a variable (as it is now)
            beq     .item
            tst.w   d3
            bne     .nx
            move.w  d2,-(sp)                ; (var_cmp: d0 how, d1 the variable, d2 n)
            move.w  4(a0),d1
            and.w   #VAR_MAX-1,d1
            add.w   d1,d1
            lea     v_var(a5),a1
            move.w  0(a1,d1.w),d1
            move.w  2(a0),d2
            bsr     var_cmp
            movem.w (sp)+,d2                ; (movem keeps the flags)
            beq     .fail
            bra     .nx
.cntr
            tst.w   d3
            bne     .nx
            move.w  v_cnt0(a5),d1
            and.w   #3,d0
            beq     .ceq
            cmp.w   #1,d0
            beq     .cge
            cmp.w   2(a0),d1                ; below n
            bhs     .fail
            bra     .nx
.ceq        cmp.w   2(a0),d1                ; is n
            bne     .fail
            bra     .nx
.cge        cmp.w   2(a0),d1                ; at least n
            blo     .fail
            bra     .nx
.item       move.w  4(a0),d1                ; its item
            cmp.w   #ITEM_MAX,d1
            bhs     .fail
            add.w   d1,d1
            lea     v_icnt(a5),a1
            move.w  0(a1,d1.w),d1           ; how many the player carries
            and.w   #3,d0
            tst.w   d3
            bne     .spend
            cmp.w   #2,d0
            beq     .none
            cmp.w   #3,d0
            beq     .least
            tst.w   d1                      ; has / uses: one at least
            beq     .fail
            bra     .nx
.none       tst.w   d1
            bne     .fail
            bra     .nx
.least      cmp.w   2(a0),d1
            blo     .fail
            bra     .nx
.spend      cmp.w   #1,d0
            bne     .nx
            move.w  4(a0),d0
            bsr     item_spend
.nx         addq.l  #AND_SIZE,a0
.lc         dbf     d2,.l
            tst.w   d3
            bne     .ok
            moveq   #1,d3
            bra     .pass
.ok         moveq   #1,d0
            bra     .o
.fail       moveq   #0,d0
.o          movem.l (sp)+,d1-d3/a0-a1
            tst.w   d0
            rts

; An IF position line (version 18): a0 = the line, d0 = its act word (IF_LINE + IF_POS +
; 0 above / 1 below / 2 level with / 3 left of / 4 right of), 2(a0) = the margin n in
; pixels, 4(a0) = actor a (low byte) | actor b (high byte), each turned into the copy that
; made the rule fire (ctx_actor). Compares the middles of their boxes (A_BX0..A_BY1):
; above = a's middle more than n higher than b's, level with = no more than n apart up or
; down; left of / right of the same across. -> Z clear (d0 = 1) when it is so. Keeps the
; other registers.
if_pos:     movem.l d1-d6/a0-a1,-(sp)
            move.w  d0,d6
            and.w   #7,d6                   ; the condition
            move.w  2(a0),d5                ; the margin
            move.w  4(a0),d1
            moveq   #0,d4
            move.b  d1,d4                   ; actor a
            bsr     ctx_actor
            cmp.w   H_NACT(a4),d4
            bhs.s   .no
            move.w  d4,d2
            lsr.w   #8,d1
            move.w  d1,d4                   ; actor b
            bsr     ctx_actor
            cmp.w   H_NACT(a4),d4
            bhs.s   .no
            move.w  d4,d3
            cmp.w   #3,d6                   ; left of / right of: across
            bhs.s   .x
            move.w  d2,d4                   ; d1 = a's middle - b's middle, down the screen
            bsr     pos_midy
            move.w  d0,d1
            move.w  d3,d4
            bsr     pos_midy
            sub.w   d0,d1
            bra.s   .cmp
.x          move.w  d2,d4                   ; d1 = a's middle - b's middle, across
            bsr     pos_midx
            move.w  d0,d1
            move.w  d3,d4
            bsr     pos_midx
            sub.w   d0,d1
            subq.w  #3,d6                   ; left of = above, right of = below
.cmp        tst.w   d6
            bne.s   .c1
            neg.w   d1                      ; above / left of: b's middle - a's > n
            cmp.w   d5,d1
            bgt.s   .yes
            bra.s   .no
.c1         cmp.w   #1,d6
            bne.s   .c2
            cmp.w   d5,d1                   ; below / right of: a's middle - b's > n
            bgt.s   .yes
            bra.s   .no
.c2         tst.w   d1                      ; level with: no more than n apart
            bpl.s   .ab
            neg.w   d1
.ab         cmp.w   d5,d1
            ble.s   .yes
.no         moveq   #0,d0
            bra.s   .o
.yes        moveq   #1,d0
.o          movem.l (sp)+,d1-d6/a0-a1
            tst.w   d0
            rts

; d4 = actor -> d0 = the middle of its box down the screen / across (pos_midx). Changes a0.
pos_midy:   move.w  d4,d0
            lsl.w   #ACTV_SHIFT,d0
            move.w  v_ay(a5,d0.w),-(sp)
            bsr     actor_rec
            move.w  A_BY0(a0),d0
            add.w   A_BY1(a0),d0
            asr.w   #1,d0
            add.w   (sp)+,d0
            rts
pos_midx:   move.w  d4,d0
            lsl.w   #ACTV_SHIFT,d0
            move.w  v_ax(a5,d0.w),-(sp)
            bsr     actor_rec
            move.w  A_BX0(a0),d0
            add.w   A_BX1(a0),d0
            asr.w   #1,d0
            add.w   (sp)+,d0
            rts

; d0 = item: the player uses one - used up, kept, or one of its uses goes
item_spend: movem.l d0-d1/a0-a1,-(sp)
            bsr     item_rec
            beq.s   .o
            lea     v_icnt(a5),a1
            add.w   d0,d0
            move.b  IT_USE(a0),d1
            cmp.b   #1,d1
            beq.s   .o                      ; kept
            cmp.b   #2,d1
            bne.s   .one
            lea     v_iuse(a5),a1           ; a few uses: one goes, the last one uses it up
            subq.w  #1,0(a1,d0.w)
            bgt.s   .o
            move.w  IT_USES(a0),0(a1,d0.w)
            lea     v_icnt(a5),a1
.one        tst.w   0(a1,d0.w)
            beq.s   .o
            subq.w  #1,0(a1,d0.w)
            move.w  #HQ_ITEMS,v_hudq(a5)
            bsr     hud_q
.o          movem.l (sp)+,d0-d1/a0-a1
            rts

; d0 = item, d1 = how many: the player gets them (never more than IT_CARRY); WHEN 17 sees it
item_give:  movem.l d0-d3/a0-a1,-(sp)
            bsr     item_rec
            beq.s   .o
            lea     v_icnt(a5),a1
            move.w  d0,d3
            add.w   d3,d3
            move.w  0(a1,d3.w),d2
            bne.s   .add
            move.w  IT_USES(a0),v_iuse-v_icnt(a1,d3.w)    ; the first one: all its uses
.add        tst.w   d1
            ble.s   .o
            add.w   d2,d1
            cmp.w   IT_CARRY(a0),d1
            ble.s   .put
            move.w  IT_CARRY(a0),d1
.put        cmp.w   d2,d1
            ble.s   .o                      ; full: nothing more
            move.w  d1,0(a1,d3.w)
            move.w  v_igot(a5),d1
            bset    d0,d1
            move.w  d1,v_igot(a5)
            move.w  #HQ_ITEMS,v_hudq(a5)
            bsr     hud_q
.o          movem.l (sp)+,d0-d3/a0-a1
            rts

; d0 = item, d1 = how many: the player loses them (what it has, when it has fewer)
item_take:  movem.l d0-d2/a0-a1,-(sp)
            bsr     item_rec
            beq.s   .o
            lea     v_icnt(a5),a1
            add.w   d0,d0
            move.w  0(a1,d0.w),d2
            sub.w   d1,d2
            bpl.s   .put
            moveq   #0,d2
.put        move.w  d2,0(a1,d0.w)
            move.w  #HQ_ITEMS,v_hudq(a5)
            bsr     hud_q
.o          movem.l (sp)+,d0-d2/a0-a1
            rts

; d0 = recipe -> Z clear when the player has what it takes (a0 = the recipe)
recipe_can: movem.l d0-d2/a1,-(sp)
            bsr     recipe_rec
            beq.s   .no
            lea     v_icnt(a5),a1
            move.w  RC_A(a0),d0
            move.w  RC_B(a0),d1
            cmp.w   #ITEM_MAX,d0
            bhs.s   .no
            cmp.w   #ITEM_MAX,d1
            bhs.s   .no
            add.w   d0,d0
            add.w   d1,d1
            move.w  0(a1,d0.w),d2
            beq.s   .no
            tst.w   0(a1,d1.w)
            beq.s   .no
            cmp.w   d0,d1                   ; the same item twice: two of it
            bne.s   .yes
            cmp.w   #2,d2
            blo.s   .no
.yes        moveq   #1,d0
            bra.s   .o
.no         moveq   #0,d0
.o          tst.w   d0
            movem.l (sp)+,d0-d2/a1
            rts

; d0 = recipe: if the player has what it takes, the ingredients go (unless kept) and it
; gets RC_N of what it makes
recipe_make:
            movem.l d0-d1/a0,-(sp)
            bsr     recipe_can
            beq.s   .o
            moveq   #1,d1
            btst    #0,RC_FLAGS(a0)
            bne.s   .ka
            move.w  RC_A(a0),d0
            bsr     item_take
.ka         btst    #1,RC_FLAGS(a0)
            bne.s   .kb
            move.w  RC_B(a0),d0
            bsr     item_take
.kb         move.w  RC_OUT(a0),d0
            moveq   #0,d1
            move.b  RC_N(a0),d1
            bsr     item_give
.o          movem.l (sp)+,d0-d1/a0
            rts

; d0 = item: the player drops one - a hidden copy of its actor comes out beside the player
; (the way it faces), flashing (safe) for a moment so it is not picked straight up again
item_drop:  movem.l d0-d7/a0-a1,-(sp)
            bsr     item_rec
            beq     .o
            lea     v_icnt(a5),a1
            move.w  d0,d6
            add.w   d6,d6
            tst.w   0(a1,d6.w)
            beq     .o
            move.w  IT_ACT(a0),d2           ; its actor
            bmi     .o
            move.w  H_PLAYER(a4),d7
            bmi     .o
            cmp.w   H_NACT(a4),d7
            bhs     .o
            move.w  d2,d1
.f          cmp.w   H_NACT(a4),d1           ; it, then its copies: the first one hidden
            bhs     .o
            cmp.w   d2,d1
            beq.s   .f1
            move.w  d1,d4
            move.l  a0,-(sp)
            bsr     actor_rec
            move.w  A_TYPE(a0),d3
            move.l  (sp)+,a0
            cmp.w   d3,d2
            bne     .o
.f1         move.w  d1,d5
            lsl.w   #ACTV_SHIFT,d5
            tst.w   v_vis(a5,d5.w)
            beq.s   .got
            addq.w  #1,d1
            bra.s   .f
.got        subq.w  #1,0(a1,d6.w)
            move.w  d1,d4
            lsl.w   #ACTV_SHIFT,d7
            bsr     actor_rec               ; a0 = the dropped one's record
            move.w  v_ax(a5,d7.w),d0        ; beside the player, the way it faces
            add.w   #DROP_GAP,d0
            tst.w   v_face(a5,d7.w)
            beq.s   .side
            sub.w   #2*DROP_GAP,d0
.side       tst.w   d0
            bpl.s   .xl
            moveq   #0,d0
.xl         cmp.w   A_XMAX(a0),d0
            ble.s   .xr
            move.w  A_XMAX(a0),d0
.xr         move.w  d0,v_ax(a5,d5.w)
            move.w  v_ay(a5,d7.w),v_ay(a5,d5.w)
            move.w  #1,v_vis(a5,d5.w)
            move.w  #SAFE_TIME,v_safe(a5,d5.w)
            bsr     stop_fall
            move.w  #HQ_ITEMS,v_hudq(a5)    ; one item fewer
            bsr     hud_q
.o          movem.l (sp)+,d0-d7/a0-a1
            rts

; each frame: the player picks up an item whose actor (or a copy) it touches, unless it
; carries as many as it can; the actor hides
item_tick:  move.l  v_items(a5),d0
            beq.s   .r
            movem.l d0-d7/a0-a2,-(sp)
            move.l  d0,a2
            move.w  H_PLAYER(a4),d6
            bmi.s   .o
            move.w  IT_N(a2),d7
            moveq   #0,d5                   ; item
            lea     IT_RECS(a2),a2
            bra.s   .lc
.l          move.w  IT_ACT(a2),d1
            bmi.s   .nx
            lea     v_icnt(a5),a1
            move.w  d5,d2
            add.w   d2,d2
            move.w  0(a1,d2.w),d2
            cmp.w   IT_CARRY(a2),d2
            bhs.s   .nx                     ; full
            move.w  d6,d0
            bsr     touch_types
            beq.s   .nx
            move.w  v_ctb(a5),d2            ; the copy touched hides
            lsl.w   #ACTV_SHIFT,d2
            move.w  #0,v_vis(a5,d2.w)
            move.w  d5,d0
            moveq   #1,d1
            bsr     item_give
.nx         lea     IT_SIZE(a2),a2
            addq.w  #1,d5
.lc         dbf     d7,.l
.o          movem.l (sp)+,d0-d7/a0-a2
.r          rts

; a new game: v_items, and each item's starting count and uses
items_reset:
            movem.l d0-d2/a0-a1,-(sp)
            move.l  #0,v_items(a5)
            move.w  #0,v_igot(a5)
            move.w  #0,v_igotp(a5)
            move.w  #-1,v_useit(a5)
            lea     v_icnt(a5),a1
            moveq   #ITEM_MAX-1,d2
.z          move.w  #0,(a1)+
            dbf     d2,.z
            move.l  H_ITEMS(a4),d0
            beq.s   .o
            add.l   a4,d0
            move.l  d0,v_items(a5)
            move.l  d0,a0
            move.w  IT_N(a0),d2
            lea     IT_RECS(a0),a0
            lea     v_icnt(a5),a1
            bra.s   .lc
.l          move.w  IT_START(a0),(a1)
            move.w  IT_USES(a0),v_iuse-v_icnt(a1)
            addq.l  #2,a1
            lea     IT_SIZE(a0),a0
.lc         dbf     d2,.l
.o          movem.l (sp)+,d0-d2/a0-a1
            rts

; the next level: items not kept on it (IT_FLAGS bit 0 clear) are gone
items_level:
            movem.l d0/d2/a0-a1,-(sp)
            moveq   #0,d0
            bra.s   items_clear
; a life lost: items lost with a life (IT_FLAGS bit 1) are gone
items_life:
            movem.l d0/d2/a0-a1,-(sp)
            moveq   #1,d0
; shared tail of items_level / items_life: d0 = 0 next level (clear the items
; without IT_FLAGS bit 0), 1 life lost (clear those with bit 1); pops what they pushed
items_clear:
            move.l  v_items(a5),d2
            beq.s   .o
            move.l  d2,a0
            move.w  IT_N(a0),d2
            lea     IT_RECS(a0),a0
            lea     v_icnt(a5),a1
            bra.s   .lc
.l          tst.w   d0
            bne.s   .life
            btst    #0,IT_FLAGS(a0)
            bne.s   .nx
            bra.s   .gone
.life       btst    #1,IT_FLAGS(a0)
            beq.s   .nx
.gone       move.w  #0,(a1)
.nx         addq.l  #2,a1
            lea     IT_SIZE(a0),a0
.lc         dbf     d2,.l
.o          movem.l (sp)+,d0/d2/a0-a1
            rts

; DO 26: actor d4 plays its Hit (value 0) or Die (1) animation once; WHEN 16 fires at its end
act_anim:   cmp.w   H_NACT(a4),d4
            bhs     act_none
            move.w  R_VAL(a3),d0
            and.w   #1,d0
            move.w  d0,v_aplay(a5,d5.w)
            move.w  #-1,v_aset(a5,d5.w)     ; from its first frame
            rts

; actor d7 (d5) has finished its Hit / Die: WHEN 16 rules see it this frame
anim_ended: move.l  d0,-(sp)
            move.w  v_aplay(a5,d5.w),v_aendk(a5,d5.w)
            move.w  #-1,v_aplay(a5,d5.w)
            move.l  v_aended(a5),d0
            bset    d7,d0
            move.l  d0,v_aended(a5)
            move.l  (sp)+,d0
            rts

; d4 = an actor a rule names -> d4 = the copy of it that made the rule fire (when one did)
ctx_actor:  tst.w   v_cta(a5)
            bmi.s   .b
            cmp.w   v_rta(a5),d4
            bne.s   .b
            move.w  v_cta(a5),d4
            rts
.b          tst.w   v_ctb(a5)
            bmi.s   .r
            cmp.w   v_rtb(a5),d4
            bne.s   .r
            move.w  v_ctb(a5),d4
.r          rts

; R_VAL as an actor -> d0 (the copy that made the rule fire, when one did)
ctx_val:    move.w  d4,-(sp)
            move.w  R_VAL(a3),d4
            bsr.s   ctx_actor
            move.w  d4,d0
            move.w  (sp)+,d4
            rts

; d4 = an actor -> d4 = its type (A_TYPE: the first of its copies)
type_of:    movem.l d0/a0,-(sp)
            bsr     actor_rec
            move.w  A_TYPE(a0),d4
            movem.l (sp)+,d0/a0
            rts

; d0 = a bit per actor, d1 = a type -> d1 = its first copy with its bit set (Z clear); Z set: none
type_bit:   movem.l d2-d4/a0,-(sp)
            move.l  d0,d3
            move.w  d1,d2
.l          cmp.w   H_NACT(a4),d1
            bhs.s   .no
            cmp.w   #MAX_ACT,d1
            bhs.s   .no
            cmp.w   d2,d1                   ; the actor named, then its copies
            beq.s   .tb1
            move.w  d1,d4
            bsr     actor_rec
            cmp.w   A_TYPE(a0),d2
            bne.s   .no
.tb1        btst    d1,d3
            bne.s   .yes
            addq.w  #1,d1
            bra.s   .l
.no         moveq   #0,d2
            bra.s   .o
.yes        moveq   #1,d2
.o          move.l  d3,d0
            tst.w   d2
            movem.l (sp)+,d2-d4/a0
            rts

; d0 = a type -> d0 = a bit for each of its copies
type_mask:  movem.l d1-d4/a0,-(sp)
            move.w  d0,d2
            move.w  d0,d1
            moveq   #0,d3
.l          cmp.w   H_NACT(a4),d1
            bhs.s   .o
            cmp.w   #MAX_ACT,d1
            bhs.s   .o
            cmp.w   d2,d1                   ; the actor named, then its copies
            beq.s   .tm1
            move.w  d1,d4
            bsr     actor_rec
            cmp.w   A_TYPE(a0),d2
            bne.s   .o
.tm1        bset    d1,d3
            addq.w  #1,d1
            bra.s   .l
.o          move.l  d3,d0
            movem.l (sp)+,d1-d4/a0
            rts

; d0 = a type -> Z clear when a copy of it is on the screen (d1 = that copy)
type_on_screen:
            movem.l d2/d4/a0,-(sp)
            move.w  d0,d2
            move.w  d0,d1
.l          cmp.w   H_NACT(a4),d1
            bhs.s   .no
            cmp.w   d2,d1                   ; the actor named, then its copies
            beq.s   .ts1
            move.w  d1,d4
            bsr     actor_rec
            cmp.w   A_TYPE(a0),d2
            bne.s   .no
.ts1        move.w  d1,d0
            bsr     on_screen
            bne.s   .yes
            addq.w  #1,d1
            bra.s   .l
.no         moveq   #0,d0
            bra.s   .o
.yes        moveq   #1,d0
.o          movem.l (sp)+,d2/d4/a0
            tst.w   d0
            rts

; Makes v_ptm: a bit for every actor whose box touches the player's now - both shown,
; neither safe, exactly as touch_types tests them - so run_rules' 'player touches b'
; rules can say no at once (a game has many of them, and most frames nothing touches
; the player). v_ptok = 1 when made; -1 = not usable (no player, or the player has
; copies), the rules then use touch_types. Keeps all registers. Called by run_rules.
ptouch_mask:
            movem.l d0-d7/a0-a2,-(sp)
            move.w  #-1,v_ptok(a5)
            move.w  H_PLAYER(a4),d6
            bmi     .o
            cmp.w   H_NACT(a4),d6
            bhs     .o
            cmp.w   #MAX_ACT,d6
            bhs     .o
            lea     v_arec(a5),a1
            move.w  d6,d0                   ; the actor after the player a copy of it?
            addq.w  #1,d0
            cmp.w   H_NACT(a4),d0
            bhs.s   .one
            add.w   d0,d0
            add.w   d0,d0
            move.l  0(a1,d0.w),a0
            cmp.w   A_TYPE(a0),d6
            beq     .o
.one        move.w  #1,v_ptok(a5)
            move.l  #0,v_ptm(a5)
            move.w  d6,d5
            lsl.w   #ACTV_SHIFT,d5
            tst.w   v_vis(a5,d5.w)          ; the player hidden or safe: nothing touches it
            beq     .o
            tst.w   v_safe(a5,d5.w)
            bne     .o
            move.w  d5,a2                   ; a2 = the player's offset (skipped below)
            move.w  d6,d0
            add.w   d0,d0
            add.w   d0,d0
            move.l  0(a1,d0.w),a0
            move.w  v_ax(a5,d5.w),d0        ; the player's box: d0..d1 across, d2..d3 down
            move.w  d0,d1
            add.w   A_BX0(a0),d0
            add.w   A_BX1(a0),d1
            move.w  v_ay(a5,d5.w),d2
            move.w  d2,d3
            add.w   A_BY0(a0),d2
            add.w   A_BY1(a0),d3
            moveq   #0,d4                   ; d4 = the bits
            moveq   #0,d7                   ; d7 = actor, d5 = its offset
            moveq   #0,d5
.l          cmp.w   H_NACT(a4),d7
            bhs.s   .e
            cmp.w   #MAX_ACT,d7
            bhs.s   .e
            move.l  (a1)+,a0
            cmp.w   a2,d5
            beq.s   .n
            tst.w   v_vis(a5,d5.w)
            beq.s   .n
            tst.w   v_safe(a5,d5.w)
            bne.s   .n
            move.w  v_ax(a5,d5.w),d6
            add.w   A_BX0(a0),d6            ; its left past the player's right?
            cmp.w   d1,d6
            bgt.s   .n
            sub.w   A_BX0(a0),d6
            add.w   A_BX1(a0),d6            ; its right before the player's left?
            cmp.w   d0,d6
            blt.s   .n
            move.w  v_ay(a5,d5.w),d6
            add.w   A_BY0(a0),d6
            cmp.w   d3,d6
            bgt.s   .n
            sub.w   A_BY0(a0),d6
            add.w   A_BY1(a0),d6
            cmp.w   d2,d6
            blt.s   .n
            bset    d7,d4
.n          addq.w  #1,d7
            add.w   #1<<ACTV_SHIFT,d5
            bra.s   .l
.e          move.l  d4,v_ptm(a5)
.o          movem.l (sp)+,d0-d7/a0-a2
            rts

; d0 / d1 = types a / b -> Z clear when a copy of a touches a copy of b (b = a: anything
; but itself); the pair goes in v_cta / v_ctb. Both shown, neither safe (as touch_pair).
touch_types:
            movem.l d1-d6/a0-a1,-(sp)
            move.w  d0,d2                   ; d2 = type a, d3 = type b
            move.w  d1,d3
            lea     v_arec(a5),a1
            move.w  d2,d6                   ; d6 = a copy of a
.ia         cmp.w   H_NACT(a4),d6
            bhs     .no
            move.w  d6,d0
            add.w   d0,d0
            add.w   d0,d0
            move.l  0(a1,d0.w),a0
            cmp.w   d2,d6                   ; the actor named, then its copies
            beq.s   .ia1
            cmp.w   A_TYPE(a0),d2
            bne     .no
.ia1        move.w  d6,d5
            lsl.w   #ACTV_SHIFT,d5
            tst.w   v_vis(a5,d5.w)          ; hidden or safe: nothing to test
            beq     .na
            tst.w   v_safe(a5,d5.w)
            bne     .na
            move.w  v_ax(a5,d5.w),d0        ; its box
            move.w  d0,d1
            add.w   A_BX0(a0),d0
            move.w  d0,v_hbx0(a5)
            add.w   A_BX1(a0),d1
            move.w  d1,v_hbx1(a5)
            move.w  v_ay(a5,d5.w),d0
            move.w  d0,d1
            add.w   A_BY0(a0),d0
            move.w  d0,v_hby0(a5)
            add.w   A_BY1(a0),d1
            move.w  d1,v_hby1(a5)
            moveq   #0,d5                   ; anything: every actor
            cmp.w   d2,d3
            beq.s   .ib
            move.w  d3,d5                   ; else the copies of b
.ib         cmp.w   H_NACT(a4),d5
            bhs     .na
            move.w  d5,d0
            add.w   d0,d0
            add.w   d0,d0
            move.l  0(a1,d0.w),a0
            cmp.w   d2,d3
            bne.s   .tb
            cmp.w   d5,d6
            beq     .nb
            bra.s   .tp
.tb         cmp.w   d3,d5
            beq.s   .tp
            cmp.w   A_TYPE(a0),d3
            bne     .na
.tp         move.w  d5,d4
            lsl.w   #ACTV_SHIFT,d4
            tst.w   v_vis(a5,d4.w)
            beq.s   .nb
            tst.w   v_safe(a5,d4.w)
            bne.s   .nb
            move.w  v_ax(a5,d4.w),d0
            move.w  d0,d1
            add.w   A_BX0(a0),d0            ; b's left past a's right?
            cmp.w   v_hbx1(a5),d0
            bgt.s   .nb
            add.w   A_BX1(a0),d1            ; b's right before a's left?
            cmp.w   v_hbx0(a5),d1
            blt.s   .nb
            move.w  v_ay(a5,d4.w),d0
            move.w  d0,d1
            add.w   A_BY0(a0),d0
            cmp.w   v_hby1(a5),d0
            bgt.s   .nb
            add.w   A_BY1(a0),d1
            cmp.w   v_hby0(a5),d1
            bge.s   .yes
.nb         addq.w  #1,d5
            bra     .ib
.na         addq.w  #1,d6
            bra     .ia
.no         moveq   #0,d0
            bra.s   .o
.yes        move.w  d6,v_cta(a5)
            move.w  d5,v_ctb(a5)
            moveq   #1,d0
.o          movem.l (sp)+,d1-d6/a0-a1
            tst.w   d0
            rts

; DO 25: a copy of actor d4 that is not out yet comes out on actor R_VAL - a big one
; breaks into small ones, a hatch lets a fighter out. A flyer starts its pattern there;
; each next one zigzags off the other way. It is gone when it leaves the screen.
act_spawn:  movem.l d0-d7/a0-a2,-(sp)
            cmp.w   H_NACT(a4),d4
            bhs     .out
            bsr     ctx_val
            move.w  d0,d6                   ; d6 = where
            cmp.w   H_NACT(a4),d6
            bhs     .out
            bsr     free_copy
            beq     .out
            move.w  d4,d5
            lsl.w   #ACTV_SHIFT,d5
            bsr     actor_rec
            move.l  a0,a2                   ; a2 = the one that comes out
            move.w  A_PAT(a2),v_pat(a5,d5.w)
            move.w  A_ENTER(a2),v_edge(a5,d5.w)
            move.w  d6,d4
            bsr     actor_rec               ; a0 = where it comes out
            lsl.w   #ACTV_SHIFT,d6
            move.w  A_BX0(a0),d0            ; centred on it
            add.w   A_BX1(a0),d0
            sub.w   A_BX0(a2),d0
            sub.w   A_BX1(a2),d0
            asr.w   #1,d0
            add.w   v_ax(a5,d6.w),d0
            move.w  A_BY0(a0),d1
            add.w   A_BY1(a0),d1
            sub.w   A_BY0(a2),d1
            sub.w   A_BY1(a2),d1
            asr.w   #1,d1
            add.w   v_ay(a5,d6.w),d1
            bsr     come_out
            eor.w   #1,v_spalt(a5)
            move.w  v_spalt(a5),v_dx(a5,d5.w)
.out        movem.l (sp)+,d0-d7/a0-a2
            rts

; an actor that fires by itself (A_FIRE; d5 / d7 / a2): every A_FRATE frames, give or take,
; while it is on the screen, a volley of its shot (A_FPAT)
foe_fire:   movem.l d0-d7/a0-a3,-(sp)
            tst.w   v_vis(a5,d5.w)
            beq     .out
            tst.w   v_ftmr(a5,d5.w)
            beq.s   .go
            subq.w  #1,v_ftmr(a5,d5.w)
            bra     .out
.go         move.w  d7,d0
            bsr     on_screen
            beq     .out
            bsr     rand                    ; next volley in A_FRATE + 0..15 frames
            and.w   #15,d0
            add.w   A_FRATE(a2),d0
            move.w  d0,v_ftmr(a5,d5.w)
            move.w  A_FIRE(a2),d3           ; d3 = the shot
            cmp.w   H_NACT(a4),d3
            bhs     .out
            move.w  d7,d6                   ; d6 / d7 / a1 = the shooter
            move.w  d5,d7
            move.l  a2,a1
            move.w  d3,d4
            bsr     actor_rec               ; a0 = the shot's record
            move.w  A_FPAT(a1),d0           ; the volley (A_FPAT): shoot_one gets d2 = 0
            beq.s   .own                    ; (no side offset), d4 = -1 / 0 / 1 (veer)
            cmp.w   #3,d0
            beq.s   .ring
            cmp.w   #4,d0
            beq.s   .fan
            bsr     aim_player              ; 1 / 2: at the player
            beq     .out
            moveq   #0,d2
            moveq   #0,d4
            bsr     shoot_one
            cmp.w   #2,A_FPAT(a1)           ; 2: two more, veering either side
            bne     .out
            moveq   #-1,d4
            bsr     shoot_one
            moveq   #1,d4
            bsr     shoot_one
            bra.s   .out
.own        bsr     shot_aim
            bra.s   .one
.fan        bsr     shot_aim
            moveq   #0,d2
            moveq   #-1,d4
            bsr     shoot_one
            moveq   #1,d4
            bsr     shoot_one
.one        moveq   #0,d2
            moveq   #0,d4
            bsr     shoot_one
            bra.s   .out
.ring       move.w  #0,v_aprec(a5)          ; 3: eight shots, one each way (ring8)
            lea     ring8(pc),a3
            moveq   #7,d5
.rl         move.b  (a3)+,d0
            ext.w   d0
            move.w  d0,v_aimx(a5)
            move.b  (a3)+,d0
            ext.w   d0
            move.w  d0,v_aimy(a5)
            moveq   #0,d2
            moveq   #0,d4
            bsr     shoot_one
            dbf     d5,.rl
.out        movem.l (sp)+,d0-d7/a0-a3
            rts

; a ring of 8 shots (volley 3): (x, y) direction pairs, -1 / 0 / 1, starting up and
; going round clockwise
ring8:      dc.b    0,-1,1,-1,1,0,1,1,0,1,-1,1,-1,0,-1,-1

; a shot d3 aimed straight at the player from the shooter (a1 / d7): v_avx / v_avy at
; the shot's speed, v_aprec = 1. Z set: no player
aim_player: movem.l d0-d5/a0,-(sp)
            move.w  H_PLAYER(a4),d4
            bmi     .no
            cmp.w   H_NACT(a4),d4
            bhs     .no
            move.w  d3,d5
            lsl.w   #ACTV_SHIFT,d5
            move.w  v_spd(a5,d5.w),d5
            lsl.w   #4,d5                   ; d5 = its speed, 1/16 pixels a frame
            bsr     actor_rec               ; a0 = the player's record
            lsl.w   #ACTV_SHIFT,d4
            move.w  A_BX0(a0),d0            ; player's middle - the shooter's middle
            add.w   A_BX1(a0),d0
            sub.w   A_BX0(a1),d0
            sub.w   A_BX1(a1),d0
            asr.w   #1,d0
            add.w   v_ax(a5,d4.w),d0
            sub.w   v_ax(a5,d7.w),d0
            move.w  A_BY0(a0),d1
            add.w   A_BY1(a0),d1
            sub.w   A_BY0(a1),d1
            sub.w   A_BY1(a1),d1
            asr.w   #1,d1
            add.w   v_ay(a5,d4.w),d1
            sub.w   v_ay(a5,d7.w),d1
            bsr     vec_speed
            move.w  d0,v_avx(a5)
            move.w  d1,v_avy(a5)
            bsr     sign_w
            move.w  d0,v_aimx(a5)
            move.w  d1,d0
            bsr     sign_w
            move.w  d0,v_aimy(a5)
            move.w  #1,v_aprec(a5)
            moveq   #1,d0
            bra.s   .o
.no         moveq   #0,d0
.o          movem.l (sp)+,d0-d5/a0
            rts

; d0 / d1 = a way (pixels), d5 = a speed -> d0 / d1 that way at that speed (octagon length)
vec_speed:  movem.l d2-d4,-(sp)
            move.w  d0,d2
            bpl.s   .a
            neg.w   d2
.a          move.w  d1,d3
            bpl.s   .b
            neg.w   d3
.b          cmp.w   d3,d2                   ; d2 = the longer, d3 = the shorter
            bge.s   .c
            exg     d2,d3
.c          move.w  d3,d4
            add.w   d4,d4
            add.w   d3,d4
            lsr.w   #3,d4
            add.w   d4,d2                   ; length ~ longer + 3/8 shorter
            bne.s   .d
            moveq   #0,d0
            move.w  d5,d1                   ; (right on top of it: down)
            bra.s   .o
.d          muls    d5,d0
            divs    d2,d0
            muls    d5,d1
            divs    d2,d1
.o          movem.l (sp)+,d2-d4
            rts

; a homing missile (d5, a2): every other frame it turns a quarter of the way towards the
; nearest thing it can hit that is on the screen (its hit mask); with nothing there it
; flies on
missile_steer:
            movem.l d0-d7/a0-a1,-(sp)
            btst    #0,v_anim+1(a5)
            bne     .out
            lea     -10(sp),sp              ; (sp) nearest so far, 2 / 4 its way, 6 / 8 this one's
            move.w  #$7fff,(sp)
            move.w  v_pool(a5,d5.w),d0      ; d3 = what it can hit
            moveq   #-1,d3
            cmp.w   #MAX_ACT,d0
            bhs.s   .m
            lsl.w   #2,d0
            lea     v_hitmask(a5),a1
            move.l  0(a1,d0.w),d3
            bne.s   .m
            moveq   #-1,d3
.m          move.w  A_BX0(a2),d6            ; d6 / d7 = its middle
            add.w   A_BX1(a2),d6
            asr.w   #1,d6
            add.w   v_ax(a5,d5.w),d6
            move.w  A_BY0(a2),d7
            add.w   A_BY1(a2),d7
            asr.w   #1,d7
            add.w   v_ay(a5,d5.w),d7
            lea     v_arec(a5),a1
            moveq   #0,d4
.j          tst.l   d3                      ; the actors in its mask, in turn
            beq     .pick
            lsr.l   #1,d3
            bcc     .n
            cmp.w   H_NACT(a4),d4
            bhs     .pick
            cmp.w   H_PLAYER(a4),d4
            beq     .n
            move.w  d4,d1
            lsl.w   #ACTV_SHIFT,d1
            tst.w   v_vis(a5,d1.w)
            beq     .n
            tst.w   v_safe(a5,d1.w)
            bne     .n
            move.w  d4,d0
            add.w   d0,d0
            add.w   d0,d0
            move.l  0(a1,d0.w),a0
            move.w  A_ROLE(a0),d0
            cmp.w   #ROLE_SHOT,d0
            beq     .n
            cmp.w   #ROLE_OPT,d0
            beq     .n
            cmp.w   #ROLE_FX,d0
            beq     .n
            tst.w   A_OFF(a0)
            bne     .n
            move.w  A_BX0(a0),d0            ; its middle, on the screen?
            add.w   A_BX1(a0),d0
            asr.w   #1,d0
            add.w   v_ax(a5,d1.w),d0
            bmi     .n
            cmp.w   v_pw(a5),d0
            bge     .n
            move.w  A_BY0(a0),d2
            add.w   A_BY1(a0),d2
            asr.w   #1,d2
            add.w   v_ay(a5,d1.w),d2
            cmp.w   v_hudlines(a5),d2
            blt     .n
            cmp.w   #256,d2
            bge     .n
            sub.w   d6,d0                   ; its way to that one's middle
            sub.w   d7,d2
            move.w  d0,6(sp)
            move.w  d2,8(sp)
            tst.w   d0
            bpl.s   .a1
            neg.w   d0
.a1         tst.w   d2
            bpl.s   .a2
            neg.w   d2
.a2         add.w   d2,d0
            cmp.w   (sp),d0
            bge.s   .n
            move.w  d0,(sp)
            move.w  6(sp),2(sp)
            move.w  8(sp),4(sp)
.n          addq.w  #1,d4
            bra     .j
.pick       cmp.w   #$7fff,(sp)
            beq.s   .done
            move.w  2(sp),d0
            move.w  4(sp),d1
            move.w  d5,d7
            move.w  v_spd(a5,d7.w),d5
            lsl.w   #4,d5
            bsr     vec_speed
            sub.w   v_tvx(a5,d7.w),d0       ; a quarter of the way round
            asr.w   #2,d0
            add.w   d0,v_tvx(a5,d7.w)
            sub.w   v_tvy(a5,d7.w),d1
            asr.w   #2,d1
            add.w   d1,v_tvy(a5,d7.w)
.done       lea     10(sp),sp
.out        movem.l (sp)+,d0-d7/a0-a1
            rts

; DO 21: the player drops what it carries (it falls, harmless)
act_drop:   move.w  v_carry(a5),d0
            bmi     act_none
            move.w  #-1,v_carry(a5)
            lsl.w   #ACTV_SHIFT,d0
            move.w  #2,v_thr(a5,d0.w)
            move.w  #0,v_tvx(a5,d0.w)
            move.w  #0,v_vy(a5,d0.w)
            move.w  #0,v_gnd(a5,d0.w)
            rts

; ============================================================================
;  pick up and throw: the player touches an actor with 'can be carried' and
;  presses fire to pick it up (it rides on its head); fire again throws it the
;  way the player faces, in an arc. Each press is used up (v_fwait).
; ============================================================================
carry_tick:
            movem.l d0-d7/a0-a2,-(sp)
            move.w  #-1,v_picked(a5)
            tst.w   v_fwait(a5)             ; fire used for a pick-up / throw: ignored until let go
            beq.s   .fw
            bsr     fire_down               ; the button or a fire key itself (tool_menu may have masked v_joy already)
            bne.s   .fm
            move.w  #0,v_fwait(a5)
            bra.s   .fw
.fm         and.w   #$ffef,v_joy(a5)
.fw         move.w  H_PLAYER(a4),d7
            bmi     .out
            cmp.w   H_NACT(a4),d7
            bhs     .out
            move.w  d7,d5
            lsl.w   #ACTV_SHIFT,d5
            tst.w   v_vis(a5,d5.w)
            beq     .out
            move.w  v_joy(a5),d0            ; fire just pressed?
            btst    #4,d0
            beq     .out
            move.w  v_joyprev(a5),d0
            btst    #4,d0
            bne     .out
            tst.w   v_carry(a5)
            bpl.s   .throw
            moveq   #0,d6                   ; pick up the first carriable actor it touches
.pk         cmp.w   H_NACT(a4),d6
            bge     .out
            cmp.w   #MAX_ACT,d6
            bge     .out
            cmp.w   d7,d6
            beq.s   .pn
            move.w  d6,d4
            bsr     actor_rec
            btst    #0,A_CARRY+1(a0)
            beq.s   .pn
            tst.w   A_OFF(a0)
            bne.s   .pn
            move.w  d6,d1
            lsl.w   #ACTV_SHIFT,d1
            tst.w   v_thr(a5,d1.w)          ; not while it flies
            bne.s   .pn
            move.w  d7,d0
            move.w  d6,d1
            bsr     overlap_pair
            beq.s   .pn
            move.w  d6,v_carry(a5)
            move.w  d6,v_picked(a5)
            bra.s   .used
.pn         addq.w  #1,d6
            bra.s   .pk
.throw      move.w  v_carry(a5),d1
            lsl.w   #ACTV_SHIFT,d1
            move.w  #1,v_thr(a5,d1.w)
            moveq   #THROW_VX,d0
            tst.w   v_face(a5,d5.w)
            beq.s   .tr
            neg.w   d0
.tr         move.w  d0,v_tvx(a5,d1.w)
            move.w  #-THROW_VY,v_vy(a5,d1.w)
            move.w  #0,v_ysub(a5,d1.w)
            move.w  #0,v_gnd(a5,d1.w)
            move.w  #-1,v_carry(a5)
.used       move.w  #1,v_fwait(a5)          ; this press is used up
            and.w   #$ffef,v_joy(a5)
.out        movem.l (sp)+,d0-d7/a0-a2
            rts

; the carried actor: its box centred over the player's, standing on its head
carry_follow:
            movem.l d0-d7/a0-a2,-(sp)
            move.w  v_carry(a5),d6
            bmi     .out
            move.w  H_PLAYER(a4),d4
            bmi.s   .drop
            move.w  d6,d1
            lsl.w   #ACTV_SHIFT,d1
            tst.w   v_vis(a5,d1.w)          ; hidden by a rule: no longer carried
            beq.s   .drop
            bsr     actor_rec               ; a0 = the player's record
            move.l  a0,a1
            move.w  d4,d5
            lsl.w   #ACTV_SHIFT,d5
            move.w  d6,d4
            bsr     actor_rec               ; a0 = the carried actor's
            move.w  A_BX0(a1),d0            ; x: centre on centre
            add.w   A_BX1(a1),d0
            sub.w   A_BX0(a0),d0
            sub.w   A_BX1(a0),d0
            asr.w   #1,d0
            add.w   v_ax(a5,d5.w),d0
            bpl.s   .x0
            moveq   #0,d0
.x0         cmp.w   A_XMAX(a0),d0
            ble.s   .x1
            move.w  A_XMAX(a0),d0
.x1         move.w  d0,v_ax(a5,d1.w)
            move.w  v_ay(a5,d5.w),d0        ; y: its feet on the player's head
            add.w   A_BY0(a1),d0
            sub.w   A_BY1(a0),d0
            subq.w  #1,d0
            bpl.s   .y0
            moveq   #0,d0
.y0         move.w  d0,v_ay(a5,d1.w)
            move.w  #0,v_vy(a5,d1.w)
            move.w  #0,v_ysub(a5,d1.w)
            move.w  v_face(a5,d5.w),v_face(a5,d1.w)
            bra.s   .out
.drop       move.w  #-1,v_carry(a5)
.out        movem.l (sp)+,d0-d7/a0-a2
            rts

; the thrown actor d7 (d5, a2): note the first actor it hits (not the player),
; then it is spent and drops
throw_hits:
            movem.l d0-d6/a0,-(sp)
            moveq   #0,d6
.j          cmp.w   H_NACT(a4),d6
            bge.s   .out
            cmp.w   #MAX_ACT,d6
            bge.s   .out
            cmp.w   d7,d6
            beq.s   .n
            cmp.w   H_PLAYER(a4),d6
            beq.s   .n
            move.w  d6,d4
            bsr     actor_rec
            tst.w   A_OFF(a0)
            bne.s   .n
            move.w  d7,d0
            move.w  d6,d1
            bsr     overlap_pair
            beq.s   .n
            move.w  v_hitn(a5),d0
            cmp.w   #HIT_MAX,d0
            bge.s   .sp
            lea     v_hits(a5),a0
            add.w   d0,d0
            move.b  d7,0(a0,d0.w)
            move.b  d6,1(a0,d0.w)
            addq.w  #1,v_hitn(a5)
.sp         move.w  #2,v_thr(a5,d5.w)
            move.w  #0,v_tvx(a5,d5.w)
            bra.s   .out
.n          addq.w  #1,d6
            bra.s   .j
.out        movem.l (sp)+,d0-d6/a0
            rts

; the shot d7 (d5, a2): the first actor it hits - not the one that fired it, not another
; shot, not one that is safe - goes in v_hits as (the actor the Shoot rule named, it).
; Z clear when it hit something. Only the actors in its hit mask are looked at: the
; boxes first, the rest only when they overlap.
shot_hits:
            movem.l d1-d6/a0-a1,-(sp)
            move.w  v_pool(a5,d5.w),d0      ; d3 = what this shot stops at (v_hitmask)
            moveq   #-1,d3
            cmp.w   #MAX_ACT,d0
            bhs.s   .m
            lsl.w   #2,d0
            lea     v_hitmask(a5),a1
            move.l  0(a1,d0.w),d3
            bne.s   .m
            moveq   #-1,d3                  ; no rule for it: anything
.m          move.w  v_ax(a5,d5.w),d0        ; the shot's box
            move.w  d0,d1
            add.w   A_BX0(a2),d0
            move.w  d0,v_hbx0(a5)
            add.w   A_BX1(a2),d1
            move.w  d1,v_hbx1(a5)
            move.w  v_ay(a5,d5.w),d0
            move.w  d0,d1
            add.w   A_BY0(a2),d0
            move.w  d0,v_hby0(a5)
            add.w   A_BY1(a2),d1
            move.w  d1,v_hby1(a5)
            lea     v_arec(a5),a1
            and.l   v_vismask(a5),d3        ; only actors that are shown
            moveq   #0,d6
.j          tst.l   d3
            beq     .none
            tst.b   d3                      ; none of the next 8: past them at once
            bne.s   .bit
            lsr.l   #8,d3
            addq.w  #8,d6
            bra.s   .j
.bit        lsr.l   #1,d3
            bcc     .n
            move.w  d6,d1
            lsl.w   #ACTV_SHIFT,d1          ; d1 = its offset
            tst.w   v_vis(a5,d1.w)          ; (hidden since move_actors began)
            beq     .n
            move.w  d6,d0
            add.w   d0,d0
            add.w   d0,d0
            move.l  0(a1,d0.w),a0           ; a0 = its record
            move.w  v_ax(a5,d1.w),d2        ; its left past the shot's right?
            move.w  d2,d4
            add.w   A_BX0(a0),d2
            cmp.w   v_hbx1(a5),d2
            bgt     .n
            add.w   A_BX1(a0),d4            ; its right before the shot's left?
            cmp.w   v_hbx0(a5),d4
            blt     .n
            move.w  v_ay(a5,d1.w),d2
            move.w  d2,d4
            add.w   A_BY0(a0),d2
            cmp.w   v_hby1(a5),d2
            bgt     .n
            add.w   A_BY1(a0),d4
            cmp.w   v_hby0(a5),d4
            blt     .n
            cmp.w   d7,d6                   ; they overlap: is it something it can hit?
            beq     .n
            cmp.w   v_owner(a5,d5.w),d6
            beq     .n
            tst.w   v_safe(a5,d1.w)
            bne     .n
            move.w  A_ROLE(a0),d0
            cmp.w   #ROLE_SHOT,d0           ; shots pass each other by, and options and effects
            beq     .n
            cmp.w   #ROLE_OPT,d0
            beq     .n
            cmp.w   #ROLE_FX,d0
            beq     .n
            cmp.w   H_PLAYER(a4),d6         ; an option's shots pass the player by
            bne.s   .lv
            move.w  v_owner(a5,d5.w),d4
            move.l  a0,-(sp)
            bsr     actor_rec
            cmp.w   #ROLE_OPT,A_ROLE(a0)
            move.l  (sp)+,a0
            beq.s   .n
.lv         tst.w   A_OFF(a0)
            bne.s   .n
            subq.w  #1,v_hp(a5,d1.w)        ; a tough one: each hit but the last only flashes it
            ble.s   .down
            move.w  #HIT_FLASH,v_hitf(a5,d1.w)
            bra.s   .hit
.down       move.w  A_HP(a0),d0             ; worn down: ready for the next time, and WHEN 11
            bne.s   .hp
            moveq   #1,d0
.hp         move.w  d0,v_hp(a5,d1.w)
            move.w  #0,v_hitf(a5,d1.w)
            move.w  v_hitn(a5),d0
            cmp.w   #HIT_MAX,d0
            bge.s   .hit
            lea     v_hits(a5),a0
            add.w   d0,d0
            move.b  v_pool+1(a5,d5.w),0(a0,d0.w)
            move.b  d6,1(a0,d0.w)
            addq.w  #1,v_hitn(a5)
.hit        moveq   #1,d0
            bra.s   .out
.n          addq.w  #1,d6
            bra     .j
.none       moveq   #0,d0
.out        movem.l (sp)+,d1-d6/a0-a1
            tst.w   d0
            rts

; d0.w -> -1, 0 or 1
sign_w:     tst.w   d0
            beq.s   .r
            bmi.s   .m
            moveq   #1,d0
            rts
.m          moveq   #-1,d0
.r          rts

; DO 22: fire the shot d4 (d5) from actor R_VAL. When it is already flying the next
; actor after it that is a shot (role 9) goes instead, so a few shots in a row make
; rapid fire. It starts on the shooter's middle and flies its aim (A_UP) at its speed.
; The player fires a volley as wide as its firepower (v_power), and each of its
; options fires one more shot the same way.
act_shoot:
            movem.l d0-d7/a0-a2,-(sp)
            move.w  d4,d3                   ; d3 = the shot the rule names
            cmp.w   H_NACT(a4),d3
            bhs     .out
            bsr     ctx_val
            move.w  d0,d6                   ; d6 = the shooter
            cmp.w   H_NACT(a4),d6
            bhs     .out
            move.w  d6,d0                   ; shown, on this level and on the screen
            bsr     on_screen
            beq     .out
            move.w  d6,d7
            lsl.w   #ACTV_SHIFT,d7          ; d7 = its offset
            move.w  d6,d4
            bsr     actor_rec
            move.l  a0,a1                   ; a1 = the shooter's record
            move.w  d3,d4
            bsr     actor_rec               ; a0 = the named shot's record
            bsr     shot_aim                ; -> v_aimx / v_aimy
            lea     vol_tab(pc),a2          ; the volley: one shot, or the player's firepower
            moveq   #0,d0
            cmp.w   H_PLAYER(a4),d6
            bne.s   .v0
            move.w  v_power(a5),d0
            cmp.w   #6,A_UP(a0)             ; homing missiles: as many as it has picked up
            bne.s   .v1
            move.w  v_miss(a5),d0
            beq     .out
            addq.w  #3,d0
.v1         add.w   d0,d0
.v0         move.w  0(a2,d0.w),d0
            lea     0(a2,d0.w),a2
.vol        move.b  (a2)+,d2                ; side offset
            cmp.b   #$7f,d2
            beq.s   .opts
            ext.w   d2
            move.b  (a2)+,d4                ; spread
            ext.w   d4
            bsr     shoot_one
            beq.s   .out                    ; no shot free
            bra.s   .vol
.opts       cmp.w   H_PLAYER(a4),d6         ; the player's options fire too (not missiles)
            bne.s   .out
            cmp.w   #6,A_UP(a0)
            beq.s   .out
            moveq   #0,d5
.ol         cmp.w   H_NACT(a4),d5
            bge.s   .out
            move.w  d5,d4
            bsr     actor_rec
            cmp.w   #ROLE_OPT,A_ROLE(a0)
            bne.s   .on
            move.w  d5,d0
            bsr     on_screen
            beq.s   .on
            move.w  d5,d6
            move.w  d5,d7
            lsl.w   #ACTV_SHIFT,d7
            move.l  a0,a1
            moveq   #0,d2
            moveq   #0,d4
            bsr     shoot_one
            beq.s   .out
.on         addq.w  #1,d5
            bra.s   .ol
.out        movem.l (sp)+,d0-d7/a0-a2
            rts

; the player's volleys (v_power 0..3): pairs of (pixels to the side, spread), $7f ends
vol_tab:    dc.w    vol_1-vol_tab,vol_2-vol_tab,vol_3-vol_tab,vol_4-vol_tab,vol_m1-vol_tab,vol_m2-vol_tab
vol_1:      dc.b    0,0,$7f                 ; firepower 0: one shot straight on
vol_2:      dc.b    -6,0,6,0,$7f            ; 1: two side by side, 6 pixels either side
vol_3:      dc.b    0,0,0,-1,0,1,$7f        ; 2: three from the middle, spread -1 / 0 / +1
vol_4:      dc.b    -6,0,6,0,0,-1,0,1,$7f   ; 3: the two side by side + two spread
vol_m1:     dc.b    0,0,$7f                 ; homing missiles: one
vol_m2:     dc.b    -10,0,10,0,$7f          ; two, 10 pixels either side
            even

; the way a volley flies (a0 = the named shot, a1 / d6 / d7 = the shooter) -> v_aimx /
; v_aimy, each -1, 0 or 1: the shot's aim (A_UP) - 1 up, 2 down, 3 left, 4 right,
; 5 at the player (8 directions), 0 the way the shooter goes (the player: the
; joystick, else the way it last moved; a platform player: the way it faces)
shot_aim:   movem.l d0-d4/a0,-(sp)
            move.w  #0,v_aprec(a5)
            move.w  A_UP(a0),d2
            cmp.w   #6,d2                   ; 6: a missile sets off the way the screen scrolls
            bne.s   .n6
            moveq   #0,d0
            moveq   #-1,d1                  ; (up when it does not)
            move.w  v_scr(a5),d2
            cmp.w   #2,d2
            bne.s   .s3
            moveq   #1,d0
            moveq   #0,d1
.s3         cmp.w   #3,d2
            bne.s   .s4
            moveq   #1,d1
.s4         cmp.w   #4,d2
            bne     .go
            moveq   #-1,d0
            moveq   #0,d1
            bra     .go
.n6         moveq   #0,d0
            moveq   #-1,d1
            cmp.w   #1,d2
            beq     .go                     ; up
            moveq   #1,d1
            cmp.w   #2,d2
            beq     .go                     ; down
            moveq   #0,d1
            moveq   #-1,d0
            cmp.w   #3,d2
            beq     .go                     ; left
            moveq   #1,d0
            cmp.w   #4,d2
            beq     .go                     ; right
            cmp.w   #5,d2
            beq.s   .atp
            cmp.w   #6,A_ROLE(a1)           ; 0: a platform player shoots the way it faces
            bne.s   .joy
            moveq   #1,d0
            tst.w   v_face(a5,d7.w)
            beq     .go
            moveq   #-1,d0
            bra     .go
.joy        cmp.w   H_PLAYER(a4),d6         ; the player: the way the stick points
            bne.s   .last
            move.w  v_joy(a5),d2
            moveq   #0,d0
            moveq   #0,d1
            btst    #0,d2
            beq.s   .j1
            moveq   #-1,d1
.j1         btst    #1,d2
            beq.s   .j2
            moveq   #1,d1
.j2         btst    #2,d2
            beq.s   .j3
            moveq   #-1,d0
.j3         btst    #3,d2
            beq.s   .j4
            moveq   #1,d0
.j4         move.w  d0,d2
            or.w    d1,d2
            bne     .go
.last       move.w  v_mdx(a5,d7.w),d0       ; else the way it last moved
            move.w  v_mdy(a5,d7.w),d1
            move.w  d0,d2
            or.w    d1,d2
            bne     .go
            moveq   #-1,d1                  ; (never moved: up)
            bra     .go
.atp        move.w  H_PLAYER(a4),d4         ; 5: at the player, in one of 8 directions
            bmi.s   .last
            bsr     actor_rec               ; a0 = the player's record
            lsl.w   #ACTV_SHIFT,d4
            move.w  A_BX0(a0),d0            ; player's middle - the shooter's middle
            add.w   A_BX1(a0),d0
            sub.w   A_BX0(a1),d0
            sub.w   A_BX1(a1),d0
            asr.w   #1,d0
            add.w   v_ax(a5,d4.w),d0
            sub.w   v_ax(a5,d7.w),d0
            move.w  A_BY0(a0),d1
            add.w   A_BY1(a0),d1
            sub.w   A_BY0(a1),d1
            sub.w   A_BY1(a1),d1
            asr.w   #1,d1
            add.w   v_ay(a5,d4.w),d1
            sub.w   v_ay(a5,d7.w),d1
            move.w  d0,d2                   ; d2 / d4 = how far across / down
            bpl.s   .ax
            neg.w   d2
.ax         move.w  d1,d4
            bpl.s   .ay
            neg.w   d4
.ay         add.w   d2,d2                   ; across only when it is more than half the way down
            cmp.w   d4,d2
            bgt.s   .sx
            moveq   #0,d0
.sx         lsr.w   #1,d2
            add.w   d4,d4                   ; down only when it is more than half the way across
            cmp.w   d2,d4
            bgt.s   .sy
            moveq   #0,d1
.sy         bsr     sign_w
            exg     d0,d1
            bsr     sign_w
            exg     d0,d1
            move.w  d0,d2
            or.w    d1,d2
            bne.s   .go
            moveq   #1,d1                   ; (right on top of it: down)
.go         move.w  d0,v_aimx(a5)
            move.w  d1,v_aimy(a5)
            movem.l (sp)+,d0-d4/a0
            rts

; one shot of a volley: d3 = the shot named, d6 / d7 / a1 = the shooter, d2 = pixels to
; the side of the aim it starts, d4 = -1 / 0 / 1 it veers that way. Z set: no shot free
shoot_one:  movem.l d0-d7/a0-a2,-(sp)
            move.w  d2,v_vside(a5)
            move.w  d4,v_vspr(a5)
            move.w  d3,d4                   ; a free shot: the one named, or a shot after it
.find       cmp.w   H_NACT(a4),d4
            bhs     .none
            cmp.w   #MAX_ACT,d4
            bhs     .none
            cmp.w   d6,d4
            beq     .none
            bsr     actor_rec               ; a0 = its record
            cmp.w   d3,d4
            beq.s   .head
            cmp.w   A_TYPE(a0),d3           ; its copies
            bne     .none
.head       move.w  d4,d5
            lsl.w   #ACTV_SHIFT,d5
            tst.w   v_thr(a5,d5.w)          ; flying (or thrown)
            bne.s   .nx
            cmp.w   v_carry(a5),d4
            beq.s   .nx
            tst.w   A_OFF(a0)               ; on this level
            beq.s   .free
.nx         addq.w  #1,d4
            bra.s   .find

.free       move.w  A_BX0(a1),d0            ; its box centred on the shooter's
            add.w   A_BX1(a1),d0
            sub.w   A_BX0(a0),d0
            sub.w   A_BX1(a0),d0
            asr.w   #1,d0
            add.w   v_ax(a5,d7.w),d0
            move.w  A_BY0(a1),d1
            add.w   A_BY1(a1),d1
            sub.w   A_BY0(a0),d1
            sub.w   A_BY1(a0),d1
            asr.w   #1,d1
            add.w   v_ay(a5,d7.w),d1
            move.w  v_aimy(a5),d2           ; moved to the side: (-aim y, aim x) x pixels
            neg.w   d2
            muls    v_vside(a5),d2
            add.w   d2,d0
            move.w  v_aimx(a5),d2
            muls    v_vside(a5),d2
            add.w   d2,d1
            tst.w   v_tmode(a5)
            bne.s   .pos
            tst.w   d0                      ; one screen: it starts on it
            bpl.s   .x0
            moveq   #0,d0
.x0         cmp.w   A_XMAX(a0),d0
            ble.s   .x1
            move.w  A_XMAX(a0),d0
.x1         tst.w   d1
            bpl.s   .y0
            moveq   #0,d1
.y0         cmp.w   A_YMAX(a0),d1
            ble.s   .pos
            move.w  A_YMAX(a0),d1
.pos        move.w  d0,v_ax(a5,d5.w)
            move.w  d1,v_ay(a5,d5.w)
            move.w  d0,v_px(a5,d5.w)
            move.w  d1,v_py(a5,d5.w)
            move.w  d0,v_ox(a5,d5.w)
            move.w  d1,v_oy(a5,d5.w)

            tst.w   v_aprec(a5)             ; a worked-out way (aimed at the player)
            bne.s   .prec
            move.w  v_aimx(a5),d0           ; aim x speed, a bit less on the diagonals
            move.w  v_aimy(a5),d1
            move.w  v_spd(a5,d5.w),d2
            tst.w   d0
            beq.s   .sp
            tst.w   d1
            beq.s   .sp
            move.w  d2,d4
            lsr.w   #2,d4
            sub.w   d4,d2
.sp         lsl.w   #4,d2                   ; 1/16 pixels a frame
            muls    d2,d0
            muls    d2,d1
            bra.s   .spr
.prec       move.w  v_avx(a5),d0
            move.w  v_avy(a5),d1
.spr        move.w  d0,d2                   ; spread: half its speed to the side
            move.w  d1,d4
            asr.w   #1,d2
            asr.w   #1,d4
            muls    v_vspr(a5),d2
            muls    v_vspr(a5),d4
            sub.w   d4,d0
            add.w   d2,d1
            move.w  d0,v_tvx(a5,d5.w)
            move.w  d1,v_tvy(a5,d5.w)
            move.w  #0,v_xsub(a5,d5.w)
            move.w  #0,v_ysub(a5,d5.w)
            move.w  #SHOT_FLY,v_thr(a5,d5.w)
            move.w  #1,v_vis(a5,d5.w)
            move.w  #0,v_life(a5,d5.w)
            move.w  #0,v_vy(a5,d5.w)
            move.w  #0,v_gnd(a5,d5.w)
            move.w  d6,v_owner(a5,d5.w)
            move.w  d3,v_pool(a5,d5.w)
            moveq   #1,d0
            bra.s   .out
.none       moveq   #0,d0
.out        tst.w   d0
            movem.l (sp)+,d0-d7/a0-a2
            rts

; d0 / d1 = actors -> Z clear when both are shown and their boxes overlap
overlap_pair:
            movem.l d2-d5/a0-a1,-(sp)
            move.w  d0,d2
            move.w  d1,d3
            move.w  d2,d4
            bsr     actor_rec
            move.l  a0,a1
            move.w  d3,d4
            bsr     actor_rec               ; a1 = record a, a0 = record b
            move.w  d2,d4
            lsl.w   #ACTV_SHIFT,d4
            move.w  d3,d5
            lsl.w   #ACTV_SHIFT,d5
            tst.w   v_vis(a5,d4.w)
            beq     .no
            tst.w   v_vis(a5,d5.w)
            beq     .no
            move.w  v_ax(a5,d4.w),d2        ; a.left > b.right ?
            add.w   A_BX0(a1),d2
            move.w  v_ax(a5,d5.w),d3
            add.w   A_BX1(a0),d3
            cmp.w   d3,d2
            bgt.s   .no
            move.w  v_ax(a5,d5.w),d2        ; b.left > a.right ?
            add.w   A_BX0(a0),d2
            move.w  v_ax(a5,d4.w),d3
            add.w   A_BX1(a1),d3
            cmp.w   d3,d2
            bgt.s   .no
            move.w  v_ay(a5,d4.w),d2        ; a.top > b.bottom ?
            add.w   A_BY0(a1),d2
            move.w  v_ay(a5,d5.w),d3
            add.w   A_BY1(a0),d3
            cmp.w   d3,d2
            bgt.s   .no
            move.w  v_ay(a5,d5.w),d2        ; b.top > a.bottom ?
            add.w   A_BY0(a0),d2
            move.w  v_ay(a5,d4.w),d3
            add.w   A_BY1(a1),d3
            cmp.w   d3,d2
            bgt.s   .no
            moveq   #1,d0
            bra.s   .out
.no         moveq   #0,d0
.out        movem.l (sp)+,d2-d5/a0-a1
            tst.w   d0
            rts

; play song R_VAL from the top / stop the music
act_music:  move.w  #1,v_bossrul(a5)
            move.w  R_VAL(a3),d0
            bra     music_play
; DO 19: stop the music
act_nomusic:
            move.w  #1,v_bossrul(a5)
            bra     music_stop

; DO 15: show target d4 for MOMENT frames (move_actors counts v_life down and hides it)
act_moment: cmp.w   H_NACT(a4),d4
            bhs     act_none
            move.w  #1,v_vis(a5,d5.w)
            move.w  #MOMENT,v_life(a5,d5.w)
            rts

; DO 16: target d4 is safe (nothing touches it, it blinks) for SAFE_TIME frames
act_safe:   cmp.w   H_NACT(a4),d4
            bhs     act_none
            move.w  #SAFE_TIME,v_safe(a5,d5.w)
            rts

; one more towards the level goal; reaching it finishes the level - unless a WHEN 24
; 'the level's goal is reached' rule is on the disk: then v_gdone is set, those rules
; fire (show the exit door) and the counter stops at the goal
act_goal:   move.l  v_game(a5),d0
            beq     act_none
            move.l  d0,a0
            tst.w   G_GOAL(a0)              ; a goal counter at all
            beq     act_none
            bsr     level_goal              ; how many on this level
            move.w  d0,d1
            tst.w   v_gdone(a5)             ; reached already: the rules have it
            bne     act_none
            addq.w  #1,v_goal(a5)
            move.w  #HQ_GOAL,v_hudq(a5)
            bsr     hud_q
            move.w  v_goal(a5),d0
            cmp.w   d1,d0
            blt     act_none
            bsr     goal_rules
            beq.s   .end
            move.w  #1,v_gdone(a5)
            rts
.end        move.w  v_level(a5),d0          ; last level done: congratulations
            cmp.w   G_NLEVELS(a0),d0
            bge     act_win
            bra     level_next

; Z clear when a rule is WHEN 24 'the level's goal is reached' (d0 = 1), else Z set (d0 = 0)
goal_rules: movem.l d6/a3,-(sp)
            move.w  H_NRULE(a4),d6
            beq.s   .no
            move.l  H_RULES(a4),d0
            lea     0(a4,d0.l),a3
            subq.w  #1,d6
.l          cmp.w   #24,R_WHEN(a3)
            beq.s   .yes
            bsr     rule_next
            dbra    d6,.l
.no         moveq   #0,d0
            bra.s   .r
.yes        moveq   #1,d0
.r          movem.l (sp)+,d6/a3             ; (leaves the flags alone)
            rts

; a patrol's limits: d0 where it starts, d2 1 = it starts going left / up, d3 the screen
; limit -> d2 the low end, d3 the high end. A_CARRY byte 0 = the distance / 8 it goes from
; its start the way it starts (0 = edge to edge)
pat_lim:    move.l  d4,-(sp)
            moveq   #0,d4
            move.b  A_CARRY(a2),d4
            beq.s   .all
            lsl.w   #3,d4
            tst.w   d2
            beq.s   .fwd
            move.w  d0,d2                   ; going left / up first: start - distance .. start
            sub.w   d4,d2
            bge.s   .l0
            moveq   #0,d2
.l0         cmp.w   d3,d0
            bgt.s   .r
            move.w  d0,d3
            bra.s   .r
.fwd        move.w  d0,d2                   ; start .. start + distance
            add.w   d4,d0
            cmp.w   d3,d0
            bgt.s   .r
            move.w  d0,d3
            bra.s   .r
.all        moveq   #0,d2
.r          move.l  (sp)+,d4
            rts

; A patrol with CARRY_EASE: d0 = where it is, d2..d3 = its ends, d1 = its speed, a0 = its
; 1/16-pixel remainder (v_ysub / v_xsub). -> d1 = whole pixels to move this frame: full
; speed in the middle half of its way, slowing towards each end (down to a quarter pixel a
; frame), like a swing or a piston on a crank. Changes d1, d4 and the remainder.
ease_step:  movem.l d0/d2-d3,-(sp)
            sub.w   d2,d0                   ; d0 = from the low end
            move.w  d3,d4
            sub.w   d2,d4                   ; d4 = the whole way
            sub.w   d0,d3
            add.w   d2,d3                   ; d3 = to the high end
            cmp.w   d0,d3
            bge.s   .near
            move.w  d3,d0                   ; d0 = to the nearer end
.near       tst.w   d0
            bpl.s   .p
            moveq   #0,d0
.p          lsr.w   #2,d4                   ; a quarter of the way: easing in and out
            bne.s   .r
            moveq   #1,d4
.r          lsl.w   #4,d1                   ; speed in 1/16 pixels
            cmp.w   d4,d0
            bhs.s   .full
            mulu    d0,d1                   ; x distance / quarter way
            divu    d4,d1
.full       cmp.w   #4,d1                   ; at least a quarter pixel a frame
            bhs.s   .m
            moveq   #4,d1
.m          add.w   (a0),d1
            move.w  d1,d4
            and.w   #15,d4
            move.w  d4,(a0)                 ; the fraction left over
            lsr.w   #4,d1
            movem.l (sp)+,d0/d2-d3
            rts

; move_actors, first: where each actor that can be stood on is (v_plx / v_ply),
; v_platm = those shown
plat_save:  move.l  v_platall(a5),d0
            move.l  d0,v_platm(a5)
            beq.s   .r
            movem.l d0-d2/d6,-(sp)
            moveq   #-1,d6
.lp         tst.l   d0
            beq.s   .o
            addq.w  #1,d6
            lsr.l   #1,d0
            bcc.s   .lp
            move.w  d6,d1
            lsl.w   #ACTV_SHIFT,d1
            move.w  v_ax(a5,d1.w),v_plx(a5,d1.w)
            move.w  v_ay(a5,d1.w),v_ply(a5,d1.w)
            tst.w   v_vis(a5,d1.w)
            bne.s   .lp
            move.l  v_platm(a5),d2          ; hidden: nothing stands on it
            bclr    d6,d2
            move.l  d2,v_platm(a5)
            bra.s   .lp
.o          movem.l (sp)+,d0-d2/d6
.r          rts

; after physics: actor d5 (record a2) falling onto the top of an actor that can be stood
; on (where that was at the start of the frame) stands on it; v_onp = it + 1
plat_stand: move.w  #0,v_onp(a5,d5.w)
            move.l  v_platm(a5),d0
            beq     .r0
            tst.w   v_vy(a5,d5.w)           ; going up: through it
            bmi     .r0
            movem.l d0-d7/a0-a1,-(sp)
            move.w  v_ax(a5,d5.w),d1
            move.w  d1,d2
            add.w   A_BX0(a2),d1            ; d1 its left, d2 its right
            add.w   A_BX1(a2),d2
            move.w  v_ay(a5,d5.w),d3
            add.w   A_BY1(a2),d3
            addq.w  #1,d3                   ; d3 its feet
            move.w  v_oy(a5,d5.w),d7
            add.w   A_BY1(a2),d7
            addq.w  #1,d7
            movea.w d7,a1                   ; its feet before falling
            moveq   #-1,d6
.lp         tst.l   d0
            beq.s   .out
            addq.w  #1,d6
            lsr.l   #1,d0
            bcc.s   .lp
            move.w  d6,d4
            lsl.w   #ACTV_SHIFT,d4
            cmp.w   d4,d5                   ; not on itself
            beq.s   .lp
            lea     v_arec(a5),a0
            move.w  d6,d7
            add.w   d7,d7
            add.w   d7,d7
            move.l  0(a0,d7.w),a0
            move.w  v_plx(a5,d4.w),d7
            add.w   A_BX1(a0),d7
            btst    #CARRY_SOLID,A_CARRY+1(a0) ; a solid one: not on its edge pixel (where
            beq.s   .r1                     ; solid_walls stops an actor beside it)
            subq.w  #1,d7
.r1         cmp.w   d7,d1                   ; its left past the platform's right
            bgt     .lp
            move.w  v_plx(a5,d4.w),d7
            add.w   A_BX0(a0),d7
            btst    #CARRY_SOLID,A_CARRY+1(a0)
            beq.s   .l1
            addq.w  #1,d7
.l1         cmp.w   d7,d2                   ; its right before the platform's left
            blt     .lp
            move.w  v_ply(a5,d4.w),d7
            add.w   A_BY0(a0),d7            ; the platform's top
            cmp.w   d7,d3
            blt.s   .lp                     ; still above it
            cmpa.w  d7,a1
            bgt.s   .lp                     ; already below it before falling
            subq.w  #1,d7                   ; stand on it
            sub.w   A_BY1(a2),d7
            move.w  d7,v_ay(a5,d5.w)
            move.w  #0,v_vy(a5,d5.w)
            move.w  #0,v_ysub(a5,d5.w)
            move.w  #1,v_gnd(a5,d5.w)
            addq.w  #1,d6
            move.w  d6,v_onp(a5,d5.w)
.out        movem.l (sp)+,d0-d7/a0-a1
.r0         rts

; after move_actors: each actor standing on one moves as far as it did this frame
; (stopped at the screen edges, and by walls in a tile world)
plat_carry: tst.l   v_platm(a5)
            beq.s   .r
            movem.l d0-d7/a0/a2,-(sp)
            move.w  H_NACT(a4),d6
            moveq   #0,d7
.lp         move.w  d7,d5
            lsl.w   #ACTV_SHIFT,d5
            move.w  v_onp(a5,d5.w),d4
            beq.s   .nx
            subq.w  #1,d4
            lsl.w   #ACTV_SHIFT,d4
            move.w  v_ay(a5,d4.w),d1
            sub.w   v_ply(a5,d4.w),d1
            add.w   d1,v_ay(a5,d5.w)        ; up / down with it
            move.w  v_ax(a5,d4.w),d0
            sub.w   v_plx(a5,d4.w),d0
            beq.s   .nx
            lea     v_arec(a5),a0
            move.w  d7,d2
            add.w   d2,d2
            add.w   d2,d2
            move.l  0(a0,d2.w),a2
            add.w   v_ax(a5,d5.w),d0
            bpl.s   .x0
            moveq   #0,d0
.x0         cmp.w   A_XMAX(a2),d0
            ble.s   .x1
            move.w  A_XMAX(a2),d0
.x1         tst.w   v_tmode(a5)
            beq.s   .set
            move.w  v_ay(a5,d5.w),d1        ; a tile world: not into a wall
            bsr     box_solid
            bne.s   .nx
.set        move.w  d0,v_ax(a5,d5.w)
.nx         addq.w  #1,d7
            cmp.w   d6,d7
            blt.s   .lp
            movem.l (sp)+,d0-d7/a0/a2
.r          rts

; God mode's F8, and DO 44 'Go to the next level': the level ends as if its goal were
; met (the last one, or a game with no levels, is won). Leaves the rule and the frame.
level_skip: move.l  v_game(a5),d0
            beq     act_win
            move.l  d0,a0
            move.w  v_level(a5),d0
            cmp.w   G_NLEVELS(a0),d0
            bge     act_win
            bra     level_next

; actor d4 / d5 was moved by a rule (home, random spot, move to, dropped): it stops
; falling, is off any platform and the ground, ends a throw or a shot's flight and is
; no longer carried. Changes nothing else. Called by act_home, act_random,
; act_moveto, item_drop.
stop_fall:  move.w  #0,v_vy(a5,d5.w)
            move.w  #0,v_onp(a5,d5.w)       ; off any platform
            move.w  #0,v_ysub(a5,d5.w)
            move.w  #0,v_gnd(a5,d5.w)
            move.w  #0,v_thr(a5,d5.w)       ; a thrown actor lands where it is sent
            move.w  #0,v_tvx(a5,d5.w)
            cmp.w   v_carry(a5),d4          ; and is no longer carried
            bne.s   .r
            move.w  #-1,v_carry(a5)
.r          rts

; target (d4/d5) goes to the place where actor R_VAL is
act_moveto: cmp.w   H_NACT(a4),d4
            bhs     act_none
            bsr     ctx_val
            cmp.w   H_NACT(a4),d0
            bhs     act_none
            lsl.w   #ACTV_SHIFT,d0
            move.w  v_ax(a5,d0.w),v_ax(a5,d5.w)
            move.w  v_ay(a5,d0.w),d1
            addq.w  #8,d1                   ; 8 pixels below the other's top
            move.w  d1,v_ay(a5,d5.w)
            bsr     stop_fall
            bsr     actor_rec
            cmp.w   #ROLE_FLY,A_ROLE(a0)    ; a flyer carries on from there
            bne     trail_check
            move.l  a0,a2
            bra     fly_rebase

; DO 0: score + R_VAL, at most SCORE_MAX, and the HUD redrawn
act_score:  moveq   #0,d0
            move.w  R_VAL(a3),d0
            add.l   v_score(a5),d0
            cmp.l   #SCORE_MAX,d0
            bls.s   .ok
            move.l  #SCORE_MAX,d0
.ok         move.l  d0,v_score(a5)
            move.w  #HQ_SCORE,v_hudq(a5)    ; only the score changed: just its digits (the
            bra     hud_q                   ; whole HUD cost a busy game a frame)

; DO 1: one life less (never below 0; WHEN 4 'lives run out' rules end the game),
; items lost with a life go, HUD redrawn
act_loselife:
            btst    #1,H_FLAGS+1(a4)        ; God mode: the lives never run out
            bne.s   .z
            tst.w   v_lives(a5)
            beq.s   .z
            subq.w  #1,v_lives(a5)
.z          bsr     items_life              ; items lost with a life
            bsr     health_fill             ; a new life: full health and the whole time limit
            bsr     time_reset
            bra     draw_hud

; DO 13: one more life, at most 9 (the HUD shows one digit)
act_addlife:
            cmp.w   #9,v_lives(a5)
            bhs.s   .z
            addq.w  #1,v_lives(a5)
.z          move.w  #HQ_LIVES,v_hudq(a5)
            bra     hud_q

; DO 2: play sound R_VAL (0..63)
act_sound:  move.w  R_VAL(a3),d0
            and.w   #63,d0
            bra     play_sfx

; DO 3 'Flash': the player blinks a moment (the screen no longer flashes - Bob: not pleasant,
; and blinking a copper sky meant rebuilding the copper list every other frame)
act_flash:  move.w  H_PLAYER(a4),d0
            bmi.s   .r
            cmp.w   H_NACT(a4),d0
            bhs.s   .r
            lsl.w   #ACTV_SHIFT,d0
            move.w  #16,v_hitf(a5,d0.w)
.r          rts

; DO 4: target d4 back to where it was placed (A_X / A_Y); a flyer goes back off
; the screen to fly in again
act_home:   cmp.w   H_NACT(a4),d4
            bhs     act_none
            bsr     stop_fall
            bsr     actor_rec
            cmp.w   #ROLE_FLY,A_ROLE(a0)    ; a flyer: back off the screen, to fly in again
            bne.s   .pl
            move.l  a0,a2
            bra     fly_start
.pl         move.w  A_X(a0),v_ax(a5,d5.w)
            move.w  A_Y(a0),v_ay(a5,d5.w)
            bra     trail_check

; DO 5: target d4 to a random place: x 0..A_XMAX, y 16..A_YMAX (the numbers of a
; 320 x 256 screen; clear of the HUD when actors keep out of it); a flyer comes in again from its edge instead. In a tile world
; (A_XMAX / A_YMAX are the world's) it goes to a random spot in the camera's view
; where its box is clear of solid tiles - 16 tries, and if all are solid it stays.
act_random: cmp.w   H_NACT(a4),d4
            bhs     act_none
            bsr     stop_fall
            bsr     actor_rec
            cmp.w   #ROLE_FLY,A_ROLE(a0)    ; a flyer comes in again from its edge
            bne.s   .any
            move.l  a0,a2
            bra     fly_again
.any        tst.w   v_tmode(a5)
            bne     .tw
            move.w  A_XMAX(a0),d2
            addq.w  #1,d2
            move.w  d4,-(sp)
            moveq   #16,d4                  ; keep clear of the top row
            cmp.w   v_ytop(a5),d4
            bge.s   .t16
            move.w  v_ytop(a5),d4
.t16        move.w  A_YMAX(a0),d3
            add.w   v_ybot(a5),d3
            sub.w   #255,d3
            sub.w   d4,d3
            bgt.s   .sp
            moveq   #1,d3
.sp         bsr     rand
            and.l   #$ffff,d0
            divu    d2,d0
            swap    d0
            move.w  d0,v_ax(a5,d5.w)
            bsr     rand
            and.l   #$ffff,d0
            divu    d3,d0
            swap    d0
            add.w   d4,d0
            move.w  d0,v_ay(a5,d5.w)
            move.w  (sp)+,d4
            bra     trail_check
; tile world: a2 = the record (for box_solid), d6 = tries left, d3 = the x tried
; (d1 and d6 are kept, as the one-screen way keeps d1)
.tw         move.l  a0,a2
            movem.l d1/d6,-(sp)
            moveq   #15,d6
.try        move.w  #320,d2                 ; x places that keep its box in the view
            sub.w   A_BX1(a2),d2
            add.w   A_BX0(a2),d2
            bgt.s   .xn
            moveq   #1,d2
.xn         bsr     rand
            and.l   #$ffff,d0
            divu    d2,d0
            swap    d0
            add.w   v_camx(a5),d0
            sub.w   A_BX0(a2),d0
            bpl.s   .xa
            moveq   #0,d0
.xa         cmp.w   A_XMAX(a2),d0
            ble.s   .xb
            move.w  A_XMAX(a2),d0
.xb         move.w  d0,d3
            move.w  #256,d2                 ; y places: the view is 256 - HUD lines high
            sub.w   v_hudlines(a5),d2
            sub.w   A_BY1(a2),d2
            add.w   A_BY0(a2),d2
            bgt.s   .yn
            moveq   #1,d2
.yn         bsr     rand
            and.l   #$ffff,d0
            divu    d2,d0
            swap    d0
            add.w   v_camy(a5),d0
            sub.w   A_BY0(a2),d0
            bpl.s   .ya
            moveq   #0,d0
.ya         cmp.w   A_YMAX(a2),d0
            ble.s   .yb
            move.w  A_YMAX(a2),d0
.yb         move.w  d0,d1
            move.w  d3,d0
            bsr     box_solid
            beq.s   .free
            dbf     d6,.try
            movem.l (sp)+,d1/d6             ; no clear spot: it stays where it is
            rts
.free       move.w  d0,v_ax(a5,d5.w)
            move.w  d1,v_ay(a5,d5.w)
            movem.l (sp)+,d1/d6
            bra     trail_check

; DO 6: hide target d4. When no copy made the rule fire (v_cta = v_ctb = -1), all
; its copies (the actors right after it with A_TYPE = d4) hide too.
act_hide:   cmp.w   H_NACT(a4),d4
            bhs     act_none
            move.w  #0,v_vis(a5,d5.w)
            cmp.l   #-1,v_cta(a5)           ; no copy made the rule fire: every copy hides
            bne.s   .r                      ; (v_cta and v_ctb both -1)
            movem.l d0-d2/a0,-(sp)
            move.w  d4,d2
            move.w  d4,d1
.l          addq.w  #1,d1
            cmp.w   H_NACT(a4),d1
            bhs.s   .o
            move.w  d1,d4
            bsr     actor_rec
            cmp.w   A_TYPE(a0),d2
            bne.s   .o
            move.w  d1,d0
            lsl.w   #ACTV_SHIFT,d0
            move.w  #0,v_vis(a5,d0.w)
            bra.s   .l
.o          move.w  d2,d4
            movem.l (sp)+,d0-d2/a0
.r          rts

; DO 7: show target d4
act_show:   cmp.w   H_NACT(a4),d4
            bhs     act_none
            move.w  #1,v_vis(a5,d5.w)
            rts

; DO 8: colour 0 becomes palette colour R_VAL (ignored past 1 << depth). With a
; copper sky the whole sky becomes that one colour (build_grad with d1 = $0RGB,
; remembered in v_gradfix), else COLOR00 is set.
act_bgcol:  move.w  R_VAL(a3),d0
            move.w  H_DEPTH(a4),d6
            moveq   #1,d1
            lsl.w   d6,d1
            cmp.w   d1,d0
            bhs     act_none
            move.l  H_PAL(a4),d1
            lea     0(a4,d1.l),a0
            add.w   d0,d0
            add.w   d0,d0
            move.l  0(a0,d0.w),d1
            move.l  d1,v_bg(a5)
            tst.l   H_GRAD(a4)
            beq.s   .plain
            bsr     rgb12                   ; the sky becomes this one colour
            move.w  d4,v_gradfix(a5)
            move.w  d4,d1
            bra     build_grad
.plain      move.l  d1,v_curpal(a5)         ; (a palette fade starts from it)
            moveq   #0,d0
            bra     setcol

; DO 11 / DO 12: target d4's speed one up (at most 8) / one down (at least 1)
act_faster: cmp.w   H_NACT(a4),d4
            bhs     act_none
            cmp.w   #8,v_spd(a5,d5.w)
            bhs.s   .z
            addq.w  #1,v_spd(a5,d5.w)
.z          rts

act_slower: cmp.w   H_NACT(a4),d4           ; (DO 12)
            bhs     act_none
            cmp.w   #1,v_spd(a5,d5.w)
            bls.s   .z
            subq.w  #1,v_spd(a5,d5.w)
.z          rts

; DO 9 game over / DO 10 win: end_screen with the game over / win text
act_over:   move.l  H_TOVER(a4),d0
            lea     0(a4,d0.l),a0
            moveq   #1,d0                   ; screen 1: lose
            bra.s   end_screen
act_win:    move.l  H_TWIN(a4),d0           ; (DO 10)
            lea     0(a4,d0.l),a0
            moveq   #3,d0                   ; screen 3: game complete

; a0 = message, d0 = its screen (1 lose, 3 game complete). Shows the screen's picture
; (scr_open; the message over it when the screen says so) or the message over the
; game, waits for fire, then restarts the game.
end_screen:
            move.l  a0,-(sp)                ; (scroll_off uses a0)
            move.w  d0,-(sp)
            bsr     scroll_off
            bsr     tiles_off
            bsr     music_stop              ; music and effects off
            bsr     hide_sprites
            move.w  (sp)+,d0
            move.l  (sp)+,a0
            bsr     scr_open
            tst.w   d0
            beq     .wait                   ; a picture without the message
            bpl.s   .msg                    ; a picture: the message over it in its colour
            moveq   #0,d0
            move.l  v_bg(a5),d1
            bsr     setcol
.msg        move.l  a0,a1                   ; centre the text
            moveq   #0,d1
.len        tst.b   (a1)+
            beq.s   .lend
            addq.w  #1,d1
            bra.s   .len
.lend       cmp.w   #40,d1
            bls.s   .lok
            moveq   #40,d1
.lok        neg.w   d1
            add.w   #40,d1
            lsr.w   #1,d1
            subq.w  #1,d1                   ; one space of box either side
            moveq   #15,d2
            move.w  H_MSGCOL(a4),d3
            move.w  #1,v_opaque(a5)
            moveq   #' ',d0
            bsr     draw_char
            addq.w  #1,d1
            bsr     draw_text
            move.l  a0,a1
.end        tst.b   (a1)+
            beq.s   .endd
            addq.w  #1,d1
            bra.s   .end
.endd       moveq   #' ',d0
            bsr     draw_char
            move.w  #0,v_opaque(a5)
.wait       bsr     wait_fire
            bsr     scr_close
            btst    #6,H_FLAGS+1(a4)
            beq     game_restart
            bsr     hi_scores
            bra     game_restart

; ----------------------------------------------------------------------------
; High scores (H_FLAGS bit 6, Home page): after the game over / win screen, the best HI_N of
; this session over the plain backdrop, in the message colour on a box of colour 0. They
; live in the engine's variables, which game_restart does not clear, so they last until the
; Amiga is switched off or reset (nothing is written to the disk). A score that gets in
; (not 0; an equal one goes below) enters 3 letters: up / down pick (held: they run),
; left / right move, fire = the next letter, on the last one done. Then fire goes on.
; Called by end_screen; changes everything but a4-a6
; ----------------------------------------------------------------------------
HI_COL      equ 12                          ; the box: 16 columns, rows 9..19
HI_ROW      equ 10                          ; the first score; each two rows on
HI_ASK      equ 22                          ; the line under it
hi_scores:  bsr     restore_backdrop
            move.w  #-1,v_shadow(a5)
            lea     str_hi(pc),a0
            moveq   #40,d2
            bsr     big_text
            moveq   #-1,d7                  ; d7 = the place it gets, -1 = none
            move.l  v_score(a5),d0
            beq.s   .drawn
            lea     v_hitab(a5),a2
            moveq   #0,d1
.find       cmp.l   (a2),d0
            bhi.s   .in
            addq.l  #HI_SIZE,a2
            addq.w  #1,d1
            cmp.w   #HI_N,d1
            blt.s   .find
            bra.s   .drawn
.in         move.w  d1,d7
            lea     v_hitab+HI_SIZE*(HI_N-1)(a5),a1 ; those below it move down one
.down       cmp.l   a2,a1
            beq.s   .put
            move.l  -HI_SIZE(a1),(a1)
            move.l  -HI_SIZE+4(a1),4(a1)
            subq.l  #HI_SIZE,a1
            bra.s   .down
.put        move.l  d0,(a2)
            move.l  v_hiname(a5),d0         ; the last name again: often the same player
            bne.s   .name
            move.l  #'AAA'<<8,d0
.name       move.l  d0,4(a2)
.drawn      bsr     hi_draw
            tst.w   d7
            bmi     .show
            lea     str_hinew(pc),a0
            bsr     hi_ask
            moveq   #0,d6                   ; d6 = the letter being picked
            move.w  #-1,v_dlprev(a5)        ; whatever is held now is not a press
            move.w  #DL_WAIT,v_dlwait(a5)
            move.w  #18,v_hirep(a5)
.mark       moveq   #'^',d0
            bsr     hi_mark
.loop       bsr     dl_input
            moveq   #3,d1                   ; up / down held: again every 5 frames
            and.w   v_joy(a5),d1
            beq.s   .norep
            move.w  d0,d2
            and.w   #3,d2
            bne.s   .norep
            subq.w  #1,v_hirep(a5)
            bne.s   .rep
            move.w  #5,v_hirep(a5)
            or.w    d1,d0
            bra.s   .rep
.norep      move.w  #18,v_hirep(a5)
.rep        moveq   #1,d1
            btst    #0,d0                   ; up: A B C ..
            bne.s   .turn
            moveq   #-1,d1
            btst    #1,d0
            bne.s   .turn
            btst    #4,d0
            bne.s   .fire
            btst    #3,d0
            bne.s   .right
            btst    #2,d0
            beq.s   .loop
            tst.w   d6                      ; left
            beq.s   .loop
            bsr     hi_unmark
            subq.w  #1,d6
            bra.s   .mark
.right      cmp.w   #2,d6
            beq.s   .loop
            bra.s   .next
.fire       cmp.w   #2,d6
            beq.s   .done
.next       bsr     hi_unmark
            addq.w  #1,d6
            bra.s   .mark
.turn       lea     str_hiabc(pc),a0        ; the letter's place in the alphabet, one on (d1)
            move.b  4(a2,d6.w),d2
            moveq   #0,d0
.seek       cmp.b   0(a0,d0.w),d2
            beq.s   .at
            addq.w  #1,d0
            cmp.w   #HI_ABC,d0
            blt.s   .seek
            moveq   #0,d0
.at         add.w   d1,d0
            bpl.s   .lo
            moveq   #HI_ABC-1,d0
.lo         cmp.w   #HI_ABC,d0
            blt.s   .hi
            moveq   #0,d0
.hi         move.b  0(a0,d0.w),d0
            move.b  d0,4(a2,d6.w)
            moveq   #HI_ROW,d2              ; (only the letter: the whole table would blink)
            bsr     hi_put
            bra     .loop
.done       bsr     hi_unmark
            move.l  4(a2),v_hiname(a5)
.show       lea     str_fire(pc),a0
            bsr     hi_ask
            bra     wait_fire

; the box with the table; the place d7 has a '>' before it. Changes d0-d5, a0, a1
hi_draw:    move.w  #1,v_opaque(a5)
            move.w  H_MSGCOL(a4),d3
            moveq   #HI_ROW-1,d2            ; the box
.box        moveq   #HI_COL,d1
.sp         moveq   #' ',d0
            bsr     draw_char
            addq.w  #1,d1
            cmp.w   #HI_COL+16,d1
            blt.s   .sp
            addq.w  #1,d2
            cmp.w   #HI_ROW+2*HI_N,d2
            blt.s   .box
            lea     v_hitab(a5),a1
            moveq   #HI_ROW,d2
            moveq   #0,d5
.row        cmp.w   d7,d5
            bne.s   .no
            moveq   #'>',d0
            moveq   #HI_COL+1,d1
            bsr     draw_char
.no         moveq   #'1',d0
            add.w   d5,d0
            moveq   #HI_COL+2,d1
            bsr     draw_char
            lea     str_hinone(pc),a0
            tst.l   (a1)
            beq.s   .nm
            lea     4(a1),a0
.nm         moveq   #HI_COL+5,d1
            bsr     draw_text
            move.l  (a1),d0
            moveq   #HI_COL+10,d1
            moveq   #5,d4
            bsr     ui_number
            addq.l  #HI_SIZE,a1
            addq.w  #2,d2
            addq.w  #1,d5
            cmp.w   #HI_N,d5
            blt.s   .row
            move.w  #0,v_opaque(a5)
            rts

; the mark under letter d6 of place d7: d0 = '^', or hi_unmark a space. Changes d0-d3
hi_unmark:  moveq   #' ',d0
hi_mark:    moveq   #HI_ROW+1,d2
hi_put:     move.w  #1,v_opaque(a5)         ; (d2 = HI_ROW: the letter itself, d0)
            moveq   #HI_COL+5,d1
            add.w   d6,d1
            add.w   d7,d2
            add.w   d7,d2
            move.w  H_MSGCOL(a4),d3
            bsr     draw_char
            move.w  #0,v_opaque(a5)
            rts

; the line under the table: a0 = its text. Changes d0-d3, a1
hi_ask:     moveq   #0,d1                   ; (the backdrop again first)
            moveq   #HI_ASK,d2
            moveq   #0,d3
.c          moveq   #' ',d0
            bsr     draw_char
            addq.w  #1,d1
            cmp.w   #40,d1
            blt.s   .c
            move.w  #1,v_opaque(a5)
            bsr     centre_text
            move.w  #0,v_opaque(a5)
            rts

; ----------------------------------------------------------------------------
; Title and end screens (version 27, H_SCREENS, SS_* / SE_*).
; scr_open: d0.w = screen (0 title, 1 lose, 2 level complete, 3 game complete).
; With no picture for it: d0 = -1 and nothing changes. Else the part of the sheet
; is copied into the cleared screen buffer, shown on scr_cop with the sheet's
; colours (bitplanes off for the frame it switches, as tiles_on does), its song
; starts, and until scr_close the text routines draw into that buffer in the
; screen's text colour (v_disp / v_work point at it, H_DEPTH = its planes,
; H_MSGCOL = SE_COL - the header words are put back by scr_close). Returns
; d0 = 0, or 1 when the screen's own text goes over it. Keeps the other registers.
; Called by game_restart (title), level_card (level complete), end_screen.
scr_open:   movem.l d1-d7/a0-a3,-(sp)
            move.l  H_SCREENS(a4),d1
            beq     .none
            lea     0(a4,d1.l),a3           ; a3 = the screens block
            cmp.w   #4,d0
            bhs     .none
            lsl.w   #4,d0                   ; x SE_SIZE
            lea     SS_ENT(a3,d0.w),a2      ; a2 = this screen
            btst    #0,SE_FLAGS+1(a2)
            beq     .none
            move.l  SS_BUF(a3),d1           ; clear the buffer
            lea     0(a4,d1.l),a0
            move.w  SS_BUFPL(a3),d7
            mulu    #PLANE_SIZE/4,d7
            subq.l  #1,d7
            moveq   #0,d1
.clr        move.l  d1,(a0)+
            dbf     d7,.clr
            move.l  SS_IMG(a3),d1           ; a0 = the part's top-left in the sheet's plane 0
            lea     0(a4,d1.l),a0
            moveq   #0,d3
            move.w  SE_SY(a2),d3
            mulu    SS_BPR(a3),d3
            moveq   #0,d1
            move.w  SE_SX(a2),d1
            add.l   d1,d3
            add.l   d3,a0
            move.l  SS_BUF(a3),d1           ; a1 = where it goes in the buffer's plane 0
            lea     0(a4,d1.l),a1
            moveq   #0,d3
            move.w  SE_DY(a2),d3
            mulu    #40,d3
            moveq   #0,d1
            move.w  SE_DX(a2),d1
            add.l   d1,d3
            add.l   d3,a1
            moveq   #0,d2
            move.w  SS_BPR(a3),d2
            mulu    SS_H(a3),d2             ; d2 = a sheet plane's bytes
            moveq   #0,d1
            move.w  SS_BPR(a3),d1
            sub.w   SE_WB(a2),d1            ; d1 = sheet bytes to skip at the end of a line
            moveq   #40,d3
            sub.w   SE_WB(a2),d3            ; d3 = buffer bytes to skip
            move.w  SS_DEPTH(a3),d6
            subq.w  #1,d6
.pl         movem.l a0-a1,-(sp)
            move.w  SE_H(a2),d5
            subq.w  #1,d5
.row        move.w  SE_WB(a2),d4
            lsr.w   #1,d4
            subq.w  #1,d4
.w          move.w  (a0)+,(a1)+
            dbf     d4,.w
            add.l   d1,a0
            add.l   d3,a1
            dbf     d5,.row
            movem.l (sp)+,a0-a1
            add.l   d2,a0
            add.l   #PLANE_SIZE,a1
            dbf     d6,.pl
            lea     scr_cop-V-128(a5),a0    ; its copper list: the buffer's planes, no sprites
            move.l  SS_BUF(a3),d0
            add.l   a4,d0
            moveq   #7,d7
.bp         swap    d0
            move.w  d0,2(a0)
            swap    d0
            move.w  d0,6(a0)
            add.l   #PLANE_SIZE,d0
            addq.l  #8,a0
            dbf     d7,.bp
            lea     null_spr-V-128(a5),a1
            move.l  a1,d0
            moveq   #7,d7
.sp         swap    d0
            move.w  d0,2(a0)
            swap    d0
            move.w  d0,6(a0)
            addq.l  #8,a0
            dbf     d7,.sp
            move.w  SS_BCON(a3),2(a0)       ; BPLCON0 for the sheet's planes
            bsr     wait_vbl                ; switch: bitplanes off for this frame
            move.w  #$0100,$96(a6)
            lea     scr_cop-V-128(a5),a0
            move.l  a0,$80(a6)              ; COP1LC
            move.w  d0,$88(a6)              ; COPJMP1
            move.w  SS_BCON(a3),$100(a6)
            move.l  SS_PAL(a3),d1           ; the sheet's colours
            lea     0(a4,d1.l),a0
            move.w  SS_DEPTH(a3),d2
            moveq   #1,d5
            lsl.w   d2,d5
            moveq   #0,d0
.col        move.l  (a0)+,d1
            bsr     setcol
            addq.w  #1,d0
            cmp.w   d5,d0
            blt.s   .col
            bsr     wait_vbl
            move.w  #$8100,$96(a6)          ; bitplanes on
            move.w  #0,v_scrsong(a5)
            moveq   #0,d0
            move.b  SE_SONG(a2),d0
            cmp.w   #$ff,d0
            beq.s   .nos
            bsr     music_play
            move.w  #1,v_scrsong(a5)
.nos        move.l  v_disp(a5),v_scrdisp(a5)    ; text goes into the buffer
            move.l  v_work(a5),v_scrwork(a5)
            move.l  v_dd2(a5),v_scrdd2(a5)
            move.l  v_ddk(a5),v_scrddk(a5)
            move.w  H_DEPTH(a4),v_scrdep(a5)
            move.w  H_MSGCOL(a4),v_scrcol(a5)
            move.l  SS_BUF(a3),d0
            add.l   a4,d0
            move.l  d0,v_disp(a5)
            move.l  d0,v_work(a5)           ; (letters over the picture, not the backdrop)
            move.l  #0,v_dd2(a5)
            move.l  #0,v_ddk(a5)
            move.w  SS_BUFPL(a3),H_DEPTH(a4)
            moveq   #0,d0
            move.b  SE_COL(a2),d0
            move.w  d0,H_MSGCOL(a4)
            move.w  #1,v_scron(a5)
            moveq   #0,d0
            btst    #1,SE_FLAGS+1(a2)
            beq.s   .out
            moveq   #1,d0
            bra.s   .out
.none       moveq   #-1,d0
.out        movem.l (sp)+,d1-d7/a0-a3
            rts

; Ends a screen scr_open showed (nothing when none is showing): its song stops, the
; text routines draw into the game display again, and the game's copper list,
; BPLCON0 and main palette come back (bitplanes off for the frame it switches).
; Keeps all registers. The caller redraws the display (restore_backdrop).
scr_close:  tst.w   v_scron(a5)
            beq.s   .r
            movem.l d0-d7/a0-a3,-(sp)
            move.w  #0,v_scron(a5)
            move.l  v_scrdisp(a5),v_disp(a5)
            move.l  v_scrwork(a5),v_work(a5)
            move.l  v_scrdd2(a5),v_dd2(a5)
            move.l  v_scrddk(a5),v_ddk(a5)
            move.w  v_scrdep(a5),H_DEPTH(a4)
            move.w  v_scrcol(a5),H_MSGCOL(a4)
            tst.w   v_scrsong(a5)
            beq.s   .nos
            bsr     music_stop
            move.w  #0,v_scrsong(a5)
.nos        bsr     wait_vbl
            move.w  #$0100,$96(a6)          ; bitplanes off
            lea     copper-V-128(a5),a0
            move.l  a0,$80(a6)              ; COP1LC
            move.w  d0,$88(a6)              ; COPJMP1
            move.w  v_bcon0(a5),$100(a6)
            bsr     init_palette
            bsr     wait_vbl
            move.w  #$8100,$96(a6)          ; bitplanes on
            movem.l (sp)+,d0-d7/a0-a3
.r          rts

; waits for fire to be released, pressed and released again
wait_fire:
.wr         bsr     wait_vbl
            bsr     pal_flush
            bsr     cyc_tick                ; (cycling colours go on behind the title and the cards)
            bsr     read_key
            bsr     fire_down
            bne.s   .wr
.wp         bsr     wait_vbl
            bsr     pal_flush
            bsr     cyc_tick
            bsr     read_key
            bsr     fire_down
            beq.s   .wp
.wu         bsr     wait_vbl
            bsr     pal_flush
            bsr     cyc_tick
            bsr     read_key
            bsr     fire_down
            bne.s   .wu
            rts

; (here in the middle of the code, so that all of it reaches them with label(pc))
; texts the engine shows itself (upper case: the font has characters 32..95 only)
str_score:  dc.b    "SCORE ",0              ; draw_hud
str_lives:  dc.b    "LIVES ",0              ; draw_hud
str_time:   dc.b    "TIME ",0               ; draw_hud (a time limit)
str_health: dc.b    "HEALTH ",0             ; draw_hud (health)
str_fire:   dc.b    "PRESS FIRE",0          ; level_card
str_disk2:  dc.b    "PLEASE INSERT DISK 2",0 ; disk2_find
str_loading: dc.b   "LOADING",0             ; song_fetch, map_fetch
str_d2err:  dc.b    "DISK 2 ERROR - PRESS FIRE",0 ; song_fetch, map_fetch
str_use:    dc.b    "USE ",0                ; menu_entry: '< USE KEY 2 >'
str_hi:     dc.b    "HIGH SCORES",0         ; hi_scores
str_hinew:  dc.b    " NEW HIGH SCORE - ENTER YOUR NAME ",0
str_hinone: dc.b    "---",0
str_hiabc:  dc.b    "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789. "
HI_ABC      equ *-str_hiabc
str_paused: dc.b    "PAUSED",0              ; pause_tick
str_make:   dc.b    "MAKE ",0               ; menu_entry: '< MAKE TORCH >'
            even

; the built-in 8 x 8 font (64 characters, 32..95, 8 bytes each, top line first);
; a custom HUD may bring its own (UI_FONT) - v_font points at the one in use
font:
            include "font.inc"
            even

; ----------------------------------------------------------------------------
; Message boxes: DO 45 show a message, DO 46 ask a question (up to 4 answers).
; The box is a two-colour picture of its own that the copper shows in place of the lines
; it covers: v_disp, the BOB buffers, the tile ring and the scroll buffers are never drawn
; in, so the game is back untouched when the game's own copper list is put back. It looks
; and costs the same on OCS and AGA, at any depth, scrolling or not. On the copper list
; used while it shows (dl_cop):
;   one line above:  bitplanes off, playfield in front of the sprites, the box's planes
;                    (1 = one line of set bits repeated, 2 = the text), COLOR01 / COLOR03
;   the box:         2 bitplanes - every pixel is colour 1 or 3, so no sprite shows through
;   one line below:  bitplanes off, the game's planes, scroll, priority and colours again
; The rule waits here until the box is done, so the whole game stands still (ptplayer runs
; from its interrupt: the music plays on) and a card's next DO lines come after the box.
; In: a3 = the DO line. Changes nothing (fire_action keeps what matters anyway).
; ----------------------------------------------------------------------------
act_dialog: movem.l d0-d7/a0-a3,-(sp)
            move.l  R_TGT(a3),d0
            beq     .out
            lea     0(a4,d0.l),a3           ; a3 = the DR_* record
            move.l  DR_BOX(a3),d0
            lea     0(a4,d0.l),a2           ; a2 = the DB_* block
            tst.b   DR_NANS(a3)
            beq.s   .nq
            moveq   #0,d0                   ; a question: no answer yet
            bsr     dl_count
.nq         tst.w   v_dlpre(a5)             ; before the first level: the plain backdrop behind it,
            beq.s   .lev                    ; not the title's text
            bsr     restore_backdrop
            bra.s   .shown
.lev        tst.w   v_bob(a5)               ; BOBs: show them where they are now
            beq.s   .shown
            tst.w   v_drawn(a5)
            bne.s   .fl
            bsr     bob_draw
.fl         bsr     wait_vbl
            bsr     bob_flip
.shown      move.l  DB_PIX(a2),d0
            lea     0(a4,d0.l),a0
            moveq   #-1,d1
            moveq   #DL_ONES/4-1,d7
.ones       move.l  d1,(a0)+
            dbf     d7,.ones
            move.l  a0,v_dlpix(a5)
            bsr     dl_clear
            bsr     dl_cop                  ; -> a0 = the copper list with the box
            bsr     wait_vbl
            bsr     pal_flush               ; (it was made for these colours)
            move.l  a0,$80(a6)              ; COP1LC: from the next frame
            move.w  #-1,v_dlprev(a5)        ; whatever is held now is not a press
            move.w  #DL_WAIT,v_dlwait(a5)
            lea     DR_TEXT(a3),a0          ; a0 = the text

.page       moveq   #DL_TOP,d2              ; d2 = line, d1 = column
            moveq   #DL_COL,d1
            moveq   #0,d4                   ; d4 = 1: fire pressed, the rest of the page at once
.type       bsr     dl_input
            btst    #4,d0
            beq.s   .slow
            moveq   #1,d4
.slow       moveq   #1,d3                   ; two letters a frame
.let        moveq   #0,d0
            move.b  (a0)+,d0
            beq.s   .full
            cmp.b   #12,d0
            beq.s   .full
            cmp.b   #10,d0
            bne.s   .chr
            add.w   #DL_LINE,d2
            moveq   #DL_COL,d1
            bra.s   .let
.chr        bsr     dl_char
            addq.w  #1,d1
            tst.w   d4
            bne.s   .let
            dbf     d3,.let
            bra.s   .type
.full       move.w  d0,d5                   ; d5 = 12: another page, 0: the last
            bne.s   .more
            tst.b   DR_NANS(a3)
            bne.s   .ask
.more       moveq   #'>',d0                 ; read it? (it stands still: nothing here flashes)
            moveq   #38,d1
            move.w  DR_H(a3),d2
            sub.w   #13,d2
            bsr     dl_char
.press      bsr     dl_input
            btst    #4,d0
            beq.s   .press
            tst.w   d5
            beq.s   .done
            bsr     dl_clear
            bra.s   .page

.ask        moveq   #0,d6                   ; the answers under the text
            move.w  DR_ANSY(a3),d2
.al         moveq   #DL_COL+2,d1
.ac         moveq   #0,d0
            move.b  (a0)+,d0
            beq.s   .an
            bsr     dl_char
            addq.w  #1,d1
            bra.s   .ac
.an         add.w   #DL_LINE,d2
            addq.w  #1,d6
            cmp.b   DR_NANS(a3),d6
            blt.s   .al
            moveq   #0,d6                   ; d6 = the one pointed at
            moveq   #'>',d0
            bsr     dl_point
.pick       bsr     dl_input
            btst    #4,d0
            bne.s   .got
            move.w  d6,d5
            btst    #0,d0                   ; up, round to the last
            beq.s   .dn
            subq.w  #1,d5
            bpl.s   .mv
            moveq   #0,d5
            move.b  DR_NANS(a3),d5
            subq.w  #1,d5
            bra.s   .mv
.dn         btst    #1,d0                   ; down, round to the first
            beq.s   .pick
            addq.w  #1,d5
            cmp.b   DR_NANS(a3),d5
            blt.s   .mv
            moveq   #0,d5
.mv         moveq   #' ',d0
            bsr     dl_point
            move.w  d5,d6
            moveq   #'>',d0
            bsr     dl_point
            bra.s   .pick
.got        move.w  d6,d0                   ; the answer, 1..4, in the counter
            addq.w  #1,d0
            bsr     dl_count

.done       bsr     dl_input                ; fire let go first: that press was for the box
            move.w  v_joy(a5),d0
            btst    #4,d0
            bne.s   .done
            move.w  d0,v_joyprev(a5)
            bsr     wait_vbl
            lea     copper-V-128(a5),a0     ; the game's own copper list again
            move.l  a0,$80(a6)
.out        movem.l (sp)+,d0-d7/a0-a3
            rts

; a3 = the record: the question's answer d0 (0 = none yet) in its variable, or in the counter:
; the counter's new value, also for the IF counter lines of the rules after this one in
; the same frame (they look at v_cnt0), and on the HUD
dl_count:   tst.b   DR_VAR(a3)
            beq.s   .cnt
            movem.l d0-d1,-(sp)
            moveq   #0,d1
            move.w  d0,d1
            moveq   #0,d0
            move.b  DR_VAR(a3),d0
            subq.w  #1,d0
            bsr     var_set
            movem.l (sp)+,d0-d1
            rts
.cnt        move.w  d0,v_counter(a5)
            move.w  d0,v_cnt0(a5)
            tst.w   v_dlpre(a5)
            bne.s   .r
            move.w  #HQ_COUNT,v_hudq(a5)
            bsr     hud_q
.r          rts

; the pointer (d0 = '>' or a space) at answer d6. Changes d1, d2
dl_point:   move.w  d6,d2
            mulu    #DL_LINE,d2
            add.w   DR_ANSY(a3),d2
            moveq   #DL_COL,d1
            bra     dl_char

; waits for the next frame and reads the stick, button and keys: d0 = what has just been
; pressed (v_joy bits), nothing until v_dlwait has run out
dl_input:   movem.l d1-d2,-(sp)
            bsr     wait_vbl
            bsr     read_joy
            bsr     read_key
            bsr     key_joy
            move.w  v_joy(a5),d0
            move.w  v_dlprev(a5),d1
            move.w  d0,v_dlprev(a5)
            not.w   d1
            and.w   d1,d0
            tst.w   v_dlwait(a5)
            beq.s   .r
            subq.w  #1,v_dlwait(a5)
            moveq   #0,d0
.r          movem.l (sp)+,d1-d2
            rts

; one letter in the box: d0 = character, d1 = column, d2 = line of its top
dl_char:    movem.l d0/d3/a1-a2,-(sp)
            and.w   #$ff,d0
            cmp.w   #96,d0                  ; as draw_char: lower case is upper case
            blo.s   .up
            sub.w   #32,d0
.up         cmp.w   #32,d0
            blo.s   .sp
            cmp.w   #96,d0
            blo.s   .ok
.sp         moveq   #32,d0
.ok         sub.w   #32,d0
            lsl.w   #3,d0
            move.l  v_font(a5),a1
            add.w   d0,a1
            move.w  d2,d3
            mulu    #40,d3
            add.w   d1,d3
            move.l  v_dlpix(a5),a2
            add.w   d3,a2
            moveq   #7,d3
.l          move.b  (a1)+,(a2)
            lea     40(a2),a2
            dbf     d3,.l
            movem.l (sp)+,d0/d3/a1-a2
            rts

; a3 = the record: the box empty, with a thin frame 4 pixels in from the sides
dl_clear:   movem.l d0-d1/d7/a0-a1,-(sp)
            move.l  v_dlpix(a5),a0
            move.w  DR_H(a3),d7
            mulu    #10,d7
            subq.w  #1,d7
            moveq   #0,d0
.l          move.l  d0,(a0)+
            dbf     d7,.l
            move.l  v_dlpix(a5),a0
            lea     2*40(a0),a0             ; the top is line 2, the bottom line height - 3
            move.w  DR_H(a3),d7
            subq.w  #5,d7
            move.w  d7,d1
            mulu    #40,d1
            lea     0(a0,d1.w),a1
            move.l  a0,-(sp)
            moveq   #-1,d0
            moveq   #9,d1
.h          move.l  d0,(a0)+
            move.l  d0,(a1)+
            dbf     d1,.h
            and.b   #$0f,-40(a1)
            and.b   #$f0,-1(a1)
            move.l  (sp)+,a0
            and.b   #$0f,(a0)
            and.b   #$f0,39(a0)
            subq.w  #2,d7                   ; the sides, between them
.v          lea     40(a0),a0
            move.b  #$08,(a0)
            move.b  #$10,39(a0)
            dbf     d7,.v
            movem.l (sp)+,d0-d1/d7/a0-a1
            rts

; a2 = DB_* block, a3 = the record -> a0 = a copy of the game's copper list with the box in it.
; The game's list is followed move by move (its WAITs come in line order) and the changes go
; in at four beam lines, v_dlt: 0 the line above the box, 1 its first line, 2 the line under
; it, 3 the line after that. The box ends 8 lines above the bottom of the screen, or on top
; of a HUD in the bottom half.
dl_cop:     movem.l d0-d7/a1-a3,-(sp)
            moveq   #0,d0                   ; a fine scrolling display fetches a word early
            tst.w   v_tmode(a5)
            bne.s   .pad
            move.w  v_scr(a5),d1
            beq.s   .npad
            btst    #0,d1
            bne.s   .npad
.pad        moveq   #2,d0
.npad       move.w  d0,v_dlpad(a5)
            move.w  #248,d0
            move.w  v_hudrow(a5),d1
            cmp.w   #16,d1
            blo.s   .bot
            lsl.w   #3,d1
            subq.w  #1,d1
            cmp.w   d0,d1
            bhs.s   .bot
            move.w  d1,d0
.bot        add.w   #$2c,d0                 ; the display starts on beam line $2c
            move.w  d0,v_dlt+4(a5)
            addq.w  #1,d0
            move.w  d0,v_dlt+6(a5)
            subq.w  #1,d0
            sub.w   DR_H(a3),d0
            move.w  d0,v_dlt+2(a5)
            subq.w  #1,d0
            move.w  d0,v_dlt(a5)
            lea     copper-V-128(a5),a0
            move.l  DB_COP(a2),d0
            lea     0(a4,d0.l),a1
            move.l  a1,-(sp)
            moveq   #(cop_grad-copper)/4-1,d7   ; bitplane and sprite pointers, modulos: as they are
.head       move.l  (a0)+,(a1)+
            dbf     d7,.head
            moveq   #0,d6                   ; d6 = the next change x 2
            moveq   #0,d7                   ; d7 = 256 once the list is past beam line 255
.src        move.l  (a0)+,d0
            btst    #16,d0
            beq.s   .copy                   ; a MOVE
            cmp.l   #$fffffffe,d0
            beq.s   .end
            cmp.l   #$ffdffffe,d0           ; the wait for line 255's end
            bne.s   .wait
            move.w  #256,d1
            bsr.s   .upto
            tst.w   d7
            bne.s   .src
            move.w  #256,d7
.copy       move.l  d0,(a1)+
            bra.s   .src
.wait       move.l  d0,d1
            swap    d1
            lsr.w   #8,d1
            add.w   d7,d1
            bsr.s   .upto
            move.l  d0,(a1)+
            cmp.w   #8,d6                   ; a change on this very line: after its WAIT
            bhs.s   .src
            lea     v_dlt(a5),a3
            cmp.w   0(a3,d6.w),d1
            bne.s   .src
            bsr     .change
            bra.s   .src
.end        move.w  #$7fff,d1
            bsr.s   .upto
            move.l  #$fffffffe,(a1)+
            move.l  (sp)+,a0
            movem.l (sp)+,d0-d7/a1-a3
            rts

; the changes on lines before d1, each with a WAIT of its own
.upto       cmp.w   #8,d6
            bhs.s   .ur
            lea     v_dlt(a5),a3
            move.w  0(a3,d6.w),d2
            cmp.w   d1,d2
            bhs.s   .ur
            cmp.w   #256,d2
            blo.s   .uw
            tst.w   d7
            bne.s   .uw
            move.l  #$ffdffffe,(a1)+
            move.w  #256,d7
.uw         lsl.w   #8,d2
            or.w    #$0007,d2
            move.w  d2,(a1)+
            move.w  #$fffe,(a1)+
            bsr.s   .change
            bra.s   .upto
.ur         rts

; change d6 / 2 -> the list at a1; d6 moves on. Keeps d0, d1, d7, a0, a2
.change     movem.l d0-d1/a0,-(sp)
            move.w  v_bcon0(a5),d0          ; BPLCON0 without its bitplanes
            and.w   #$0201,d0
            move.w  #$0100,(a1)+
            tst.w   d6
            beq.s   .above
            cmp.w   #4,d6
            beq     .below
            bhi.s   .game
            or.w    #$2000,d0               ; the box: 2 planes
            bra.s   .c0
.game       move.w  v_bcon0(a5),d0
.c0         move.w  d0,(a1)+
            bra     .cx

.above      move.w  d0,(a1)+
            tst.w   v_ddfs(a5)              ; a narrow map: the box has the whole width (written
            beq.s   .aw                     ; first, before this line's data fetch would start)
            move.l  #$00920038,(a1)+
            move.l  #$009400d0,(a1)+
.aw
            move.w  #$0104,(a1)+            ; BPLCON2: the playfield over every sprite
            btst    #0,H_FLAGS+1(a4)
            bne.s   .ap
            move.w  #$0000,(a1)+
            bra.s   .pp
.ap         move.w  #$0200,(a1)+            ; (KILLEHB, as init_display)
.pp         move.l  DB_PIX(a2),d1
            add.l   a4,d1
            addq.l  #8,d1
            sub.w   v_dlpad(a5),d1          ; (well inside the set bits: no borrow)
            move.w  #$00e0,d0
            bsr     .ptr
            move.l  v_dlpix(a5),d1
            moveq   #0,d2
            move.w  v_dlpad(a5),d2
            sub.l   d2,d1
            move.w  #$00e4,d0
            bsr     .ptr
            neg.w   d2                      ; BPL2MOD: the lines follow one another
            move.w  #$010a,(a1)+
            move.w  d2,(a1)+
            sub.w   #40,d2                  ; BPL1MOD: the same line again
            move.w  #$0108,(a1)+
            move.w  d2,(a1)+
            lea     cop_mods-V-128(a5),a0
            move.w  #$0102,(a1)+            ; BPLCON1: 0, or with a whole screen stopped in a shake
            move.w  10(a0),(a1)+
            move.l  DB_FILL(a2),d1
            move.w  #$0182,d0
            bsr     .colour
            move.l  DB_INK(a2),d1
            move.w  #$0186,d0
            bsr     .colour
            bra     .cx

.below      move.w  d0,(a1)+
            move.w  v_ddfs(a5),d1           ; a narrow map's own data fetch again
            beq.s   .bw
            move.w  #$0092,(a1)+
            move.w  d1,(a1)+
            move.w  #$0094,(a1)+
            move.w  v_ddfe(a5),(a1)+
.bw
            move.w  #$0104,(a1)+
            btst    #0,H_FLAGS+1(a4)
            bne.s   .bp
            move.w  #$0024,(a1)+
            bra.s   .bg
.bp         move.w  #$0224,(a1)+
.bg         move.w  v_dlt+6(a5),d3          ; d3 = bytes from where the game's pointers are for
            sub.w   #$2c,d3                 ; to the line after this one
            lea     cop_bpl-V-128(a5),a0
            moveq   #40,d2
            moveq   #0,d4                   ; d4 = its modulo, d5 = its fine scroll
            moveq   #0,d5
            tst.w   v_split(a5)
            beq.s   .bfs
            sub.w   v_hudlines(a5),d3       ; the picture starts at the copper split
            move.l  v_csplit(a5),a0
            move.w  v_tline(a5),d2
            tst.w   v_tmode(a5)
            bne.s   .bs
            move.w  v_sbpr(a5),d2
.bs         move.w  v_smod(a5),d4
            move.l  v_ccon(a5),a3           ; (.wait / .upto load a3 afresh)
            move.w  (a3),d5
            bra.s   .bf
.bfs        sub.w   v_shy(a5),d3            ; the whole display stopped v_shy lines down in a shake
            lea     cop_mods-V-128(a5),a3
            move.w  10(a3),d5               ; and v_shx pixels across
.bf         mulu    d2,d3
            move.w  H_DEPTH(a4),d2
            subq.w  #1,d2
            move.w  #$00e0,d0
.bpl        move.w  2(a0),d1
            swap    d1
            move.w  6(a0),d1
            add.l   d3,d1
            bsr     .ptr
            addq.l  #8,a0
            addq.w  #4,d0
            dbf     d2,.bpl
            move.w  #$0108,(a1)+
            move.w  d4,(a1)+
            move.w  #$010a,(a1)+
            move.w  d4,(a1)+
            move.w  #$0102,(a1)+
            move.w  d5,(a1)+
            moveq   #1,d0
            bsr     cyc_shown
            move.w  #$0182,d0
            bsr.s   .colour
            moveq   #3,d0
            bsr     cyc_shown
            move.w  #$0186,d0
            bsr.s   .colour
.cx         addq.w  #2,d6
            movem.l (sp)+,d0-d1/a0
            rts

; bitplane pointer d0 (its high register) = d1. Keeps both
.ptr        move.w  d0,(a1)+
            swap    d1
            move.w  d1,(a1)+
            swap    d1
            addq.w  #2,d0
            move.w  d0,(a1)+
            move.w  d1,(a1)+
            subq.w  #2,d0
            rts

; colour register d0 = d1 ($00RRGGBB); on AGA its low nibbles too. Changes d1, d4
.colour     btst    #0,H_FLAGS+1(a4)
            beq.s   .chi
            move.l  #$01060c00,(a1)+        ; BPLCON3: bank 0, high nibbles
.chi        bsr     rgb12
            move.w  d0,(a1)+
            move.w  d4,(a1)+
            btst    #0,H_FLAGS+1(a4)
            beq.s   .cr
            move.l  #$01060e00,(a1)+        ; LOCT: low nibbles
            lsl.l   #4,d1
            bsr     rgb12
            move.w  d0,(a1)+
            move.w  d4,(a1)+
            move.l  #$01060c00,(a1)+
.cr         rts

; ----------------------------------------------------------------------------
; variables (version 29): v_var, VAR_MAX words 0..VAR_TOP
; ----------------------------------------------------------------------------
; a new game: every variable at its start value, and no WHEN 25 has fired: one that is true of
; the start values fires in the game's first frame. Called by game_restart
vars_reset: cmp.w   #29,H_VERSION(a4)
            blo.s   .r
            movem.l d7/a0-a1,-(sp)
            move.l  v_logic(a5),a0
            lea     LG_VARS(a0),a0
            lea     v_var(a5),a1
            moveq   #VAR_MAX-1,d7
.v          move.w  (a0)+,(a1)+
            dbf     d7,.v
            moveq   #RULES_MAX/8-1,d7
            lea     v_vlat(a5),a0
.c          clr.b   (a0)+
            dbf     d7,.c
            movem.l (sp)+,d7/a0-a1
.r          rts

; no boss is about (a level starts). Changes nothing
boss_reset: move.w  #-1,v_boss(a5)
            move.w  #-1,v_bosname(a5)
            move.w  #0,v_bosshp(a5)
            move.l  #0,v_bossmet(a5)
            move.w  #-1,v_bossmus(a5)
            rts

; stops a boss's song, unless a rule has chosen the music since. Keeps all registers
boss_hush:  move.w  d0,-(sp)
            move.w  v_bossmus(a5),d0
            bmi.s   .r
            tst.w   v_bossrul(a5)
            bne.s   .r
            cmp.w   v_song(a5),d0
            bne.s   .r
            bsr     music_stop
.r          move.w  (sp)+,d0
            rts

; no boss is left: after a boss's song the level's own starts again, or silence when it has
; none. Not when a rule has chosen the music since; paused music (DO 39) stays paused
boss_over:  movem.l d0/a0,-(sp)
            tst.w   v_bossmus(a5)
            bmi.s   .r
            tst.w   v_bossrul(a5)
            bne.s   .d
            lea     _mt_Enable(pc),a0
            move.b  (a0),d0
            bsr.s   boss_hush
            bsr     level_music
            tst.b   d0
            bne.s   .d
            bsr     act_pause
.d          move.w  #-1,v_bossmus(a5)
.r          movem.l (sp)+,d0/a0
            rts

; boss d0 (its place in the table) is on the HUD now: its song, when it has one and it is not
; the one the last boss started. Keeps all registers
boss_song:  movem.l d0/a0,-(sp)
            tst.w   d0
            bmi.s   .r
            mulu    #BO_SIZE,d0
            move.l  v_bosstab(a5),a0
            move.w  2+BO_SONG(a0,d0.w),d0
            bmi.s   .r
            cmp.w   v_bossmus(a5),d0
            beq.s   .r
            move.w  d0,v_bossmus(a5)
            move.w  #0,v_bossrul(a5)
            cmp.w   v_song(a5),d0           ; (it plays already)
            beq.s   .r
            bsr     music_play
.r          movem.l (sp)+,d0/a0
            rts

; A frame: the first boss to come on the screen is on the HUD until it is hidden or has been
; out of view for BOSS_LINGER frames, then the next (the first in actor order). Its song starts
; with it (boss_song); when every boss that came on is hidden the level's is back (boss_over).
; Redraws the field only when the boss or its hits change. Keeps all registers.
boss_tick:  tst.l   v_bosstab(a5)
            beq     .r0
            movem.l d0-d7/a0,-(sp)
            move.l  v_bosstab(a5),a0
            move.w  (a0)+,d7
            moveq   #0,d6                   ; this one
            moveq   #-1,d5                  ; the first on the screen
            moveq   #0,d4                   ; a bit for each that is
            move.l  v_bossmet(a5),d3
            bra.s   .n
.l          move.w  BO_ACT(a0),d0
            move.w  d0,d2
            lsl.w   #ACTV_SHIFT,d2
            tst.w   v_vis(a5,d2.w)
            bne.s   .sh
            bclr    d6,d3                   ; hidden: beaten, or gone
.sh         bsr     on_screen
            beq.s   .nx
            bset    d6,d4
            bset    d6,d3
            tst.w   d5
            bpl.s   .nx
            move.w  d6,d5
.nx         lea     BO_SIZE(a0),a0
            addq.w  #1,d6
.n          dbf     d7,.l
            move.l  d3,v_bossmet(a5)
            bne.s   .on
            bsr     boss_over
.on         move.w  v_boss(a5),d0           ; the one on the HUD stays while it is about
            bmi.s   .new
            btst    d0,d4
            bne.s   .in
            bsr.s   .where
            tst.w   v_vis(a5,d2.w)
            beq.s   .new
            subq.w  #1,v_bossoff(a5)
            bgt.s   .keep
.new        move.w  d5,d0
.in         move.w  #BOSS_LINGER,v_bossoff(a5)
.keep       moveq   #0,d1                   ; d0 = the boss, d1 = its hits
            tst.w   d0
            bmi.s   .cmp
            bsr.s   .where
            move.w  v_hp(a5,d2.w),d1
.cmp        cmp.w   v_boss(a5),d0
            bne.s   .show
            cmp.w   v_bosshp(a5),d1
            beq.s   .r
            bra.s   .hit
.show       bsr     boss_song
.hit       move.w  d0,v_boss(a5)
            move.w  d1,v_bosshp(a5)
            tst.w   d0
            bmi.s   .q
            lsr.w   #ACTV_SHIFT-2,d2        ; what it starts with
            lea     v_arec(a5),a0
            move.l  0(a0,d2.w),a0
            move.w  A_HP(a0),d1
            bne.s   .fu
            moveq   #1,d1
.fu         move.w  d1,v_bossful(a5)
.q          tst.l   v_ui(a5)
            beq.s   .r
            move.w  #HQ_BOSS,v_hudq(a5)
            bsr     hud_q
.r          movem.l (sp)+,d0-d7/a0
.r0         rts
.where      move.w  d0,d2                   ; d2 = the per actor offset of boss d0
            mulu    #BO_SIZE,d2
            move.l  v_bosstab(a5),a0
            move.w  2+BO_ACT(a0,d2.w),d2
            lsl.w   #ACTV_SHIFT,d2
            rts

; variable d0.w = d1.l, kept in 0..VAR_TOP. Then every WHEN 25 rule about it that is now false
; may fire again. Keeps all registers
var_set:    movem.l d0-d3/d6-d7/a0/a3,-(sp)
            tst.l   d1
            bpl.s   .lo
            moveq   #0,d1
.lo         cmp.l   #VAR_TOP,d1
            ble.s   .hi
            move.w  #VAR_TOP,d1
.hi         and.w   #VAR_MAX-1,d0
            move.w  d0,d3
            add.w   d0,d0
            lea     v_var(a5),a0
            cmp.w   0(a0,d0.w),d1
            beq.s   .same
            move.w  d1,0(a0,d0.w)
            tst.l   v_ui(a5)                ; the HUD fields that show it
            beq.s   .same
            tst.w   v_dlpre(a5)             ; (no level on the screen yet)
            bne.s   .same
            move.w  d3,v_hudvar(a5)
            move.w  #HQ_VAR,v_hudq(a5)
            bsr     hud_q
.same       moveq   #0,d7
            move.w  H_NRULE(a4),d6          ; (a rule called this: there is at least one)
            move.l  H_RULES(a4),d0
            lea     0(a4,d0.l),a3
.l          cmp.w   #25,R_WHEN(a3)
            bne.s   .n
            cmp.w   R_A(a3),d3
            bne.s   .n
            bsr     var_true
            bne.s   .n
            lea     v_vlat(a5),a0
            move.w  d7,d1
            lsr.w   #3,d1
            bclr    d7,0(a0,d1.w)
.n          bsr     rule_next
            addq.w  #1,d7
            cmp.w   d6,d7
            blt.s   .l
            movem.l (sp)+,d0-d3/d6-d7/a0/a3
            rts

; a3 = a WHEN 25 rule: Z clear (d0 = 1) while its variable is as it says. Changes d1, d2, a0
var_true:   move.w  R_A(a3),d1
            and.w   #VAR_MAX-1,d1
            add.w   d1,d1
            lea     v_var(a5),a0
            move.w  0(a0,d1.w),d1
            move.w  R_B(a3),d0
            move.w  R_N(a3),d2
; d1 compared with d2 the way d0 says (VC_*): Z clear (d0 = 1) = yes. Keeps d1, d2
var_cmp:    and.w   #7,d0
            beq.s   .is
            subq.w  #2,d0
            bmi.s   .least
            beq.s   .below
            subq.w  #2,d0
            bmi.s   .not
            beq.s   .most
            cmp.w   d2,d1                   ; is more than
            bhi.s   .yes
            bra.s   .no
.is         cmp.w   d2,d1
            beq.s   .yes
            bra.s   .no
.least      cmp.w   d2,d1
            bhs.s   .yes
            bra.s   .no
.below      cmp.w   d2,d1
            blo.s   .yes
            bra.s   .no
.not        cmp.w   d2,d1
            bne.s   .yes
            bra.s   .no
.most       cmp.w   d2,d1
            bls.s   .yes
.no         moveq   #0,d0
            rts
.yes        moveq   #1,d0
            rts

; DO 47 add value to variable target / 48 take it from it / 49 set it to value
act_vadd:   bsr.s   var_get
            add.l   d2,d1
            bra     var_set
act_vsub:   bsr.s   var_get
            sub.l   d2,d1
            bra     var_set
act_vset:   bsr.s   var_get
            move.l  d2,d1
            bra     var_set
; a3 = the DO line -> d0 = its variable, d1.l = what is in it, d2.l = the line's value
var_get:    moveq   #0,d1
            moveq   #0,d2
            move.w  R_TGT(a3),d0
            and.w   #VAR_MAX-1,d0
            lea     v_var(a5),a0
            move.w  d0,d1
            add.w   d1,d1
            move.w  0(a0,d1.w),d1
            move.w  R_VAL(a3),d2
            rts
; DO 50: a variable = a random number, both ends included
act_vrnd:   move.l  R_TGT(a3),d2            ; variable << 28 | from << 14 | to
            move.l  d2,d1
            and.l   #$3fff,d2               ; d2 = to
            moveq   #14,d0
            lsr.l   d0,d1
            move.l  d1,d3
            and.l   #$3fff,d1               ; d1 = from
            lsr.l   d0,d3                   ; d3 = the variable
            sub.w   d1,d2
            addq.w  #1,d2                   ; how many numbers there are (1..10000)
            bsr     rand
            lsr.l   #8,d0
            and.l   #$ffff,d0
            divu    d2,d0
            clr.w   d0
            swap    d0
            add.l   d0,d1
            move.w  d3,d0
            bra     var_set

; "LEVEL 3" into v_text
level_text: move.l  v_game(a5),a0
            lea     G_LEVTXT(a0),a0
            lea     v_text(a5),a1
.c          move.b  (a0)+,(a1)+
            bne.s   .c
            move.b  #' ',-1(a1)
            move.w  v_level(a5),d0
            cmp.w   #10,d0
            blt.s   .one
            move.b  #'1',(a1)+
            sub.w   #10,d0
.one        add.b   #'0',d0
            move.b  d0,(a1)+
            move.b  #0,(a1)
            rts

; a0 = text, d2 = text row: centred, small letters, message colour
centre_text:
            move.l  a0,a1
            moveq   #0,d1
.len        tst.b   (a1)+
            beq.s   .l2
            addq.w  #1,d1
            bra.s   .len
.l2         neg.w   d1
            add.w   #40,d1
            asr.w   #1,d1
            bpl.s   .ok
            moveq   #0,d1
.ok         move.w  H_MSGCOL(a4),d3
            bra     draw_text

; a0 = text, d2 = pixel line: centred, double-size letters straight onto the screen
big_text:   movem.l d0-d7/a0-a3,-(sp)
            move.l  a0,a1
            moveq   #0,d1
.len        tst.b   (a1)+
            beq.s   .l2
            addq.w  #1,d1
            bra.s   .len
.l2         cmp.w   #20,d1
            ble.s   .l3
            moveq   #20,d1
.l3         move.w  d1,d4                   ; characters
            add.w   d1,d1
            neg.w   d1
            add.w   #40,d1
            lsr.w   #1,d1                   ; first byte column
            subq.w  #1,d4
            bmi.s   .out
.ch         moveq   #0,d0
            move.b  (a0)+,d0
            bsr     big_char
            addq.w  #2,d1
            dbf     d4,.ch
.out        movem.l (sp)+,d0-d7/a0-a3
            rts

; d0 = character, d1 = byte column, d2 = pixel line (16 x 16, transparent)
big_char:   movem.l d0-d7/a0-a3,-(sp)
            and.w   #$ff,d0
            cmp.w   #96,d0
            blo.s   .up
            sub.w   #32,d0
.up         cmp.w   #32,d0
            blo.s   .sp
            cmp.w   #96,d0
            blo.s   .ok
.sp         moveq   #32,d0
.ok         sub.w   #32,d0
            lsl.w   #3,d0
            move.l  v_font(a5),a1
            add.w   d0,a1
            move.w  d2,d4
            mulu    #40,d4
            add.w   d1,d4
            move.l  v_disp(a5),a2
            add.l   d4,a2                   ; top-left byte on screen
            move.w  H_MSGCOL(a4),d3
            moveq   #7,d7                   ; 8 glyph rows
            move.l  v_dd2(a5),d2            ; BOBs: both displays (0 = same byte)
.row        move.b  (a1)+,d0                ; double every bit -> 16 bit mask
            moveq   #0,d5
            moveq   #7,d6
.bit        add.w   d5,d5
            add.w   d5,d5
            btst    d6,d0
            beq.s   .b0
            or.w    #3,d5
.b0         dbf     d6,.bit
            move.w  d5,d6
            not.w   d6
            moveq   #0,d4                   ; plane
            move.l  a2,a3
            move.w  H_DEPTH(a4),d1
            subq.w  #1,d1
.pl         move.b  (a3),d0                 ; two screen lines, high byte then low byte
            ror.w   #8,d6
            and.b   d6,d0
            ror.w   #8,d5
            btst    d4,d3
            beq.s   .c1
            or.b    d5,d0
.c1         move.b  d0,(a3)
            move.b  d0,40(a3)
            move.b  d0,0(a3,d2.l)
            move.b  d0,40(a3,d2.l)
            move.b  1(a3),d0
            ror.w   #8,d6
            and.b   d6,d0
            ror.w   #8,d5
            btst    d4,d3
            beq.s   .c2
            or.b    d5,d0
.c2         move.b  d0,1(a3)
            move.b  d0,41(a3)
            move.b  d0,1(a3,d2.l)
            move.b  d0,41(a3,d2.l)
            add.l   #PLANE_SIZE,a3
            addq.w  #1,d4
            dbf     d1,.pl
            lea     80(a2),a2
            dbf     d7,.row
            movem.l (sp)+,d0-d7/a0-a3
            rts

; d4 = actor index -> a0 = actor record (d0 is changed)
actor_rec:  move.w  d4,d0
            and.w   #MAX_ACT-1,d0
            add.w   d0,d0
            add.w   d0,d0
            lea     v_arec(a5),a0
            move.l  0(a0,d0.w),a0
            rts

; xorshift32 -> d0.l
rand:       move.l  d1,-(sp)
            move.l  v_rand(a5),d0
            move.l  d0,d1
            lsl.l   #8,d1
            lsl.l   #5,d1
            eor.l   d1,d0
            move.l  d0,d1
            clr.w   d1
            swap    d1
            lsr.l   #1,d1
            eor.l   d1,d0
            move.l  d0,d1
            lsl.l   #5,d1
            eor.l   d1,d0
            move.l  d0,v_rand(a5)
            move.l  (sp)+,d1
            rts

; ============================================================================
;  named palettes (version 11)
; ============================================================================
; d5.w = the backdrop colours a palette can change (1 << depth, at most PAL_FADE); d4 is lost
pal_ncol:   move.w  H_DEPTH(a4),d5
            moveq   #1,d4
            lsl.w   d5,d4
            move.w  d4,d5
            cmp.w   #PAL_FADE,d5
            ble.s   .r
            move.w  #PAL_FADE,d5
.r          rts

; at a level start: the palette the level starts with, at once
level_pal:  movem.l d0-d1/a0,-(sp)
            move.l  H_PALS(a4),d0
            beq.s   .r
            lea     0(a4,d0.l),a0
            move.w  v_level(a5),d1
            subq.w  #1,d1
            cmp.w   #10,d1
            bhs.s   .r
            moveq   #0,d0
            move.b  PS_LEVEL(a0,d1.w),d0
            moveq   #0,d1
            bsr     pal_switch
            bsr     wait_vbl
            bsr     pal_flush
.r          movem.l (sp)+,d0-d1/a0
            rts

; d0.w = palette (0 = the main one, 1.. the named ones), d1.w = frames to fade over (0 = at once).
; The colours a palette leaves alone are the main palette's.
pal_switch:
            movem.l d0-d7/a0-a3,-(sp)
            move.l  H_PALS(a4),d2
            beq     .out
            lea     0(a4,d2.l),a3           ; the palettes block
            cmp.w   PS_N(a3),d0             ; unsigned: a bad number does nothing
            bhi     .out
            bsr     pal_ncol                ; d5 = colours
            lea     v_frompal(a5),a0        ; fade from what is shown now
            lea     v_curpal(a5),a1
            move.w  d5,d3
            bra.s   .fc
.f          move.l  (a1)+,(a0)+
.fc         dbf     d3,.f
            lea     v_tgtpal(a5),a0         ; to the main palette ...
            move.l  H_PAL(a4),d2
            lea     0(a4,d2.l),a1
            move.w  d5,d3
            bra.s   .tc
.t          move.l  (a1)+,(a0)+
.tc         dbf     d3,.t
            tst.w   d0
            beq.s   .go
            subq.w  #1,d0                   ; ... with this palette's colours
            lsl.w   #2,d0
            move.l  PS_OFFS(a3,d0.w),d2
            lea     0(a4,d2.l),a1
            lea     v_tgtpal(a5),a0
            move.w  (a1)+,d3
            bra.s   .oc
.o          move.w  (a1)+,d2
            addq.l  #2,a1
            move.l  (a1)+,d4
            cmp.w   d5,d2
            bhs.s   .oc
            lsl.w   #2,d2
            move.l  d4,0(a0,d2.w)
.oc         dbf     d3,.o
.go         tst.w   d1
            bgt.s   .fr
            moveq   #1,d1
.fr         move.w  d1,v_pftot(a5)
            move.w  d1,v_pfade(a5)
            cmp.w   #1,d1
            bne.s   .out
            bsr     pal_tick                ; at once (shown by the next pal_flush)
.out        movem.l (sp)+,d0-d7/a0-a3
            rts

; every frame while a palette fades: each colour = from + (to - from) x step / frames
pal_tick:
            tst.w   v_pfade(a5)
            beq     .r
            movem.l d0-d7/a0-a3,-(sp)
            move.w  v_pftot(a5),d7
            move.w  d7,d6
            sub.w   v_pfade(a5),d6
            addq.w  #1,d6                   ; d6 = step 1 .. frames
            subq.w  #1,v_pfade(a5)
            bsr     pal_ncol                ; d5 = colours
            lea     v_frompal(a5),a0
            lea     v_tgtpal(a5),a1
            lea     v_curpal(a5),a2
            lea     v_cycmap(a5),a3
            moveq   #0,d0                   ; colour index
.c          move.l  (a0)+,d1
            move.l  (a1)+,d2
            moveq   #0,d4
            moveq   #16,d3
            bsr.s   .comp
            moveq   #8,d3
            bsr.s   .comp
            moveq   #0,d3
            bsr.s   .comp
            cmp.l   (a2),d4
            beq.s   .same
            move.l  d4,(a2)
            tst.b   0(a3,d0.w)              ; a cycling colour: cyc_all, below
            bne.s   .same
            move.l  d4,d1
            tst.w   d0
            beq.s   .zero
            bsr     coltab
            bra.s   .same
.zero       bsr     setcol
            move.l  d4,v_bg(a5)             ; colour 0: a flash comes back to it
.same       addq.l  #4,a2
            addq.w  #1,d0
            cmp.w   d5,d0
            blt.s   .c
            bsr     cyc_all
            movem.l (sp)+,d0-d7/a0-a3
.r          rts
; one gun: d1 = from, d2 = to, d3 = its shift -> ORed into d4
.comp       movem.l d1-d2,-(sp)
            lsr.l   d3,d1
            and.l   #$ff,d1
            lsr.l   d3,d2
            and.l   #$ff,d2
            sub.w   d1,d2
            muls    d6,d2
            divs    d7,d2
            add.w   d1,d2
            and.l   #$ff,d2
            lsl.l   d3,d2
            or.l    d2,d4
            movem.l (sp)+,d1-d2
            rts

; ============================================================================
;  copper sky: COLOR00 changes on every display line
;  d1.w = -1 : use the gradient table      d1.w = $0RGB : one fixed colour
; ============================================================================
;  On AGA the table has a second half: 256 words of low nibbles. Each line
;  then writes COLOR00 twice - high nibbles (LOCT clear, which also copies
;  them to the low nibbles), then the low nibbles with LOCT set - so the sky
;  gets 24-bit colour. One fixed colour (d1 >= 0) only needs the first write.
build_grad:
            movem.l d0-d5/a0-a2,-(sp)
            lea     cop_grad-V-128(a5),a0
            move.l  H_GRAD(a4),d0
            beq     .nosky
            lea     0(a4,d0.l),a1           ; high nibbles
            lea     512(a1),a2              ; low nibbles (AGA)
            moveq   #0,d5                   ; d5 = 1: write low nibbles too
            btst    #0,H_FLAGS+1(a4)
            beq.s   .ocs
            tst.w   d1
            bpl.s   .ocs
            moveq   #1,d5
.ocs        move.w  #$0180,(a0)+            ; top border = first colour
            move.w  (a1),d2
            tst.w   d1
            bmi.s   .top
            move.w  d1,d2
.top        move.w  d2,(a0)+
            tst.w   d5
            beq.s   .t0
            move.l  #$01060e00,(a0)+        ; BPLCON3: LOCT
            move.w  #$0180,(a0)+
            move.w  (a2),(a0)+
            move.l  #$01060c00,(a0)+        ; BPLCON3: back to normal
.t0         moveq   #0,d3                   ; line index
.line       move.w  d3,d4
            add.w   #$2c,d4
            cmp.w   #$100,d4                ; past line 255: wait for the wrap
            bne.s   .w
            move.l  #$ffdffffe,(a0)+
.w          lsl.w   #8,d4
            or.w    #$07,d4
            move.w  d4,(a0)+
            move.w  #$fffe,(a0)+
            tst.w   v_split(a5)             ; tile world / scrolling: the moving picture starts here
            beq.s   .nosp
            cmp.w   v_hudlines(a5),d3
            bne.s   .nosp
            bsr     .split
.nosp       btst    #0,H_FLAGS+1(a4)        ; AGA: the HUD's last line has the sky of the line under it
            beq.s   .own                    ; already, as the split leaves no time for it there
            tst.w   v_split(a5)
            beq.s   .own
            move.w  v_hudlines(a5),d2
            subq.w  #1,d2
            cmp.w   d2,d3
            bne.s   .own
            addq.l  #2,a1
            addq.l  #2,a2
.own        tst.w   d5
            beq.s   .hi
            move.l  #$01060c00,(a0)+        ; BPLCON3: bank 0, high nibbles
.hi         move.w  #$0180,(a0)+
            bsr     .col
            move.w  d2,(a0)+
            tst.w   d5
            beq.s   .nx
            move.l  #$01060e00,(a0)+        ; BPLCON3: LOCT, low nibbles
            move.w  #$0180,(a0)+
            move.w  (a2)+,(a0)+
.nx         addq.w  #1,d3
            btst    #0,H_FLAGS+1(a4)        ; AGA: the split begins at the end of the HUD's last line
            beq.s   .nxo
            tst.w   v_split(a5)
            beq.s   .nxo
            cmp.w   v_hudlines(a5),d3
            bne.s   .nxo
            bsr     .asplit                 ; (d3's WAIT and sky are not needed: see .hi)
            addq.w  #1,d3
.nxo        cmp.w   #256,d3
            blt     .line
            tst.w   d5
            beq.s   .off
            move.l  #$01060c00,(a0)+        ; leave BPLCON3 as the CPU set it
.off        move.l  #$fffffffe,(a0)+
            movem.l (sp)+,d0-d5/a0-a2
            rts
.nosky      tst.w   v_split(a5)             ; no sky: just the split
            beq.s   .off
            btst    #0,H_FLAGS+1(a4)
            beq.s   .nsocs
            move.w  v_hudlines(a5),d3
            bsr.s   .asplit
            bra.s   .off
.nsocs      move.w  v_hudlines(a5),d0       ; wait for the end of the HUD strip
            add.w   #$2c,d0
            lsl.w   #8,d0
            or.w    #$07,d0
            move.w  d0,(a0)+
            move.w  #$fffe,(a0)+
            bsr     .split
            bra.s   .off

; The split on AGA, for d3 = the first line under the HUD strip. A MOVE takes 4 colour clocks
; and up to 7 planes need 14 for their pointers: from the start of the line (.split) they end
; after the data fetch has begun ($30), so the last planes, the fetch window or the fine scroll
; came too late. Here the strip is fetched 64 bits at a time ($38..$b8, FMODE 3, as the normal
; display), so its last word is in at $c0 and the pointers go in from there, on its last line:
;   $c0  WAIT, then the pointers: with 7 planes until $1a of the next line
;   $d8  or later, when the strip's last fetch unit is over: FMODE, DDFSTRT, DDFSTOP (with 7
;        planes by $26, before a fetch at $30)
;        BPLCON1 (by $2a, before the first word goes into the shifters at $38)
;        the modulos, any time before that line's end
; A game that scrolls up or down over the full width keeps the 64-bit fetch.
.asplit     move.w  d3,d4
            add.w   #$2b,d4
            lsl.w   #8,d4                   ; d4 = the WAIT for its last line
            move.w  d4,(a0)
            add.w   #$c1,(a0)+
            move.w  #$fffe,(a0)+
            move.w  d4,-(sp)
            bsr     .ptrs
            move.w  (sp)+,d4
            move.w  v_ddfs(a5),d2           ; a narrow map: fetch only the play area
            move.w  v_ddfe(a5),d0
            tst.w   d2
            bne.s   .add
            tst.w   v_tmode(a5)
            bne.s   .awide
            btst    #0,v_scr+1(a5)
            bne.s   .acon                   ; up / down, full width: no change
.awide      move.w  #$0030,d2               ; a word early for the fine scroll: 21 words a line
            move.w  #$00d0,d0
.add        cmp.w   #3,H_DEPTH(a4)          ; few planes: wait for the last fetch unit's end
            bhi.s   .adf
            move.w  d4,(a0)
            add.w   #$d9,(a0)+
            move.w  #$fffe,(a0)+
.adf        move.l  #$01fc0000,(a0)+        ; FMODE: 16 bits
            move.w  #$0092,(a0)+
            move.w  d2,(a0)+
            move.w  #$0094,(a0)+
            move.w  d0,(a0)+
.acon       move.l  #$01020000,(a0)+
            move.l  a0,v_ccon(a5)
            subq.l  #2,v_ccon(a5)
            bsr.s   .mods
            bra.s   .spw

; room for the bitplane pointers at a0 (cop_scroll / scroll_show fill them in). Changes d2, d4
.ptrs       move.l  a0,v_csplit(a5)
            move.w  H_DEPTH(a4),d4
            subq.w  #1,d4
            move.w  #$00e0,d2
.sp         move.w  d2,(a0)+
            move.w  #0,(a0)+
            addq.w  #2,d2
            move.w  d2,(a0)+
            move.w  #0,(a0)+
            addq.w  #2,d2
            dbf     d4,.sp
            rts
.mods       move.w  v_smod(a5),d2           ; modulo below the split
            move.w  #$0108,(a0)+
            move.w  d2,(a0)+
            move.w  #$010a,(a0)+
            move.w  d2,(a0)+
            rts

; The split on OCS / ECS, after the WAIT for the first line under the strip: bitplane pointers,
; modulos and fine scroll (at most 4 planes: the last one is in by $36, before its first fetch)
.split      bsr.s   .ptrs
            bsr.s   .mods
            move.l  #$01020000,(a0)+
            move.l  a0,v_ccon(a5)
            subq.l  #2,v_ccon(a5)
            move.w  v_ddfs(a5),d2           ; a narrow map: fetch only the play area
            beq.s   .spw
            move.w  #$0092,(a0)+
            move.w  d2,(a0)+
            move.w  #$0094,(a0)+
            move.w  v_ddfe(a5),(a0)+
.spw        bsr     cop_scroll              ; the right pointers at once: rebuilding the whole list
            tst.w   v_scr(a5)               ; (a flash) takes longer than the vertical blank, and the
            beq.s   .spr                    ; copper must never meet empty ones
            movem.l d0-d1,-(sp)
            move.l  v_shbuf(a5),d0
            move.w  v_shpos(a5),d1
            bsr     scroll_show
            movem.l (sp)+,d0-d1
.spr        rts
.col        move.w  (a1)+,d2                ; next table colour, or the fixed one
            tst.w   d1
            bmi.s   .t
            move.w  d1,d2
.t          rts

; 24-bit $00RRGGBB in d1 -> 12-bit $0RGB in d4
rgb12:      move.l  d3,-(sp)
            move.l  d1,d3
            lsr.l   #8,d3
            lsr.l   #4,d3
            and.w   #$0f00,d3
            move.w  d3,d4
            move.l  d1,d3
            lsr.l   #8,d3
            and.w   #$00f0,d3
            or.w    d3,d4
            move.l  d1,d3
            lsr.l   #4,d3
            and.w   #$000f,d3
            or.w    d3,d4
            move.l  (sp)+,d3
            rts

; ============================================================================
;  music and sound effects - both played by ptplayer (CIA-B interrupts)
; ============================================================================
init_music:
            move.w  #-1,v_song(a5)
            moveq   #0,d0
            move.l  H_MUSIC(a4),d1
            beq.s   .none
            move.l  d1,d0
            add.l   a4,d0
.none       move.l  d0,v_music(a5)
            rts

; d0.w = song index: plays that song from the top. A song that is not in
; the music table (or is empty) leaves the music stopped.
music_play:
            movem.l d0-d1/a0-a1,-(sp)
            bsr     music_stop
            move.l  v_music(a5),d1
            beq.s   .out
            move.l  d1,a0
            cmp.w   M_NSONGS(a0),d0         ; unsigned: a negative index fails too
            bhs.s   .out
            move.w  d0,d1
            lsl.w   #3,d1
            lea     M_SONGS(a0,d1.w),a0
            move.l  (a0)+,d1                ; offset of the MOD bytes
            tst.l   (a0)                    ; length
            beq.s   .out
            tst.l   d1
            bpl.s   .mem
            bsr     song_fetch              ; on disk 2: read it in (if it is not already)
            cmp.w   v_d2song(a5),d0
            bne.s   .out                    ; could not
            move.l  H_DISK2(a4),d1
            lea     0(a4,d1.l),a0
            move.l  D2_BUF(a0),d1
.mem        move.w  d0,v_song(a5)
            lea     0(a4,d1.l),a0           ; a0 = MOD
            sub.l   a1,a1                   ; samples follow the patterns
            moveq   #0,d0                   ; from the first song position
            bsr     _mt_init
            moveq   #64,d0                  ; full volume (DO 39 'Pause music' turns it down)
            bsr     _mt_mastervol
            lea     _mt_Enable(pc),a0
            st      (a0)                    ; go
.out        movem.l (sp)+,d0-d1/a0-a1
            rts

; ============================================================================
;  disk 2 (version 12)
; ============================================================================
disk2_init: move.w  #-1,v_d2song(a5)
            move.l  #-1,v_d2map(a5)
            move.w  #-1,v_d2drv(a5)
            move.l  #-1,v_dcyl(a5)
            move.l  #-1,v_dcyl+4(a5)
            rts

; at a level card: when this level's song lives on disk 2, read it in now (asking for
; the disk if it is in no drive), so the level starts with it
level_disk2:
            movem.l d0-d1/a0,-(sp)
            tst.l   H_DISK2(a4)
            beq.s   .out
            move.l  v_music(a5),d0
            beq.s   .out
            move.l  d0,a0
            move.w  v_level(a5),d1
            subq.w  #1,d1
            cmp.w   #9,d1
            bls.s   .lv
            moveq   #0,d1
.lv         moveq   #0,d0
            move.b  M_LEVEL(a0,d1.w),d0
            cmp.w   #$ff,d0
            beq.s   .out
            bsr     song_fetch
.out        movem.l (sp)+,d0-d1/a0
            bra     map_fetch               ; and its tile map, if that lives there

; at a level card: when this level's own tile map lives on disk 2 and is not in the map
; buffer, read it in (tiles_start copies it from there; level 1's map if it would not read)
map_fetch:
            movem.l d0-d7/a0-a3,-(sp)
            tst.l   H_DISK2(a4)
            beq     .out
            move.l  v_tiles(a5),d0
            beq     .out
            move.l  d0,a0
            btst    #2,T_FLAGS+1(a0)
            beq     .out
            move.l  T_MAP(a0),d0
            lea     0(a4,d0.l),a1
            bsr     lmap_entry              ; -> d5
            tst.l   d5
            bpl     .out                    ; in memory (or level 1's)
            cmp.l   v_d2map(a5),d5
            beq     .out                    ; in the buffer already
            move.l  #-1,v_d2map(a5)
            move.w  v_tw(a5),d6             ; its bytes
            mulu    v_th(a5),d6
            move.w  v_tcell(a5),d0
            lsl.l   d0,d6
            move.l  H_DISK2(a4),d2
            lea     0(a4,d2.l),a2
            move.l  D2_MAP(a2),d2
            beq     .out
            lea     0(a4,d2.l),a2           ; a2 = the map buffer
            bsr     disk2_find              ; -> d0 drive
            lea     str_loading(pc),a0
            moveq   #15,d2
            bsr     say
            move.l  d5,d1
            and.l   #$7fffffff,d1
            divu    #TRK_BYTES,d1           ; d1.w = its first track
            add.l   #TRK_BYTES-1,d6
            divu    #TRK_BYTES,d6           ; d6.w = tracks
            subq.w  #1,d6
.trk        bsr     track_read
            bne.s   .bad
            lea     TRK_BYTES(a2),a2
            addq.w  #1,d1
            dbf     d6,.trk
            move.l  d5,v_d2map(a5)
            bra.s   .done
.bad        bsr     drive_off               ; a damaged disk 2: say so, then play level 1's map
            lea     str_d2err(pc),a0
            moveq   #17,d2
            bsr     say
            bsr     wait_fire
.done       bsr     drive_off
            bsr     restore_backdrop_l
.out        movem.l (sp)+,d0-d7/a0-a3
            rts

; a1 = the level map table (T_FLAGS bit 2) -> d5.l = this level's entry: 0 level 1's, bit 31
; set = on disk 2, else an offset from the data start
lmap_entry: move.w  v_level(a5),d5
            subq.w  #1,d5
            cmp.w   #9,d5
            bls.s   .lv
            moveq   #9,d5
.lv         lsl.w   #2,d5
            move.l  0(a1,d5.w),d5
            rts

; d0.w = song: when it lives on disk 2 and is not in the buffer, find disk 2 and read it
; in (v_d2song = d0 when it worked). The music stops while the disk is read.
song_fetch:
            movem.l d0-d7/a0-a3,-(sp)
            move.l  v_music(a5),d1
            beq     .out
            move.l  d1,a0
            cmp.w   M_NSONGS(a0),d0
            bhs     .out
            cmp.w   v_d2song(a5),d0
            beq     .out                    ; in the buffer already
            move.w  d0,d7                   ; d7 = song
            lsl.w   #3,d0
            move.l  M_SONGS(a0,d0.w),d5     ; offset
            bpl     .out                    ; on the game disk: in memory
            move.l  M_SONGS+4(a0,d0.w),d6   ; length
            beq     .out
            and.l   #$7fffffff,d5
            bsr     music_stop
            move.w  #-1,v_d2song(a5)
            move.l  H_DISK2(a4),d2
            lea     0(a4,d2.l),a2
            move.l  D2_BUF(a2),d2
            lea     0(a4,d2.l),a2           ; a2 = the song buffer
            bsr     disk2_find              ; -> d0 drive
            lea     str_loading(pc),a0
            moveq   #15,d2
            bsr     say
            move.l  d5,d1
            divu    #TRK_BYTES,d1           ; d1.w = its first track
            add.l   #TRK_BYTES-1,d6
            divu    #TRK_BYTES,d6           ; d6.w = tracks
            subq.w  #1,d6
.trk        bsr     track_read
            bne.s   .bad
            lea     TRK_BYTES(a2),a2
            addq.w  #1,d1
            dbf     d6,.trk
            move.w  d7,v_d2song(a5)
            bra.s   .done
.bad        bsr     drive_off               ; a damaged disk 2: say so, then play on without it
            lea     str_d2err(pc),a0
            moveq   #17,d2
            bsr     say
            bsr     wait_fire
.done       bsr     drive_off
            bsr     restore_backdrop_l
.out        movem.l (sp)+,d0-d7/a0-a3
            rts

; a0 = text, d2 = row: a message on the screen (registers kept)
say:        movem.l d0-d7/a0-a3,-(sp)
            bsr     centre_text
            movem.l (sp)+,d0-d7/a0-a3
            rts

; a2 = the buffer about to be filled (at least a track; disk2_check reads track 0 into it)
; -> d0.w = the drive disk 2 is in: where it was last, then DF1, then DF0; while it is
; in none of them the screen asks for it
disk2_find:
            movem.l d1-d7/a0-a3,-(sp)
            moveq   #0,d7                   ; 1 once the screen asks
.again      move.w  v_d2drv(a5),d0
            bmi.s   .try1
            bsr     disk2_check
            beq.s   .found
.try1       moveq   #1,d0
            bsr     disk2_check
            beq.s   .found
            moveq   #0,d0
            bsr     disk2_check
            beq.s   .found
            bsr     drive_off
            tst.w   d7
            bne.s   .wait
            moveq   #1,d7
            lea     str_disk2(pc),a0
            moveq   #15,d2
            bsr     say
.wait       moveq   #24,d6                  ; half a second, then look again
.w          bsr     wait_vbl_l
            dbf     d6,.w
            bra.s   .again
.found      move.w  d0,v_d2drv(a5)
            tst.w   d7
            beq.s   .r
            bsr     restore_backdrop_l        ; the request goes
.r          movem.l (sp)+,d1-d7/a0-a3
            rts

; d0.w = drive, a2 = a buffer of a track: Z set when disk 2 (its 'ADM2' sector with
; D2_ID) is in it. Track 0 is read into the buffer about to be filled, so a song or map
; already in the other buffer stays.
disk2_check:
            movem.l d0-d2/a0-a2,-(sp)
            move.l  H_DISK2(a4),d1
            lea     0(a4,d1.l),a1
            moveq   #0,d1
            bsr     track_read
            bne.s   .no
            cmp.l   #'ADM2',(a2)
            bne.s   .no
            move.l  D2_ID(a1),d1
            cmp.l   4(a2),d1
.no         movem.l (sp)+,d0-d2/a0-a2       ; (movem keeps the flags)
            rts

; d0.w = drive, d1.w = track 0..159, a2 = 5632 bytes: reads the track's 11 sectors.
; Z set when they all came in (three tries).
track_read:
            movem.l d0-d7/a0-a3,-(sp)
            moveq   #2,d7
.try        bsr     drive_on
            move.w  d1,d2
            lsr.w   #1,d2
            bsr     seek
            btst    #0,d1
            bne.s   .up
            bset    #2,$bfd100              ; /SIDE high: the lower head (side 0)
            bra.s   .rd
.up         bclr    #2,$bfd100              ; the upper head (side 1)
.rd         bsr     raw_read
            bne.s   .fail
            bsr     decode_track
            beq.s   .ok
.fail       dbf     d7,.try
            moveq   #1,d0                   ; Z clear
            bra.s   .out
.ok         moveq   #0,d0                   ; Z set
.out        movem.l (sp)+,d0-d7/a0-a3
            rts

; The floppy lines (all active low):
;   CIA-B PRB $bfd100: bit 7 /MTR (motor, latched by a drive when its /SEL goes
;   low), bits 6..3 /SEL3../SEL0, bit 2 /SIDE (1 = lower head), bit 1 DIR
;   (1 = outwards, towards cylinder 0), bit 0 /STEP (a low-high pulse steps once)
;   CIA-A PRA $bfe001: bit 5 /RDY, bit 4 /TK0 (head at cylinder 0), bit 3 /WPRO,
;   bit 2 /CHNG; bit 7 is port 2 fire, bit 6 port 1 fire
; d0.w = drive 0..3: selected with its motor on; waits (at most ~0.6 s) for it to be ready
drive_on:   movem.l d0-d2,-(sp)
            moveq   #3,d1
            add.w   d0,d1                   ; its /SELx bit
            or.b    #$78,$bfd100            ; no drive selected
            bclr    #7,$bfd100              ; motor on ...
            bclr    d1,$bfd100              ; ... latched as it is selected
            move.w  #300,d2
.rdy        btst    #5,$bfe001              ; /RDY
            beq.s   .r
            moveq   #31,d0                  ; ~2 ms
            bsr     lines_wait
            dbf     d2,.rdy
.r          movem.l (sp)+,d0-d2
            rts

; every drive's motor off, none selected
drive_off:  movem.l d0-d1,-(sp)
            moveq   #3,d1
.m          or.b    #$78,$bfd100
            bset    #7,$bfd100              ; motor off ...
            move.w  d1,d0
            addq.w  #3,d0
            bclr    d0,$bfd100              ; ... latched as it is selected
            or.b    #$78,$bfd100
            dbf     d1,.m
            movem.l (sp)+,d0-d1
            rts

; d0.w = drive (selected), d2.w = cylinder: moves its head there (the first time from cylinder 0)
seek:       movem.l d0-d4/a0,-(sp)
            lea     v_dcyl(a5),a0
            add.w   d0,d0
            add.w   d0,a0
            move.w  (a0),d3                 ; where its head is, -1 = not known
            bpl.s   .known
            bset    #1,$bfd100              ; outwards, to cylinder 0
            moveq   #89,d4
.zero       btst    #4,$bfe001              ; /TK0
            beq.s   .at0
            bsr.s   .step
            dbf     d4,.zero
.at0        moveq   #0,d3
.known      cmp.w   d3,d2
            beq.s   .there
            bhi.s   .in
            bset    #1,$bfd100              ; out
            subq.w  #1,d3
            bra.s   .st
.in         bclr    #1,$bfd100              ; in
            addq.w  #1,d3
.st         bsr.s   .step
            bra.s   .known
.there      move.w  d3,(a0)
            move.w  #300,d0                 ; the head settles (~19 ms)
            bsr     lines_wait
            movem.l (sp)+,d0-d4/a0
            rts
.step       bclr    #0,$bfd100              ; a step pulse
            bset    #0,$bfd100
            move.w  #47,d0                  ; ~3 ms
            bra     lines_wait

; d0.w = raster lines to wait (64 us each)
lines_wait: movem.l d0-d1,-(sp)
.l          move.b  6(a6),d1
.s          cmp.b   6(a6),d1
            beq.s   .s
            dbf     d0,.l
            movem.l (sp)+,d0-d1
            rts

; reads one turn of the selected drive's track by disk DMA, from the first sync word.
; -> a0 = the raw buffer, Z set when it came in
raw_read:   movem.l d0-d1,-(sp)
            move.l  H_DISK2(a4),d0
            lea     0(a4,d0.l),a0
            move.l  D2_RAW(a0),d0
            lea     0(a4,d0.l),a0
            move.w  #$4000,$24(a6)          ; DSKLEN: no disk DMA
            move.w  #$8210,$96(a6)          ; DMACON: disk DMA on
            move.w  #$7f00,$9e(a6)          ; ADKCON: precomp off ...
            move.w  #$9500,$9e(a6)          ; ... MFM, word sync, 2 us cells
            move.w  #$4489,$7e(a6)          ; DSKSYNC
            move.l  a0,$20(a6)              ; DSKPT
            move.w  #$0002,$9c(a6)          ; INTREQ: DSKBLK clear
            move.w  #$8000+RAW_WORDS,$24(a6)
            move.w  #$8000+RAW_WORDS,$24(a6) ; (written twice to start)
            move.w  #250,d1                 ; at most ~0.5 s
.w          btst    #1,$1f(a6)              ; INTREQR: DSKBLK
            bne.s   .done
            moveq   #31,d0
            bsr     lines_wait
            dbf     d1,.w
            move.w  #$4000,$24(a6)
            movem.l (sp)+,d0-d1
            andi.b  #$fb,ccr                ; Z clear: nothing came
            rts
.done       move.w  #$4000,$24(a6)
            move.w  #$0002,$9c(a6)
            movem.l (sp)+,d0-d1
            ori.b   #$04,ccr                ; Z set
            rts

; a0 = raw track, a2 = 5632 bytes, d1.w = track: decodes its sectors (AmigaDOS: after
; the sync, info long, label, header checksum, data checksum, 512 data bytes - odd
; bits then even bits). Z set when all 11 came in with good checksums.
decode_track:
            movem.l d0-d7/a0-a3,-(sp)
            moveq   #0,d6                   ; a bit per sector decoded
            move.l  #$55555555,d5           ; MFM: the data bits are the odd / even bits
            lea     RAW_WORDS*2-1088(a0),a3 ; the last place a whole sector can start
.find       cmp.l   a3,a0
            bhs     .end
            cmp.w   #$4489,(a0)+            ; $4489 = the MFM sync word before each sector
            bne.s   .find
.sync       cmp.w   #$4489,(a0)
            bne.s   .hdr
            addq.l  #2,a0
            bra.s   .sync
.hdr        move.l  (a0),d0                 ; info, odd bits
            move.l  4(a0),d2                ;       even bits
            and.l   d5,d0
            and.l   d5,d2
            add.l   d0,d0
            or.l    d2,d0                   ; $ff, track, sector, sectors to the gap
            move.l  d0,d2
            swap    d2
            cmp.b   d1,d2
            bne.s   .find                   ; another track
            lsr.w   #8,d0
            and.w   #$ff,d0                 ; d0 = sector
            cmp.w   #11,d0
            bhs.s   .find
            move.l  48(a0),d3               ; data checksum
            move.l  52(a0),d2
            and.l   d5,d3
            and.l   d5,d2
            add.l   d3,d3
            or.l    d2,d3
            lea     56(a0),a1
            moveq   #0,d4
            move.w  #255,d2
.ck         move.l  (a1)+,d7
            eor.l   d7,d4
            dbf     d2,.ck
            and.l   d5,d4
            cmp.l   d3,d4
            bne.s   .find                   ; damaged: the next try reads it again
            move.l  a3,-(sp)
            lea     56(a0),a1
            move.w  d0,d2
            mulu    #512,d2
            lea     0(a2,d2.l),a3
            moveq   #127,d2
.dc         move.l  512(a1),d4              ; even bits
            move.l  (a1)+,d3                ; odd bits
            and.l   d5,d3
            and.l   d5,d4
            add.l   d3,d3
            or.l    d4,d3
            move.l  d3,(a3)+
            dbf     d2,.dc
            move.l  (sp)+,a3
            bset    d0,d6
            lea     1080(a0),a0
            bra     .find
.end        cmp.w   #$07ff,d6               ; all 11 bits set = every sector (Z set)
            movem.l (sp)+,d0-d7/a0-a3
            rts

; stops the music and any sound effects
music_stop:
            movem.l d0-d1/a0-a1,-(sp)
            move.w  #-1,v_song(a5)
            bsr     _mt_end                 ; also clears _mt_Enable
            movem.l (sp)+,d0-d1/a0-a1
            rts

; at 'level starts': this level's song (entry 0 for a single screen game).
; A song that is already playing carries on; a level with no song leaves
; the music as it is (a 'play music' or 'stop music' rule decides).
level_music:
            movem.l d0-d1/a0,-(sp)
            move.l  v_music(a5),d0
            beq.s   .out
            move.l  d0,a0
            move.w  v_level(a5),d1
            subq.w  #1,d1
            cmp.w   #9,d1
            bls.s   .lv
            moveq   #0,d1
.lv         moveq   #0,d0
            move.b  M_LEVEL(a0,d1.w),d0
            cmp.w   #$ff,d0
            beq.s   .out
            cmp.w   v_song(a5),d0
            beq.s   .out
            bsr     music_play
.out        movem.l (sp)+,d0-d1/a0
            rts

; d0 = sound 0..63 (ADAM writes a table entry for every sound and keeps rule
; and tile values below the count). With no music it plays on channel (sound AND 3), as it
; always did; while a song plays ptplayer picks the channel that disturbs
; the music least. The channel goes back to the music when the sound ends.
play_sfx:
            movem.l d0-d1/a0-a1,-(sp)
            and.w   #63,d0
            move.l  H_SFX(a4),d1
            lea     0(a4,d1.l),a0
            move.w  d0,d1
            lsl.w   #3,d1
            add.w   d1,a0                   ; a0 = sound entry
            tst.w   4(a0)                   ; length in words
            beq.s   .out
            lea     v_sfx(a5),a1
            move.l  (a0),d1
            add.l   a4,d1
            move.l  d1,(a1)                 ; sfx_ptr
            move.w  4(a0),4(a1)             ; sfx_len
            move.w  6(a0),d1                ; per-sound period (sampled sounds)
            bne.s   .per
            move.w  #SFX_PERIOD,d1
.per        move.w  d1,6(a1)                ; sfx_per
            move.w  #64,8(a1)               ; sfx_vol
            and.w   #3,d0
            tst.w   v_song(a5)
            bmi.s   .cha
            moveq   #-1,d0                  ; music playing: best channel
.cha        move.b  d0,10(a1)               ; sfx_cha
            move.b  #64,11(a1)              ; sfx_pri: all equal, newest wins
            move.l  a1,a0
            bsr     _mt_playfx
.out        movem.l (sp)+,d0-d1/a0-a1
            rts

; ============================================================================
;  text  (8 x 8 font, 40 columns x 32 rows, drawn into the bitplanes)
;  draw_text:  a0 = string, d1 = column, d2 = row, d3 = palette index
;  draw_char:  d0 = character, d1 = column, d2 = row, d3 = palette index
; ============================================================================
draw_text:
            movem.l d0-d1/a0,-(sp)
.c          moveq   #0,d0
            move.b  (a0)+,d0
            beq.s   .done
            cmp.w   #40,d1
            bhs.s   .done
            bsr     draw_char
            addq.w  #1,d1
            bra.s   .c
.done       movem.l (sp)+,d0-d1/a0
            rts

; One 8 x 8 character (registers in the header above) into v_disp, and the same
; bytes into the second BOB display and the BOB background (v_dd2 / v_ddk: offsets
; from v_disp, both 0 without BOBs), so the text stays when BOBs are wiped. Each
; plane byte = the backdrop under it (v_work; colour 0 when v_opaque) with the
; letter's bits set / cleared by the bits of colour d3, and the shadow (v_shadow
; >= 0) one pixel down-right where there is no letter. Characters 96.. fold to
; upper case; outside 32..95 is a space. Keeps all registers.
; Called by draw_text, two_digits, the HUDs, menus, end_screen.
draw_char:
            cmp.w   #40,d1                  ; off the right edge: nothing
            bhs     .off
            movem.l d0-d7/a0-a3,-(sp)
            and.w   #$ff,d0
            cmp.w   #96,d0                  ; fold lower case
            blo.s   .up
            sub.w   #32,d0
.up         cmp.w   #32,d0
            blo.s   .sp
            cmp.w   #96,d0
            blo.s   .ok
.sp         moveq   #32,d0
.ok         sub.w   #32,d0
            lsl.w   #3,d0
            move.l  v_font(a5),a1
            add.w   d0,a1                   ; glyph
            move.w  d2,d4
            mulu    #320,d4
            add.w   d1,d4                   ; byte offset of the cell
            move.l  v_disp(a5),a2
            add.l   d4,a2
            move.l  v_work(a5),a3
            add.l   d4,a3                   ; backdrop + hills under the cell
            move.l  a2,-(sp)                ; (the cell, for the BOB copies below)
            move.w  H_DEPTH(a4),d6
            subq.w  #1,d6
            moveq   #0,d5                   ; plane number
.plane      move.l  a1,a0
            moveq   #7,d7
            tst.w   v_shadow(a5)            ; a shadow: the full line below
            bpl.s   .line
            moveq   #0,d2                   ; no shadow (most text): d2 = this plane's bit of
            btst    d5,d3                   ; the colour in all 8 pixels
            beq.s   .c0
            moveq   #-1,d2
.c0         tst.w   v_opaque(a5)
            bne.s   .op
.fl         move.b  (a0)+,d0                ; glyph bits
            move.b  (a3),d1                 ; the background, the letter cut out
            move.b  d0,d4
            not.b   d4
            and.b   d4,d1
            and.b   d2,d0                   ; the letter in its colour
            or.b    d0,d1
            move.b  d1,(a2)
            lea     40(a2),a2
            lea     40(a3),a3
            dbf     d7,.fl
            bra.s   .pn
.op         move.b  (a0)+,d0                ; opaque text: the letter on colour 0
            and.b   d2,d0
            move.b  d0,(a2)
            lea     40(a2),a2
            lea     40(a3),a3
            dbf     d7,.op
            bra.s   .pn
.line       move.b  (a0)+,d0                ; glyph bits
            moveq   #0,d4                   ; shadow bits: the line above, one pixel right
            cmp.w   #7,d7
            beq.s   .ns
            move.b  -2(a0),d4
            lsr.b   #1,d4
.ns         moveq   #0,d1                   ; opaque text: colour 0 box
            tst.w   v_opaque(a5)
            bne.s   .bg
            move.b  (a3),d1                 ; background
.bg
            move.b  d0,d2
            or.b    d4,d2
            not.b   d2
            and.b   d2,d1
            btst    d5,d3
            beq.s   .clr
            or.b    d0,d1
.clr        move.w  v_shadow(a5),d2         ; the shadow where there is no letter
            btst    d5,d2
            beq.s   .wr
            move.b  d0,d2
            not.b   d2
            and.b   d4,d2
            or.b    d2,d1
.wr         move.b  d1,(a2)
            lea     40(a2),a2
            lea     40(a3),a3
            dbf     d7,.line
.pn         add.l   #PLANE_SIZE-320,a2
            add.l   #PLANE_SIZE-320,a3
            addq.w  #1,d5
            dbf     d6,.plane
            move.l  (sp)+,a2
            move.l  v_dd2(a5),d0            ; BOBs: the same bytes into the second display and
            move.l  v_ddk(a5),d1            ; the BOB background, so wiping a BOB keeps the text
            move.l  d0,d2                   ; (offsets from v_disp; both 0 without BOBs)
            or.l    d1,d2
            beq.s   .x
            move.w  H_DEPTH(a4),d6
            subq.w  #1,d6
.cp         moveq   #7,d7
.cb         move.b  (a2),d2
            move.b  d2,0(a2,d0.l)
            move.b  d2,0(a2,d1.l)
            lea     40(a2),a2
            dbf     d7,.cb
            add.l   #PLANE_SIZE-320,a2
            dbf     d6,.cp
.x          movem.l (sp)+,d0-d7/a0-a3
.off        rts

; d0 = 0..99 drawn as two digits at d1 (d1 moves on)
two_digits: movem.l d0/d4,-(sp)
            and.l   #$ffff,d0
            divu    #10,d0
            move.l  d0,d4
            add.b   #'0',d0
            bsr     draw_char
            addq.w  #1,d1
            swap    d4
            move.w  d4,d0
            add.b   #'0',d0
            bsr     draw_char
            addq.w  #1,d1
            movem.l (sp)+,d0/d4
            rts

; Redraws the HUD row (v_hudrow): the custom HUD (ui_hud) when there is one, else
; the standard one - SCORE nnnnn at column 1, the goal label and nn/nn from column
; 15 (13 when digging), the tile carried and how many at 24 (tile world with
; digging), LIVES n at 31 (32 when digging or with health). Without a goal counter or
; digging: TIME nnn at 13 (a level time limit) and HEALTH nn at 22 (health) - version 18.
; Colour H_HUDCOL. Keeps all registers.
; Called whenever the score, lives, goal, tile or items change, and at level start.
draw_hud:
            tst.l   v_ui(a5)
            beq.s   hud_std
            move.l  a0,-(sp)
            move.l  v_ui(a5),a0
            btst    #2,UI_FLAGS+1(a0)       ; both
            move.l  (sp)+,a0
            beq     ui_hud
            bsr.s   hud_std
            bra     ui_hud
hud_std:    movem.l d0-d4/a0-a1,-(sp)
            move.w  v_hudrow(a5),d2
            move.w  H_HUDCOL(a4),d3
            tst.w   H_SHOWSC(a4)
            beq.s   .nosc
            moveq   #1,d0
            bsr     hud_want
            beq.s   .nosc
            lea     str_score(pc),a0
            moveq   #1,d1
            bsr     hud_label
            move.l  v_score(a5),d0          ; 5 decimal digits
            lea     v_digits+5(a5),a0
            move.b  #0,(a0)
            moveq   #4,d1
.dg         divu    #10,d0
            swap    d0
            add.b   #'0',d0
            move.b  d0,-(a0)
            clr.w   d0
            swap    d0
            dbf     d1,.dg
            moveq   #7,d1
            bsr     draw_text
.nosc       move.l  v_game(a5),d0           ; goal counter
            beq.s   .nogoal
            move.l  d0,a1
            tst.w   G_GOAL(a1)
            beq.s   .nogoal
            moveq   #3,d0
            bsr     hud_want
            beq.s   .nogoal
            lea     G_LABEL(a1),a0
            moveq   #15,d1
            bsr     hud_digging
            beq.s   .gl
            moveq   #13,d1                  ; digging: room for the tile carried
.gl         bsr     hud_label
.lab        tst.b   (a0)+                   ; column after the label
            beq.s   .labd
            addq.w  #1,d1
            bra.s   .lab
.labd       addq.w  #1,d1
            move.w  v_goal(a5),d0
            bsr     two_digits
            moveq   #'/',d0
            bsr     draw_char
            addq.w  #1,d1
            bsr     level_goal
            bsr     two_digits
.nogoal     bsr     hud_digging             ; digging: the tile the player places, and how many
            beq.s   .notile
            moveq   #4,d0
            bsr     hud_want
            beq.s   .notile
            move.w  v_sel(a5),d0
            move.l  v_tiles(a5),a0
            move.w  T_NT(a0),d1
            lsl.w   #3,d1
            lea     T_PROPS(a0,d1.w),a0     ; names
            add.w   d0,d0
            add.w   d0,d0
            add.w   d0,a0
            moveq   #24,d1
            moveq   #3,d0
.tn         move.l  d0,-(sp)
            move.b  (a0)+,d0
            bne.s   .tc
            moveq   #' ',d0
.tc         bsr     draw_char
            addq.w  #1,d1
            move.l  (sp)+,d0
            dbf     d0,.tn
            moveq   #' ',d0
            bsr     draw_char
            addq.w  #1,d1
            move.w  v_sel(a5),d0
            add.w   d0,d0
            lea     v_inv(a5),a0
            move.w  0(a0,d0.w),d0
            bsr     two_digits
.notile     bsr     hud_digging             ; time and health (version 18) go between the
            bne.s   .nolg                   ; score and the lives - not when the goal counter
            move.l  v_game(a5),d0           ; or the tile carried is there (a custom HUD can
            beq.s   .tg                     ; show them anywhere)
            move.l  d0,a1
            tst.w   G_GOAL(a1)
            bne.s   .nolg
.tg         bsr     level_tlimit            ; TIME nnn at column 13
            beq.s   .th
            moveq   #9,d0
            bsr     hud_want
            beq.s   .th
            lea     str_time(pc),a0
            moveq   #13,d1
            bsr     hud_label
            moveq   #18,d1
            moveq   #0,d0
            move.w  v_tleft(a5),d0
            moveq   #3,d4
            bsr     ui_number
.th         tst.w   v_health(a5)            ; HEALTH nn at column 22
            beq.s   .nolg
            moveq   #8,d0
            bsr     hud_want
            beq.s   .nolg
            lea     str_health(pc),a0
            moveq   #22,d1
            bsr     hud_label
            moveq   #29,d1
            moveq   #0,d0
            move.w  v_health(a5),d0
            moveq   #2,d4
            bsr     ui_number
.nolg       tst.w   H_SHOWLV(a4)
            beq.s   .nolv
            moveq   #2,d0
            bsr     hud_want
            beq.s   .nolv
            lea     str_lives(pc),a0
            moveq   #31,d1
            tst.w   v_health(a5)            ; HEALTH nn is shown: one column further right
            bne.s   .lv1
            bsr     hud_digging
            beq.s   .lv
.lv1        moveq   #32,d1
.lv         bsr     hud_label
            moveq   #'0',d0
            add.w   v_lives(a5),d0
            addq.w  #6,d1
            bsr     draw_char
.nolv       movem.l (sp)+,d0-d4/a0-a1
            rts

; draws the HUD fields the caller put in v_hudq (HQ_* bits: only their digits), then
; v_hudq = 0 again. Keeps the registers.
hud_q:      bsr     draw_hud
            move.w  #0,v_hudq(a5)
            rts

; Z clear when HUD field type d0 is to be drawn: v_hudq 0 = all of them, else its bit.
; Keeps the registers.
hud_want:   movem.l d1,-(sp)
            move.w  v_hudq(a5),d1
            bne.s   .b
            moveq   #-1,d1
.b          btst    d0,d1
            movem.l (sp)+,d1
            rts

; draw_text, only when the whole HUD is drawn (v_hudq 0): the label is there already
hud_label:  tst.w   v_hudq(a5)
            bne.s   .r
            bra     draw_text
.r          rts

;  the custom HUD panel picture -> the work copy (top or bottom strip)
ui_panel_blit:
            movem.l d0-d3/a0-a2,-(sp)
            move.l  v_ui(a5),d0
            beq.s   .r
            move.l  d0,a2
            move.l  UI_PANEL(a2),d0
            beq.s   .r
            lea     0(a4,d0.l),a0           ; the picture, plane after plane
            move.w  v_hudrow0(a5),d0
            mulu    #320,d0                 ; byte where the strip starts
            move.l  v_work(a5),a1
            add.l   d0,a1
            move.w  UI_ROWS(a2),d2
            mulu    #80,d2                  ; longs a plane (rows x 8 lines x 40 bytes / 4)
            subq.w  #1,d2
            move.w  H_DEPTH(a4),d3
            subq.w  #1,d3
.pl         move.l  a1,-(sp)
            move.w  d2,d1
.cp         move.l  (a0)+,(a1)+
            dbf     d1,.cp
            move.l  (sp)+,a1
            add.l   #PLANE_SIZE,a1
            dbf     d3,.pl
.r          movem.l (sp)+,d0-d3/a0-a2
            rts

;  the custom HUD: each field in its place, colour, shadow and label
ui_hud:     movem.l d0-d7/a0-a3,-(sp)
            move.l  v_ui(a5),a3
            move.w  UI_NF(a3),d7
            beq     .done
            subq.w  #1,d7
            lea     UI_FIELDS(a3),a2
.f          move.w  F_ROW(a2),d2
            cmp.w   UI_ROWS(a3),d2          ; only rows the panel has (-1: above the standard HUD)
            bge     .nx
            add.w   v_hudrow(a5),d2
            move.w  F_COL(a2),d1
            move.w  F_COLOUR(a2),d3
            move.w  F_SHADOW(a2),v_shadow(a5)
            lea     F_LABEL(a2),a0
            move.w  F_TYPE(a2),d6
            move.w  d6,d0                   ; v_hudq: only the fields that changed (hud_q),
            bsr     hud_want                ; and not their labels (they are there already)
            beq     .nx
            cmp.w   #3,d6                   ; goal: only with a goal; no label of its own -> the goal's name
            bne.s   .lb
            move.l  v_game(a5),d0
            beq     .nx
            move.l  d0,a1
            tst.w   G_GOAL(a1)
            beq     .nx
            tst.b   (a0)
            bne.s   .lb
            lea     G_LABEL(a1),a0
.lb         cmp.w   #4,d6                   ; tile carried: only in a tile world where the player digs
            bne.s   .tq
            bsr     hud_digging
            beq     .nx
.tq         cmp.w   #6,d6                   ; tool: only in a tile world with tools
            bne.s   .iq
            bsr     hud_tools
            beq     .nx
.iq         cmp.w   #7,d6                   ; item count (F_DIGITS high byte = the item): only
            bne.s   .hq                     ; with items; no label of its own -> the item's name
            move.l  v_items(a5),d0
            beq     .nx
            tst.b   (a0)
            bne.s   .dl
            move.w  F_DIGITS(a2),d0
            lsr.w   #8,d0
            bsr     item_rec
            beq     .nx
            lea     IT_NAME(a0),a0
.hq         cmp.w   #8,d6                   ; health: only in a game with health
            bne.s   .tmq
            tst.l   v_logic(a5)
            beq     .nx
            move.l  v_logic(a5),a1
            tst.w   LG_HEALTH(a1)
            beq     .nx
.tmq        cmp.w   #9,d6                   ; time: only on a level with a time limit
            bne.s   .vq
            bsr     level_tlimit
            beq     .nx
.vq         cmp.w   #11,d6                  ; variable: only when it has one
            bne.s   .bq
            move.w  F_DIGITS(a2),d0
            lsr.w   #8,d0
            cmp.w   #VAR_MAX,d0
            bhs     .nx
            tst.w   v_hudq(a5)
            beq.s   .dl
            cmp.w   v_hudvar(a5),d0         ; (another one changed)
            bne     .nx
.bq         cmp.w   #12,d6
            bne.s   .dl
            bsr     ui_boss
            bra     .nx
.dl         bsr     ui_iflags               ; an icon before the label (version 28)
            beq.s   .dl1
            btst    #IM_REPEAT,d4
            bne.s   .dl1
            tst.w   v_hudq(a5)              ; (it does not change: only with the label)
            bne.s   .dl0
            move.l  F_ICON(a2),d0
            lea     0(a4,d0.l),a1
            bsr     draw_icon
.dl0        addq.w  #1,d1                   ; the columns it takes
            btst    #IM_BIG,d4
            beq.s   .dl1
            addq.w  #1,d1
.dl1        tst.w   v_hudq(a5)
            bne.s   .adv
            bsr     draw_text               ; the label
.adv        tst.b   (a0)+                   ; column after it
            beq.s   .va
            addq.w  #1,d1
            bra.s   .adv
.va         btst    #IM_BAR,F_IMODE(a2)     ; a bar
            beq.s   .vi
            bsr     ui_ivalue
            bsr     ui_bar
            bra     .nx
.vi         bsr     ui_iflags               ; a repeat field: the icon value times
            beq.s   .va0
            btst    #IM_REPEAT,d4
            beq.s   .va0
            bsr     ui_ivalue
            bmi     .nx
            bsr     icon_row
            bra     .nx
.va0        tst.w   d6
            beq     .nx
            cmp.w   #4,d6                   ; draw the tile name in the label colour
            beq.s   .vc
            cmp.w   #6,d6                   ; tool names have no number
            beq.s   .vc
            bsr     ui_numcolour
.vc
            cmp.w   #1,d6
            bne.s   .nsc
            move.l  v_score(a5),d0          ; score: F_DIGITS digits (1..6)
            move.w  F_DIGITS(a2),d4
            bsr     ui_number
            bra     .nx
.nsc        cmp.w   #2,d6
            bne.s   .nlv
            moveq   #0,d0
            move.w  v_lives(a5),d0
            move.w  F_DIGITS(a2),d4
            bsr     ui_number
            bra     .nx
.nlv        cmp.w   #5,d6
            bne.s   .ngl
            moveq   #0,d0
            move.w  v_level(a5),d0
            move.w  F_DIGITS(a2),d4
            bsr     ui_number
            bra     .nx
.ngl        cmp.w   #3,d6
            bne.s   .ntl
            move.l  v_game(a5),d0
            beq     .nx
            move.l  d0,a1
            tst.w   G_GOAL(a1)
            beq     .nx
            tst.b   F_LABEL(a2)             ; after the goal's own name: a space
            bne.s   .gs
            addq.w  #1,d1
.gs         move.w  v_goal(a5),d0           ; nn/nn
            bsr     two_digits
            moveq   #'/',d0
            bsr     draw_char
            addq.w  #1,d1
            bsr     level_goal
            bsr     two_digits
            bra     .nx
.ntl        cmp.w   #6,d6
            bne.s   .nto
            move.l  v_tiles(a5),a0          ; the tool's name, 8 letters
            bsr     tool_rec_l
            lea     TL_NAME(a1),a0
            moveq   #7,d4
.tl         moveq   #0,d0
            move.b  (a0)+,d0
            bne.s   .tlc
            moveq   #' ',d0
.tlc        bsr     draw_char
            addq.w  #1,d1
            dbf     d4,.tl
            bra     .nx
.nto        cmp.w   #7,d6
            bne.s   .n8
            tst.b   F_LABEL(a2)             ; after the item's own name: a space
            bne.s   .is
            addq.w  #1,d1
.is         move.w  F_DIGITS(a2),d4         ; how many the player carries
            move.w  d4,d0
            lsr.w   #8,d0
            cmp.w   #ITEM_MAX,d0
            bhs     .nx
            add.w   d0,d0
            lea     v_icnt(a5),a1
            moveq   #0,d5
            move.w  0(a1,d0.w),d5
            move.l  d5,d0
            bsr     ui_number
            bra     .nx
.n8         moveq   #0,d0                   ; 8 health, 9 time left, 10 the counter: F_DIGITS digits
            cmp.w   #8,d6
            bne.s   .n9
            move.w  v_health(a5),d0
            bra.s   .nnum
.n9         cmp.w   #9,d6
            bne.s   .n10
            move.w  v_tleft(a5),d0
            bra.s   .nnum
.n10        cmp.w   #10,d6
            bne.s   .n11
            move.w  v_counter(a5),d0
            bra.s   .nnum
.n11        cmp.w   #11,d6
            bne.s   .nt4
            bsr     ui_ivalue
.nnum       move.w  F_DIGITS(a2),d4
            and.w   #$ff,d4
            bsr     ui_number
            bra     .nx
.nt4        cmp.w   #4,d6
            bne     .nx
            move.w  v_sel(a5),d0            ; the tile's name, then how many
            move.l  v_tiles(a5),a0
            move.w  T_NT(a0),d4
            lsl.w   #3,d4
            lea     T_PROPS(a0,d4.w),a0
            add.w   d0,d0
            add.w   d0,d0
            add.w   d0,a0
            moveq   #3,d4
.tn         moveq   #0,d0
            move.b  (a0)+,d0
            bne.s   .tc
            moveq   #' ',d0
.tc         bsr     draw_char
            addq.w  #1,d1
            dbf     d4,.tn
            moveq   #' ',d0
            bsr     draw_char
            addq.w  #1,d1
            bsr     ui_numcolour
            move.w  v_sel(a5),d0
            add.w   d0,d0
            lea     v_inv(a5),a0
            move.w  0(a0,d0.w),d0
            bsr     two_digits
.nx         lea     F_SIZE(a2),a2
            dbf     d7,.f
.done       move.w  #-1,v_shadow(a5)
            movem.l (sp)+,d0-d7/a0-a3
            rts

; d4 = the field's (a2; a3 = the UI block) F_IMODE, with IM_NOLOW when a 16 x 16 icon would
; go below the panel; Z set when it has no icon. Keeps the other registers.
ui_iflags:  move.l  d0,-(sp)
            moveq   #0,d4
            move.b  F_IMODE(a2),d4
            move.w  F_ROW(a2),d0
            addq.w  #1,d0
            cmp.w   UI_ROWS(a3),d0
            blo.s   .in
            bset    #IM_NOLOW,d4
.in         move.l  (sp)+,d0
            tst.l   F_ICON(a2)
            rts

; d0 = the number a repeat field (a2, type d6) shows as icons: lives, goal (got), level,
; item count, health, counter, variable; N set for the other types. After a goal's or an item's
; own name (no label) d1 moves on a column, as for the number. Keeps the other registers.
ui_ivalue:  move.l  a1,-(sp)
            moveq   #0,d0
            cmp.w   #2,d6
            bne.s   .g
            move.w  v_lives(a5),d0
            bra.s   .r
.g          cmp.w   #3,d6
            bne.s   .l
            tst.b   F_LABEL(a2)
            bne.s   .g1
            addq.w  #1,d1
.g1         move.w  v_goal(a5),d0
            bra.s   .r
.l          cmp.w   #5,d6
            bne.s   .i
            move.w  v_level(a5),d0
            bra.s   .r
.i          cmp.w   #7,d6
            bne.s   .h
            tst.b   F_LABEL(a2)
            bne.s   .i1
            addq.w  #1,d1
.i1         move.w  F_DIGITS(a2),d0         ; the item in the high byte
            lsr.w   #8,d0
            cmp.w   #ITEM_MAX,d0
            bhs.s   .no
            add.w   d0,d0
            lea     v_icnt(a5),a1
            move.w  0(a1,d0.w),d0
            bra.s   .r
.h          cmp.w   #8,d6
            bne.s   .c
            move.w  v_health(a5),d0
            bra.s   .r
.c          cmp.w   #10,d6
            bne.s   .v
            move.w  v_counter(a5),d0
            bra.s   .r
.v          cmp.w   #11,d6                  ; (ui_hud checked which one)
            bne.s   .no
            move.w  F_DIGITS(a2),d0
            lsr.w   #8,d0
            add.w   d0,d0
            lea     v_var(a5),a1
            move.w  0(a1,d0.w),d0
.r          move.l  (sp)+,a1
            and.l   #$ffff,d0               ; (N clear)
            rts
.no         move.l  (sp)+,a1
            moveq   #-1,d0
            rts

; A bar (field a2 of the UI block a3, its place from the end d7): d0 of BR_FULL as F_IMAX
; columns from column d1 on row d2. Anything above 0 shows at least a pixel, more than full
; is full. v_hudq set: only the columns that changed since v_barpx. Keeps all registers.
ui_bar:     movem.l d0-d7/a0-a1,-(sp)
            moveq   #0,d3
            move.w  F_BAR(a2),d3
            lea     0(a3,d3.l),a1
            move.w  (a1)+,d5                ; full
            bne.s   .f
            move.w  v_bossful(a5),d5
.f          cmp.w   d5,d0
            bls.s   .c
            move.w  d5,d0
.c          moveq   #0,d6
            move.b  F_IMAX(a2),d6
            move.w  d6,d3
            lsl.w   #3,d3                   ; its pixels
            move.w  d0,d4
            beq.s   .px
            mulu    d3,d0
            divu    d5,d0
            tst.w   d0
            bne.s   .px
            moveq   #1,d0
.px         add.w   d7,d7
            lea     v_barpx(a5),a0
            add.w   d7,a0
            move.w  (a0),d5                 ; the pixels it shows now
            tst.w   v_hudq(a5)
            bne.s   .pt
            moveq   #-1,d5
.pt         move.w  d0,(a0)
            move.w  d5,a0                   ; (a0 < 0: every column)
            move.w  H_DEPTH(a4),d7
            addq.w  #1,d7
            lsl.w   #3,d7                   ; bytes a cell
            bra.s   .n
.l          move.w  d5,d4
            bsr.s   .cell
            move.w  d4,d3
            move.w  d0,d4
            bsr.s   .cell
            cmp.w   d3,d4                   ; as it is already?
            bne.s   .d
            cmp.w   #0,a0
            bge.s   .s
.d          mulu    d7,d4
            move.l  a1,-(sp)
            add.l   d4,a1
            bsr     hud_cell
            move.l  (sp)+,a1
.s          addq.w  #1,d1
            subq.w  #8,d0
            subq.w  #8,d5
.n          dbf     d6,.l
            movem.l (sp)+,d0-d7/a0-a1
            rts
.cell       tst.w   d4                      ; d4 pixels from here on: 0..8 in this column
            bpl.s   .c1
            moveq   #0,d4
.c1         cmp.w   #8,d4
            ble.s   .c2
            moveq   #8,d4
.c2         rts

; The boss field (a2, a3, d7 as ui_bar; column d1, row d2, colour d3): the name of the boss
; that is about (F_DIGITS columns) and its bar, or nothing. Changes d0, d1, d4, d5, a0
ui_boss:    move.w  F_DIGITS(a2),d4
            move.w  v_boss(a5),d5
            tst.w   v_hudq(a5)
            beq.s   .nm
            cmp.w   v_bosname(a5),d5
            bne.s   .nm
            add.w   d4,d1                   ; its name is there
            bra.s   .bar
.nm         move.w  d5,v_bosname(a5)
            move.w  d7,d0                   ; and draw the whole bar
            add.w   d0,d0
            lea     v_barpx(a5),a0
            move.w  #-1,0(a0,d0.w)
            lea     F_LABEL(a2),a0          ; (empty)
            tst.w   d5
            bpl.s   .is
            moveq   #0,d0
            move.b  F_IMAX(a2),d0           ; none: spaces over the bar as well
            add.w   d0,d4
            bra.s   .ne
.is         move.w  d5,d0
            mulu    #BO_SIZE,d0
            move.l  v_bosstab(a5),a0
            lea     2+BO_NAME(a0,d0.w),a0
            bra.s   .ne
.ch         moveq   #0,d0
            move.b  (a0),d0
            beq.s   .sp
            addq.l  #1,a0
            bra.s   .dr
.sp         moveq   #' ',d0
.dr         bsr     draw_char
            addq.w  #1,d1
.ne         dbf     d4,.ch
.bar        tst.w   d5
            bmi.s   .r
            move.w  v_bosshp(a5),d0
            bra     ui_bar
.r          rts

; A repeat field's icons (field a2, its icon at F_ICON, the empty picture after it):
; F_IMAX places from column d1 on row d2, the first d0 of them the icon, the rest the
; empty picture (all see-through rubs out the icons that went). d4 = draw_icon's flags.
; d1 moves on past them. Keeps the other registers.
icon_row:   movem.l d0/d3/d5/a1,-(sp)
            move.l  F_ICON(a2),d3
            lea     0(a4,d3.l),a1
            move.w  H_DEPTH(a4),d3          ; bytes of one picture: (depth + 1) x 8 a cell
            addq.w  #1,d3
            lsl.w   #3,d3
            btst    #IM_BIG,d4
            beq.s   .one
            lsl.w   #2,d3                   ; 4 cells
.one        moveq   #0,d5
            move.b  F_IMAX(a2),d5
            subq.w  #1,d5
            bmi.s   .r
.ic         move.l  a1,-(sp)
            tst.w   d0
            bgt.s   .full
            add.w   d3,a1                   ; the empty picture
.full       bsr     draw_icon
            move.l  (sp)+,a1
            subq.w  #1,d0
            addq.w  #1,d1
            btst    #IM_BIG,d4
            beq.s   .nx
            addq.w  #1,d1
.nx         dbf     d5,.ic
.r          movem.l (sp)+,d0/d3/d5/a1
            rts

; An icon (a1, F_ICON's layout) at column d1, row d2: one 8 x 8 cell, or with d4 bit
; IM_BIG four (16 x 16; IM_NOLOW leaves out the bottom two). Keeps all registers.
draw_icon:  movem.l d0-d2/a1,-(sp)
            move.w  H_DEPTH(a4),d0          ; bytes a cell
            addq.w  #1,d0
            lsl.w   #3,d0
            bsr     hud_cell
            btst    #IM_BIG,d4
            beq.s   .r
            add.w   d0,a1
            addq.w  #1,d1
            bsr     hud_cell
            btst    #IM_NOLOW,d4
            bne.s   .r
            add.w   d0,a1
            subq.w  #1,d1
            addq.w  #1,d2
            bsr     hud_cell
            add.w   d0,a1
            addq.w  #1,d1
            bsr     hud_cell
.r          movem.l (sp)+,d0-d2/a1
            rts

; One 8 x 8 picture cell (a1 = 8 mask bytes, then H_DEPTH x 8 plane bytes) at column
; d1, row d2, as draw_char puts a letter there: the backdrop under it (v_work; colour 0
; when v_opaque) where the mask is 0, the cell's own colours where it is 1; the same
; bytes into the second BOB display and the BOB background. Keeps all registers.
hud_cell:   cmp.w   #40,d1                  ; off the right edge: nothing
            bhs     .off
            movem.l d0-d7/a0-a3,-(sp)
            move.w  d2,d4
            mulu    #320,d4
            add.w   d1,d4                   ; byte offset of the cell
            move.l  v_disp(a5),a2
            add.l   d4,a2
            move.l  v_work(a5),a3
            add.l   d4,a3
            move.l  a2,-(sp)
            lea     8(a1),a0                ; the plane bytes
            move.w  H_DEPTH(a4),d6
            subq.w  #1,d6
.plane      moveq   #0,d5                   ; line
.ln         move.b  0(a1,d5.w),d0           ; mask
            moveq   #0,d1
            tst.w   v_opaque(a5)
            bne.s   .op
            move.b  (a3),d1                 ; background
.op         move.b  d0,d2
            not.b   d2
            and.b   d2,d1                   ; the icon cut out
            and.b   (a0)+,d0                ; its bits in this plane
            or.b    d0,d1
            move.b  d1,(a2)
            lea     40(a2),a2
            lea     40(a3),a3
            addq.w  #1,d5
            cmp.w   #8,d5
            blo.s   .ln
            add.l   #PLANE_SIZE-320,a2
            add.l   #PLANE_SIZE-320,a3
            dbf     d6,.plane
            move.l  (sp)+,a2
            move.l  v_dd2(a5),d0            ; BOBs: the second display and the BOB background
            move.l  v_ddk(a5),d1
            move.l  d0,d2
            or.l    d1,d2
            beq.s   .x
            move.w  H_DEPTH(a4),d6
            subq.w  #1,d6
.cp         moveq   #7,d7
.cb         move.b  (a2),d2
            move.b  d2,0(a2,d0.l)
            move.b  d2,0(a2,d1.l)
            lea     40(a2),a2
            dbf     d7,.cb
            add.l   #PLANE_SIZE-320,a2
            dbf     d6,.cp
.x          movem.l (sp)+,d0-d7/a0-a3
.off        rts

ui_numcolour:
            tst.w   F_NUMCOLOUR(a2)
            bmi.s   .r
            move.w  F_NUMCOLOUR(a2),d3
.r          rts

; d0 = number drawn with d4 digits (1..6, leading zeros) at d1 (d1 moves on)
ui_number:  movem.l d0/d4-d5/a0,-(sp)
            and.w   #7,d4
            bne.s   .ok
            moveq   #1,d4
.ok         cmp.w   #6,d4
            bls.s   .k
            moveq   #6,d4
.k          lea     v_digits+6(a5),a0
            move.b  #0,(a0)
            move.w  d4,d5
            subq.w  #1,d5
.dg         divu    #10,d0
            swap    d0
            add.b   #'0',d0
            move.b  d0,-(a0)
            clr.w   d0
            swap    d0
            dbf     d5,.dg
            bsr     draw_text
            add.w   d4,d1
            movem.l (sp)+,d0/d4-d5/a0
            rts

; Z clear when the HUD shows the tile carried (tile world where the player digs)
hud_digging:
            tst.w   v_tmode(a5)
            beq.s   .r
            move.l  a0,-(sp)
            move.l  v_tiles(a5),a0
            btst    #0,T_FLAGS+1(a0)
            move.l  (sp)+,a0
.r          rts

; d0 = actor -> Z clear (d0 = 1) when it is shown and on the screen (a tile world: inside
; the camera's view; one screen: whenever it is shown)
on_screen:  movem.l d1-d2/a0,-(sp)
            cmp.w   H_NACT(a4),d0
            bhs     .no
            move.w  d0,d1
            lsl.w   #ACTV_SHIFT,d0
            tst.w   v_vis(a5,d0.w)
            beq     .no
            add.w   d1,d1
            add.w   d1,d1
            lea     v_arec(a5),a0
            move.l  0(a0,d1.w),a0
            tst.w   A_OFF(a0)
            bne     .no
            tst.w   v_tmode(a5)
            bne.s   .tw
            move.w  v_ax(a5,d0.w),d1        ; one screen: inside it (flyers wait outside)
            add.w   A_BX1(a0),d1
            bmi     .no
            move.w  v_ax(a5,d0.w),d1
            add.w   A_BX0(a0),d1
            cmp.w   v_pw(a5),d1
            bge.s   .no
            moveq   #0,d2                   ; below the HUD strip when it scrolls
            tst.w   v_split(a5)
            beq.s   .tp
            move.w  v_hudlines(a5),d2
.tp         move.w  v_ay(a5,d0.w),d1
            add.w   A_BY1(a0),d1
            cmp.w   d2,d1
            blt.s   .no
            move.w  v_ay(a5,d0.w),d1
            add.w   A_BY0(a0),d1
            cmp.w   #256,d1
            bge.s   .no
            bra.s   .yes
.tw         move.w  v_ax(a5,d0.w),d1        ; its right edge left of the view?
            add.w   A_BX1(a0),d1
            cmp.w   v_camx(a5),d1
            blt.s   .no
            move.w  v_camx(a5),d2           ; its left edge right of it?
            add.w   #320,d2
            move.w  v_ax(a5,d0.w),d1
            add.w   A_BX0(a0),d1
            cmp.w   d2,d1
            bge.s   .no
            move.w  v_ay(a5,d0.w),d1        ; above it?
            add.w   A_BY1(a0),d1
            cmp.w   v_camy(a5),d1
            blt.s   .no
            move.w  v_camy(a5),d2           ; below it?
            add.w   #256,d2
            sub.w   v_hudlines(a5),d2
            move.w  v_ay(a5,d0.w),d1
            add.w   A_BY0(a0),d1
            cmp.w   d2,d1
            bge.s   .no
.yes        moveq   #1,d0
            bra.s   .out
.no         moveq   #0,d0
.out        movem.l (sp)+,d1-d2/a0
            tst.w   d0
            rts

; -> d0 = what the tool in use does (TL_ACT), -1 = no tools
tool_kind:  moveq   #-1,d0
            tst.w   v_tmode(a5)
            beq.s   .r
            movem.l d4/a0-a1,-(sp)
            move.l  v_tiles(a5),a0
            tst.w   T_NTOOL(a0)
            beq.s   .x
            bsr     tool_rec_l
            moveq   #0,d0
            move.b  TL_ACT+1(a1),d0
.x          movem.l (sp)+,d4/a0-a1
.r          rts

; the player's weapon (a tool that does 3): fire swings it (fire + left / right: that
; way), or with Auto it swings by itself when something a WHEN 10 rule strikes is in
; reach, turning to face it. A swing marks what it reaches in v_struck. d5 / d7 / a2 = actor
weapon_tick:
            cmp.w   H_PLAYER(a4),d7
            bne     .r
            tst.w   v_swcool(a5)
            beq.s   .c0
            subq.w  #1,v_swcool(a5)
.c0         tst.w   v_swing(a5)
            beq.s   .s0
            subq.w  #1,v_swing(a5)
.s0         tst.w   v_tmode(a5)
            beq     .r
            tst.w   v_carry(a5)             ; hands full: no swinging
            bpl     .r
            movem.l d0-d4/a0-a1,-(sp)
            move.l  v_tiles(a5),a0
            btst    #0,T_FLAGS+1(a0)
            beq     .out
            tst.w   T_NTOOL(a0)
            beq     .out
            bsr     tool_rec_l
            cmp.b   #3,TL_ACT+1(a1)
            bne     .out
            tst.w   v_swcool(a5)
            bne     .out
            move.w  v_joy(a5),d0
            btst    #4,d0
            beq.s   .auto
            move.w  v_joyprev(a5),d1
            btst    #4,d1
            bne.s   .auto                   ; still held from the last swing
            btst    #2,d0
            beq.s   .f1
            move.w  #1,v_face(a5,d5.w)
.f1         btst    #3,d0
            beq.s   .go
            move.w  #0,v_face(a5,d5.w)
            bra.s   .go
.auto       btst    #0,TL_ACT(a1)
            beq     .out
            bsr     strike_mask
            tst.l   d2
            beq     .out
            move.w  v_face(a5,d5.w),d1      ; in front first, then behind
            bsr     strike_test
            bne.s   .go
            eor.w   #1,d1
            bsr     strike_test
            beq     .out
            move.w  d1,v_face(a5,d5.w)
.go         move.w  #SWING_TIME,v_swing(a5)
            move.w  #SWING_COOL,v_swcool(a5)
            move.w  v_face(a5,d5.w),d1
            moveq   #-1,d2
            bsr     strike_test
            or.l    d0,v_struck(a5)
.out        movem.l (sp)+,d0-d4/a0-a1
.r          rts

; -> d2 = bit per actor some WHEN 10 rule strikes (Auto only swings at those)
strike_mask:
            movem.l d0-d1/a0,-(sp)
            moveq   #0,d2
            move.w  H_NRULE(a4),d1
            beq.s   .r
            move.l  H_RULES(a4),d0
            lea     0(a4,d0.l),a0
            subq.w  #1,d1
.l          cmp.w   #10,R_WHEN(a0)
            bne.s   .n
            move.w  R_B(a0),d0              ; every copy of it
            bsr     type_mask
            or.l    d0,d2
.n          move.w  R_NAND(a0),d0
            lsl.w   #3,d0
            lea     RULE_SIZE(a0,d0.w),a0
            dbf     d1,.l
.r          movem.l (sp)+,d0-d1/a0
            rts

; what the player's weapon reaches: d1 = 0 right / 1 left, d2 = actors to try (bit each),
; d5 / a2 = the player, a1 = the weapon -> d0 = bits of the actors it reaches (Z set: none)
strike_test:
            movem.l d1-d7/a0,-(sp)
            moveq   #0,d0
            move.w  v_ax(a5,d5.w),d3
            add.w   A_BX0(a2),d3            ; the player's left
            move.w  v_ax(a5,d5.w),d4
            add.w   A_BX1(a2),d4            ; and right
            move.w  d3,d6
            add.w   d4,d6
            asr.w   #1,d6                   ; its middle
            tst.w   d1
            bne.s   .lf
            move.w  d6,d3                   ; right: the middle .. the right + reach
            add.w   TL_TILE(a1),d4
            bra.s   .yy
.lf         sub.w   TL_TILE(a1),d3          ; left: the left - reach .. the middle
            move.w  d6,d4
.yy         move.w  d3,v_sbox(a5)
            move.w  d4,v_sbox+2(a5)
            move.w  v_ay(a5,d5.w),d3        ; from the reach above its head (the swing's arc)
            add.w   A_BY0(a2),d3
            sub.w   TL_TILE(a1),d3
            move.w  d3,v_sbox+4(a5)
            move.w  v_ay(a5,d5.w),d3
            add.w   A_BY1(a2),d3
            move.w  d3,v_sbox+6(a5)
            move.w  d5,d7                   ; the player
            move.l  H_ACTORS(a4),d3
            lea     0(a4,d3.l),a0
            moveq   #0,d6
.j          cmp.w   H_NACT(a4),d6
            bge.s   .done
            cmp.w   #32,d6
            bge.s   .done
            btst    d6,d2
            beq.s   .nx
            move.w  d6,d5
            lsl.w   #ACTV_SHIFT,d5
            cmp.w   d7,d5
            beq.s   .nx
            tst.w   v_vis(a5,d5.w)
            beq.s   .nx
            tst.w   A_OFF(a0)
            bne.s   .nx
            move.w  v_ax(a5,d5.w),d3
            add.w   A_BX0(a0),d3
            cmp.w   v_sbox+2(a5),d3
            bgt.s   .nx
            move.w  v_ax(a5,d5.w),d3
            add.w   A_BX1(a0),d3
            cmp.w   v_sbox(a5),d3
            blt.s   .nx
            move.w  v_ay(a5,d5.w),d3
            add.w   A_BY0(a0),d3
            cmp.w   v_sbox+6(a5),d3
            bgt.s   .nx
            move.w  v_ay(a5,d5.w),d3
            add.w   A_BY1(a0),d3
            cmp.w   v_sbox+4(a5),d3
            blt.s   .nx
            bset    d6,d0
.nx         lea     ACT_SIZE(a0),a0
            addq.w  #1,d6
            bra.s   .j
.done       movem.l (sp)+,d1-d7/a0
            tst.l   d0
            rts

; Z clear in a tile world with tools (the space bar menu)
hud_tools:  tst.w   v_tmode(a5)
            beq.s   .r
            move.l  a0,-(sp)
            move.l  v_tiles(a5),a0
            tst.w   T_NTOOL(a0)
            move.l  (sp)+,a0
.r          rts

; ============================================================================
;  ptplayer 6.4 by Frank Wille (public domain - ptplayer/LICENSE).
;  Unmodified except that its closing "end" directive is commented out.
;  Single section, PC-relative with its own base register, so it is
;  position independent like the rest of the engine. Every entry point
;  used here (_mt_install, _mt_init, _mt_end, _mt_playfx) saves a4/a5.
; ============================================================================
            even
            include "ptplayer/ptplayer.asm"

; ============================================================================
;  chip data
;  The engine is loaded into chip RAM, so the copper list and the sprite data
;  can live in it. init_display / set_bpl / place_sprites / build_grad write
;  the 0 words below at run time (reach them as label-V-128(a5)).
; ============================================================================
            cnop    0,8
; an empty sprite (control words 0): every sprite pointer starts here
null_spr:   dc.l    0,0

; the copper list (COP1LC): pairs of (register, value) words, ended by $ffff,$fffe
copper:
; BPL1PTH / BPL1PTL .. BPL8PTH / BPL8PTL ($0e0..$0fe): the 8 bitplane pointers
cop_bpl:    dc.w    $00e0,0,$00e2,0
            dc.w    $00e4,0,$00e6,0
            dc.w    $00e8,0,$00ea,0
            dc.w    $00ec,0,$00ee,0
            dc.w    $00f0,0,$00f2,0
            dc.w    $00f4,0,$00f6,0
            dc.w    $00f8,0,$00fa,0
            dc.w    $00fc,0,$00fe,0
; SPR0PTH / SPR0PTL .. SPR7PTH / SPR7PTL ($120..$13e): the 8 sprite pointers
cop_spr:    dc.w    $0120,0,$0122,0
            dc.w    $0124,0,$0126,0
            dc.w    $0128,0,$012a,0
            dc.w    $012c,0,$012e,0
            dc.w    $0130,0,$0132,0
            dc.w    $0134,0,$0136,0
            dc.w    $0138,0,$013a,0
            dc.w    $013c,0,$013e,0
cop_ddf:    dc.w    $01fe,0,$01fe,0,$01fe,0 ; the HUD's DDFSTRT / DDFSTOP / FMODE: AGA always, OCS the
                                            ; first two for a narrow map (else no-ops)
cop_mods:   dc.w    $0108,0,$010a,0,$0102,0 ; modulos and fine scroll from the top (tile world: HUD strip)
cop_diw:    dc.w    $008e,$2c81,$0090,$2cc1 ; DIWSTRT / DIWSTOP: shake_diw moves them (DO 51)
cop_grad:   dc.w    $ffff,$fffe             ; sky lines are built here at run time
            ds.b    256*20+32+128           ; AGA: wait + 4 moves per line; + the tile world split

; a title / end screen's copper list (scr_open fills in the 0 words): its buffer's
; 8 bitplane pointers, 8 empty sprites, BPLCON0 for its planes, no modulos or scroll
            cnop    0,4
scr_cop:    dc.w    $00e0,0,$00e2,0,$00e4,0,$00e6,0
            dc.w    $00e8,0,$00ea,0,$00ec,0,$00ee,0
            dc.w    $00f0,0,$00f2,0,$00f4,0,$00f6,0
            dc.w    $00f8,0,$00fa,0,$00fc,0,$00fe,0
            dc.w    $0120,0,$0122,0,$0124,0,$0126,0
            dc.w    $0128,0,$012a,0,$012c,0,$012e,0
            dc.w    $0130,0,$0132,0,$0134,0,$0136,0
            dc.w    $0138,0,$013a,0,$013c,0,$013e,0
            dc.w    $0100,0
            dc.w    $0108,0,$010a,0,$0102,0
            dc.w    $008e,$2c81,$0090,$2cc1
            dc.w    $ffff,$fffe

; a copy of each channel's sprite while the HUD strip hides its top rows (spr_under)
            cnop    0,8
spr_cut:    ds.b    8*ATT_OFF

; the engine variables (v_*: per-actor records, then the scalars). a5 = V+128,
; so the per-actor fields at -128..-1 fit a signed byte displacement.
            cnop    0,4
V:          ds.b    V_SIZE+128              ; a5 = V+128 all the time
; the supervisor stack (a7 = stack_top at the start of each game and level)
            cnop    0,4
stack:      ds.b    2048                    ; 2 KB
stack_top:                                  ; a7 starts here (the stack grows down)
; ADAM appends the game data block (H_* header) here; a4 = data_start
            cnop    0,8
data_start:                                 ; a4 = here: the 'ADAM' header
