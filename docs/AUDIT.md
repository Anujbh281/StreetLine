# STREETLINE Refactoring Audit

## Status

This audit precedes implementation. It records the baseline, dependency map, and
highest-risk cleanup targets. No gameplay scripts or scene behavior were changed
while producing this report.

## Baseline validation

- `verify_project.gd`: passed; all 19 scene files loaded and instantiated.
- `verify_upgrade.gd`: passed; countdown locking, reverse gear, all 12
  mode/track combinations, LAN lobby hosting/cleanup, and mode track lists passed.
- Both validators report ObjectDB instances leaked at process exit. This needs
  further investigation before dead-code or lifecycle cleanup is performed.
- The worktree already contains modified and untracked project files. They have
  not been reset or overwritten.

## Oversized or mixed-responsibility scripts

| Script | Lines | Primary audit finding |
|---|---:|---|
| `scripts/world/BaseTrack.gd` | 968 | Combines materials, geometry, track utilities, environment, scenery, road markings, and race-controller attachment. It is better treated as a track foundation, not a monolithic implementation. |
| `scripts/ui/LanLobbyOverlay.gd` | 863 | Mixes lobby/network presentation, control population, custom drawing, typography, and live session state. |
| `scripts/ui/MainMenu.gd` | 830 | Mixes menu application flow, 3D showroom lifecycle, vehicle display, overlay ownership, currencies/profile, feature placeholders, and UI styling. |
| `scripts/vehicles/PlayerVehicle.gd` | 709 | Combines model loading, collision, input, engine/drift physics, surface queries, wheel visuals, camera, HUD, pause, menus, audio, and scene transitions. |
| `scripts/racing/RaceController.gd` | 717 | Acts as race session, lap/checkpoint logic, drift/drag/Vs modes, rival management, LAN standings, HUD construction, results, achievements, and scene restarts. |
| `scripts/world/DowntownCity.gd` | 663 | Environment track implementation mixes procedural materials, roads, curbs, guardrails, buildings, vegetation, collisions, spawning, and a showcase camera. |
| `scripts/ui/SpeedometerHUD.gd` | 588 | Large presentation component; audit for data update responsibilities and disconnected state. |
| `scripts/ui/PauseMenu.gd` | 499 | Manages pause UI, tree pause state, LAN pause exceptions, settings overlay, input, and scene actions. |
| `scripts/audio/AudioManager.gd` | 428 | Procedural synthesis is separate enough, but the manager also owns bus routing, vehicle loop state, UI playback, and game-state reactions. |
| `scripts/network/LanManager.gd` | 426 | Combines ENet lifecycle, lobby state, UDP discovery, ready barriers, RPC protocols, snapshots, and achievement hooks. |

The addon scripts under `addons/godot_mcp/` are tool infrastructure and are not
part of the game architecture.

## Concrete risks

1. **Race orchestration is too broad.** `RaceController` owns race mode branches,
   vehicle spawning, finish planes, standings, HUD, network callbacks, achievements,
   and lifecycle transitions. This is the highest-priority split.
2. **Vehicle physics is tightly coupled to presentation and globals.**
   `PlayerVehicle` directly loads models, builds its camera/HUD, talks to audio,
   achievements, LAN, pause UI, and race state while performing physics.
3. **LAN discovery and network session state are merged.** UDP discovery,
   ENet peers, lobby profile state, race readiness, snapshots, and finish packets
   are all in `LanManager`. The packet API is working and must remain stable.
4. **Track base is both geometry library and race host.** `BaseTrack` provides
   reusable builders and also dynamically attaches `RaceController`.
5. **Global coupling is widespread.** Gameplay, UI, networking, audio, and
   achievements depend repeatedly on named autoloads and `/root/*` lookups.
6. **Lifecycle and signal cleanup need proof.** Several UI and race signal
   connections are created after scene instantiation, but disconnect behavior is
   not consistently owned. Baseline ObjectDB leaks reinforce the need for lifecycle
   validation.
7. **Long hardcoded configuration remains.** Vehicle tuning is split between
   `GameManager.VEHICLE_CATALOG` and exported values in `PlayerVehicle`;
   modes/tracks/live race values are in dictionaries and magic constants.
8. **Repeated node discovery is used for fragile state.** Pause menus, race
   controllers, and player vehicles find nodes through current-scene and `/root`
   paths instead of consistently receiving explicit dependencies.
9. **Race progress calculations are duplicated.** Path-nearest progress,
   finish-plane crossing, rival progress, and player progress use separate logic.
10. **Resource loading is partly dynamic.** Several scripts use `load()` for
   models and scenes. Working paths must be preserved; cache or preloaded
   references should be used only where safe.

## Autoload map

| Autoload | Verified responsibility | Audit direction |
|---|---|---|
| `GameManager` | Broad app state and vehicle catalog/selection | Keep small; move vehicle configuration out of scripts/catalog as Resource data when safe |
| `RaceConfig` | Mode, track, drag, lap, multiplayer, and local profile state | Approaching configuration responsibility; split static registries/resources from mutable session state later |
| `SceneManager` | Scene transition validation and completion signals | Keep as a global scene service |
| `SettingsManager` | Persistent user settings and audio bus application | Keep; remove UI-specific dependencies |
| `InputManager` | Global pause input routing | Keep small |
| `AudioManager` | Procedural audio, vehicles, UI, bus routing, and state events | Keep one service; separate synthesis from playback if useful after behavior is stable |
| `AchievementManager` | Achievement definitions, persistent state, toasts, and convenience hooks | Remove gameplay cross-calls gradually; provide explicit event/record methods |
| `LanManager` | Session, lobby, discovery, ready barrier, RPC, and race packet service | Split discovery/session/lobby/race-state only after protocol is preserved |

## Dependency map

- `MainMenu` -> `GameManager`, `RaceConfig`, `LanManager`, `SettingsManager`,
  `AchievementManager`, `AudioManager`, overlay scenes.
- `ModeSelectorOverlay` -> `RaceConfig`, `SceneManager`, `LanManager`, audio.
- `LanLobbyOverlay` -> `LanManager`, `RaceConfig`, `GameManager`, audio, UI styles.
- Track scene -> `BaseTrack` builders -> `RaceController` attachment.
- `RaceController` -> track data, `PlayerVehicle`, `RivalAI`, `RemoteVehicle`,
  `RaceConfig`, `LanManager`, `GameManager`, audio, achievements, results/minimap.
- `PlayerVehicle` -> vehicle catalog, track surface API, camera/HUD, pause menu,
  `VehicleVFX`, audio, achievement, and LAN return actions.
- `LanManager` -> `RaceConfig`, `GameManager`, ENet, UDP discovery, achievement.
- `PauseMenu` -> `InputManager`, `RaceConfig`, `LanManager`, `GameManager`,
  `SettingsOverlay`, current scene vehicle/race controller.
- Achievement persistence -> `RaceConfig` for some drag presets and `AudioManager`
  for unlock sound; no network authority.

## Safe first refactoring targets

1. Add focused pure/state helpers that do not alter public APIs.
2. Centralize static mode/track/drag/car data only after usage is mapped.
3. Extract race-state data classes and countdown/checkpoint/pl standings helpers
   out of `RaceController`.
4. Extract vehicle input/tuning/drift/camera/audio/VFX responsibilities into
   components only where public behavior remains stable.
5. Split `LanManager` protocol internals without changing RPC names or packet
   dictionaries.
6. Split large UI presentation code only after signal lifecycles and close behavior
   are verified.
7. Remove dead code only after scene, resource, dynamic load, and tool references
   are confirmed.

## Deferred or risky areas

- Multiplayer authority and RPC fields are considered compatibility-sensitive.
- Track procedural output must remain byte-for-byte visually stable where practical.
- Vehicle tuning and wheel/camera behavior must remain stable until automated
  physics checks cover it.
- `BaseTrack` inheritance and public helper names are used by track subclasses.
- Existing `ARCHITECTURE.md`, save JSON, `user://settings.cfg`, scene UID,
  node names, RPC names, and `RaceConfig` dictionaries must remain compatible.

## Implementation progress

- Extracted pure finish-plane and path-progress calculations into
  `scripts/racing/RacePositionTracker.gd`.
- Extracted UDP discovery and beacon lifecycle into
  `scripts/network/LanDiscoveryService.gd`.
- Added race-controller LAN signal disconnection on scene exit.
- Added direct headless coverage for race-position calculations.
- Preserved the existing public multiplayer, scene, RPC, and save interfaces.
- Centralized each of the four existing cars in
  `resources/vehicles/*.tres` through `VehicleConfiguration`.
- Extracted normalized input into `VehicleInput`.
- Extracted automatic/manual gear and RPM presentation into
  `VehicleTransmission`.
- Extracted GRIP/DRIFTING/RECOVERING and drift-exit boost state into
  `VehicleDriftController`.
- Extracted chase/distant/hood camera smoothing and ray occlusion into
  `VehicleCamera`.
- Preserved `RemoteVehicle` as snapshot presentation and `RivalAI` as independent
  path-follower control; neither was moved into the local player physics loop.

## Vehicle phase remaining debt

- Wheel/suspension appearance remains coordinated with physics in `PlayerVehicle`;
  extraction should occur only if it yields independent testing and lifecycle
  benefits.
- Vehicle audio remains routed through the global `AudioManager`; a dedicated
  `VehicleAudio` facade can be added later without changing bus behavior.
- Collision and surface physics remain in `PlayerVehicle`, which is intentional
  until a full dynamics test harness exists.
- Manual transmission is implemented in the component, but no settings UI or
  save option currently exposes it.
