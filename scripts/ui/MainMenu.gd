extends Control

## 3D Garage Showroom Hub main menu controller.

const RACE_SCENE_PATH := "res://scenes/main/Main.tscn"
const MODE_SELECTOR_SCENE := preload("res://scenes/ui/ModeSelectorOverlay.tscn")
const LAN_LOBBY_SCENE := preload("res://scenes/ui/LanLobbyOverlay.tscn")
const ACHIEVEMENTS_SCENE := preload("res://scenes/ui/AchievementsOverlay.tscn")
const ShowroomStage := preload("res://scripts/ui/ShowroomStage.gd")
const ICON_NETWORK := preload("res://assets/ui/icons/icon_network.svg")
const PEDESTAL_TOP_Y := 0.34
const PEDESTAL_RADIUS := 3.55
const CAR_INITIAL_YAW := -0.58       # Heroic 3/4 front-left angle facing the camera
const IDLE_SPIN_SPEED := 0.16        # Gentle turntable spin (rad/s)
const DRAG_SENSITIVITY := 0.0085
const SPIN_DAMPING := 3.4
const ENTRANCE_DURATION := 0.36
const HOVER_DURATION := 0.14

@export_group("Default Player Profile")
@export var default_player_name: String = "STREET RACER"
@export var default_level: int = 12
@export_range(0.0, 1.0) var default_xp_progress: float = 0.68
@export var default_trophies: int = 1250
@export var default_gems: int = 420
@export var default_coins: int = 28500
@export var default_tokens: int = 18

@onready var viewport_container: SubViewportContainer = %ShowroomViewportContainer
@onready var showroom_viewport: SubViewport = %ShowroomViewport
@onready var stage_root: Node3D = %StageRoot

@onready var hud_layer: Control = %HudLayer
@onready var top_bar: Control = %TopBar
@onready var left_rail: Control = %LeftRail
@onready var right_rail: Control = %RightRail
@onready var bottom_dock: Control = %BottomDock
@onready var bottom_dock_chrome: ShowroomChrome = %BottomDockChrome

@onready var trophies_value_label: Label = %TrophiesValueLabel
@onready var level_value_label: Label = %LevelValueLabel
@onready var gems_value_label: Label = %GemsValueLabel
@onready var coins_value_label: Label = %CoinsValueLabel
@onready var tokens_value_label: Label = %TokensValueLabel

@onready var player_name_label: Label = %PlayerNameLabel
@onready var xp_fill: ColorRect = %XpFill
@onready var xp_meta_label: Label = %XpMetaLabel

@onready var vehicle_badge: PanelContainer = %VehicleBadge
@onready var vehicle_name_label: Label = %VehicleNameLabel
@onready var vehicle_class_label: Label = %VehicleClassLabel
@onready var vehicle_index_label: Label = %VehicleIndexLabel

@onready var level_button: Button = %LevelButton
@onready var shop_button: Button = %ShopButton
@onready var profile_button: Button = %ProfileButton
@onready var reward_badge_button: Button = %RewardBadgeButton
@onready var event_badge_button: Button = %EventBadgeButton
@onready var leaderboard_button: Button = %LeaderboardButton
@onready var notifications_button: Button = %NotificationsButton
@onready var settings_button: Button = %SettingsButton
@onready var race_button: Button = %RaceButton
@onready var garage_button: Button = %GarageButton
@onready var challenges_button: Button = %ChallengesButton
@onready var career_button: Button = %CareerButton

@onready var toast_panel: PanelContainer = %ToastPanel
@onready var toast_label: Label = %ToastLabel
@onready var settings_overlay: SettingsOverlay = %SettingsOverlay

var _showroom_stage: ShowroomStage
var _menu_yaw := -0.55
var _turntable: Node3D
var _car_slot: Node3D
var _current_car: Node3D
var _showroom_camera: Camera3D
var _is_dragging: bool = false
var _last_drag_x: float = 0.0
var _spin_velocity: float = IDLE_SPIN_SPEED
var _camera_time: float = 0.0
var _active_tab: Button

var _all_buttons: Array[Button] = []
var _button_tweens: Dictionary = {}
var _toast_tween: Tween
var _car_swap_tween: Tween

var _font_hero: FontVariation
var _font_bold: FontVariation
var _font_meta: FontVariation
var _multiplayer_button: Button
var _mode_selector_overlay: Control
var _lan_lobby_overlay: Control
var _achievements_overlay: Control
var _trophy_button: Button
var _feature_overlay: Control
var _feature_content: VBoxContainer
var _feature_overlay_closing: bool = false
var _feature_return_focus: Button

const SHOP_PAINTS := [
	{"id": "icy_cyan", "name": "ICY CYAN", "color": Color("#38BDF8"), "price": 1200},
	{"id": "electric_violet", "name": "ELECTRIC VIOLET", "color": Color("#A855F7"), "price": 1800},
	{"id": "solar_gold", "name": "SOLAR GOLD", "color": Color("#FACC15"), "price": 2400},
	{"id": "hot_coral", "name": "HOT CORAL", "color": Color("#FB7185"), "price": 1500},
	{"id": "mint_teal", "name": "MINT TEAL", "color": Color("#2DD4BF"), "price": 1600},
	{"id": "obsidian_pearl", "name": "OBSIDIAN PEARL", "color": Color("#E2E8F0"), "price": 12, "currency": "gems"},
]


func _ready() -> void:
	GameManager.set_state(GameManager.GameState.MAIN_MENU)

	_all_buttons = [
		level_button,
		shop_button,
		profile_button,
		reward_badge_button,
		event_badge_button,
		leaderboard_button,
		notifications_button,
		settings_button,
		race_button,
		garage_button,
		challenges_button,
		career_button,
	]

	_setup_typography_and_theme()
	_populate_profile_and_currencies()
	_setup_showroom_3d()
	_load_selected_vehicle(false)
	_setup_feature_overlays()
	_setup_buttons()
	_setup_focus_navigation()
	_connect_signals()
	_play_entrance_animation()
	if has_node("/root/AudioManager"):
		AudioManager.play_menu_music()

	race_button.call_deferred("grab_focus")


func _process(delta: float) -> void:
	if _showroom_stage == null:
		return

	_camera_time += delta
	var sway_y := cos(_camera_time * 0.35) * 0.015
	if not _is_dragging:
		_menu_yaw -= _spin_velocity * delta
		_spin_velocity = lerpf(_spin_velocity, IDLE_SPIN_SPEED * 0.45, minf(delta * SPIN_DAMPING, 1.0))
	_showroom_stage.set_camera_orbit(_menu_yaw, 0.14 + sway_y, 5.6, 42.0, 0.65)


func _setup_typography_and_theme() -> void:
	_font_hero = ShowroomStyle.make_font(0.82, ShowroomStyle.ITALIC_SKEW_HERO, 2)
	_font_bold = ShowroomStyle.make_font(0.65, ShowroomStyle.ITALIC_SKEW_SUB, 1)
	_font_meta = ShowroomStyle.make_font(0.45, -0.10, 1)

	for val_lbl in [trophies_value_label, gems_value_label, coins_value_label, tokens_value_label]:
		val_lbl.add_theme_font_override("font", _font_bold)
		val_lbl.add_theme_color_override("font_color", ShowroomStyle.TEXT_PRIMARY)
		ShowroomStyle.style_label_shadow(val_lbl, Vector2i(0, 1), 2)

	level_value_label.add_theme_font_override("font", _font_bold)
	level_value_label.add_theme_color_override("font_color", ShowroomStyle.TEXT_PRIMARY)
	ShowroomStyle.style_label_shadow(level_value_label, Vector2i(0, 1), 2)

	var shop_lbl := shop_button.get_node("Row/Label") as Label
	shop_lbl.add_theme_font_override("font", _font_meta)
	shop_lbl.add_theme_color_override("font_color", ShowroomStyle.TEXT_PRIMARY)

	player_name_label.add_theme_font_override("font", _font_bold)
	player_name_label.add_theme_color_override("font_color", ShowroomStyle.TEXT_PRIMARY)
	ShowroomStyle.style_label_shadow(player_name_label, Vector2i(0, 1), 2)

	xp_meta_label.add_theme_font_override("font", _font_meta)
	xp_meta_label.add_theme_color_override("font_color", ShowroomStyle.TEXT_SECONDARY)

	for badge_btn in [reward_badge_button, event_badge_button]:
		var lbl := badge_btn.get_node("Row/Label") as Label
		lbl.add_theme_font_override("font", _font_bold)
		lbl.add_theme_color_override("font_color", ShowroomStyle.TEXT_PRIMARY)
		ShowroomStyle.style_label_shadow(lbl, Vector2i(0, 1), 2)

	var race_lbl := race_button.get_node("Row/Label") as Label
	race_lbl.add_theme_font_override("font", _font_hero)
	race_lbl.add_theme_color_override("font_color", ShowroomStyle.TEXT_PRIMARY)
	ShowroomStyle.style_label_shadow(race_lbl, Vector2i(0, 2), 6)

	for tab_btn in [garage_button, challenges_button, career_button]:
		var lbl := tab_btn.get_node("Row/Label") as Label
		lbl.add_theme_font_override("font", _font_bold)
		lbl.add_theme_color_override("font_color", ShowroomStyle.TEXT_PRIMARY)
		ShowroomStyle.style_label_shadow(lbl, Vector2i(0, 2), 4)

	vehicle_badge.add_theme_stylebox_override(
		"panel",
		ShowroomStyle.make_glass_panel_style(
			Color(0.055, 0.043, 0.118, 0.72),
			Color(0.357, 0.682, 0.910, 0.36),
			1,
			17,
			18.0,
			5.0
		)
	)
	vehicle_name_label.add_theme_font_override("font", _font_bold)
	vehicle_name_label.add_theme_color_override("font_color", ShowroomStyle.TEXT_PRIMARY)
	vehicle_class_label.add_theme_font_override("font", _font_meta)
	vehicle_class_label.add_theme_color_override("font_color", ShowroomStyle.SKY_CYAN)
	vehicle_index_label.add_theme_font_override("font", _font_meta)
	vehicle_index_label.add_theme_color_override("font_color", ShowroomStyle.TEXT_SECONDARY)

	toast_panel.add_theme_stylebox_override("panel", ShowroomStyle.make_toast_style())
	toast_label.add_theme_font_override("font", _font_bold)
	toast_label.add_theme_color_override("font_color", ShowroomStyle.TEXT_PRIMARY)
	toast_panel.modulate.a = 0.0


func _populate_profile_and_currencies() -> void:
	var profile: Dictionary = ProfileManager.profile
	var level := int(profile.get("level", default_level))
	var xp := int(profile.get("xp", level * 1000))
	var progress := float(xp % 1000) / 1000.0
	trophies_value_label.text = _format_int(int(profile.get("trophies", default_trophies)))
	level_value_label.text = "LVL %d" % level
	gems_value_label.text = _format_int(int(profile.get("gems", default_gems)))
	coins_value_label.text = _format_int(int(profile.get("coins", default_coins)))
	tokens_value_label.text = _format_int(int(profile.get("tokens", default_tokens)))
	player_name_label.text = default_player_name.to_upper()
	xp_fill.anchor_right = clampf(progress, 0.05, 1.0)
	xp_meta_label.text = "LEVEL %d  •  %d%% XP" % [level, roundi(progress * 100.0)]


func _format_int(value: int) -> String:
	var s := str(value)
	var out := ""
	var count := 0
	for i in range(s.length() - 1, -1, -1):
		if count > 0 and count % 3 == 0:
			out = "," + out
		out = s[i] + out
		count += 1
	return out


# ==============================================================================
# 3D SHOWROOM TURNTABLE & VEHICLE AABB GROUNDING
# ==============================================================================

func _setup_showroom_3d() -> void:
	if showroom_viewport != null and showroom_viewport.get_parent() == viewport_container:
		viewport_container.remove_child(showroom_viewport)
		showroom_viewport.queue_free()
	_showroom_stage = ShowroomStage.get_or_create(get_tree())
	if _showroom_stage != null:
		_showroom_stage.attach_to(viewport_container)
		_showroom_stage.set_camera_orbit(_menu_yaw, 0.14, 5.6, 42.0, 0.65)
		_turntable = _showroom_stage.car_root
		_car_slot = _showroom_stage.car_root
		_showroom_camera = _showroom_stage.camera


func _build_pedestal(parent: Node3D) -> void:
	# Lower beveled steel-blue skirt.
	var base_mesh := CylinderMesh.new()
	base_mesh.top_radius = PEDESTAL_RADIUS + 0.14
	base_mesh.bottom_radius = PEDESTAL_RADIUS + 0.36
	base_mesh.height = 0.14
	base_mesh.radial_segments = 64

	var base_mat := StandardMaterial3D.new()
	base_mat.albedo_color = Color("#1F4F7C")
	base_mat.metallic = 0.65
	base_mat.roughness = 0.32
	base_mat.emission_enabled = true
	base_mat.emission = Color("#2D6DA3")
	base_mat.emission_energy_multiplier = 0.35

	var base_inst := MeshInstance3D.new()
	base_inst.name = "PedestalBase"
	base_inst.mesh = base_mesh
	base_inst.material_override = base_mat
	base_inst.position.y = 0.07
	parent.add_child(base_inst)

	# Main glossy icy-blue turntable cylinder.
	var main_mesh := CylinderMesh.new()
	main_mesh.top_radius = PEDESTAL_RADIUS
	main_mesh.bottom_radius = PEDESTAL_RADIUS + 0.06
	main_mesh.height = 0.22
	main_mesh.radial_segments = 64

	var main_mat := StandardMaterial3D.new()
	main_mat.albedo_color = Color("#6CC4FF")
	main_mat.metallic = 0.28
	main_mat.roughness = 0.18
	main_mat.clearcoat_enabled = true
	main_mat.clearcoat = 0.65
	main_mat.clearcoat_roughness = 0.14
	main_mat.emission_enabled = true
	main_mat.emission = Color("#3E8EC7")
	main_mat.emission_energy_multiplier = 0.28

	var main_inst := MeshInstance3D.new()
	main_inst.name = "PedestalDeck"
	main_inst.mesh = main_mesh
	main_inst.material_override = main_mat
	main_inst.position.y = PEDESTAL_TOP_Y - 0.11
	parent.add_child(main_inst)

	# Glowing electric-cyan perimeter rim ring.
	var rim_mesh := TorusMesh.new()
	rim_mesh.inner_radius = PEDESTAL_RADIUS - 0.06
	rim_mesh.outer_radius = PEDESTAL_RADIUS + 0.05
	rim_mesh.rings = 64
	rim_mesh.ring_segments = 16

	var rim_mat := StandardMaterial3D.new()
	rim_mat.albedo_color = Color("#A8E6FF")
	rim_mat.roughness = 0.15
	rim_mat.emission_enabled = true
	rim_mat.emission = Color("#5CC8FF")
	rim_mat.emission_energy_multiplier = 1.65

	var rim_inst := MeshInstance3D.new()
	rim_inst.name = "PedestalGlowRim"
	rim_inst.mesh = rim_mesh
	rim_inst.material_override = rim_mat
	rim_inst.position.y = PEDESTAL_TOP_Y - 0.005
	parent.add_child(rim_inst)

	# Soft inner concentric accent ring on the top surface.
	var inner_ring_mesh := TorusMesh.new()
	inner_ring_mesh.inner_radius = 2.66
	inner_ring_mesh.outer_radius = 2.71
	inner_ring_mesh.rings = 64
	inner_ring_mesh.ring_segments = 12

	var inner_mat := StandardMaterial3D.new()
	inner_mat.albedo_color = Color("#CBEBFF")
	inner_mat.emission_enabled = true
	inner_mat.emission = Color("#4FC3F7")
	inner_mat.emission_energy_multiplier = 0.85

	var inner_inst := MeshInstance3D.new()
	inner_inst.name = "PedestalInnerRing"
	inner_inst.mesh = inner_ring_mesh
	inner_inst.material_override = inner_mat
	inner_inst.position.y = PEDESTAL_TOP_Y + 0.003
	parent.add_child(inner_inst)

	# Soft grounded contact-shadow quad under the hero car.
	var shadow_quad := QuadMesh.new()
	shadow_quad.size = Vector2(3.1, 5.4)
	var shadow_mat := StandardMaterial3D.new()
	shadow_mat.albedo_texture = _make_contact_shadow_texture()
	shadow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shadow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shadow_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	var shadow_inst := MeshInstance3D.new()
	shadow_inst.name = "ContactShadow"
	shadow_inst.mesh = shadow_quad
	shadow_inst.material_override = shadow_mat
	shadow_inst.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	shadow_inst.position.y = PEDESTAL_TOP_Y + 0.006
	parent.add_child(shadow_inst)


func _make_contact_shadow_texture() -> ImageTexture:
	var w := 64
	var h := 64
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var center := Vector2(31.5, 31.5)
	for y in h:
		for x in w:
			var d := Vector2((x - center.x) / 30.0, (y - center.y) / 30.0).length()
			var alpha := pow(clampf(1.0 - d, 0.0, 1.0), 1.9) * 0.52
			img.set_pixel(x, y, Color(0.02, 0.04, 0.10, alpha))
	return ImageTexture.create_from_image(img)


func _load_selected_vehicle(animate: bool) -> void:
	var catalog := GameManager.VEHICLE_CATALOG
	var index := posmod(GameManager.selected_vehicle_index, maxi(catalog.size(), 1))
	var profile: Dictionary = catalog[index] if not catalog.is_empty() else {
		"name": "SHOWROOM CAR",
		"class": "CONCEPT",
		"path": "",
	}

	vehicle_name_label.text = String(profile.get("name", "VEHICLE"))
	vehicle_class_label.text = String(profile.get("class", "SPORTS"))
	vehicle_index_label.text = "%02d / %02d" % [index + 1, maxi(catalog.size(), 1)]

	if _showroom_stage != null:
		_showroom_stage.show_car(index, ProfileManager.profile)
		_current_car = _showroom_stage.car_root
		if animate:
			_spin_velocity = 1.15
		return


func _compute_hierarchy_aabb(node: Node, parent_xform: Transform3D) -> AABB:
	var local_xform := parent_xform
	if node is Node3D:
		local_xform = parent_xform * (node as Node3D).transform

	var combined := AABB()
	var has_aabb := false

	if node is MeshInstance3D:
		var mesh_inst := node as MeshInstance3D
		if mesh_inst.mesh != null:
			var mesh_bounds := _transform_aabb(mesh_inst.get_aabb(), local_xform)
			combined = mesh_bounds
			has_aabb = true

	for child in node.get_children():
		var child_bounds := _compute_hierarchy_aabb(child, local_xform)
		if child_bounds.size.length_squared() > 0.0001:
			if not has_aabb:
				combined = child_bounds
				has_aabb = true
			else:
				combined = combined.merge(child_bounds)

	return combined if has_aabb else AABB()


func _transform_aabb(aabb: AABB, xform: Transform3D) -> AABB:
	var corners: Array[Vector3] = [
		aabb.position,
		aabb.position + Vector3(aabb.size.x, 0.0, 0.0),
		aabb.position + Vector3(0.0, aabb.size.y, 0.0),
		aabb.position + Vector3(0.0, 0.0, aabb.size.z),
		aabb.position + Vector3(aabb.size.x, aabb.size.y, 0.0),
		aabb.position + Vector3(aabb.size.x, 0.0, aabb.size.z),
		aabb.position + Vector3(0.0, aabb.size.y, aabb.size.z),
		aabb.position + aabb.size,
	]
	var min_v := xform * corners[0]
	var max_v := min_v
	for i in range(1, corners.size()):
		var p := xform * corners[i]
		min_v = min_v.min(p)
		max_v = max_v.max(p)
	return AABB(min_v, max_v - min_v)


func _create_fallback_vehicle() -> Node3D:
	var root := Node3D.new()
	var body := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(1.85, 0.72, 4.2)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#38BDF8")
	mat.metallic = 0.6
	mat.roughness = 0.25
	body.mesh = box
	body.material_override = mat
	body.position.y = 0.56
	root.add_child(body)
	return root


func _input(event: InputEvent) -> void:
	if _feature_overlay != null and is_instance_valid(_feature_overlay) and _feature_overlay.visible:
		if event.is_action_pressed(&"ui_cancel") or event.is_action_pressed(&"pause"):
			_close_feature_overlay()
			get_viewport().set_input_as_handled()
			return
	if _is_dragging and event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed:
			_is_dragging = false
	elif _is_dragging and event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if not st.pressed:
			_is_dragging = false


func _on_viewport_gui_input(event: InputEvent) -> void:
	if _any_overlay_visible():
		return

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_is_dragging = mb.pressed
			if _is_dragging:
				_last_drag_x = mb.position.x
				_spin_velocity = 0.0
	elif event is InputEventMouseMotion and _is_dragging:
		var mm := event as InputEventMouseMotion
		var dx := mm.relative.x
		_menu_yaw -= dx * DRAG_SENSITIVITY
		_spin_velocity = clampf(dx * 0.42, -5.5, 5.5)
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		_is_dragging = st.pressed
		_last_drag_x = st.position.x
		if _is_dragging:
			_spin_velocity = 0.0
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		_menu_yaw -= sd.relative.x * DRAG_SENSITIVITY
		_spin_velocity = clampf(sd.relative.x * 0.42, -5.5, 5.5)


# ==============================================================================
# CONTROLS, ANIMATIONS, & NAVIGATION
# ==============================================================================

func _setup_buttons() -> void:
	for btn in _all_buttons:
		ShowroomStyle.apply_empty_button_styles(btn)
		btn.resized.connect(_center_button_pivot.bind(btn))
		_center_button_pivot(btn)
		btn.mouse_entered.connect(_on_button_mouse_entered.bind(btn))
		btn.mouse_exited.connect(_on_button_mouse_exited.bind(btn))
		btn.focus_entered.connect(_on_button_state_changed.bind(btn, true))
		btn.focus_exited.connect(_on_button_state_changed.bind(btn, false))


func _center_button_pivot(btn: Button) -> void:
	btn.pivot_offset = btn.size * 0.5


func _setup_focus_navigation() -> void:
	# Bottom dock horizontal flow.
	race_button.focus_neighbor_right = race_button.get_path_to(garage_button)
	race_button.focus_neighbor_left = race_button.get_path_to(career_button)
	if _multiplayer_button != null:
		garage_button.focus_neighbor_left = garage_button.get_path_to(race_button)
		garage_button.focus_neighbor_right = garage_button.get_path_to(_multiplayer_button)
		_multiplayer_button.focus_neighbor_left = _multiplayer_button.get_path_to(garage_button)
		_multiplayer_button.focus_neighbor_right = _multiplayer_button.get_path_to(challenges_button)
		_multiplayer_button.focus_neighbor_top = _multiplayer_button.get_path_to(leaderboard_button)
		challenges_button.focus_neighbor_left = challenges_button.get_path_to(_multiplayer_button)
	else:
		garage_button.focus_neighbor_left = garage_button.get_path_to(race_button)
		garage_button.focus_neighbor_right = garage_button.get_path_to(challenges_button)
		challenges_button.focus_neighbor_left = challenges_button.get_path_to(garage_button)
	challenges_button.focus_neighbor_right = challenges_button.get_path_to(career_button)
	career_button.focus_neighbor_left = career_button.get_path_to(challenges_button)
	career_button.focus_neighbor_right = career_button.get_path_to(race_button)

	# Up from bottom dock reaches rails.
	race_button.focus_neighbor_top = race_button.get_path_to(event_badge_button)
	garage_button.focus_neighbor_top = garage_button.get_path_to(profile_button)
	challenges_button.focus_neighbor_top = challenges_button.get_path_to(leaderboard_button)
	career_button.focus_neighbor_top = career_button.get_path_to(settings_button)

	# Left rail vertical flow.
	level_button.focus_neighbor_bottom = level_button.get_path_to(profile_button)
	level_button.focus_neighbor_right = level_button.get_path_to(shop_button)
	shop_button.focus_neighbor_left = shop_button.get_path_to(level_button)
	shop_button.focus_neighbor_bottom = shop_button.get_path_to(leaderboard_button)

	profile_button.focus_neighbor_top = profile_button.get_path_to(level_button)
	profile_button.focus_neighbor_bottom = profile_button.get_path_to(reward_badge_button)
	profile_button.focus_neighbor_right = profile_button.get_path_to(leaderboard_button)
	reward_badge_button.focus_neighbor_top = reward_badge_button.get_path_to(profile_button)
	reward_badge_button.focus_neighbor_bottom = reward_badge_button.get_path_to(event_badge_button)
	reward_badge_button.focus_neighbor_right = reward_badge_button.get_path_to(notifications_button)
	event_badge_button.focus_neighbor_top = event_badge_button.get_path_to(reward_badge_button)
	event_badge_button.focus_neighbor_bottom = event_badge_button.get_path_to(race_button)
	event_badge_button.focus_neighbor_right = event_badge_button.get_path_to(settings_button)

	# Right rail vertical flow.
	leaderboard_button.focus_neighbor_top = leaderboard_button.get_path_to(shop_button)
	leaderboard_button.focus_neighbor_bottom = leaderboard_button.get_path_to(notifications_button)
	leaderboard_button.focus_neighbor_left = leaderboard_button.get_path_to(profile_button)
	notifications_button.focus_neighbor_top = notifications_button.get_path_to(leaderboard_button)
	notifications_button.focus_neighbor_bottom = notifications_button.get_path_to(settings_button)
	notifications_button.focus_neighbor_left = notifications_button.get_path_to(reward_badge_button)
	settings_button.focus_neighbor_top = settings_button.get_path_to(notifications_button)
	settings_button.focus_neighbor_bottom = settings_button.get_path_to(career_button)
	settings_button.focus_neighbor_left = settings_button.get_path_to(event_badge_button)


func _connect_signals() -> void:
	viewport_container.gui_input.connect(_on_viewport_gui_input)
	race_button.pressed.connect(_on_race_pressed)
	garage_button.pressed.connect(_on_garage_pressed)
	challenges_button.pressed.connect(_on_challenges_pressed)
	career_button.pressed.connect(_on_career_pressed)
	if _multiplayer_button != null:
		_multiplayer_button.pressed.connect(_on_multiplayer_pressed)

	level_button.pressed.connect(_on_achievements_pressed)
	profile_button.pressed.connect(_on_profile_pressed)
	shop_button.pressed.connect(_on_shop_pressed)
	reward_badge_button.pressed.connect(_on_daily_reward_pressed)
	event_badge_button.pressed.connect(_on_career_pressed)
	leaderboard_button.pressed.connect(_on_leaderboard_pressed)
	notifications_button.pressed.connect(_on_news_pressed)
	settings_button.pressed.connect(_on_settings_pressed)
	settings_overlay.closed.connect(_on_settings_closed)
	ProfileManager.profile_changed.connect(_refresh_profile_ui)


func _play_entrance_animation() -> void:
	var top_end := top_bar.position
	var left_end := left_rail.position
	var right_end := right_rail.position
	var bottom_end := bottom_dock.position

	top_bar.modulate.a = 0.0
	left_rail.modulate.a = 0.0
	right_rail.modulate.a = 0.0
	bottom_dock.modulate.a = 0.0
	vehicle_badge.modulate.a = 0.0

	top_bar.position.y -= 22.0
	left_rail.position.x -= 28.0
	right_rail.position.x += 28.0
	bottom_dock.position.y += 28.0

	var tw := create_tween()
	tw.set_parallel(true)
	tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(top_bar, "modulate:a", 1.0, ENTRANCE_DURATION)
	tw.tween_property(top_bar, "position", top_end, ENTRANCE_DURATION)
	tw.tween_property(left_rail, "modulate:a", 1.0, ENTRANCE_DURATION).set_delay(0.05)
	tw.tween_property(left_rail, "position", left_end, ENTRANCE_DURATION).set_delay(0.05)
	tw.tween_property(right_rail, "modulate:a", 1.0, ENTRANCE_DURATION).set_delay(0.08)
	tw.tween_property(right_rail, "position", right_end, ENTRANCE_DURATION).set_delay(0.08)
	tw.tween_property(bottom_dock, "modulate:a", 1.0, ENTRANCE_DURATION).set_delay(0.04)
	tw.tween_property(bottom_dock, "position", bottom_end, ENTRANCE_DURATION).set_delay(0.04)
	tw.tween_property(vehicle_badge, "modulate:a", 1.0, ENTRANCE_DURATION).set_delay(0.14)


func _on_button_mouse_entered(btn: Button) -> void:
	if _any_overlay_visible():
		return
	if has_node("/root/AudioManager"):
		AudioManager.play_ui_hover()
	if btn.has_focus():
		_on_button_state_changed(btn, true)
	else:
		btn.grab_focus()


func _on_button_mouse_exited(btn: Button) -> void:
	if not btn.has_focus():
		_on_button_state_changed(btn, false)


func _on_button_state_changed(btn: Button, active: bool) -> void:
	var prev_tw := _button_tweens.get(btn) as Tween
	if prev_tw != null and prev_tw.is_valid():
		prev_tw.kill()

	var is_right_circle := btn in [leaderboard_button, notifications_button, settings_button]
	var is_tab := btn in [garage_button, _multiplayer_button, challenges_button, career_button]
	var target_scale := Vector2.ONE
	if active:
		target_scale = Vector2.ONE * (1.08 if is_right_circle else (1.06 if btn == race_button else 1.04))

	var tw := create_tween()
	tw.set_parallel(true)
	tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(btn, "scale", target_scale, HOVER_DURATION)

	var chrome := btn.get_node_or_null("Chrome") as ShowroomChrome
	if chrome == null:
		chrome = btn.get_node_or_null("ProfileChrome") as ShowroomChrome
	if chrome != null:
		tw.tween_method(chrome.set_hover_amount, chrome.get_hover_amount(), 1.0 if active else 0.0, HOVER_DURATION)

	if btn == race_button:
		tw.tween_method(
			bottom_dock_chrome.set_hover_amount,
			bottom_dock_chrome.get_hover_amount(),
			1.0 if active else 0.0,
			HOVER_DURATION
		)
		var accent := btn.get_node("AccentUnderline") as ColorRect
		tw.tween_property(
			accent,
			"color",
			ShowroomStyle.GOLD if active else Color(0.357, 0.682, 0.910, 0.85),
			HOVER_DURATION
		)
		var icon := btn.get_node("Row/Icon") as TextureRect
		tw.tween_property(icon, "modulate", ShowroomStyle.GOLD.lightened(0.2) if active else ShowroomStyle.GOLD, HOVER_DURATION)

	if is_tab:
		var underline := btn.get_node("Underline") as ColorRect
		var is_selected_tab := btn == _active_tab
		var underline_alpha := 1.0 if (active or is_selected_tab) else 0.0
		var target_col := ShowroomStyle.SKY_CYAN if (active or is_selected_tab) else Color(0.357, 0.682, 0.910, 0.0)
		target_col.a = underline_alpha
		tw.tween_property(underline, "color", target_col, HOVER_DURATION)
		var lbl := btn.get_node("Row/Label") as Label
		tw.tween_property(lbl, "modulate", Color.WHITE if active else Color(0.92, 0.90, 1.0), HOVER_DURATION)

	_button_tweens[btn] = tw


func _any_overlay_visible() -> bool:
	return (
		settings_overlay.visible
		or (_mode_selector_overlay != null and _mode_selector_overlay.visible)
		or (_lan_lobby_overlay != null and _lan_lobby_overlay.visible)
		or (_achievements_overlay != null and _achievements_overlay.visible)
		or (_feature_overlay != null and _feature_overlay.visible)
	)


func _setup_feature_overlays() -> void:
	_mode_selector_overlay = MODE_SELECTOR_SCENE.instantiate() as Control
	add_child(_mode_selector_overlay)
	_mode_selector_overlay.connect("closed", _on_sub_overlay_closed.bind(race_button))
	_mode_selector_overlay.connect("lan_requested", _on_multiplayer_pressed)

	_lan_lobby_overlay = LAN_LOBBY_SCENE.instantiate() as Control
	add_child(_lan_lobby_overlay)
	_lan_lobby_overlay.connect("closed", _on_sub_overlay_closed.bind(race_button))

	_achievements_overlay = ACHIEVEMENTS_SCENE.instantiate() as Control
	add_child(_achievements_overlay)
	_achievements_overlay.connect("closed", _on_sub_overlay_closed.bind(challenges_button))

	# Make the top-bar Trophy cell clickable to open Achievements directly.
	var trophies_cell := top_bar.get_node_or_null("TopBarRow/TrophiesCell") as Control
	if trophies_cell != null:
		_trophy_button = Button.new()
		_trophy_button.name = "TrophiesButton"
		_trophy_button.custom_minimum_size = Vector2(124, 42)
		_trophy_button.flat = true
		_trophy_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		ShowroomStyle.apply_empty_button_styles(_trophy_button)
		_trophy_button.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_trophy_button.pressed.connect(_on_achievements_pressed)
		trophies_cell.add_child(_trophy_button)
		_all_buttons.append(_trophy_button)
		if has_node("/root/AchievementManager"):
			_update_trophy_tooltip()
			AchievementManager.achievements_changed.connect(_update_trophy_tooltip)

	# Add a sleek LAN / MULTIPLAYER tab directly into BottomDock TabsSlot!
	var tabs_slot := challenges_button.get_parent()
	if tabs_slot != null:
		_multiplayer_button = Button.new()
		_multiplayer_button.name = "MultiplayerButton"
		_multiplayer_button.custom_minimum_size = Vector2(126, 56)
		_multiplayer_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_multiplayer_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_multiplayer_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		_multiplayer_button.flat = true
		var row := HBoxContainer.new()
		row.name = "Row"
		row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		row.offset_bottom = -4.0
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 10)
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		_multiplayer_button.add_child(row)
		var ic := TextureRect.new()
		ic.custom_minimum_size = Vector2(24, 24)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ic.texture = ICON_NETWORK
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		row.add_child(ic)
		var lbl := Label.new()
		lbl.name = "Label"
		lbl.text = "LAN"
		lbl.add_theme_font_override("font", _font_bold)
		lbl.add_theme_font_size_override("font_size", 21)
		lbl.add_theme_color_override("font_color", ShowroomStyle.TEXT_PRIMARY)
		ShowroomStyle.style_label_shadow(lbl, Vector2i(0, 2), 4)
		row.add_child(lbl)
		var ul := ColorRect.new()
		ul.name = "Underline"
		ul.layout_mode = 1
		ul.anchor_left = 0.2
		ul.anchor_right = 0.8
		ul.anchor_top = 1.0
		ul.anchor_bottom = 1.0
		ul.offset_top = -5.0
		ul.offset_bottom = -2.0
		ul.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ul.color = Color(0.176, 0.831, 0.749, 0.0)
		_multiplayer_button.add_child(ul)
		tabs_slot.add_child(_multiplayer_button)
		tabs_slot.move_child(_multiplayer_button, 1)
		_all_buttons.append(_multiplayer_button)


func _exit_tree() -> void:
	if _showroom_stage != null and is_instance_valid(_showroom_stage) and viewport_container != null and _showroom_stage.viewport != null and _showroom_stage.viewport.get_parent() == viewport_container:
		_showroom_stage.detach()
	if has_node("/root/AchievementManager") and AchievementManager.achievements_changed.is_connected(_update_trophy_tooltip):
		AchievementManager.achievements_changed.disconnect(_update_trophy_tooltip)


func _update_trophy_tooltip() -> void:
	if is_instance_valid(_trophy_button) and has_node("/root/AchievementManager"):
		_trophy_button.tooltip_text = "Achievements  (%d / %d)" % [AchievementManager.get_unlocked_count(), AchievementManager.get_total_count()]


func _on_race_pressed() -> void:
	if has_node("/root/AudioManager"):
		AudioManager.play_ui_click()
	hud_layer.visible = false
	vehicle_badge.visible = false
	_mode_selector_overlay.call("open_overlay")


func _on_multiplayer_pressed() -> void:
	if has_node("/root/AudioManager"):
		AudioManager.play_ui_click()
	hud_layer.visible = false
	vehicle_badge.visible = false
	_lan_lobby_overlay.call("open_overlay")


func _on_achievements_pressed() -> void:
	if has_node("/root/AudioManager"):
		AudioManager.play_ui_click()
	hud_layer.visible = false
	vehicle_badge.visible = false
	_achievements_overlay.call("open_overlay")


func _on_sub_overlay_closed(focus_btn: Button) -> void:
	hud_layer.visible = true
	vehicle_badge.visible = true
	if focus_btn != null:
		focus_btn.grab_focus()


func _on_garage_pressed() -> void:
	_active_tab = garage_button
	get_tree().paused = false
	SceneManager.change_scene("res://scenes/menus/Garage.tscn")


func _on_profile_pressed() -> void:
	_show_feature_overlay("profile")


func _on_career_pressed() -> void:
	_show_feature_overlay("career")


func _on_challenges_pressed() -> void:
	_show_feature_overlay("challenges")


func _on_shop_pressed() -> void:
	_show_feature_overlay("shop")


func _on_daily_reward_pressed() -> void:
	_show_feature_overlay("daily")


func _on_leaderboard_pressed() -> void:
	_show_feature_overlay("leaderboard")


func _on_news_pressed() -> void:
	_show_feature_overlay("news")


func _refresh_profile_ui(_profile: Dictionary = {}) -> void:
	_populate_profile_and_currencies()
	_apply_selected_showroom_paint()


func _show_feature_overlay(section: String) -> void:
	if _feature_overlay != null and is_instance_valid(_feature_overlay):
		_feature_overlay.queue_free()
	_feature_overlay = null
	_feature_overlay_closing = false
	match section:
		"career":
			_feature_return_focus = career_button
		"challenges":
			_feature_return_focus = challenges_button
		"daily":
			_feature_return_focus = reward_badge_button
		"shop":
			_feature_return_focus = shop_button
		"leaderboard":
			_feature_return_focus = leaderboard_button
		"news":
			_feature_return_focus = notifications_button
		"profile":
			_feature_return_focus = profile_button
		_:
			_feature_return_focus = garage_button
	_feature_overlay = Control.new()
	_feature_overlay.name = "ProfileFeatureOverlay"
	_feature_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_feature_overlay.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_feature_overlay)
	var shade := ColorRect.new()
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.018, 0.012, 0.055, 0.88)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	_feature_overlay.add_child(shade)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_feature_overlay.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(720.0, 610.0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#100D20")
	style.border_color = Color("#38BDF8")
	style.set_border_width_all(2)
	style.set_corner_radius_all(10)
	style.content_margin_left = 28.0
	style.content_margin_right = 28.0
	style.content_margin_top = 24.0
	style.content_margin_bottom = 22.0
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 13)
	panel.add_child(layout)
	var heading := Label.new()
	heading.text = _feature_title(section)
	heading.add_theme_font_override("font", _font_hero)
	heading.add_theme_color_override("font_color", ShowroomStyle.SKY_CYAN)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	layout.add_child(heading)
	var divider := ColorRect.new()
	divider.custom_minimum_size.y = 2.0
	divider.color = Color(0.22, 0.75, 0.96, 0.66)
	layout.add_child(divider)
	_feature_content = VBoxContainer.new()
	_feature_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_feature_content.add_theme_constant_override("separation", 8)
	layout.add_child(_feature_content)
	_populate_feature_overlay(section)
	var close_btn := _make_feature_button("CLOSE  [ESC]", _close_feature_overlay)
	_feature_content.remove_child(close_btn)
	close_btn.custom_minimum_size.y = 42.0
	layout.add_child(close_btn)
	close_btn.call_deferred("grab_focus")
	hud_layer.visible = false
	vehicle_badge.visible = false
	_feature_overlay.modulate.a = 0.0
	_feature_overlay.scale = Vector2(0.97, 0.97)
	_feature_overlay.pivot_offset = get_viewport_rect().size * 0.5
	var tween := create_tween()
	tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.set_parallel(true)
	tween.tween_property(_feature_overlay, "modulate:a", 1.0, 0.18)
	tween.tween_property(_feature_overlay, "scale", Vector2.ONE, 0.18)


func _feature_title(section: String) -> String:
	match section:
		"career":
			return "CAREER EVENTS"
		"challenges":
			return "RACE CHALLENGES"
		"daily":
			return "DAILY REWARD"
		"shop":
			return "SHOWROOM STORE"
		"leaderboard":
			return "PERSONAL BESTS"
		"news":
			return "RACER INBOX"
		"profile":
			return "DRIVER PROFILE"
		_:
			return "GARAGE"


func _populate_feature_overlay(section: String) -> void:
	var profile: Dictionary = ProfileManager.profile
	match section:
		"career":
			_add_feature_label("Choose an event to launch a real track and mode.")
			_add_feature_button("ROOKIE  •  SPRINT / SUNSET HIGHWAY", _start_event.bind("SPRINT", "sprint"))
			_add_feature_button("STREET  •  CIRCUIT / METRO LOOP", _start_event.bind("CIRCUIT", "circuit"))
			_add_feature_button("PRO  •  SPRINT / CANYON RIDGE", _start_event.bind("SPRINT", "canyon"))
			_add_feature_button("LEGEND  •  CIRCUIT / HARBOR NIGHT", _start_event.bind("CIRCUIT", "harbor"))
		"challenges":
			_add_feature_label("Daily target: win, score 2,500 drift points, or run a drag ET under 18 seconds.")
			var ready := bool(profile.get("challenge_ready", false))
			var claimed := bool(profile.get("challenge_claimed", false))
			var claim_text := "CLAIM 1,000 COINS + 10 GEMS" if ready and not claimed else ("REWARD CLAIMED" if claimed else "COMPLETE A TARGET RACE TO UNLOCK")
			var claim := _make_feature_button(claim_text, _claim_challenge_reward)
			claim.disabled = not ready or claimed
			_add_feature_button("RUN DRIFT TARGET", _start_event.bind("DRIFT", "drift"))
			_add_feature_button("RUN CLEAN-FINISH TARGET", _start_event.bind("SPRINT", "sprint"))
		"daily":
			var streak := int(profile.get("daily_streak", 0))
			_add_feature_label("Streak day %d  •  +500–1,200 coins, 5 gems, and 1 token." % (streak + 1))
			var can_claim := not ProfileManager.has_claimed_daily()
			var reward_btn := _make_feature_button("CLAIM TODAY'S REWARD" if can_claim else "ALREADY CLAIMED TODAY", _claim_daily_reward)
			reward_btn.disabled = not can_claim
		"shop":
			_add_feature_label("Coins: %s  •  unlock a finish to apply it to the garage car." % _format_int(int(profile.get("coins", 0))))
			var owned: Array = profile.get("unlocked_paints", [])
			for paint: Dictionary in SHOP_PAINTS:
				var id := String(paint["id"])
				var price := int(paint["price"])
				var currency := String(paint.get("currency", "coins"))
				var is_owned := id in owned
				var is_selected := String(profile.get("selected_paint", "default")) == id
				var label := "%s  •  %s" % [String(paint["name"]), "SELECTED" if is_selected else ("OWNED" if is_owned else "%s %s" % [_format_int(price), currency.to_upper()])]
				_add_feature_button(label, _shop_paint.bind(id, price, currency, paint["color"]), paint["color"])
			_add_feature_button("STREET TUNE  •  %s COINS" % _format_int(5000), _shop_upgrade)
			_add_feature_button("TIRE COMPOUND  •  3 TOKENS", _shop_tire_upgrade, Color("#A855F7"))
		"leaderboard":
			var records: Dictionary = profile.get("personal_bests", {})
			var rows: Array = records.values()
			rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				var am := String(a.get("mode", ""))
				var bm := String(b.get("mode", ""))
				if am != bm:
					return am < bm
				if am == "DRIFT":
					return int(a.get("score", 0)) > int(b.get("score", 0))
				return float(a.get("time", INF)) < float(b.get("time", INF))
			)
			if rows.is_empty():
				_add_feature_label("Finish races to save your local best times and drift scores.")
			for row: Dictionary in rows.slice(0, 10):
				var value := "%d PTS" % int(row.get("score", 0)) if String(row.get("mode", "")) == "DRIFT" else "%.2f SEC" % float(row.get("time", 0.0))
				_add_feature_label("%s  •  %s  •  %s" % [String(row.get("mode", "")), String(row.get("track", "")).to_upper(), value])
		"news":
			_add_feature_label("TIP  •  Use the full road width through fast sweepers; lift before tight entries.")
			_add_feature_label("TIP  •  Drift points bank when a combo ends. Build multiplier before extending a slide.")
			var history: Array = profile.get("race_history", [])
			if history.is_empty():
				_add_feature_label("Inbox clear. Your recent race results will appear here.")
			for result: Dictionary in history.slice(0, 5):
				_add_feature_label("%s  •  %s  •  %s PLACE" % [String(result.get("mode", "")), String(result.get("track", "")).to_upper(), _ordinal_text(int(result.get("position", 0)))])
		"profile":
			_add_feature_label("%s  •  LEVEL %d  •  %s TROPHIES" % [default_player_name, int(profile.get("level", 1)), _format_int(int(profile.get("trophies", 0)))])
			_add_feature_label("%s XP  •  %s COINS  •  %s GEMS  •  %s TOKENS" % [_format_int(int(profile.get("xp", 0))), _format_int(int(profile.get("coins", 0))), _format_int(int(profile.get("gems", 0))), _format_int(int(profile.get("tokens", 0)))])
		_:
			_add_feature_label("Vehicle catalog")
			for vehicle: Dictionary in GameManager.VEHICLE_CATALOG:
				_add_feature_label(String(vehicle.get("name", "VEHICLE")))


func _make_feature_button(text: String, action: Callable, accent: Color = Color("#38BDF8")) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(0.0, 38.0)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_override("font", _font_bold)
	button.add_theme_font_size_override("font_size", 15)
	button.add_theme_color_override("font_color", Color.WHITE)
	button.add_theme_color_override("font_hover_color", accent)
	button.add_theme_color_override("font_disabled_color", ShowroomStyle.TEXT_SECONDARY)
	var button_style := ShowroomStyle.make_flat_style(Color(0.09, 0.07, 0.17, 0.96), Color(accent.r, accent.g, accent.b, 0.62), 1, 5)
	ShowroomStyle.apply_uniform_button_style(button, button_style)
	button.pressed.connect(action)
	_feature_content.add_child(button)
	return button


func _add_feature_button(text: String, action: Callable, accent: Color = Color("#38BDF8")) -> Button:
	return _make_feature_button(text, action, accent)


func _add_feature_label(text: String) -> void:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_override("font", _font_meta)
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_color_override("font_color", ShowroomStyle.TEXT_PRIMARY)
	_feature_content.add_child(label)


func _start_event(mode_id: String, track_id: String) -> void:
	RaceConfig.set_mode(RaceConfig.mode_from_id(mode_id))
	RaceConfig.selected_track_id = track_id
	RaceConfig.start_race(false)


func _claim_daily_reward() -> void:
	if ProfileManager.claim_daily_reward():
		_show_toast("DAILY REWARD CLAIMED")
	_show_feature_overlay("daily")


func _claim_challenge_reward() -> void:
	if ProfileManager.claim_challenge_reward():
		_show_toast("CHALLENGE REWARD CLAIMED")
	_show_feature_overlay("challenges")


func _shop_paint(paint_id: String, price: int, currency: String, color: Color) -> void:
	var paints: Array = ProfileManager.profile.get("unlocked_paints", [])
	if paint_id not in paints and not ProfileManager.purchase_paint(paint_id, price, currency):
		_show_toast("NOT ENOUGH %s" % currency.to_upper())
		return
	if not ProfileManager.select_paint(paint_id):
		_show_toast("PAINT COULD NOT BE SAVED")
		return
	_apply_showroom_paint(color)
	_show_feature_overlay("shop")


func _shop_upgrade() -> void:
	if ProfileManager.buy_upgrade("street_tune", 5000):
		_show_toast("STREET TUNE UNLOCKED")
	else:
		_show_toast("NOT ENOUGH COINS")
	_show_feature_overlay("shop")


func _shop_tire_upgrade() -> void:
	if ProfileManager.buy_upgrade("tire_compound", 3, "tokens"):
		_show_toast("TIRE COMPOUND UNLOCKED")
	else:
		_show_toast("NOT ENOUGH TOKENS")
	_show_feature_overlay("shop")


func _apply_selected_showroom_paint() -> void:
	var selected := String(ProfileManager.profile.get("selected_paint", "default"))
	for paint: Dictionary in SHOP_PAINTS:
		if String(paint["id"]) == selected:
			_apply_showroom_paint(paint["color"])
			return


func _apply_showroom_paint(color: Color) -> void:
	if not is_instance_valid(_current_car):
		return
	var meshes := _current_car.find_children("*", "MeshInstance3D", true, false)
	var applied := false
	for node in meshes:
		var mesh_node := node as MeshInstance3D
		var mesh_name := mesh_node.name.to_lower()
		if mesh_name.contains("body") or mesh_name.contains("paint") or mesh_name.contains("chassis"):
			mesh_node.material_override = _make_paint_material(color)
			applied = true
	if not applied and not meshes.is_empty():
		(meshes[0] as MeshInstance3D).material_override = _make_paint_material(color)


func _make_paint_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = 0.62
	material.roughness = 0.24
	material.clearcoat_enabled = true
	material.clearcoat = 0.65
	return material


func _ordinal_text(value: int) -> String:
	match value:
		1:
			return "1ST"
		2:
			return "2ND"
		3:
			return "3RD"
		_:
			return "%dTH" % value


func _close_feature_overlay() -> void:
	if _feature_overlay_closing or _feature_overlay == null or not is_instance_valid(_feature_overlay):
		return
	_feature_overlay_closing = true
	var closing := _feature_overlay
	var tween := create_tween()
	tween.tween_property(closing, "modulate:a", 0.0, 0.12)
	tween.tween_callback(func():
		closing.queue_free()
		if _feature_overlay == closing:
			_feature_overlay = null
			_feature_content = null
			_feature_overlay_closing = false
			hud_layer.visible = true
			vehicle_badge.visible = true
			if is_instance_valid(_feature_return_focus):
				_feature_return_focus.grab_focus()
	)


func _on_settings_pressed() -> void:
	hud_layer.visible = false
	vehicle_badge.visible = false
	settings_overlay.open_overlay()


func _on_settings_closed() -> void:
	hud_layer.visible = true
	vehicle_badge.visible = true
	settings_button.grab_focus()


func _show_toast(message: String) -> void:
	toast_label.text = message
	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()
	toast_panel.scale = Vector2(0.94, 0.94)
	toast_panel.pivot_offset = toast_panel.size * 0.5
	_toast_tween = create_tween()
	_toast_tween.set_parallel(true)
	_toast_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_toast_tween.tween_property(toast_panel, "modulate:a", 1.0, 0.16)
	_toast_tween.tween_property(toast_panel, "scale", Vector2.ONE, 0.16)
	_toast_tween.set_parallel(false)
	_toast_tween.tween_interval(1.65)
	_toast_tween.tween_property(toast_panel, "modulate:a", 0.0, 0.38)
