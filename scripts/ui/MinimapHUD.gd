extends Control
class_name MinimapHUD

## Compact floating vector minimap rendered with anti-aliased _draw().
## Automatically renders live track path from BaseTrack.path_points,
## next checkpoint highlight, rotating local player arrow, rival/LAN dots,
## or a sleek linear progress strip for DRAG mode.

@export var map_size: Vector2 = Vector2(182.0, 152.0)

var _path_2d: PackedVector2Array = PackedVector2Array()
var _is_closed: bool = true
var _is_drag_mode: bool = false
var _drag_length: float = 500.0
var _bounds_min: Vector2 = Vector2(-100, -100)
var _bounds_max: Vector2 = Vector2(100, 100)
var _start_world: Vector2 = Vector2.ZERO
var _finish_world: Vector2 = Vector2.ZERO
var _next_checkpoint: Vector2 = Vector2.ZERO
var _has_next_cp: bool = false

var _player_pos: Vector2 = Vector2.ZERO
var _player_yaw: float = 0.0
var _rivals: Array[Dictionary] = []  # {pos: Vector2, color: Color, progress: float}
var _player_progress: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = map_size
	size = map_size
	queue_redraw()


func configure_track(
	path_points: PackedVector3Array,
	is_closed: bool,
	is_drag: bool,
	drag_distance_m: float = 500.0,
	finish_pos: Vector3 = Vector3.ZERO
) -> void:
	_is_closed = is_closed
	_is_drag_mode = is_drag
	_drag_length = maxf(drag_distance_m, 100.0)
	_path_2d.clear()

	if is_drag:
		custom_minimum_size = Vector2(236.0, 68.0)
		size = Vector2(236.0, 68.0)
		queue_redraw()
		return

	custom_minimum_size = map_size
	size = map_size

	if path_points.is_empty():
		return

	var min_p := Vector2(INF, INF)
	var max_p := Vector2(-INF, -INF)
	for p in path_points:
		var v := Vector2(p.x, p.z)
		_path_2d.append(v)
		min_p.x = minf(min_p.x, v.x)
		min_p.y = minf(min_p.y, v.y)
		max_p.x = maxf(max_p.x, v.x)
		max_p.y = maxf(max_p.y, v.y)

	_bounds_min = min_p
	_bounds_max = max_p
	_start_world = _path_2d[0]
	_finish_world = Vector2(finish_pos.x, finish_pos.z)
	queue_redraw()


func update_state(
	player_world_pos: Vector3,
	player_yaw_rad: float,
	next_cp_world: Vector3,
	has_next_cp: bool,
	rivals: Array[Dictionary],
	player_progress: float = 0.0
) -> void:
	_player_pos = Vector2(player_world_pos.x, player_world_pos.z)
	_player_yaw = player_yaw_rad
	_next_checkpoint = Vector2(next_cp_world.x, next_cp_world.z)
	_has_next_cp = has_next_cp
	_rivals = rivals
	_player_progress = clampf(player_progress, 0.0, 1.0)
	queue_redraw()


func _world_to_map(p: Vector2) -> Vector2:
	var pad := 18.0
	var span := _bounds_max - _bounds_min
	var safe_x := maxf(span.x, 1.0)
	var safe_y := maxf(span.y, 1.0)
	var avail_w := size.x - pad * 2.0
	var avail_h := size.y - pad * 2.0
	var scale_f := minf(avail_w / safe_x, avail_h / safe_y)
	var center_world := (_bounds_min + _bounds_max) * 0.5
	var center_map := size * 0.5
	return center_map + (p - center_world) * scale_f


func _draw() -> void:
	var w := size.x
	var h := size.y
	var c := 11.0
	var bg_poly := PackedVector2Array([
		Vector2(0.0, 0.0),
		Vector2(w - c, 0.0),
		Vector2(w, c),
		Vector2(w, h),
		Vector2(c, h),
		Vector2(0.0, h - c),
	])
	var closed := PackedVector2Array([bg_poly[0], bg_poly[1], bg_poly[2], bg_poly[3], bg_poly[4], bg_poly[5], bg_poly[0]])
	draw_colored_polygon(bg_poly, Color(0.055, 0.047, 0.110, 0.72))
	draw_polyline(closed, Color(0.824, 0.784, 1.0, 0.32), 1.2, true)
	draw_line(Vector2(0.0, 1.0), Vector2(w - c, 1.0), Color("#38BDF8"), 1.6, true)

	if _is_drag_mode:
		_draw_drag_strip_bar(w, h)
		return

	if _path_2d.size() < 2:
		return

	var map_pts := PackedVector2Array()
	for p in _path_2d:
		map_pts.append(_world_to_map(p))
	if _is_closed:
		map_pts.append(map_pts[0])

	# Track outer casing + inner crisp slate path
	draw_polyline(map_pts, Color(0.02, 0.02, 0.06, 0.80), 8.5, true)
	draw_polyline(map_pts, Color(0.54, 0.64, 0.82, 0.82), 4.2, true)

	# Start / finish marker
	var start_m := _world_to_map(_finish_world if not _is_closed else _start_world)
	draw_circle(start_m, 4.5, Color.WHITE, true, -1.0, true)
	draw_arc(start_m, 5.2, 0.0, TAU, 16, Color("#0A0818"), 1.6, true)

	# Highlighted next checkpoint
	if _has_next_cp:
		var cp_m := _world_to_map(_next_checkpoint)
		draw_circle(cp_m, 6.2, Color(0.98, 0.80, 0.08, 0.28), true, -1.0, true)
		draw_arc(cp_m, 5.5, 0.0, TAU, 20, Color("#FACC15"), 1.8, true)

	# Rival / LAN dots
	for rv in _rivals:
		var rpos := _world_to_map(rv.get("pos", Vector2.ZERO))
		var rcol: Color = rv.get("color", Color("#FB7185"))
		draw_circle(rpos, 4.8, Color(0.02, 0.02, 0.06, 0.85), true, -1.0, true)
		draw_circle(rpos, 3.6, rcol, true, -1.0, true)

	# Rotating icy-cyan arrow for local player
	var pm := _world_to_map(_player_pos)
	var fwd_2d := Vector2(-sin(_player_yaw), -cos(_player_yaw))
	var right_2d := Vector2(-fwd_2d.y, fwd_2d.x)
	var arrow := PackedVector2Array([
		pm + fwd_2d * 7.8,
		pm - fwd_2d * 5.0 + right_2d * 4.8,
		pm - fwd_2d * 2.4,
		pm - fwd_2d * 5.0 - right_2d * 4.8,
	])
	draw_colored_polygon(arrow, Color("#38BDF8"))
	var a_closed := PackedVector2Array([arrow[0], arrow[1], arrow[2], arrow[3], arrow[0]])
	draw_polyline(a_closed, Color.WHITE, 1.1, true)


func _draw_drag_strip_bar(w: float, h: float) -> void:
	var pad_x := 20.0
	var bar_y := h * 0.56
	var bar_left := pad_x
	var bar_right := w - pad_x
	var track_w := bar_right - bar_left

	draw_string(ThemeDB.fallback_font, Vector2(pad_x, 22.0), "DRAG  %dM" % int(_drag_length), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.76, 0.88, 0.98, 0.92))
	draw_line(Vector2(bar_left, bar_y), Vector2(bar_right, bar_y), Color(0.54, 0.64, 0.82, 0.35), 4.0, true)
	draw_line(Vector2(bar_left, bar_y), Vector2(bar_left + track_w * _player_progress, bar_y), Color("#38BDF8"), 4.2, true)

	# Finish checkered tick
	draw_line(Vector2(bar_right, bar_y - 9.0), Vector2(bar_right, bar_y + 9.0), Color("#2DD4BF"), 2.6, true)

	# Rival dots
	for rv in _rivals:
		var rp := clampf(float(rv.get("progress", 0.0)), 0.0, 1.0)
		var rcol: Color = rv.get("color", Color("#FB7185"))
		draw_circle(Vector2(bar_left + track_w * rp, bar_y - 5.0), 4.0, rcol, true, -1.0, true)

	# Local player marker
	var px := bar_left + track_w * _player_progress
	draw_circle(Vector2(px, bar_y), 5.6, Color("#38BDF8"), true, -1.0, true)
	draw_circle(Vector2(px, bar_y), 2.5, Color.WHITE, true, -1.0, true)
