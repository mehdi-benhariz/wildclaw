# Wildclaw: Shardbound

A third-person action game: fight waves of shard beasts in a mountain basin with scanned steel weapons, ice, fire and
gravity. The repo holds two versions.

![The Ice Wall in the desktop version](docs/screens/godot_ice_wall.jpg)

| Version | Folder | What it is |
| --- | --- | --- |
| **Desktop** (Mac, Windows, Linux) | [`godot/`](godot/) | The full game, in Godot 4.8 and GDScript. Nine waves with a boss every third one, six weapons, seven powers plus the Shard Storm, upgrades between waves, then optional endless waves. |
| **Browser** | `src/`, `public/` | The earlier three-wave version, in TypeScript and three.js. The desktop world, beasts and sounds came from it. |

| | |
| --- | --- |
| ![A fire blast](docs/screens/godot_fire.jpg) | ![Twin Fangs](docs/screens/godot_twin_fangs.jpg) |

## Desktop version

Install [Godot 4.8](https://github.com/godotengine/godot/releases/tag/4.8-stable), then from the repo root. This is the Mac
path; use your own Godot program on Windows or Linux:

    GODOT=/Applications/Godot.app/Contents/MacOS/Godot
    $GODOT --headless --path godot --import     # once
    $GODOT --path godot                         # play

[The desktop README](godot/README.md) has the controls, step-by-step builds for Mac, Windows and Linux, tests, and where to
change things.

## Browser version

Needs Node.js, [pnpm](https://pnpm.io) 10 and a browser with WebGL 2.

    pnpm install
    pnpm exec vite              # play at http://localhost:3000
    pnpm exec vite build        # website files, in dist/
    pnpm test                   # rule tests
    pnpm typecheck

`pnpm dev` and `pnpm build` first fetch raw art from the private storage of the service where the game was first made
(Manus), so they stop with a storage error anywhere else. The commands above skip that step; the finished art is already in
`public/`. For the same reason the raw art in `assets/` is not in this repo.

## Folders

| Folder | Holds |
| --- | --- |
| `godot/` | The desktop game |
| `src/engine/`, `src/game/`, `src/ui/` | Browser game: input, sound and drawing; hunter, beasts and rules; menus and display |
| `enemies/`, `src/enemies/` | Browser page for looking at the beasts up close |
| `public/` | The browser game's models, pictures, sounds and fonts |
| `scripts/` | Asset and build helpers |
| `docs/` | Early design notes, concept art and pictures |

## Credits

- Weapons, ice, lava and filmed fire in the desktop version: Poly Haven, ambientCG and Unity Labs, all CC0.
  [Full list](godot/README.md#pictures-and-models-from-others).
- Hunter animations: Universal Animation Library by [Quaternius](https://www.patreon.com/quaternius), CC0.
- Fonts: Sora and Figtree, SIL Open Font License 1.1 (`public/fonts/*-OFL.txt`).
- Libraries: [three.js](https://threejs.org) (MIT) and [Godot](https://godotengine.org) (MIT).
