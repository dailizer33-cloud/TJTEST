# Safe Zone / Dungeon Target Guard — Test Branch

This repository is an isolated test area. No files in `NEWTJ` are changed by this work.

## Current state

- Branch: `test/safe-zone-dungeon-guard`
- Delta test build: `main.lua` (safety patch applied to the NEWTJ baseline snapshot).
- Reusable guard module: `src/safety/target_guard.lua`
- Scope: reject display/sign decoys, Safe Zone targets, Dungeon targets, and targets whose raycast route is obstructed.
- Integration status: **isolated test copy only**; NEWTJ production `main` remains unchanged.
- Runtime status: **not yet tested in Roblox Delta**. Treat this as a test build, not a proven-safe production release.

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
- Desktop: uses `MouseBehavior.LockCenter` and restores the prior mouse behavior/icon state.
- Touch devices: applies a shoulder-camera `Humanoid.CameraOffset` without a per-frame camera loop, then restores the previous offset.
- Source/Raw GitHub parity checked. Runtime behavior still requires Delta testing.

## Implemented test update — Monster hitch / freeze reduction

- Removed duplicate Safe Zone path checks from the outer movement step; the movement adapter now performs the route check once and skips the already-checked origin sample.
- Reduced the Monster movement writer from 30 Hz to 15 Hz and target-follow work from about 16.7 Hz to about 8.3 Hz.
- Cached forbidden-zone part geometry as a conservative world AABB plus exact oriented-box check; cache refreshes when a zone part's CFrame or Size changes. Geometry read errors fail closed.
- Reduced full Workspace/PlayerGui scan cadence: minimum interval 3 seconds, fallback interval 4 seconds.
- Preserved boss rear positioning, boss-only Fly, Shift Lock, target filtering, and Safe Zone/Dungeon route rejection.
- Validation: source-level assertions and GitHub branch fetch checks passed. No Luau compiler is available in this environment, and Roblox Delta runtime/performance has not yet been tested.
