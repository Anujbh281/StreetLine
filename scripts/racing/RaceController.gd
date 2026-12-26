extends Node
class_name RaceController

## Orchestrates all 5 game modes (CIRCUIT, SPRINT, DRIFT, DRAG, VS),
## spawning up to 4 racers (local, solo RivalAI, or LAN RemoteVehicle puppets),
## countdown/drag Christmas tree, checkpoints, drift scoring, minimap, audio & results.

const PLAYER_SCENE := preload("res://scenes/vehicles/PlayerVehicle.tscn")
const MINIMAP_SCENE := preload("res://scenes/ui/MinimapHUD.tscn")
const RESULTS_SCENE := preload("res://scenes/ui/RaceResultsOverlay.tscn")
const RIVAL_SCRIPT := preload("res://scripts/vehicles/RivalAI.gd")
const REMOTE_SCRIPT := preload("res://scripts/vehicles/RemoteVehicle.gd")
const POSITION_TRACKER_SCRIPT := preload("res://scripts/racing/RacePositionTracker.gd")
const TRAFFIC_CAR_SCRIPT := preload("res://scripts/vehicles/TrafficCar.gd")
const STYLE_SCORE_SCRIPT := preload("res://scripts/racing/StyleScoreManager.gd")

const SNAPSHOT_INTERVAL := 0.05  # 20 Hz unreliable_ordered LAN updates
const DRIFT_GRACE_TIME := 2.6

var track: BaseTrack
var mode: RaceConfig.Mode = RaceConfig.Mode.CIRCUIT
var is_multiplayer: bool = false
var local_vehicle: CharacterBody3D
var rival_ai: CharacterBody3D
var remote_vehicles: Dictionary = {}   # peer_id -> RemoteVehicle
var traffic_cars: Array[CharacterBody3D] = []
var style_manager: Node

# Race timing & countdown
var phase: String = "COUNTDOWN"   # "WAITING", "COUNTDOWN", "RACING", "FINISHED"
var countdown_timer: float = 3.2
var last_countdown_int: int = 4
var race_time: float = 0.0
var finished: bool = false
var heavy_collisions: int = 0
var network_send_timer: float = 0.0

# Exact finish-line plane locked to visual FinishGantry
var _finish_origin: Vector3 = Vector3.ZERO
var _finish_fwd: Vector3 = Vector3.FORWARD
var _finish_right: Vector3 = Vector3.RIGHT
var _prev_local_pos: Vector3 = Vector3.ZERO
var _has_prev_local_pos: bool = false

# Circuit & Sprint progress
var current_lap: int = 1
var total_laps: int = 3
var lap_start_time: float = 0.0
var best_lap_time: float = 9999.0
var next_cp_slot: int = 1
var checkpoint_positions: PackedVector3Array = PackedVector3Array()
var player_progress: float = 0.0
var rival_progress: float = 0.0

# Drift scoring
var drift_time_left: float = RaceConfig.DRIFT_DURATION_SEC
var drift_banked_score: int = 0
var drift_pending_score: float = 0.0
var drift_multiplier: int = 1
var drift_max_multiplier: int = 1
var drift_grace_timer: float = 0.0
var drift_charge_accum: float = 0.0

# Drag metrics
var drag_distance_m: float = 500.0
var drag_start_z: float = 4.5
var drag_green_time: float = -1.0
var drag_reaction_ms: float = -1.0
var drag_false_start: bool = false
var drag_trap_kmh: float = 0.0
var drag_bog_timer: float = 0.0
var rival_finished_time: float = -1.0
var rival_lap: int = 1
var rival_next_cp: int = 1

# Standings / remote results
var finished_records: Array[Dictionary] = []
var _last_results_payload: Dictionary = {}

# UI references
var hud_layer: CanvasLayer
var minimap: MinimapHUD
var results_overlay: RaceResultsOverlay
var objective_panel: PanelContainer
var objective_main: Label
var objective_sub: Label
var countdown_label: Label
var banner_label: Label
var _banner_timer: float = 0.0


func setup(parent_track: BaseTrack) -> void:
	track = parent_track
	mode = RaceConfig.selected_mode
	is_multiplayer = RaceConfig.is_multiplayer and LanManager.is_connected_session
	total_laps = RaceConfig.selected_laps
	checkpoint_positions = track.get_checkpoint_positions()

	if mode == RaceConfig.Mode.DRAG or (mode == RaceConfig.Mode.VS and track.track_id == "drag"):
		drag_distance_m = float(RaceConfig.get_drag_preset(RaceConfig.selected_drag_length)["distance_m"])
		if not track.spawn_slots.is_empty():
			drag_start_z = track.spawn_slots[0].origin.z

	var is_lap_mode := mode == RaceConfig.Mode.CIRCUIT or (mode == RaceConfig.Mode.VS and track.is_closed_loop)
	next_cp_slot = 1 if is_lap_mode else 0
	_init_finish_plane()

	_spawn_vehicles()
	_build_race_hud()
	_connect_lan_signals()
	_apply_countdown_lock(true)
	if local_vehicle != null:
		_prev_local_pos = local_vehicle.global_position
		_has_prev_local_pos = true

	if is_multiplayer:
		phase = "WAITING"
		_set_waiting_hud(1, LanManager.get_player_count())
		LanManager.notify_race_scene_ready()


func _init_finish_plane() -> void:
	if track.has_node("FinishGantry"):
		var gantry := track.get_node("FinishGantry") as Node3D
		_finish_origin = gantry.global_position
		_finish_fwd = Vector3(-gantry.global_basis.z.x, 0.0, -gantry.global_basis.z.z)
	else:
		_finish_origin = track.finish_position
		_finish_fwd = Vector3(track.finish_forward.x, 0.0, track.finish_forward.z)
	if _finish_fwd.length_squared() < 0.001:
		_finish_fwd = Vector3.FORWARD
	_finish_fwd = _finish_fwd.normalized()
	_finish_right = _finish_fwd.cross(Vector3.UP).normalized()


func crossed_finish_plane(prev_pos: Vector3, curr_pos: Vector3) -> bool:
	return POSITION_TRACKER_SCRIPT.crossed_finish_plane(
		prev_pos,
		curr_pos,
		_finish_origin,
		_finish_fwd,
		_finish_right,
		track.road_half_width
	)


func _spawn_vehicles() -> void:
	var slots := track.spawn_slots
	if slots.is_empty():
		slots.append(Transform3D(Basis.IDENTITY, Vector3(0.0, 0.1, 0.0)))

	var local_slot_idx := 0
	var my_peer_id := LanManager.get_local_peer_id()
	if is_multiplayer:
		var plist := LanManager.get_sorted_players()
		for p in plist:
			if int(p.get("id", 0)) == my_peer_id:
				local_slot_idx = posmod(int(p.get("slot", 0)), slots.size())
				break

	# Spawn local PlayerVehicle
	local_vehicle = PLAYER_SCENE.instantiate() as CharacterBody3D
	local_vehicle.name = "PlayerVehicle"
	local_vehicle.set("model_path", GameManager.selected_vehicle_path)
	var start_xf := slots[local_slot_idx]
	local_vehicle.transform = start_xf
	track.add_child(local_vehicle)
	local_vehicle.global_transform = start_xf
	local_vehicle.call("set_spawn_transform")
	if local_vehicle.has_signal("wall_hit"):
		local_vehicle.connect("wall_hit", _on_local_wall_hit)
	if local_vehicle.has_signal("restart_triggered"):
		local_vehicle.connect("restart_triggered", _on_restart_requested)
	if local_vehicle.has_signal("slingshot_overtake"):
		local_vehicle.connect("slingshot_overtake", func(_t: String): _show_banner("SLINGSHOT OVERTAKE!  +NITRO", Color("#38BDF8"), 1.5))
	if local_vehicle.has_signal("clean_air_landed"):
		local_vehicle.connect("clean_air_landed", func(air_s: float): _show_banner("CLEAN AIR  %.1fs  +NITRO" % air_s, Color("#2DD4BF"), 1.4))
	if local_vehicle.has_signal("sloppy_air_landed"):
		local_vehicle.connect("sloppy_air_landed", func(_air_s: float): _show_banner("HEAVY LANDING", Color("#FB923C"), 1.0))

	# Spawn LAN RemoteVehicle puppets
	if is_multiplayer:
		for p in LanManager.get_sorted_players():
			var pid := int(p.get("id", 0))
			if pid == my_peer_id:
				continue
			var s_idx := posmod(int(p.get("slot", 1)), slots.size())
			var remote := Node3D.new()
			remote.set_script(REMOTE_SCRIPT)
			var c_idx := int(p.get("color_index", 0))
			var col: Color = RaceConfig.PLAYER_COLORS[posmod(c_idx, RaceConfig.PLAYER_COLORS.size())]["color"]
			remote.name = "Remote_%d" % pid
			remote.add_to_group("race_opponents")
			track.add_child(remote)
			remote.call("setup", pid, String(p.get("name", "RACER")), col, int(p.get("car_index", 0)), slots[s_idx])
			remote_vehicles[pid] = remote
	elif mode == RaceConfig.Mode.VS or mode == RaceConfig.Mode.DRAG or mode == RaceConfig.Mode.CIRCUIT or mode == RaceConfig.Mode.SPRINT:
		# Spawn a lightweight AI rival so races always feel alive & competitive!
		var ai_slot := slots[mini(1, slots.size() - 1)]
		rival_ai = CharacterBody3D.new()
		rival_ai.name = "RivalAI"
		rival_ai.add_to_group("race_opponents")
		rival_ai.set_script(RIVAL_SCRIPT)
		rival_ai.transform = ai_slot
		rival_ai.set("path_points", track.path_points)
		rival_ai.set("is_closed_loop", track.is_closed_loop)
		rival_ai.set("is_drag_mode", track.track_id == "drag")
		rival_ai.set("drag_finish_z", -drag_distance_m)
		rival_ai.set("lane_offset", 2.8 if track.track_id != "drag" else 0.0)
		var speed_scale := 54.0 if mode == RaceConfig.Mode.DRAG else 42.0
		rival_ai.set("max_speed_ms", speed_scale)
		rival_ai.set("acceleration_ms", 14.2 if mode == RaceConfig.Mode.DRAG else 13.0)
		track.add_child(rival_ai)
		rival_ai.call("set_display_info", "RIVAL", Color("#FB7185"))

	_spawn_traffic_cars()


func _spawn_traffic_cars() -> void:
	if is_multiplayer or mode == RaceConfig.Mode.DRAG or mode == RaceConfig.Mode.DRIFT:
		return
	var tid := track.track_id
	if tid != "sprint" and tid != "canyon" and tid != "circuit":
		return
	var pts := track.path_points
	if pts.size() < 16:
		return

	var count := 10 if tid == "sprint" else (6 if tid == "canyon" else 4)
	var lanes := [-4.8, 4.8, -4.0, 4.0]
	var n := pts.size()
	var start_frac := 0.10
	var end_frac := 0.86

	for k in count:
		var frac := lerpf(start_frac, end_frac, float(k) / float(maxi(count - 1, 1)))
		var wp_idx := clampi(int(frac * float(n - 2)), 3, n - 3)
		var lane: float = lanes[k % lanes.size()]
		var p := pts[wp_idx]
		var fwd := (pts[wp_idx + 1] - p).normalized()
		var right := fwd.cross(Vector3.UP).normalized()

		var tc: CharacterBody3D = TRAFFIC_CAR_SCRIPT.new()
		tc.name = "TrafficCar_%d" % k
		tc.configure(k % 3, pts, track.is_closed_loop, lane, wp_idx + 1)
		tc.transform = Transform3D(Basis(Vector3.UP, atan2(-fwd.x, -fwd.z)), p + right * lane + Vector3(0.0, 0.08, 0.0))
		track.add_child(tc)
		traffic_cars.append(tc)


func _build_race_hud() -> void:
	hud_layer = CanvasLayer.new()
	hud_layer.name = "RaceModeHUD"
	hud_layer.layer = 5
	add_child(hud_layer)

	# Floating top-left Minimap
	minimap = MINIMAP_SCENE.instantiate() as MinimapHUD
	hud_layer.add_child(minimap)
	var is_drag := (track.track_id == "drag")
	minimap.configure_track(track.path_points, track.is_closed_loop, is_drag, drag_distance_m, track.finish_position)

	# Top-center sleek objective counter pill
	var top_center := CenterContainer.new()
	top_center.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_center.offset_top = 18.0
	top_center.offset_bottom = 92.0
	top_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_layer.add_child(top_center)

	objective_panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.055, 0.047, 0.118, 0.78)
	sb.border_color = Color(0.219, 0.741, 0.973, 0.48)
	sb.set_border_width_all(1)
	sb.border_width_top = 2
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 22.0
	sb.content_margin_right = 22.0
	sb.content_margin_top = 8.0
	sb.content_margin_bottom = 8.0
	objective_panel.add_theme_stylebox_override("panel", sb)
	top_center.add_child(objective_panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 1)
	objective_panel.add_child(v)

	var main_font := ShowroomStyle.make_font(0.78, -0.12, 2)
	var sub_font := ShowroomStyle.make_font(0.48, -0.08, 1)

	objective_main = Label.new()
	objective_main.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	objective_main.add_theme_font_override("font", main_font)
	objective_main.add_theme_font_size_override("font_size", 20)
	objective_main.add_theme_color_override("font_color", Color.WHITE)
	v.add_child(objective_main)

	objective_sub = Label.new()
	objective_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	objective_sub.add_theme_font_override("font", sub_font)
	objective_sub.add_theme_font_size_override("font_size", 11)
	objective_sub.add_theme_color_override("font_color", ShowroomStyle.SKY_CYAN)
	v.add_child(objective_sub)

	# Big centered countdown readout
	countdown_label = Label.new()
	countdown_label.set_anchors_preset(Control.PRESET_CENTER)
	countdown_label.offset_left = -220.0
	countdown_label.offset_right = 220.0
	countdown_label.offset_top = -120.0
	countdown_label.offset_bottom = 10.0
	countdown_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	countdown_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	countdown_label.add_theme_font_override("font", ShowroomStyle.make_font(0.85, -0.16, 4))
	countdown_label.add_theme_font_size_override("font_size", 74)
	countdown_label.add_theme_color_override("font_color", Color("#38BDF8"))
	ShowroomStyle.style_label_shadow(countdown_label, Vector2i(0, 4), 10)
	hud_layer.add_child(countdown_label)

	# Subtle drift bank / false-start toast label under objective
	banner_label = Label.new()
	banner_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	banner_label.offset_top = 96.0
	banner_label.offset_bottom = 132.0
	banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_label.add_theme_font_override("font", main_font)
	banner_label.add_theme_font_size_override("font_size", 18)
	banner_label.add_theme_color_override("font_color", ShowroomStyle.GOLD)
	banner_label.visible = false
	hud_layer.add_child(banner_label)

	# Post-race results overlay
	results_overlay = RESULTS_SCENE.instantiate() as RaceResultsOverlay
	results_overlay.restart_requested.connect(_on_restart_requested)
	results_overlay.main_menu_requested.connect(_on_main_menu_requested)
	hud_layer.add_child(results_overlay)

	# Risky driving style score & combo multiplier HUD
	style_manager = STYLE_SCORE_SCRIPT.new()
	style_manager.name = "StyleScoreManager"
	add_child(style_manager)
	style_manager.setup(local_vehicle, track, hud_layer)


func _connect_lan_signals() -> void:
	if not is_multiplayer:
		return
	LanManager.peer_state_received.connect(_on_peer_state_received)
	LanManager.peer_finished_received.connect(_on_peer_finished_received)
	LanManager.peer_disconnected_from_race.connect(_on_peer_disconnected)
	LanManager.waiting_for_players_updated.connect(_on_waiting_for_players_updated)
	LanManager.all_peers_ready_for_countdown.connect(_on_all_peers_ready_for_countdown)


func _exit_tree() -> void:
	if is_multiplayer:
		if LanManager.peer_state_received.is_connected(_on_peer_state_received):
			LanManager.peer_state_received.disconnect(_on_peer_state_received)
		if LanManager.peer_finished_received.is_connected(_on_peer_finished_received):
			LanManager.peer_finished_received.disconnect(_on_peer_finished_received)
		if LanManager.peer_disconnected_from_race.is_connected(_on_peer_disconnected):
			LanManager.peer_disconnected_from_race.disconnect(_on_peer_disconnected)
		if LanManager.waiting_for_players_updated.is_connected(_on_waiting_for_players_updated):
			LanManager.waiting_for_players_updated.disconnect(_on_waiting_for_players_updated)
		if LanManager.all_peers_ready_for_countdown.is_connected(_on_all_peers_ready_for_countdown):
			LanManager.all_peers_ready_for_countdown.disconnect(_on_all_peers_ready_for_countdown)


func _set_waiting_hud(ready_count: int, total_count: int) -> void:
	if countdown_label == null:
		return
	countdown_label.modulate.a = 1.0
	countdown_label.add_theme_font_size_override("font_size", 28)
	countdown_label.add_theme_color_override("font_color", Color("#BAE6FD"))
	countdown_label.text = "WAITING FOR PLAYERS (%d/%d)..." % [ready_count, maxi(total_count, 1)]


func _on_waiting_for_players_updated(ready_count: int, total_count: int) -> void:
	if phase == "WAITING":
		_set_waiting_hud(ready_count, total_count)


func _on_all_peers_ready_for_countdown(lead_in_sec: float) -> void:
	if phase != "WAITING":
		return
	phase = "COUNTDOWN"
	countdown_timer = 3.0 + maxf(lead_in_sec, 0.0)
	last_countdown_int = 4
	if countdown_label != null:
		countdown_label.modulate.a = 1.0
		countdown_label.add_theme_font_size_override("font_size", 74)
		countdown_label.text = ""


func _apply_countdown_lock(locked: bool) -> void:
	if local_vehicle != null:
		local_vehicle.set("pin_to_spawn", locked)
		local_vehicle.set("race_locked", locked)
	if rival_ai != null:
		rival_ai.set("is_locked", locked)
	for tc in traffic_cars:
		if is_instance_valid(tc):
			tc.is_locked = locked


func _process(delta: float) -> void:
	if _banner_timer > 0.0:
		_banner_timer -= delta
		if _banner_timer <= 0.0:
			banner_label.visible = false

	if phase == "COUNTDOWN":
		_update_countdown(delta)
	elif phase == "RACING":
		if not get_tree().paused or is_multiplayer:
			race_time += delta
			_update_active_mode(delta)

	_update_minimap()
	_update_objective_ui()

	if is_multiplayer and local_vehicle != null:
		network_send_timer -= delta
		if network_send_timer <= 0.0:
			network_send_timer = SNAPSHOT_INTERVAL
			_send_local_snapshot()


func _update_countdown(delta: float) -> void:
	countdown_timer -= delta
	var is_drag := (track.track_id == "drag")

	if is_drag and Input.get_action_strength("accelerate") > 0.35 and countdown_timer > 0.25 and not drag_false_start:
		drag_false_start = true
		drag_bog_timer = 0.55
		_show_banner("FALSE START! TRACTION BOG", Color("#FB7185"), 1.6)

	var c_int := int(ceil(countdown_timer))
	if c_int != last_countdown_int and c_int >= 1 and c_int <= 3:
		last_countdown_int = c_int
		countdown_label.text = str(c_int)
		countdown_label.add_theme_color_override("font_color", Color("#FACC15") if c_int == 1 else Color("#38BDF8"))
		AudioManager.play_countdown(false)
		if is_drag:
			track.set_drag_tree_stage(4 - c_int)

	if countdown_timer <= 0.0:
		phase = "RACING"
		countdown_label.text = "GO!"
		countdown_label.add_theme_color_override("font_color", Color("#2DD4BF"))
		AudioManager.play_countdown(true)
		if is_drag:
			track.set_drag_tree_stage(4)
			drag_green_time = 0.0
		_apply_countdown_lock(false)
		if local_vehicle != null:
			_prev_local_pos = local_vehicle.global_position
			_has_prev_local_pos = true
		var tw := create_tween()
		tw.tween_property(countdown_label, "modulate:a", 0.0, 0.65).set_delay(0.25)
		lap_start_time = 0.0


func _update_active_mode(delta: float) -> void:
	if local_vehicle == null:
		return
	if not _has_prev_local_pos:
		_prev_local_pos = local_vehicle.global_position
		_has_prev_local_pos = true

	if mode == RaceConfig.Mode.DRIFT:
		_update_drift_mode(delta)
	elif track.track_id == "drag":
		_update_drag_mode(delta)
	elif mode == RaceConfig.Mode.CIRCUIT or (mode == RaceConfig.Mode.VS and track.is_closed_loop):
		_update_circuit_mode()
	else:
		_update_sprint_mode()

	_prev_local_pos = local_vehicle.global_position

	if rival_ai != null and not bool(rival_ai.get("has_finished")):
		_update_rival_progress()


func _segment_reaches_checkpoint(prev_pos: Vector3, curr_pos: Vector3, checkpoint: Vector3, radius: float) -> bool:
	var a := Vector2(prev_pos.x, prev_pos.z)
	var b := Vector2(curr_pos.x, curr_pos.z)
	var p := Vector2(checkpoint.x, checkpoint.z)
	var ab := b - a
	var t := 0.0 if ab.length_squared() < 0.0001 else clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	return p.distance_to(a + ab * t) <= radius


func _update_circuit_mode() -> void:
	if checkpoint_positions.is_empty():
		return
	var curr_pos := local_vehicle.global_position
	if next_cp_slot == 0:
		if crossed_finish_plane(_prev_local_pos, curr_pos):
			var lap_t := race_time - lap_start_time
			lap_start_time = race_time
			best_lap_time = minf(best_lap_time, lap_t)
			if current_lap >= total_laps:
				_finish_local_race()
				return
			current_lap += 1
			next_cp_slot = 1 if checkpoint_positions.size() > 1 else 0
			AudioManager.play_lap()
			_show_banner("LAP %d / %d" % [current_lap, total_laps], Color("#38BDF8"), 1.3)
	else:
		var passed_guard := 0
		while next_cp_slot != 0 and passed_guard < checkpoint_positions.size():
			var target_cp := checkpoint_positions[next_cp_slot % checkpoint_positions.size()]
			if not _segment_reaches_checkpoint(_prev_local_pos, curr_pos, target_cp, 22.0):
				break
			AudioManager.play_checkpoint()
			next_cp_slot = (next_cp_slot + 1) % checkpoint_positions.size()
			passed_guard += 1

	var frac := float(checkpoint_positions.size() if next_cp_slot == 0 else next_cp_slot) / float(maxi(checkpoint_positions.size(), 1))
	player_progress = clampf((float(current_lap - 1) + frac) / float(maxi(total_laps, 1)), 0.0, 1.0)


func _update_sprint_mode() -> void:
	if checkpoint_positions.is_empty():
		return
	var curr_pos := local_vehicle.global_position
	var last_cp_idx := checkpoint_positions.size() - 1
	while next_cp_slot < last_cp_idx:
		var target_cp := checkpoint_positions[next_cp_slot]
		if _segment_reaches_checkpoint(_prev_local_pos, curr_pos, target_cp, 34.0):
			AudioManager.play_checkpoint()
			_show_banner("SPLIT %s" % _fmt_time(race_time), Color("#A855F7"), 1.2)
			next_cp_slot += 1
		else:
			break

	var best_index: int = POSITION_TRACKER_SCRIPT.nearest_path_index(
		curr_pos,
		track.path_points
	)
	var start_idx := maxi(0, int(track.get("_open_path_start_index")))
	var fin_idx := int(track.get("_open_path_finish_index"))
	if fin_idx <= start_idx:
		fin_idx = maxi(start_idx + 1, track.path_points.size() - 1)

	var past_finish_plane := crossed_finish_plane(_prev_local_pos, curr_pos) or (
		best_index >= fin_idx and (curr_pos - _finish_origin).dot(_finish_fwd) >= 0.0
	)
	if past_finish_plane and (next_cp_slot >= last_cp_idx - 1 or best_index >= fin_idx - 4):
		player_progress = 1.0
		_finish_local_race()
		return

	player_progress = clampf(float(best_index - start_idx) / float(maxi(fin_idx - start_idx, 1)), 0.0, 0.99)


func _update_drift_mode(delta: float) -> void:
	drift_time_left = maxf(0.0, drift_time_left - delta)
	var ds: int = int(local_vehicle.get("drift_state"))
	var speed_ms := Vector3(local_vehicle.velocity.x, 0.0, local_vehicle.velocity.z).length()
	var slip_abs := absf(float(local_vehicle.get("current_slip_angle")))

	if ds == 1 and speed_ms > 5.0:  # DriftState.DRIFTING
		drift_grace_timer = DRIFT_GRACE_TIME
		drift_charge_accum += delta
		drift_multiplier = clampi(1 + int(drift_charge_accum / 1.4), 1, 5)
		drift_max_multiplier = maxi(drift_max_multiplier, drift_multiplier)
		drift_pending_score += speed_ms * (0.65 + slip_abs * 1.4) * 18.0 * delta
		if has_node("/root/AchievementManager"):
			AchievementManager.record_single_drift_score(roundi(drift_pending_score * drift_multiplier), drift_multiplier)
	elif drift_pending_score > 0.0:
		drift_grace_timer -= delta
		if drift_grace_timer <= 0.0:
			var banked := roundi(drift_pending_score) * drift_multiplier
			drift_banked_score += banked
			_show_banner("+%d  (x%d)" % [banked, drift_multiplier], Color("#FACC15"), 1.4)
			AudioManager.play_checkpoint()
			drift_pending_score = 0.0
			drift_multiplier = 1
			drift_charge_accum = 0.0

	if drift_time_left <= 0.0:
		if drift_pending_score > 0.0:
			drift_banked_score += roundi(drift_pending_score) * drift_multiplier
			drift_pending_score = 0.0
		_finish_local_race()


func _update_drag_mode(delta: float) -> void:
	if drag_bog_timer > 0.0:
		drag_bog_timer = maxf(0.0, drag_bog_timer - delta)
		var bog_factor := pow(0.88, delta * 60.0)
		local_vehicle.velocity.x *= bog_factor
		local_vehicle.velocity.z *= bog_factor

	if drag_reaction_ms < 0.0 and Input.get_action_strength("accelerate") > 0.25:
		drag_reaction_ms = maxf(0.0, race_time * 1000.0)

	var dist_traveled := maxf(0.0, drag_start_z - local_vehicle.global_position.z)
	player_progress = clampf(dist_traveled / maxf(drag_distance_m, 1.0), 0.0, 1.0)
	var cur_kmh := Vector3(local_vehicle.velocity.x, 0.0, local_vehicle.velocity.z).length() * 3.6
	drag_trap_kmh = maxf(drag_trap_kmh, cur_kmh)

	if rival_ai != null and not bool(rival_ai.get("has_finished")):
		var r_dist := maxf(0.0, drag_start_z - rival_ai.global_position.z)
		rival_progress = clampf(r_dist / maxf(drag_distance_m, 1.0), 0.0, 1.0)
		if rival_ai.global_position.z <= _finish_origin.z:
			rival_ai.set("has_finished", true)
			rival_finished_time = race_time

	if crossed_finish_plane(_prev_local_pos, local_vehicle.global_position):
		player_progress = 1.0
		_finish_local_race()


func _update_rival_progress() -> void:
	if track.track_id == "drag":
		return
	var r_pos := rival_ai.global_position
	if mode == RaceConfig.Mode.CIRCUIT or (mode == RaceConfig.Mode.VS and track.is_closed_loop):
		if not checkpoint_positions.is_empty():
			var target_cp := checkpoint_positions[rival_next_cp % checkpoint_positions.size()]
			if r_pos.distance_to(target_cp) < 26.0:
				if rival_next_cp == 0:
					if rival_lap >= total_laps:
						rival_ai.set("has_finished", true)
						rival_finished_time = race_time
					else:
						rival_lap += 1
				rival_next_cp = (rival_next_cp + 1) % checkpoint_positions.size()
			var r_frac := float(rival_next_cp) / float(maxi(checkpoint_positions.size(), 1))
			rival_progress = (float(rival_lap - 1) + r_frac) / float(maxi(total_laps, 1))
			return
	var best_index: int = POSITION_TRACKER_SCRIPT.nearest_path_index(r_pos, track.path_points)
	rival_progress = POSITION_TRACKER_SCRIPT.clamp_progress(best_index, track.path_points)


func _on_local_wall_hit(impact_speed: float) -> void:
	if impact_speed >= 8.0:
		heavy_collisions += 1
		if mode == RaceConfig.Mode.DRIFT and drift_pending_score > 100.0:
			drift_pending_score = 0.0
			drift_multiplier = 1
			drift_charge_accum = 0.0
			_show_banner("COMBO LOST!", Color("#FB7185"), 1.3)


func _finish_local_race() -> void:
	if finished:
		return
	finished = true
	phase = "FINISHED"
	if local_vehicle != null:
		local_vehicle.set("pin_to_spawn", false)
		local_vehicle.set("race_locked", true)
	AudioManager.play_finish()

	var pos_rank := _compute_position_rank()
	var stats: Array = []
	var standings: Array = []
	var my_detail := _fmt_time(race_time)
	var subtitle := String(RaceConfig.get_mode_info(mode)["title"])

	if mode == RaceConfig.Mode.DRIFT:
		var medal := "NO MEDAL"
		if drift_banked_score >= int(RaceConfig.DRIFT_MEDALS["gold"]):
			medal = "GOLD MEDAL"
		elif drift_banked_score >= int(RaceConfig.DRIFT_MEDALS["silver"]):
			medal = "SILVER MEDAL"
		elif drift_banked_score >= int(RaceConfig.DRIFT_MEDALS["bronze"]):
			medal = "BRONZE MEDAL"
		stats = [
			{"label": "DRIFT SCORE", "value": str(drift_banked_score), "color": Color("#FACC15")},
			{"label": "MAX COMBO", "value": "x%d" % drift_max_multiplier, "color": Color("#38BDF8")},
			{"label": "MEDAL", "value": medal, "color": Color("#2DD4BF")},
		]
		my_detail = "%d PTS" % drift_banked_score
	elif track.track_id == "drag":
		var preset := RaceConfig.get_drag_preset(RaceConfig.selected_drag_length)
		var rt_str := "%d ms" % roundi(maxf(drag_reaction_ms, 0.0)) if not drag_false_start else "FALSE"
		stats = [
			{"label": "ELAPSED (ET)", "value": _fmt_time(race_time), "color": Color("#38BDF8")},
			{"label": "TRAP SPEED", "value": "%d KM/H" % roundi(drag_trap_kmh), "color": Color("#FACC15")},
			{"label": "REACTION", "value": rt_str, "color": Color("#FB7185") if drag_false_start else Color("#2DD4BF")},
		]
		subtitle = "%s (%dM)" % [String(preset["id"]), int(drag_distance_m)]
	else:
		var best_str := _fmt_time(best_lap_time) if best_lap_time < 999.0 else _fmt_time(race_time)
		var is_lap_mode := mode == RaceConfig.Mode.CIRCUIT or (mode == RaceConfig.Mode.VS and track.is_closed_loop)
		stats = [
			{"label": "POSITION", "value": _ordinal(pos_rank), "color": Color("#FACC15") if pos_rank == 1 else Color("#38BDF8")},
			{"label": "TIME", "value": _fmt_time(race_time), "color": Color.WHITE},
			{"label": "BEST LAP" if is_lap_mode else "HITS", "value": best_str if is_lap_mode else str(heavy_collisions), "color": Color("#2DD4BF")},
		]

	var local_res := {
		"name": RaceConfig.local_player_name,
		"is_local": true,
		"detail": my_detail,
		"time": race_time,
		"score": drift_banked_score,
		"position": pos_rank,
	}
	if has_node("/root/ProfileManager"):
		ProfileManager.record_race(RaceConfig.get_mode_id(mode), track.track_id, race_time, drift_banked_score, pos_rank)
	if is_multiplayer:
		LanManager.send_finish_result(local_res)

	if has_node("/root/AchievementManager"):
		AchievementManager.record_race_finished({
			"mode": RaceConfig.get_mode_id(mode),
			"position": pos_rank,
			"heavy_collisions": heavy_collisions,
			"time": race_time,
			"score": drift_banked_score,
			"max_multiplier": drift_max_multiplier,
			"trap_speed_kmh": drag_trap_kmh,
			"drag_length": String(RaceConfig.get_drag_preset(RaceConfig.selected_drag_length)["id"]),
			"laps": total_laps,
		})

	_last_results_payload = {
		"headline": "FINISH" if pos_rank == 1 else "%s PLACE" % _ordinal(pos_rank),
		"subtitle": subtitle,
		"stats": stats,
		"local_res": local_res,
	}
	_refresh_results_overlay()


func _build_sorted_standings(local_res: Dictionary) -> Array:
	var standings: Array = [local_res]
	if rival_ai != null:
		standings.append({
			"name": "RIVAL",
			"is_local": false,
			"detail": _fmt_time(rival_finished_time) if rival_finished_time > 0.0 else "RUNNING",
			"time": rival_finished_time if rival_finished_time > 0.0 else 99999.0,
			"score": -1,
		})
	for fr in finished_records:
		standings.append(fr)
	if mode == RaceConfig.Mode.DRIFT:
		standings.sort_custom(func(a, b): return int(a.get("score", 0)) > int(b.get("score", 0)))
	else:
		standings.sort_custom(func(a, b): return float(a.get("time", 99999.0)) < float(b.get("time", 99999.0)))
	return standings


func _refresh_results_overlay() -> void:
	if _last_results_payload.is_empty() or results_overlay == null:
		return
	var local_res: Dictionary = _last_results_payload["local_res"]
	var standings := _build_sorted_standings(local_res)
	var final_rank := 1
	for i in standings.size():
		if bool(standings[i].get("is_local", false)):
			final_rank = i + 1
			break
	results_overlay.show_results({
		"headline": "FINISH" if final_rank == 1 else "%s PLACE" % _ordinal(final_rank),
		"subtitle": String(_last_results_payload["subtitle"]),
		"stats": _last_results_payload["stats"],
		"standings": standings,
	})


func _compute_position_rank() -> int:
	var rank := 1
	if rival_ai != null:
		if track.track_id == "drag" and rival_finished_time > 0.0 and rival_finished_time < race_time:
			rank += 1
		elif rival_progress > player_progress + 0.01:
			rank += 1
	for pid in remote_vehicles.keys():
		var rv: Node3D = remote_vehicles[pid]
		var rprog := float(rv.get("race_progress"))
		if rprog > player_progress + 0.01:
			rank += 1
	for fr in finished_records:
		if float(fr.get("time", 9999.0)) < race_time and not finished:
			rank += 1
	return rank


func _update_minimap() -> void:
	if minimap == null or local_vehicle == null:
		return
	var rivals: Array[Dictionary] = []
	if rival_ai != null:
		rivals.append({
			"pos": Vector2(rival_ai.global_position.x, rival_ai.global_position.z),
			"color": Color("#FB7185"),
			"progress": rival_progress,
		})
	for pid in remote_vehicles.keys():
		var rv: Node3D = remote_vehicles[pid]
		var col: Color = rv.get("accent_color")
		var rprog := clampf((drag_start_z - rv.global_position.z) / maxf(drag_distance_m, 1.0), 0.0, 1.0) if track.track_id == "drag" else float(rv.get("race_progress"))
		rivals.append({
			"pos": Vector2(rv.global_position.x, rv.global_position.z),
			"color": col,
			"progress": rprog,
		})

	var has_cp := (not checkpoint_positions.is_empty()) and mode != RaceConfig.Mode.DRIFT
	var next_cp := checkpoint_positions[next_cp_slot % checkpoint_positions.size()] if has_cp else Vector3.ZERO
	minimap.update_state(local_vehicle.global_position, local_vehicle.global_rotation.y, next_cp, has_cp, rivals, player_progress)


func _update_objective_ui() -> void:
	if mode == RaceConfig.Mode.DRIFT:
		var live_pts := drift_banked_score + roundi(drift_pending_score) * drift_multiplier
		objective_main.text = "%d PTS  •  x%d" % [live_pts, drift_multiplier]
		objective_sub.text = "TIME  %s   •   GOLD %d" % [_fmt_time(drift_time_left), int(RaceConfig.DRIFT_MEDALS["gold"])]
	elif track.track_id == "drag":
		var dist_left := maxi(0, roundi(drag_distance_m - maxf(0.0, drag_start_z - local_vehicle.global_position.z))) if local_vehicle != null else int(drag_distance_m)
		objective_main.text = "ET  %s" % _fmt_time(race_time)
		objective_sub.text = "%dM LEFT   •   TRAP %d KM/H" % [dist_left, roundi(drag_trap_kmh)]
	elif mode == RaceConfig.Mode.CIRCUIT or (mode == RaceConfig.Mode.VS and track.is_closed_loop):
		var total_cars := 1 + remote_vehicles.size() + (1 if rival_ai != null else 0)
		objective_main.text = "LAP %d / %d   •   %s / %d" % [current_lap, total_laps, _ordinal(_compute_position_rank()), total_cars]
		objective_sub.text = "TIME  %s" % _fmt_time(race_time)
	else:
		var total_cars := 1 + remote_vehicles.size() + (1 if rival_ai != null else 0)
		objective_main.text = "%d%%   •   %s / %d" % [roundi(player_progress * 100.0), _ordinal(_compute_position_rank()), total_cars]
		objective_sub.text = "SPRINT  •  %s" % _fmt_time(race_time)


func _show_banner(txt: String, col: Color, dur: float) -> void:
	banner_label.text = txt
	banner_label.add_theme_color_override("font_color", col)
	banner_label.visible = true
	_banner_timer = dur


func _send_local_snapshot() -> void:
	LanManager.send_vehicle_snapshot({
		"pos": local_vehicle.global_position,
		"yaw": local_vehicle.global_rotation.y,
		"steer": float(local_vehicle.get("current_steer_angle")),
		"speed": float(local_vehicle.get("speed_ms")),
		"progress": player_progress,
		"drift": int(local_vehicle.get("drift_state")) == 1,
		"boost": float(local_vehicle.get("boost_timer")) > 0.0,
	})


func _on_peer_state_received(peer_id: int, snapshot: Dictionary) -> void:
	if remote_vehicles.has(peer_id):
		remote_vehicles[peer_id].call("apply_snapshot", snapshot)


func _on_peer_finished_received(peer_id: int, result_dict: Dictionary) -> void:
	if peer_id == LanManager.get_local_peer_id():
		return
	if mode != RaceConfig.Mode.DRIFT and remote_vehicles.has(peer_id):
		var rv: Node3D = remote_vehicles[peer_id]
		var rprog := float(rv.get("race_progress"))
		if rprog < 0.85 and track.track_id != "drag":
			return
	var row := result_dict.duplicate()
	row["is_local"] = false
	finished_records.append(row)
	if finished:
		_refresh_results_overlay()


func _on_peer_disconnected(peer_id: int) -> void:
	if remote_vehicles.has(peer_id):
		var node: Node = remote_vehicles[peer_id]
		remote_vehicles.erase(peer_id)
		if is_instance_valid(node):
			node.queue_free()
		_show_banner("PLAYER LEFT RACE", Color("#FB923C"), 1.6)


func _on_restart_requested() -> void:
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if is_multiplayer:
		LanManager.leave_session()
		GameManager.set_state(GameManager.GameState.MAIN_MENU)
		SceneManager.change_scene("res://scenes/menus/MainMenu.tscn")
	else:
		RaceConfig.start_race(false)


func _on_main_menu_requested() -> void:
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if is_multiplayer:
		LanManager.leave_session()
	GameManager.set_state(GameManager.GameState.MAIN_MENU)
	SceneManager.change_scene("res://scenes/menus/MainMenu.tscn")


func _fmt_time(sec: float) -> String:
	var s := maxf(sec, 0.0)
	var mins := int(s / 60.0)
	var rem := fmod(s, 60.0)
	return "%02d:%05.2f" % [mins, rem]


func _ordinal(n: int) -> String:
	match n:
		1:
			return "1ST"
		2:
			return "2ND"
		3:
			return "3RD"
		_:
			return "%dTH" % n
