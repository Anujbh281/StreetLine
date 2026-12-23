extends RefCounted
class_name ShowroomStyle

## Core palette for the StreetLine 3D Garage Showroom Hub.
const BG_EDGE := Color("#0A0818")
const BG_MID := Color("#2B0D4E")
const BG_HALO := Color("#4A1478")

const GLASS_DARK := Color(0.055, 0.047, 0.110, 0.84)      # rgba(14, 12, 28, 0.84)
const GLASS_PANEL := Color(0.063, 0.047, 0.133, 0.90)
const GLASS_HOVER := Color(0.110, 0.075, 0.215, 0.92)
const GLASS_BORDER := Color(0.824, 0.784, 1.0, 0.36)      # rgba(210, 200, 255, 0.36)
const GLASS_BORDER_BRIGHT := Color(0.910, 0.890, 1.0, 0.88)

const CYAN_PRIMARY := Color("#5BAEE8")
const CYAN_BEVEL := Color("#2D6DA3")
const CYAN_GLOW := Color("#4FC3F7")
const SKY_CYAN := Color("#38BDF8")

const DOCK_TOP := Color("#3A145E")
const DOCK_BOTTOM := Color("#1E0B33")
const DOCK_TRIM_PURPLE := Color("#C084FC")
const DOCK_TRIM_WHITE := Color("#E2E8F0")

const GOLD := Color("#FACC15")
const GOLD_DEEP := Color("#CA8A04")
const ORANGE := Color("#FB923C")
const TEAL := Color("#2DD4BF")

const TEXT_PRIMARY := Color("#FFFFFF")
const TEXT_SECONDARY := Color("#CBD5E1")
const TEXT_SHADOW := Color(0.03, 0.02, 0.08, 0.72)

const ITALIC_SKEW_HERO := -0.14
const ITALIC_SKEW_SUB := -0.12


static func make_font(embolden: float = 0.65, skew_x: float = ITALIC_SKEW_HERO, tracking: int = 1) -> FontVariation:
	var font := FontVariation.new()
	font.base_font = ThemeDB.fallback_font
	font.variation_embolden = embolden
	font.variation_transform = Transform2D(Vector2(1.0, 0.0), Vector2(skew_x, 1.0), Vector2.ZERO)
	font.spacing_glyph = tracking
	return font


static func make_empty_style() -> StyleBoxEmpty:
	return StyleBoxEmpty.new()


static func make_glass_panel_style(
	bg: Color = GLASS_PANEL,
	border: Color = GLASS_BORDER,
	border_width: int = 1,
	corner_radius: int = 8,
	pad_x: float = 28.0,
	pad_y: float = 24.0
) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(corner_radius)
	style.shadow_color = Color(0.04, 0.02, 0.12, 0.55)
	style.shadow_size = 18
	style.content_margin_left = pad_x
	style.content_margin_right = pad_x
	style.content_margin_top = pad_y
	style.content_margin_bottom = pad_y
	return style


static func make_toast_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.075, 0.045, 0.16, 0.92)
	style.border_color = Color(0.753, 0.518, 0.988, 0.72)
	style.set_border_width_all(1)
	style.border_width_bottom = 2
	style.set_corner_radius_all(20)
	style.shadow_color = Color(0.02, 0.01, 0.08, 0.6)
	style.shadow_size = 12
	style.content_margin_left = 22.0
	style.content_margin_right = 22.0
	style.content_margin_top = 8.0
	style.content_margin_bottom = 8.0
	return style


static func style_label_shadow(label: Label, offset: Vector2i = Vector2i(0, 2), outline: int = 3) -> void:
	label.add_theme_color_override("font_shadow_color", TEXT_SHADOW)
	label.add_theme_constant_override("shadow_offset_x", offset.x)
	label.add_theme_constant_override("shadow_offset_y", offset.y)
	label.add_theme_constant_override("shadow_outline_size", outline)


static func apply_empty_button_styles(button: Button) -> void:
	var empty := make_empty_style()
	button.flat = true
	button.focus_mode = Control.FOCUS_ALL
	apply_uniform_button_style(button, empty)
	button.add_theme_stylebox_override("disabled", empty)


static func make_flat_style(
	bg: Color,
	border: Color = Color.TRANSPARENT,
	border_width: int = 0,
	corner_radius: int = 6,
	pad_x: float = -1.0,
	pad_y: float = -1.0
) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(corner_radius)
	if pad_x >= 0.0:
		style.content_margin_left = pad_x
		style.content_margin_right = pad_x
	if pad_y >= 0.0:
		style.content_margin_top = pad_y
		style.content_margin_bottom = pad_y
	return style


static func apply_uniform_button_style(button: Button, style: StyleBox) -> void:
	button.add_theme_stylebox_override("normal", style)
	button.add_theme_stylebox_override("hover", style)
	button.add_theme_stylebox_override("pressed", style)
	button.add_theme_stylebox_override("focus", style)


static func apply_button_states(
	button: Button,
	normal: StyleBox,
	hover: StyleBox,
	pressed: StyleBox = null,
	disabled: StyleBox = null
) -> void:
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("focus", hover)
	button.add_theme_stylebox_override("pressed", pressed if pressed != null else hover)
	if disabled != null:
		button.add_theme_stylebox_override("disabled", disabled)


static func style_progress_bar(
	bar: ProgressBar,
	bg_color: Color,
	fill_color: Color,
	corner_radius: int = 3
) -> void:
	bar.add_theme_stylebox_override("background", make_flat_style(bg_color, Color.TRANSPARENT, 0, corner_radius))
	bar.add_theme_stylebox_override("fill", make_flat_style(fill_color, Color.TRANSPARENT, 0, corner_radius))


static func draw_chamfered_panel(
	canvas: Control,
	accent_top: Color,
	bg: Color = Color(0.055, 0.043, 0.125, 0.94),
	chamfer: float = 16.0
) -> void:
	var w := canvas.size.x
	var h := canvas.size.y
	if w <= chamfer or h <= chamfer:
		return
	var poly := PackedVector2Array([
		Vector2(0, 0), Vector2(w - chamfer, 0), Vector2(w, chamfer),
		Vector2(w, h), Vector2(chamfer, h), Vector2(0, h - chamfer)
	])
	var closed := PackedVector2Array([poly[0], poly[1], poly[2], poly[3], poly[4], poly[5], poly[0]])
	canvas.draw_colored_polygon(poly, bg)
	canvas.draw_polyline(closed, GLASS_BORDER, 1.4, true)
	canvas.draw_line(Vector2(0, 1.5), Vector2(w - chamfer, 1.5), accent_top, 2.4, true)
