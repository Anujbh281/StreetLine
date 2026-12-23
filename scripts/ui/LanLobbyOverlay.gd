extends Control
class_name LanLobbyOverlay

## Sleek high-contrast esports showroom 4-player LAN Wi-Fi lobby overlay.
## Preserves 100% of LanManager hosting, UDP discovery, manual IP join,
## socket cleanup, ready sync, and disconnect handling.

signal closed

const COLOR_CYAN := Color("#38BDF8")
const COLOR_VIOLET := Color("#A855F7")
const COLOR_EMERALD := Color("#2DD4BF")
const COLOR_GOLD := Color("#FACC15")
const COLOR_CORAL := Color("#FB7185")
const COLOR_PANEL_TOP := Color(0.047, 0.039, 0.102, 0.88)     # rgba(12, 10, 26, 0.88)
const COLOR_PANEL_BOTTOM := Color(0.031, 0.025, 0.078, 0.93)
const COLOR_BORDER := Color(0.824, 0.784, 1.0, 0.30)          # rgba(210, 200, 255, 0.30)
const COLOR_SUBCARD := Color(0.072, 0.060, 0.155, 0.72)
const COLOR_SUBCARD_BORDER := Color(0.824, 0.784, 1.0, 0.16)
const CHAMFER_PX := 16.0

@onready var backdrop: Control = %Backdrop
@onready var panel: Control = %Panel
@onready var panel_chrome: Control = %PanelChrome
@onready var title_label: Label = %TitleLabel
@onready var badge_pill: PanelContainer = %BadgePill
@onready var badge_label: Label = %BadgeLabel
@onready var ip_pill: PanelContainer = %IpPill
@onready var ip_dot: ColorRect = %IpDot
@onready var local_ip_label: Label = %LocalIpLabel
@onready var copy_ip_button: Button = %CopyIpButton
@onready var status_bar: ColorRect = %StatusBar
@onready var status_label: Label = %StatusLabel

@onready var driver_card: PanelContainer = %DriverCard
@onready var driver_header: Label = %DriverHeader
@onready var name_input: LineEdit = %NameInput
@onready var color_row: HBoxContainer = %ColorRow
@onready var host_button: Button = %HostButton

@onready var join_card: PanelContainer = %JoinCard
@onready var join_header: Label = %JoinHeader
@onready var ip_input: LineEdit = %IpInput
@onready var join_button: Button = %JoinButton

@onready var rooms_card: PanelContainer = %RoomsCard
@onready var rooms_header: Label = %RoomsHeader
@onready var scan_dot: Control = %ScanDot
@onready var servers_list: VBoxContainer = %ServersList

@onready var slots_header: Label = %SlotsHeader
@onready var player_count_label: Label = %PlayerCountLabel
@onready var slots_grid: GridContainer = %SlotsGrid

@onready var match_card: PanelContainer = %MatchCard
@onready var match_header: Label = %MatchHeader
@onready var role_badge: Label = %RoleBadge
@onready var mode_option: OptionButton = %ModeOption
@onready var track_option: OptionButton = %TrackOption
@onready var track_meta_label: Label = %TrackMetaLabel
@onready var drag_len_row: VBoxContainer = %DragLenRow
@onready var drag_pills: HBoxContainer = %DragPills
@onready var laps_row: VBoxContainer = %LapsRow
@onready var laps_pills: HBoxContainer = %LapsPills

@onready var leave_button: Button = %LeaveButton
@onready var ready_button: Button = %ReadyButton
@onready var start_race_button: Button = %StartRaceButton

var _vignette_tex: GradientTexture2D
var _font_hero: FontVariation
var _font_bold: FontVariation
var _font_meta: FontVariation
var _scan_pulse_time: float = 0.0
var _copy_reset_timer: float = 0.0
var _host_hover: float = 0.0
var _start_hover: float = 0.0
var _host_chrome: Control
var _start_chrome: Control
var _is_scanning_empty: bool = true
var _open_tween: Tween


func _ready() -> void:
	visible = false
	_build_backdrop_texture()
	_setup_fonts()
	_style_chrome_and_cards()
	_style_inputs_and_dropdowns()
	_setup_custom_cta_buttons()

	backdrop.draw.connect(_draw_backdrop)
	panel_chrome.draw.connect(_draw_panel_chrome)
	scan_dot.draw.connect(_draw_scan_dot)
	panel.resized.connect(func(): panel.pivot_offset = panel.size * 0.5)

	_populate_color_swatches()
	_populate_mode_options()
	_populate_track_options()
	_populate_drag_pills()
	_populate_laps_pills()

	name_input.text = RaceConfig.local_player_name
	name_input.text_submitted.connect(func(txt: String):
		LanManager.update_local_profile(txt, RaceConfig.local_color_index, GameManager.selected_vehicle_index)
	)
	name_input.focus_exited.connect(func():
		LanManager.update_local_profile(name_input.text, RaceConfig.local_color_index, GameManager.selected_vehicle_index)
	)

	copy_ip_button.pressed.connect(_on_copy_ip_pressed)
	host_button.pressed.connect(func():
		if has_node("/root/AudioManager"):
			AudioManager.play_ui_click()
		LanManager.update_local_profile(name_input.text, RaceConfig.local_color_index, GameManager.selected_vehicle_index)
		LanManager.host_game()
		_refresh_lobby_controls()
	)
	join_button.pressed.connect(func():
		if has_node("/root/AudioManager"):
			AudioManager.play_ui_click()
		LanManager.update_local_profile(name_input.text, RaceConfig.local_color_index, GameManager.selected_vehicle_index)
		LanManager.join_game(ip_input.text)
		_refresh_lobby_controls()
	)
	ready_button.pressed.connect(func():
		if has_node("/root/AudioManager"):
			AudioManager.play_ui_click()
		LanManager.toggle_local_ready()
	)
	start_race_button.pressed.connect(func():
		if has_node("/root/AudioManager"):
			AudioManager.play_ui_click()
		LanManager.host_start_race()
	)
	leave_button.pressed.connect(close_overlay)

	mode_option.item_selected.connect(_on_mode_selected)
	track_option.item_selected.connect(_on_track_selected)

	LanManager.lobby_updated.connect(_on_lobby_updated)
	LanManager.servers_updated.connect(_on_servers_updated)
	LanManager.connection_status_changed.connect(_on_status_changed)

	_on_lobby_updated([])
	_on_servers_updated([])


func _process(delta: float) -> void:
	if not visible:
		return
	_scan_pulse_time += delta
	scan_dot.queue_redraw()
	if _copy_reset_timer > 0.0:
		_copy_reset_timer -= delta
		if _copy_reset_timer <= 0.0:
			copy_ip_button.text = "COPY IP"


func open_overlay() -> void:
	visible = true
	name_input.text = RaceConfig.local_player_name
	local_ip_label.text = "%s : %d" % [LanManager.get_local_lan_ip(), LanManager.game_port]
	copy_ip_button.text = "COPY IP"
	_copy_reset_timer = 0.0
	_set_status("HOST A GAME OR JOIN A ROOM ON YOUR WI-FI", COLOR_CYAN)
	LanManager.start_discovery()
	_populate_color_swatches()
	_refresh_lobby_controls()
	_on_lobby_updated(LanManager.get_sorted_players())
	_on_servers_updated(LanManager.get_discovered_servers_list())

	if _open_tween != null and _open_tween.is_valid():
		_open_tween.kill()
	modulate.a = 0.0
	panel.scale = Vector2(0.95, 0.95)
	panel.pivot_offset = panel.size * 0.5
	_open_tween = create_tween()
	_open_tween.set_parallel(true)
	_open_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_open_tween.tween_property(self, "modulate:a", 1.0, 0.18)
	_open_tween.tween_property(panel, "scale", Vector2.ONE, 0.18)

	if has_node("/root/AudioManager"):
		AudioManager.play_ui_swoosh()
	host_button.call_deferred("grab_focus")


func close_overlay() -> void:
	if not visible:
		return
	visible = false
	LanManager.leave_session()
	if has_node("/root/AudioManager"):
		AudioManager.play_ui_click()
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed(&"ui_cancel") or event.is_action_pressed(&"pause")):
		close_overlay()
		get_viewport().set_input_as_handled()


# ==============================================================================
# TYPOGRAPHY, BACKDROP & GLASS CHROME
# ==============================================================================

func _build_backdrop_texture() -> void:
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.55, 0.88, 1.0])
	grad.colors = PackedColorArray([
		Color(0.045, 0.028, 0.115, 0.62),
		Color(0.039, 0.024, 0.102, 0.76),
		Color(0.075, 0.028, 0.165, 0.84),
		Color(0.047, 0.020, 0.118, 0.88),
	])
	_vignette_tex = GradientTexture2D.new()
	_vignette_tex.gradient = grad
	_vignette_tex.width = 512
	_vignette_tex.height = 512
	_vignette_tex.fill = GradientTexture2D.FILL_RADIAL
	_vignette_tex.fill_from = Vector2(0.5, 0.5)
	_vignette_tex.fill_to = Vector2(1.0, 0.5)


func _setup_fonts() -> void:
	_font_hero = ShowroomStyle.make_font(0.84, ShowroomStyle.ITALIC_SKEW_HERO, 4)
	_font_bold = ShowroomStyle.make_font(0.68, -0.11, 2)
	_font_meta = ShowroomStyle.make_font(0.45, -0.06, 1)

	title_label.add_theme_font_override("font", _font_hero)
	ShowroomStyle.style_label_shadow(title_label, Vector2i(0, 3), 5)

	badge_label.add_theme_font_override("font", _font_bold)
	local_ip_label.add_theme_font_override("font", _font_meta)
	status_label.add_theme_font_override("font", _font_meta)
	player_count_label.add_theme_font_override("font", _font_bold)
	role_badge.add_theme_font_override("font", _font_bold)
	track_meta_label.add_theme_font_override("font", _font_meta)

	for hdr in [driver_header, join_header, rooms_header, slots_header, match_header]:
		hdr.add_theme_font_override("font", _font_bold)
		hdr.add_theme_color_override("font_color", Color(0.72, 0.78, 0.90, 0.82))


func _style_chrome_and_cards() -> void:
	# Header pills
	var pill_sb := StyleBoxFlat.new()
	pill_sb.bg_color = Color(0.219, 0.741, 0.973, 0.14)
	pill_sb.border_color = Color(0.219, 0.741, 0.973, 0.55)
	pill_sb.set_border_width_all(1)
	pill_sb.set_corner_radius_all(12)
	pill_sb.content_margin_left = 10
	pill_sb.content_margin_right = 10
	pill_sb.content_margin_top = 3
	pill_sb.content_margin_bottom = 3
	badge_pill.add_theme_stylebox_override("panel", pill_sb)

	var ip_sb := StyleBoxFlat.new()
	ip_sb.bg_color = Color(0.035, 0.030, 0.085, 0.82)
	ip_sb.border_color = Color(0.824, 0.784, 1.0, 0.24)
	ip_sb.set_border_width_all(1)
	ip_sb.set_corner_radius_all(16)
	ip_sb.content_margin_left = 14
	ip_sb.content_margin_right = 6
	ip_sb.content_margin_top = 4
	ip_sb.content_margin_bottom = 4
	ip_pill.add_theme_stylebox_override("panel", ip_sb)

	# Sub-cards
	for card in [driver_card, join_card, rooms_card, match_card]:
		var cs := StyleBoxFlat.new()
		cs.bg_color = COLOR_SUBCARD
		cs.border_color = COLOR_SUBCARD_BORDER
		cs.set_border_width_all(1)
		cs.set_corner_radius_all(10)
		cs.content_margin_left = 16
		cs.content_margin_right = 16
		cs.content_margin_top = 13
		cs.content_margin_bottom = 13
		card.add_theme_stylebox_override("panel", cs)


func _style_inputs_and_dropdowns() -> void:
	var in_normal := StyleBoxFlat.new()
	in_normal.bg_color = Color(0.032, 0.026, 0.075, 0.90)
	in_normal.border_color = Color(0.824, 0.784, 1.0, 0.20)
	in_normal.set_border_width_all(1)
	in_normal.set_corner_radius_all(7)
	in_normal.content_margin_left = 12
	in_normal.content_margin_right = 12

	var in_focus := in_normal.duplicate() as StyleBoxFlat
	in_focus.border_color = COLOR_CYAN
	in_focus.set_border_width_all(1)
	in_focus.shadow_color = Color(0.219, 0.741, 0.973, 0.35)
	in_focus.shadow_size = 6

	for le in [name_input, ip_input]:
		le.add_theme_stylebox_override("normal", in_normal)
		le.add_theme_stylebox_override("focus", in_focus)
		le.add_theme_font_override("font", _font_bold)
		le.add_theme_font_size_override("font_size", 13)
		le.add_theme_color_override("font_color", Color.WHITE)
		le.add_theme_color_override("font_placeholder_color", Color(0.60, 0.66, 0.78, 0.45))

	# Styled dropdowns
	var dd_normal := StyleBoxFlat.new()
	dd_normal.bg_color = Color(0.042, 0.034, 0.095, 0.92)
	dd_normal.border_color = Color(0.824, 0.784, 1.0, 0.22)
	dd_normal.set_border_width_all(1)
	dd_normal.set_corner_radius_all(7)
	dd_normal.content_margin_left = 12
	dd_normal.content_margin_right = 10

	var dd_hover := dd_normal.duplicate() as StyleBoxFlat
	dd_hover.border_color = COLOR_CYAN
	dd_hover.bg_color = Color(0.075, 0.062, 0.165, 0.95)

	var dd_disabled := dd_normal.duplicate() as StyleBoxFlat
	dd_disabled.bg_color = Color(0.032, 0.026, 0.072, 0.55)
	dd_disabled.border_color = Color(0.824, 0.784, 1.0, 0.10)

	for opt in [mode_option, track_option]:
		opt.add_theme_stylebox_override("normal", dd_normal)
		opt.add_theme_stylebox_override("hover", dd_hover)
		opt.add_theme_stylebox_override("pressed", dd_hover)
		opt.add_theme_stylebox_override("focus", dd_hover)
		opt.add_theme_stylebox_override("disabled", dd_disabled)
		opt.add_theme_font_override("font", _font_bold)
		opt.add_theme_font_size_override("font_size", 12)
		opt.add_theme_color_override("font_color", Color.WHITE)
		opt.add_theme_color_override("font_disabled_color", Color(0.70, 0.75, 0.86, 0.55))
		opt.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	# Compact COPY IP button
	var cp_n := StyleBoxFlat.new()
	cp_n.bg_color = Color(0.219, 0.741, 0.973, 0.18)
	cp_n.border_color = Color(0.219, 0.741, 0.973, 0.52)
	cp_n.set_border_width_all(1)
	cp_n.set_corner_radius_all(11)
	var cp_h := cp_n.duplicate() as StyleBoxFlat
	cp_h.bg_color = Color(0.219, 0.741, 0.973, 0.34)
	copy_ip_button.add_theme_stylebox_override("normal", cp_n)
	copy_ip_button.add_theme_stylebox_override("hover", cp_h)
	copy_ip_button.add_theme_stylebox_override("pressed", cp_h)
	copy_ip_button.add_theme_stylebox_override("focus", cp_h)
	copy_ip_button.add_theme_font_override("font", _font_bold)
	copy_ip_button.add_theme_font_size_override("font_size", 10)
	copy_ip_button.add_theme_color_override("font_color", Color("#BAE6FD"))
	copy_ip_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	# Compact JOIN pill button
	var jn_n := StyleBoxFlat.new()
	jn_n.bg_color = Color(0.219, 0.741, 0.973, 0.22)
	jn_n.border_color = COLOR_CYAN
	jn_n.set_border_width_all(1)
	jn_n.set_corner_radius_all(7)
	var jn_h := jn_n.duplicate() as StyleBoxFlat
	jn_h.bg_color = Color(0.219, 0.741, 0.973, 0.42)
	jn_h.shadow_color = Color(0.219, 0.741, 0.973, 0.35)
	jn_h.shadow_size = 6
	join_button.add_theme_stylebox_override("normal", jn_n)
	join_button.add_theme_stylebox_override("hover", jn_h)
	join_button.add_theme_stylebox_override("pressed", jn_h)
	join_button.add_theme_stylebox_override("focus", jn_h)
	join_button.add_theme_font_override("font", _font_bold)
	join_button.add_theme_font_size_override("font_size", 12)
	join_button.add_theme_color_override("font_color", Color.WHITE)
	join_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	# Styled ghost LEAVE LOBBY button
	var lv_n := StyleBoxFlat.new()
	lv_n.bg_color = Color(0.10, 0.08, 0.20, 0.45)
	lv_n.border_color = Color(0.824, 0.784, 1.0, 0.24)
	lv_n.set_border_width_all(1)
	lv_n.set_corner_radius_all(8)
	var lv_h := lv_n.duplicate() as StyleBoxFlat
	lv_h.bg_color = Color(0.984, 0.443, 0.522, 0.18)
	lv_h.border_color = COLOR_CORAL
	leave_button.add_theme_stylebox_override("normal", lv_n)
	leave_button.add_theme_stylebox_override("hover", lv_h)
	leave_button.add_theme_stylebox_override("pressed", lv_h)
	leave_button.add_theme_stylebox_override("focus", lv_h)
	leave_button.add_theme_font_override("font", _font_bold)
	leave_button.add_theme_font_size_override("font_size", 13)
	leave_button.add_theme_color_override("font_color", Color(0.84, 0.88, 0.96, 0.92))
	leave_button.add_theme_color_override("font_hover_color", Color.WHITE)
	leave_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	_style_ready_button(false)


func _setup_custom_cta_buttons() -> void:
	# Sleek gradient electric cyan -> violet HOST LAN GAME button
	ShowroomStyle.apply_empty_button_styles(host_button)
	host_button.add_theme_font_override("font", _font_hero)
	host_button.add_theme_font_size_override("font_size", 15)
	host_button.add_theme_color_override("font_color", Color.WHITE)
	host_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_host_chrome = Control.new()
	_host_chrome.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_host_chrome.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_host_chrome.show_behind_parent = true
	host_button.add_child(_host_chrome)
	host_button.move_child(_host_chrome, 0)
	_host_chrome.draw.connect(_draw_gradient_cta.bind(_host_chrome, true))
	host_button.mouse_entered.connect(func(): _tween_cta("host", 1.0))
	host_button.mouse_exited.connect(func(): _tween_cta("host", 1.0 if host_button.has_focus() else 0.0))
	host_button.focus_entered.connect(func(): _tween_cta("host", 1.0))
	host_button.focus_exited.connect(func(): _tween_cta("host", 0.0))

	# Sleek glowing primary START RACE button
	ShowroomStyle.apply_empty_button_styles(start_race_button)
	start_race_button.add_theme_font_override("font", _font_hero)
	start_race_button.add_theme_font_size_override("font_size", 16)
	start_race_button.add_theme_color_override("font_color", Color.WHITE)
	start_race_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_start_chrome = Control.new()
	_start_chrome.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_start_chrome.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_start_chrome.show_behind_parent = true
	start_race_button.add_child(_start_chrome)
	start_race_button.move_child(_start_chrome, 0)
	_start_chrome.draw.connect(_draw_gradient_cta.bind(_start_chrome, false))
	start_race_button.mouse_entered.connect(func(): _tween_cta("start", 1.0))
	start_race_button.mouse_exited.connect(func(): _tween_cta("start", 1.0 if start_race_button.has_focus() else 0.0))
	start_race_button.focus_entered.connect(func(): _tween_cta("start", 1.0))
	start_race_button.focus_exited.connect(func(): _tween_cta("start", 0.0))


func _tween_cta(kind: String, target: float) -> void:
	var tw := create_tween()
	tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if kind == "host":
		tw.tween_method(func(v: float):
			_host_hover = v
			_host_chrome.queue_redraw()
		, _host_hover, target, 0.14)
	else:
		tw.tween_method(func(v: float):
			_start_hover = v
			_start_chrome.queue_redraw()
		, _start_hover, target, 0.14)


func _draw_gradient_cta(ctrl: Control, is_host_btn: bool) -> void:
	var w := ctrl.size.x
	var h := ctrl.size.y
	if w < 10.0 or h < 10.0:
		return
	var amt := _host_hover if is_host_btn else _start_hover
	var slant := 10.0
	var poly := PackedVector2Array([
		Vector2(slant, 0.0), Vector2(w, 0.0), Vector2(w - slant, h), Vector2(0.0, h)
	])
	var closed := PackedVector2Array([poly[0], poly[1], poly[2], poly[3], poly[0]])

	var c_left := COLOR_CYAN.darkened(0.28 - amt * 0.16) if is_host_btn else Color("#0EA5E9").darkened(0.18 - amt * 0.14)
	var c_right := COLOR_VIOLET.darkened(0.24 - amt * 0.16) if is_host_btn else Color("#7C3AED").darkened(0.18 - amt * 0.14)
	# Glow halo behind primary button
	var glow_col := COLOR_CYAN.lerp(COLOR_VIOLET, 0.4)
	glow_col.a = 0.24 + amt * 0.30
	ctrl.draw_polyline(closed, glow_col, 7.0 + amt * 3.0, true)
	ctrl.draw_polygon(poly, PackedColorArray([c_left, c_right, c_right, c_left]))
	# Top sheen highlight
	ctrl.draw_line(Vector2(slant + 4.0, 2.0), Vector2(w - 4.0, 2.0), Color(1.0, 1.0, 1.0, 0.28 + amt * 0.22), 1.4, true)
	ctrl.draw_polyline(closed, Color(0.86, 0.94, 1.0, 0.65 + amt * 0.30), 1.3, true)


func _style_ready_button(is_ready: bool) -> void:
	var n := StyleBoxFlat.new()
	n.bg_color = Color(0.176, 0.831, 0.749, 0.28) if is_ready else Color(0.09, 0.08, 0.19, 0.85)
	n.border_color = COLOR_EMERALD if is_ready else Color(0.824, 0.784, 1.0, 0.35)
	n.set_border_width_all(2 if is_ready else 1)
	n.set_corner_radius_all(8)
	var h := n.duplicate() as StyleBoxFlat
	h.bg_color = Color(0.176, 0.831, 0.749, 0.42) if is_ready else Color(0.219, 0.741, 0.973, 0.26)
	h.border_color = COLOR_EMERALD if is_ready else COLOR_CYAN
	ready_button.add_theme_stylebox_override("normal", n)
	ready_button.add_theme_stylebox_override("hover", h)
	ready_button.add_theme_stylebox_override("pressed", h)
	ready_button.add_theme_stylebox_override("focus", h)
	ready_button.add_theme_font_override("font", _font_hero)
	ready_button.add_theme_font_size_override("font_size", 15)
	ready_button.add_theme_color_override("font_color", Color("#99F6E4") if is_ready else Color.WHITE)
	ready_button.text = "READY  ✓" if is_ready else "READY UP"
	ready_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


func _draw_backdrop() -> void:
	var s := backdrop.size
	if s.x <= 2.0 or s.y <= 2.0:
		return
	if _vignette_tex != null:
		backdrop.draw_texture_rect(_vignette_tex, Rect2(Vector2.ZERO, s), false)
	var center := s * 0.5
	var max_r := minf(s.x, s.y) * 0.48
	for i in range(6, 0, -1):
		var t := float(i) / 6.0
		var col := COLOR_VIOLET.lerp(COLOR_CYAN, 1.0 - t)
		col.a = pow(1.0 - t, 2.2) * 0.06
		backdrop.draw_circle(center, max_r * t, col)


func _draw_panel_chrome() -> void:
	var w := panel_chrome.size.x
	var h := panel_chrome.size.y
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
	var closed := PackedVector2Array([poly[0], poly[1], poly[2], poly[3], poly[4], poly[5], poly[0]])

	# Soft drop shadow
	var shadow_poly := PackedVector2Array()
	for pt in poly:
		shadow_poly.append(pt + Vector2(0.0, 12.0))
	panel_chrome.draw_colored_polygon(shadow_poly, Color(0.015, 0.008, 0.045, 0.52))

	# Obsidian-indigo translucent glass body
	panel_chrome.draw_polygon(poly, PackedColorArray([
		COLOR_PANEL_TOP, COLOR_PANEL_TOP, COLOR_PANEL_TOP.lerp(COLOR_PANEL_BOTTOM, 0.14),
		COLOR_PANEL_BOTTOM, COLOR_PANEL_BOTTOM, COLOR_PANEL_BOTTOM.lerp(COLOR_PANEL_TOP, 0.14),
	]))
	# Top subtle glass sheen
	panel_chrome.draw_line(Vector2(1.0, 3.5), Vector2(w - c - 2.0, 3.5), Color(0.92, 0.90, 1.0, 0.09), 1.0, true)
	# Crisp thin 1px silver-lavender border
	panel_chrome.draw_polyline(closed, COLOR_BORDER, 1.2, true)

	# Glowing electric cyan -> violet gradient accent stripe across top edge
	var segs := 32
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	var gcols := PackedColorArray()
	for i in segs + 1:
		var t := float(i) / float(segs)
		pts.append(Vector2(lerpf(0.0, w - c, t), 1.2))
		var col := COLOR_CYAN.lerp(COLOR_VIOLET, t)
		cols.append(col)
		gcols.append(Color(col.r, col.g, col.b, 0.28))
	panel_chrome.draw_polyline_colors(pts, gcols, 7.0, true)
	panel_chrome.draw_polyline_colors(pts, cols, 2.5, true)
	panel_chrome.draw_line(Vector2(w - c, 0.8), Vector2(w - 0.8, c), COLOR_VIOLET.lightened(0.25), 2.0, true)
	panel_chrome.draw_line(Vector2(0.8, h - c), Vector2(c, h - 0.8), Color(COLOR_CYAN.r, COLOR_CYAN.g, COLOR_CYAN.b, 0.65), 1.8, true)


func _draw_scan_dot() -> void:
	var c := scan_dot.size * 0.5
	var pulse := 0.5 + 0.5 * sin(_scan_pulse_time * 4.2)
	var col := COLOR_CYAN if _is_scanning_empty else COLOR_EMERALD
	if _is_scanning_empty:
		scan_dot.draw_circle(c, 3.2 + pulse * 3.8, Color(col.r, col.g, col.b, (1.0 - pulse) * 0.45))
	scan_dot.draw_circle(c, 3.2, col)


# ==============================================================================
# CONTROLS POPULATION & INTERACTION
# ==============================================================================

func _populate_color_swatches() -> void:
	for c in color_row.get_children():
		c.queue_free()
	for i in RaceConfig.PLAYER_COLORS.size():
		var col: Color = RaceConfig.PLAYER_COLORS[i]["color"]
		var is_sel := (i == RaceConfig.local_color_index)
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(30, 30)
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		ShowroomStyle.apply_empty_button_styles(btn)
		btn.tooltip_text = String(RaceConfig.PLAYER_COLORS[i]["name"])

		var sw := Control.new()
		sw.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		sw.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sw.draw.connect(func():
			var center := sw.size * 0.5
			if is_sel:
				sw.draw_arc(center, 13.5, 0.0, TAU, 28, Color(col.r, col.g, col.b, 0.45), 3.6, true)
				sw.draw_arc(center, 12.2, 0.0, TAU, 28, Color.WHITE, 2.0, true)
			sw.draw_circle(center, 9.2, col)
			if is_sel:
				sw.draw_line(center + Vector2(-3.6, 0.4), center + Vector2(-0.8, 3.2), Color("#0A0818"), 2.2, true)
				sw.draw_line(center + Vector2(-0.8, 3.2), center + Vector2(4.2, -2.8), Color("#0A0818"), 2.2, true)
		)
		btn.add_child(sw)
		var idx := i
		btn.pressed.connect(func():
			if has_node("/root/AudioManager"):
				AudioManager.play_ui_click()
			RaceConfig.local_color_index = idx
			LanManager.update_local_profile(name_input.text, idx, GameManager.selected_vehicle_index)
			_populate_color_swatches()
		)
		color_row.add_child(btn)


func _populate_mode_options() -> void:
	mode_option.clear()
	for m in RaceConfig.MODE_ORDER:
		mode_option.add_item(String(RaceConfig.get_mode_info(m)["id"]), int(m))
	mode_option.select(int(RaceConfig.selected_mode))


func _populate_track_options() -> void:
	track_option.clear()
	var allowed: Array = RaceConfig.get_mode_info(RaceConfig.selected_mode).get("allowed_tracks", ["circuit"])
	var sel_idx := 0
	for i in allowed.size():
		var tid := String(allowed[i])
		var tr := RaceConfig.get_track_info(tid)
		track_option.add_item(String(tr["name"]), i)
		track_option.set_item_metadata(i, tid)
		if tid == RaceConfig.selected_track_id:
			sel_idx = i
	track_option.select(sel_idx)


func _populate_drag_pills() -> void:
	for c in drag_pills.get_children():
		c.queue_free()
	var presets := [
		[RaceConfig.DragLength.SHORT, "SHORT 300M"],
		[RaceConfig.DragLength.MEDIUM, "MED 500M"],
		[RaceConfig.DragLength.LONG, "LONG 900M"],
	]
	for p in presets:
		var dl: RaceConfig.DragLength = p[0]
		var is_sel: bool = (RaceConfig.selected_drag_length == dl)
		var b := _make_segment_pill(String(p[1]), is_sel, COLOR_CORAL, not LanManager.is_host)
		b.pressed.connect(func():
			if not LanManager.is_host:
				return
			if has_node("/root/AudioManager"):
				AudioManager.play_ui_click()
			RaceConfig.selected_drag_length = dl
			_populate_drag_pills()
			LanManager.host_push_race_config()
		)
		drag_pills.add_child(b)


func _populate_laps_pills() -> void:
	for c in laps_pills.get_children():
		c.queue_free()
	for lap in [1, 3, 5]:
		var is_sel: bool = (RaceConfig.selected_laps == lap)
		var b := _make_segment_pill("%d LAP%s" % [lap, "S" if lap > 1 else ""], is_sel, COLOR_CYAN, not LanManager.is_host)
		b.pressed.connect(func():
			if not LanManager.is_host:
				return
			if has_node("/root/AudioManager"):
				AudioManager.play_ui_click()
			RaceConfig.selected_laps = lap
			_populate_laps_pills()
			LanManager.host_push_race_config()
		)
		laps_pills.add_child(b)


func _make_segment_pill(text_val: String, active: bool, accent: Color, disabled_flag: bool) -> Button:
	var b := Button.new()
	b.text = text_val
	b.disabled = disabled_flag
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(0, 34)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if not disabled_flag else Control.CURSOR_ARROW
	var st := StyleBoxFlat.new()
	st.bg_color = Color(accent.r, accent.g, accent.b, 0.28) if active else Color(0.04, 0.032, 0.09, 0.80)
	st.border_color = accent if active else Color(0.824, 0.784, 1.0, 0.18)
	st.set_border_width_all(2 if active else 1)
	st.set_corner_radius_all(7)
	b.add_theme_stylebox_override("normal", st)
	b.add_theme_stylebox_override("hover", st)
	b.add_theme_stylebox_override("focus", st)
	b.add_theme_stylebox_override("pressed", st)
	b.add_theme_stylebox_override("disabled", st)
	b.add_theme_font_override("font", _font_bold)
	b.add_theme_font_size_override("font_size", 11)
	b.add_theme_color_override("font_color", Color.WHITE if active else Color(0.75, 0.80, 0.90, 0.75))
	b.add_theme_color_override("font_disabled_color", Color.WHITE if active else Color(0.65, 0.70, 0.82, 0.45))
	return b


func _on_copy_ip_pressed() -> void:
	if has_node("/root/AudioManager"):
		AudioManager.play_ui_click()
	DisplayServer.clipboard_set(LanManager.get_local_lan_ip())
	copy_ip_button.text = "COPIED"
	_copy_reset_timer = 1.6


func _on_mode_selected(index: int) -> void:
	var mode_id := mode_option.get_item_id(index)
	RaceConfig.set_mode(mode_id as RaceConfig.Mode)
	_populate_track_options()
	_refresh_lobby_controls()
	if LanManager.is_host:
		LanManager.host_push_race_config()


func _on_track_selected(index: int) -> void:
	var tid := String(track_option.get_item_metadata(index))
	RaceConfig.selected_track_id = tid
	_refresh_lobby_controls()
	if LanManager.is_host:
		LanManager.host_push_race_config()


func _set_status(text: String, col: Color) -> void:
	status_label.text = text
	status_label.add_theme_color_override("font_color", col)
	status_bar.color = col
	ip_dot.color = COLOR_EMERALD if col != COLOR_CORAL else COLOR_CORAL


func _refresh_lobby_controls() -> void:
	var in_session := LanManager.is_connected_session
	start_race_button.visible = LanManager.is_host and in_session
	ready_button.visible = in_session and not LanManager.is_host
	var can_edit := LanManager.is_host
	mode_option.disabled = not can_edit
	track_option.disabled = not can_edit
	role_badge.text = "HOST CONTROLS" if can_edit else ("LOCKED BY HOST" if in_session else "HOST TO EDIT")
	role_badge.add_theme_color_override("font_color", COLOR_CYAN if can_edit else Color(0.65, 0.70, 0.85, 0.6))

	mode_option.select(int(RaceConfig.selected_mode))
	_populate_track_options()

	var tr := RaceConfig.get_track_info(RaceConfig.selected_track_id)
	track_meta_label.text = "%s   •   %s" % [String(tr["length_label"]), String(tr["theme"])]

	var show_drag_len := (RaceConfig.selected_mode == RaceConfig.Mode.DRAG) or (RaceConfig.selected_mode == RaceConfig.Mode.VS and RaceConfig.selected_track_id == "drag")
	var show_laps := (RaceConfig.selected_mode == RaceConfig.Mode.CIRCUIT) or (RaceConfig.selected_mode == RaceConfig.Mode.VS and RaceConfig.selected_track_id in ["circuit", "harbor"])
	drag_len_row.visible = show_drag_len
	laps_row.visible = show_laps
	_populate_drag_pills()
	_populate_laps_pills()

	# Update client Ready button appearance from synced players dict
	if not LanManager.is_host and in_session:
		var my_id := LanManager.get_local_peer_id()
		var me: Dictionary = LanManager.players.get(my_id, {})
		_style_ready_button(bool(me.get("ready", false)))


func _on_status_changed(text: String, is_error: bool) -> void:
	_set_status(text, COLOR_CORAL if is_error else COLOR_CYAN)
	_refresh_lobby_controls()


func _on_servers_updated(servers: Array) -> void:
	for c in servers_list.get_children():
		c.queue_free()
	_is_scanning_empty = servers.is_empty()
	if servers.is_empty():
		var empty_box := CenterContainer.new()
		empty_box.custom_minimum_size = Vector2(0, 74)
		var empty := Label.new()
		empty.text = "Scanning local Wi-Fi..."
		empty.add_theme_font_override("font", _font_meta)
		empty.add_theme_color_override("font_color", Color(0.65, 0.72, 0.88, 0.60))
		empty.add_theme_font_size_override("font_size", 12)
		empty_box.add_child(empty)
		servers_list.add_child(empty_box)
		return

	for s in servers:
		var card := Button.new()
		card.custom_minimum_size = Vector2(0, 56)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var st_n := StyleBoxFlat.new()
		st_n.bg_color = Color(0.055, 0.048, 0.125, 0.86)
		st_n.border_color = Color(0.219, 0.741, 0.973, 0.34)
		st_n.set_border_width_all(1)
		st_n.border_width_left = 3
		st_n.set_corner_radius_all(8)
		st_n.content_margin_left = 12
		st_n.content_margin_right = 12
		var st_h := st_n.duplicate() as StyleBoxFlat
		st_h.bg_color = Color(0.095, 0.082, 0.215, 0.95)
		st_h.border_color = COLOR_CYAN
		card.add_theme_stylebox_override("normal", st_n)
		card.add_theme_stylebox_override("hover", st_h)
		card.add_theme_stylebox_override("pressed", st_h)
		card.add_theme_stylebox_override("focus", st_h)

		var row := HBoxContainer.new()
		row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		row.offset_left = 12
		row.offset_right = -12
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		card.add_child(row)

		var info_v := VBoxContainer.new()
		info_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info_v.alignment = BoxContainer.ALIGNMENT_CENTER
		info_v.add_theme_constant_override("separation", 1)
		info_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(info_v)

		var h_lbl := Label.new()
		h_lbl.text = String(s.get("host_name", "HOST"))
		h_lbl.add_theme_font_override("font", _font_bold)
		h_lbl.add_theme_font_size_override("font_size", 13)
		h_lbl.add_theme_color_override("font_color", Color.WHITE)
		h_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		info_v.add_child(h_lbl)

		var tid := String(s.get("track", "circuit"))
		var tr_name := String(RaceConfig.get_track_info(tid).get("name", tid.to_upper()))
		var m_lbl := Label.new()
		m_lbl.text = "%s  •  %s" % [String(s.get("mode", "CIRCUIT")), tr_name]
		m_lbl.add_theme_font_override("font", _font_meta)
		m_lbl.add_theme_font_size_override("font_size", 10)
		m_lbl.add_theme_color_override("font_color", COLOR_CYAN)
		m_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		info_v.add_child(m_lbl)

		var count_pill := PanelContainer.new()
		count_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		count_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var cp_sb := StyleBoxFlat.new()
		cp_sb.bg_color = Color(0.176, 0.831, 0.749, 0.16)
		cp_sb.border_color = Color(0.176, 0.831, 0.749, 0.55)
		cp_sb.set_border_width_all(1)
		cp_sb.set_corner_radius_all(10)
		cp_sb.content_margin_left = 8
		cp_sb.content_margin_right = 8
		cp_sb.content_margin_top = 2
		cp_sb.content_margin_bottom = 2
		count_pill.add_theme_stylebox_override("panel", cp_sb)
		var c_lbl := Label.new()
		c_lbl.text = "%d/%d" % [int(s.get("players", 1)), int(s.get("max_players", 4))]
		c_lbl.add_theme_font_override("font", _font_bold)
		c_lbl.add_theme_font_size_override("font_size", 11)
		c_lbl.add_theme_color_override("font_color", COLOR_EMERALD)
		count_pill.add_child(c_lbl)
		row.add_child(count_pill)

		var target_ip := String(s.get("ip", ""))
		var target_port := int(s.get("port", LanManager.game_port))
		card.pressed.connect(func():
			if has_node("/root/AudioManager"):
				AudioManager.play_ui_click()
			ip_input.text = target_ip
			LanManager.update_local_profile(name_input.text, RaceConfig.local_color_index, GameManager.selected_vehicle_index)
			LanManager.join_game(target_ip, target_port)
		)
		servers_list.add_child(card)


func _on_lobby_updated(player_list: Array) -> void:
	_refresh_lobby_controls()
	player_count_label.text = "%d / 4 CONNECTED" % player_list.size()

	for c in slots_grid.get_children():
		c.queue_free()

	for slot_idx in 4:
		var found: Dictionary = {}
		for p in player_list:
			if int(p.get("slot", -1)) == slot_idx:
				found = p
				break

		var slot_card := PanelContainer.new()
		slot_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slot_card.custom_minimum_size = Vector2(0, 96)

		var st := StyleBoxFlat.new()
		st.set_corner_radius_all(10)
		st.content_margin_left = 14
		st.content_margin_right = 14
		st.content_margin_top = 12
		st.content_margin_bottom = 12

		if found.is_empty():
			st.bg_color = Color(0.045, 0.038, 0.105, 0.52)
			st.border_color = Color(0.824, 0.784, 1.0, 0.14)
			st.set_border_width_all(1)
			slot_card.add_theme_stylebox_override("panel", st)

			var v_empty := VBoxContainer.new()
			v_empty.alignment = BoxContainer.ALIGNMENT_CENTER
			v_empty.add_theme_constant_override("separation", 4)
			slot_card.add_child(v_empty)

			var num_lbl := Label.new()
			num_lbl.text = "%02d" % (slot_idx + 1)
			num_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			num_lbl.add_theme_font_override("font", _font_hero)
			num_lbl.add_theme_font_size_override("font_size", 22)
			num_lbl.add_theme_color_override("font_color", Color(0.60, 0.68, 0.85, 0.24))
			v_empty.add_child(num_lbl)

			var wait_lbl := Label.new()
			wait_lbl.text = "WAITING FOR PLAYER"
			wait_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			wait_lbl.add_theme_font_override("font", _font_meta)
			wait_lbl.add_theme_font_size_override("font_size", 10)
			wait_lbl.add_theme_color_override("font_color", Color(0.60, 0.66, 0.80, 0.44))
			v_empty.add_child(wait_lbl)
		else:
			var col_idx := int(found.get("color_index", 0))
			var col: Color = RaceConfig.PLAYER_COLORS[posmod(col_idx, RaceConfig.PLAYER_COLORS.size())]["color"]
			var is_host_slot := int(found.get("id", 0)) == 1
			var is_rdy := bool(found.get("ready", false))

			st.bg_color = Color(0.080, 0.068, 0.175, 0.88)
			st.border_color = Color(col.r, col.g, col.b, 0.50)
			st.set_border_width_all(1)
			st.border_width_left = 4
			st.shadow_color = Color(col.r, col.g, col.b, 0.16)
			st.shadow_size = 8
			slot_card.add_theme_stylebox_override("panel", st)

			var h_row := HBoxContainer.new()
			h_row.add_theme_constant_override("separation", 12)
			h_row.alignment = BoxContainer.ALIGNMENT_CENTER
			slot_card.add_child(h_row)

			# Circular driver color avatar badge
			var av := Control.new()
			av.custom_minimum_size = Vector2(40, 40)
			av.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			var init_txt := String(found.get("name", "R")).substr(0, 1).to_upper()
			av.draw.connect(func():
				var ctr := av.size * 0.5
				av.draw_circle(ctr, 19.0, Color(col.r, col.g, col.b, 0.24))
				av.draw_arc(ctr, 19.0, 0.0, TAU, 28, col, 2.0, true)
				var fsz := 16
				var sz := _font_hero.get_string_size(init_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz)
				av.draw_string(_font_hero, Vector2(ctr.x - sz.x * 0.5, ctr.y + sz.y * 0.30), init_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, Color.WHITE)
			)
			h_row.add_child(av)

			var info_col := VBoxContainer.new()
			info_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			info_col.alignment = BoxContainer.ALIGNMENT_CENTER
			info_col.add_theme_constant_override("separation", 5)
			h_row.add_child(info_col)

			var name_row := HBoxContainer.new()
			name_row.add_theme_constant_override("separation", 6)
			info_col.add_child(name_row)

			var nm := Label.new()
			nm.text = String(found.get("name", "RACER"))
			nm.add_theme_font_override("font", _font_bold)
			nm.add_theme_font_size_override("font_size", 14)
			nm.add_theme_color_override("font_color", Color.WHITE)
			nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			name_row.add_child(nm)

			var badges_row := HBoxContainer.new()
			badges_row.add_theme_constant_override("separation", 6)
			info_col.add_child(badges_row)

			if is_host_slot:
				badges_row.add_child(_make_mini_badge("HOST", COLOR_GOLD))
			badges_row.add_child(_make_mini_badge("READY" if is_rdy else "NOT READY", COLOR_EMERALD if is_rdy else Color("#64748B")))

		slots_grid.add_child(slot_card)


func _make_mini_badge(txt: String, col: Color) -> PanelContainer:
	var pc := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(col.r, col.g, col.b, 0.20)
	sb.border_color = Color(col.r, col.g, col.b, 0.72)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 7
	sb.content_margin_right = 7
	sb.content_margin_top = 1
	sb.content_margin_bottom = 1
	pc.add_theme_stylebox_override("panel", sb)
	var lbl := Label.new()
	lbl.text = txt
	lbl.add_theme_font_override("font", _font_bold)
	lbl.add_theme_font_size_override("font_size", 9)
	lbl.add_theme_color_override("font_color", col.lightened(0.32))
	pc.add_child(lbl)
	return pc
