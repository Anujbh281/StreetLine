extends Node3D
class_name RemoteVehicle

## Lightweight interpolated puppet vehicle for remote LAN Wi-Fi players.
## Never fights local physics — smoothly lerps/slerps network snapshots (~20 Hz),
## rotates/steers wheels, displays floating player name tag, and emits drift smoke.

var peer_id: int = 0
var display_name: String = "PLAYER"
var accent_color: Color = Color("#38BDF8")
var car_index: int = 0

var _target_pos: Vector3 = Vector3.ZERO
var _target_yaw: float = 0.0
var _target_steer: float = 0.0
var _target_speed: float = 0.0
var race_progress: float = 0.0
var _is_drifting: bool = false
var _is_boosting: bool = false
var _has_snapshot: bool = false

var _visual_root: Node3D
var _wheel_nodes: Array[Node3D] = []
var _wheel_rest_rot: Array[Vector3] = []
var _wheel_spin: float = 0.0
var _name_label: Label3D
var _vfx: VehicleVFX


func setup(p_id: int, p_name: String, color: Color, p_car_index: int, start_transform: Transform3D) -> void:
	peer_id = p_id
	display_name = p_name
	accent_color = color
	car_index = posmod(p_car_index, GameManager.VEHICLE_CATALOG.size())
	global_transform = start_transform
	_target_pos = start_transform.origin
	_target_yaw = start_transform.basis.get_euler().y


func _ready() -> void:
	_build_visual()
	_build_smoke()


func _build_visual() -> void:
	_visual_root = Node3D.new()
	_visual_root.rotation.y = PI
	add_child(_visual_root)

	var path := String(GameManager.VEHICLE_CATALOG[car_index]["path"])
	var packed := load(path) as PackedScene
	if packed != null:
		var inst := packed.instantiate() as Node3D
		_visual_root.add_child(inst)
		_collect_wheels(inst)

	_name_label = Label3D.new()
	_name_label.text = display_name
	_name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_name_label.no_depth_test = true
	_name_label.font_size = 46
	_name_label.pixel_size = 0.008
	_name_label.modulate = accent_color
	_name_label.position = Vector3(0.0, 2.35, 0.0)
	add_child(_name_label)


func _collect_wheels(node: Node) -> void:
	if node is Node3D and String(node.name).begins_with("Wheel_"):
		var w := node as Node3D
		_wheel_nodes.append(w)
		_wheel_rest_rot.append(w.rotation)
	for c in node.get_children():
		_collect_wheels(c)


func _build_smoke() -> void:
	_vfx = VehicleVFX.new()
	_vfx.name = "VehicleVFX"
	add_child(_vfx)
	_vfx.setup_tire_smoke(self, 14, 0.55, Vector2(0.8, 0.8), false)


func apply_snapshot(snap: Dictionary) -> void:
	var p: Variant = snap.get("pos", _target_pos)
	if typeof(p) == TYPE_VECTOR3:
		_target_pos = p
	_target_yaw = float(snap.get("yaw", _target_yaw))
	_target_steer = float(snap.get("steer", 0.0))
	_target_speed = float(snap.get("speed", 0.0))
	race_progress = float(snap.get("progress", race_progress))
	_is_drifting = bool(snap.get("drift", false))
	_is_boosting = bool(snap.get("boost", false))
	if not _has_snapshot:
		_has_snapshot = true
		global_position = _target_pos
		rotation.y = _target_yaw


func _process(delta: float) -> void:
	var blend := 1.0 - exp(-14.0 * delta)
	global_position = global_position.lerp(_target_pos, blend)
	rotation.y = lerp_angle(rotation.y, _target_yaw, blend)

	_wheel_spin += _target_speed * delta / 0.36
	for i in _wheel_nodes.size():
		var w := _wheel_nodes[i]
		var steer := -_target_steer if String(w.name).begins_with("Wheel_F") else 0.0
		w.rotation = _wheel_rest_rot[i] + Vector3(-_wheel_spin, steer, 0.0)

	if _vfx != null:
		_vfx.update_smoke(_is_drifting and _target_speed > 5.0)
