extends RefCounted
class_name ShowroomTheme

## Shared UI theme & dock/modal builders unifying MainMenu.tscn and Garage.tscn.

const ShowroomStyle := preload("res://scripts/ui/ShowroomStyle.gd")
const ShowroomChrome := preload("res://scripts/ui/ShowroomChrome.gd")


static func make_dock_tab_button(label_text: String, icon_tex: Texture2D = null, accent: Color = ShowroomStyle.CYAN_PRIMARY) -> Button:
	var btn := Button.new()
	btn.text = ""
	btn.flat = true
	btn.focus_mode = Control.FOCUS_ALL
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var empty := ShowroomStyle.make_empty_style()
	ShowroomStyle.apply_uniform_button_style(btn, empty)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(center)

	var hbox := HBoxContainer.new()
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.add_theme_constant_override("separation", 8)
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(hbox)

	var icon_rect: TextureRect = null
	if icon_tex != null:
		icon_rect = TextureRect.new()
		icon_rect.texture = icon_tex
		icon_rect.custom_minimum_size = Vector2(20.0, 20.0)
		icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon_rect.modulate = ShowroomStyle.TEXT_SECONDARY
		icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hbox.add_child(icon_rect)

	var lbl := Label.new()
	lbl.text = label_text
	lbl.add_theme_font_override("font", ShowroomStyle.make_font(0.62, -0.10, 1))
	lbl.add_theme_font_size_override("font_size", 15)
	lbl.add_theme_color_override("font_color", ShowroomStyle.TEXT_SECONDARY)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(lbl)

	btn.mouse_entered.connect(func() -> void:
		lbl.add_theme_color_override("font_color", Color.WHITE)
		if icon_rect != null:
			icon_rect.modulate = accent
	)
	btn.mouse_exited.connect(func() -> void:
		lbl.add_theme_color_override("font_color", ShowroomStyle.TEXT_SECONDARY)
		if icon_rect != null:
			icon_rect.modulate = ShowroomStyle.TEXT_SECONDARY
	)
	return btn


static func build_unified_bottom_dock(
	parent: Control,
	cta_text: String,
	cta_callback: Callable,
	tabs: Array[Dictionary]
) -> Dictionary:
	var dock := Control.new()
	dock.name = "UnifiedBottomDock"
	dock.anchor_left = 0.0
	dock.anchor_right = 1.0
	dock.anchor_top = 1.0
	dock.anchor_bottom = 1.0
	dock.offset_left = 0.0
	dock.offset_right = 0.0
	dock.offset_top = -92.0
	dock.offset_bottom = 0.0
	dock.mouse_filter = Control.MOUSE_FILTER_PASS
	parent.add_child(dock)

	var chrome := ShowroomChrome.new()
	chrome.name = "DockChrome"
	chrome.shape_kind = ShowroomChrome.ShapeKind.BOTTOM_DOCK
	chrome.fill_top = ShowroomStyle.DOCK_TOP
	chrome.fill_bottom = ShowroomStyle.DOCK_BOTTOM
	chrome.accent_color = ShowroomStyle.CYAN_PRIMARY
	chrome.secondary_accent = ShowroomStyle.DOCK_TRIM_PURPLE
	chrome.notch_ratio = 0.28
	chrome.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dock.add_child(chrome)

	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 18.0
	row.offset_right = -24.0
	row.offset_top = 6.0
	row.offset_bottom = -4.0
	row.add_theme_constant_override("separation", 12)
	dock.add_child(row)

	var cta_btn := Button.new()
	cta_btn.name = "PrimaryCtaButton"
	cta_btn.text = cta_text
	cta_btn.flat = true
	cta_btn.focus_mode = Control.FOCUS_ALL
	cta_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	cta_btn.custom_minimum_size = Vector2(300.0, 0.0)
	cta_btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cta_btn.add_theme_font_override("font", ShowroomStyle.make_font(0.78, -0.14, 2))
	cta_btn.add_theme_font_size_override("font_size", 28)
	cta_btn.add_theme_color_override("font_color", Color.WHITE)
	cta_btn.add_theme_color_override("font_hover_color", ShowroomStyle.CYAN_GLOW)
	cta_btn.add_theme_color_override("font_pressed_color", ShowroomStyle.GOLD)
	ShowroomStyle.apply_uniform_button_style(cta_btn, ShowroomStyle.make_empty_style())
	cta_btn.mouse_entered.connect(func() -> void: chrome.set_hover_amount(1.0))
	cta_btn.mouse_exited.connect(func() -> void: chrome.set_hover_amount(0.0))
	if cta_callback.is_valid():
		cta_btn.pressed.connect(cta_callback)
	row.add_child(cta_btn)

	var tab_box := HBoxContainer.new()
	tab_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tab_box.offset_top = 12.0
	tab_box.add_theme_constant_override("separation", 8)
	row.add_child(tab_box)

	var tab_buttons: Array[Button] = []
	for t in tabs:
		var tbtn := make_dock_tab_button(
			String(t.get("label", "TAB")),
			t.get("icon", null) as Texture2D,
			t.get("accent", ShowroomStyle.CYAN_PRIMARY)
		)
		var cb: Variant = t.get("callback", Callable())
		if cb is Callable and (cb as Callable).is_valid():
			tbtn.pressed.connect(cb as Callable)
		tab_box.add_child(tbtn)
		tab_buttons.append(tbtn)

	return {
		"dock": dock,
		"chrome": chrome,
		"cta": cta_btn,
		"tabs": tab_buttons,
	}


static func make_modal_panel_style(accent: Color = ShowroomStyle.SKY_CYAN) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.055, 0.047, 0.125, 0.96)
	style.border_color = Color(accent.r, accent.g, accent.b, 0.72)
	style.set_border_width_all(2)
	style.border_width_top = 3
	style.set_corner_radius_all(12)
	style.shadow_color = Color(0.02, 0.01, 0.08, 0.72)
	style.shadow_size = 22
	style.content_margin_left = 26.0
	style.content_margin_right = 26.0
	style.content_margin_top = 24.0
	style.content_margin_bottom = 24.0
	return style


static func make_modal_button(label_text: String, accent: Color = ShowroomStyle.SKY_CYAN, highlighted: bool = false) -> Button:
	var btn := Button.new()
	btn.text = label_text
	btn.focus_mode = Control.FOCUS_ALL
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.custom_minimum_size = Vector2(0.0, 40.0)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.clip_text = true
	btn.add_theme_font_override("font", ShowroomStyle.make_font(0.58, -0.08, 1))
	btn.add_theme_font_size_override("font_size", 13)
	btn.add_theme_color_override("font_color", Color("#0F172A") if highlighted else Color.WHITE)
	btn.add_theme_color_override("font_hover_color", Color("#0F172A") if highlighted else Color.WHITE)
	btn.add_theme_color_override("font_disabled_color", Color(0.65, 0.70, 0.82, 0.65))

	var normal_bg := accent if highlighted else Color(0.11, 0.10, 0.24, 0.92)
	var hover_bg := accent.lightened(0.12) if highlighted else Color(0.17, 0.16, 0.36, 0.98)
	var normal := ShowroomStyle.make_flat_style(normal_bg, Color(accent.r, accent.g, accent.b, 0.85), 1, 8, 16.0, 8.0)
	var hover := ShowroomStyle.make_flat_style(hover_bg, accent, 2, 8, 16.0, 8.0)
	var disabled := ShowroomStyle.make_flat_style(Color(0.09, 0.09, 0.18, 0.72), Color(0.45, 0.50, 0.65, 0.35), 1, 8, 16.0, 8.0)
	ShowroomStyle.apply_button_states(btn, normal, hover, hover, disabled)
	return btn
