extends RefCounted
class_name GarageStyle

## StreetLine angled esports showroom styling & crisp procedural icon generator.

const GLASS_BG := Color(0.055, 0.047, 0.110, 0.88)
const GLASS_BG_ALT := Color(0.075, 0.065, 0.155, 0.92)
const GLASS_BORDER := Color(0.824, 0.784, 1.0, 0.35)
const CYAN := Color("#38BDF8")
const TEAL := Color("#2DD4BF")
const VIOLET := Color("#A855F7")
const GOLD := Color("#FACC15")
const TEXT_WHITE := Color("#F8FAFC")
const TEXT_MUTED := Color("#A5B4FC")


class AngledBackdrop extends Control:
	var slant: float = 14.0
	var fill_color: Color = GLASS_BG
	var border_color: Color = GLASS_BORDER
	var accent_color: Color = Color.TRANSPARENT
	var accent_left: bool = true

	func _init(p_slant: float = 14.0, p_fill: Color = GLASS_BG, p_border: Color = GLASS_BORDER, p_accent: Color = Color.TRANSPARENT, p_accent_left: bool = true) -> void:
		slant = p_slant
		fill_color = p_fill
		border_color = p_border
		accent_color = p_accent
		accent_left = p_accent_left
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w <= 2.0 or h <= 2.0:
			return
		var s := clampf(slant, -w * 0.25, w * 0.25)
		var pts := PackedVector2Array([
			Vector2(maxf(s, 0.0), 0.0),
			Vector2(w - maxf(-s, 0.0), 0.0),
			Vector2(w - maxf(s, 0.0), h),
			Vector2(maxf(-s, 0.0), h),
		])
		draw_colored_polygon(pts, fill_color)
		var closed := PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]])
		draw_polyline(closed, border_color, 1.5, true)
		if accent_color.a > 0.05:
			if accent_left:
				draw_line(pts[0], pts[3], accent_color, 3.0, true)
			else:
				draw_line(pts[0], pts[1], accent_color, 3.0, true)


class AngledButton extends Button:
	var slant: float = 14.0
	var base_fill: Color = GLASS_BG
	var hover_fill: Color = Color(0.11, 0.14, 0.28, 0.94)
	var active_fill: Color = Color(0.06, 0.38, 0.56, 0.96)
	var border_col: Color = GLASS_BORDER
	var hover_border: Color = CYAN
	var is_accent: bool = false
	var _bg: Control

	func _init(p_text: String = "", p_slant: float = 14.0, p_accent: bool = false, p_accent_col: Color = CYAN) -> void:
		text = p_text
		slant = p_slant
		is_accent = p_accent
		hover_border = p_accent_col
		focus_mode = Control.FOCUS_NONE
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		if p_accent:
			base_fill = Color(p_accent_col.r * 0.28, p_accent_col.g * 0.34, p_accent_col.b * 0.50, 0.94)
			hover_fill = Color(p_accent_col.r * 0.40, p_accent_col.g * 0.48, p_accent_col.b * 0.68, 0.98)
			border_col = Color(p_accent_col.r, p_accent_col.g, p_accent_col.b, 0.90)
		var empty := StyleBoxEmpty.new()
		add_theme_stylebox_override("normal", empty)
		add_theme_stylebox_override("hover", empty)
		add_theme_stylebox_override("pressed", empty)
		add_theme_stylebox_override("focus", empty)
		add_theme_stylebox_override("disabled", empty)
		add_theme_color_override("font_color", TEXT_WHITE)
		add_theme_color_override("font_hover_color", Color.WHITE)
		add_theme_color_override("font_pressed_color", Color.WHITE)
		add_theme_color_override("font_disabled_color", Color(0.65, 0.70, 0.85, 0.65))
		add_theme_font_size_override("font_size", 13)

		_bg = Control.new()
		_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_bg.show_behind_parent = true
		_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_bg.draw.connect(_on_bg_draw)
		add_child(_bg)
		mouse_entered.connect(func() -> void: _bg.queue_redraw())
		mouse_exited.connect(func() -> void: _bg.queue_redraw())
		button_down.connect(func() -> void: _bg.queue_redraw())
		button_up.connect(func() -> void: _bg.queue_redraw())

	func refresh_visual() -> void:
		if _bg:
			_bg.queue_redraw()

	func _on_bg_draw() -> void:
		var w := _bg.size.x
		var h := _bg.size.y
		if w <= 2.0 or h <= 2.0:
			return
		var s := clampf(slant, -w * 0.25, w * 0.25)
		var pts := PackedVector2Array([
			Vector2(maxf(s, 0.0), 0.0),
			Vector2(w - maxf(-s, 0.0), 0.0),
			Vector2(w - maxf(s, 0.0), h),
			Vector2(maxf(-s, 0.0), h),
		])
		var fill := active_fill if button_pressed else (hover_fill if is_hovered() else base_fill)
		var bcol := hover_border if (is_hovered() or is_accent) else border_col
		_bg.draw_colored_polygon(pts, fill)
		var closed := PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]])
		_bg.draw_polyline(closed, bcol, 2.0 if is_accent or is_hovered() else 1.4, true)


static func wrap_angled(child: Control, slant: float = 14.0, fill: Color = GLASS_BG, border: Color = GLASS_BORDER, accent: Color = Color.TRANSPARENT, pad_x: int = 14, pad_y: int = 8) -> MarginContainer:
	var mc := MarginContainer.new()
	mc.add_theme_constant_override("margin_left", pad_x)
	mc.add_theme_constant_override("margin_right", pad_x)
	mc.add_theme_constant_override("margin_top", pad_y)
	mc.add_theme_constant_override("margin_bottom", pad_y)
	var bg := AngledBackdrop.new(slant, fill, border, accent)
	mc.add_child(bg)
	mc.add_child(child)
	return mc


static func make_icon(kind: String, col: Color, sz: int = 24) -> ImageTexture:
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var c := float(sz) * 0.5
	for y in sz:
		for x in sz:
			var nx := (float(x) + 0.5 - c) / c
			var ny := (float(y) + 0.5 - c) / c
			var hit := false
			match kind:
				"coin":
					var r := sqrt(nx * nx + ny * ny)
					hit = r < 0.82 and (r > 0.62 or absf(nx) < 0.14 and absf(ny) < 0.45)
				"trophy":
					var cup := absf(nx) < 0.48 and ny > -0.65 and ny < 0.10 and (absf(nx) < 0.34 or ny < -0.15)
					var stem := absf(nx) < 0.14 and ny >= 0.10 and ny < 0.52
					var base := absf(nx) < 0.42 and ny >= 0.52 and ny < 0.72
					hit = cup or stem or base
				"crown":
					var base_band := absf(nx) < 0.75 and ny > 0.20 and ny < 0.58
					var p1 := absf(nx + 0.52) < (0.28 - (ny + 0.55) * -0.15) and ny > -0.55 and ny <= 0.22 and absf(nx + 0.52) < 0.22
					var p2 := absf(nx) < 0.22 and ny > -0.72 and ny <= 0.22
					var p3 := absf(nx - 0.52) < 0.22 and ny > -0.55 and ny <= 0.22
					hit = base_band or p1 or p2 or p3
				"gear":
					var r := sqrt(nx * nx + ny * ny)
					var ang := atan2(ny, nx)
					var tooth := r < 0.84 and r > 0.58 and cos(ang * 6.0) > 0.25
					var ring := r <= 0.62 and r >= 0.28
					hit = tooth or ring
				"home":
					var roof := ny < 0.0 and ny > -0.75 and absf(nx) < (ny + 0.78) * 1.15
					var body := ny >= 0.0 and ny < 0.68 and absf(nx) < 0.56 and not (ny > 0.18 and absf(nx) < 0.18)
					hit = roof or body
				"speed":
					# Lightning bolt
					var top_b := ny > -0.75 and ny < 0.10 and absf(nx - (-ny * 0.35 - 0.05)) < 0.22
					var bot_b := ny >= -0.05 and ny < 0.75 and absf(nx - (-ny * 0.35 + 0.18)) < 0.22
					hit = top_b or bot_b
				"accel":
					# Double chevron / boost arrows
					var a1 := absf(ny + 0.22 + absf(nx) * 0.75) < 0.16 and absf(nx) < 0.65
					var a2 := absf(ny - 0.25 + absf(nx) * 0.75) < 0.16 and absf(nx) < 0.65
					hit = a1 or a2
				"handling":
					# Steering wheel
					var r := sqrt(nx * nx + ny * ny)
					var rim := r < 0.82 and r > 0.58
					var hub := r < 0.22
					var spokes := (absf(ny) < 0.11 and r <= 0.62) or (ny > 0.0 and absf(nx) < 0.11 and r <= 0.62)
					hit = rim or hub or spokes
			if hit:
				img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)
