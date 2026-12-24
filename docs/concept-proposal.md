# Wildclaw: Colossus Hunt — Concept Proposal v2 "Living Valley"

Author: Manus · Date: 28 Sep 2026 · Status: approved for implementation

## 1. Why this proposal

Version 1 proved the core fantasy works in a browser: grapple onto a colossus, climb to a glowing vital point, ride it into a rock spire. Playtest captures, however, show three gaps that break immersion:

| Gap | Evidence in v1 | Consequence |
| --- | --- | --- |
| Art fidelity | Faceted low-poly monsters, flat-shaded hunter, a cape made from one flat panel, glossy ("glary") metals and emissives | The world reads as a prototype, so the scale fantasy never lands |
| Game juice | Hitstop, shake and sparks exist but are thin; the HUD is static | Big hits don't *feel* big; the UI doesn't celebrate player success |
| Loading & audio | Everything is procedural and synthesized in one go; the music is a thin synth drone | There's little sense of place, and no room for heavier real assets without slowing the boot |

## 2. Genre research: what makes giant-monster hunting fun

### 2.1 Reference games

| Game | Core loop | Signature mechanic | Juice & feedback we want to borrow |
| --- | --- | --- | --- |
| **Monster Hunter: World** (Capcom, 2018) | Prepare → track (Scoutflies) → fight → break parts → carve → craft → harder hunt | Deliberate, committal weapon movesets (Greatsword True Charged Slash); part breaks; monster flinch/topple windows | **Hitstop** on heavy hits (the few frozen frames that "sell" the blow; see PC Gamer's *"Wilds needs its hitstop back"*); orange weak-point damage numbers; monster limps and flees at low HP; mounting minigame |
| **Monster Hunter Rise** (2021) | Same loop, faster traversal | Wirebug and **Wyvern Riding**: taking control of a monster and slamming it into walls | Ride-slam camera punch, screen-wide impact rings, heavy rumble |
| **Shadow of the Colossus** (Team Ico, 2005/2018) | Ride out → find colossus → climb → stab weak points | **Grip gauge** that drains while the colossus shakes; charged stab | The colossus moving *under* your grip creates the tension (critpoints.net); the camera frames scale; dust sheds from fur |
| **Dragon's Dogma 2** (2024) | Explore → emergent encounter → climb | Grab and climb any large monster, with body-part targeting | Monsters try to rub you off on terrain; a physical, reactive struggle |
| **Wild Hearts** (2023) | Hunt with building (Karakuri) | Perfect-timed defensive builds | Slow-motion on perfect timing; bold VFX colour language |
| **Dauntless** (2019) | Session-based hunts, readable combat | Clean telegraphs, generous parts | A clear, minimal HUD language and bright wound highlights |

### 2.2 Takeaways (design pillars)

1. **Every hit must have weight.** Hitstop, camera impulse, material-specific particles (sap, stone chips, sparks), a layered impact sound and a damage number, all scaled by how heavy the hit was. A level 3 charged slash should feel like an event.
2. **Tension comes from the body under you.** Mounting needs a grip gauge (from SotC), a thrash telegraph and a ride-slam payoff (from Rise).
3. **Readable danger, earned openings.** Telegraphs (glow, dust, audio wind-up), then a counter window (perfect dodge), then a punish window (topple or stagger).
4. **Peaks and valleys.** Calm exploration with ambient life alternates with explosive fights. Music follows: exploration → combat → enraged → victory stinger.
5. **Celebrate mastery in the UI.** The HUD reacts: bars chip and shake, charge rings burst, prompts ripple, and the rank stamp explodes with particles.
6. **Believable world.** Photographic ground, rocks and bark; soft image-based lighting; atmospheric haze and god rays. Reflections and emission are used *sparingly*, only on the gameplay-relevant glow of vital points and charge.

## 3. Proposed gameplay loop v2

```
 Title / quarry select  ─►  Deploy at camp  ─►  Track the quarry (Emberwisps trail)  ─►  Engage
       ▲                                                                                   │
       │         ┌───────────── Enrage (roar, glowing veins) ◄── Wounds & part breaks ◄────┤
       │         ▼                                                                         │
       │    Mount: grapple → climb (grip gauge) → stab vitals / finisher / ride-slam ──────┤
       │                                                                                   ▼
   Results (rank stamp, best time)  ◄──  Kill cam (slow-mo)  ◄──  Limp & flee to lair at 25% HP
```

### 3.1 New and upgraded mechanics

| Mechanic | Description | Inspiration | Tuning |
| --- | --- | --- | --- |
| **Emberwisps tracking** | Glowing wisps drift from the hunter toward the quarry, pulse brighter when you face it and show a trail on the minimap. They re-guide you when the monster flees. | MHW Scoutflies | 60 wisps pooled |
| **Wounds** | Every body part collects damage. Past a threshold it becomes **Wounded**: a glowing scar highlight, +25% damage taken, orange damage numbers | MHW wounds | Threshold 9% of max HP per part |
| **Perfect dodge ("Flow Evade")** | A dodge started ≤ 0.18 s before a hit connects: 0.45 s of slow-motion, blue afterimage, +20 stamina, and your next charged slash starts at level 1 | Wild Hearts, MH Rise | Game time ×0.25 |
| **Charged slash levels** | Three level flashes, each with a ring burst, a blade glow ramp and a rising audio tone. Level 3 overcharges into a heavy "true" hit with 180 ms hitstop | MHW Greatsword | Hitstop 60 / 95 / 140 / 180 ms |
| **Grip gauge** | While mounted, grip drains during thrashing and climbing; bracing slows the drain. At zero you are thrown off. It refills while standing still. | Shadow of the Colossus | 100 grip, thrash drain 26/s, brace 7/s |
| **Ride-slam** | Steering the ridden colossus into a spire causes a massive impact: debris, a shockwave ring, 300 ms hitstop and a camera punch | MH Rise Wyvern Riding | Existing wall slam, upgraded |
| **Enrage** | Triggered by damage or a vital break: a roar with a shockwave that knocks back grass, glowing veins, breath steam, +15% speed and damage | MHW enrage | 40 s duration |
| **Limp & flee** | At 25% HP the monster limps toward its lair (the lake shore), drinks and recovers slowly. Wisps re-guide you. | MHW | Once per hunt |
| **Kill cam** | Final blow: 1.6 s slow-motion orbit, dust wave, music stinger | MHW / MH Rise | Game time ×0.2 |

## 4. Game juice & VFX catalog (generous by design)

### 4.1 Combat VFX

| Event | Visual | Camera / time | HUD |
| --- | --- | --- | --- |
| Normal hit | Hide sparks (32), sap droplets (monster-coloured), stone chips, slash arc flash | Hitstop 60 ms, shake 0.2 | White damage number with pop and drift |
| Vital or wounded hit | Big amber burst, radial light flash, ember spray, lingering glow | Hitstop 110 ms, shake 0.35, FOV punch | Orange oversized number, "WEAK POINT" tag |
| Charge level up | Blade glow ramps, spiral ring at hilt, spark crown | Subtle zoom in | Charge ring segment bursts with particles |
| Level 3 true slash | Ground crack decal, dust wall, shockwave ring, chromatic pulse | Hitstop 180 ms, shake 0.6 | Screen-edge flash |
| Perfect dodge | Blue afterimage trail, time-ripple ring | Slow-mo 0.45 s, desaturate + vignette | "FLOW" banner with sparkle |
| Monster footstep | Dust puff + pebbles, grass pushed flat | Proximity shake | — |
| Monster roar | Visible sound-wave distortion ring, grass flattened, birds scatter | Shake 0.5, low-pass audio | Stun warning |
| Charge / slam / tail attack | Telegraph glow on the attacking limb, dust trail, impact crater, flying rocks | Shake by distance | — |
| Volley (embers / geysers / spores) | Ground warning circles fill up, then erupt (fire, water or pollen column) | — | — |
| Grapple | Glowing rope with tension wobble, anchor spark, zip-line wind streaks | FOV kick | Reticle lock animation |
| Mount / thrash | Moss and dust shaking off the hide, grip sparks | Sway | Grip ring pulses red |
| Ride-slam | Massive debris, rock shatter, dust mushroom | Hitstop 300 ms | Big banner |
| Part break | Chunks fly off (instanced debris of the part's material), flash | Hitstop 150 ms | "PART BROKEN" banner with shards |
| Hunter hurt | Blood-red vignette pulse, knockback dust | Shake | Health bar shakes, chip trail |
| Potion / herb | Green healing spiral particles | — | Health bar glow |
| Kill | Dust wave, slow-mo, sun flare | Orbit cam | Victory stamp |

### 4.2 HUD juice

- **Bars:** animated chip-damage trail (white → red), shake on hit, glow sweep on heal, a flashing stamina bar when exhausted.
- **Monster bar:** hit-flash, part icons that crack and shatter into DOM particles when broken, enrage flames on the frame.
- **Charge ring:** three segmented ticks with a particle burst per level.
- **Prompts:** key caps depress and ripple when pressed.
- **Banners:** scale-punch in, then shimmer out.
- **Results:** a rank stamp that slams in with a particle burst and a screen shake.
- **Menus:** hover sparkle trail and click ripple on every button.

## 5. Art direction: "Photographic wild, luminous danger"

### 5.0 Concept design sheets

| Hero combat | Mounted vital strike |
| --- | --- |
| ![Hero combat concept](concepts/01_hero_combat.jpg) | ![Mounted vital strike concept](concepts/02_mounted_vital.jpg) |
| **HUD sheet** | **Creature line-up** |
| ![HUD concept sheet](concepts/03_hud_sheet.jpg) | ![Creature concepts](concepts/04_creatures.jpg) |
| **Hunter** | |
| ![Hunter concept](concepts/05_hunter.jpg) | |

- **Palette:** mossy greens, warm sandstone and bark browns, soft blue haze. The only saturated colours are gameplay signals: amber vitals, cyan grapple, red danger.
- **Environment:**
  - Poly Haven PBR ground layers (forest leaves, grassy soil, rock).
  - Photoscanned boulders and cliff faces for the rock spires.
  - Trees built from Poly Haven bark with generated alpha-cut leaf cards.
  - Dense textured grass cards with wind.
  - Image-based lighting from a Poly Haven meadow HDRI at low intensity.
  - Height fog and god-ray sprites near the sun.
- **Glare rule:** environment materials have metalness 0, roughness ≥ 0.75 and no emissive. Emission is reserved for vitals, charge and embers. Bloom threshold is high (only true highlights bloom). Environment-map intensity stays ≤ 0.5.
- **Creatures:** organic, smoothly sculpted bodies (implicit-surface sculpt from each body plan), skinned to the existing skeleton so animation stays natural. Photographic hide textures, triplanar-mapped, with normal detail, belly/back colour zones and moss or crystals. Horns and plates are separate rigid meshes.
- **Hunter:** a realistic armoured hunter (AI-generated 3D mesh), skin-weighted from the rig of the Universal Animation Library. It plays motion-captured-style clips: idle, run, sprint, roll, hit reactions and falls. Clip-driven movement is blended with procedural arm IK for the greatsword grip.
- **Weapon:** an AI-generated greatsword mesh. Steel stays low-gloss (roughness 0.45) so it doesn't glare.

## 6. Audio design

| Asset | Source | Notes |
| --- | --- | --- |
| Title / exploration theme | Lyria 3 Pro | Pastoral orchestral, 90 BPM, D Dorian, loopable |
| Hunt battle theme | Lyria 3 Pro | Driving taiko + low brass + strings, 140 BPM, D minor |
| Enraged layer / climax | Lyria 3 Pro | More intense variant; crossfaded on enrage |
| Victory fanfare | Lyria 3 Pro | 20 s brass fanfare |
| SFX | ElevenLabs | Sword swings (light/heavy), flesh/stone impacts, charge level-ups, true-slash boom, grapple fire and zip, monster roars ×3, footsteps (giant), rock crumble, part break, water splash, potion, UI hover/click/confirm, rank stamp, perfect-dodge whoosh, heartbeat |
| Supplementary | Manus game catalog | Metal-ring sword impacts where they fit |

The music system crossfades between exploration, battle and enraged tracks based on the monster's state; stingers play over the top.

## 7. Loading architecture: staged and pressure-aware

```
Boot (blocking, < 2.5 MB) ─► Title screen shown
  • UI art, fonts, loading bg, title music
  • Terrain low-res textures, HDRI (1k), hunter + greatsword, Mossback stage bundle
Stage bundles (priority queue)
  • stage:mossback  (default first hunt — part of boot)
  • stage:ashwing   (next — queued immediately after boot)
  • stage:tidehorn  (background)
  • env:hi          (2k textures, extra props, grass variety — background)
  • audio:battle / audio:enraged / audio:victory (queued by need)
Scheduler
  • Concurrency 2, priority = current > next > background
  • Pauses background work when: frame time > 22 ms, active particles > 1500,
    monster in combat range, or a heavy VFX event in the last 2 s. Resumes after 3 s calm.
  • If a selected quarry's stage isn't ready: recoverable "Preparing the hunt…" overlay with progress.
```

## 8. Asset sourcing plan

| Role | Source |
| --- | --- |
| Ground textures (leaf litter, soil, grassy rock) | Manus game catalog: Poly Haven textures |
| Rock spires, boulders, stumps, logs | Manus game catalog: Poly Haven photoscans (decimated to web budgets) |
| Grass tufts, shrubs | Poly Haven textures and generated alpha cards |
| Bark | Manus game catalog: Poly Haven bark |
| HDRI | Manus game catalog: Poly Haven meadow |
| Hunter animation clips | Manus game catalog: Universal Animation Library |
| Hunter mesh, greatsword | AI image → Tripo 3D |
| Monster hide textures, leaf cards, HUD frames and icons, particle sprites | GPT Image (latest) |
| Loading background, favicon, OG card | GPT Image (latest) |
| Music | Lyria 3 Pro |
| SFX | ElevenLabs (+ catalog supplements) |

## 9. Performance budgets

- Boot download ≤ 3 MB (gzip). Each stage bundle ≤ 3 MB.
- ≤ 350 draw calls at High (instancing for foliage, debris and particles).
- Particles: pooled GPU points and instanced quads. Hard cap 4,000 (High) / 1,500 (Low).
- Shadows: one cascaded-style sun shadow that follows the hunter; 2048 on High, 1024 on Low.

## 10. Acceptance criteria

1. The title appears after loading only the boot set; other stages stream in afterwards, and streaming pauses during heavy combat.
2. The hunter, monsters, rocks, trees and ground read as realistic, textured and organic, with no faceted low-poly look.
3. Hunter locomotion uses real animation clips blended smoothly; monster bodies deform smoothly with their skeleton.
4. Every event in §4 has visible VFX, a sound and HUD feedback.
5. New mechanics: Flow Evade, wounds, grip gauge, enrage visuals, limp & flee, kill cam.
6. New BGM (four cues) and generated SFX replace the synthesized placeholders.
7. New loading background, favicon and OG card.
8. No glare: environment metalness 0, restrained env-map intensity and bloom.


## 11. Implementation status (v2 build)

| Area | Shipped |
| --- | --- |
| Loading | Inline art-backed boot screen, byte-weighted progress, boot bundle only (no stage/music before title); current + next stage load at hunt start, remaining stages prefetch in the background and pause under combat/VFX pressure |
| Hunter | Rigged catalog mannequin (UAL animation library, 18 pruned clips) with procedural armour kit, cloth cape, arm IK, layered spine, clip blending |
| Colossi | SDF-sculpted, auto-skinned hides with triplanar PBR textures, rigid horns/plates/crystals, leg IK gait, wound decals, hit flash, enrage glow, flee/rest behaviour |
| Environment | Splat-mapped terrain, Poly Haven rocks/stumps/logs, bark + leaf-card trees, fern undergrowth, HDRI lighting at low intensity, reduced water/metal glare |
| VFX | Instanced sprite pools (sparks, embers, dust, dirt, splash, fire, smoke), shockwaves, slash trails, afterimages, kill cam, screen grade (chroma pulse, desaturation, tinted vignette) |
| HUD | Painted frames from the HUD sheet, grip gauge, climb chain, charge ring, rank stamp, canvas HUD particles on damage/heal/break/hover |
| Audio | 4 Lyria music tracks (explore, battle, enraged, victory) with stingers; 40 ElevenLabs SFX and ambience loops |
| Sharing | New favicon, OG social card, loading background |

## Appendix B — Monster Update v3: "Living Silhouettes, Grounded Strikes"

| Quarry | New signature features | Ground-level changes |
|---|---|---|
| Mossback Colossus | A living grove on its back (bark-textured trees with leaf-card canopies), branching antlers, hanging moss beards, drifting spore motes | Root Rupture: a line of bark-root thorns and branches bursts from the soil toward the hunter |
| Ashwing Drake | Obsidian shard crest along neck, back and tail; molten vein glow confined to scale seams; ember vents that shed sparks | Obsidian Rupture: black volcanic-glass spikes with molten roots and ember cracks |
| Tidehorn Behemoth | Coral reef and barnacles on the shell, dorsal fin crest, bioluminescent spots, kelp strands, mist drips | Coral Rupture: twin fanned lines of porous coral lances with glowing teal tips |

**Every attack now reaches the ground:** bites dive to ground level (per-monster `strike.bite` depth), tail sweeps drag along the ground (`strike.tail`) and spin through more than a full circle so standing behind is not safe, and the hit test is a ground-reaching column rather than a sphere at body height. Charge, slam shockwaves, volleys and Ruptures are all resolved at the hunter's feet. Verified in headless play: Rupture, bite, tail (side and rear), charge and slam all hit a grounded, stationary hunter.

## Appendix C — v4 "Flesh & Fury": real sculpted models, Spike Vault, enraged signatures

### C.1 New creature silhouettes (no more four-legged dinos)

| Quarry | v4 body plan | What makes it read as its own creature |
|---|---|---|
| **Mossback Colossus** | Gaunt knuckle-walking primate horror, long bark-sheathed forearms | Eyeless antlered skull, exposed ribcage with a glowing heart-core vital, moss and bark growing through the hide, no long tail |
| **Ashwing Tyrant** | Wing-walking wyvern that strides on its folded wing-arms | Serpentine neck, four-way split jaw with a molten throat, obsidian blade plates, whip tail ending in a blade fan |
| **Tidehorn Leviathan** | Six-legged armoured crustacean/isopod | Hammer-horn head shield, coral and barnacle crust, segmented mace tail, hexapod gait |

![Mossback v4 concept](concepts/v4_mossback.jpg) ![Ashwing v4 concept](concepts/v4_ashwing.jpg) ![Tidehorn v4 concept](concepts/v4_tidehorn.jpg)

Pipeline: GPT Image concept render → Higgsfield Meshy v7 image-to-3D (textured PBR) → `scripts/assets/build_meshes.py` (Blender: normalise, decimate, WebP maps) → `meshopt_glb.mjs` → `shrink_textures.mjs`. In the browser, `monsters/meshRig.ts` skins each mesh to a procedural skeleton defined in `monsters/skeletons.ts` (per-segment normalised weights, IK legs with rest poles, hexapod gait phases for Tidehorn, a hover channel for Ashwing). The skin keeps the hide shader features: glow mask, wounds, hit flash and enrage veins.

### C.2 Hunter and greatsword

![Hunter v4 concept](concepts/v4_hunter.jpg) ![Greatsword v4 concept](concepts/v4_sword.jpg)

- **Hunter:** a sculpted fur-collared armoured mesh bound to the UAL mannequin skeleton (`scripts/assets/bind_hunter.py`: A-pose alignment, weight transfer). It keeps all 18 motion-captured clips, the arm IK and the verlet cape.
- **Greatsword:** a sculpted bone-and-iron blade with a claw crossguard (`buildAuthoredSword`), baked into the same sword space so hit segments, grip IK and the sheath stay valid. Its ember glow idles at zero and only ignites on charge and heavy swings, so there is no glare.

### C.3 Spike Vault (perfect dodge through Rupture)

- If you roll (i-frames) or sprint-leap (airborne) through a Rupture spike as it erupts, you trigger **Spike Vault**: hitstop, slow-mo, a skyward launch and the banner *"Launched skyward — Left-click to plunge"*.
- A plunge during the vault window deals a **Crushing Plunge** with a ×1.75 bonus. A contextual prompt, *"Roll or sprint-leap through the spikes"*, shows whenever a Rupture line threatens you.

### C.4 Enraged signature moves

| Quarry | Signature | Pattern | Counter |
|---|---|---|---|
| Mossback | **Grove Collapse** | Three pounding waves of root rings, each with a single gap | Run for the gap, or Spike Vault over a root |
| Ashwing | **Cinder Cataclysm** | Lifts off, rains a spiral carpet of embers, then crashes into a burning shockwave | Stay out of the marked spiral, roll the landing ring |
| Tidehorn | **Abyssal Maelstrom** | Twin spiral arms of coral geysers wind inward, ending in a tidal ring | Break outward across an arm; every geyser can be vaulted |

Each signature has its own telegraph (screen grade, banner, rumble) and fires only while the monster is enraged.

### C.5 Loading budget after the model upgrade

The boot payload stays under **9 MB** (8.98 MB): the title plus the Mossback hunt. Everything else, 17.2 MB, streams per stage with pressure-aware pausing. The work that paid for the new models:

- hunter clips stripped of rest-pose tracks, int16 rotation keys and repacked (1.7 MB → 0.47 MB)
- hunter UVs and weights quantized
- hunter maps at 1024 px; monster albedo kept at 2048 px
- 256 px IBL HDR
- tighter moss and bark encodes
- ambience loops streamed after the title, with a synthesized bed covering the gap

![Mesh monsters in the library](screens/v4_mesh_sheet.jpg)
![Signature moves in game](screens/v4_sig_sheet2.jpg)
![Hunter with sculpted greatsword](screens/v4_h5_sheet.jpg)
