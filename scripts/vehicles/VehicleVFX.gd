extends Node3D
class_name VehicleVFX

## Manages rear tire smoke GPUParticles3D and pooled MultiMesh skid marks.

const SKID_POOL_SIZE := 180
const SKID_SPAWN_INTERVAL := 0.028

var smoke_emitters: Array[GPUParticles3D] = []
var nitro_flames: Array[MeshInstance3D] = []
var nitro_particles: Array[GPUParticles3D] = []
var _nitro_flame_mat: StandardMaterial3D
var skid_multimesh: MultiMesh
var _skid_write_index: int = 0
var _skid_spawn_timer: float = 0.0
var _skid_pool_size: int = SKID_POOL_SIZE


func setup_tire_smoke(
	parent_node: Node3D,
	amount: int = 24,
	lifetime: float = 0.72,
	quad_size: Vector2 = Vector2(0.95, 0.95),
	use_radial_texture: bool = true
) -> void:
	var draw_mesh := QuadMesh.new()
	draw_mesh.size = quad_size
	var smoke_material := StandardMaterial3D.new()
	smoke_material.albedo_color = Color(0.84, 0.86, 0.90, 0.45) if use_radial_texture else Color(0.85, 0.88, 0.94, 0.42)
	if use_radial_texture:
		smoke_material.albedo_texture = _create_radial_smoke_texture()
	smoke_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smoke_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smoke_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	smoke_material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	draw_mesh.material = smoke_material

	for side: float in [-0.66, 0.66]:
		var smoke := GPUParticles3D.new()
		smoke.name = "RearTireSmoke"
		smoke.position = Vector3(side, 0.16, 1.25)
		smoke.amount = amount
		smoke.lifetime = lifetime
		smoke.explosiveness = 0.0
		smoke.emitting = false
		smoke.draw_pass_1 = draw_mesh
		var particles := ParticleProcessMaterial.new()
		particles.direction = Vector3(0.0, 0.8, 0.0)
		particles.spread = 28.0
		particles.initial_velocity_min = 0.4
		particles.initial_velocity_max = 1.2 if use_radial_texture else 1.0
		particles.gravity = Vector3(0.0, 0.9, 0.0)
		particles.scale_min = 0.45
		particles.scale_max = 0.88
		particles.damping_min = 0.35
		particles.damping_max = 0.8
		smoke.process_material = particles
		parent_node.add_child(smoke)
		smoke_emitters.append(smoke)


func setup_skid_pool(parent_node: Node3D, pool_size: int = SKID_POOL_SIZE) -> void:
	_skid_pool_size = pool_size
	skid_multimesh = MultiMesh.new()
	skid_multimesh.transform_format = MultiMesh.TRANSFORM_3D
	skid_multimesh.use_colors = true
	var quad := QuadMesh.new()
	quad.size = Vector2(0.28, 0.72)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(0.06, 0.06, 0.07, 0.52)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	quad.material = mat
	skid_multimesh.mesh = quad
	skid_multimesh.instance_count = _skid_pool_size
	skid_multimesh.custom_aabb = AABB(Vector3(-400.0, -5.0, -400.0), Vector3(800.0, 12.0, 800.0))

	clear_skid_marks()

	var skid_node := MultiMeshInstance3D.new()
	skid_node.name = "TireSkidMarks"
	skid_node.multimesh = skid_multimesh
	skid_node.top_level = true
	skid_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent_node.add_child(skid_node)


func update_smoke(emitting: bool) -> void:
	for emitter in smoke_emitters:
		emitter.emitting = emitting


func setup_nitro_flames(parent_node: Node3D) -> void:
	_nitro_flame_mat = StandardMaterial3D.new()
	_nitro_flame_mat.albedo_color = Color("#38BDF8")
	_nitro_flame_mat.emission_enabled = true
	_nitro_flame_mat.emission = Color("#22D3EE")
	_nitro_flame_mat.emission_energy_multiplier = 4.2
	_nitro_flame_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_nitro_flame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var cone := CylinderMesh.new()
	cone.top_radius = 0.02
	cone.bottom_radius = 0.12
	cone.height = 0.72
	cone.radial_segments = 10
	cone.material = _nitro_flame_mat

	var spark_mesh := QuadMesh.new()
	spark_mesh.size = Vector2(0.24, 0.24)
	var spark_mat := StandardMaterial3D.new()
	spark_mat.albedo_color = Color(0.25, 0.88, 1.0, 0.85)
	spark_mat.emission_enabled = true
	spark_mat.emission = Color("#38BDF8")
	spark_mat.emission_energy_multiplier = 3.0
	spark_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	spark_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	spark_mesh.material = spark_mat

	for side: float in [-0.46, 0.46]:
		var flame := MeshInstance3D.new()
		flame.name = "NitroFlame"
		flame.mesh = cone
		flame.position = Vector3(side, 0.30, 2.25)
		flame.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		flame.visible = false
		parent_node.add_child(flame)
		nitro_flames.append(flame)

		var p := GPUParticles3D.new()
		p.name = "NitroSparks"
		p.position = Vector3(side, 0.30, 2.05)
		p.amount = 18
		p.lifetime = 0.26
		p.emitting = false
		p.draw_pass_1 = spark_mesh
		var pm := ParticleProcessMaterial.new()
		pm.direction = Vector3(0.0, 0.0, 1.0)
		pm.spread = 16.0
		pm.initial_velocity_min = 6.0
		pm.initial_velocity_max = 11.0
		pm.gravity = Vector3.ZERO
		pm.scale_min = 0.4
		pm.scale_max = 0.9
		p.process_material = pm
		parent_node.add_child(p)
		nitro_particles.append(p)


func update_nitro(active: bool) -> void:
	var pulse := 0.85 + 0.25 * sin(float(Time.get_ticks_msec()) * 0.032)
	for flame in nitro_flames:
		flame.visible = active
		if active:
			flame.scale = Vector3(1.0, pulse, 1.0)
	for p in nitro_particles:
		p.emitting = active


func stamp_skid_marks(
	delta: float,
	is_skidding: bool,
	is_drifting: bool,
	world_pos: Vector3,
	world_basis: Basis,
	yaw_rad: float
) -> void:
	if skid_multimesh == null:
		return
	if not is_skidding:
		_skid_spawn_timer = 0.0
		return

	_skid_spawn_timer -= delta
	if _skid_spawn_timer > 0.0:
		return
	_skid_spawn_timer = SKID_SPAWN_INTERVAL

	var flat_basis := Basis(Vector3.UP, yaw_rad) * Basis(Vector3.RIGHT, -PI * 0.5)
	var alpha := 0.58 if is_drifting else 0.32
	for side: float in [-0.70, 0.70]:
		var wheel_world := world_pos + world_basis.x * side + world_basis.z * 1.25
		wheel_world.y = 0.024
		var xform := Transform3D(flat_basis, wheel_world)
		skid_multimesh.set_instance_transform(_skid_write_index, xform)
		skid_multimesh.set_instance_color(_skid_write_index, Color(0.06, 0.06, 0.07, alpha))
		_skid_write_index = (_skid_write_index + 1) % _skid_pool_size


func clear_skid_marks() -> void:
	if skid_multimesh == null:
		return
	var hidden := Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3(0.0, -50.0, 0.0))
	for i in _skid_pool_size:
		skid_multimesh.set_instance_transform(i, hidden)
		skid_multimesh.set_instance_color(i, Color(0.05, 0.05, 0.06, 0.0))
	_skid_write_index = 0
	_skid_spawn_timer = 0.0


func _create_radial_smoke_texture() -> ImageTexture:
	var smoke_image := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var radial_distance := Vector2(x - 31.5, y - 31.5).length() / 31.5
			var alpha := pow(clampf(1.0 - radial_distance, 0.0, 1.0), 1.8) * 0.62
			smoke_image.set_pixel(x, y, Color(1.0, 1.0, 1.0, alpha))
	return ImageTexture.create_from_image(smoke_image)
