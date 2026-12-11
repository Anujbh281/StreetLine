extends SceneTree

func _initialize() -> void:
	var vehicle_root := CharacterBody3D.new()
	vehicle_root.name = "PlayerVehicle"
	vehicle_root.set_script(load("res://scripts/vehicles/PlayerVehicle.gd"))
	var vehicle_scene := PackedScene.new()
	var pack_error := vehicle_scene.pack(vehicle_root)
	if pack_error != OK:
		push_error("Could not pack vehicle scene: %s" % pack_error)
		quit(1)
		return
	var save_error := ResourceSaver.save(vehicle_scene, "res://scenes/vehicles/PlayerVehicle.tscn")
	if save_error != OK:
		push_error("Could not save vehicle scene: %s" % save_error)
		quit(1)
		return
	print("Created reusable PlayerVehicle scene.")
	quit()
