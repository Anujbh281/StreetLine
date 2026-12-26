extends Node
class_name StyleScoreManager

## Lightweight Risky Driving Score & Combo Multiplier (x1 - x5) with a minimal
## floating pill HUD that auto-hides when idle.

signal score_updated(banked: int, unbanked: int, multiplier: int, event_label: String)
signal combo_banked(added_points: int)
signal combo_dropped(lost_points: int)

const CALM_BANK_WINDOW := 2.4
const MAX_MULTIPLIER := 5

var banked_score: int = 0
var unbanked_score: float = 0.0
var multiplier: int = 1
var combo_progress: float = 0.0
var calm_timer: float = 0.0
var last_event_label: String = ""

var _vehicle: CharacterBody3D
var _track: BaseTrack
var _pill: PanelContainer
var _score_label: Label
var _event_label: Label
var _banked_label: Label
var _flash_timer: float = 0.0
var _flash_color: Color = Color("#38BDF8")
var _continuous_cd: float = 0.0
var _hud_alpha: float = 0.0


func setup(p_vehicle: CharacterBody3D, p_track: BaseTrack, hud_parent: Node = null) -> void:
	_vehicle = p_vehicle
	_track = p_track
	if _vehicle != null:
		if _vehicle.has_signal("slingshot_overtake") and not _vehicle.is_connected("slingshot_overtake", _on_slingshot):
			_vehicle.connect("slingshot_overtake", _on_slingshot)
		if _vehicle.has_signal("clean_air_landed") and not _vehicle.is_connected("clean_air_landed", _on_clean_air):
			_vehicle.connect("clean_air_landed", _on_clean_air)
		if _vehicle.has_signal("near_miss_triggered") and not _vehicle.is_connected("near_miss_triggered", _on_near_miss):
			_vehicle.connect("near_miss_triggered", _on_near_miss)
		if _vehicle.has_signal("wall_hit") and not _vehicle.is_connected("wall_hit", on_crash):
			_vehicle.connect("wall_hit", on_crash)

	if hud_parent != null:
		_build_hud(hud_parent)


func _build_hud(parent: Node) -> void:
	_pill = PanelContainer.new()
	_pill.name = "StyleScorePill"
	_pill.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_pill.offset_left = -330.0
	_pill.offset_top = 86.0
	_pill.offset_right = -24.0
	_pill.offset_bottom = 148.0
	_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pill.modulate.a = 0.0

	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.055, 0.047, 0.118, 0.86)
	style.border_color = Color("#38BDF8")
	style.set_border_width_all(1)
	style.border_width_left = 3
	style.set_corner_radius_all(10)
	style.content_margin_left = 14.0
	style.content_margin_right = 14.0
	style.content_margin_top = 8.0
	style.content_margin_bottom = 8.0
	_pill.add_theme_stylebox_override("panel", style)
	parent.add_child(_pill)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 2)
	_pill.add_child(vb)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 10)
	vb.add_child(top_row)

	_score_label = Label.new()
	_score_label.text = "+0  x1"
	_score_label.add_theme_font_size_override("font_size", 18)
	_score_label.add_theme_color_override("font_color", Color("#FACC15"))
	top_row.add_child(_score_label)

	_event_label = Label.new()
	_event_label.text = ""
	_event_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_event_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_event_label.add_theme_font_size_override("font_size", 12)
	_event_label.add_theme_color_override("font_color", Color("#38BDF8"))
	top_row.add_child(_event_label)

	_banked_label = Label.new()
	_banked_label.text = "STYLE 0"
	_banked_label.add_theme_font_size_override("font_size", 11)
	_banked_label.add_theme_color_override("font_color", Color("#CBD5E1"))
	vb.add_child(_banked_label)


func _process(delta: float) -> void:
	if _vehicle != null and is_instance_valid(_vehicle) and not bool(_vehicle.get("race_locked")):
		_poll_continuous_style(delta)

	if unbanked_score > 0.5:
		calm_timer -= delta
		if calm_timer <= 0.0:
			_bank_combo()

	if _flash_timer > 0.0:
		_flash_timer = maxf(0.0, _flash_timer - delta)

	if _pill != null:
		var active := unbanked_score > 0.5 or _flash_timer > 0.0
		var target_a := 1.0 if active else 0.0
		_hud_alpha = lerpf(_hud_alpha, target_a, clampf(8.0 * delta, 0.0, 1.0))
		_pill.modulate.a = _hud_alpha
		_pill.visible = _hud_alpha > 0.02
		var sb := _pill.get_theme_stylebox("panel") as StyleBoxFlat
		if sb != null:
			sb.border_color = _flash_color if _flash_timer > 0.0 else Color("#38BDF8")


func _poll_continuous_style(delta: float) -> void:
	var vel: Vector3 = _vehicle.velocity
	var horiz_kph := Vector2(vel.x, vel.z).length() * 3.6
	var drift_state := int(_vehicle.get("drift_state"))
	var yaw_rate := absf(float(_vehicle.get("current_yaw_rate")))

	if _continuous_cd > 0.0:
		_continuous_cd = maxf(0.0, _continuous_cd - delta)

	# Near-wall drift check
	if drift_state == 1 and horiz_kph > 72.0 and _track != null and _track.path_points.size() > 2:
		var lateral := _nearest_track_lateral_dist(_vehicle.global_position)
		if lateral >= _track.road_half_width - 2.6 and lateral <= _track.road_half_width + 2.4:
			award_points(85.0 * delta, "NEAR WALL DRIFT", false)
			return

	# High-speed cornering
	if horiz_kph > 135.0 and yaw_rate > 0.35:
		award_points(55.0 * delta, "HIGH-SPEED CORNER", false)


func _nearest_track_lateral_dist(pos: Vector3) -> float:
	var best_d2 := INF
	var pts := _track.path_points
	for i in range(0, pts.size(), 2):
		var d2 := Vector2(pos.x - pts[i].x, pos.z - pts[i].z).length_squared()
		if d2 < best_d2:
			best_d2 = d2
	return sqrt(best_d2)


func award_points(points: float, label: String, bump_multiplier: bool = true) -> void:
	if points <= 0.0:
		return
	unbanked_score += points
	calm_timer = CALM_BANK_WINDOW
	last_event_label = label

	if bump_multiplier:
		combo_progress += 1.0
	else:
		combo_progress += points / 160.0

	while combo_progress >= 1.0 and multiplier < MAX_MULTIPLIER:
		combo_progress -= 1.0
		multiplier += 1

	_flash_color = Color("#38BDF8")
	_refresh_hud()
	score_updated.emit(banked_score, int(round(unbanked_score)), multiplier, last_event_label)


func _bank_combo() -> void:
	var added := int(round(unbanked_score)) * multiplier
	banked_score += added
	unbanked_score = 0.0
	multiplier = 1
	combo_progress = 0.0
	last_event_label = "BANKED +%d" % added
	_flash_color = Color("#2DD4BF")
	_flash_timer = 0.85
	_refresh_hud()
	combo_banked.emit(added)
	score_updated.emit(banked_score, 0, multiplier, last_event_label)


func on_crash(impact_speed: float) -> void:
	if impact_speed < 11.5:
		return
	if unbanked_score <= 1.0 and multiplier == 1:
		return
	var lost := int(round(unbanked_score)) * multiplier
	unbanked_score = 0.0
	multiplier = 1
	combo_progress = 0.0
	calm_timer = 0.0
	last_event_label = "COMBO LOST!"
	_flash_color = Color("#FB7185")
	_flash_timer = 0.95
	_refresh_hud()
	combo_dropped.emit(lost)
	score_updated.emit(banked_score, 0, multiplier, last_event_label)


func _on_slingshot(_target_name: String) -> void:
	award_points(420.0, "SLINGSHOT OVERTAKE!", true)


func _on_clean_air(airtime_sec: float) -> void:
	var pts := 220.0 + clampf(airtime_sec, 0.3, 2.0) * 180.0
	award_points(pts, "CLEAN AIR!", true)


func _on_near_miss(_target_name: String) -> void:
	award_points(180.0, "NEAR MISS!", true)


func _refresh_hud() -> void:
	if _score_label != null:
		_score_label.text = "+%d  x%d" % [int(round(unbanked_score)), multiplier]
	if _event_label != null:
		_event_label.text = last_event_label
	if _banked_label != null:
		_banked_label.text = "STYLE %d" % banked_score
