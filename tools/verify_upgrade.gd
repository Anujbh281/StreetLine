extends SceneTree

var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _fail(msg: String) -> void:
	failures.append(msg)
	push_error("VERIFY FAIL: " + msg)

func _run() -> void:
	var race_config := root.get_node_or_null("RaceConfig")
	var lan_mgr := root.get_node_or_null("LanManager")
	if race_config == null or lan_mgr == null:
		_fail("Autoloads missing (RaceConfig or LanManager)")
		quit(2)
		return

	print("=== TEST 1: COUNTDOWN LOCK & REVERSE GEAR ACROSS ALL MODES & TRACKS ===")
	var combos: Array[Array] = [
		[race_config.Mode.CIRCUIT, "circuit"],
		[race_config.Mode.CIRCUIT, "harbor"],
		[race_config.Mode.SPRINT, "sprint"],
		[race_config.Mode.SPRINT, "canyon"],
		[race_config.Mode.DRIFT, "drift"],
		[race_config.Mode.DRIFT, "skyline_drift"],
		[race_config.Mode.DRAG, "drag"],
		[race_config.Mode.VS, "circuit"],
		[race_config.Mode.VS, "harbor"],
		[race_config.Mode.VS, "sprint"],
		[race_config.Mode.VS, "canyon"],
		[race_config.Mode.VS, "drag"],
	]

	for pair in combos:
		var m = pair[0]
		var tid: String = pair[1]
		race_config.set_mode(m)
		race_config.selected_track_id = tid
		var scene_path: String = race_config.get_track_scene_path(tid)
		var packed := load(scene_path) as PackedScene
		if packed == null:
			_fail("Could not load track scene: " + scene_path)
			continue
		var track := packed.instantiate() as Node3D
		root.add_child(track)
		for _f in 4:
			await physics_frame

		var path_pts: PackedVector3Array = track.get("path_points")
		var cp_idx: Array = track.get("checkpoint_indices")
		var slots: Array = track.get("spawn_slots")
		if path_pts.size() < 2:
			_fail("%s has fewer than 2 path_points" % tid)
		if cp_idx.size() < 1:
			_fail("%s has no checkpoint_indices" % tid)
		if slots.size() != 4:
			_fail("%s has %d spawn_slots (expected 4)" % [tid, slots.size()])

		var car := track.get_node_or_null("PlayerVehicle") as CharacterBody3D
		if car == null:
			_fail("PlayerVehicle missing on %s" % tid)
			track.queue_free()
			await physics_frame
			continue

		var start_pos: Vector3 = car.global_position
		var fwd: Vector3 = -car.global_basis.z

		# Simulate 60 physics frames (~1s) during countdown, even holding brake/reverse!
		Input.action_press("brake")
		for _f in 60:
			await physics_frame
		Input.action_release("brake")

		var end_pos: Vector3 = car.global_position
		var delta_vec := end_pos - start_pos
		var delta_fwd := delta_vec.dot(fwd)
		var gear_int: int = int(car.get("current_gear"))
		var hud: Variant = car.get("speedometer_hud")
		var hud_gear: String = String(hud.get("_current_gear_text")) if hud != null else "?"
		var speed_val: float = float(car.get("speed_ms"))

		print("  [%s / %s] delta_len=%.5f delta_fwd=%.5f speed=%.4f gear=%d hud_gear=%s" % [
			race_config.get_mode_id(m), tid, delta_vec.length(), delta_fwd, speed_val, gear_int, hud_gear
		])
		if delta_vec.length() > 0.01:
			_fail("%s/%s moved during countdown! dist=%.4f" % [race_config.get_mode_id(m), tid, delta_vec.length()])
		if delta_fwd < -0.001:
			_fail("%s/%s moved BACKWARD during countdown! delta_fwd=%.4f" % [race_config.get_mode_id(m), tid, delta_fwd])
		if gear_int != 1 or hud_gear == "R":
			_fail("%s/%s showed wrong gear during countdown! gear=%d hud=%s" % [race_config.get_mode_id(m), tid, gear_int, hud_gear])

		# On Circuit/circuit, also verify real reverse engages only after unlock + brake held
		if m == race_config.Mode.CIRCUIT and tid == "circuit":
			var rc := track.get_node_or_null("RaceController")
			if rc != null:
				rc.set("phase", "RACING")
			car.set("pin_to_spawn", false)
			car.set("race_locked", false)
			Input.action_press("brake")
			for _f in 60:
				await physics_frame
			Input.action_release("brake")
			var rev_fwd := (car.global_position - start_pos).dot(fwd)
			var rev_hud: String = String(hud.get("_current_gear_text")) if hud != null else "?"
			print("  [UNLOCKED REVERSE CHECK] delta_fwd=%.2f hud_gear=%s" % [rev_fwd, rev_hud])
			if rev_fwd >= -1.0 or rev_hud != "R":
				_fail("Unlocked reverse did not engage properly! rev_fwd=%.2f hud=%s" % [rev_fwd, rev_hud])

		track.queue_free()
		await physics_frame

	print("=== TEST 2: LAN LOBBY OVERLAY & HOST/CLEANUP ===")
	var lan_scene := load("res://scenes/ui/LanLobbyOverlay.tscn") as PackedScene
	if lan_scene == null:
		_fail("Failed to load LanLobbyOverlay.tscn")
	else:
		var lobby := lan_scene.instantiate() as Control
		root.add_child(lobby)
		await process_frame
		lobby.call("open_overlay")
		await process_frame
		var err: int = int(lan_mgr.call("host_game"))
		if err != OK:
			_fail("LanManager.host_game failed: %d" % err)
		await process_frame
		var slot_count := lobby.get_node("%SlotsGrid").get_child_count()
		print("  LanLobby SlotsGrid children=%d, hosting=%s" % [slot_count, str(lan_mgr.get("is_host"))])
		if slot_count != 4:
			_fail("LanLobby SlotsGrid expected 4 cards, got %d" % slot_count)
		# Verify all modes populate track_option properly
		var track_opt := lobby.get_node("%TrackOption") as OptionButton
		var mode_opt := lobby.get_node("%ModeOption") as OptionButton
		for i in mode_opt.item_count:
			mode_opt.item_selected.emit(i)
			await process_frame
			print("  Mode %s -> %d tracks" % [mode_opt.get_item_text(i), track_opt.item_count])
			if track_opt.item_count < 1:
				_fail("Mode %s had 0 tracks in LanLobby" % mode_opt.get_item_text(i))
		lobby.call("close_overlay")
		await process_frame
		if bool(lan_mgr.get("is_host")) or bool(lan_mgr.get("is_connected_session")):
			_fail("LanManager did not clean up session on close_overlay()")
		lobby.queue_free()
		await process_frame

	print("=== TEST 3: MODE SELECTOR OVERLAY ===")
	var mode_scene := load("res://scenes/ui/ModeSelectorOverlay.tscn") as PackedScene
	if mode_scene == null:
		_fail("Failed to load ModeSelectorOverlay.tscn")
	else:
		var ms := mode_scene.instantiate() as Control
		root.add_child(ms)
		await process_frame
		ms.call("open_overlay")
		await process_frame
		race_config.set_mode(race_config.Mode.VS)
		ms.call("_refresh_ui")
		await process_frame
		ms.call("close_overlay")
		ms.queue_free()

	if failures.is_empty():
		print("ALL VERIFICATION CHECKS PASSED!")
		quit(0)
	else:
		print("VERIFICATION FAILED (%d issues):" % failures.size())
		for f in failures:
			print("  - " + f)
		quit(1)
