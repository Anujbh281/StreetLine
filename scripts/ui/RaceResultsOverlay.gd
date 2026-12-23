extends Control
class_name RaceResultsOverlay

## Post-race esports results card displaying time, position, best lap / score /
## trap speed / reaction time, medal badge, and leaderboard rows.

signal restart_requested
signal main_menu_requested

@onready var panel_chrome: Control = %PanelChrome
@onready var title_label: Label = %TitleLabel
@onready var subtitle_label: Label = %SubtitleLabel
@onready var stats_grid: GridContainer = %StatsGrid
@onready var standings_box: VBoxContainer = %StandingsBox
@onready var restart_button: Button = %RestartButton
@onready var menu_button: Button = %MenuButton


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	panel_chrome.draw.connect(_draw_chrome)
	var head_font := ShowroomStyle.make_font(0.82, -0.14, 4)
	var sub_font := ShowroomStyle.make_font(0.55, -0.10, 2)
	title_label.add_theme_font_override("font", head_font)
	subtitle_label.add_theme_font_override("font", sub_font)
	for btn in [restart_button, menu_button]:
		ShowroomStyle.apply_empty_button_styles(btn)
		btn.add_theme_font_override("font", sub_font)
		btn.add_theme_color_override("font_color", Color.WHITE)
		btn.add_theme_color_override("font_hover_color", ShowroomStyle.SKY_CYAN)
		btn.add_theme_color_override("font_focus_color", ShowroomStyle.SKY_CYAN)
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	restart_button.pressed.connect(func():
		AudioManager.play_ui_click()
		get_tree().paused = false
		restart_requested.emit()
	)
	menu_button.pressed.connect(func():
		AudioManager.play_ui_click()
		get_tree().paused = false
		main_menu_requested.emit()
	)


func show_results(data: Dictionary) -> void:
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	title_label.text = String(data.get("headline", "FINISH"))
	subtitle_label.text = String(data.get("subtitle", "")).to_upper()

	for child in stats_grid.get_children():
		child.queue_free()
	var stats: Array = data.get("stats", [])
	var lbl_font := ShowroomStyle.make_font(0.45, -0.06, 1)
	var val_font := ShowroomStyle.make_font(0.75, -0.12, 1)
	for st in stats:
		var box := VBoxContainer.new()
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var k := Label.new()
		k.text = String(st.get("label", "")).to_upper()
		k.add_theme_font_override("font", lbl_font)
		k.add_theme_font_size_override("font_size", 11)
		k.add_theme_color_override("font_color", ShowroomStyle.TEXT_SECONDARY)
		box.add_child(k)
		var v := Label.new()
		v.text = String(st.get("value", "-"))
		v.add_theme_font_override("font", val_font)
		v.add_theme_font_size_override("font_size", 22)
		v.add_theme_color_override("font_color", st.get("color", ShowroomStyle.SKY_CYAN))
		box.add_child(v)
		stats_grid.add_child(box)

	for child in standings_box.get_children():
		child.queue_free()
	var rows: Array = data.get("standings", [])
	for i in rows.size():
		var r: Dictionary = rows[i]
		var line := HBoxContainer.new()
		var rank := Label.new()
		rank.text = "#%d" % (i + 1)
		rank.custom_minimum_size = Vector2(36, 0)
		rank.add_theme_font_override("font", val_font)
		rank.add_theme_font_size_override("font_size", 14)
		rank.add_theme_color_override("font_color", ShowroomStyle.GOLD if i == 0 else ShowroomStyle.SKY_CYAN)
		line.add_child(rank)
		var nm := Label.new()
		nm.text = String(r.get("name", "RACER"))
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nm.add_theme_font_override("font", lbl_font)
		nm.add_theme_font_size_override("font_size", 14)
		nm.add_theme_color_override("font_color", Color.WHITE if bool(r.get("is_local", false)) else ShowroomStyle.TEXT_SECONDARY)
		line.add_child(nm)
		var tm := Label.new()
		tm.text = String(r.get("detail", ""))
		tm.add_theme_font_override("font", val_font)
		tm.add_theme_font_size_override("font_size", 14)
		tm.add_theme_color_override("font_color", ShowroomStyle.SKY_CYAN)
		line.add_child(tm)
		standings_box.add_child(line)

	modulate.a = 0.0
	var tw := create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(self, "modulate:a", 1.0, 0.22)
	restart_button.call_deferred("grab_focus")


func _draw_chrome() -> void:
	var w := panel_chrome.size.x
	var h := panel_chrome.size.y
	if w <= 16.0 or h <= 16.0:
		return
	var c := 16.0
	var poly := PackedVector2Array([
		Vector2(0, 0), Vector2(w - c, 0), Vector2(w, c), Vector2(w, h), Vector2(c, h), Vector2(0, h - c)
	])
	var closed := PackedVector2Array([poly[0], poly[1], poly[2], poly[3], poly[4], poly[5], poly[0]])
	panel_chrome.draw_colored_polygon(poly, Color(0.055, 0.043, 0.125, 0.94))
	panel_chrome.draw_polyline(closed, Color(0.824, 0.784, 1.0, 0.36), 1.4, true)
	panel_chrome.draw_line(Vector2(0, 1.5), Vector2(w - c, 1.5), Color("#38BDF8"), 2.6, true)
