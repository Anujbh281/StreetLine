extends SceneTree

func _initialize() -> void:
	var packed := load("res://assets/Downtown_City_MegaKit_Standard_/Exports/glTF (Godot)/Street_2Lane.gltf") as PackedScene
	var road := packed.instantiate()
	root.add_child(road)
	_inspect(road)
	quit()

func _inspect(node: Node) -> void:
	if node is MeshInstance3D and node.mesh != null:
		var mesh := node.mesh as Mesh
		print("MESH ", node.name, " surfaces=", mesh.get_surface_count())
		for i in mesh.get_surface_count():
			var material := mesh.surface_get_material(i)
			if material is StandardMaterial3D:
				var standard := material as StandardMaterial3D
				print("MAT ", i, " name=", standard.resource_name, " albedo=", standard.albedo_color, " tex=", standard.albedo_texture.resource_path if standard.albedo_texture else "<none>", " emission=", standard.emission_enabled, " emission_color=", standard.emission)
			else:
				print("MAT ", i, " type=", material.get_class() if material else "<none>")
	for child in node.get_children():
		_inspect(child)
