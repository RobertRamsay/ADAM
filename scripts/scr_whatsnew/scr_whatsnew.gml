/// ADAM - "What's new" panel, shown once per version after the launch machine picker
/// (people who used ADAM before), and any time from the Learn ADAM menu.
///
/// For each release: add an entry at the TOP of whatsnew_entries() with the new
/// ADAM_VERSION (scr_about). If there is no entry for ADAM_VERSION the panel
/// does not pop up by itself.

function whatsnew_entries()
{
    return [
        {
            ver : "1.6.1",
            items : [
                "Example games: new graphics in all 11. The heroes, creatures and ships are redrawn, and the platform heroes have proper idle, run, jump and fall animations.",
                "Example games on the Amiga 1200: most have new painted backdrops that make use of its extra colours.",
                "The Amiga 500/600 heroes are 16-colour sprites. Open one on the Sprites page to see how it is drawn.",
                "Dig Deep has new tiles, and one slime fewer, because the 16-colour miner uses two of the Amiga's sprites.",
                "The rules and controls are the same. To see the new graphics, open the example again from the Home page: copies you saved yourself are not changed."
            ]
        },
        {
            ver : "1.6.0",
            items : [
                "Sprites page: 16-colour sprites. Set 'Colours' to 16 and a sprite can use 15 colours and see-through instead of 3. Two of the Amiga's sprites are joined to show it, so up to 4 fit on the screen (3 in a tile world or a game that scrolls sideways) and they share one set of 15 colours. As a BOB it uses the nearest backdrop colours.",
                "Import picture or sheet: switch on '16-colour sprites' to bring your pictures in with up to 15 colours.",
                "Logic page: WHEN 'Second button is pressed'. It is the second button of a 2-button joystick, the blue button of a CD32 pad, or X and Return on the keyboard (change the keys on the Build page).",
                "Actors page: 'Jumps with'. A platform player can jump with button 2, so fire is free for shooting or digging. Up still jumps too.",
                "Logic page: DO 'Shake the screen'. Pick how far it moves side to side (X) and up and down (Y), and for how long. In a tile world or a scrolling game the HUD stays still.",
                "Backdrop page: a Cycling tab. Pick a run of colours and they move round by themselves, so water flows, lava glows and lights chase, on the backdrop and on tiles. Up to 4 runs, each with its own speed. Deep Dive's water shows it.",
                "Home page: 'High scores'. After each game the five best scores are shown, and a player who gets in enters three letters. They last until the Amiga is switched off.",
                "Home page: 'Actors stay out of the HUD'. Bouncers, patrols, chasers and the player turn round or stop at the edge of the score panel instead of going over it. It is on for new games; switch it on in the games you already have.",
                "Build page: 'P pauses the game'. The game, its music and its sounds stop until P is pressed again. It is on for new games; switch it on in the games you already have.",
                "Fixed: on the Amiga 1200, a palette fade in a game with a copper sky made the whole picture jump down.",
                "Fixed: in tile worlds and scrolling games, sprites at the top were drawn over the score. They now go behind it.",
                "Games saved in 1.6.0 that use these will not open properly in an older ADAM."
            ]
        },
        {
            ver : "1.5.0",
            items : [
                "Logic page: show a message. DO 'Show a message' types your text out in a box, a page at a time. The game stands still while it is up and the music plays on. The typing panel shows how it will look on the Amiga.",
                "Logic page: ask a question. DO 'Ask a question' gives up to 4 answers to pick from, and your rules can act on the pick. Shops, talking characters and choices are now possible; the quick recipe 'A shop: pay with gold' builds one for you.",
                "Logic page: variables. The new Variables tab holds up to 8 numbers of your own, such as gold or keys. Rules can add, take, set or roll them, WHEN a variable becomes a number, and IF lines can check them. They last the whole game.",
                "UI page, HUD: show a variable as a number, a bar or a row of icons. Health can be a bar too.",
                "Actors page: bosses. Switch on 'This is a boss' for a name and a health bar on the screen, with its own music if you like. The level's song comes back when the boss is gone.",
                "Find: press Ctrl+F, or the Find button at the top, and type what you are looking for. It finds pages, settings, rules and your own actors, sprites and songs, and takes you there.",
                "A1200: scrolling games with 64 colours, such as Nebula Strike and Jade Serpent, are now drawn correctly. Build your game again to get the fix.",
                "Undo keeps your rules, HUD and bosses on the right variables, songs and actors, whichever page you undo on."
            ]
        },
        {
            ver : "1.4.2",
            items : [
                "UI page, HUD: icons. Any HUD field can show a small picture (8 x 8 or 16 x 16, drawn on the new 'Field icon' tab) before its label, such as a star before SCORE. Switch on 'Repeat' and lives, health, items, the goal, the level or the counter show as a row of icons instead of a number: three hearts for three lives, with an 'Empty' picture for the ones you've lost.",
                "UI page, HUD: your own picture. The new 'Panel picture' tab lets the HUD strip show a part of the picture you imported on the Screens tab instead of the backdrop. Drag a box over your HUD art and it appears in the game, in the nearest backdrop colours. One picture can hold your title screen, end screens and HUD.",
                "UI page, Screens tab: title and end screens. Import one picture (IFF, PNG, BMP or GIF) and cut a title screen, a game over screen, a level complete screen and a game complete screen from it, each with its own colours, music and text over it if you want.",
                "Actors stage and Tiles map: a snap grid. Switch on Grid under the stage or the map and pick 4, 8, 16 or 32 pixels. Dragged actors snap to it; hold Ctrl to place one anywhere.",
                "HUD in a shoot 'em up: the HUD of a scrolling game is always at the top, and the UI page now shows it there and builds its picture from the top of the backdrop, even with 'Bottom' picked.",
                "Update alert: when a newer ADAM is out, a badge in the status bar says so for the rest of the session, and About ADAM has a button to get it.",
                "Page tutorials: press F1 on a page for its tour. The tours now cover the newer features: the snap grid, places and speeds on each level, solid actors, touch and bouncy tiles, the sprite colour pairs chart, and title and end screens."
            ]
        },
        {
            ver : "1.4.1",
            items : [
                "Actors page: a speed for each level. Set 'Places on level' to a level and change Speed there: the actor goes at that speed on that level only. Levels you do not change keep its usual speed.",
                "Sprite colour pairs: when there are more colour sets than pairs, ADAM now plans which actors share, so the ones with the closest colours share and a lone actor gets a tile world's single sprite.",
                "Actors page: a 'Sprite colour pairs' chart shows each pair's 3 colours and the actors on it. An actor shown in borrowed colours has a yellow '!' on the stage, and 'Use ...'s colours' under its settings fixes it in one click (you can Undo it)."
            ]
        },
        {
            ver : "1.4.0",
            items : [
                "Actors page: 'On levels' - a switch for each level, so an actor can skip levels: a moving enemy only on levels 3, 4 and 6. 'Joins on level' and 'Leaves after level' still set a run of levels.",
                "Tiles page: 'Bouncy (a spring)' - a platform player that lands on the tile springs up higher than its jump, and the tile's sound plays. Push left or right in the air to bounce off it. Springs, trampolines, mushrooms.",
                "Actors page: in a tile world the cast title is no longer cut off (it reads 'Cast (disk 7 / 7)'), and hovering over an actor marked 'Colours shared!' explains how sprites share colours in pairs.",
                "Actors page: in a tile world the tiles are shown dimmed, so the actors stand out while you place them. The Tiles page and your game still show them in full colour.",
                "Dig Deep: the 'SPACE:TOOLS' hint in its HUD is light green, so it stands out from the grey stone behind it."
            ]
        },
        {
            ver : "1.3.9",
            items : [
                "The backdrop, tile map, levels and copper sky are shown in their full colours again in the editor - since 1.3.7 they were drawn at half brightness. (Your games were never affected.)"
            ]
        },
        {
            ver : "1.3.8",
            items : [
                "Actors can start in a different place on each level: show level 2 or later (Actors page 'Places on level', or the Tiles page 'Map for' in a tile world) and drag them - level 1 and the other levels keep their places. 'Same as level 1' puts one back.",
                "'Send actor back to start' (and a hurting tile) sends it back to its place on the level being played.",
                "Tiles page: picking another level moves the view to where the player starts on it."
            ]
        },
        {
            ver : "1.3.7",
            items : [
                "Tiles page: 'When touched' - a tile can be taken (gems, coins: points, sound and the goal counter, without using any of a tile world's 7 actors) or hurt the player (spikes, lava).",
                "Logic page: WHEN 'The level's goal is reached' - show the exit door when everything is collected, then a 'Go to the next level' rule ends the level when the player touches it.",
                "Levels page: each level can have its own goal - collect 10 gems on level 1 and 15 on level 2 (0 = the same as level 1).",
                "Games: collecting something no longer pauses the game for a moment - the HUD now redraws only the numbers that change, and its text is drawn faster.",
                "Games: no more flash of garbage when a tile world goes from a level to the next level's card.",
                "The editor draws its pages faster and slows down to save power when you are not using it."
            ]
        },
        {
            ver : "1.3.6",
            items : [
                "Fixed: games built with ADAM 1.3.5 loaded and then stopped on a dark blue screen. Sorry! Build your game again with 1.3.6 and it plays as before.",
                "Everything new in 1.3.5 is still here: 'Leaves after level', copies placed on the map, and 'Go to the next level'."
            ]
        },
        {
            ver : "1.3.5",
            items : [
                "Actors page: 'Leaves after level' next to 'Joins on level', so each level can have actors of its own - a room of its own in a tile world. The Levels page and the Tiles page map show only the actors on the level you pick.",
                "Actors page: 'Each copy placed on the map'. Give an actor Copies and drag every copy to a place of its own - ten gems or a row of spikes from one actor, and one rule 'WHEN Player touches Gem' works for every one of them.",
                "Logic page: a new action, 'Go to the next level' - touch the exit and on you go (the last level wins the game).",
                "Fixed: a rule naming an actor that is not on the disk (a tile world takes 7 actors) was turned into a rule about the player, so 'touches Spikes' could become 'touches anything'. Such rules are now left out, with a warning on the Build page, and the Actors page greys out actors that do not fit."
            ]
        },
        {
            ver : "1.3.4",
            items : [
                "Keyboard controls: the Build page's Keys panel sets two keys each for up, down, left, right and fire (cursor keys and WASD, Space and left Shift to start with). The game reads the Amiga keyboard itself, so they work the same on a real Amiga and in any emulator.",
                "Tiles page: 'Fixed screen' - a tile world played on one 320 x 256 screen, with no camera panning.",
                "Actors page: 'Solid (a wall)' - a wall, block or locked door the player cannot walk, jump or fall through, and stands on. Touch rules still work, so a key can open a door (Hide actor).",
                "Actors page: 'Collision box' - trim pixels off the sides and top of an actor's box (shown dotted on the stage), so arms, hair or ears do not count in touches, walls and platforms. Gem Hunter has a crate to try it.",
                "Actors page: jump strength for the platform player. UI page: a HUD field's number can have a colour of its own.",
                "Build page: AMULET can now be the emulator for Build and play.",
                "Platforms: a faller only lands on a platform from above, a platform player no longer steps up onto one-tile blocks, and column sides are walls right up to the top.",
                "Levels page: in a tile world the switch now just says 'Levels' - each level can have its own map (Tiles page, 'Map for')."
            ]
        },
        {
            ver : "1.3.3",
            items : [
                "A new look: gunmetal panels with silver rims, satin metal buttons that sink when pressed and a brushed-metal background. Layouts are unchanged.",
                "Build page: 'A steady 25 frames a second' - a busy game that cannot keep up 50 moves at one even pace instead of wavering.",
                "Example games: arcade redraws of Deep Dive, Firefly Night, Dig Deep, Torchlight, Gem Hunter and Piston Pass, and shaded new art for the shoot 'em ups. Starfire's A500 / 600 version is lighter, and Nebula Strike's waves now snake across the screen one wave at a time.",
                "Home > Community: 'Submit your game' sends your game's title and a link to its project to be listed.",
                "Crash reports: if ADAM ever crashes, the next start asks whether to send a short report (the error, version and page - nothing else). You can switch the question off."
            ]
        },
        {
            ver : "1.3.2",
            items : [
                "Sprites page: 'Import picture or sheet...' loads a PNG, JPG, GIF, BMP or Amiga IFF picture or brush and cuts a sprite sheet into frames - set the cell size, margins, spacing and see-through colour. Pictures with a palette (IFF, 8-bit PNG, GIF, BMP) can keep the colour numbers you drew with, so sprite colours 17-19 land on pens 1-3.",
                "Backdrop page: an IFF, 8-bit PNG, GIF or BMP picture that fits the backdrop's colours now comes in with its own palette and pixels, exactly as drawn.",
                "Columns: an actor can 'Reach the floor' - a pillar or piston drawn right down to the bottom of the screen, whose sides are walls. ADAM Pro sprites can be 128 or 256 high for a column's whole picture.",
                "Patrols can 'Ease in and out', slowing at each end like a piston, and can go diagonally at 45 degrees.",
                "Logic page: new DOs - stop an actor where it is, start it moving again, start the level again. A new WHEN - fire pressed with the stick held up, down, left or right. IF lines can check the counter (is, at least, below a number). The fire button now sets off one rule card per press.",
                "New example game: Piston Pass (free) - stop the pistons in turn to make a way across.",
                "Home page: a Community button with games made in ADAM."
            ]
        },
        {
            ver : "1.3.0",
            items : [
                "Logic page: new WHENs - an actor reaches an edge, an actor hits the scenery, the counter reaches a number, the time runs out. New DOs - add one to the counter, lose or add health, bounce an actor back, stick one actor to another and let go, stop all sounds, pause and resume the music. IF lines can now ask where an actor is: above, below, level with, left of or right of another (stomp an enemy only from above).",
                "Health and time limits: give each life some health (Home page) and each level a time limit (Levels page). They show on the score row, or as Health, Time left and Counter fields on a custom HUD.",
                "Moving platforms: any actor can be 'stood on' - ride a lift or a ferry. Patrols can be given a distance, and the Actors page shows platform tops and how far each patrol goes.",
                "Tile worlds with levels: each level can have a map of its own (Tiles page, 'Map for'), and big games can keep level maps on a second disk.",
                "Testing: God mode on the Build page (lives never run out, F8 skips a level) and a Test button on each level to start straight on it.",
                "Example games: rounder, shaded sprites and better animations - Gem Hunter has a new cast, and Dig Deep's miner bends into each dig.",
                "The editor allows 128 rules, as the Amiga does. Clicking overlapping actors picks the one in front; the Sound page's preview plays in both speakers.",
                "On the Amiga: a damaged disk is read again before the game gives up (a yellow screen instead of a crash), and 'Move actor to a random spot' in a tile world picks a clear spot in view."
            ]
        },
        {
            ver : "1.2.1",
            items : [
                "Page tutorials (Learn ADAM, or F1) now cover everything ADAM Lite can do: BOBs, shots, flyers and enemy fire, pick up and throw, shoot 'em up maps with stamps and spawners, scrolling, items and recipes, AND DO and IF lines, palettes, tools, Hit and Die animations, the Patch synth, sample loops, note effects and more. Each step opens the right tab for you.",
                "Fixed: deleting a song now renumbers the 'Play music' rules, so they keep playing the same songs.",
                "Fixed: removing a level now moves the later levels' music, palette and 'Joins on level' actors up with them.",
                "Fixed: Undo after deleting a palette also puts back the 'Switch palette' rules that used it.",
                "Fixed: using fewer colours (or switching an A1200 project to the A500 / A600) now moves tile pictures and hill colours to the nearest colour left, as it already did for the backdrop."
            ]
        },
        {
            ver : "1.2.0",
            items : [
                "Home page: How it works and the Example games now sit side by side, and every example game shows a picture of its first screen (the A1200 version's picture when the A1200 is picked). Double-click an example game to build it and play it straight away.",
                "Animated tiles (Pro): water, lava, torches and lights that move on their own. On the Tiles page, give a tile 2 to 8 pictures in its Animation box, with a speed and Loop or Ping-pong; the tile still behaves as itself (solid, dig, ladder...). The water and torches in Dig Deep show how.",
                "Flash the player: the DO 'Flash the player' (it used to flash the screen) now makes the player blink instead, the same blink a hit gives. No more flashing screens.",
                "Faster BOBs: the blitter now only draws the part of each BOB that has pixels in it, so busy games with many BOBs drop far fewer frames - Starfire on the A1200 keeps up almost all the time.",
                "Small screens: on a laptop screen, or a window smaller than 1280 x 720, ADAM now shrinks to fit instead of running off the bottom of the screen, and every page keeps the same layout. The Sound page's Play sound button always stays in view.",
                "Fixed: lowering the bitplanes on the Backdrop page (or switching an A1200 project to the A500 / A600) no longer leaves a custom HUD in colours that are gone."
            ]
        },
        {
            ver : "1.1.0",
            items : [
                "Lite and Pro now have the same features. Pro raises the limits (16 frames per animation instead of 6, sprites and BOBs up to 64 x 64 instead of 32 x 32, 32 actors on the disk instead of 12, 128 sprites instead of 64, 64 sounds instead of 8, 512 tile types instead of 96) and adds extra example games and lessons.",
                "Animate page: named animations for every actor - Idle, Walk, Jump, Fall, Hit and Die - with Loop, Once or Ping-pong, 8 directions, Fire animations for the joystick, a library to drag animations between actors, and a Test mode. The sprite editor has onion skin.",
                "Tile worlds (Tiles page): build a big scrolling map from tiles, then dig, build, climb ladders, swing a sword and switch tools with the space bar. Try the Dig Deep example (Pro).",
                "Shoot 'em ups: scrolling backdrops and tile maps, flyers with flight patterns, enemy fire, homing missiles, power-ups, options that follow you, spawners and big bosses. Three new Pro examples - Nebula Strike, Starfire and Jade Serpent - and Lesson 6, Sky Raid.",
                "Items and recipes (Logic page, Items tab): keys, potions and anything else the player picks up, used up or kept, combined into new items, with IF lines on rule cards (\"IF the player has the KEY\"). The Torchlight example and Lesson 8 show how (Pro).",
                "UI page: design your own HUD - a framed panel in your game's colours, fonts and fields for score, lives, items and more - and, in its Loading screen tab, a loading picture with a progress bar and pictures that appear as it loads (Lesson 7).",
                "Named palettes: switch or fade the whole picture to another palette from a rule (night falls, a red alert), and pick the palette each level starts with.",
                "Sound and music: a new Patch synth with three oscillators, a filter, envelopes, LFOs and effects; up to 64 sounds in folders (only the sounds your game uses go on the disk); a much improved music editor; and level music can go on a second disk when a game is too big for one.",
                "New rule parts: shoot, throw, pick up, spawn, play an animation, switch palette, give / take / make / drop items, and WHENs for hits, animation ends, items, auto-fire and more.",
                "The A1200 versions of the example games use the A1200's extra colours for smooth gradients instead of dithering.",
                "Flash the screen now flashes mid red instead of white, which is easier on the eyes."
            ]
        },
        {
            ver : "1.0.1",
            items : [
                "FS-UAE, the free Amiga emulator, now comes with ADAM: Build & play works straight after installing. On Windows it is included; on a Mac, ADAM downloads the right one for your Mac the first time. (If you picked your own FS-UAE with Find, ADAM keeps using it.)",
                "Quit from full screen: rest the mouse on the ADAM ball (top left) and it turns into an X - click it to close ADAM. Your work is kept and opens again next time.",
                "Questions such as \"Quit ADAM?\" and \"Start a new project?\" now appear in ADAM's own panel, with Enter for yes and Esc for cancel.",
                "Fixed: on some older graphics cards ADAM could go black when you came back to it from a game running full screen.",
                "ADAM uses far less graphics memory (about half on a 4K screen), so it runs better on older PCs.",
                "ADAM now tells you when a new version is out, with a small card and a link to it. Turn it off on Home > Studio > Check for updates.",
                "This What's new panel. Open it again any time from the Learn ADAM menu."
            ]
        },
        {
            ver : "1.0.0",
            items : [
                "The first release of ADAM: paint a backdrop and copper sky, draw sprites, place actors, write WHEN / DO rules, make sounds, music and levels, then build a bootable Amiga disk for the A500/600 or A1200."
            ]
        }
    ];
}

/// True when there are notes for the version that is running
function whatsnew_has_current()
{
    var _e = whatsnew_entries();
    for (var i = 0; i < array_length(_e); i++)
    {
        if (_e[i].ver == ADAM_VERSION) { return true; }
    }
    return false;
}

/// After the launch machine picker: new users get the tour instead; people who
/// used an earlier version see the notes once (until "Don't show again")
function whatsnew_after_launch(_new_user)
{
    if (_new_user)
    {
        whatsnew_seen = ADAM_VERSION;
        settings_save();
        return;
    }
    if (whatsnew_seen != ADAM_VERSION && whatsnew_has_current())
    {
        whatsnew_open(false);
    }
}

/// _manual: opened from the Learn ADAM menu (just a Close button)
function whatsnew_open(_manual)
{
    whatsnew_active = true;
    whatsnew_manual = _manual;
    whatsnew_anim = 0;
    ui_popup_open = false;
    ui_focus = "";
    tut_offer_on = false;
    ds_map_replace(ui_scroll, "whatsnew_scroll", 0);
}

/// The panel, drawn over the page while whatsnew_active
function whatsnew_draw(_gw, _gh)
{
    if (!whatsnew_active) { return; }
    whatsnew_anim = lerp(whatsnew_anim, 1, 0.15);
    var _a = whatsnew_anim;
    ui_force_input = true;

    draw_set_alpha(0.7 * _a);
    draw_rectangle_colour(0, 0, _gw, _gh, c_black, c_black, global.TH.bg_bot, global.TH.bg_bot, false);
    draw_set_alpha(1);

    var _w = min(720, _gw - 80);
    var _h = min(600, _gh - 100);
    var _x1 = floor((_gw - _w) / 2);
    var _y1 = floor((_gh - _h) / 2) + round((1 - _a) * 20);
    var _x2 = _x1 + _w;
    var _y2 = _y1 + _h;
    ui_panel(_x1, _y1, _x2, _y2, "");

    // ---------- header ----------
    draw_boing(_x1 + 24, _y1 + 20, 48, _a);
    ui_text(_x1 + 88, _y1 + 12, "What's new", c_white, fa_left, fa_top, global.f_hero, _a);
    ui_text(_x1 + 90, _y1 + 62, "ADAM " + ADAM_VERSION, global.TH.text_dim, fa_left, fa_top, global.f_body, _a);

    // ---------- the notes, newest first, scrolling ----------
    var _tx1 = _x1 + 20;
    var _ty1 = _y1 + 90;
    var _tx2 = _x2 - 20;
    var _ty2 = _y2 - 70;
    ui_inset(_tx1, _ty1, _tx2, _ty2, 8);
    ui_register("whatsnew_text", _tx1, _ty1, _tx2, _ty2, "What's new|The changes in each version of ADAM, newest first. Scroll with the mouse wheel or drag the bar on the right.");
    var _entries = whatsnew_entries();
    var _bw = _tx2 - _tx1 - 44 - 22;
    draw_set_font(global.f_body);
    var _ch = 16;
    for (var i = 0; i < array_length(_entries); i++)
    {
        _ch += 34;
        for (var j = 0; j < array_length(_entries[i].items); j++)
        {
            _ch += ceil(ui_sh_ext(_entries[i].items[j], _bw)) + 10;
        }
        _ch += 14;
    }
    var _off = ui_scroll_begin("whatsnew_scroll", _tx1, _ty1, _tx2, _ty2, _ch);
    var _cy = _ty1 + 16 - _off;
    for (var n = 0; n < array_length(_entries); n++)
    {
        var _e = _entries[n];
        var _hc = global.TH.text_dim;
        if (_e.ver == ADAM_VERSION) { _hc = global.TH.accent2; }
        ui_text(_tx1 + 16, _cy, "ADAM " + _e.ver, _hc, fa_left, fa_top, global.f_title, _a);
        _cy += 34;
        for (var m = 0; m < array_length(_e.items); m++)
        {
            var _s = _e.items[m];
            draw_set_colour(global.TH.accent);
            draw_set_alpha(_a);
            draw_circle(_tx1 + 26, _cy + 10, 3, false);
            draw_set_alpha(1);
            ui_text_wrap(_tx1 + 38, _cy, _s, global.TH.text, _bw, global.f_body, _a);
            draw_set_font(global.f_body);
            _cy += ceil(ui_sh_ext(_s, _bw)) + 10;
        }
        _cy += 14;
    }
    ui_scroll_end("whatsnew_scroll", _tx1, _ty1, _tx2, _ty2, _ch);

    // ---------- buttons ----------
    var _by = _y2 - 54;
    var _later = false;
    var _never = false;
    if (whatsnew_manual)
    {
        if (ui_button("whatsnew_close", _x2 - 140, _by, 120, 36, "Close", "Close|Goes back to ADAM. Esc does the same.", BTN_ACCENT)) { _later = true; }
        ui_text(_x1 + 24, _by + 18, "Press Esc to close.", global.TH.text_faint, fa_left, fa_middle, global.f_small, _a);
    }
    else
    {
        if (ui_button("whatsnew_never", _x2 - 20 - 190, _by, 190, 36, "Don't show again", "Don't show again|Closes this, and it will not open by itself again until the next version of ADAM. It is always in the Learn ADAM menu.", BTN_ACCENT)) { _never = true; }
        if (ui_button("whatsnew_later", _x2 - 20 - 190 - 10 - 140, _by, 140, 36, "Read later", "Read later|Closes this for now. It opens again next time you start ADAM.", BTN_NORMAL)) { _later = true; }
        ui_text(_x1 + 24, _by + 18, "Esc = Read later", global.TH.text_faint, fa_left, fa_middle, global.f_small, _a);
    }
    if (keyboard_check_pressed(vk_escape)) { _later = true; }
    ui_force_input = false;

    if (_never)
    {
        whatsnew_active = false;
        whatsnew_seen = ADAM_VERSION;
        settings_save();
    }
    else if (_later)
    {
        whatsnew_active = false;
    }
}
