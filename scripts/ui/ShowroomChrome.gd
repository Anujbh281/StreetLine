extends Control
class_name ShowroomChrome

## Draws crisp, resolution-independent angled showroom HUD geometry via CanvasItem.

enum ShapeKind {
	TOP_BAR,
	BOTTOM_DOCK,
	SLANTED_CARD,
	CIRCLE_BUTTON,
	FLOOR_GLOW,
}

@export var shape_kind: ShapeKind = ShapeKind.SLANTED_CARD:
	set(value):
		shape_kind = value
		queue_redraw()

@export var fill_top: Color = ShowroomStyle.GLASS_DARK:
	set(value):
		fill_top = value
		queue_redraw()

@export var fill_bottom: Color = Color(0.038, 0.030, 0.088, 0.88):
	set(value):
		fill_bottom = value
		queue_redraw()

@export var border_color: Color = ShowroomStyle.GLASS_BORDER:
	set(value):
		border_color = value
		queue_redraw()

@export var accent_color: Color = ShowroomStyle.CYAN_PRIMARY:
	set(value):
		accent_color = value
		queue_redraw()

@export var secondary_accent: Color = ShowroomStyle.DOCK_TRIM_PURPLE:
	set(value):
		secondary_accent = value
		queue_redraw()

@export var slant_px: float = 16.0:
	set(value):
		slant_px = value
		queue_redraw()

@export var bottom_stripe_height: float = 0.0:
	set(value):
		bottom_stripe_height = value
		queue_redraw()

@export var divider_ratios: PackedFloat32Array = PackedFloat32Array():
	set(value):
		divider_ratios = value
		queue_redraw()

@export var notch_ratio: float = 0.36:
	set(value):
		notch_ratio = value
		queue_redraw()

var _hover_amount: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)


func set_hover_amount(amount: float) -> void:
	var clamped := clampf(amount, 0.0, 1.0)
	if not is_equal_approx(_hover_amount, clamped):
		_hover_amount = clamped
		queue_redraw()


func get_hover_amount() -> float:
	return _hover_amount


func _draw() -> void:
	var s := size
	if s.x <= 2.0 or s.y <= 2.0:
		return

	match shape_kind:
		ShapeKind.TOP_BAR:
			_draw_top_bar(s)
		ShapeKind.BOTTOM_DOCK:
			_draw_bottom_dock(s)
		ShapeKind.SLANTED_CARD:
			_draw_slanted_card(s)
		ShapeKind.CIRCLE_BUTTON:
			_draw_circle_button(s)
		ShapeKind.FLOOR_GLOW:
			_draw_floor_glow(s)


func _draw_top_bar(s: Vector2) -> void:
	var w := s.x
	var h := s.y
	var inset := 18.0
	var poly := PackedVector2Array([
		Vector2(0.0, 0.0),
		Vector2(w, 0.0),
		Vector2(w, h - 4.0),
		Vector2(w - inset, h),
		Vector2(inset, h),
		Vector2(0.0, h - 4.0),
	])
	var colors := PackedColorArray([
		fill_top, fill_top,
		fill_bottom, fill_bottom, fill_bottom, fill_bottom,
	])
	draw_polygon(poly, colors)

	# Subtle top inner sheen.
	draw_line(Vector2(0.0, 1.0), Vector2(w, 1.0), Color(0.88, 0.85, 1.0, 0.16), 1.0, true)

	# Angled divider slashes separating the 6 cells.
	var div_color := Color(0.824, 0.784, 1.0, 0.30)
	for ratio in divider_ratios:
		var cx := w * ratio
		var top_pt := Vector2(cx + slant_px * 0.5, 4.0)
		var bot_pt := Vector2(cx - slant_px * 0.5, h - 4.0)
		draw_line(top_pt, bot_pt, div_color, 1.4, true)
		draw_line(top_pt + Vector2(1.5, 0.0), bot_pt + Vector2(1.5, 0.0), Color(0.0, 0.0, 0.0, 0.32), 1.0, true)

	# Beveled glowing bottom edge trim.
	var trim := PackedVector2Array([
		Vector2(0.0, h - 4.0),
		Vector2(inset, h - 0.8),
		Vector2(w - inset, h - 0.8),
		Vector2(w, h - 4.0),
	])
	draw_polyline(trim, Color(0.56, 0.76, 1.0, 0.62), 1.6, true)
	draw_line(Vector2(inset, h - 0.5), Vector2(w - inset, h - 0.5), Color(0.88, 0.94, 1.0, 0.30), 0.9, true)


func _draw_bottom_dock(s: Vector2) -> void:
	var w := s.x
	var h := s.y
	var notch_x := clampf(w * notch_ratio, 220.0, w - 380.0)
	var notch_drop := 15.0
	var slant := 30.0
	var left_raise := 10.0

	# Main dark purple vertical gradient body (3 convex quads for spotless triangulation).
	var mid_top := fill_top.lerp(secondary_accent, 0.14)
	var right_top := fill_top.lerp(fill_bottom, 0.22)
	var left_quad := PackedVector2Array([
		Vector2(0.0, 0.0),
		Vector2(notch_x - slant, 0.0),
		Vector2(notch_x - slant, h),
		Vector2(0.0, h),
	])
	draw_polygon(left_quad, PackedColorArray([fill_top, mid_top, fill_bottom, fill_bottom]))

	var transition_quad := PackedVector2Array([
		Vector2(notch_x - slant, 0.0),
		Vector2(notch_x, notch_drop),
		Vector2(notch_x, h),
		Vector2(notch_x - slant, h),
	])
	draw_polygon(transition_quad, PackedColorArray([mid_top, right_top, fill_bottom, fill_bottom]))

	var right_quad := PackedVector2Array([
		Vector2(notch_x, notch_drop),
		Vector2(w, notch_drop),
		Vector2(w, h),
		Vector2(notch_x, h),
	])
	draw_polygon(right_quad, PackedColorArray([right_top, right_top, fill_bottom, fill_bottom]))

	# Elevated highlight wedge behind the primary RACE CTA on the left.
	var cta_wedge := PackedVector2Array([
		Vector2(0.0, 0.0),
		Vector2(notch_x - slant, 0.0),
		Vector2(notch_x - slant * 0.15, h),
		Vector2(0.0, h),
	])
	var cta_top := Color(0.295, 0.115, 0.490, 0.95).lerp(accent_color, 0.12 + _hover_amount * 0.14)
	var cta_bot := Color(0.140, 0.055, 0.265, 0.98)
	draw_polygon(cta_wedge, PackedColorArray([cta_top, cta_top.lerp(accent_color, 0.18), cta_bot, cta_bot]))

	# Diagonal chevron energy slash right at the dock notch (2 convex quads).
	var slash_color := Color(0.753, 0.518, 0.988, 0.24 + _hover_amount * 0.18)
	draw_colored_polygon(PackedVector2Array([
		Vector2(notch_x - slant - 6.0, 0.0),
		Vector2(notch_x - slant + 4.0, 0.0),
		Vector2(notch_x + 4.0, notch_drop),
		Vector2(notch_x - 6.0, notch_drop),
	]), slash_color)
	draw_colored_polygon(PackedVector2Array([
		Vector2(notch_x - 6.0, notch_drop),
		Vector2(notch_x + 4.0, notch_drop),
		Vector2(notch_x - 24.0, h),
		Vector2(notch_x - 34.0, h),
	]), slash_color)

	# Crisp thin upper sheen strip under the right-hand nav tabs.
	var right_sheen := PackedVector2Array([
		Vector2(notch_x, notch_drop),
		Vector2(w, notch_drop),
		Vector2(w, notch_drop + 3.0),
		Vector2(notch_x + 2.0, notch_drop + 3.0),
	])
	draw_colored_polygon(right_sheen, Color(0.753, 0.518, 0.988, 0.25))

	# Subtle angled accent line near the bottom left edge.
	draw_line(
		Vector2(0.0, h - left_raise * 0.15),
		Vector2(notch_x - 24.0, h - left_raise * 0.15),
		Color(0.357, 0.682, 0.910, 0.35),
		2.0,
		true
	)

	# Glowing beveled top rim across the entire dock.
	var top_glow := PackedVector2Array([
		Vector2(0.0, 1.5),
		Vector2(notch_x - slant, 1.5),
		Vector2(notch_x, notch_drop + 1.0),
		Vector2(w, notch_drop + 1.0),
	])
	draw_polyline(top_glow, Color(0.753, 0.518, 0.988, 0.55), 4.0, true)
	var top_crisp := PackedVector2Array([
		Vector2(0.0, 0.8),
		Vector2(notch_x - slant, 0.8),
		Vector2(notch_x, notch_drop + 0.5),
		Vector2(w, notch_drop + 0.5),
	])
	draw_polyline(top_crisp, ShowroomStyle.DOCK_TRIM_WHITE, 1.5, true)


func _draw_slanted_card(s: Vector2) -> void:
	var w := s.x
	var h := s.y
	var sl := clampf(slant_px, 0.0, w * 0.25)
	var poly := PackedVector2Array([
		Vector2(sl, 0.0),
		Vector2(w, 0.0),
		Vector2(w - sl, h),
		Vector2(0.0, h),
	])
	var t_col := fill_top.lerp(ShowroomStyle.GLASS_HOVER, _hover_amount * 0.75)
	var b_col := fill_bottom.lerp(ShowroomStyle.GLASS_HOVER, _hover_amount * 0.55)
	draw_polygon(poly, PackedColorArray([t_col, t_col, b_col, b_col]))

	if bottom_stripe_height > 0.0:
		var sh := minf(bottom_stripe_height, h * 0.28)
		var t_ratio := sh / h
		var left_x := lerpf(0.0, sl, t_ratio)
		var right_x := lerpf(w - sl, w, t_ratio)
		var stripe := PackedVector2Array([
			Vector2(left_x, h - sh),
			Vector2(right_x, h - sh),
			Vector2(w - sl, h),
			Vector2(0.0, h),
		])
		draw_colored_polygon(stripe, accent_color.lightened(_hover_amount * 0.18))
		# Soft glow bleed above stripe.
		var glow_h := sh * 3.0
		var glow_ratio := minf(glow_h / h, 0.7)
		var g_top := Color(accent_color.r, accent_color.g, accent_color.b, 0.0)
		var g_bot := Color(accent_color.r, accent_color.g, accent_color.b, 0.20 + _hover_amount * 0.18)
		var glow := PackedVector2Array([
			Vector2(lerpf(0.0, sl, glow_ratio), h - h * glow_ratio),
			Vector2(lerpf(w - sl, w, glow_ratio), h - h * glow_ratio),
			Vector2(right_x, h - sh),
			Vector2(left_x, h - sh),
		])
		draw_polygon(glow, PackedColorArray([g_top, g_top, g_bot, g_bot]))

	var outline := PackedVector2Array([
		Vector2(sl, 0.5),
		Vector2(w - 0.5, 0.5),
		Vector2(w - sl, h - 0.5),
		Vector2(0.5, h - 0.5),
		Vector2(sl, 0.5),
	])
	var b_col_out := border_color.lerp(accent_color.lightened(0.25), _hover_amount * 0.85)
	draw_polyline(outline, b_col_out, 1.3 + _hover_amount * 0.6, true)


func _draw_circle_button(s: Vector2) -> void:
	var center := s * 0.5
	var radius := minf(s.x, s.y) * 0.5 - 2.0
	if radius <= 2.0:
		return

	if _hover_amount > 0.01:
		draw_arc(center, radius + 2.0, 0.0, TAU, 48, Color(accent_color.r, accent_color.g, accent_color.b, _hover_amount * 0.35), 4.0, true)

	var bg := fill_top.lerp(ShowroomStyle.GLASS_HOVER, _hover_amount * 0.85)
	draw_circle(center, radius, bg)

	var rim := border_color.lerp(ShowroomStyle.GLASS_BORDER_BRIGHT, _hover_amount)
	draw_arc(center, radius, 0.0, TAU, 48, rim, 1.6 + _hover_amount * 0.5, true)


func _draw_floor_glow(s: Vector2) -> void:
	var center := s * 0.5
	var rx := s.x * 0.46
	var ry := s.y * 0.44
	var steps := 18
	for i in range(steps, 0, -1):
		var t := float(i) / float(steps)
		var alpha := pow(1.0 - t, 2.2) * 0.065
		var col := Color(accent_color.r, accent_color.g, accent_color.b, alpha)
		var pts := PackedVector2Array()
		for k in 48:
			var ang := TAU * float(k) / 48.0
			pts.append(center + Vector2(cos(ang) * rx * t, sin(ang) * ry * t))
		draw_colored_polygon(pts, col)
