# Wildclaw: Shardbound (Godot)

A native desktop version of the game, built with Godot 4.8 and GDScript. Nine waves with a boss every third one, an upgrade
to choose between waves, then optional endless waves.

## Play

Open `build/Wildclaw Prototype.app`, or run from source (from the repo root):

    /Applications/Godot.app/Contents/MacOS/Godot --path godot

| Action | Keyboard / mouse | Gamepad |
| --- | --- | --- |
| Move, look | WASD, mouse | Sticks |
| Attack, charged attack (with the shield: block) | Left click, hold right click | X, Y |
| Dodge, sprint (dodge while sprinting leaps) | Space, Shift | A, LB |
| Weapons | 1 to 6, mouse wheel | D-pad left / right |
| Lock on (again: next, hold: off) | Tab | Right stick click |
| Cable, stasis, kinetic | E, R, F | RB, D-pad up, B |
| Gravity well, echo, Shard Storm | G, Q, X | D-pad down, LT, left stick click |
| Blink, Ice Wall | V, T | RT, Back |
| Pause | Esc | Start |

## Commands

Run these from the repo root, with `Godot` standing for the full path above.

    # game rule tests, no window
    Godot --headless --path godot -s res://tests/test_game.gd

    # every key, mouse button and menu, using real input events
    Godot --headless --path godot -s res://tests/test_input.gd

    # a bot plays whole runs quickly, to check difficulty after changing numbers
    Godot --headless --path godot -s res://tests/simulate.gd -- --runs=3 --skill=0.6

    # a bot plays for 20 seconds, then prints performance numbers
    Godot --path godot -- --bench --vsync --seconds=20

    # regenerate the world after changing the web game's environment or models
    node godot/tools/export_world.mjs
    Godot --path godot -s res://bake/bake.gd

    # rebuild the weapon models after changing bake/weapons.gd
    Godot --headless --path godot -s res://bake/weapons.gd

## Build the game for Mac, Windows and Linux

You can build all three from a Mac. From Windows or Linux, build the Windows and Linux versions. No compiler is needed:
Godot joins the game to a ready-made program for each system.

### 1. Get Godot 4.8

| Your computer | Get it |
| --- | --- |
| Mac | `brew install --cask godot`, or [Apple silicon](https://github.com/godotengine/godot/releases/download/4.8-stable/Godot_v4.8-stable_macos.arm64.zip) / [Intel](https://github.com/godotengine/godot/releases/download/4.8-stable/Godot_v4.8-stable_macos.x86_64.zip) |
| Windows | [Godot for Windows](https://github.com/godotengine/godot/releases/download/4.8-stable/Godot_v4.8-stable_win64.exe.zip), then unzip it |
| Linux | [Godot for Linux](https://github.com/godotengine/godot/releases/download/4.8-stable/Godot_v4.8-stable_linux.x86_64.zip), then unzip it |

The version must be 4.8, the same as the templates in step 2. Open a terminal in the repo root (the folder that holds
`godot/`) and give Godot a short name, using the place where you put it:

    # Mac
    GODOT=/Applications/Godot.app/Contents/MacOS/Godot

    # Linux
    GODOT=~/Downloads/Godot_v4.8-stable_linux.x86_64

    # Windows (PowerShell). The "console" program waits for each command to finish.
    $GODOT = "$HOME\Downloads\Godot_v4.8-stable_win64_console.exe"

### 2. Get the export templates (once)

These are the ready-made programs. The download is large (1.35 GB); only three files from it are kept.

    # Mac or Linux
    curl -L -o templates.tpz https://github.com/godotengine/godot/releases/download/4.8-stable/Godot_v4.8-stable_export_templates.tpz
    mkdir -p godot/tools/templates
    unzip -j -o templates.tpz templates/macos.zip templates/windows_release_x86_64.exe templates/linux_release.x86_64 -d godot/tools/templates
    rm templates.tpz

    # Windows (PowerShell)
    curl.exe -L -o templates.zip https://github.com/godotengine/godot/releases/download/4.8-stable/Godot_v4.8-stable_export_templates.tpz
    Expand-Archive templates.zip unpacked
    mkdir -Force godot\tools\templates
    copy unpacked\templates\macos.zip, unpacked\templates\windows_release_x86_64.exe, unpacked\templates\linux_release.x86_64 godot\tools\templates
    Remove-Item -Recurse templates.zip, unpacked

### 3. Import the pictures and sounds (once, and after adding new ones)

    $GODOT --headless --path godot --import          # Mac, Linux
    & $GODOT --headless --path godot --import        # Windows

In PowerShell, start every `$GODOT` line below with `& ` as well.

### 4. Build

Output paths are inside `godot/`. The folders must exist first.

    mkdir -p godot/build/windows godot/build/linux                              # Mac, Linux
    mkdir -Force godot\build\windows, godot\build\linux                        # Windows

    # Mac app (run this on a Mac)
    $GODOT --headless --path godot --export-release macOS "build/Wildclaw Prototype.app"

    # Windows program
    $GODOT --headless --path godot --export-release Windows build/windows/Wildclaw.exe

    # Linux program
    $GODOT --headless --path godot --export-release Linux build/linux/Wildclaw.x86_64

### 5. Pack it to share (Mac or Linux)

    cd godot/build
    ditto -c -k --keepParent "Wildclaw Prototype.app" Wildclaw-Mac.zip          # Mac only
    (cd windows && zip -r ../Wildclaw-Windows.zip .)
    (cd linux && zip -r ../Wildclaw-Linux.zip .)
    cd ../..

### 6. Run it on each system

| System | How |
| --- | --- |
| Mac (Apple silicon) | Open the app. It is not notarized, so another Mac blocks it the first time: allow it under System Settings, Privacy & Security, Open Anyway. |
| Windows (64-bit) | Unzip, open `Wildclaw.exe`. It is not signed, so SmartScreen may ask: More info, Run anyway. |
| Linux (64-bit) | Unzip, then `chmod +x Wildclaw.x86_64 && ./Wildclaw.x86_64` |

On Windows and Linux keep `Wildclaw.pck` next to the program: it holds the game. For Intel Macs, change
`binary_format/architecture` from `arm64` to `universal` in `export_presets.cfg` and build again.

If a build fails: "No export template found" means step 2 is missing or a file has another name; pictures missing or
grey means step 3 was skipped.

## Where things are

| To change | Edit |
| --- | --- |
| Weapon damage, speed, reach, chance to daze | `scripts/weapons.gd` |
| Powers and their cooldowns | `scripts/powers.gd` |
| Upgrades | `scripts/boons.gd` |
| Enemies and the boss | `scripts/shardling.gd` (numbers in `KINDS`) |
| Waves, scoring, damage rules | `scripts/game.gd` (`LINEUP`, `deal`) |
| Orbs, bolts, moon discs, shock rings, fire | `scripts/shots.gd` |
| Blasts, trails, lights, ground scars | `scripts/fx.gd`, `shaders/fx_*` |
| How the beasts walk, freeze and burn away | `shaders/beast.gdshaderinc` |
| Weapon models | `bake/weapons.gd` sizes the scans in `tools/weapons/` and shapes the crossbow and ring blade; `shaders/weapon.gdshader` lights them |
| Drawn effect pictures | `tools/make_fx.py` (needs Pillow and numpy) |
| Photos, filmed fire, weapon pictures | `tools/make_photos.py` packs the downloads listed below (needs Pillow) |
| Hunter movement and attacks | `scripts/hunter.gd`, `scripts/hunter_rig.gd` |
| Camera | `scripts/hunt_camera.gd` |
| In-play display, menus | `scripts/board.gd`, `scripts/hud.gd` |
| World and models | `bake/` and `tools/` turn the web game's assets into `baked/*.scn` |

Settings and best scores are saved in `~/Library/Application Support/Godot/app_userdata/Wildclaw Prototype/`.

## Pictures and models from others

All of these are CC0: free to use, change and sell, with no credit required.

| Used for | From |
| --- | --- |
| Saber, daggers, war hammer, estoc, kite shield | [Poly Haven](https://polyhaven.com/models): `wooden_handle_saber`, `ornate_medieval_dagger`, `ornate_war_hammer`, `antique_estoc`, `kite_shield` |
| Ice, molten rock, steel, wood | [ambientCG](https://ambientcg.com): `Ice004`, `Lava004`, `Metal032`, `Wood049` |
| Fire and explosions | [Unity Labs flipbooks](https://unity.com/blog/engine-platform/free-vfx-image-sequences-flipbooks): `SmallFlame01`, `Explosion01` |

The world, hunter, beasts and sounds come from the web game's own `public/assets`.
