extends Node2D

const VehicleCustomizer := preload("res://scripts/vehicles/VehicleCustomizer.gd")
const GarageStyle := preload("res://scripts/ui/GarageStyle.gd")
const ShowroomStage := preload("res://scripts/ui/ShowroomStage.gd")
const ShowroomStyle := preload("res://scripts/ui/ShowroomStyle.gd")
const ShowroomTheme := preload("res://scripts/ui/ShowroomTheme.gd")
const MODE_SELECTOR_SCENE := preload("res://scenes/ui/ModeSelectorOverlay.tscn")
const LAN_LOBBY_SCENE := preload("res://scenes/ui/LanLobbyOverlay.tscn")
const ACHIEVEMENTS_SCENE := preload("res://scenes/ui/AchievementsOverlay.tscn")
const SETTINGS_SCENE := preload("res://scenes/ui/SettingsOverlay.tscn")

const CARS := [
	"res://resources/vehicles/corvette_stingray.tres",
	"res://resources/vehicles/ferrari_f599.tres",
	"res://resources/vehicles/honda_civic_type_r.tres",
	"res://resources/vehicles/porsche_panamera.tres",
]
const SHORT := ["CORVETTE", "FERRARI", "CIVIC R", "PANAMERA"]
const PAINTS := [
	Color("#E9F4FF"),
	Color("#EF3340"),
	Color("#00A6D6"),
	Color("#F5B82E"),
	Color("#8B5CF6"),
	Color("#111827"),
]
const RIM_COLORS := [
	Color("#CBD5E1"),
	Color("#343B4B"),
	Color("#EAB308"),
	Color("#0B1220"),
	Color("#22D3EE"),
]
const CALIPER_COLORS := [
	Color("#EF4444"),
	Color("#FACC15"),
	Color("#22D3EE"),
	Color("#A855F7"),
]
const KITS := ["STOCK", "STREET LIP", "GT WING", "TRACK KIT"]
const RIMS := ["STOCK", "5-SPOKE", "MESH", "TURBINE"]

var selected := 0
var yaw := 0.52
var pitch := 0.13
var orbit_drag := false
var zoom_distance := 5.4
var _cam_yaw := 0.52
var _cam_pitch := 0.13
var _cam_zoom := 5.4

var _stage: ShowroomStage
var _view_container: SubViewportContainer

var overlay: Control
var title_label: Label
var class_label: Label
var coin_label: Label
var daily_status_label: Label
var stat_cards: Dictionary = {}
var car_buttons: Array[Button] = []
var tab_buttons: Dictionary = {}
var custom_drawer: Control
var content_box: VBoxContainer
var drawer_open := false

var _mode_overlay: Control
var _lan_overlay: Control
var _achievements_overlay: Control
var _settings_overlay: Control
var _feature_overlay: Control
var _feature_title_lbl: Label
var _feature_content: VBoxContainer

var tab := "PAINT"
var paint := 2
var finish := 0
var rim := 0
var rim_color := 0
var kit := 0
var tint := 0.18
var caliper := 0
var glow_on := true
var glow_color := 2
var glow: OmniLight3D


func _ready() -> void:
	paint = int(ProfileManager.profile.get("garage_paint", 2))
	finish = int(ProfileManager.profile.get("garage_finish_index", 0))
	rim = int(ProfileManager.profile.get("garage_rim_style", 0))
	rim_color = int(ProfileManager.profile.get("garage_rim_color", 0))
	kit = int(ProfileManager.profile.get("garage_kit", 0))
	tint = float(ProfileManager.profile.get("garage_tint", 0.18))
	caliper = int(ProfileManager.profile.get("garage_caliper_index", 0))
	glow_on = bool(ProfileManager.profile.get("garage_underglow", true))
	glow_color = int(ProfileManager.profile.get("garage_underglow_color", 2))
	_stage = ShowroomStage.get_or_create(get_tree())
	_build_ui()
	_build_overlays()
	_select_car(clampi(int(ProfileManager.profile.get("garage_vehicle", GameManager.selected_vehicle_index)), 0, 3))
	if _stage != null:
		_stage.set_camera_orbit(yaw, pitch, zoom_distance, 44.0, 0.62)


func _exit_tree() -> void:
	if _stage != null and is_instance_valid(_stage) and _view_container != null and _stage.viewport.get_parent() == _view_container:
		_stage.detach()


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.name = "GarageOverlay"
	layer.layer = 10
	add_child(layer)

	overlay = Control.new()
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(overlay)

	_view_container = SubViewportContainer.new()
	_view_container.name = "ViewportContainer"
	_view_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_view_container.stretch = true
	_view_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(_view_container)
	if _stage != null:
		_stage.attach_to(_view_container)

	var vignette := ColorRect.new()
	vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vignette.color = Color(0.03, 0.02, 0.08, 0.14)
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(vignette)

	_build_top_bar()
	_build_left_rail()
	_build_right_stats()
	_build_bottom_dock()
	_build_customize_drawer()


func _build_top_bar() -> void:
	# Top-Left Plaque: single clean dark-glass plaque with Trophy | Crown
	var tl_row := HBoxContainer.new()
	tl_row.alignment = BoxContainer.ALIGNMENT_CENTER
	tl_row.add_theme_constant_override("separation", 10)
	tl_row.add_child(_icon_button("trophy", Color.WHITE, "PERSONAL BESTS", _open_leaderboard))
	tl_row.add_child(_top_divider())
	tl_row.add_child(_icon_button("crown", GarageStyle.GOLD, "ACHIEVEMENTS", _open_achievements))
	var tl_card := _glass_card(tl_row, GarageStyle.CYAN, 14, 5)
	tl_card.position = Vector2(24, 18)
	overlay.add_child(tl_card)

	# Top-Center Plaque: Gold Coin + live balance
	var tc_row := HBoxContainer.new()
	tc_row.alignment = BoxContainer.ALIGNMENT_CENTER
	tc_row.add_theme_constant_override("separation", 10)
	var coin_icon := TextureRect.new()
	coin_icon.texture = GarageStyle.make_icon("coin", GarageStyle.GOLD, 22)
	coin_icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	coin_icon.custom_minimum_size = Vector2(24, 24)
	tc_row.add_child(coin_icon)
	coin_label = _label("0", 16, Color.WHITE, true)
	tc_row.add_child(coin_label)
	var tc_card := GarageStyle.wrap_angled(tc_row, 14.0, GarageStyle.GLASS_BG, GarageStyle.GLASS_BORDER, GarageStyle.GOLD, 28, 6)
	tc_card.anchor_left = 0.5
	tc_card.anchor_right = 0.5
	tc_card.position = Vector2(-105, 18)
	tc_card.custom_minimum_size = Vector2(210, 40)
	overlay.add_child(tc_card)
	_refresh_currency()

	# Top-Right Plaque: single clean dark-glass plaque with Settings Gear | Home
	var tr_row := HBoxContainer.new()
	tr_row.alignment = BoxContainer.ALIGNMENT_CENTER
	tr_row.add_theme_constant_override("separation", 10)
	tr_row.add_child(_icon_button("gear", Color.WHITE, "SETTINGS", _open_settings))
	tr_row.add_child(_top_divider())
	tr_row.add_child(_icon_button("home", GarageStyle.CYAN, "MAIN MENU", _go_home))
	var tr_card := _glass_card(tr_row, GarageStyle.VIOLET, 14, 5)
	tr_card.anchor_left = 1.0
	tr_card.anchor_right = 1.0
	tr_card.position = Vector2(-132, 18)
	overlay.add_child(tr_card)


func _build_left_rail() -> void:
	var left_col := VBoxContainer.new()
	left_col.position = Vector2(24, 86)
	left_col.custom_minimum_size = Vector2(292, 0)
	left_col.add_theme_constant_override("separation", 12)
	overlay.add_child(left_col)

	# Daily / Shop clean dark-glass card (vertical left accent, zero slant clipping)
	var promo_col := VBoxContainer.new()
	promo_col.add_theme_constant_override("separation", 5)
	promo_col.add_child(_label("DAILY / SHOP", 14, GarageStyle.CYAN, true))
	daily_status_label = _label("CLAIM REWARD OR UPGRADE", 11, GarageStyle.TEXT_MUTED)
	daily_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	promo_col.add_child(daily_status_label)
	var open_shop_btn := GarageStyle.AngledButton.new("OPEN DAILY / SHOP", 10.0, true, GarageStyle.VIOLET)
	open_shop_btn.custom_minimum_size = Vector2(248, 34)
	open_shop_btn.pressed.connect(_open_daily_shop)
	promo_col.add_child(open_shop_btn)
	var promo_card := _glass_card(promo_col, GarageStyle.VIOLET, 18, 12)
	left_col.add_child(promo_card)
	_refresh_daily_status()

	# Car switcher & nameplate clean dark-glass card
	var car_col := VBoxContainer.new()
	car_col.add_theme_constant_override("separation", 7)
	class_label = _label("STREET LINE  •  SPORTS", 10, GarageStyle.TEXT_MUTED, true)
	class_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	car_col.add_child(class_label)
	title_label = _label("CORVETTE STINGRAY", 17, GarageStyle.TEXT_WHITE, true)
	title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	car_col.add_child(title_label)

	var arrow_row := HBoxContainer.new()
	arrow_row.add_theme_constant_override("separation", 8)
	var prev_btn := GarageStyle.AngledButton.new("‹  PREV CAR", 8.0, false, GarageStyle.CYAN)
	prev_btn.custom_minimum_size = Vector2(120, 32)
	prev_btn.pressed.connect(func() -> void: _select_car(selected - 1))
	var next_btn := GarageStyle.AngledButton.new("NEXT CAR  ›", 8.0, false, GarageStyle.CYAN)
	next_btn.custom_minimum_size = Vector2(120, 32)
	next_btn.pressed.connect(func() -> void: _select_car(selected + 1))
	arrow_row.add_child(prev_btn)
	arrow_row.add_child(next_btn)
	car_col.add_child(arrow_row)

	var pill_grid := GridContainer.new()
	pill_grid.columns = 2
	pill_grid.add_theme_constant_override("h_separation", 8)
	pill_grid.add_theme_constant_override("v_separation", 6)
	for i in 4:
		var b := GarageStyle.AngledButton.new(SHORT[i], 8.0, false, GarageStyle.CYAN)
		b.custom_minimum_size = Vector2(120, 28)
		b.pressed.connect(_select_car.bind(i))
		pill_grid.add_child(b)
		car_buttons.append(b)
	car_col.add_child(pill_grid)

	var car_card := _glass_card(car_col, GarageStyle.CYAN, 18, 12)
	left_col.add_child(car_card)


func _build_right_stats() -> void:
	var right_col := VBoxContainer.new()
	right_col.anchor_left = 1.0
	right_col.anchor_right = 1.0
	right_col.position = Vector2(-334, 92)
	right_col.custom_minimum_size = Vector2(310, 0)
	right_col.add_theme_constant_override("separation", 10)
	overlay.add_child(right_col)

	right_col.add_child(_make_stat_card("SPEED", "speed", GarageStyle.CYAN))
	right_col.add_child(_make_stat_card("ACCELERATION", "accel", GarageStyle.VIOLET))
	right_col.add_child(_make_stat_card("HANDLING", "handling", GarageStyle.TEAL))

	var rev := GarageStyle.AngledButton.new("♫   REV ENGINE", 12.0, true, GarageStyle.CYAN)
	rev.custom_minimum_size = Vector2(310, 38)
	rev.pressed.connect(_preview)
	right_col.add_child(rev)


func _make_stat_card(stat_name: String, icon_kind: String, accent: Color) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)

	# Left slanted glowing icon square
	var icon_rect := TextureRect.new()
	icon_rect.texture = GarageStyle.make_icon(icon_kind, Color.WHITE, 22)
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	icon_rect.custom_minimum_size = Vector2(30, 30)
	var icon_badge := GarageStyle.wrap_angled(icon_rect, 8.0, Color(accent.r * 0.25, accent.g * 0.25, accent.b * 0.35, 0.95), accent, Color.TRANSPARENT, 6, 4)
	row.add_child(icon_badge)

	# Middle label + 5-segment glowing pip bar
	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.add_theme_constant_override("separation", 5)
	mid.add_child(_label(stat_name, 11, GarageStyle.TEXT_WHITE, true))
	var pip_row := HBoxContainer.new()
	pip_row.add_theme_constant_override("separation", 4)
	var pips: Array[ColorRect] = []
	for i in 5:
		var pip := ColorRect.new()
		pip.custom_minimum_size = Vector2(22, 8)
		pip.color = Color(0.18, 0.20, 0.34, 0.9)
		pip_row.add_child(pip)
		pips.append(pip)
	mid.add_child(pip_row)
	row.add_child(mid)

	# Right angled numeric readout pill
	var val_lbl := _label("—", 13, Color.WHITE, true)
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	val_lbl.custom_minimum_size = Vector2(74, 22)
	var val_pill := GarageStyle.wrap_angled(val_lbl, 8.0, Color(0.10, 0.12, 0.24, 0.96), accent, Color.TRANSPARENT, 8, 4)
	row.add_child(val_pill)

	stat_cards[stat_name] = {"pips": pips, "value": val_lbl, "accent": accent}
	return GarageStyle.wrap_angled(row, 12.0, GarageStyle.GLASS_BG, GarageStyle.GLASS_BORDER, accent, 12, 8)


func _build_bottom_dock() -> void:
	ShowroomTheme.build_unified_bottom_dock(
		overlay,
		"► PLAY",
		_open_single_player,
		[
			{"label": "HOME", "icon": GarageStyle.make_icon("home", Color.WHITE, 20), "accent": ShowroomStyle.CYAN_PRIMARY, "callback": _go_home},
			{"label": "CUSTOMIZE", "icon": GarageStyle.make_icon("gear", Color.WHITE, 20), "accent": ShowroomStyle.CYAN_GLOW, "callback": _toggle_customize_drawer},
			{"label": "LAN", "icon": load("res://assets/ui/icons/icon_network.svg"), "accent": ShowroomStyle.DOCK_TRIM_PURPLE, "callback": _open_multiplayer},
			{"label": "AWARDS", "icon": GarageStyle.make_icon("crown", ShowroomStyle.GOLD, 20), "accent": ShowroomStyle.GOLD, "callback": _open_achievements},
		]
	)


func _build_customize_drawer() -> void:
	var panel := PanelContainer.new()
	panel.name = "CustomDrawer"
	panel.position = Vector2(340, 140)
	panel.custom_minimum_size = Vector2(356.0, 0.0)
	panel.add_theme_stylebox_override("panel", ShowroomTheme.make_modal_panel_style(ShowroomStyle.SKY_CYAN))
	panel.visible = false
	overlay.add_child(panel)
	custom_drawer = panel

	var dv := VBoxContainer.new()
	dv.add_theme_constant_override("separation", 12)
	panel.add_child(dv)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	var title := _label("CUSTOMIZE CAR", 16, ShowroomStyle.SKY_CYAN, true)
	title.add_theme_font_override("font", ShowroomStyle.make_font(0.72, -0.08, 1))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var close_b := ShowroomTheme.make_modal_button("X", ShowroomStyle.SKY_CYAN, false)
	close_b.custom_minimum_size = Vector2(36.0, 32.0)
	close_b.size_flags_horizontal = Control.SIZE_SHRINK_END
	close_b.pressed.connect(_toggle_customize_drawer)
	header.add_child(close_b)
	dv.add_child(header)

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	dv.add_child(tabs)
	for tname in ["PAINT", "RIMS", "KIT", "EXTRAS"]:
		var b := ShowroomTheme.make_modal_button(tname, ShowroomStyle.SKY_CYAN, false)
		b.custom_minimum_size = Vector2(0.0, 32.0)
		b.pressed.connect(_set_tab.bind(tname))
		tabs.add_child(b)
		tab_buttons[tname] = b

	content_box = VBoxContainer.new()
	content_box.add_theme_constant_override("separation", 10)
	dv.add_child(content_box)
	_refresh_drawer()


func _build_overlays() -> void:
	# Clean, tightly sized dark-glass modal overlay (zero horizontal skew fighting child text)
	_feature_overlay = ColorRect.new()
	_feature_overlay.name = "FeatureModalOverlay"
	_feature_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_feature_overlay.color = Color(0.02, 0.015, 0.06, 0.78)
	_feature_overlay.visible = false
	overlay.add_child(_feature_overlay)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_feature_overlay.add_child(center)

	var card := PanelContainer.new()
	card.name = "ModalCard"
	card.custom_minimum_size = Vector2(540.0, 0.0)
	card.add_theme_stylebox_override("panel", ShowroomTheme.make_modal_panel_style(ShowroomStyle.SKY_CYAN))
	center.add_child(card)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	card.add_child(box)

	var fhead := HBoxContainer.new()
	fhead.add_theme_constant_override("separation", 12)
	_feature_title_lbl = _label("SHOWROOM", 18, ShowroomStyle.SKY_CYAN, true)
	_feature_title_lbl.add_theme_font_override("font", ShowroomStyle.make_font(0.72, -0.08, 1))
	_feature_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fhead.add_child(_feature_title_lbl)

	var fclose := ShowroomTheme.make_modal_button("CLOSE  [ESC]", ShowroomStyle.SKY_CYAN, false)
	fclose.custom_minimum_size = Vector2(118.0, 34.0)
	fclose.size_flags_horizontal = Control.SIZE_SHRINK_END
	fclose.pressed.connect(func() -> void: _feature_overlay.visible = false)
	fhead.add_child(fclose)
	box.add_child(fhead)

	var divider := ColorRect.new()
	divider.custom_minimum_size.y = 2.0
	divider.color = Color(0.22, 0.75, 0.96, 0.45)
	box.add_child(divider)

	_feature_content = VBoxContainer.new()
	_feature_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_feature_content.add_theme_constant_override("separation", 10)
	box.add_child(_feature_content)


func _glass_card(child: Control, accent: Color, pad_x: int = 16, pad_y: int = 10) -> PanelContainer:
	var pc := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = GarageStyle.GLASS_BG
	sb.border_color = GarageStyle.GLASS_BORDER
	sb.set_border_width_all(1)
	sb.border_width_left = 3
	sb.border_color = Color(accent.r, accent.g, accent.b, 0.72)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	pc.add_theme_stylebox_override("panel", sb)
	pc.add_child(child)
	return pc


func _top_divider() -> ColorRect:
	var d := ColorRect.new()
	d.custom_minimum_size = Vector2(1.0, 22.0)
	d.color = Color(0.824, 0.784, 1.0, 0.25)
	d.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return d


func _icon_button(icon_kind: String, col: Color, tip: String, fn: Callable) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(34, 30)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.tooltip_text = tip
	b.icon = GarageStyle.make_icon(icon_kind, col, 20)
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0, 0, 0, 0)
	normal.set_corner_radius_all(6)
	var hover := StyleBoxFlat.new()
	hover.bg_color = Color(0.22, 0.74, 0.97, 0.22)
	hover.set_corner_radius_all(6)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", hover)
	b.pressed.connect(fn)
	return b


func _label(text: String, sz: int, color: Color, bold_italic: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", color)
	if bold_italic:
		l.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.65))
		l.add_theme_constant_override("shadow_offset_x", 1)
		l.add_theme_constant_override("shadow_offset_y", 1)
	return l


func _toggle_customize_drawer() -> void:
	drawer_open = not drawer_open
	if custom_drawer:
		custom_drawer.visible = drawer_open


func _set_tab(tname: String) -> void:
	tab = tname
	_refresh_drawer()


func _clear_box(target: Node) -> void:
	for child in target.get_children():
		child.queue_free()


func _refresh_drawer() -> void:
	if content_box == null:
		return
	_clear_box(content_box)
	match tab:
		"PAINT":
			content_box.add_child(_label("BODY COLOR", 10, GarageStyle.TEXT_MUTED, true))
			content_box.add_child(_swatches(PAINTS, paint, _set_paint))
			content_box.add_child(_label("FINISH", 10, GarageStyle.TEXT_MUTED, true))
			content_box.add_child(_choices(["GLOSS", "METALLIC", "MATTE"], finish, _set_finish))
		"RIMS":
			content_box.add_child(_label("RIM STYLE", 10, GarageStyle.TEXT_MUTED, true))
			content_box.add_child(_choices(RIMS, rim, _set_rim))
			content_box.add_child(_label("RIM COLOR", 10, GarageStyle.TEXT_MUTED, true))
			content_box.add_child(_swatches(RIM_COLORS, rim_color, _set_rim_color))
		"KIT":
			content_box.add_child(_label("AERO PACKAGE", 10, GarageStyle.TEXT_MUTED, true))
			content_box.add_child(_choices(KITS, kit, _set_kit))
		"EXTRAS":
			content_box.add_child(_label("WINDOW TINT", 10, GarageStyle.TEXT_MUTED, true))
			var slider := HSlider.new()
			slider.min_value = 0.0
			slider.max_value = 0.75
			slider.step = 0.05
			slider.value = tint
			slider.value_changed.connect(_set_tint)
			content_box.add_child(slider)
			content_box.add_child(_label("CALIPER COLOR", 10, GarageStyle.TEXT_MUTED, true))
			content_box.add_child(_swatches(CALIPER_COLORS, caliper, _set_caliper))
			var glow_btn := ShowroomTheme.make_modal_button("UNDERGLOW  •  ON" if glow_on else "UNDERGLOW  •  OFF", ShowroomStyle.SKY_CYAN, glow_on)
			glow_btn.custom_minimum_size.y = 34.0
			glow_btn.pressed.connect(_toggle_glow)
			content_box.add_child(glow_btn)
			content_box.add_child(_swatches(PAINTS, glow_color, _set_glow_color))
	for key in tab_buttons:
		var tb := tab_buttons[key] as Button
		var active_tab: bool = (String(key) == tab)
		var norm := ShowroomStyle.make_flat_style(
			ShowroomStyle.SKY_CYAN if active_tab else Color(0.11, 0.10, 0.24, 0.92),
			ShowroomStyle.SKY_CYAN if active_tab else Color(0.35, 0.72, 0.95, 0.55),
			2 if active_tab else 1, 8, 6.0, 6.0
		)
		var hov := ShowroomStyle.make_flat_style(
			ShowroomStyle.SKY_CYAN.lightened(0.12) if active_tab else Color(0.17, 0.16, 0.36, 0.98),
			ShowroomStyle.SKY_CYAN, 2, 8, 6.0, 6.0
		)
		ShowroomStyle.apply_button_states(tb, norm, hov, hov)
		tb.add_theme_color_override("font_color", Color("#0F172A") if active_tab else Color.WHITE)
		tb.add_theme_color_override("font_hover_color", Color("#0F172A") if active_tab else Color.WHITE)


func _choices(values: Array, active: int, fn: Callable) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	for start in range(0, values.size(), 2):
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		for i in range(start, mini(start + 2, values.size())):
			var b := ShowroomTheme.make_modal_button(String(values[i]), ShowroomStyle.SKY_CYAN, i == active)
			b.custom_minimum_size.y = 34.0
			b.pressed.connect(fn.bind(i))
			row.add_child(b)
		box.add_child(row)
	return box


func _swatches(colors: Array, active: int, fn: Callable) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	for i in colors.size():
		var b := Button.new()
		b.custom_minimum_size = Vector2(32, 32)
		b.focus_mode = Control.FOCUS_NONE
		var sb := StyleBoxFlat.new()
		sb.bg_color = colors[i]
		sb.border_color = Color.WHITE if i == active else Color("#71809A")
		sb.set_border_width_all(3 if i == active else 1)
		sb.set_corner_radius_all(16)
		b.add_theme_stylebox_override("normal", sb)
		b.add_theme_stylebox_override("hover", sb)
		b.add_theme_stylebox_override("pressed", sb)
		b.pressed.connect(fn.bind(i))
		row.add_child(b)
	return row


func _select_car(index: int) -> void:
	selected = posmod(index, 4)
	GameManager.select_vehicle(selected)
	if _stage != null:
		var cfg := _stage.show_car(selected, ProfileManager.profile)
		if cfg != null:
			title_label.text = cfg.display_name
			class_label.text = "STREET LINE  •  %s" % cfg.vehicle_class
			_update_specs(cfg)
	_update_pills()
	_persist("garage_vehicle", selected)


func _update_specs(cfg: VehicleConfiguration) -> void:
	var handling_pct := roundi(clampf(cfg.grip_lateral / 14.0, 0.1, 1.0) * 100.0)
	var data := {
		"SPEED": [cfg.max_speed_kmh, 330.0, "%d KM/H" % roundi(cfg.max_speed_kmh)],
		"ACCELERATION": [cfg.acceleration, 24.0, "%.1f" % cfg.acceleration],
		"HANDLING": [cfg.grip_lateral, 14.0, "%d%%" % handling_pct],
	}
	for sname in data:
		if not stat_cards.has(sname):
			continue
		var row: Dictionary = stat_cards[sname]
		var fraction := clampf(float(data[sname][0]) / float(data[sname][1]), 0.1, 1.0)
		var lit_count := clampi(roundi(fraction * 5.0), 1, 5)
		var pips: Array = row["pips"]
		var accent: Color = row["accent"]
		for i in pips.size():
			(pips[i] as ColorRect).color = accent if i < lit_count else Color(0.18, 0.20, 0.34, 0.9)
		(row["value"] as Label).text = String(data[sname][2])


func _update_pills() -> void:
	for i in car_buttons.size():
		var b := car_buttons[i] as GarageStyle.AngledButton
		b.is_accent = (i == selected)
		b.refresh_visual()


func _apply_customization() -> void:
	if _stage == null or _stage.car_root == null:
		return
	var body_color: Color = PAINTS[posmod(paint, PAINTS.size())]
	var rim_tint: Color = RIM_COLORS[posmod(rim_color, RIM_COLORS.size())]
	var cal_color: Color = CALIPER_COLORS[posmod(caliper, CALIPER_COLORS.size())]
	VehicleCustomizer.apply_customization(_stage.car_root, body_color, finish, rim, rim_tint, kit, tint, cal_color)
	if _stage.glow:
		_stage.glow.visible = glow_on
		_stage.glow.light_color = PAINTS[posmod(glow_color, PAINTS.size())]
		_stage.glow.light_energy = 1.4 if glow_on else 0.0


func _refresh_currency() -> void:
	if coin_label == null:
		return
	var coins := int(ProfileManager.profile.get("coins", 0))
	coin_label.text = _format_int(coins)


func _refresh_daily_status() -> void:
	if daily_status_label == null:
		return
	if not ProfileManager.has_claimed_daily():
		daily_status_label.text = "DAILY REWARD READY TO CLAIM!"
	else:
		daily_status_label.text = "UPGRADES & PAINTS AVAILABLE"


func _format_int(v: int) -> String:
	var s := str(v)
	var out := ""
	var cnt := 0
	for i in range(s.length() - 1, -1, -1):
		if cnt > 0 and cnt % 3 == 0:
			out = "," + out
		out = s[i] + out
		cnt += 1
	return out


func _open_single_player() -> void:
	if _mode_overlay == null:
		_mode_overlay = MODE_SELECTOR_SCENE.instantiate() as Control
		_mode_overlay.connect("closed", func() -> void: _mode_overlay.visible = false)
		overlay.add_child(_mode_overlay)
	if _mode_overlay.has_method("open_overlay"):
		_mode_overlay.call("open_overlay")


func _open_multiplayer() -> void:
	if _lan_overlay == null:
		_lan_overlay = LAN_LOBBY_SCENE.instantiate() as Control
		_lan_overlay.connect("closed", func() -> void: _lan_overlay.visible = false)
		overlay.add_child(_lan_overlay)
	if _lan_overlay.has_method("open_overlay"):
		_lan_overlay.call("open_overlay")


func _open_achievements() -> void:
	if _achievements_overlay == null:
		_achievements_overlay = ACHIEVEMENTS_SCENE.instantiate() as Control
		_achievements_overlay.connect("closed", func() -> void: _achievements_overlay.visible = false)
		overlay.add_child(_achievements_overlay)
	if _achievements_overlay.has_method("open_overlay"):
		_achievements_overlay.call("open_overlay")


func _open_settings() -> void:
	if _settings_overlay == null:
		_settings_overlay = SETTINGS_SCENE.instantiate() as Control
		_settings_overlay.connect("closed", func() -> void: _settings_overlay.visible = false)
		overlay.add_child(_settings_overlay)
	if _settings_overlay.has_method("open_overlay"):
		_settings_overlay.call("open_overlay")


func _go_home() -> void:
	SceneManager.change_scene("res://scenes/menus/MainMenu.tscn")


func _open_leaderboard() -> void:
	_feature_title_lbl.text = "PERSONAL BESTS"
	_clear_box(_feature_content)
	var records: Dictionary = ProfileManager.profile.get("personal_bests", {})
	var rows: Array = records.values()
	if rows.is_empty():
		_feature_content.add_child(_label("Finish races to record your best times and drift scores.", 13, GarageStyle.TEXT_MUTED))
	else:
		for row: Dictionary in rows.slice(0, 10):
			var val := "%d PTS" % int(row.get("score", 0)) if String(row.get("mode", "")) == "DRIFT" else "%.2f SEC" % float(row.get("time", 0.0))
			_feature_content.add_child(_label("%s  •  %s  •  %s" % [String(row.get("mode", "")), String(row.get("track", "")).to_upper(), val], 13, GarageStyle.TEXT_WHITE))
	_feature_overlay.visible = true


func _open_daily_shop() -> void:
	_feature_title_lbl.text = "DAILY REWARD & GARAGE SHOP"
	_clear_box(_feature_content)
	var can_claim := not ProfileManager.has_claimed_daily()
	var streak := int(ProfileManager.profile.get("daily_streak", 0))
	var streak_lbl := _label("DAILY STREAK DAY %d  •  +500–1,200 COINS + 5 GEMS" % (streak + 1), 13, ShowroomStyle.TEXT_SECONDARY)
	streak_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_feature_content.add_child(streak_lbl)

	var claim_btn := ShowroomTheme.make_modal_button(
		"CLAIM DAILY REWARD" if can_claim else "DAILY REWARD CLAIMED TODAY",
		ShowroomStyle.GOLD,
		can_claim
	)
	claim_btn.disabled = not can_claim
	claim_btn.pressed.connect(func() -> void:
		ProfileManager.claim_daily_reward()
		_refresh_currency()
		_refresh_daily_status()
		_open_daily_shop()
	)
	_feature_content.add_child(claim_btn)

	var upg_hdr := _label("PERFORMANCE UPGRADES", 13, ShowroomStyle.SKY_CYAN, true)
	_feature_content.add_child(upg_hdr)

	var tune_btn := ShowroomTheme.make_modal_button("STREET TUNE  •  5,000 COINS", ShowroomStyle.SKY_CYAN, false)
	tune_btn.pressed.connect(func() -> void:
		ProfileManager.buy_upgrade("street_tune", 5000)
		_refresh_currency()
		_open_daily_shop()
	)
	_feature_content.add_child(tune_btn)

	var tire_btn := ShowroomTheme.make_modal_button("TIRE COMPOUND  •  3 TOKENS", ShowroomStyle.DOCK_TRIM_PURPLE, false)
	tire_btn.pressed.connect(func() -> void:
		ProfileManager.buy_upgrade("tire_compound", 3, "tokens")
		_refresh_currency()
		_open_daily_shop()
	)
	_feature_content.add_child(tire_btn)
	_feature_overlay.visible = true


func _set_paint(i: int) -> void:
	paint = i
	_apply_customization()
	_persist("garage_paint", i)
	_refresh_drawer()


func _set_finish(i: int) -> void:
	finish = i
	_apply_customization()
	_persist("garage_finish_index", i)
	_refresh_drawer()


func _set_rim(i: int) -> void:
	rim = i
	_apply_customization()
	_persist("garage_rim_style", i)
	_refresh_drawer()


func _set_rim_color(i: int) -> void:
	rim_color = i
	_apply_customization()
	_persist("garage_rim_color", i)
	_refresh_drawer()


func _set_kit(i: int) -> void:
	kit = i
	_apply_customization()
	_persist("garage_kit", i)
	_refresh_drawer()


func _set_tint(v: float) -> void:
	tint = v
	_apply_customization()
	_persist("garage_tint", v)


func _set_caliper(i: int) -> void:
	caliper = i
	_apply_customization()
	_persist("garage_caliper_index", i)
	_refresh_drawer()


func _toggle_glow() -> void:
	glow_on = not glow_on
	_apply_customization()
	_persist("garage_underglow", glow_on)
	_refresh_drawer()


func _set_glow_color(i: int) -> void:
	glow_color = i
	_apply_customization()
	_persist("garage_underglow_color", i)
	_refresh_drawer()


func _persist(key: String, value: Variant) -> void:
	ProfileManager.profile[key] = value
	ProfileManager.save_profile()


func _preview() -> void:
	AudioManager.play_engine_preview(["corvette", "ferrari", "civic", "porsche"][selected], 3.3)


func _has_modal_open() -> bool:
	return (
		(_mode_overlay != null and _mode_overlay.visible)
		or (_lan_overlay != null and _lan_overlay.visible)
		or (_achievements_overlay != null and _achievements_overlay.visible)
		or (_settings_overlay != null and _settings_overlay.visible)
		or (_feature_overlay != null and _feature_overlay.visible)
	)


func _process(delta: float) -> void:
	if not orbit_drag and not drawer_open and not _has_modal_open():
		yaw += delta * 0.06
	if _stage != null:
		var t := 1.0 - exp(-6.0 * delta)
		_cam_yaw = lerpf(_cam_yaw, yaw, t)
		_cam_pitch = lerpf(_cam_pitch, pitch, t)
		_cam_zoom = lerpf(_cam_zoom, zoom_distance, t)
		_stage.set_camera_orbit(_cam_yaw, _cam_pitch, _cam_zoom, 44.0, 0.62)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if _feature_overlay != null and _feature_overlay.visible:
			_feature_overlay.visible = false
			get_viewport().set_input_as_handled()
			return
		if _mode_overlay != null and _mode_overlay.visible:
			_mode_overlay.visible = false
			get_viewport().set_input_as_handled()
			return
		if _lan_overlay != null and _lan_overlay.visible:
			_lan_overlay.visible = false
			get_viewport().set_input_as_handled()
			return
		if _achievements_overlay != null and _achievements_overlay.visible:
			_achievements_overlay.visible = false
			get_viewport().set_input_as_handled()
			return
		if _settings_overlay != null and _settings_overlay.visible:
			_settings_overlay.visible = false
			get_viewport().set_input_as_handled()
			return
		if drawer_open:
			_toggle_customize_drawer()
			get_viewport().set_input_as_handled()
			return
		_go_home()
		return

	if _has_modal_open():
		return

	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			var p: Vector2 = event.position
			var sz := get_viewport_rect().size
			var in_center := p.x > 315.0 and p.x < sz.x - 350.0 and p.y > 70.0 and p.y < sz.y - 90.0
			orbit_drag = event.pressed and in_center
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom_distance = clampf(zoom_distance - 0.45, 4.4, 9.2)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom_distance = clampf(zoom_distance + 0.45, 4.4, 9.2)
	elif event is InputEventMouseMotion and orbit_drag:
		yaw -= event.relative.x * 0.007
		pitch = clampf(pitch + event.relative.y * 0.004, 0.06, 0.65)
	elif event is InputEventScreenDrag:
		yaw -= event.relative.x * 0.007
		pitch = clampf(pitch + event.relative.y * 0.004, 0.06, 0.65)
