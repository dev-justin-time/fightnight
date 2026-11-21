# Knockout Ring

A server-authoritative boxing game for Roblox, written in Luau with `--!strict`.
Two modes, one ring:

- **PvP** — queue, get paired, best-of-three rounds.
- **PvAI** — fight the house bot at Rookie, Contender or Champion.

Everything runs on two jointed boxer rigs that the game builds itself, animated
by a procedural pose layer out of the box and by **Mixamo** once you upload
animations. The place works from an empty baseplate: no models or assets are
required to play.

---

## Quick start

```bash
# 1. Build the place file
rojo build default.project.json -o build/KnockoutRing.rbxlx

# 2. Open build/KnockoutRing.rbxlx in Roblox Studio
# 3. Press Play
```

If you prefer live sync while editing:

```bash
rojo serve default.project.json
```

then connect the Rojo plugin in Studio.

### Requirements

- Roblox Studio (current release)
- [Rojo](https://rojo.space/) 7+
- Optional, for the headless test suite: [Lune](https://lune-org.github.io/docs) and
  [luau-lsp](https://github.com/JohnnyMorganz/luau-lsp)

---

## Controls

| Action | Keyboard | Gamepad | Touch |
| --- | --- | --- | --- |
| Jab | `J` | X | JAB |
| Cross | `K` | Y | CROSS |
| Hook | `L` | A | HOOK |
| Uppercut | `U` | B | UPPER |
| Guard (hold) | `F` | LB | GUARD |
| Slip / dodge | `Space` | RB | SLIP |
| Sprint (hold) | `Shift` | — | — |
| Move | `WASD` | Left stick | Thumbstick |

Camera buttons sit at the bottom of the screen during a bout:
**SHOULDER**, **FIRST PERSON**, **TOP DOWN**, **BROADCAST**.

---

## How a match works

1. You spawn in the lobby and press **ENTER THE QUEUE** (PvP) or
   **FIGHT THE BOT** (after picking a difficulty).
2. The match controller pairs the queue, builds two boxer rigs and starts the
   intro. Your own avatar is parked off-camera for the length of the bout; the
   camera follows your rig instead.
3. Rounds run 60 seconds each; first to two rounds takes the match. If the clock
   expires, whoever has more health wins the round.
4. **Guard** absorbs damage into a guard meter and cuts health damage to chip.
   Let the guard meter empty and you eat a **guard break**: stunned, open, and
   the attacker's combo is cashed out.
5. **Slip** grants brief invulnerability and moves you sideways and back.
   Punches have wind-up, active and recovery windows — whiff and you are open.

### Combat tuning

All numbers live in `src/shared/Config.luau`: damage, stamina cost, wind-up /
active / recovery frames, range, arc, knockback, guard damage, combo scaling and
the bot difficulty profiles. The rules themselves are pure and service-free in
`src/shared/CombatCore.luau`.

---

## Mixamo pipeline

The pose layer is a fallback, not a limitation. Each animation slot in
`src/shared/Config.luau` accepts a Mixamo animation id. Fill it in and that slot
plays the real clip; leave it empty and the procedural pose runs. You can mix
the two: import a jab today, keep the procedural guard.

The slots are:

| Slot | When it plays |
| --- | --- |
| `Idle` | Lobby standing |
| `Guard` | Round start and after a punch |
| `Jab`, `Cross`, `Hook`, `Uppercut` | On each punch |
| `Block` | Guard held |
| `Dodge` | Slip |
| `Hit` | Taking a clean hit |
| `KO` | Knockout |
| `Victory` | Round / match win |
| `Intro` | Touch-gloves intro |
| `Stun` | Guard break |

### Steps

1. **Download clips from Mixamo.** Sign in at
   [mixamo.com](https://www.mixamo.com), pick a humanoid character, and search
   for each motion (`boxing`, `cross punch`, `hook`, `uppercut`, `guard`,
   `dodge`, `hit reaction`, `knockout`, `victory`, `idle`).
   - Format: **FBX Binary (.fbx)**
   - Skin: **Without Skin**
   - Frames per second: 30
   - Keyframe Reduction: none (cleanest retarget)
2. **Import into Studio.** In the Explorer, right-click **Workspace**, choose
   **Insert from File…**, and pick the `.fbx`. Studio creates a `Model` with an
   `Animation` inside it. Rename the model to the slot name (e.g. `Jab`).
3. **Retarget onto the rig.** The boxer rig uses R15-style motor names plus
   elbow and knee joints, so Mixamo's humanoid skeleton maps cleanly:
   `RootJoint`, `Waist`, `Neck`, `LeftShoulder`, `LeftElbow`, `LeftWrist`,
   `RightShoulder`, `RightElbow`, `RightWrist`, `LeftHip`, `LeftKnee`,
   `LeftAnkle`, `RightHip`, `RightKnee`, `RightAnkle`.
   In the animation editor, use **Rig Builder** on the generated model and make
   sure the joint names match the list above. If Mixamo names them
   `mixamorig:Hips` and so on, rename them; the driver matches by motor name.
4. **Publish the animation.** Right-click the `Animation` object, choose
   **Save to Roblox**, and copy the id it gives you (`rbxassetid://…` or just the
   digits).
5. **Paste the id into Config.** Open `src/shared/Config.luau` and fill the
   matching slot:

   ```lua
   local Animations: { [AnimSlot]: string } = {
       Idle = "1234567890",
       Guard = "1234567891",
       Jab = "1234567892",
       -- ...
   }
   ```

   Ids may be bare digits; the driver adds `rbxassetid://` for you.
6. **Rebuild and play.** The driver detects a non-empty id and plays that track
   at `Action` priority, stepping the procedural pose aside for the clip's
   duration. Remove the id to go back to the procedural version.

### Timing note

Mixamo clips are retimed to the game's punch windows: `PoseAnimator` plays the
track once at normal speed and holds the pose layer back until
`mixamoBusyUntil`, which is the attack's total time from `Config.Attacks`. If a
clip feels too slow or fast, either trim it in the Studio animation editor or
adjust the `windup` / `active` / `recovery` values for that attack.

### Voice / sound assets

`AudioEngine` stays silent until you configure ids. Drop them in via
`AudioEngine.configure({ whoosh = "...", hit = "...", block = "...", bell = "..." })`
from `src/client/init.client.luau`. The call sites for every punch, block and
round bell are already wired.

---

## Project layout

```
default.project.json          Rojo tree (DataModel -> services)
build/KnockoutRing.rbxlx      Built place file
src/
  shared/                     Runs on both sides
    Config.luau               All tuning, animation slots, bot profiles
    CombatCore.luau           Pure rules: stamina, guard, combos, KO
    AIBrain.luau              Bot decisions with a seeded RNG
    Poser.luau                CFrame pose math for Motor6D.Transform
    AnimationLibrary.luau     Procedural poses per state
    Net.luau                  RemoteEvent names and accessors
    Types.luau                Shared data shapes
  server/
    init.server.luau          Entry point
    lib/
      Arena.luau              Code-built ring, ropes, crowd, lighting
      BoxerFactory.luau       Jointed rig with gloves, trunks, headguard
      PoseAnimator.luau       Pose crossfade + Mixamo track layer
      Match.luau              Queue, rounds, clock, hits, bot loop, snapshots
    Engine/                   Character, spatial and object helpers
  client/
    init.client.luau          Wires input, HUD, camera, feedback
    CombatInput.luau          Keyboard / gamepad / touch bindings
    Hud.luau                  Lobby, HUD, hit feedback
    Engine/
      CameraEngine.luau       FirstPerson, ThirdPerson, Isometric, Cinematic
      AudioEngine.luau        Sound pool (silent until ids are set)
      VFXEngine.luau          Pooled effect playback
      AnimationEngine.luau    Client animation helpers
      UIEngine.luau           Screen registry
tests/
  Harness.luau                Lune loader with custom Luau environment
  run.luau                    26 headless tests for rules, poses and AI
```

---

## Architecture notes

- **Server authoritative.** Clients send intents only: `RequestAttack`,
  `RequestBlock`, `RequestDodge`, `RequestMove`, `RequestQueue`,
  `RequestCancelQueue`. The server validates, resolves hits and replicates
  snapshots. Nothing a client sends is trusted for damage.
- **Two animation layers.** Procedural poses are always available so a fresh
  place is playable. Mixamo tracks override the pose layer per slot when an id
  is set, at `Action` priority, because the `Animator` and `Motor6D.Transform`
  both write the same joints.
- **Built rigs, not avatars.** The boxers are purpose-built models with elbow
  and knee joints. That gives Mixamo something to retarget onto and stops
  gloves clipping through forearms. During a bout the player's avatar is parked
  on a hidden staging floor out of sight; the camera follows the owned rig.
- **Pure rules.** `CombatCore`, `AIBrain`, `Poser` and `AnimationLibrary` touch
  no Roblox services, which is what lets the test suite run headlessly.

---

## Testing

```bash
lune run tests/run.luau
```

Expected: `26 passed, 0 failed`.

Strict typecheck (needs `luau-lsp` and a sourcemap):

```bash
rojo sourcemap default.project.json -o sourcemap.json
luau-lsp analyze --defs=<path>/globals.d.luau --sourcemap=sourcemap.json \
  --platform=roblox src/shared/*.luau src/server/init.server.luau \
  src/server/lib/*.luau src/server/Engine/*.luau \
  src/client/*.luau src/client/Engine/*.luau
```

---

## Known gaps

- No play test has been done in Studio yet. The build, typecheck and headless
  tests pass; camera feel, pose blending and hit timing still want a real
  session.
- Audio is silent until sound asset ids are configured.
- `archive/unused-engines/` holds repo modules that are not part of the Rojo
  tree.
