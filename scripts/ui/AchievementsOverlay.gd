extends Control
class_name AchievementsOverlay

## Showroom-styled Achievements overlay showing unlocked count (X / 12),
## scrollable grid of unlocked (gold border) & locked (lock icon + progress bar) cards.

signal closed

@onready var panel_chrome: Control = %PanelChrome
@onready var title_label: Label = %TitleLabel
@onready var count_label: Label = %CountLabel
@onready var grid: GridContainer = %CardsGrid
@onready var back_button: Button = %BackButton

const ICON_TROPHY := preload("res://assets/ui/icons/icon_trophy.svg")
const ICON_LOCK := preload("res://assets/ui/icons/icon_lock.svg")


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	panel_chrome.draw.connect(_draw_chrome)

	var h_font := ShowroomStyle.make_font(0.80, -0.14, 3)
	var b_font := ShowroomStyle.make_font(0.55, -0.08, 1)
	title_label.add_theme_font_override("font", h_font)
	count_label.add_theme_font_override("font", b_font)
	ShowroomStyle.apply_empty_button_styles(back_button)
	back_button.add_theme_font_override("font", h_font)
	back_button.add_theme_color_override("font_color", Color.WHITE)
	back_button.add_theme_color_override("font_hover_color", ShowroomStyle.SKY_CYAN)
	back_button.add_theme_color_override("font_focus_color", ShowroomStyle.SKY_CYAN)
	back_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	back_button.pressed.connect(close_overlay)

	if has_node("/root/AchievementManager"):
		AchievementManager.achievements_changed.connect(_populate)


func open_overlay() -> void:
	_populate()
	visible = true
	modulate.a = 0.0
	var tw := create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(self, "modulate:a", 1.0, 0.18)
	if has_node("/root/AudioManager"):
		AudioManager.play_ui_swoosh()
	back_button.call_deferred("grab_focus")


func close_overlay() -> void:
	if not visible:
		return
	visible = false
	if has_node("/root/AudioManager"):
		AudioManager.play_ui_click()
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed(&"ui_cancel") or event.is_action_pressed(&"pause")):
		close_overlay()
		get_viewport().set_input_as_handled()


func _populate() -> void:
	if not has_node("/root/AchievementManager"):
		return
	for c in grid.get_children():
		c.queue_free()

	count_label.text = "%d  /  %d  UNLOCKED" % [AchievementManager.get_unlocked_count(), AchievementManager.get_total_count()]
	var title_font := ShowroomStyle.make_font(0.68, -0.10, 1)
	var desc_font := ShowroomStyle.make_font(0.38, -0.04, 0)

	for def in AchievementManager.get_all_definitions():
		var id := String(def["id"])
		var unlocked := AchievementManager.is_unlocked(id)
		var prog := AchievementManager.get_progress(id)
		var target := int(def.get("target", 1))

		var card := PanelContainer.new()
		card.custom_minimum_size = Vector2(280, 96)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var st := ShowroomStyle.make_flat_style(
			Color(0.085, 0.068, 0.175, 0.88) if unlocked else Color(0.048, 0.040, 0.105, 0.78),
			ShowroomStyle.GOLD if unlocked else Color(0.824, 0.784, 1.0, 0.22),
			1,
			8,
			14.0,
			10.0
		)
		st.border_width_left = 3 if unlocked else 1
		card.add_theme_stylebox_override("panel", st)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		card.add_child(row)

		var icon := TextureRect.new()
		icon.texture = ICON_TROPHY if unlocked else ICON_LOCK
		icon.custom_minimum_size = Vector2(26, 26)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		icon.modulate = ShowroomStyle.GOLD if unlocked else Color(0.65, 0.70, 0.82, 0.45)
		row.add_child(icon)

		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", 3)
		row.add_child(col)

		var t_lbl := Label.new()
		t_lbl.text = String(def["title"]).to_upper()
		t_lbl.add_theme_font_override("font", title_font)
		t_lbl.add_theme_font_size_override("font_size", 14)
		t_lbl.add_theme_color_override("font_color", Color.WHITE if unlocked else Color(0.72, 0.76, 0.86, 0.78))
		col.add_child(t_lbl)

		var d_lbl := Label.new()
		d_lbl.text = String(def["desc"])
		d_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		d_lbl.add_theme_font_override("font", desc_font)
		d_lbl.add_theme_font_size_override("font_size", 11)
		d_lbl.add_theme_color_override("font_color", ShowroomStyle.TEXT_SECONDARY if unlocked else Color(0.60, 0.65, 0.78, 0.68))
		col.add_child(d_lbl)

		if not unlocked and target > 1:
			var pb := ProgressBar.new()
			pb.show_percentage = false
			pb.custom_minimum_size = Vector2(0, 5)
			pb.max_value = float(target)
			pb.value = float(prog)
			ShowroomStyle.style_progress_bar(pb, Color(0.20, 0.16, 0.34, 0.7), ShowroomStyle.SKY_CYAN, 3)
			col.add_child(pb)

		grid.add_child(card)


func _draw_chrome() -> void:
	ShowroomStyle.draw_chamfered_panel(panel_chrome, ShowroomStyle.GOLD)
