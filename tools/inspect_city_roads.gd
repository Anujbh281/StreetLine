extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var main := (load("res://scenes/main/Main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await process_frame
	var road := main.find_child("Street_2Lane", true, false) as MeshInstance3D
	if road == null:
		push_error("Street mesh not found")
		quit()
		return
	print("ROAD_PATH ", road.get_path(), " surface_count=", road.mesh.get_surface_count())
	for i in road.mesh.get_surface_count():
		var source := road.mesh.surface_get_material(i) as StandardMaterial3D
		var override := road.get_surface_override_material(i) as StandardMaterial3D
		var mat := override if override else source
		var arrays := road.mesh.surface_get_arrays(i)
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		print("SURFACE ", i, " source=", source.resource_name, " override=", override != null, " vertex_color=", mat.vertex_color_use_as_albedo, " tex=", mat.albedo_texture.resource_path if mat.albedo_texture else "<none>", " vertices=", vertices.size(), " vertex0=", vertices[0] if not vertices.is_empty() else "<none>", " uv0=", uvs[0] if not uvs.is_empty() else "<none>", " colors=", colors.size(), " sample=", colors[0] if not colors.is_empty() else "<none>")
	quit()
