extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var main_scene := load("res://scenes/main/Main.tscn") as PackedScene
	var main := main_scene.instantiate()
	root.add_child(main)
	for frame in 10:
		await physics_frame
	var car := main.get_node("PlayerVehicle") as CharacterBody3D
	if car == null:
		push_error("PlayerVehicle missing from main scene.")
		quit(2)
		return
	var initial_position := car.global_position
	var ground := main.get_node("ContinuousCityGround") as StaticBody3D
	print("GROUND initial_y=", initial_position.y, " children=", ground.get_children().map(func(node): return node.name + ":" + node.get_class()), " player_layer=", car.collision_layer, " mask=", car.collision_mask)
	var query := PhysicsRayQueryParameters3D.create(Vector3(0.0, 2.0, 24.0), Vector3(0.0, -2.0, 24.0))
	query.exclude = [car.get_rid()]
	print("GROUND ray=", car.get_world_3d().direct_space_state.intersect_ray(query), " on_floor=", car.is_on_floor())
	Input.action_press("accelerate")
	for frame in 120:
		await physics_frame
	Input.action_release("accelerate")
	var acceleration_speed: float = car.get("speed_ms")
	var acceleration_distance := car.global_position.distance_to(initial_position)
	print("AFTER_ACCEL pos=", car.global_position, " floor=", car.is_on_floor(), " vel=", car.velocity)
	var wheel := car.find_child("Wheel_FL_0", true, false) as Node3D
	var wheel_rotated := wheel != null and absf(wheel.rotation.x) > 0.1
	var rotation_before_steer := car.rotation.y
	Input.action_press("steer_left")
	for frame in 35:
		await physics_frame
	Input.action_release("steer_left")
	var steer_change := absf(wrapf(car.rotation.y - rotation_before_steer, -PI, PI))
	Input.action_press("brake")
	for frame in 45:
		await physics_frame
	Input.action_release("brake")
	var braking_speed: float = car.get("speed_ms")
	Input.action_press("brake")
	for frame in 120:
		await physics_frame
	Input.action_release("brake")
	var reverse_speed_test: float = car.get("speed_ms")
	Input.action_press("steer_left")
	Input.action_press("handbrake")
	for frame in 30:
		await physics_frame
	var handbrake_lateral_speed := car.velocity.dot(car.global_basis.x)
	var handbrake_label := "ON" if Input.is_action_pressed("handbrake") else "RELEASED"
	Input.action_release("handbrake")
	Input.action_release("steer_left")
	print("SMOKE acceleration_mps=", acceleration_speed, " distance_m=", acceleration_distance, " wheel_rotates=", wheel_rotated)
	print("SMOKE steering_radians=", steer_change, " brake_speed_mps=", braking_speed, " floor=", car.is_on_floor(), " y=", car.global_position.y)
	print("SMOKE reverse_mps=", reverse_speed_test, " reverse_cap_mps=", car.get("reverse_speed"), " handbrake_lateral_mps=", handbrake_lateral_speed, " handbrake_input=", handbrake_label)
	Input.action_press("change_camera")
	await physics_frame
	Input.action_release("change_camera")
	print("SMOKE camera_mode=", car.get("camera_mode"), " wheel_count=", car.get("wheel_nodes").size(), " handbrake_control=", handbrake_label)
	quit()
