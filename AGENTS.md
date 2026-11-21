# Project notes

freecode reads this file before every change. Add anything it should always remember about this project.

## What this is

Knockout Ring: a server-authoritative Roblox boxing game in Luau (`--!strict`),
built as a Rojo project. PvP queue plus PvAI with three bot difficulties.

## Decisions worth keeping

- **Real repo modules only.** The source repo's `src/engine` files were kept and
  fixed. Its `src/shared` and `src/server` files were committed as raw `git diff`
  text, not source, so they were discarded.
- **Custom jointed rig, not player avatars.** `BoxerFactory` builds the boxer
  with R15-style Motor6D names plus elbow/knee joints so Mixamo retargets onto
  it and gloves do not clip. The player's own avatar is parked on a hidden
  staging floor (`Stash` in `Match.luau`) during a bout; the camera follows the
  rig tagged `OwnerUserId`. The staging floor is walked on, not anchored,
  because an anchored root stops the Humanoid reporting `MoveDirection`, which
  feeds `RequestMove`.
- **Two animation layers.** `PoseAnimator` plays procedural poses from
  `AnimationLibrary` by default. A non-empty `Config.Animations[slot]` plays a
  Mixamo track at `Action` priority instead, for that clip's duration.
- **Pure rules.** `CombatCore`, `AIBrain`, `Poser`, `AnimationLibrary` touch no
  Roblox services, so `tests/run.luau` runs them headlessly under Lune.
- **Combo belongs to the attacker.** `CombatCore.resolveHit(attacker, defender,
  attack, now, blocking)` increments the attacker's combo. It used to live on the
  defender and got zeroed on every hit, so it never accumulated.
- **Server modules live in `src/server/lib/`** so `init.server.luau` can require
  them without path collisions.
- **Players move via `RequestMove`.** The client samples the character
  controller's `MoveDirection` (keyboard/gamepad/touch all work for free) and
  sends it; the server owns speed and position.
- `archive/unused-engines/` holds repo engines that are deliberately not in the
  Rojo tree.

## Toolchain (installed outside the project)

- `/home/ubuntu/tools/rojo/rojo`
- `/home/ubuntu/tools/lsp/luau-lsp`
- `/home/ubuntu/tools/lune/lune`
- `/home/ubuntu/tools/globals.d.luau`

`/tmp` downloads get wiped; keep tools under `/home/ubuntu/tools`.

## Commands

- Build: `rojo build default.project.json -o build/KnockoutRing.rbxlx`
  (the `build/` directory must exist first).
- Typecheck: `cd /home/ubuntu/project && rojo sourcemap default.project.json -o
  sourcemap.json && luau-lsp analyze --defs=/home/ubuntu/tools/globals.d.luau
  --sourcemap=sourcemap.json --platform=roblox <files>`
- Tests: `lune run tests/run.luau` (expect `26 passed, 0 failed`).

## Analyzer quirks hit repeatedly

- Iterating a table typed `{ AttackId }` widens elements to `string`; cast with
  `id :: Config.AttackId`.
- Assigning `nil` over a required map value errors; build a new table instead.
- `_ = x` is an unknown global; use `_param` naming.
- Return-type lists need parentheses.
- Module-level optional variables assigned later trip strict mode; prefer one
  concrete record (see `HudState` in `Hud.luau`).
- `Config.Attacks` is `{ [string]: AttackDef }` accessed via `Config.attack(id)`
  because union-keyed indexing upsets the new solver.
- `src/shared/Types.luau` ends with `return {}` so it can be required and still
  used for types.

## Status

- 26/26 headless tests pass; full strict typecheck clean; Rojo build succeeds.
- No Studio play test yet. Audio is silent until ids are configured.
- No Git repo initialised in the project.
