extends RigidBody3D
class_name ReactiveProp

## Lightweight sleeping RigidBody3D roadside prop (cone, barrel, water barrier, chevron sign)
## that stays asleep at zero CPU cost until struck by a vehicle.

enum PropKind {
	CONE,
	BARREL,
	WATER_BARRIER,
	CHEVRON_SIGN,
}

@export var kind: PropKind = PropKind.CONE
var _hit_played: bool = false


func _ready() -> void:
	add_to_group("reactive_props")
	can_sleep = true
	sleeping = true
	contact_monitor = true
	max_contacts_reported = 2
	collision_layer = 2
	collision_mask = 1 | 2
	linear_damp = 0.65
	angular_damp = 0.85

	match kind:
		PropKind.CONE:
			mass = 2.0
			_build_cone()
		PropKind.BARREL:
			mass = 5.0
			_build_barrel()
		PropKind.WATER_BARRIER:
			mass = 8.5
			_build_water_barrier()
		PropKind.CHEVRON_SIGN:
			mass = 4.5
			_build_chevron_sign()

	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node) -> void:
	if _hit_played:
		return
	if body is CharacterBody3D:
		_hit_played = true
		var spd := (body as CharacterBody3D).velocity.length()
		if has_node("/root/AudioManager"):
			get_node("/root/AudioManager").call("play_prop_hit", spd)


func _build_cone() -> void:
	var col := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.24
	cyl.height = 0.72
	col.shape = cyl
	col.position.y = 0.36
	add_child(col)

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#FB923C")
	mat.roughness = 0.45

	var mesh_inst := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.06
	cone.bottom_radius = 0.24
	cone.height = 0.72
	cone.radial_segments = 8
	cone.material = mat
	mesh_inst.mesh = cone
	mesh_inst.position.y = 0.36
	add_child(mesh_inst)


func _build_barrel() -> void:
	var col := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.34
	cyl.height = 0.96
	col.shape = cyl
	col.position.y = 0.48
	add_child(col)

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#F97316")
	mat.roughness = 0.42

	var mesh_inst := MeshInstance3D.new()
	var drum := CylinderMesh.new()
	drum.top_radius = 0.34
	drum.bottom_radius = 0.34
	drum.height = 0.96
	drum.radial_segments = 10
	drum.material = mat
	mesh_inst.mesh = drum
	mesh_inst.position.y = 0.48
	add_child(mesh_inst)


func _build_water_barrier() -> void:
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.5, 0.78, 0.46)
	col.shape = box
	col.position.y = 0.39
	add_child(col)

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#38BDF8")
	mat.roughness = 0.38

	var mesh_inst := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = box.size
	bm.material = mat
	mesh_inst.mesh = bm
	mesh_inst.position.y = 0.39
	add_child(mesh_inst)


func _build_chevron_sign() -> void:
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.95, 1.35, 0.20)
	col.shape = box
	col.position.y = 0.675
	add_child(col)

	var post_mat := StandardMaterial3D.new()
	post_mat.albedo_color = Color("#94A3B8")
	post_mat.roughness = 0.55

	var post := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(0.10, 1.30, 0.10)
	pm.material = post_mat
	post.mesh = pm
	post.position.y = 0.65
	add_child(post)

	var sign_mat := StandardMaterial3D.new()
	sign_mat.albedo_color = Color("#FACC15")
	sign_mat.emission_enabled = true
	sign_mat.emission = Color("#FACC15")
	sign_mat.emission_energy_multiplier = 1.2
	sign_mat.roughness = 0.35

	var board := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.95, 0.52, 0.08)
	bm.material = sign_mat
	board.mesh = bm
	board.position.y = 1.05
	add_child(board)
