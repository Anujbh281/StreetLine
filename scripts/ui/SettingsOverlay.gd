extends Control
class_name SettingsOverlay

signal closed

const TRACK_BG := Color(0.24, 0.19, 0.36, 0.72)
const RESOLUTIONS: Array[Vector2i] = [
	Vector2i(1280, 720),
	Vector2i(1600, 900),
	Vector2i(1920, 1080),
	Vector2i(2560, 1080),
]

@onready var overlay_panel: PanelContainer = %OverlayPanel
@onready var master_slider: HSlider = %MasterSlider
@onready var master_value: Label = %MasterValue
@onready var music_slider: HSlider = %MusicSlider
@onready var music_value: Label = %MusicValue
@onready var sfx_slider: HSlider = %SfxSlider
@onready var sfx_value: Label = %SfxValue
@onready var display_mode_button: Button = %DisplayModeButton
@onready var resolution_button: Button = %ResolutionButton
@onready var vsync_button: Button = %VsyncButton
@onready var back_button: Button = %BackButton
@onready var title_label: Label = %TitleLabel

var handle_pause_signal: bool = true
var _resolution_index: int = 0
var _is_fullscreen: bool = false
var _vsync_enabled: bool = true


func _ready() -> void:
	visible = false
	_apply_typography()
	_apply_showroom_styles()
	_connect_controls()
	_sync_from_state()
	if has_node("/root/InputManager"):
		var input_manager: Node = get_node("/root/InputManager")
		if input_manager.has_signal("pause_requested"):
			input_manager.pause_requested.connect(_on_pause_requested)


func open_overlay() -> void:
	_sync_from_state()
	visible = true
	modulate.a = 0.0
	overlay_panel.scale = Vector2(0.96, 0.96)
	overlay_panel.pivot_offset = overlay_panel.size * 0.5
	var tween := create_tween()
	tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tween.set_parallel(true)
	tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "modulate:a", 1.0, 0.20)
	tween.tween_property(overlay_panel, "scale", Vector2.ONE, 0.22)
	if has_node("/root/AudioManager"):
		AudioManager.play_ui_swoosh()
	master_slider.call_deferred("grab_focus")


func set_back_button_text(text_value: String) -> void:
	if back_button != null:
		back_button.text = text_value


func close_overlay() -> void:
	if not visible:
		return
	visible = false
	if has_node("/root/AudioManager"):
		AudioManager.play_ui_click()
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed(&"ui_cancel"):
		close_overlay()
		get_viewport().set_input_as_handled()


func _on_pause_requested() -> void:
	if handle_pause_signal and visible:
		close_overlay()


func _apply_typography() -> void:
	var heading_font := ShowroomStyle.make_font(0.78, ShowroomStyle.ITALIC_SKEW_HERO, 2)
	var label_font := ShowroomStyle.make_font(0.50, ShowroomStyle.ITALIC_SKEW_SUB, 1)

	title_label.add_theme_font_override("font", heading_font)
	title_label.add_theme_color_override("font_color", ShowroomStyle.TEXT_PRIMARY)
	ShowroomStyle.style_label_shadow(title_label, Vector2i(0, 2), 4)

	for label_node in [
		%MasterLabel, %MusicLabel, %SfxLabel,
		%DisplayModeLabel, %ResolutionLabel, %VsyncLabel
	]:
		var lbl := label_node as Label
		lbl.add_theme_font_override("font", label_font)
		lbl.add_theme_color_override("font_color", ShowroomStyle.TEXT_SECONDARY)

	for value_node in [master_value, music_value, sfx_value]:
		value_node.add_theme_font_override("font", label_font)
		value_node.add_theme_color_override("font_color", ShowroomStyle.SKY_CYAN)

	for btn in [display_mode_button, resolution_button, vsync_button, back_button]:
		btn.add_theme_font_override("font", heading_font if btn == back_button else label_font)


func _apply_showroom_styles() -> void:
	var panel_style := ShowroomStyle.make_glass_panel_style(
		Color(0.058, 0.043, 0.130, 0.92),
		Color(0.824, 0.784, 1.0, 0.38),
		1,
		10,
		42.0,
		34.0
	)
	panel_style.border_width_top = 2
	panel_style.border_color = Color(0.753, 0.518, 0.988, 0.65)
	overlay_panel.add_theme_stylebox_override("panel", panel_style)

	for btn in [display_mode_button, resolution_button, vsync_button, back_button]:
		ShowroomStyle.apply_empty_button_styles(btn)
		btn.add_theme_color_override("font_color", ShowroomStyle.SKY_CYAN if btn != back_button else ShowroomStyle.TEXT_PRIMARY)
		btn.add_theme_color_override("font_hover_color", ShowroomStyle.TEXT_PRIMARY if btn != back_button else ShowroomStyle.SKY_CYAN)
		btn.add_theme_color_override("font_focus_color", ShowroomStyle.TEXT_PRIMARY if btn != back_button else ShowroomStyle.SKY_CYAN)
		btn.add_theme_color_override("font_pressed_color", ShowroomStyle.GOLD)

	var track_style := ShowroomStyle.make_flat_style(TRACK_BG, Color.TRANSPARENT, 0, 4, -1.0, 3.5)
	var fill_style := ShowroomStyle.make_flat_style(ShowroomStyle.CYAN_PRIMARY, Color.TRANSPARENT, 0, 4, -1.0, 3.5)
	var fill_highlight := ShowroomStyle.make_flat_style(ShowroomStyle.SKY_CYAN.lightened(0.2), Color.TRANSPARENT, 0, 4, -1.0, 3.5)

	var grabber_img := Image.create(18, 18, false, Image.FORMAT_RGBA8)
	var center := Vector2(8.5, 8.5)
	for y in 18:
		for x in 18:
			var dist := center.distance_to(Vector2(x, y))
			var alpha := clampf(8.2 - dist, 0.0, 1.0)
			var col := Color.WHITE if dist < 4.5 else ShowroomStyle.SKY_CYAN
			grabber_img.set_pixel(x, y, Color(col.r, col.g, col.b, alpha))
	var grabber_tex := ImageTexture.create_from_image(grabber_img)

	for slider in [master_slider, music_slider, sfx_slider]:
		slider.add_theme_stylebox_override("slider", track_style)
		slider.add_theme_stylebox_override("grabber_area", fill_style)
		slider.add_theme_stylebox_override("grabber_area_highlight", fill_highlight)
		slider.add_theme_icon_override("grabber", grabber_tex)
		slider.add_theme_icon_override("grabber_highlight", grabber_tex)


func _connect_controls() -> void:
	master_slider.value_changed.connect(_on_master_volume_changed)
	music_slider.value_changed.connect(_on_music_volume_changed)
	sfx_slider.value_changed.connect(_on_sfx_volume_changed)
	display_mode_button.pressed.connect(_on_display_mode_pressed)
	resolution_button.pressed.connect(_on_resolution_pressed)
	vsync_button.pressed.connect(_on_vsync_pressed)
	back_button.pressed.connect(close_overlay)

	for ctrl in [
		master_slider, music_slider, sfx_slider,
		display_mode_button, resolution_button, vsync_button, back_button
	]:
		ctrl.mouse_entered.connect(ctrl.grab_focus)


func _sync_from_state() -> void:
	var master_vol := float(SettingsManager.get_setting("audio", "master_volume"))
	var music_vol := float(SettingsManager.get_setting("audio", "music_volume"))
	var sfx_vol := float(SettingsManager.get_setting("audio", "sfx_volume"))
	_vsync_enabled = bool(SettingsManager.get_setting("graphics", "vsync_enabled"))

	master_slider.set_value_no_signal(roundf(master_vol * 100.0))
	music_slider.set_value_no_signal(roundf(music_vol * 100.0))
	sfx_slider.set_value_no_signal(roundf(sfx_vol * 100.0))
	_update_volume_label(master_value, master_slider.value)
	_update_volume_label(music_value, music_slider.value)
	_update_volume_label(sfx_value, sfx_slider.value)

	var current_mode := DisplayServer.window_get_mode()
	_is_fullscreen = current_mode == DisplayServer.WINDOW_MODE_FULLSCREEN or current_mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
	_update_display_mode_label()

	var current_size := DisplayServer.window_get_size()
	_resolution_index = 0
	for i in RESOLUTIONS.size():
		if RESOLUTIONS[i] == current_size:
			_resolution_index = i
			break
	_update_resolution_label()
	_update_vsync_label()


func _on_master_volume_changed(value: float) -> void:
	_update_volume_label(master_value, value)
	SettingsManager.set_setting("audio", "master_volume", float(value / 100.0))


func _on_music_volume_changed(value: float) -> void:
	_update_volume_label(music_value, value)
	SettingsManager.set_setting("audio", "music_volume", float(value / 100.0))


func _on_sfx_volume_changed(value: float) -> void:
	_update_volume_label(sfx_value, value)
	SettingsManager.set_setting("audio", "sfx_volume", float(value / 100.0))


func _update_volume_label(label: Label, value: float) -> void:
	label.text = "%d%%" % roundi(value)


func _on_display_mode_pressed() -> void:
	_is_fullscreen = not _is_fullscreen
	if _is_fullscreen:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		_apply_selected_resolution()
	_update_display_mode_label()


func _on_resolution_pressed() -> void:
	_resolution_index = (_resolution_index + 1) % RESOLUTIONS.size()
	_update_resolution_label()
	if not _is_fullscreen:
		_apply_selected_resolution()


func _apply_selected_resolution() -> void:
	var target_size: Vector2i = RESOLUTIONS[_resolution_index]
	DisplayServer.window_set_size(target_size)
	var screen_rect := DisplayServer.screen_get_usable_rect()
	var centered := screen_rect.position + (screen_rect.size - target_size) / 2
	DisplayServer.window_set_position(centered)


func _on_vsync_pressed() -> void:
	_vsync_enabled = not _vsync_enabled
	SettingsManager.set_setting("graphics", "vsync_enabled", _vsync_enabled)
	DisplayServer.window_set_vsync_mode(
		DisplayServer.VSYNC_ENABLED if _vsync_enabled else DisplayServer.VSYNC_DISABLED
	)
	_update_vsync_label()


func _update_display_mode_label() -> void:
	display_mode_button.text = "FULLSCREEN" if _is_fullscreen else "WINDOWED"


func _update_resolution_label() -> void:
	var res: Vector2i = RESOLUTIONS[_resolution_index]
	resolution_button.text = "%d × %d" % [res.x, res.y]


func _update_vsync_label() -> void:
	vsync_button.text = "ON" if _vsync_enabled else "OFF"
