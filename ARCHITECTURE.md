# StreetLine Architecture

## Project map

- `scenes/menus/` owns the main menu and menu composition; `MainMenu.tscn` keeps UID `uid://pbly48317uy0`.
- `scenes/world/` contains the track scenes and shared city environment scenes.
- `scenes/ui/` contains reusable HUD, pause, settings, lobby, results, and achievement overlays.
- `scripts/core/` owns app state, settings, input routing, scene transitions, achievements, and race configuration.
- `scripts/vehicles/` owns player physics, remote and AI vehicles, and player vehicle VFX (`VehicleVFX.gd`).
- `scripts/racing/` owns race phases, countdown, checkpoints, finish detection, and race HUD orchestration.
- `scripts/world/` owns the shared track base and per-track route/environment setup.
- `scripts/network/` owns LAN discovery, ENet sessions, ready coordination, and replicated race data.
- `scripts/ui/` owns menu/HUD behavior and shared showroom style/chrome helpers.
- `scripts/audio/` owns synthesized streams, audio players, and audio bus routing.
- `assets/`, `shaders/`, and `CarsModel/` hold art, effects, and vehicle models; `tools/` contains development checks and inspection scripts.

## Autoloads and signal flow

`GameManager` holds app state and vehicle selection, emitting `game_state_changed`. `SceneManager` validates scene paths and emits transition start/completion signals. `SettingsManager` stores settings and emits `setting_changed`; `InputManager` routes pause input through `pause_requested`. `RaceConfig` is the shared mode/track/session registry. `AudioManager` follows game state and vehicle events. `AchievementManager` persists progress and emits unlock/change signals for overlays. `LanManager` owns discovery and ENet; lobby UI calls it, race scenes announce readiness, the host's ready barrier starts the synchronized countdown, and state/finish signals update remote race actors and results.

## Tuning and protocol reference

- Player vehicle tuning is exported in `scripts/vehicles/PlayerVehicle.gd`: default top speed `210 km/h`, acceleration `15.5`, braking `26`, reverse `45 km/h`, lateral grip `11.2`, drift entry `25 km/h`, drift lateral grip `2.45`, maximum drift angle `48°`, scrub drag `7.2`, and exit boost multiplier `0.14` for `0.72 s`.
- Drag mode distance presets live in `scripts/core/RaceConfig.gd`: `300 m`, `500 m`, and `900 m`; drift mode duration is `90 s`.
- LAN game traffic uses port `7777`; UDP discovery uses port `7778` (`scripts/network/LanManager.gd`).
- Keep exported scene resource paths, node names, signal names, autoload names, and LAN packet fields stable when changing internals.

## Windows portable export

From the project root in PowerShell, with Godot 4.8 and its Windows export templates installed:

```powershell
$godot = "$env:LOCALAPPDATA\Temp\Godot_v4.8-stable\Godot_v4.8-stable_win64.exe"
& $godot --headless --path . --export-release "Windows Desktop" "build/windows/StreetLine.exe"
Compress-Archive -LiteralPath "build/windows/StreetLine.exe" -DestinationPath "StreetLine-Windows-Portable.zip" -Force
```

The Windows preset embeds game data in the executable, so this produces a single-file portable archive.

## Next Month TODO

- Split `BaseTrack.gd`'s route generation, boundary setup, and scenery responsibilities if a future change can preserve existing track output exactly.
- Review the existing uncommitted project changes and decide which should be committed; this pass did not change gameplay scripts or delete files.
- Expand regression coverage for scene-wide unique-name references, track bounds, audio buses, and achievement persistence before future gameplay edits.
- Consider exporting the Windows build and checking the portable ZIP on a clean Windows install.
