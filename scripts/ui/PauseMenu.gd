extends Control
class_name PauseMenu

## Sleek esports showroom Pause Menu overlay matching MainMenu, SettingsOverlay,
## and the floating radial speedometer. Owns the Esc / pause layer cleanly.

signal resumed
signal restart_requested
signal main_menu_requested

const OPEN_DURATION := 0.18
const CLOSE_DURATION := 0.14
const SLIDE_OFFSET_Y := 14.0
const BUTTON_SHIFT_X := 7.0
const CHAMFER_PX := 16.0
const BUTTON_SLANT_PX := 10.0

const ICON_RESUME_PATH := "res://assets/ui/icons/icon_play.svg"
const ICON_RESTART_PATH := "res://assets/ui/icons/icon_restart.svg"
const ICON_SETTINGS_PATH := "res://assets/ui/icons/icon_settings_gear.svg"
const ICON_HOME_PATH := "res://assets/ui/icons/icon_home.svg"

const COLOR_CYAN := Color("#38BDF8")
const COLOR_VIOLET := Color("#A855F7")
const COLOR_PANEL_TOP := Color(0.063, 0.051, 0.133, 0.90)     # ~rgba(16, 13, 34, 0.90)
const COLOR_PANEL_BOTTOM := Color(0.043, 0.035, 0.098, 0.94)  # ~rgba(11, 9, 25, 0.94)
const COLOR_BORDER := Color(0.824, 0.784, 1.0, 0.35)          # rgba(210, 200, 255, 0.35)
const COLOR_TEXT := Color("#FFFFFF")
const COLOR_TEXT_MUTED := Color(0.796, 0.835, 0.882, 0.52)

@onready var backdrop: Control = %Backdrop
@onready var panel_anchor: Control = %PanelAnchor
@onready var panel_chrome: Control = %PanelChrome
@onready var title_label: Label = %TitleLabel
@onready var header_accent: Control = %HeaderAccent
@onready var resume_button: Button = %ResumeButton
@onready var restart_button: Button = %RestartButton
@onready var settings_button: Button = %SettingsButton
@onready var main_menu_button: Button = %MainMenuButton
@onready var footer_label: Label = %FooterLabel
@onready var settings_overlay: Control = %SettingsOverlay

var _is_open: bool = false
var _is_closing: bool = false
var _previous_mouse_mode: Input.MouseMode = Input.MOUSE_MODE_VISIBLE
var _state_tween: Tween
var _vignette_tex: GradientTexture2D
var _button_entries: Array[Dictionary] = []
var _buttons: Array[Button] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP

	_build_backdrop_texture()
	_apply_typography()
	_configure_buttons()
	_configure_settings_overlay()

	backdrop.draw.connect(_draw_backdrop)
	panel_chrome.draw.connect(_draw_panel_chrome)
	header_accent.draw.connect(_draw_header_accent)
	panel_anchor.resized.connect(_update_panel_pivot)

	if has_node("/root/InputManager"):
		var input_manager: Node = get_node("/root/InputManager")
		if input_manager.has_signal("pause_requested"):
			input_manager.pause_requested.connect(_on_pause_requested)


func is_paused_open() -> bool:
	return _is_open


func open_pause() -> void:
	if _is_open and not _is_closing:
		return
	var rc := get_tree().current_scene.get_node_or_null("RaceController") if get_tree().current_scene != null else null
	if rc != null and bool(rc.get("finished")):
		return
	_kill_state_tween()

	_is_open = true
	_is_closing = false
	_previous_mouse_mode = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	var is_lan_live := has_node("/root/RaceConfig") and has_node("/root/LanManager") and RaceConfig.is_multiplayer and LanManager.is_connected_session
	if not is_lan_live:
		get_tree().paused = true
	else:
		var pv := get_tree().current_scene.find_child("PlayerVehicle", true, false)
		if pv != null:
			pv.set("race_locked", true)
	if has_node("/root/GameManager"):
		GameManager.set_state(GameManager.GameState.PAUSED)
	if has_node("/root/AudioManager"):
		AudioManager.play_ui_swoosh()

	visible = true
	panel_anchor.visible = true
	if settings_overlay != null:
		settings_overlay.visible = false

	backdrop.modulate.a = 0.0
	panel_anchor.modulate.a = 0.0
	panel_anchor.scale = Vector2(0.94, 0.94)
	panel_anchor.position = Vector2(0.0, SLIDE_OFFSET_Y)
	_update_panel_pivot()
	backdrop.queue_redraw()
	panel_chrome.queue_redraw()
	header_accent.queue_redraw()

	_state_tween = create_tween()
	_state_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_state_tween.set_parallel(true)
	_state_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_state_tween.tween_property(backdrop, "modulate:a", 1.0, OPEN_DURATION)
	_state_tween.tween_property(panel_anchor, "modulate:a", 1.0, OPEN_DURATION)
	_state_tween.tween_property(panel_anchor, "scale", Vector2.ONE, OPEN_DURATION)
	_state_tween.tween_property(panel_anchor, "position:y", 0.0, OPEN_DURATION)

	_reset_button_highlights()
	resume_button.call_deferred("grab_focus")


func close_pause(unpause_tree: bool = true) -> void:
	if not _is_open or _is_closing:
		return
	_kill_state_tween()
	_is_closing = true

	if settings_overlay != null and settings_overlay.visible:
		settings_overlay.visible = false

	_state_tween = create_tween()
	_state_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_state_tween.set_parallel(true)
	_state_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_state_tween.tween_property(backdrop, "modulate:a", 0.0, CLOSE_DURATION)
	_state_tween.tween_property(panel_anchor, "modulate:a", 0.0, CLOSE_DURATION)
	_state_tween.tween_property(panel_anchor, "scale", Vector2(0.95, 0.95), CLOSE_DURATION)
	_state_tween.tween_property(panel_anchor, "position:y", SLIDE_OFFSET_Y * 0.75, CLOSE_DURATION)
	_state_tween.finished.connect(_finish_close.bind(unpause_tree))


func _finish_close(unpause_tree: bool) -> void:
	_is_open = false
	_is_closing = false
	visible = false
	panel_anchor.visible = true
	panel_anchor.position = Vector2.ZERO
	panel_anchor.scale = Vector2.ONE
	panel_anchor.modulate.a = 1.0

	if unpause_tree:
		get_tree().paused = false
		Input.mouse_mode = _previous_mouse_mode
		var pv := get_tree().current_scene.find_child("PlayerVehicle", true, false)
		if pv != null and has_node("/root/RaceConfig"):
			var rc := get_tree().current_scene.get_node_or_null("RaceController")
			if rc == null or String(rc.get("phase")) == "RACING":
				pv.set("race_locked", false)
		if has_node("/root/GameManager"):
			GameManager.set_state(GameManager.GameState.RACING)
		resumed.emit()


func _force_unpause_immediately() -> void:
	_kill_state_tween()
	_is_open = false
	_is_closing = false
	visible = false
	if settings_overlay != null:
		settings_overlay.visible = false
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _kill_state_tween() -> void:
	if _state_tween != null and _state_tween.is_valid():
		_state_tween.kill()
		_state_tween = null


func _on_pause_requested() -> void:
	if settings_overlay != null and settings_overlay.visible:
		# Close ONLY SettingsOverlay and return focus to SETTINGS; never unpause here.
		settings_overlay.call("close_overlay")
		return
	if _is_open and not _is_closing:
		close_pause(true)
	else:
		open_pause()


func _unhandled_input(event: InputEvent) -> void:
	if not _is_open or _is_closing:
		return
	if not event.is_action_pressed(&"ui_cancel"):
		return
	if settings_overlay != null and settings_overlay.visible:
		settings_overlay.call("close_overlay")
	else:
		close_pause(true)
	get_viewport().set_input_as_handled()


func _update_panel_pivot() -> void:
	panel_anchor.pivot_offset = panel_anchor.size * 0.5


func _build_backdrop_texture() -> void:
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.58, 0.88, 1.0])
	grad.colors = PackedColorArray([
		Color(0.039, 0.031, 0.094, 0.62),  # soft center so car stays visible
		Color(0.047, 0.031, 0.118, 0.74),
		Color(0.086, 0.035, 0.180, 0.82),  # richer deep violet toward edges
		Color(0.063, 0.027, 0.137, 0.86),
	])
	_vignette_tex = GradientTexture2D.new()
	_vignette_tex.gradient = grad
	_vignette_tex.width = 512
	_vignette_tex.height = 512
	_vignette_tex.fill = GradientTexture2D.FILL_RADIAL
	_vignette_tex.fill_from = Vector2(0.5, 0.5)
	_vignette_tex.fill_to = Vector2(1.0, 0.5)


func _draw_backdrop() -> void:
	var s := backdrop.size
	if s.x <= 2.0 or s.y <= 2.0:
		return
	if _vignette_tex != null:
		backdrop.draw_texture_rect(_vignette_tex, Rect2(Vector2.ZERO, s), false)
	# Subtle centered icy-cyan/violet ambient aura behind the floating glass panel.
	var center := s * 0.5
	var max_r := minf(s.x, s.y) * 0.42
	for i in range(6, 0, -1):
		var t := float(i) / 6.0
		var col := COLOR_VIOLET.lerp(COLOR_CYAN, 1.0 - t)
		col.a = pow(1.0 - t, 2.2) * 0.055
		backdrop.draw_circle(center, max_r * t, col)


func _draw_panel_chrome() -> void:
	var s := panel_chrome.size
	var w := s.x
	var h := s.y
	if w <= 16.0 or h <= 16.0:
		return

	var c := CHAMFER_PX
	var poly := PackedVector2Array([
		Vector2(0.0, 0.0),
		Vector2(w - c, 0.0),
		Vector2(w, c),
		Vector2(w, h),
		Vector2(c, h),
		Vector2(0.0, h - c),
	])

	# Soft outer shadow halo around the glass card.
	var shadow_poly := PackedVector2Array()
	for pt in poly:
		shadow_poly.append(pt + Vector2(0.0, 10.0))
	panel_chrome.draw_colored_polygon(shadow_poly, Color(0.015, 0.008, 0.045, 0.48))

	# Obsidian-indigo translucent vertical gradient fill.
	var v_cols := PackedColorArray([
		COLOR_PANEL_TOP, COLOR_PANEL_TOP, COLOR_PANEL_TOP.lerp(COLOR_PANEL_BOTTOM, 0.14),
		COLOR_PANEL_BOTTOM, COLOR_PANEL_BOTTOM, COLOR_PANEL_BOTTOM.lerp(COLOR_PANEL_TOP, 0.14),
	])
	panel_chrome.draw_polygon(poly, v_cols)

	# Subtle top inner sheen.
	panel_chrome.draw_line(Vector2(1.0, 3.5), Vector2(w - c - 2.0, 3.5), Color(0.92, 0.90, 1.0, 0.10), 1.0, true)

	# Crisp thin silver-lavender perimeter border.
	var closed := PackedVector2Array([poly[0], poly[1], poly[2], poly[3], poly[4], poly[5], poly[0]])
	panel_chrome.draw_polyline(closed, COLOR_BORDER, 1.35, true)

	# Top-edge icy-cyan -> electric-violet gradient accent stripe with soft glow.
	var segs := 28
	var stripe_pts := PackedVector2Array()
	var stripe_cols := PackedColorArray()
	var glow_cols := PackedColorArray()
	for i in segs + 1:
		var t := float(i) / float(segs)
		var x := lerpf(0.0, w - c, t)
		stripe_pts.append(Vector2(x, 1.2))
		var col := COLOR_CYAN.lerp(COLOR_VIOLET, t)
		stripe_cols.append(col)
		glow_cols.append(Color(col.r, col.g, col.b, 0.28))
	panel_chrome.draw_polyline_colors(stripe_pts, glow_cols, 7.0, true)
	panel_chrome.draw_polyline_colors(stripe_pts, stripe_cols, 2.6, true)

	# Small diagonal chamfer corner highlight on top-right.
	panel_chrome.draw_line(Vector2(w - c, 0.8), Vector2(w - 0.8, c), COLOR_VIOLET.lightened(0.25), 2.0, true)

	# Minimal bottom-left chamfer accent tick.
	panel_chrome.draw_line(Vector2(0.8, h - c), Vector2(c, h - 0.8), Color(COLOR_CYAN.r, COLOR_CYAN.g, COLOR_CYAN.b, 0.65), 1.8, true)


func _draw_header_accent() -> void:
	var s := header_accent.size
	if s.x <= 4.0:
		return
	var y := s.y * 0.5
	var segs := 20
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	var glow_cols := PackedColorArray()
	for i in segs + 1:
		var t := float(i) / float(segs)
		var x := lerpf(0.0, s.x, t)
		pts.append(Vector2(x, y))
		var col := COLOR_CYAN.lerp(COLOR_VIOLET, t)
		var edge_fade := sin(t * PI)
		cols.append(Color(col.r, col.g, col.b, 0.35 + 0.65 * edge_fade))
		glow_cols.append(Color(col.r, col.g, col.b, 0.26 * edge_fade))
	header_accent.draw_polyline_colors(pts, glow_cols, 6.0, true)
	header_accent.draw_polyline_colors(pts, cols, 2.0, true)


func _apply_typography() -> void:
	var title_font := ShowroomStyle.make_font(0.82, ShowroomStyle.ITALIC_SKEW_HERO, 5)
	title_label.add_theme_font_override("font", title_font)
	title_label.add_theme_color_override("font_color", COLOR_TEXT)
	ShowroomStyle.style_label_shadow(title_label, Vector2i(0, 3), 6)

	var footer_font := ShowroomStyle.make_font(0.32, -0.06, 1)
	footer_label.add_theme_font_override("font", footer_font)
	footer_label.add_theme_color_override("font_color", COLOR_TEXT_MUTED)


func _configure_buttons() -> void:
	var specs := [
		{"button": resume_button, "label": "RESUME", "icon": ICON_RESUME_PATH, "primary": true},
		{"button": restart_button, "label": "RESTART", "icon": ICON_RESTART_PATH, "primary": false},
		{"button": settings_button, "label": "SETTINGS", "icon": ICON_SETTINGS_PATH, "primary": false},
		{"button": main_menu_button, "label": "MAIN MENU", "icon": ICON_HOME_PATH, "primary": false},
	]
	var btn_font := ShowroomStyle.make_font(0.70, -0.13, 3)
	_button_entries.clear()
	_buttons.clear()

	for spec in specs:
		var btn: Button = spec["button"]
		var is_primary: bool = spec["primary"]
		var icon_tex := load(String(spec["icon"])) as Texture2D

		ShowroomStyle.apply_empty_button_styles(btn)
		btn.text = ""
		btn.process_mode = Node.PROCESS_MODE_ALWAYS
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		btn.custom_minimum_size = Vector2(316.0, 52.0)

		var chrome := Control.new()
		chrome.name = "ButtonChrome"
		chrome.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		chrome.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(chrome)

		var row := HBoxContainer.new()
		row.name = "ContentRow"
		row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		row.offset_left = 26.0
		row.offset_right = -24.0
		row.add_theme_constant_override("separation", 16)
		row.alignment = BoxContainer.ALIGNMENT_BEGIN
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(row)

		var icon_rect := TextureRect.new()
		icon_rect.texture = icon_tex
		icon_rect.custom_minimum_size = Vector2(20.0, 20.0)
		icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon_rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(icon_rect)

		var lbl := Label.new()
		lbl.text = String(spec["label"])
		lbl.add_theme_font_override("font", btn_font)
		lbl.add_theme_font_size_override("font_size", 18)
		lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ShowroomStyle.style_label_shadow(lbl, Vector2i(0, 2), 3)
		row.add_child(lbl)

		var entry := {
			"button": btn,
			"chrome": chrome,
			"row": row,
			"icon": icon_rect,
			"label": lbl,
			"primary": is_primary,
			"focus_amount": 1.0 if is_primary else 0.0,
			"tween": null,
		}
		_button_entries.append(entry)
		_buttons.append(btn)

		var idx := _button_entries.size() - 1
		chrome.draw.connect(_draw_button_chrome.bind(idx))
		btn.resized.connect(chrome.queue_redraw)
		btn.mouse_entered.connect(_on_button_mouse_entered.bind(btn))
		btn.focus_entered.connect(_on_button_focus_changed.bind(idx, true))
		btn.focus_exited.connect(_on_button_focus_changed.bind(idx, false))
		_apply_button_visuals(entry)

	# Wrap keyboard / controller up-down navigation cleanly.
	for i in _buttons.size():
		var prev_btn := _buttons[posmod(i - 1, _buttons.size())]
		var next_btn := _buttons[(i + 1) % _buttons.size()]
		_buttons[i].focus_neighbor_top = _buttons[i].get_path_to(prev_btn)
		_buttons[i].focus_neighbor_bottom = _buttons[i].get_path_to(next_btn)

	resume_button.pressed.connect(_on_resume_pressed)
	restart_button.pressed.connect(_on_restart_pressed)
	settings_button.pressed.connect(_on_settings_pressed)
	main_menu_button.pressed.connect(_on_main_menu_pressed)


func _configure_settings_overlay() -> void:
	if settings_overlay == null:
		return
	settings_overlay.process_mode = Node.PROCESS_MODE_ALWAYS
	settings_overlay.visible = false
	settings_overlay.set("handle_pause_signal", false)
	if settings_overlay.has_method("set_back_button_text"):
		settings_overlay.call("set_back_button_text", "‹  BACK TO PAUSE")
	if settings_overlay.has_signal("closed"):
		settings_overlay.connect("closed", _on_settings_closed)


func _reset_button_highlights() -> void:
	for i in _button_entries.size():
		var entry: Dictionary = _button_entries[i]
		var target := 1.0 if i == 0 else 0.0
		_kill_entry_tween(entry)
		entry["focus_amount"] = target
		_apply_button_visuals(entry)


func _on_button_mouse_entered(btn: Button) -> void:
	if _is_open and not _is_closing and not (settings_overlay != null and settings_overlay.visible):
		if has_node("/root/AudioManager"):
			AudioManager.play_ui_hover()
		btn.grab_focus()


func _on_button_focus_changed(idx: int, focused: bool) -> void:
	var entry: Dictionary = _button_entries[idx]
	_kill_entry_tween(entry)
	var target := 1.0 if focused else 0.0
	var tw := create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_method(_set_button_focus_amount.bind(idx), float(entry["focus_amount"]), target, 0.14)
	entry["tween"] = tw


func _set_button_focus_amount(val: float, idx: int) -> void:
	var entry: Dictionary = _button_entries[idx]
	entry["focus_amount"] = val
	_apply_button_visuals(entry)


func _kill_entry_tween(entry: Dictionary) -> void:
	var tw := entry["tween"] as Tween
	if tw != null and tw.is_valid():
		tw.kill()
	entry["tween"] = null


func _apply_button_visuals(entry: Dictionary) -> void:
	var amt: float = entry["focus_amount"]
	var is_primary: bool = entry["primary"]
	var row: HBoxContainer = entry["row"]
	var icon_rect: TextureRect = entry["icon"]
	var lbl: Label = entry["label"]
	var chrome: Control = entry["chrome"]

	row.offset_left = 26.0 + amt * BUTTON_SHIFT_X
	var base_text := Color(0.96, 0.98, 1.0, 1.0) if is_primary else Color(0.84, 0.88, 0.96, 0.90)
	lbl.add_theme_color_override("font_color", base_text.lerp(Color.WHITE, amt))

	var base_icon := COLOR_CYAN if is_primary else Color(0.76, 0.82, 0.95, 0.78)
	var focus_icon := Color.WHITE if is_primary else COLOR_CYAN
	icon_rect.modulate = base_icon.lerp(focus_icon, amt)
	chrome.queue_redraw()


func _draw_button_chrome(idx: int) -> void:
	var entry: Dictionary = _button_entries[idx]
	var chrome: Control = entry["chrome"]
	var amt: float = entry["focus_amount"]
	var is_primary: bool = entry["primary"]
	var w := chrome.size.x
	var h := chrome.size.y
	if w <= 20.0 or h <= 10.0:
		return

	var sl := BUTTON_SLANT_PX
	var poly := PackedVector2Array([
		Vector2(sl, 0.0),
		Vector2(w, 0.0),
		Vector2(w - sl, h),
		Vector2(0.0, h),
	])
	var closed := PackedVector2Array([poly[0], poly[1], poly[2], poly[3], poly[0]])

	var fill_left: Color
	var fill_right: Color
	var border_col: Color
	if is_primary:
		fill_left = Color(0.10, 0.24, 0.38, 0.56).lerp(Color(0.12, 0.36, 0.56, 0.82), amt)
		fill_right = Color(0.22, 0.11, 0.42, 0.54).lerp(Color(0.38, 0.17, 0.62, 0.80), amt)
		border_col = COLOR_CYAN.lerp(Color(0.76, 0.92, 1.0, 0.98), 0.20 + amt * 0.65)
	else:
		fill_left = Color(0.09, 0.075, 0.18, 0.52).lerp(Color(0.13, 0.18, 0.34, 0.82), amt)
		fill_right = Color(0.06, 0.05, 0.14, 0.48).lerp(Color(0.20, 0.10, 0.36, 0.78), amt)
		border_col = Color(0.82, 0.78, 1.0, 0.20).lerp(COLOR_CYAN.lightened(0.15), amt * 0.90)

	# Outer luminous glow when focused/hovered.
	if amt > 0.02 or is_primary:
		var glow_strength := amt * 0.32 + (0.14 if is_primary else 0.0)
		var glow_col := COLOR_CYAN if is_primary else COLOR_CYAN.lerp(COLOR_VIOLET, 0.35)
		glow_col.a = glow_strength
		chrome.draw_polyline(closed, glow_col, 5.5, true)

	chrome.draw_polygon(poly, PackedColorArray([fill_left, fill_right, fill_right, fill_left]))
	chrome.draw_polyline(closed, border_col, 1.2 + amt * 0.6, true)

	# Crisp slanted left accent rail.
	var rail_w := 4.0 + amt * 2.0
	var rail_col := (COLOR_CYAN.lerp(COLOR_VIOLET, 0.28) if is_primary else COLOR_CYAN).lightened(amt * 0.22)
	rail_col.a = (0.95 if is_primary else 0.18 + amt * 0.82)
	var rail := PackedVector2Array([
		Vector2(sl, 0.0),
		Vector2(sl + rail_w, 0.0),
		Vector2(rail_w, h),
		Vector2(0.0, h),
	])
	chrome.draw_colored_polygon(rail, rail_col)


func _on_resume_pressed() -> void:
	if has_node("/root/AudioManager"):
		AudioManager.play_ui_click()
	close_pause(true)


func _on_restart_pressed() -> void:
	if has_node("/root/AudioManager"):
		AudioManager.play_ui_click()
	_force_unpause_immediately()
	if has_node("/root/GameManager"):
		GameManager.set_state(GameManager.GameState.RACING)
	if restart_requested.get_connections().size() > 0:
		restart_requested.emit()
	else:
		get_tree().reload_current_scene()


func _on_settings_pressed() -> void:
	if settings_overlay == null:
		return
	if has_node("/root/AudioManager"):
		AudioManager.play_ui_click()
	panel_anchor.visible = false
	settings_overlay.call("open_overlay")


func _on_settings_closed() -> void:
	if not _is_open or _is_closing:
		return
	if has_node("/root/AudioManager"):
		AudioManager.play_ui_swoosh()
	panel_anchor.visible = true
	settings_button.call_deferred("grab_focus")


func _on_main_menu_pressed() -> void:
	if has_node("/root/AudioManager"):
		AudioManager.play_ui_click()
		AudioManager.stop_vehicle_loops()
	_force_unpause_immediately()
	if has_node("/root/LanManager") and LanManager.is_connected_session:
		LanManager.leave_session()
	if has_node("/root/GameManager"):
		GameManager.set_state(GameManager.GameState.MAIN_MENU)
	if main_menu_requested.get_connections().size() > 0:
		main_menu_requested.emit()
	else:
		SceneManager.change_scene("res://scenes/menus/MainMenu.tscn")
