/// ADAM - tutorials: a full guided tour plus a mini tour per page

function tut_step(_tab, _target, _title, _body)
{
    return { tab : _tab, target : _target, title : _title, body : _body };
}

/// Builds tut_steps, every step of every page in top-bar order (Create event).
/// Each step's target is the id string a control passes to ui_register /
/// ui_button etc. (for example "top_machine", "bd_canvas"); "" = no control,
/// the card sits in the middle. Renaming a control's id breaks its step
/// silently - the step then shows with no highlight, so search for the id here.
function tut_init()
{
    tut_steps = [
        // ---------- HOME ----------
        tut_step(WS_HOME, "", "Welcome to ADAM", "You are going to make a real Amiga game without writing a single line of code. This tour visits every page. Use Next and Back, or the arrow keys. Press Esc to leave at any time."),
        tut_step(WS_HOME, "top_machine", "Your Amiga", "This is the machine your game is made for: the Amiga 500/600 (OCS/ECS, 1MB) or the Amiga 1200 (AGA, 2MB). Click it any time to switch. The 1200 allows many more colours."),
        tut_step(WS_HOME, "home_example", "Try an example first", "Click one of the finished games in the Example games list to load it - Gem Hunter, Deep Dive, Star Catcher or Dodge Ball to start with - or double-click one to build it and play it straight away. They are a great way to see how everything fits together. You can start a New project any time."),
        tut_step(WS_HOME, "home_card_0", "Every editor, in order", "Each row of How it works is one of ADAM's pages, in the same order as the top bar: paint a backdrop or a tile world, set up levels, draw sprites, place and animate actors, design the HUD, write rules, add sounds and music, then build. Click any row to jump to that page - the last one starts this tour."),
        tut_step(WS_HOME, "home_name", "Name your game", "Give your game a name. It is also used for the file names when you save and build."),
        tut_step(WS_HOME, "home_lives", "Lives and score", "Choose how many lives the player gets and where the score and lives are shown. A rule on the Logic page takes lives away."),
        tut_step(WS_HOME, "home_health", "Health", "Give each life some health: 'Lose health' rules take a little at a time, and only at 0 does a life go. 'Add health' gives some back. Leave it at 0 for one hit, one life."),
        tut_step(WS_HOME, "home_over", "Messages", "These messages appear when the game ends. The player presses fire to play again."),
        tut_step(WS_HOME, "home_helpers", "Hover helpers", "Rest your mouse on anything and a helper line points to a bubble that explains it. Switch them off here (or with Helpers at the top) once you know your way around."),
        tut_step(WS_HOME, "home_scale", "Interface size", "Auto fits ADAM to your screen. Pick a size if you like things bigger; Ctrl + and Ctrl - change it anywhere, Ctrl 0 goes back to Auto. On a small laptop screen ADAM shrinks to fit."),
        tut_step(WS_HOME, "top_learn", "Learn ADAM", "Up here any time: the tutorial for the page you are on (or press F1), this tour, and lessons that build a whole game with you step by step."),
        tut_step(WS_HOME, "top_play", "Build and play", "When you want to try your game, click Build & play (or press F5) on any page. ADAM makes the Amiga disk and starts it in FS-UAE."),
        tut_step(WS_HOME, "top_undo", "Undo and Redo", "Made a mistake? Undo (Ctrl+Z) takes it back and Redo (Ctrl+Y) puts it back again. Every page keeps its own history, so undoing on one page never touches the others."),
        // ---------- BACKDROP ----------
        tut_step(WS_BACKDROP, "bd_canvas", "The backdrop", "This is your game's background: 320 x 256 pixels, the classic PAL Amiga low-res screen. Actors move on top of it. Left-click paints, right-click paints colour 0."),
        tut_step(WS_BACKDROP, "bd_tool_0", "Painting tools", "Brush, line, box, flood fill, text and colour pick. Alt-click picks a colour with any tool. The mouse wheel zooms in for detail."),
        tut_step(WS_BACKDROP, "bd_depth", "How many colours", "Every extra bitplane doubles the colours: 16 on the Amiga 500/600, up to 128 on the 1200. Colour 0 is also the border."),
        tut_step(WS_BACKDROP, "bd_pal", "The palette", "Click a colour to paint with it. The sliders below mix it from red, green and blue - 4096 colours on the 500/600 and 16.8 million on the 1200."),
        tut_step(WS_BACKDROP, "bd_import", "Import a picture", "Got artwork already? Import a PNG or JPG. ADAM fits it to the screen and chooses the best colours for it, with optional dithering."),
        tut_step(WS_BACKDROP, "bd_solid", "Ground colours", "Mark the colours of your grass, floors and platforms as ground. Platform players, hoppers and fallers walk along the top of them - up and down every hill."),
        tut_step(WS_BACKDROP, "bd_tab_pals", "Palettes", "Make named palettes - night, sunset, a red alert - from the main one with a quick look or by hand. A level can start with one, and the rule 'Switch palette' changes or fades to one during the game."),
        tut_step(WS_BACKDROP, "bd_tab_sky", "Copper sky", "The classic Amiga trick: the copper chip changes colour 0 on every line, painting a smooth sunset, sea or night sky behind your backdrop for free. Paint the sky areas in colour 0 to let it show."),
        // ---------- TILES ----------
        tut_step(WS_TILES, "tile_world", "What the game plays on", "The backdrop, a tile world - a big map of tiles, up to 256 x 256 (1024 x 1024 in ADAM Pro), that scrolls every way as the player moves, great for cave diggers and platformers - or a shoot 'em up map that the ship flies up."),
        tut_step(WS_TILES, "tile_tab_1", "Tile set", "Pick a tile size (8 x 8 to 64 x 64) and draw up to 96 kinds of tile (512 in ADAM Pro): grass, dirt, stone, gold, brick... Each says if it is solid, if it can be dug, how long it takes and what it scores."),
        tut_step(WS_TILES, "tile_tab_0", "Map", "Paint the map with the tile picked on the left. Box fills a rectangle, Pick grabs a tile from the map. Drag actors to place them anywhere in the world."),
        tut_step(WS_TILES, "tile_grid", "Snap to a grid", "Switch the Grid on to see lines over the map and pick how far apart they are (4, 8, 16 or 32 pixels). Actors you drag snap their top-left corner to it; hold Ctrl while dragging to put one anywhere. The grid is only in the editor, never in the game."),
        tut_step(WS_TILES, "tile_dig", "Dig and place", "The player digs with fire + a direction and puts tiles back with fire on its own - just like Terraria. Load the Dig Deep example to try it."),
        tut_step(WS_TILES, "tile_tab_2", "Tools", "Give the player tools to pick with the space bar in the game: a pickaxe to dig, a hammer to build, ladder parts or torches to put down, or a sword that strikes enemies (the rule WHEN 'The player's weapon strikes an actor')."),
        tut_step(WS_TILES, "tile_tool_3", "Stamps", "Drag a box over the map to copy a block of tiles - a temple, a tree, a gun platform - then click to stamp it down as often as you like. Save the ones you use often."),
        tut_step(WS_TILES, "tile_tool_4", "Spawners", "On a shoot 'em up map: click to put a spawner where a wave should start. When the view reaches it, it sends out copies of an actor - how many, how they fly and where from are on the right. (Pick 'A shoot 'em up map' above to see this tool.)"),
        tut_step(WS_TILES, "tile_maplvl", "A map for each level", "In a tile world with levels, each level can have a map of its own: pick the level under 'Map for' and click Own map - it starts as a copy of level 1's map. A level without one plays on level 1's map. (Switch levels on, with 2 or more, on the Levels page to see this.)"),
        tut_step(WS_TILES, "tile_anim_n", "Animated tiles", "ADAM Pro: a tile can show 2 to 8 pictures in turn - water, lava, torches. It shows its own picture, then the next tiles' in the set, and still behaves as itself. Pick the speed and Loop or Ping-pong."),
        tut_step(WS_TILES, "tile_touch", "Tiles you touch", "Taken: the player collects it just by touching it - gems and coins - with its points, sound and goal, and it turns into the tile it leaves behind. Hurts: touching it loses a life - spikes and lava. Neither uses up one of the tile world's 7 actors."),
        tut_step(WS_TILES, "tile_bounce", "Bouncy tiles", "A platform player that lands on a bouncy tile springs up higher than its own jump, and the tile's sound plays - springs, trampolines, mushrooms. Keep Solid on so it can be stood on."),
        // ---------- LEVELS ----------
        tut_step(WS_LEVELS, "lvl_on", "Levels", "Switch levels on for a game of up to 10 levels. Each one has its own hills for platform players, hoppers and fallers to walk on."),
        tut_step(WS_LEVELS, "lvl_canvas", "Shape the ground", "Drag across the picture to draw where the ground is, or right-drag to smooth it. The hills are drawn by the Amiga at the start of each level, so they cost almost no memory."),
        tut_step(WS_LEVELS, "lvl_gen", "Grow hills from a seed", "Every level starts from a seed number. The same seed always grows the same hills - change it and press Generate for a new shape."),
        tut_step(WS_LEVELS, "lvl_goal_on", "The level goal", "Show a counter like GEMS 00/20. The 'Count towards the level goal' action adds one, and reaching the target moves on to the next level."),
        tut_step(WS_LEVELS, "lvl_time", "Time limit", "Give a level a time limit in seconds. It counts down on the HUD; when it reaches 0, rules with WHEN 'The time runs out' fire - lose a life, or game over. A lost life starts the clock again."),
        tut_step(WS_LEVELS, "lvl_scroll", "Scrolling", "For a shoot 'em up: the backdrop scrolls the way the player flies - up, down, left or right - at the speed you set. Flyers come in from the edges and the hills can be switched off for space games."),
        tut_step(WS_LEVELS, "lvl_test_0", "Test a level", "Test plays the game from that level straight away, with no title screen - handy for checking level 7 without playing 1 to 6. It makes a test copy; your own disk is not changed. (Switch levels on to see the Test buttons.)"),
        tut_step(WS_LEVELS, "lvl_title_on", "Title and level cards", "A title screen before the game, a 'LEVEL 2 - PRESS FIRE' card between levels, and your Win message after the last one."),
        // ---------- SPRITES ----------
        tut_step(WS_SPRITES, "spr_slot_0", "Your sprites", "Sprites are the pictures for the things that move. At 16 x 24 with 3 colours (plus see-through) a sprite is one of the Amiga's hardware sprites. Bigger sizes - up to 32 x 32, or 64 x 64 in ADAM Pro - are drawn by the blitter as BOBs, in the backdrop's colours."),
        tut_step(WS_SPRITES, "spr_grid", "Draw pixels", "Left-click draws with the selected pen, right-click rubs out."),
        tut_step(WS_SPRITES, "spr_pen_0", "Three colours", "Pick a pen, then mix its colour with the sliders below. Every sprite has its own three colours."),
        tut_step(WS_SPRITES, "spr_name", "Name it", "Give each sprite a name - you will pick sprites by name on the Actors page."),
        tut_step(WS_SPRITES, "spr_op_fliph", "Quick changes", "Flip, shift, copy and paste the whole sprite with one click. Flip H makes a character face the other way."),
        tut_step(WS_SPRITES, "spr_onion", "Onion skin", "Shows the sprite before (or after) this one faintly under the grid, so each frame of an animation lines up with the last."),
        // ---------- ACTORS ----------
        tut_step(WS_ACTORS, "act_add", "Add actors", "Actors are the things in your game: the player, enemies, pickups. The first 8 use the Amiga's hardware sprites; ADAM draws the rest - and big ones - as BOBs with the blitter (12 actors in ADAM Lite, 32 in Pro). The first actor you add is your player."),
        tut_step(WS_ACTORS, "act_stage", "Place them", "Drag actors around the stage to choose where they start. Guide lines show the exact position while you drag."),
        tut_step(WS_ACTORS, "act_grid", "Snap to a grid", "Switch the Grid on and dragged actors snap their top-left corner to it - 4, 8, 16 or 32 pixels apart. Hold Ctrl while dragging to put one anywhere, or type an exact Start X and Y."),
        tut_step(WS_ACTORS, "act_plvl", "Places on each level", "Pick a level here and the stage shows that level's actors where they start on it. Drag one and it starts there on that level only; change its Speed and it goes at that speed there. 'Same as level 1' puts it back. (Switch levels on, with 2 or more, on the Levels page to see this.)"),
        tut_step(WS_ACTORS, "act_role", "Choose a behaviour", "This is the magic part: a Player follows the joystick, a Chaser hunts the player, Bouncers bounce and Still things stay put. No code needed."),
        tut_step(WS_ACTORS, "act_speed", "Speed", "How fast this actor moves. Try 1 or 2 for enemies to start with - you can always speed them up with a rule. With levels on, pick a level in 'Places on level' first to give it a speed of its own there."),
        tut_step(WS_ACTORS, "act_vis", "Hidden actors", "Actors can start hidden and appear later using the 'Show actor' action."),
        tut_step(WS_ACTORS, "act_lvl_0", "On levels", "Click the level numbers to choose exactly which levels this actor is on - only levels 3, 4 and 6, say. 'Joins on level' and 'Leaves after level' set a run of levels in one go. (Switch levels on to see this.)"),
        tut_step(WS_ACTORS, "act_bob", "BOBs", "Draw an actor with the blitter instead of a hardware sprite. BOBs can be big, use the backdrop's colours and don't take one of the 8 sprites - but each one is work for the Amiga, so keep them for where you need them."),
        tut_step(WS_ACTORS, "act_role", "Shots, flyers and more", "More behaviours for action games: a Shot is fired by the rule DO 'Shoot'; a Flyer comes in from an edge in a pattern (wave, zigzag, homing, a boss that stays); an Option follows the player and fires with it; an Effect plays once - an explosion. Enemies can fire by themselves, and Copies make one actor into a whole wave."),
        tut_step(WS_ACTORS, "act_boss", "A boss", "Switch this on and the HUD shows the actor's name and a bar of the hits it has left while it is about. Give it more Toughness, and music of its own if you like. (Pick an actor that is not the player or a shot to see it.)"),
        tut_step(WS_ACTORS, "act_carry", "Pick up and throw", "Switch on 'Can be carried' and the player picks this actor up with fire and throws it with fire again - a rock, a barrel, a bomb. Rules: WHEN 'Thrown or shot actor hits' and 'Player picks up actor'. (Pick an actor that is not the player or a shot to see it.)"),
        tut_step(WS_ACTORS, "act_standon", "Moving platforms", "Switch on 'Can be stood on' and a platform player lands on this actor and rides it. Make it Patrol left-right for a ferry or Patrol up-down for a lift, and set how far it patrols. (Pick an actor that is not the player or a shot to see it.)"),
        tut_step(WS_ACTORS, "act_patrol", "How far it patrols", "A patroller or bouncer goes this many 8-pixel steps from where it starts before turning back - guard a ledge, or make a lift that stops at the next floor. 0 = right across the screen. (Pick a patroller to see it.)"),
        tut_step(WS_ACTORS, "act_solid", "Walls and doors", "Solid makes an actor a wall, block or locked door: the player stops against it, bumps its head on it and can stand on it. Touch rules still work, so a key can open a door with Hide actor. (Pick an actor that is not the player or a shot to see it.)"),
        tut_step(WS_ACTORS, "act_boxside", "Collision box", "Trim the sides and top of an actor's collision box so only its body counts in touches, walls and platforms - not the empty corners of its picture. The stage shows the box as a dotted outline."),
        tut_step(WS_ACTORS, "act_pair0", "Sprite colour pairs", "The Amiga's 8 hardware sprites come in 4 pairs, and both sprites in a pair show the same 3 colours. This chart shows each pair's colours and the actors on it. An actor shown in borrowed colours gets a '!' on the stage - the 'Use ... colours' button fixes it in one click."),
        tut_step(WS_ACTORS, "act_anim", "Animation", "A quick two-frame animation: give an actor a second sprite and it flips between the two. For walk, jump, fire, hit and die animations in 8 directions, use the Animate page."),
        // ---------- ANIMATE ----------
        tut_step(WS_ANIMATE, "anim_mid_0", "Two joysticks", "The Moving joystick: Idle in the middle (click the stick) and an animation for each of the 8 ways it can move - people walking every way, a ship that veers and holds its lean (set it to Once). Hover a direction and the stick pushes that way."),
        tut_step(WS_ANIMATE, "anim_slot_0", "Frames", "Up to 6 frames each (16 in ADAM Pro). Click a frame - or the + after the last one - then click sprites in the bank to fill it in."),
        tut_step(WS_ANIMATE, "anim_bank_0", "The sprite bank", "All your sprites, ready to use as frames. Draw them on the Sprites page - there is room for 64 (128 in ADAM Pro)."),
        tut_step(WS_ANIMATE, "anim_rate", "Speed and style", "How long each frame stays on screen, and whether it loops, plays once or ping-pongs back and forth."),
        tut_step(WS_ANIMATE, "anim_mid_1", "With Fire", "The second joystick is for the player holding fire: Fire in the middle and fire + each direction - digging, shooting, swinging a sword. Its fire button lights up."),
        tut_step(WS_ANIMATE, "anim_tab_21", "Hit and Die", "These play once when a rule says so - DO 'Play an animation' - and hold the last frame: a flinch, a squash, a puff of smoke. The rule WHEN 'An animation ends' can then send the actor home or hide it."),
        tut_step(WS_ANIMATE, "anim_tab_2", "In air and Falling", "Walk is used by any direction without frames of its own. In air and Falling play while a platform player, hopper or faller jumps and drops."),
        tut_step(WS_ANIMATE, "anim_lib_tab_1", "Animation library", "Every animation your actors already have, playing live. Drag one onto any joystick slot - or onto Walk, In air or Falling - to copy it there. You can also drag one slot onto another."),
        tut_step(WS_ANIMATE, "anim_test", "Test it", "Switch Test on and drive the preview with the arrow keys, WASD or a gamepad, to see each animation as the Amiga will play it."),
        tut_step(WS_ANIMATE, "anim_flip", "Facing left", "Draw your frames facing right and switch this on: when the actor moves left, the Amiga shows them turned round."),
        // ---------- UI ----------
        tut_step(WS_UI, "ui_on", "Your own HUD", "Switch on a custom HUD - a framed panel at the top or bottom of the screen, with the score, lives, goal and more where you want them."),
        tut_step(WS_UI, "ui_style", "Panel frame", "Pick a ready-made frame - metal, wood, stone, neon, parchment - in your game's colours, then draw on it in the Panel frame editor below the preview."),
        tut_step(WS_UI, "ui_font", "Font", "A font style for the HUD and the game's messages, or Custom to draw your own letters."),
        tut_step(WS_UI, "ui_page_1", "Loading screen", "ADAM Pro: a picture while the game loads - the backdrop or your own - with a loading bar in a frame style, filling the way you choose, and pictures that turn up as it loads."),
        tut_step(WS_UI, "ui_page_2", "Title and end screens", "Pictures for the title screen, game over, level complete and game complete - in ADAM Lite and Pro. They all come from one picture sheet with its own colours."),
        tut_step(WS_UI, "scr_import", "Import the sheet", "Import an IFF, PNG, BMP or GIF. A 640 x 512 sheet becomes four 320 x 256 screens, one in each corner; a smaller picture is centred. An IFF with up to 32 colours (256 on the A1200) keeps its own colours and pixels."),
        tut_step(WS_UI, "scr_which", "One screen at a time", "Pick a screen, switch on 'Show a picture', and choose its text colour and music. 'Text over it' draws the title, the game over message or the level card on top of the picture."),
        tut_step(WS_UI, "scr_sheet", "Pick the part", "Each screen shows a part of the sheet, outlined here with its number. Drag the bright one to change what it shows, or use the steppers, Fill screen and Centre. (Import a sheet to see it.)"),
        tut_step(WS_UI, "ui_preview", "Fields", "Drag the fields round the preview. Pick one to change what it shows, its label, colour and shadow on the right. A Variable field shows one of your named numbers, as digits, icons or a bar that fills up; health can be a bar too."),
        // ---------- LOGIC ----------
        tut_step(WS_LOGIC, "", "Rules make it a game", "Each rule is a sentence: WHEN something happens, DO something. For example: WHEN Hero touches Gem, DO add 10 to the score."),
        tut_step(WS_LOGIC, "logic_add", "Add a rule", "Press this to add a new rule, then change its parts with the drop-down menus."),
        tut_step(WS_LOGIC, "rule_0_when", "The WHEN part", "Choose what triggers the rule: two actors touching, the fire button, a timer, a score target, a shot or a weapon hitting something, picking up or using an item, an animation ending, an actor reaching an edge or hitting the scenery, the counter, the time running out and more. (Add a rule first if the list is empty.)"),
        tut_step(WS_LOGIC, "rule_0_act", "The DO part", "Choose what happens: add score, lose or gain a life, play a sound or music, move, hide, show or spawn actors, shoot, power up, play an animation, switch palette, give or take items, lose or add health, count, bounce an actor back, stick one actor to another, stop sounds, pause the music, win or game over."),
        tut_step(WS_LOGIC, "rule_0_anddo", "AND DO", "One thing is rarely enough: add up to 4 more lines that happen at the same moment - add to the score AND play a sound AND send the enemy home."),
        tut_step(WS_LOGIC, "rule_0_addif", "IF lines", "Only fire the rule when the player has (or uses) an item - WHEN the hero touches the door, IF the player uses a KEY, DO hide the door. Or when an actor is above, below, level with, left or right of another - WHEN the hero touches a slime, IF the hero is above it, DO squash it."),
        tut_step(WS_LOGIC, "logic_tab_items", "Items", "Keys, potions, coins, torches: things the player picks up and carries. Each item is an actor touched to pick it up (or one only rules give), used up, kept or good for a few uses. The space bar menu in the game uses them."),
        tut_step(WS_LOGIC, "item_add", "Add an item", "Name it, pick the actor that is picked up as it, and say how it is used and how many the player can carry. IF lines on rule cards check for it, and DOs give it, take it or drop it."),
        tut_step(WS_LOGIC, "recipe_add", "Recipes", "Two items make another: a STICK and a CLOTH make a TORCH. The player makes it with the space bar menu when it has both."),
        tut_step(WS_LOGIC, "logic_tab_vars", "Variables", "Numbers with names that rules change and look at: gold, a door that is open, the answer to a question. They keep their value from level to level until a new game starts, while the counter starts again on each level."),
        tut_step(WS_LOGIC, "logic_addgroup", "Groups", "Keep related rules together in named groups, like 'Hoppers hit the hero'. Groups can sit inside other groups. Collapse a group to tidy the list, or switch it off to test your game without those rules."),
        tut_step(WS_LOGIC, "logic_tpl_0", "Quick recipes", "Not sure where to start? These buttons add complete, ready-made rules for the most common game ideas."),
        // ---------- SOUND ----------
        tut_step(WS_SOUND, "snd_slot_0", "Your sounds", "Your game starts with 8 sounds. Pick one to edit it, or press Play to hear it. + Sound adds more (ADAM Pro: up to 64), + Folder keeps them tidy."),
        tut_step(WS_SOUND, "snd_preset_0", "Start from a preset", "The quickest way to a good sound: pick a preset like Coin or Explosion, then tweak it."),
        tut_step(WS_SOUND, "snd_wave", "Waveform", "The basic tone: soft triangle, buzzy sawtooth, classic square or crunchy noise."),
        tut_step(WS_SOUND, "snd_sweep", "Pitch slide", "Make the pitch rise or fall. Falling slides sound like lasers, rising slides like coins and power-ups."),
        tut_step(WS_SOUND, "snd_filt", "Filter and sweep", "The filter softens the sound; a slow sweep opening and closing it turns filtered noise into wind, surf or rain."),
        tut_step(WS_SOUND, "snd_preview", "Listen", "ADAM turns the sound into a sample for the Amiga's Paula chip, so what you hear here is exactly what the game plays."),
        tut_step(WS_SOUND, "snd_kind_1", "Your own samples", "Switch a sound to Sample to import a WAV file. Lower the sample rate and the bits for that crunchy Amiga sound - and to save chip RAM. Trim the start and end, and set loop points so a note can hold for as long as a song needs it."),
        tut_step(WS_SOUND, "snd_kind_2", "The Patch synth", "A big synth: three oscillators, a filter with its own envelope, LFOs, modulation and effects. ADAM renders it into a sample, one-shot or with a looped sustain so it works as a music instrument too."),
        // ---------- MUSIC ----------
        tut_step(WS_MUSIC, "", "Make some music", "Songs are built from 1-bar loops, like a music maker: pick a loop on the left, paint it onto the timeline, press Play. The Amiga plays your song as a real ProTracker module."),
        tut_step(WS_MUSIC, "mus_song", "Your songs", "A game can have up to 4 songs. Press New to start one, or Import .mod to bring in a module made in ProTracker or OpenMPT."),
        tut_step(WS_MUSIC, "mus_cat_0", "The loop library", "Drums, bass, chords, lead and effects. Every loop is one bar long and ready to use. Loops you edit are kept under Mine."),
        tut_step(WS_MUSIC, "mus_lib_item_0", "Hear a loop", "Click a loop to hear it - it also becomes your brush. Drag it onto a bar, or click and drag along a lane to paint it."),
        tut_step(WS_MUSIC, "mus_grid", "The timeline", "Four lanes - one for each of Paula's sound channels - and one box per bar. Right-click rubs out, drag a box to copy it, and double-click a box to edit its notes."),
        tut_step(WS_MUSIC, "mus_grid", "Notes and effects", "Double-click a bar to edit its notes: a drum grid or a piano roll, the instrument it plays (a built-in sound or one of yours) and effects per step - slides, vibrato and volume."),
        tut_step(WS_MUSIC, "mus_play", "Play it", "Hear the whole song exactly as the Amiga will play it, with a moving playhead. The Space bar plays and stops too. Click a bar number to play from there."),
        tut_step(WS_MUSIC, "mus_bpm", "Tempo and swing", "Set the speed in beats per minute, and add swing to push every second 16th note late for a shuffle."),
        tut_step(WS_MUSIC, "mus_loopbar", "Loop point", "When the song reaches its end it jumps back to this bar, so an intro can play once and the rest repeats. Right-click a bar number to set it as well."),
        tut_step(WS_MUSIC, "mus_export", "Save .mod", "Save the song as a ProTracker module to open in OpenMPT or ProTracker - and Import .mod brings modules in."),
        tut_step(WS_MUSIC, "mus_lvl_0", "Where the music plays", "Choose the song for each level, or for the whole game if it has a single screen. Music shares the 4 channels with your sound effects."),
        // ---------- BUILD ----------
        tut_step(WS_BUILD, "", "Time to play", "This page turns your project into a bootable Amiga floppy disk. The checklist warns you about anything that might be missing."),
        tut_step(WS_BUILD, "build_adf", "Build", "Press Build to create an .ADF disk image. It boots in FS-UAE or WinUAE, on a Gotek drive, or written to a real floppy."),
        tut_step(WS_BUILD, "build_fsuae", "Set up FS-UAE", "FS-UAE is a free Amiga emulator. Point ADAM at fs-uae.exe once and it will remember. No Kickstart ROM is needed - FS-UAE's free AROS ROM boots ADAM games."),
        tut_step(WS_BUILD, "build_run", "Build and play", "Builds your game and boots it straight away on a stock Amiga of the type you picked."),
        tut_step(WS_BUILD, "build_disk2", "Two disks", "Level music, and the levels' own tile maps, can go on a second disk - the game asks for it when a level needs them. ADAM uses one by itself when a game does not fit on a single disk or in chip RAM."),
        tut_step(WS_BUILD, "build_god", "God mode", "For testing: Build and play makes a copy where the lives never run out and F8 skips to the next level. Build .ADF always makes the real game."),
        tut_step(WS_BUILD, "build_showasm", "Peek under the hood", "Curious? This shows the 68000 engine your game runs on. ADAM never writes code: your game is data that the engine reads."),
        tut_step(WS_BUILD, "", "You're ready!", "That's everything. Load the example, change something, build it and see what happens. Have fun making Amiga games!")
    ];
    tut_active = false;
    tut_list = [];
    tut_index = 0;
    tut_anim = 0;
    tut_target_rect = [];
    tut_card_rect = [0, 0, 0, 0];
    tut_allow_target = true;
    tut_shown = -1;                     // the step tut_show_step last opened the page for
}

/// Opens the part of a page that holds a tutorial step's target
function tut_show_step(_step)
{
    var _t = _step.target;
    if (_step.tab == WS_LOGIC)
    {
        // rules, except the item and recipe steps (the Items tab)
        if (string_pos("item_", _t) == 1 || string_pos("recipe_", _t) == 1) { logic_tab = 1; }
        else if (_t != "logic_tab_items") { logic_tab = 0; }
    }
    if (_step.tab == WS_TILES && string_pos("tile_tool_", _t) == 1) { tile_page = 0; }
    if (_step.tab == WS_BACKDROP && string_pos("bd_tab_", _t) != 1 && _t != "bd_canvas") { bd_panel = 0; }
    if (_step.tab == WS_UI && string_pos("ui_", _t) == 1) { ui_page_tab = 0; }
    if (_step.tab == WS_UI && string_pos("scr_", _t) == 1) { ui_page_tab = 2; }
    if (_step.tab == WS_TILES && _t == "tile_grid") { tile_page = 0; }
    if (_step.tab == WS_ANIMATE && string_pos("anim_bank_", _t) == 1) { anim_lib_tab = 0; }
    if (_step.tab == WS_TILES && (_t == "tile_anim_n" || _t == "tile_touch" || _t == "tile_bounce"))
    {
        // the tile panel shows on the Map and Tile set tabs, for a tile that is not air
        if (tile_page == 2) { tile_page = 1; }
        if (tile_tool == 3 || tile_tool == 4) { tile_tool = 0; }
        if (tile_sel == 0 && array_length(proj.tiles) > 1) { tile_sel = 1; }
    }
}

/// _tab = -1 for the full tour, otherwise just that page
function tut_start(_tab)
{
    tut_list = [];
    var _tabs = ws_tabs();
    for (var i = 0; i < array_length(tut_steps); i++)
    {
        var _visible = false;
        for (var t = 0; t < array_length(_tabs); t++)
        {
            if (_tabs[t] == tut_steps[i].tab) { _visible = true; }
        }
        if (_tab < 0 && _visible) { array_push(tut_list, i); }
        if (_tab >= 0 && tut_steps[i].tab == _tab) { array_push(tut_list, i); }
    }
    if (array_length(tut_list) == 0) { return; }
    tut_index = 0;
    tut_shown = -1;
    tut_active = true;
    tut_offer_on = false;
    tut_anim = 0;
    ui_popup_open = false;
    ui_focus = "";
    if (_tab >= 0)
    {
        ws_seen[_tab] = true;
        settings_save();
    }
}

/// Draws the running tutorial over the page (Draw GUI, after the page so that
/// ui_rects already holds this frame's controls): dims everything except the
/// step's target, draws a pulsing outline, a leader line and the step card,
/// and handles Next / Back / Close (also right / left arrow, Enter, Esc).
/// Finding the target: every widget stores its rect in the ds_map ui_rects
/// under its id (ui_register, cleared each frame in ui_frame_begin), so the
/// step's target string is looked up there. Not found = the control is not
/// on screen this frame (other tab, scrolled away): the whole page is dimmed.
/// tut_target_rect / tut_card_rect are read by the next ui_frame_begin: the
/// page takes input only over the target (when tut_allow_target), never under
/// the card; the card's own buttons use ui_force_input. _gw, _gh = GUI size.
function tut_draw(_gw, _gh)
{
    if (!tut_active) { return; }
    var _step = tut_steps[tut_list[tut_index]];
    // step on another page: switch to it (plain ws =, so no tutorial offer)
    // and draw nothing this frame - its controls register next frame
    if (_step.tab != ws)
    {
        ws = _step.tab;
        ui_popup_open = false;
        tut_target_rect = [];
        return;
    }
    if (tut_shown != tut_index)
    {
        tut_shown = tut_index;
        tut_show_step(_step);
    }
    tut_anim = lerp(tut_anim, 1, 0.15);
    var _a = tut_anim;
    var _r = undefined;
    if (_step.target != "") { _r = ds_map_find_value(ui_rects, _step.target); }
    var _dim = 0.62 * _a;
    if (is_undefined(_r))
    {
        tut_target_rect = [];
        draw_set_alpha(_dim);
        draw_rectangle_colour(0, 0, _gw, _gh, c_black, c_black, c_black, c_black, false);
        draw_set_alpha(1);
    }
    else
    {
        var _p = 8;
        var _x1 = _r[0] - _p;
        var _y1 = _r[1] - _p;
        var _x2 = _r[2] + _p;
        var _y2 = _r[3] + _p;
        tut_target_rect = [_r[0], _r[1], _r[2], _r[3]];
        draw_set_alpha(_dim);
        draw_set_colour(c_black);
        draw_rectangle(0, 0, _gw, _y1, false);
        draw_rectangle(0, _y2, _gw, _gh, false);
        draw_rectangle(0, _y1, _x1, _y2, false);
        draw_rectangle(_x2, _y1, _gw, _y2, false);
        draw_set_alpha(1);
        var _pulse = 2 + sin(current_time / 220) * 3;
        ui_rrect_line(_x1 - _pulse, _y1 - _pulse, _x2 + _pulse, _y2 + _pulse, 12, global.TH.warn, 0.9 * _a, 2);
        ui_glow(_x1, _y1, _x2, _y2, 10, global.TH.warn, _a);
    }

    // card: centred with no target; otherwise below the target, else above it,
    // else beside it (right first). The leader runs from the target's nearest
    // edge to the card's nearest edge. The 44 / 66-70 margins keep it off the
    // status bar and the top bar.
    var _cw = 420;
    draw_set_font(global.f_body);
    var _bh = ui_sh_ext(_step.body, _cw - 48);
    var _ch = 148 + _bh;
    var _cx = (_gw - _cw) / 2;
    var _cy = (_gh - _ch) / 2;
    if (!is_undefined(_r))
    {
        _cx = clamp((_r[0] + _r[2]) / 2 - _cw / 2, 16, _gw - _cw - 16);
        if (_r[3] + 40 + _ch < _gh - 44)
        {
            _cy = _r[3] + 40;
        }
        else
        {
            if (_r[1] - 40 - _ch > 66)
            {
                _cy = _r[1] - 40 - _ch;
            }
            else
            {
                _cy = clamp((_r[1] + _r[3]) / 2 - _ch / 2, 70, _gh - _ch - 44);
                if (_r[2] + 40 + _cw < _gw - 16) { _cx = _r[2] + 40; }
                else { _cx = max(16, _r[0] - 40 - _cw); }
            }
        }
        var _tx = clamp((_r[0] + _r[2]) / 2, _cx + 20, _cx + _cw - 20);
        var _ty = _cy;
        var _sx = (_r[0] + _r[2]) / 2;
        var _sy = _r[3] + 10;
        if (_cy < _r[1])
        {
            _ty = _cy + _ch;
            _sy = _r[1] - 10;
        }
        if (_cx >= _r[2] || _cx + _cw <= _r[0])
        {
            _sy = (_r[1] + _r[3]) / 2;
            _ty = _cy + _ch / 2;
            if (_cx >= _r[2]) { _sx = _r[2] + 10; _tx = _cx; }
            else { _sx = _r[0] - 10; _tx = _cx + _cw; }
        }
        ui_leader(_sx, _sy, _tx, _ty, global.TH.warn, _a);
    }
    _cy += (1 - _a) * 20;
    tut_card_rect = [_cx, _cy, _cx + _cw, _cy + _ch];
    ui_shadow(_cx, _cy, _cx + _cw, _cy + _ch, 16, 2);
    ui_rrect(_cx, _cy, _cx + _cw, _cy + _ch, 16, global.TH.btn_top, global.TH.panel_bot, _a);
    ui_rrect_line(_cx, _cy, _cx + _cw, _cy + _ch, 16, global.TH.warn, 0.8 * _a, 1);

    var _n = array_length(tut_list);
    ui_text(_cx + 24, _cy + 18, "STEP " + string(tut_index + 1) + " OF " + string(_n), global.TH.warn, fa_left, fa_top, global.f_small, _a);
    ui_rrect(_cx + 24, _cy + 38, _cx + _cw - 24, _cy + 42, 2, c_black, c_black, 0.3 * _a);
    ui_rrect(_cx + 24, _cy + 38, _cx + 24 + (_cw - 48) * ((tut_index + 1) / _n), _cy + 42, 2, global.TH.warn, global.TH.warn, _a);
    ui_text(_cx + 24, _cy + 52, _step.title, c_white, fa_left, fa_top, global.f_title, _a);
    ui_text_wrap(_cx + 24, _cy + 84, _step.body, global.TH.text_dim, _cw - 48, global.f_body, _a);

    ui_force_input = true;
    var _by = _cy + _ch - 44;
    var _last = (tut_index >= _n - 1);
    var _next_lab = "Next";
    if (_last) { _next_lab = "Finish"; }
    if (ui_button("tut_next", _cx + _cw - 124, _by, 100, 32, _next_lab, "Next step|Or press the right arrow key.", BTN_ACCENT) || keyboard_check_pressed(vk_right) || keyboard_check_pressed(vk_enter))
    {
        if (_last) { tut_active = false; }
        else
        {
            tut_index += 1;
            tut_anim = 0.3;
        }
    }
    if (tut_index > 0)
    {
        if (ui_button("tut_back", _cx + _cw - 232, _by, 100, 32, "Back", "Previous step|Or press the left arrow key.", BTN_GHOST) || keyboard_check_pressed(vk_left))
        {
            tut_index = max(0, tut_index - 1);
            tut_anim = 0.3;
        }
    }
    if (ui_button("tut_close", _cx + 24, _by, 100, 32, "Close", "Close tutorial|Or press Esc. Start it again with F1.", BTN_GHOST) || keyboard_check_pressed(vk_escape))
    {
        tut_active = false;
    }
    ui_force_input = false;
    if (!tut_active)
    {
        tut_target_rect = [];
        tut_card_rect = [0, 0, 0, 0];
    }
}

/// Asks before starting a page's tutorial (_tab = -1 offers the guided tour)
function tut_offer(_tab)
{
    tut_offer_on = true;
    tut_offer_tab = _tab;
    tut_offer_anim = 0;
}

/// Small "Show me around?" card in the bottom-right corner. The page stays
/// usable; only clicks on the card itself are taken (see ui_frame_begin).
function tut_offer_draw(_gw, _gh)
{
    if (!tut_offer_on || tut_active || les_active || machine_pick_active || about_active || whatsnew_active || submit_active || crash_active || dlg_active)
    {
        tut_offer_rect = [0, 0, 0, 0];
        return;
    }
    tut_offer_anim = lerp(tut_offer_anim, 1, 0.15);
    var _a = tut_offer_anim;
    var _title = "Take the guided tour?";
    var _body = "A quick walk through every page, from painting the backdrop to building a disk.";
    if (tut_offer_tab >= 0)
    {
        _title = "Show me around the " + ws_name(tut_offer_tab) + " page?";
        _body = "A few quick steps point out what each part of this page does.";
    }
    // buttons sized from their labels; the card is at least wide enough for them
    draw_set_font(global.f_bold);
    var _yw = max(90, ceil(ui_sw("Show me")) + 28);
    var _nw = max(90, ceil(ui_sw("Not now")) + 28);
    var _dw = ceil(ui_sw("Don't ask again")) + 28;
    var _cw = max(400, 24 + _dw + 24 + _nw + 8 + _yw + 24);
    draw_set_font(global.f_body);
    var _bh = ui_sh_ext(_body, _cw - 48);
    var _ch = 108 + _bh;
    var _cx = _gw - _cw - 20;
    var _cy = _gh - 46 - _ch - 14 + (1 - _a) * 20;
    tut_offer_rect = [_cx, _cy, _cx + _cw, _cy + _ch];
    ui_shadow(_cx, _cy, _cx + _cw, _cy + _ch, 16, 2);
    ui_rrect(_cx, _cy, _cx + _cw, _cy + _ch, 16, global.TH.btn_top, global.TH.panel_bot, _a);
    ui_rrect_line(_cx, _cy, _cx + _cw, _cy + _ch, 16, global.TH.warn, 0.8 * _a, 1);
    ui_text(_cx + 24, _cy + 18, _title, c_white, fa_left, fa_top, global.f_bold, _a);
    ui_text_wrap(_cx + 24, _cy + 44, _body, global.TH.text_dim, _cw - 48, global.f_body, _a);

    ui_force_input = true;
    var _by = _cy + _ch - 44;
    if (ui_button("tut_offer_yes", _cx + _cw - 24 - _yw, _by, _yw, 32, "Show me", "Start the tutorial|You can start it again any time with F1 or the Tutorial button.", BTN_ACCENT))
    {
        tut_offer_on = false;
        tut_start(tut_offer_tab);
    }
    if (ui_button("tut_offer_no", _cx + _cw - 32 - _yw - _nw, _by, _nw, 32, "Not now", "Not now|Hides this. F1, or Learn ADAM at the top right, still starts it.", BTN_GHOST))
    {
        tut_offer_on = false;
    }
    if (ui_button("tut_offer_never", _cx + 24, _by, _dw, 32, "Don't ask again", "Stop offering tutorials|Turns off 'Offer page tutorials' (Home page, Studio panel). Tutorial (F1) still works.", BTN_GHOST))
    {
        tut_offer_on = false;
        auto_tutorials = false;
        settings_save();
    }
    ui_force_input = false;
    if (!tut_offer_on) { tut_offer_rect = [0, 0, 0, 0]; }
}
