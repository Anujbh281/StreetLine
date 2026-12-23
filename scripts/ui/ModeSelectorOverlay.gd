extends Control
class_name ModeSelectorOverlay

## Showroom Mode & Track Selector overlay for all 5 modes:
## CIRCUIT, SPRINT, DRIFT, DRAG (with Short/Medium/Long), and VS (with track picker).

signal closed
signal lan_requested

@onready var panel_chrome: Control = %PanelChrome
@onready var title_label: Label = %TitleLabel
@onready var modes_row: HBoxContainer = %ModesRow
@onready var mode_title_label: Label = %ModeTitleLabel
@onready var mode_desc_label: Label = %ModeDescLabel
@onready var track_info_label: Label = %TrackInfoLabel
@onready var options_box: Container = %OptionsBox
@onready var start_button: Button = %StartButton
@onready var lan_button: Button = %LanButton
@onready var back_button: Button = %BackButton

var _mode_buttons: Dictionary = {}


func _ready() -> void:
	visible = false
	panel_chrome.draw.connect(_draw_chrome)
	var h_font := ShowroomStyle.make_font(0.80, -0.14, 3)
	var b_font := ShowroomStyle.make_font(0.62, -0.10, 2)
	title_label.add_theme_font_override("font", h_font)
	mode_title_label.add_theme_font_override("font", h_font)
	mode_desc_label.add_theme_font_override("font", b_font)
	track_info_label.add_theme_font_override("font", b_font)

	_build_mode_tabs()

	for btn in [start_button, lan_button, back_button]:
		ShowroomStyle.apply_empty_button_styles(btn)
		btn.add_theme_font_override("font", h_font if btn == start_button else b_font)
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	start_button.add_theme_color_override("font_color", ShowroomStyle.GOLD)
	start_button.add_theme_color_override("font_hover_color", Color.WHITE)
	start_button.add_theme_color_override("font_focus_color", Color.WHITE)
	lan_button.add_theme_color_override("font_color", ShowroomStyle.SKY_CYAN)
	lan_button.add_theme_color_override("font_hover_color", Color.WHITE)
	lan_button.add_theme_color_override("font_focus_color", Color.WHITE)
	back_button.add_theme_color_override("font_color", ShowroomStyle.TEXT_SECONDARY)
	back_button.add_theme_color_override("font_hover_color", Color.WHITE)

	start_button.pressed.connect(func():
		AudioManager.play_ui_click()
		RaceConfig.start_race(false)
	)
	lan_button.pressed.connect(func():
		AudioManager.play_ui_click()
		visible = false
		lan_requested.emit()
	)
	back_button.pressed.connect(close_overlay)


func open_overlay() -> void:
	_refresh_ui()
	visible = true
	modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 1.0, 0.18)
	AudioManager.play_ui_swoosh()
	start_button.call_deferred("grab_focus")


func close_overlay() -> void:
	if not visible:
		return
	visible = false
	AudioManager.play_ui_click()
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed(&"ui_cancel") or event.is_action_pressed(&"pause")):
		close_overlay()
		get_viewport().set_input_as_handled()


func _build_mode_tabs() -> void:
	var b_font := ShowroomStyle.make_font(0.68, -0.12, 2)
	for m in RaceConfig.MODE_ORDER:
		var info := RaceConfig.get_mode_info(m)
		var btn := Button.new()
		btn.text = String(info["id"])
		btn.custom_minimum_size = Vector2(148, 48)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		btn.add_theme_font_override("font", b_font)
		btn.add_theme_font_size_override("font_size", 15)
		btn.pressed.connect(func():
			AudioManager.play_ui_click()
			RaceConfig.set_mode(m)
			_refresh_ui()
		)
		modes_row.add_child(btn)
		_mode_buttons[m] = btn


func _refresh_ui() -> void:
	var active_mode := RaceConfig.selected_mode
	var info := RaceConfig.get_mode_info(active_mode)
	var accent: Color = info["accent"]

	for m in _mode_buttons.keys():
		var btn: Button = _mode_buttons[m]
		var is_sel: bool = (m == active_mode)
		var m_accent: Color = RaceConfig.get_mode_info(m)["accent"]
		var st := ShowroomStyle.make_flat_style(
			Color(m_accent.r, m_accent.g, m_accent.b, 0.24) if is_sel else Color(0.08, 0.065, 0.16, 0.72),
			m_accent if is_sel else Color(0.824, 0.784, 1.0, 0.22),
			2 if is_sel else 1,
			6
		)
		ShowroomStyle.apply_uniform_button_style(btn, st)
		btn.add_theme_color_override("font_color", Color.WHITE if is_sel else ShowroomStyle.TEXT_SECONDARY)

	mode_title_label.text = String(info["title"])
	mode_title_label.add_theme_color_override("font_color", accent)
	mode_desc_label.text = String(info["subtitle"])

	var tr := RaceConfig.get_track_info(RaceConfig.selected_track_id)
	track_info_label.text = "TRACK:  %s   •   %s   •   %s" % [String(tr["name"]), String(tr["length_label"]), String(tr["theme"])]

	# Dynamic contextual options (Laps / Track Picker / Drag Length)
	for c in options_box.get_children():
		c.queue_free()

	var opt_font := ShowroomStyle.make_font(0.56, -0.08, 1)
	var allowed_tracks: Array = info.get("allowed_tracks", ["circuit"])
	if allowed_tracks.size() > 1:
		var track_row := HFlowContainer.new()
		track_row.add_theme_constant_override("h_separation", 8)
		track_row.add_theme_constant_override("v_separation", 8)
		track_row.add_child(_make_opt_label("MAP:", opt_font))
		for tid_v in allowed_tracks:
			var tid := String(tid_v)
			var b := _make_chip_btn(String(RaceConfig.TRACKS[tid]["name"]), RaceConfig.selected_track_id == tid, opt_font, accent)
			b.pressed.connect(func():
				AudioManager.play_ui_click()
				RaceConfig.selected_track_id = tid
				_refresh_ui()
			)
			track_row.add_child(b)
		options_box.add_child(track_row)

	var sub_row := HBoxContainer.new()
	sub_row.add_theme_constant_override("separation", 10)
	var has_sub := false
	var is_lap_track := active_mode == RaceConfig.Mode.CIRCUIT or (active_mode == RaceConfig.Mode.VS and RaceConfig.selected_track_id in ["circuit", "harbor"])
	if is_lap_track:
		has_sub = true
		sub_row.add_child(_make_opt_label("LAPS:", opt_font))
		for lap in [1, 3, 5]:
			var b := _make_chip_btn("%d" % lap, RaceConfig.selected_laps == lap, opt_font, accent)
			b.pressed.connect(func():
				AudioManager.play_ui_click()
				RaceConfig.selected_laps = lap
				_refresh_ui()
			)
			sub_row.add_child(b)

	if active_mode == RaceConfig.Mode.DRAG or (active_mode == RaceConfig.Mode.VS and RaceConfig.selected_track_id == "drag"):
		has_sub = true
		sub_row.add_child(_make_opt_label("LENGTH:", opt_font))
		for dl in [RaceConfig.DragLength.SHORT, RaceConfig.DragLength.MEDIUM, RaceConfig.DragLength.LONG]:
			var preset := RaceConfig.get_drag_preset(dl)
			var b := _make_chip_btn(String(preset["label"]), RaceConfig.selected_drag_length == dl, opt_font, accent)
			b.pressed.connect(func():
				AudioManager.play_ui_click()
				RaceConfig.selected_drag_length = dl
				_refresh_ui()
			)
			sub_row.add_child(b)
	if has_sub:
		options_box.add_child(sub_row)


func _make_opt_label(txt: String, font: Font) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", 13)
	l.add_theme_color_override("font_color", ShowroomStyle.TEXT_SECONDARY)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l


func _make_chip_btn(txt: String, selected: bool, font: Font, accent: Color) -> Button:
	var b := Button.new()
	b.text = txt
	b.add_theme_font_override("font", font)
	b.add_theme_font_size_override("font_size", 13)
	b.custom_minimum_size = Vector2(56, 34)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var st := ShowroomStyle.make_flat_style(
		Color(accent.r, accent.g, accent.b, 0.30) if selected else Color(0.08, 0.065, 0.16, 0.65),
		accent if selected else Color(0.824, 0.784, 1.0, 0.25),
		1,
		5,
		12.0
	)
	ShowroomStyle.apply_uniform_button_style(b, st)
	b.add_theme_color_override("font_color", Color.WHITE if selected else ShowroomStyle.TEXT_SECONDARY)
	return b


func _draw_chrome() -> void:
	ShowroomStyle.draw_chamfered_panel(panel_chrome, ShowroomStyle.SKY_CYAN)
