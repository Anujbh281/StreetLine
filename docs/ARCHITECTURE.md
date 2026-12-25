# STREETLINE Architecture

## Current architecture

STREETLINE is a Godot 4.8 GL Compatibility project organized around a small set of
global services, scene-owned gameplay systems, and reusable procedural track/UI
components.

- `scenes/main/` owns the active race scene.
- `scenes/menus/` owns the main menu.
- `scenes/ui/` owns HUD and overlay presentation.
- `scenes/vehicles/` owns the player vehicle scene.
- `scenes/world/` owns track scene composition.
- `scripts/core/` owns app state, configuration, scene transitions, settings,
  input routing, and achievement persistence.
- `scripts/racing/` owns race orchestration.
- `scripts/vehicles/` owns local, remote, and rival vehicle behavior.
- `scripts/world/` owns procedural track and environment implementation.
- `scripts/network/` owns LAN discovery and multiplayer session/race synchronization.
- `scripts/audio/` owns procedural audio and routing.
- `scripts/ui/` owns menus, HUD, overlays, and shared presentation styling.
- `tools/` owns headless validation and development inspection scripts.

## Refactoring boundaries implemented

- `scripts/racing/RacePositionTracker.gd` is a pure, scene-independent helper for
  finish-plane crossing, nearest-path lookup, and normalized sprint progress.
- `scripts/network/LanDiscoveryService.gd` owns UDP host broadcasting, discovery
  listening, stale-server pruning, and discovered-server dictionaries.
- `LanManager` retains ENet/lobby/RPC authority and exposes the same public
  discovery/lobby methods to existing UI and race code.
- `RaceController` disconnects LAN signals in `_exit_tree()` so scene removal
  cannot leave callbacks attached to a freed race object.
- `verify_project.gd` includes direct race-position helper coverage in addition
  to loading every scene and checking autoload buses.

## Major scene relationships

`MainMenu.tscn` is the initial scene. It owns the showroom and opens mode,
achievements, settings, and LAN lobby overlays. Starting a mode routes through
`RaceConfig` and `SceneManager` to a track scene under `scenes/world/`.

Each track instantiates a `RaceController` through `BaseTrack._attach_race_controller()`.
The race controller creates the local vehicle, any rival or remote vehicles,
the minimap, and the results presentation. The player vehicle owns its camera,
HUD, pause menu, physics, and vehicle visual effects.

The LAN lobby creates and updates a session through `LanManager`. The host pushes
mode/track configuration, all peers report race scene readiness, and `LanManager`
starts the synchronized countdown. During racing, unreliable snapshots flow to
`RaceController`, which updates remote vehicles and standings.

## Communication patterns

- `SceneManager` owns asynchronous scene transition requests and completion.
- `RaceConfig` is the shared mode/track/session configuration registry.
- `GameManager` owns application state and selected vehicle identity.
- Signals are used for lifecycle events, UI updates, LAN state changes,
  achievements, player collisions, and results requests.
- Direct node calls are used where dependencies are explicit and stable.
- Multiplayer transport remains isolated in `LanManager`/RPC endpoints.
- UI must not modify vehicle physics or network authority directly.

## Autoload responsibilities

- `GameManager`: application lifecycle state and selected vehicle.
- `SceneManager`: scene transitions and transition state.
- `SettingsManager`: persistent settings and audio bus application.
- `InputManager`: global pause input routing.
- `RaceConfig`: mode, track, drag, lap, and local multiplayer configuration.
- `AudioManager`: synthesized streams, playback, bus routing, and vehicle audio.
- `AchievementManager`: definitions, save state, unlock progress, and toast events.
- `LanManager`: LAN discovery, ENet session/lobby state, and race packet exchange.

## Vehicle architecture

The local player vehicle is `scripts/vehicles/PlayerVehicle.gd`, attached to
`scenes/vehicles/PlayerVehicle.tscn`. It remains the physics coordinator and
preserves exported tuning compatibility, while focused components own selected
vehicle responsibilities:

- `VehicleInput`: normalized throttle, brake, steering, handbrake, reset, camera,
  and gear-shift requests.
- `VehicleTransmission`: gear index, gear text, RPM normalization, reverse,
  automatic band calculation, manual shift requests, shift cooldown, and signals.
- `VehicleDriftController`: GRIP, DRIFTING, and RECOVERING state; drift grip,
  charge, straighten grace, recovery, and drift-exit boost state.
- `VehicleCamera`: normal, distant, and hood cameras, mouse orbit/zoom,
  smoothing, drift yaw lag, ray occlusion, and speed-sensitive FOV.
- `VehicleVFX`: tire smoke and pooled skid marks.
- `RemoteVehicle`: multiplayer presentation and snapshot interpolation only.
- `RivalAI`: path-following control and CharacterBody3D movement for solo races.

The vehicle physics loop remains in `PlayerVehicle` to preserve the established
arcade-sim behavior. It coordinates the components, applies lateral/longitudinal
forces, surface grip, speed limits, collision deflection, and existing public
physics state. Component extraction does not change the public `drift_state`,
`current_gear`, wheel, camera aliases, or scene/setup interfaces.

### Physics update flow

1. `VehicleInput` samples normalized controls and action-just-pressed events.
2. `PlayerVehicle` decomposes velocity into forward/lateral components.
3. `VehicleDriftController` updates drift state and drift-exit boost state.
4. Player physics applies steering/yaw, tire grip, lateral slip limits,
   throttle/brake/reverse, drag, drift scrub, and collision deflection.
5. `VehicleTransmission` calculates gear/RPM presentation and supports automatic
   or explicitly configured manual shifting.
6. Wheel/suspension/chassis presentation, `VehicleVFX`, HUD, camera, and audio
   consume resulting state.

Manual shifting is supported by `VehicleTransmission` with `shift_up` and
`shift_down` input actions. It remains automatic by default to preserve behavior.

### Vehicle configuration Resources

Reusable car configuration is stored in `resources/vehicles/*.tres` as
`VehicleConfiguration` Resources. They contain model identity, engine,
transmission, steering/grip, drift, suspension, and mass settings.

`GameManager.VEHICLE_CATALOG` retains its existing public dictionary fields and
adds a `config` path for each car. `PlayerVehicle` loads the matching Resource
and falls back to the existing catalog-derived tuning if a Resource is unavailable.
This keeps current scenes and add/select call chains compatible.

## Racing architecture

`RaceController` owns the active race session. Tracks provide path points,
checkpoints, spawn transforms, surface information, finish position, and finish
forward direction. The race controller owns countdown state, lap/sprint/drift/
drag/VS mode updates, local finish detection, standings, minimap, HUD, and results.

Future extraction should preserve public methods and signals, especially
`setup()`, finish signals, multiplayer callbacks, restart requests, and scene
return requests.

## AI architecture

`RivalAI` is a lightweight CharacterBody3D path follower used for solo VS, Drag,
Circuit, and Sprint races. It owns reaction delay, lane offset, waypoint
progress, corner speed reduction, wheel motion, and drag finish behavior.

## Multiplayer architecture

LAN uses Godot 4 ENet on port `7777` and PacketPeerUDP discovery on port `7778`.
`LanManager` owns host/client setup, lobby profile and ready state, scene-ready
coordination, synchronized countdown, 20 Hz unreliable ordered vehicle snapshots,
and reliable finish packets.

Packet and RPC names must remain stable during internal refactoring:

- Lobby/profile/config synchronization.
- `_rpc_peer_scene_ready`.
- `_rpc_begin_countdown`.
- `_rpc_vehicle_snapshot`.
- `_rpc_player_finished`.

## Resource and configuration conventions

- Static mode and track metadata currently lives in `RaceConfig`.
- Drag presets and drift medals/duration live in `RaceConfig`.
- Vehicle catalog values live in `GameManager.VEHICLE_CATALOG`.
- Player tuning exports live on `PlayerVehicle`.
- Track-specific geometry and environment stays in track subclasses.
- User settings use `user://settings.cfg`.
- Achievements use `user://achievements.json`.

Future Resources should be grouped under `resources/vehicles/`,
`resources/tracks/`, `resources/physics/`, and `resources/configuration/` rather
than replacing existing public dictionaries without a migration step.

## Adding a car

1. Add the model under `CarsModel/` and preserve its `.import` metadata.
2. Add a vehicle catalog entry in `GameManager.VEHICLE_CATALOG`.
3. Configure top speed, acceleration, braking, reverse, steering, grip, and mass.
4. Ensure the model wheel nodes use the existing `Wheel_` naming convention.
5. Verify the local vehicle, car selection, rival model fallback, and remote model
   instantiation.

The preferred resource workflow is:

1. Create `resources/vehicles/<car-id>.tres`.
2. Set `model_path`, model name/class, engine, transmission, grip, steering,
   drift, suspension, and mass values.
3. Add the resource path as the catalog entry's `config` field.
4. Keep the existing catalog tuning fields for compatibility if external code
   depends on them.
5. Verify the car loads with its own gear ratios and distinctive handling values.

## Adding a track

1. Add a track scene under `scenes/world/`.
2. Subclass `BaseTrack` and implement `_build_track_geometry()`.
3. Populate `track_id`, `is_closed_loop`, `path_points`, `checkpoint_indices`,
   `spawn_slots`, `finish_position`, `finish_forward`, and surface dimensions.
4. Add the track registry entry in `RaceConfig.TRACKS`.
5. Add allowed-track references to the appropriate mode entries.
6. Verify road/surface info, spawn grid, finish gantry, checkpoints, minimap,
   respawn, rival, and multiplayer spawns.

## Adding a game mode

1. Add a `RaceConfig.Mode` value and mode metadata entry.
2. Define allowed tracks and defaults.
3. Add mode branches to `RaceController` in focused update/finish functions.
4. Add UI mode presentation and multiplayer configuration fields if needed.
5. Add achievement/stat integration only through explicit race result data.
6. Verify countdown, finish, HUD, results, restart, pause, and multiplayer behavior.

## Extending multiplayer

1. Preserve peer IDs, slot ordering, RPC names, authority annotations, and packet
   field names.
2. Keep discovery separate from racing packet traffic.
3. Define clear serialization/validation methods for network dictionaries.
4. Reconcile authority at the host for lobby and ready state.
5. Interpolate or extrapolate remote snapshots without copying host-only race state.
6. Cleanly disconnect peers and close UDP/ENet sockets on leave/session failure.
7. Test with at least two computers for host, join, ready, countdown, standings,
   finish, and disconnect behavior.
