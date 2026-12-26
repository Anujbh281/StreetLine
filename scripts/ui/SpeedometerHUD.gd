@tool
extends Control
class_name SpeedometerHUD

## Floating circular-arc radial tachometer & speedometer rendered with
## anti-aliased custom _draw() vector graphics and zero boxy panel chrome.

@export_group("Layout & Geometry")
@export_range(56.0, 160.0, 1.0) var dial_radius: float = 92.0:
	set(value):
		dial_radius = value
		_update_layout_bounds()
		queue_redraw()
@export_range(4.0, 18.0, 0.5) var arc_thickness: float = 9.0:
	set(value):
		arc_thickness = value
		queue_redraw()
@export_range(90.0, 220.0, 1.0) var start_angle_deg: float = 138.0:
	set(value):
		start_angle_deg = value
		queue_redraw()
@export_range(180.0, 300.0, 1.0) var sweep_angle_deg: float = 252.0:
	set(value):
		sweep_angle_deg = value
		queue_redraw()
@export_range(32, 128, 4) var arc_segments: int = 96:
	set(value):
		arc_segments = value
		queue_redraw()
@export_range(4, 12, 1) var major_tick_count: int = 8:
	set(value):
		major_tick_count = value
		queue_redraw()
@export_range(1, 6, 1) var minor_ticks_per_major: int = 4:
	set(value):
		minor_ticks_per_major = value
		queue_redraw()

@export_group("Display & Units")
@export var use_mph: bool = false:
	set(value):
		use_mph = value
		queue_redraw()
@export var dim_leading_zeros: bool = true:
	set(value):
		dim_leading_zeros = value
		queue_redraw()
@export var show_tip_needle: bool = true:
	set(value):
		show_tip_needle = value
		queue_redraw()
@export var show_vignette: bool = true:
	set(value):
		show_vignette = value
		queue_redraw()
@export var show_status_pill: bool = true:
	set(value):
		show_status_pill = value
		queue_redraw()
@export var show_surface_tag: bool = true:
	set(value):
		show_surface_tag = value
		queue_redraw()

@export_group("Thresholds")
@export_range(0.30, 0.75, 0.01) var mid_rpm_threshold: float = 0.55:
	set(value):
		mid_rpm_threshold = value
		queue_redraw()
@export_range(0.65, 0.96, 0.01) var redline_threshold: float = 0.82:
	set(value):
		redline_threshold = value
		queue_redraw()

@export_group("Colors")
@export var color_backdrop: Color = Color(0.039, 0.031, 0.094, 0.42):
	set(value):
		color_backdrop = value
		_rebuild_vignette_texture()
		queue_redraw()
@export var color_track_bg: Color = Color(0.055, 0.070, 0.140, 0.62)
@export var color_rpm_low_start: Color = Color("#38BDF8")
@export var color_rpm_low_end: Color = Color("#2DD4BF")
@export var color_rpm_mid: Color = Color("#A855F7")
@export var color_rpm_high_start: Color = Color("#FB7185")
@export var color_rpm_high_end: Color = Color("#EF4444")
@export var color_drift: Color = Color("#FACC15")
@export var color_recovering: Color = Color("#38BDF8")
@export var color_boost: Color = Color("#E0F2FE")
@export var color_boost_accent: Color = Color("#38BDF8")
@export var color_upshift_flash: Color = Color("#FACC15")
@export var color_downshift_flash: Color = Color("#38BDF8")
@export var color_surface_asphalt: Color = Color(0.76, 0.86, 0.96, 0.88)
@export var color_surface_shoulder: Color = Color("#F59E0B")
@export var color_surface_offroad: Color = Color("#FB923C")

@export_group("Motion & Feel")
@export_range(4.0, 35.0, 0.5) var rpm_attack_speed: float = 18.0
@export_range(2.0, 25.0, 0.5) var rpm_release_speed: float = 9.5
@export_range(4.0, 30.0, 0.5) var speed_smooth_speed: float = 14.0
@export var enable_pulse_effects: bool = true
@export_range(1.0, 1.12, 0.01) var punch_scale: float = 1.05
@export_range(0.06, 0.25, 0.01) var punch_duration: float = 0.12

const KMH_TO_MPH := 0.621371
const GEAR_FLASH_DURATION := 0.36
const ITALIC_SKEW := -0.14
const PILL_SLANT := 0.20

# Live target telemetry pushed from vehicle
var _target_speed_kmh: float = 0.0
var _target_rpm: float = 0.0
var _current_gear_text: String = "1"
var _last_gear_int: int = 1
var _drift_state_name: String = "GRIP"
var _is_boosting: bool = false
var _boost_ratio: float = 0.0
var _surface_name: String = "ASPHALT"
var _nitro_ratio: float = 1.0
var _draft_ratio: float = 0.0
var _nitro_active: bool = false

# Smoothed visual state
var _display_speed_kmh: float = 0.0
var _display_rpm: float = 0.0
var _anim_time: float = 0.0
var _gear_flash_timer: float = 0.0
var _gear_flash_color: Color = Color("#FACC15")
var _punch_timer: float = 0.0
var _was_boosting: bool = false
var _status_alpha: float = 0.0
var _status_label: String = ""
var _status_color: Color = Color("#FACC15")
var _status_is_boost: bool = false
var _status_boost_ratio: float = 0.0

# Cached drawing resources
var _vignette_tex: GradientTexture2D
var _font_speed: FontVariation
var _font_unit: FontVariation
var _font_gear: FontVariation
var _font_pill: FontVariation
var _font_surface: FontVariation
var _font_ready: bool = false
var _dial_center: Vector2 = Vector2(150.0, 134.0)
var _digit_slot_width: float = 34.0
var _cached_scale_factor: float = -1.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_fonts()
	_rebuild_vignette_texture()
	_update_layout_bounds()
	if Engine.is_editor_hint():
		_target_speed_kmh = 148.0
		_display_speed_kmh = 148.0
		_target_rpm = 0.78
		_display_rpm = 0.78
		_current_gear_text = "4"
		_surface_name = "ASPHALT"
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_update_dial_center()
		queue_redraw()


func _build_fonts() -> void:
	if _font_ready:
		return
	_font_speed = ShowroomStyle.make_font(0.78, ITALIC_SKEW, 0)
	_font_unit = ShowroomStyle.make_font(0.40, -0.10, 3)
	_font_gear = ShowroomStyle.make_font(0.75, -0.15, 0)
	_font_pill = ShowroomStyle.make_font(0.65, -0.13, 2)
	_font_surface = ShowroomStyle.make_font(0.35, -0.08, 2)
	_font_ready = true
	_recompute_digit_slot()


func _recompute_digit_slot() -> void:
	if not _font_ready:
		return
	var scale_f := _get_ui_scale()
	if is_equal_approx(scale_f, _cached_scale_factor):
		return
	_cached_scale_factor = scale_f
	var speed_px := int(round(56.0 * scale_f))
	var widest := 0.0
	for d in 10:
		var w := _font_speed.get_string_size(str(d), HORIZONTAL_ALIGNMENT_LEFT, -1, speed_px).x
		widest = maxf(widest, w)
	_digit_slot_width = ceilf(widest) + 1.0


func _rebuild_vignette_texture() -> void:
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.44, 0.74, 1.0])
	var c_mid := Color(color_backdrop.r, color_backdrop.g, color_backdrop.b, color_backdrop.a * 0.72)
	var c_outer := Color(color_backdrop.r, color_backdrop.g, color_backdrop.b, color_backdrop.a * 0.22)
	var c_clear := Color(color_backdrop.r, color_backdrop.g, color_backdrop.b, 0.0)
	grad.colors = PackedColorArray([color_backdrop, c_mid, c_outer, c_clear])

	_vignette_tex = GradientTexture2D.new()
	_vignette_tex.gradient = grad
	_vignette_tex.width = 256
	_vignette_tex.height = 256
	_vignette_tex.fill = GradientTexture2D.FILL_RADIAL
	_vignette_tex.fill_from = Vector2(0.5, 0.5)
	_vignette_tex.fill_to = Vector2(1.0, 0.5)


func _get_ui_scale() -> float:
	return clampf(dial_radius / 92.0, 0.60, 1.75)


func _update_layout_bounds() -> void:
	var scale_f := _get_ui_scale()
	var target_w := ceilf(dial_radius * 2.95)
	var target_h := ceilf(dial_radius * 2.86 + 10.0 * scale_f)
	custom_minimum_size = Vector2(target_w, target_h)
	_update_dial_center()
	_recompute_digit_slot()


func _update_dial_center() -> void:
	var scale_f := _get_ui_scale()
	var w := maxf(size.x, custom_minimum_size.x)
	var h := maxf(size.y, custom_minimum_size.y)
	_dial_center = Vector2(w * 0.50, h * 0.50 + 4.0 * scale_f)


## Public telemetry hook called by PlayerVehicle.gd (or any vehicle controller).
func update_telemetry(
	speed_kmh_val: float,
	gear_text: String,
	rpm_normalized: float,
	drift_state_name: String = "GRIP",
	is_boosting: bool = false,
	boost_ratio: float = 0.0,
	surface_name: String = "ASPHALT"
) -> void:
	_target_speed_kmh = maxf(speed_kmh_val, 0.0)
	_target_rpm = clampf(rpm_normalized, 0.0, 1.0)
	_drift_state_name = drift_state_name.to_upper()
	_is_boosting = is_boosting
	_boost_ratio = clampf(boost_ratio, 0.0, 1.0)
	_surface_name = surface_name.to_upper()

	# Detect gear changes for brief flash + subtle scale punch on upshift.
	var normalized_gear := gear_text.to_upper()
	if normalized_gear != _current_gear_text:
		var new_int := _parse_gear_index(normalized_gear)
		if new_int > _last_gear_int and _last_gear_int >= 1:
			_gear_flash_color = color_upshift_flash
			_gear_flash_timer = GEAR_FLASH_DURATION
			_trigger_punch()
		elif new_int < _last_gear_int:
			_gear_flash_color = color_downshift_flash
			_gear_flash_timer = GEAR_FLASH_DURATION
		else:
			_gear_flash_color = color_downshift_flash
			_gear_flash_timer = GEAR_FLASH_DURATION * 0.75
		_current_gear_text = normalized_gear
		_last_gear_int = new_int

	# Trigger subtle punch when boost activates.
	if _is_boosting and not _was_boosting:
		_trigger_punch()
	_was_boosting = _is_boosting


func update_nitro_draft(nitro_ratio: float, draft_ratio: float, nitro_active: bool) -> void:
	_nitro_ratio = clampf(nitro_ratio, 0.0, 1.0)
	_draft_ratio = clampf(draft_ratio, 0.0, 1.0)
	_nitro_active = nitro_active


## Instant reset helper (used when resetting the vehicle so gauges snap cleanly).
func reset_display() -> void:
	_target_speed_kmh = 0.0
	_display_speed_kmh = 0.0
	_target_rpm = 0.0
	_display_rpm = 0.0
	_current_gear_text = "1"
	_last_gear_int = 1
	_drift_state_name = "GRIP"
	_is_boosting = false
	_was_boosting = false
	_boost_ratio = 0.0
	_surface_name = "ASPHALT"
	_gear_flash_timer = 0.0
	_punch_timer = 0.0
	_status_alpha = 0.0
	_nitro_ratio = 1.0
	_draft_ratio = 0.0
	_nitro_active = false
	queue_redraw()


func _parse_gear_index(gear_text: String) -> int:
	if gear_text == "R":
		return -1
	if gear_text == "N":
		return 0
	if gear_text.is_valid_int():
		return gear_text.to_int()
	return 1


func _trigger_punch() -> void:
	if enable_pulse_effects:
		_punch_timer = punch_duration


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return

	_anim_time += delta

	# Asymmetric RPM smoothing: fast responsive attack, silky smooth release.
	var rpm_rate := rpm_attack_speed if _target_rpm > _display_rpm else rpm_release_speed
	_display_rpm = lerpf(_display_rpm, _target_rpm, 1.0 - exp(-rpm_rate * delta))
	if absf(_target_rpm - _display_rpm) < 0.001:
		_display_rpm = _target_rpm

	_display_speed_kmh = lerpf(_display_speed_kmh, _target_speed_kmh, 1.0 - exp(-speed_smooth_speed * delta))
	if absf(_target_speed_kmh - _display_speed_kmh) < 0.05:
		_display_speed_kmh = _target_speed_kmh

	if _gear_flash_timer > 0.0:
		_gear_flash_timer = maxf(0.0, _gear_flash_timer - delta)

	if _punch_timer > 0.0:
		_punch_timer = maxf(0.0, _punch_timer - delta)

	# Smooth status pill fade-in / fade-out (completely hidden in plain GRIP).
	var target_alpha := 0.0
	if _is_boosting:
		target_alpha = 1.0
		_status_label = "BOOST"
		_status_color = color_boost_accent
		_status_is_boost = true
		_status_boost_ratio = _boost_ratio
	elif _drift_state_name == "DRIFTING":
		target_alpha = 1.0
		_status_label = "DRIFTING"
		_status_color = color_drift
		_status_is_boost = false
		_status_boost_ratio = 0.0
	elif _drift_state_name == "RECOVERING":
		target_alpha = 0.92
		_status_label = "RECOVERING"
		_status_color = color_recovering
		_status_is_boost = false
		_status_boost_ratio = 0.0

	var fade_rate := 16.0 if target_alpha > _status_alpha else 5.8
	_status_alpha = lerpf(_status_alpha, target_alpha, 1.0 - exp(-fade_rate * delta))
	if _status_alpha < 0.01 and target_alpha == 0.0:
		_status_alpha = 0.0

	queue_redraw()


func _get_rpm_color(t: float) -> Color:
	var n := clampf(t, 0.0, 1.0)
	if n <= mid_rpm_threshold:
		var u := n / maxf(mid_rpm_threshold, 0.01)
		return color_rpm_low_start.lerp(color_rpm_low_end, u)
	elif n <= redline_threshold:
		var u := (n - mid_rpm_threshold) / maxf(redline_threshold - mid_rpm_threshold, 0.01)
		return color_rpm_low_end.lerp(color_rpm_mid, smoothstep(0.0, 1.0, u))
	else:
		var u := (n - redline_threshold) / maxf(1.0 - redline_threshold, 0.01)
		return color_rpm_high_start.lerp(color_rpm_high_end, clampf(u, 0.0, 1.0))


func _get_punch_scale() -> float:
	if not enable_pulse_effects or _punch_timer <= 0.0 or punch_duration <= 0.001:
		return 1.0
	var p := 1.0 - (_punch_timer / punch_duration)
	# Crisp 1.0 -> punch_scale -> 1.0 pulse curve.
	return 1.0 + (punch_scale - 1.0) * sin(p * PI)


func _draw() -> void:
	if not _font_ready:
		_build_fonts()
	if _vignette_tex == null:
		_rebuild_vignette_texture()

	var scale_f := _get_ui_scale()
	var center := _dial_center
	var punch := _get_punch_scale()

	# Pivot the subtle shift/boost punch right around the dial center.
	draw_set_transform(center, 0.0, Vector2(punch, punch))
	var local_center := Vector2.ZERO

	var start_rad := deg_to_rad(start_angle_deg)
	var sweep_rad := deg_to_rad(sweep_angle_deg)
	var end_rad := start_rad + sweep_rad
	var redline_pulse := 0.0
	if enable_pulse_effects and _display_rpm >= redline_threshold:
		var rl_t := clampf((_display_rpm - redline_threshold) / maxf(1.0 - redline_threshold, 0.01), 0.0, 1.0)
		redline_pulse = (0.5 + 0.5 * sin(_anim_time * 24.0)) * (0.45 + 0.55 * rl_t)
	var boost_pulse := (0.5 + 0.5 * sin(_anim_time * 18.0)) if (_is_boosting and enable_pulse_effects) else 0.0

	# 1. Soft, barely visible radial dark vignette backdrop (no box/card edges).
	if show_vignette and _vignette_tex != null:
		var vig_r := dial_radius * 1.48
		draw_texture_rect(_vignette_tex, Rect2(local_center - Vector2(vig_r, vig_r), Vector2(vig_r * 2.0, vig_r * 2.0)), false)

	# 2. Subtle outer hairline ring & delicate inner framing ring.
	draw_arc(local_center, dial_radius + 10.0 * scale_f, start_rad, end_rad, arc_segments, Color(0.886, 0.910, 0.941, 0.11), maxf(1.0, 1.2 * scale_f), true)
	draw_arc(local_center, dial_radius - 20.0 * scale_f, start_rad + 0.08, end_rad - 0.08, arc_segments, Color(0.796, 0.835, 0.882, 0.09), maxf(1.0, 1.1 * scale_f), true)

	# 3. Thin dark-glass RPM background track + subtle inner bevel highlight.
	var track_w := arc_thickness * scale_f
	draw_arc(local_center, dial_radius, start_rad, end_rad, arc_segments, color_track_bg, track_w, true)
	draw_arc(local_center, dial_radius - track_w * 0.52, start_rad, end_rad, arc_segments, Color(1.0, 1.0, 1.0, 0.09), 1.0, true)

	# Subtle pre-tinted redline zone indicator on outer rim of track.
	var rl_start_rad := start_rad + sweep_rad * redline_threshold
	var rl_hint_alpha := 0.34 + redline_pulse * 0.42
	draw_arc(local_center, dial_radius + track_w * 0.56, rl_start_rad, end_rad, 32, Color(color_rpm_high_end.r, color_rpm_high_end.g, color_rpm_high_end.b, rl_hint_alpha), 2.4 * scale_f, true)

	# 4. Crisp evenly spaced radial tick marks (major + minor).
	_draw_ticks(local_center, start_rad, sweep_rad, scale_f, redline_pulse)

	# 5. Dynamic color-shifting RPM fill arc with outer soft glow + core highlight.
	if _display_rpm > 0.004:
		_draw_rpm_fill_arc(local_center, start_rad, sweep_rad, track_w, scale_f, redline_pulse, boost_pulse)

	# 6. Razor-sharp sweeping tip / needle marker at the active RPM edge.
	if show_tip_needle:
		_draw_tip_needle(local_center, start_rad + sweep_rad * _display_rpm, track_w, scale_f, redline_pulse, boost_pulse)

	# 7. Hero tabular numeric speed readout + micro KM/H (or MPH) label.
	_draw_speed_readout(local_center, scale_f, boost_pulse)

	# 8. Integrated angled gear badge tucked into the open lower gap.
	_draw_gear_badge(local_center, scale_f, redline_pulse)

	# 9. Surface tag tucked cleanly beneath the gear badge.
	if show_surface_tag:
		_draw_surface_tag(local_center, scale_f)

	# 9b. Compact Nitro & Draft bars beneath surface tag.
	_draw_nitro_draft_bars(local_center, scale_f)

	# 10. Minimal dynamic status micro-pill (hidden in plain GRIP).
	if show_status_pill and _status_alpha > 0.01:
		_draw_status_pill(local_center, scale_f, boost_pulse)

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_ticks(center: Vector2, start_rad: float, sweep_rad: float, scale_f: float, redline_pulse: float) -> void:
	var total_steps := major_tick_count * minor_ticks_per_major
	var outer_r := dial_radius - arc_thickness * scale_f * 0.64
	for i in total_steps + 1:
		var t := float(i) / float(total_steps)
		var angle := start_rad + sweep_rad * t
		var dir := Vector2(cos(angle), sin(angle))
		var is_major := (i % minor_ticks_per_major) == 0
		var is_redline := t >= redline_threshold - 0.001
		var is_lit := t <= _display_rpm + 0.005

		var length := (10.5 if is_major else 5.0) * scale_f
		var width := (2.2 if is_major else 1.15) * scale_f
		var p_outer := center + dir * outer_r
		var p_inner := center + dir * (outer_r - length)

		var tick_color: Color
		if is_redline:
			tick_color = color_rpm_high_start if is_major else color_rpm_high_end
			tick_color.a = (0.95 if is_lit else 0.56) + redline_pulse * 0.18
		elif is_lit:
			tick_color = _get_rpm_color(t).lerp(Color.WHITE, 0.42 if is_major else 0.18)
			tick_color.a = 0.94 if is_major else 0.68
		else:
			tick_color = Color(0.84, 0.89, 0.96, 0.50 if is_major else 0.22)

		draw_line(p_inner, p_outer, tick_color, width, true)


func _draw_rpm_fill_arc(
	center: Vector2,
	start_rad: float,
	sweep_rad: float,
	track_w: float,
	scale_f: float,
	redline_pulse: float,
	boost_pulse: float
) -> void:
	var seg_count := maxi(4, int(ceil(float(arc_segments) * _display_rpm)))
	var glow_w := track_w + (8.5 + redline_pulse * 5.0 + boost_pulse * 4.0) * scale_f
	var glow_alpha := 0.22 + redline_pulse * 0.16 + boost_pulse * 0.12
	var core_w := maxf(1.6, 2.2 * scale_f)

	var pts_main := PackedVector2Array()
	var pts_core := PackedVector2Array()
	var cols_glow := PackedColorArray()
	var cols_main := PackedColorArray()
	var cols_core := PackedColorArray()
	var core_r := dial_radius - track_w * 0.10

	for i in seg_count + 1:
		var t := float(i) / float(seg_count) * _display_rpm
		var angle := start_rad + sweep_rad * t
		var dir := Vector2(cos(angle), sin(angle))
		pts_main.append(center + dir * dial_radius)
		pts_core.append(center + dir * core_r)

		var base_col := _get_rpm_color(t)
		if _is_boosting:
			base_col = base_col.lerp(color_boost, 0.22 + boost_pulse * 0.22)
		elif t >= redline_threshold and redline_pulse > 0.0:
			base_col = base_col.lerp(Color(1.0, 0.92, 0.88), redline_pulse * 0.26)

		cols_glow.append(Color(base_col.r, base_col.g, base_col.b, glow_alpha))
		cols_main.append(base_col)
		var core_col := base_col.lerp(Color.WHITE, 0.62)
		core_col.a = 0.56 + boost_pulse * 0.24
		cols_core.append(core_col)

	# Single continuous vertex-colored strips eliminate any segment overlap banding.
	draw_polyline_colors(pts_main, cols_glow, glow_w, true)
	draw_polyline_colors(pts_main, cols_main, track_w, true)
	draw_polyline_colors(pts_core, cols_core, core_w, true)

	# Crisp rounded start cap dot.
	var start_pt := center + Vector2(cos(start_rad), sin(start_rad)) * dial_radius
	draw_circle(start_pt, track_w * 0.48, _get_rpm_color(0.0), true, -1.0, true)


func _draw_tip_needle(
	center: Vector2,
	tip_angle: float,
	track_w: float,
	scale_f: float,
	redline_pulse: float,
	boost_pulse: float
) -> void:
	var dir := Vector2(cos(tip_angle), sin(tip_angle))
	var tip_col := _get_rpm_color(_display_rpm)
	if _is_boosting:
		tip_col = tip_col.lerp(color_boost, 0.55 + boost_pulse * 0.30)

	var r_inner := dial_radius - track_w * 1.18
	var r_outer := dial_radius + track_w * 1.02
	var p_in := center + dir * r_inner
	var p_out := center + dir * r_outer
	var p_arc := center + dir * dial_radius

	# Soft halo along the sweeping edge marker.
	draw_line(p_in, p_out, Color(tip_col.r, tip_col.g, tip_col.b, 0.40 + redline_pulse * 0.25), 5.8 * scale_f, true)
	draw_line(p_in, p_out, Color(1.0, 1.0, 1.0, 0.96), 2.3 * scale_f, true)
	draw_circle(p_arc, (5.5 + redline_pulse * 2.0 + boost_pulse * 2.0) * scale_f, Color(tip_col.r, tip_col.g, tip_col.b, 0.42), true, -1.0, true)
	draw_circle(p_arc, 2.7 * scale_f, Color(1.0, 1.0, 1.0, 0.98), true, -1.0, true)


func _draw_speed_readout(center: Vector2, scale_f: float, boost_pulse: float) -> void:
	var display_val := _display_speed_kmh * (KMH_TO_MPH if use_mph else 1.0)
	var speed_int := clampi(roundi(display_val), 0, 999)
	var digits_str := "%03d" % speed_int
	var speed_px := int(round(56.0 * scale_f))
	var ascent := _font_speed.get_ascent(speed_px)
	var baseline_y := center.y + ascent * 0.30 - 6.0 * scale_f

	var slot_w := _digit_slot_width
	var start_x := center.x - slot_w * 1.5
	var active_color := Color(0.97, 0.99, 1.0, 1.0)
	if _is_boosting:
		active_color = active_color.lerp(color_boost, 0.35 + boost_pulse * 0.35)
	var dim_color := Color(0.82, 0.89, 0.97, 0.16)
	var shadow_color := Color(0.02, 0.02, 0.07, 0.65)
	var shadow_offset := Vector2(0.0, 2.5 * scale_f)

	var seen_nonzero := false
	for i in 3:
		var ch := digits_str.substr(i, 1)
		var is_leading_zero := (i < 2 and ch == "0" and not seen_nonzero)
		if ch != "0":
			seen_nonzero = true
		if is_leading_zero and not dim_leading_zeros:
			continue

		var glyph_w := _font_speed.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, speed_px).x
		var draw_x := start_x + slot_w * float(i) + (slot_w - glyph_w) * 0.5
		var pos := Vector2(draw_x, baseline_y)
		if not is_leading_zero:
			draw_string(_font_speed, pos + shadow_offset, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, speed_px, shadow_color)
		draw_string(_font_speed, pos, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, speed_px, dim_color if is_leading_zero else active_color)

	# Uppercase micro-label tucked neatly underneath.
	var unit_text := "MPH" if use_mph else "KM/H"
	var unit_px := int(round(12.0 * scale_f))
	var unit_size := _font_unit.get_string_size(unit_text, HORIZONTAL_ALIGNMENT_LEFT, -1, unit_px)
	var unit_pos := Vector2(center.x - unit_size.x * 0.5 + 1.0 * scale_f, baseline_y + 18.0 * scale_f)
	draw_string(_font_unit, unit_pos + Vector2(0.0, 1.6 * scale_f), unit_text, HORIZONTAL_ALIGNMENT_LEFT, -1, unit_px, Color(0.02, 0.02, 0.07, 0.82))
	draw_string(_font_unit, unit_pos, unit_text, HORIZONTAL_ALIGNMENT_LEFT, -1, unit_px, Color(0.76, 0.89, 0.98, 0.94))


func _draw_gear_badge(center: Vector2, scale_f: float, redline_pulse: float) -> void:
	var badge_center := center + Vector2(0.0, dial_radius * 0.72)
	var bw := 46.0 * scale_f
	var bh := 30.0 * scale_f
	var skew := bh * PILL_SLANT

	var pts := PackedVector2Array([
		badge_center + Vector2(-bw * 0.5 + skew, -bh * 0.5),
		badge_center + Vector2(bw * 0.5 + skew, -bh * 0.5),
		badge_center + Vector2(bw * 0.5 - skew, bh * 0.5),
		badge_center + Vector2(-bw * 0.5 - skew, bh * 0.5),
	])
	var closed := PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]])

	var flash_t := clampf(_gear_flash_timer / GEAR_FLASH_DURATION, 0.0, 1.0)
	var bg_col := Color(0.045, 0.048, 0.115, 0.82)
	var border_col := Color(0.56, 0.78, 0.94, 0.52)
	var text_col := Color(0.97, 0.99, 1.0, 1.0)

	if _is_boosting:
		border_col = border_col.lerp(color_boost_accent, 0.75)
	elif redline_pulse > 0.0 and _current_gear_text != "R" and _current_gear_text != "N":
		border_col = border_col.lerp(color_rpm_high_end, redline_pulse * 0.85)
		bg_col = bg_col.lerp(Color(0.32, 0.05, 0.08, 0.86), redline_pulse * 0.55)

	if flash_t > 0.0:
		var ease_flash := flash_t * flash_t
		bg_col = bg_col.lerp(Color(_gear_flash_color.r, _gear_flash_color.g, _gear_flash_color.b, 0.36), ease_flash)
		border_col = border_col.lerp(_gear_flash_color, ease_flash)
		text_col = text_col.lerp(_gear_flash_color, ease_flash * 0.85)

	# Subtle soft outer halo during gear flash.
	if flash_t > 0.0:
		draw_polyline(closed, Color(_gear_flash_color.r, _gear_flash_color.g, _gear_flash_color.b, flash_t * 0.38), 5.0 * scale_f, true)

	draw_colored_polygon(pts, bg_col)
	draw_polyline(closed, border_col, maxf(1.2, 1.6 * scale_f), true)

	var gear_px := int(round(19.0 * scale_f))
	var gw := _font_gear.get_string_size(_current_gear_text, HORIZONTAL_ALIGNMENT_LEFT, -1, gear_px).x
	var ga := _font_gear.get_ascent(gear_px)
	var g_pos := Vector2(badge_center.x - gw * 0.5 - 0.5 * scale_f, badge_center.y + ga * 0.36)
	draw_string(_font_gear, g_pos + Vector2(0.0, 1.5 * scale_f), _current_gear_text, HORIZONTAL_ALIGNMENT_LEFT, -1, gear_px, Color(0.02, 0.02, 0.07, 0.72))
	draw_string(_font_gear, g_pos, _current_gear_text, HORIZONTAL_ALIGNMENT_LEFT, -1, gear_px, text_col)


func _draw_surface_tag(center: Vector2, scale_f: float) -> void:
	var surf_col := color_surface_asphalt
	if _surface_name == "SHOULDER":
		surf_col = color_surface_shoulder
	elif _surface_name == "OFF-ROAD":
		surf_col = color_surface_offroad

	var surf_px := int(round(10.5 * scale_f))
	var sw := _font_surface.get_string_size(_surface_name, HORIZONTAL_ALIGNMENT_LEFT, -1, surf_px).x
	var surf_pos := Vector2(center.x - sw * 0.5, center.y + dial_radius * 0.72 + 30.0 * scale_f)
	draw_string(_font_surface, surf_pos + Vector2(0.0, 1.6 * scale_f), _surface_name, HORIZONTAL_ALIGNMENT_LEFT, -1, surf_px, Color(0.01, 0.01, 0.06, 0.90))
	draw_string(_font_surface, surf_pos + Vector2(0.0, 0.5 * scale_f), _surface_name, HORIZONTAL_ALIGNMENT_LEFT, -1, surf_px, Color(0.01, 0.01, 0.06, 0.55))
	draw_string(_font_surface, surf_pos, _surface_name, HORIZONTAL_ALIGNMENT_LEFT, -1, surf_px, surf_col)


func _draw_nitro_draft_bars(center: Vector2, scale_f: float) -> void:
	var bar_w := 104.0 * scale_f
	var bar_h := 5.0 * scale_f
	var y_base := center.y + dial_radius * 0.72 + 42.0 * scale_f
	var left_x := center.x - bar_w * 0.5

	# Nitro bar (cyan/electric blue)
	draw_rect(Rect2(left_x, y_base, bar_w, bar_h), Color(0.06, 0.09, 0.18, 0.72), true)
	var nitro_col := Color("#22D3EE") if not _nitro_active else Color("#7DD3FC")
	if _nitro_ratio > 0.01:
		draw_rect(Rect2(left_x, y_base, bar_w * _nitro_ratio, bar_h), nitro_col, true)
	draw_rect(Rect2(left_x, y_base, bar_w, bar_h), Color(0.35, 0.85, 1.0, 0.35), false, 1.0)
	var lbl_px := int(round(9.0 * scale_f))
	draw_string(_font_surface, Vector2(left_x - 32.0 * scale_f, y_base + bar_h), "N2O", HORIZONTAL_ALIGNMENT_LEFT, -1, lbl_px, nitro_col)

	# Draft bar (only visible when charging slipstream)
	if _draft_ratio > 0.02:
		var dy := y_base + bar_h + 5.0 * scale_f
		draw_rect(Rect2(left_x, dy, bar_w, bar_h * 0.85), Color(0.08, 0.06, 0.16, 0.72), true)
		var draft_col := Color("#FACC15") if _draft_ratio >= 0.45 else Color("#38BDF8")
		draw_rect(Rect2(left_x, dy, bar_w * _draft_ratio, bar_h * 0.85), draft_col, true)
		draw_string(_font_surface, Vector2(left_x - 38.0 * scale_f, dy + bar_h), "DRAFT", HORIZONTAL_ALIGNMENT_LEFT, -1, lbl_px, draft_col)


func _draw_status_pill(center: Vector2, scale_f: float, boost_pulse: float) -> void:
	var pill_center := center + Vector2(0.0, -dial_radius - 23.0 * scale_f)
	var pill_px := int(round(11.0 * scale_f))
	var text_w := _font_pill.get_string_size(_status_label, HORIZONTAL_ALIGNMENT_LEFT, -1, pill_px).x
	var pw := maxf(78.0 * scale_f, text_w + 26.0 * scale_f)
	var ph := 22.0 * scale_f
	var skew := ph * PILL_SLANT

	var pts := PackedVector2Array([
		pill_center + Vector2(-pw * 0.5 + skew, -ph * 0.5),
		pill_center + Vector2(pw * 0.5 + skew, -ph * 0.5),
		pill_center + Vector2(pw * 0.5 - skew, ph * 0.5),
		pill_center + Vector2(-pw * 0.5 - skew, ph * 0.5),
	])
	var closed := PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]])

	var accent := _status_color
	if _status_is_boost:
		accent = accent.lerp(color_boost, 0.40 + boost_pulse * 0.45)

	var bg_col := Color(0.04, 0.045, 0.11, 0.80 * _status_alpha)
	var glow_alpha := (0.28 + boost_pulse * 0.28) * _status_alpha
	var border_col := Color(accent.r, accent.g, accent.b, 0.88 * _status_alpha)
	var text_col := accent.lerp(Color.WHITE, 0.45 if _status_is_boost else 0.18)
	text_col.a = _status_alpha

	draw_polyline(closed, Color(accent.r, accent.g, accent.b, glow_alpha), 5.0 * scale_f, true)
	draw_colored_polygon(pts, bg_col)
	draw_polyline(closed, border_col, maxf(1.2, 1.5 * scale_f), true)

	var ta := _font_pill.get_ascent(pill_px)
	var t_pos := Vector2(pill_center.x - text_w * 0.5, pill_center.y + ta * 0.35 - (1.0 if _status_is_boost else 0.0) * scale_f)
	draw_string(_font_pill, t_pos, _status_label, HORIZONTAL_ALIGNMENT_LEFT, -1, pill_px, text_col)

	# Draining electric underline bar aligned along the slanted bottom edge during BOOST.
	if _status_is_boost and _status_boost_ratio > 0.0:
		var bar_pad := 6.0 * scale_f
		var bar_w := pw - bar_pad * 2.0
		var bar_y := pill_center.y + ph * 0.5 - 2.6 * scale_f
		var bar_left := pill_center.x - pw * 0.5 - skew * 0.76 + bar_pad
		var bar_right_bg := bar_left + bar_w
		var bar_right_fg := bar_left + bar_w * _status_boost_ratio
		draw_line(Vector2(bar_left, bar_y), Vector2(bar_right_bg, bar_y), Color(1.0, 1.0, 1.0, 0.18 * _status_alpha), 2.0 * scale_f, true)
		draw_line(Vector2(bar_left, bar_y), Vector2(bar_right_fg, bar_y), Color(color_boost.r, color_boost.g, color_boost.b, 0.98 * _status_alpha), 2.6 * scale_f, true)
