extends SceneTree

var failures: Array[String] = []
var scene_paths: Array[String] = []

func _initialize() -> void:
	call_deferred("_verify")

func _verify() -> void:
	_collect_scenes("res://scenes")
	for scene_path in scene_paths:
		var packed := load(scene_path) as PackedScene
		if packed == null:
			_fail("Could not load " + scene_path)
			continue
		var instance := packed.instantiate()
		if instance == null:
			_fail("Could not instantiate " + scene_path)
			continue
		root.add_child(instance)
		await process_frame
		instance.queue_free()
		await process_frame
	print("Scene load/instantiate pass: %d scenes" % scene_paths.size())
	_verify_race_position_tracker()
	_verify_vehicle_architecture()
	_check_autoloads()
	if failures.is_empty():
		print("PROJECT VERIFICATION PASSED")
		quit(0)
	else:
		for failure in failures:
			push_error("VERIFY FAIL: " + failure)
		quit(1)

func _collect_scenes(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		_fail("Could not open " + path)
		return
	dir.list_dir_begin()
	var name := dir.get_next()
	while not name.is_empty():
		var child_path := path.path_join(name)
		if dir.current_is_dir():
			if name != "." and name != "..":
				_collect_scenes(child_path)
		elif name.ends_with(".tscn"):
			scene_paths.append(child_path)
		name = dir.get_next()
	dir.list_dir_end()

func _check_autoloads() -> void:
	for name in ["GameManager", "SceneManager", "SettingsManager", "InputManager", "RaceConfig", "AudioManager", "AchievementManager", "LanManager"]:
		if root.get_node_or_null(name) == null:
			_fail("Missing autoload " + name)
	if AudioServer.get_bus_index("Master") < 0:
		_fail("Missing Master audio bus")


func _verify_race_position_tracker() -> void:
	var tracker_script := load("res://scripts/racing/RacePositionTracker.gd") as GDScript
	if tracker_script == null:
		_fail("Could not load RacePositionTracker.gd")
		return

	var crossed: bool = tracker_script.call(
		"crossed_finish_plane",
		Vector3(0.0, 0.0, 1.0),
		Vector3(0.0, 0.0, -1.0),
		Vector3.ZERO,
		Vector3(0.0, 0.0, -1.0),
		Vector3(1.0, 0.0, 0.0),
		9.0
	)
	if not crossed:
		_fail("RacePositionTracker did not detect a centered finish crossing")

	var path := PackedVector3Array([
		Vector3(0.0, 0.0, 0.0),
		Vector3(100.0, 0.0, 0.0),
		Vector3(100.0, 0.0, 100.0),
	])
	var nearest: int = tracker_script.call(
		"nearest_path_index",
		Vector3(98.0, 0.0, 2.0),
		path
	)
	if nearest != 1:
		_fail("RacePositionTracker returned wrong nearest path index: %d" % nearest)


func _verify_vehicle_architecture() -> void:
	var resources := [
		"res://resources/vehicles/corvette_stingray.tres",
		"res://resources/vehicles/ferrari_f599.tres",
		"res://resources/vehicles/honda_civic_type_r.tres",
		"res://resources/vehicles/porsche_panamera.tres",
	]
	for path in resources:
		var configuration: Variant = load(path)
		if configuration == null:
			_fail("Could not load vehicle configuration: " + path)
			continue
		if float(configuration.get("max_speed_kmh")) <= 0.0 or float(configuration.get("acceleration")) <= 0.0:
			_fail("Invalid vehicle configuration values: " + path)

	var transmission_script := load("res://scripts/vehicles/VehicleTransmission.gd") as GDScript
	if transmission_script == null:
		_fail("Could not load VehicleTransmission.gd")
		return
	var transmission: RefCounted = transmission_script.new()
	var configuration: Variant = load(resources[0])
	transmission.call("configure", configuration)
	transmission.set("manual_mode", true)
	transmission.set("shift_cooldown", 0.0)
	if not transmission.call("request_shift_up"):
		_fail("Manual transmission failed to upshift from 1st")
	if int(transmission.get("gear_index")) != 2:
		_fail("Manual transmission upshift did not select 2nd gear")
	if not transmission.call("request_shift_down"):
		_fail("Manual transmission failed to downshift")
	if int(transmission.get("gear_index")) != 1:
		_fail("Manual transmission downshift did not select 1st gear")

	var drift_script := load("res://scripts/vehicles/VehicleDriftController.gd") as GDScript
	if drift_script == null:
		_fail("Could not load VehicleDriftController.gd")
		return
	var drift: RefCounted = drift_script.new()
	drift.call("configure", null)
	drift.call("update", 0.016, true, 12.0, 12.0, 1.0, 0.25)
	if int(drift.get("state")) != 1:
		_fail("Drift controller did not enter DRIFTING")
	var exit_event: Dictionary = drift.call("exit_drift", false)
	if int(drift.get("state")) != 2:
		_fail("Drift controller did not enter RECOVERING")

func _fail(message: String) -> void:
	failures.append(message)
