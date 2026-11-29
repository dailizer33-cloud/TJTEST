# TJTEST — Repository Guide

TJTEST follows the repository organization pattern used by NEWTJ. The runnable Delta entrypoint remains at the repository root.

## Quick links

| Area | Purpose |
|---|---|
| [main.lua](./main.lua) | Main Delta test script; keep at root for the Raw execution URL |
| [src/](./src/) | Reusable source modules |
| [src/safety/target_guard.lua](./src/safety/target_guard.lua) | Safe Zone, Dungeon, decoy, and obstruction guard |
| [tools/](./tools/) | Standalone diagnostics and development utilities |
| [tests/](./tests/) | Validation checklists and test evidence |
| [README.md](./README.md) | Current status, Delta command, integration notes, and test plan |

## Repository rules

- Do not move or rename `main.lua`; existing Delta Raw links depend on its root path.
- Keep reusable modules under `src/`, utilities under `tools/`, and validation material under `tests/`.
- Keep this repository isolated from NEWTJ production until the user explicitly approves integration.
- Organizing files must not change Lua behavior or silently merge branches.

---

This repository is an isolated test area. No files in `NEWTJ` are changed by this work.

## Current state

- Source baseline: `fix/dungeon-guard-perf`
- Layout branch: `chore/mirror-newtj-layout`
- Delta test build: `main.lua` (kept at repository root for the existing Raw URL).
- Reusable guard module: `src/safety/target_guard.lua`
- Scope: reject display/sign decoys, Safe Zone targets, Dungeon targets, and targets whose raycast route is obstructed.
- Integration status: **isolated test copy only**; NEWTJ production `main` remains unchanged.
- Runtime status: **not yet validated as stable in Roblox Delta**. The latest user test reports that severe stuttering still persists. The current performance changes are therefore insufficient and must not be described as a fix.

## Delta test command

`loadstring(game:HttpGet("https://raw.githubusercontent.com/dailizer33-cloud/TJTEST/test/safe-zone-dungeon-guard/main.lua"))()`

## Integration contract

The caller must provide these adapter functions:

- `getPosition(model)` — return the target's world position.
- `isSafeZone(position)` — return true when the position is inside a Safe Zone.
- `isDungeon(position)` — return true when the position is inside a Dungeon or other exit-risk interior.
- `raycast(origin, targetPosition, targetModel)` — return the first hit Instance, or nil when the path is clear.

Optional:

- `isForbiddenArea(position)` — return true and an optional reason for any additional blocked area.

The guard fails closed when required checks are missing or throw errors. A blocked/unknown route must be skipped, not force-warped.

## Required validation sequence

1. Normal monster in open terrain — accepted.
2. Monster model or ancestor named/tagged as sign, poster, billboard, display, showcase, statue, or decoration — rejected.
3. Monster/item inside a Safe Zone — rejected.
4. Monster/item inside a Dungeon — rejected.
5. Target behind a tree, rock, mountain, or other raycast obstruction — rejected.
6. Target itself is the raycast hit — accepted.
7. Missing zone detector or raycast adapter — rejected safely.
8. Confirm no Safe Zone/Dungeon entry and no stuck-inside recovery loop during repeated target scans.

Do not enable production Auto Farm/Warp based on this scaffold alone.

## Implemented test update — Monster Shift Lock

- Shift Lock activates when Monster starts and is restored when Monster stops.
- Delta Android touch only: applies a shoulder-camera `Humanoid.CameraOffset` without a per-frame camera loop, then restores the previous offset.
- Desktop mouse lock, mouse icon handling, and the related saved-state fields were removed.
- Runtime behavior still requires testing in Delta on an Android tablet.

## Implemented update — Delta Android tablet movement simplification

The current `main.lua` movement changes are intentionally limited to the isolated test branch:

- Added a single Android touch platform check using `UserInputService:GetPlatform()` and `Enum.Platform.Android`.
- Fly can be toggled only when the runtime is Android with touch input.
- Fly vertical controls accept Touch input only; MouseButton1 is no longer used for Fly.
- Monster Warp refuses to start when the runtime is not Android touch.
- Monster movement is now ground-walk only: it sends a horizontal direction through `Humanoid:Move()` like a normal touch player.
- Monster no longer uses movement-time `CFrame` writes, hop warps, velocity resets, boss Fly, orbit destinations, or dodge destinations.
- The Monster loop fires only the Bite attack; the game's `AntRemotes.Move` movement skill and its helper/export were removed because they can teleport/lift the character.
- For a confirmed boss target, ground walking approaches a horizontal rear offset and uses an orientation constraint to face the boss; it never writes the character's position.
- Monster auto-loot implementation was removed from ground-walk mode, including `firetouchinterest`, the `Collect` remote, loot chase/unstuck state, and related handlers.
- Monster no longer hides the local character, returns to a saved home CFrame when stopping, or calls the boss-Fly `SetFlying` remote.
- Removed Desktop Shift Lock (`MouseBehavior` / `MouseIconEnabled`) and kept only the Android shoulder-camera offset.
- Removed random movement noise from Monster virtual-joystick direction calculation.
- Removed idle sway and bounce, which wrote extra `HumanoidRootPart.CFrame` updates while standing still.
- Removed the additional Monster facing Slerp `CFrame` writer; normal Humanoid autorotation remains enabled.
- Preserved Safe Zone/Dungeon checks, movement ownership, WalkSpeed restoration, CameraOffset restoration, and STOP ALL cleanup.
- Added a per-execution session generation (`TAYJAY_SESSION_ID`); long-running loops use `_tjIsCurrentSession()` so loops from an older execute become stale even if a new run resets the shared stop flag.
- STOP ALL now belongs to its captured session, remains available for the next re-execution to invoke, and no longer resets the stop guard from the bottom of the file.

### Scope and limitations

- This update does not redesign every movement writer in the file. Player WARP, MM2 follow, and other direct position writers remain separate paths; they are not used by Monster ground-walk movement.
- The Android gate fails closed when platform detection is unavailable; this avoids accidentally enabling the movement path on an unsupported device.
- No claim is made that stuttering is fully fixed until the same test is run in Delta on the target Android tablet.
- `git diff --check` passed after the source update. No Luau compiler or Roblox runtime is available in this environment.

## Implemented test update — Monster hitch / freeze reduction (current baseline)

- Removed duplicate Safe Zone path checks from the outer movement step; the movement adapter now performs the route check once and skips the already-checked origin sample.
- Reduced the Monster movement writer from 30 Hz to 15 Hz and target-follow work from about 16.7 Hz to about 8.3 Hz.
- Cached forbidden-zone part geometry as a conservative world AABB plus exact oriented-box check; cache refreshes when a zone part's CFrame or Size changes. Geometry read errors fail closed.
- Reduced full Workspace/PlayerGui scan cadence: minimum interval 3 seconds, fallback interval 4 seconds.
- Preserved target filtering and Safe Zone/Dungeon route rejection; the current Android ground-walk mode has boss Fly, orbit/dodge movement, auto-loot, loot chase, and loot unstuck hops removed while retaining rear ground-walking for bosses.
- Validation so far: source-level assertions and GitHub branch fetch checks passed. No Luau compiler is available in this environment.
- **Latest runtime feedback: stuttering has not been resolved.** The above changes are only the current test baseline, not a verified performance fix.

## Next diagnostic direction — not yet implemented

Do not lower update rates or remove safety checks blindly. The next pass should isolate the actual frame-time cost before changing behavior:

1. Add lightweight, throttled timing counters around target discovery, forbidden-zone checks, raycasts, movement writes, animation-track lookup, and UI/ESP refreshes. Avoid per-frame console printing.
2. Compare Monster OFF versus Monster ON in the same location, then compare normal-target and boss-target behavior. Record whether the hitch is continuous or occurs during scans/target switches.
3. Inspect all active Heartbeat, RenderStepped/PreRender, and task loops for duplicate writers, unbounded work, repeated descendant enumeration, and connections that survive StopAll.
4. Inspect whether Fly, Shift Lock, or animation handling creates additional work during boss combat; Monster ground-walk intentionally keeps boss Fly and rear positioning disabled.
5. Use the measurements to change one hot path at a time, then repeat the same Delta test sequence. Preserve Safe Zone/Dungeon fail-closed behavior throughout.

No further performance optimization is claimed until the next Delta test confirms a measurable improvement without breaking target safety or StopAll cleanup.
