class_name VehicleCustomizer
extends RefCounted

## Shared 3D vehicle customization helper for both Garage and in-race PlayerVehicle.
## Recolors the primary body palette cell in glTF textures, applies finish PBR
## (GLOSS / METALLIC / MATTE), tints glass, colors rims, attaches aero kits,
## and tucks realistic brake calipers cleanly inside each wheel barrel.

const PAINTS: Array[Color] = [
	Color("#E9F4FF"),
	Color("#EF3340"),
	Color("#00A6D6"),
	Color("#F5B82E"),
	Color("#8B5CF6"),
	Color("#111827"),
]

const RIM_COLORS: Array[Color] = [
	Color("#CBD5E1"),
	Color("#343B4B"),
	Color("#EAB308"),
	Color("#0B1220"),
	Color("#22D3EE"),
]

const CALIPER_COLORS: Array[Color] = [
	Color("#EF4444"),
	Color("#FACC15"),
	Color("#22D3EE"),
	Color("#A855F7"),
]


static func apply_from_profile(car_root: Node3D, profile: Dictionary) -> void:
	if car_root == null:
		return
	var paint_idx := posmod(int(profile.get("garage_paint", 2)), PAINTS.size())
	var finish_idx := posmod(int(profile.get("garage_finish_index", 0)), 3)
	var rim_style := posmod(int(profile.get("garage_rim_style", 0)), 4)
	var rim_color_idx := posmod(int(profile.get("garage_rim_color", 0)), RIM_COLORS.size())
	var kit_idx := posmod(int(profile.get("garage_kit", 0)), 4)
	var tint := clampf(float(profile.get("garage_tint", 0.18)), 0.0, 0.75)
	var caliper_idx := posmod(int(profile.get("garage_caliper_index", 0)), CALIPER_COLORS.size())
	apply_customization(
		car_root,
		PAINTS[paint_idx],
		finish_idx,
		rim_style,
		RIM_COLORS[rim_color_idx],
		kit_idx,
		tint,
		CALIPER_COLORS[caliper_idx]
	)


static func apply_customization(
	car_root: Node3D,
	body_color: Color,
	finish_idx: int,
	rim_style: int,
	rim_tint: Color,
	kit_idx: int,
	tint: float,
	caliper_color: Color
) -> void:
	if car_root == null:
		return

	for obj in car_root.find_children("*", "MeshInstance3D", true, false):
		var mi := obj as MeshInstance3D
		if mi.mesh == null:
			continue
		if _is_custom_addon(mi):
			continue

		var is_wheel := _has_wheel_ancestor(mi) or _name_is_wheel(mi.name)
		var sc := mi.mesh.get_surface_count()
		for s in sc:
			var base_mat := mi.mesh.surface_get_material(s)
			if base_mat == null:
				base_mat = mi.get_active_material(s)
			var mat: StandardMaterial3D
			if base_mat is StandardMaterial3D:
				mat = base_mat.duplicate() as StandardMaterial3D
			else:
				mat = StandardMaterial3D.new()
			if mat == null:
				mat = StandardMaterial3D.new()
			var mat_name := String(base_mat.resource_name).to_lower() if base_mat != null else ""
			var mesh_name := String(mi.name).to_lower()

			var is_glass := (
				mat_name.contains("glass")
				or mat_name.contains("window")
				or mesh_name.contains("glass")
				or mesh_name.contains("window")
				or (base_mat is BaseMaterial3D and (base_mat as BaseMaterial3D).albedo_color.a < 0.95)
			)

			if is_glass:
				mat.albedo_texture = null
				mat.albedo_color = Color(0.02, 0.04, 0.08, clampf(0.26 + tint * 0.90, 0.25, 0.94))
				mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				mat.roughness = 0.08
				mat.metallic = 0.14
				mat.clearcoat_enabled = true
				mat.clearcoat = 0.65
				mi.set_surface_override_material(s, mat)
			elif is_wheel:
				if mat.albedo_texture != null:
					var recolored := _recolor_rim_texture(mat.albedo_texture, rim_tint)
					if recolored != null:
						mat.albedo_texture = recolored
				else:
					mat.albedo_color = rim_tint
				mat.albedo_color = Color.WHITE if mat.albedo_texture != null else rim_tint
				var rim_metal_table := [0.50, 0.82, 0.90, 0.75]
				var rim_rough_table := [0.38, 0.22, 0.18, 0.28]
				var r_idx := posmod(rim_style, 4)
				mat.metallic = rim_metal_table[r_idx]
				mat.roughness = rim_rough_table[r_idx]
				mi.set_surface_override_material(s, mat)
			else:
				# Primary car body surface (keep headlights/taillights/trim untouched in palette!)
				if mat.albedo_texture != null:
					var target_rgb := _detect_body_palette_color(mi.mesh, s, mat.albedo_texture)
					var recolored_body := _recolor_body_texture(mat.albedo_texture, target_rgb, body_color)
					if recolored_body != null:
						mat.albedo_texture = recolored_body
					mat.albedo_color = Color.WHITE
				else:
					mat.albedo_color = body_color
				_apply_finish_pbr(mat, finish_idx)
				mi.set_surface_override_material(s, mat)

	_apply_aero_kit(car_root, kit_idx)
	_clear_rim_details(car_root)


static func _apply_finish_pbr(mat: StandardMaterial3D, finish_idx: int) -> void:
	match posmod(finish_idx, 3):
		0: # GLOSS
			mat.metallic = 0.22
			mat.roughness = 0.14
			mat.clearcoat_enabled = true
			mat.clearcoat = 0.90
			mat.clearcoat_roughness = 0.08
		1: # METALLIC
			mat.metallic = 0.85
			mat.roughness = 0.24
			mat.clearcoat_enabled = true
			mat.clearcoat = 0.72
			mat.clearcoat_roughness = 0.14
		2: # MATTE
			mat.metallic = 0.06
			mat.roughness = 0.80
			mat.clearcoat_enabled = false
			mat.clearcoat = 0.0


static func _detect_body_palette_color(mesh: Mesh, surface_idx: int, tex: Texture2D) -> Color:
	var img := tex.get_image()
	if img == null or img.is_empty():
		return Color("#808080")
	var arrays := mesh.surface_get_arrays(surface_idx)
	if arrays.size() <= Mesh.ARRAY_TEX_UV or arrays[Mesh.ARRAY_TEX_UV] == null:
		return Color("#808080")
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var w := img.get_width()
	var h := img.get_height()
	var counts: Dictionary = {}
	var colors: Dictionary = {}
	for uv in uvs:
		var px := clampi(int(uv.x * float(w)), 0, w - 1)
		var py := clampi(int(uv.y * float(h)), 0, h - 1)
		var c := img.get_pixel(px, py)
		var lum := c.r * 0.299 + c.g * 0.587 + c.b * 0.114
		# Skip near-black trim/rubber, pure white headlights, and bright red taillights
		if lum < 0.15 or lum > 0.94:
			continue
		if c.r > 0.65 and c.g < 0.15 and c.b < 0.15:
			continue
		var key := "%d_%d_%d" % [roundi(c.r * 32.0), roundi(c.g * 32.0), roundi(c.b * 32.0)]
		counts[key] = int(counts.get(key, 0)) + 1
		colors[key] = c
	if counts.is_empty():
		return Color("#808080")
	var best_key := ""
	var best_count := -1
	for k in counts:
		if int(counts[k]) > best_count:
			best_count = int(counts[k])
			best_key = String(k)
	return colors.get(best_key, Color("#808080"))


static func _recolor_body_texture(tex: Texture2D, target_rgb: Color, new_color: Color) -> ImageTexture:
	var src := tex.get_image()
	if src == null or src.is_empty():
		return null
	var img := src.duplicate() as Image
	if img.is_compressed():
		img.decompress()
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
	var w := img.get_width()
	var h := img.get_height()
	for y in h:
		for x in w:
			var c := img.get_pixel(x, y)
			var dr := c.r - target_rgb.r
			var dg := c.g - target_rgb.g
			var db := c.b - target_rgb.b
			if (dr * dr + dg * dg + db * db) <= 0.012:
				img.set_pixel(x, y, Color(new_color.r, new_color.g, new_color.b, c.a))
	return ImageTexture.create_from_image(img)


static func _recolor_rim_texture(tex: Texture2D, rim_tint: Color) -> ImageTexture:
	var src := tex.get_image()
	if src == null or src.is_empty():
		return null
	var img := src.duplicate() as Image
	if img.is_compressed():
		img.decompress()
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
	var w := img.get_width()
	var h := img.get_height()
	for y in h:
		for x in w:
			var c := img.get_pixel(x, y)
			var max_c := maxf(c.r, maxf(c.g, c.b))
			var min_c := minf(c.r, minf(c.g, c.b))
			# Neutral silver/grey rim pixels (keep dark #1c1c1c tire rubber intact!)
			if min_c > 0.36 and max_c < 0.88 and (max_c - min_c) < 0.14:
				var shade := clampf((c.r + c.g + c.b) / 3.0 / 0.65, 0.72, 1.15)
				img.set_pixel(x, y, Color(
					clampf(rim_tint.r * shade, 0.0, 1.0),
					clampf(rim_tint.g * shade, 0.0, 1.0),
					clampf(rim_tint.b * shade, 0.0, 1.0),
					c.a
				))
	return ImageTexture.create_from_image(img)


static func _apply_aero_kit(car_root: Node3D, kit_idx: int) -> void:
	for node in car_root.get_children():
		if String(node.name) == "AeroKit":
			car_root.remove_child(node)
			node.queue_free()
	if kit_idx <= 0:
		return

	var body_aabb := _compute_body_aabb(car_root)
	if body_aabb.size == Vector3.ZERO:
		return

	var root := Node3D.new()
	root.name = "AeroKit"
	car_root.add_child(root)

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#111827")
	mat.metallic = 0.70
	mat.roughness = 0.32

	var width := clampf(body_aabb.size.x * 0.92, 1.35, 1.95)
	if kit_idx == 1 or kit_idx == 3:
		var lip := MeshInstance3D.new()
		var lm := BoxMesh.new()
		lm.size = Vector3(width, 0.08, 0.32)
		lip.mesh = lm
		lip.position = Vector3(body_aabb.get_center().x, body_aabb.position.y + 0.08, body_aabb.end.z - 0.06)
		lip.material_override = mat
		root.add_child(lip)

	if kit_idx >= 2:
		var wing_y := body_aabb.end.y - 0.04
		var wing_z := body_aabb.position.z + 0.14
		var wing := MeshInstance3D.new()
		var wm := BoxMesh.new()
		wm.size = Vector3(width * 0.95, 0.08, 0.28)
		wing.mesh = wm
		wing.position = Vector3(body_aabb.get_center().x, wing_y, wing_z)
		wing.material_override = mat
		root.add_child(wing)
		for sx in [-0.36, 0.36]:
			var strut := MeshInstance3D.new()
			var sm := BoxMesh.new()
			sm.size = Vector3(0.05, 0.22, 0.12)
			strut.mesh = sm
			strut.position = Vector3(body_aabb.get_center().x + sx * width, wing_y - 0.11, wing_z)
			strut.material_override = mat
			root.add_child(strut)


static func _clear_rim_details(car_root: Node3D) -> void:
	for node in car_root.get_children():
		if String(node.name) == "RimDetails":
			car_root.remove_child(node)
			node.queue_free()


static func _compute_body_aabb(car_root: Node3D) -> AABB:
	var root_inv := car_root.global_transform.affine_inverse()
	var total := AABB()
	var has_any := false
	for obj in car_root.find_children("*", "MeshInstance3D", true, false):
		var mi := obj as MeshInstance3D
		if mi.mesh == null or _is_custom_addon(mi) or _has_wheel_ancestor(mi):
			continue
		var a := _transformed_aabb(root_inv * mi.global_transform, mi.mesh.get_aabb())
		total = a if not has_any else total.merge(a)
		has_any = true
	return total


static func _find_wheel_meshes(car_root: Node3D) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for obj in car_root.find_children("*", "MeshInstance3D", true, false):
		var mi := obj as MeshInstance3D
		if mi.mesh == null or _is_custom_addon(mi):
			continue
		if _has_wheel_ancestor(mi) or _name_is_wheel(mi.name):
			out.append(mi)
	return out


static func _transformed_aabb(xf: Transform3D, local_aabb: AABB) -> AABB:
	var out := AABB()
	var first := true
	for xx in [local_aabb.position.x, local_aabb.end.x]:
		for yy in [local_aabb.position.y, local_aabb.end.y]:
			for zz in [local_aabb.position.z, local_aabb.end.z]:
				var p := xf * Vector3(xx, yy, zz)
				if first:
					out = AABB(p, Vector3.ZERO)
					first = false
				else:
					out = out.expand(p)
	return out


static func _is_custom_addon(node: Node) -> bool:
	var cur := node
	while cur != null:
		var n := String(cur.name)
		if n == "RimDetails" or n == "AeroKit":
			return true
		cur = cur.get_parent()
	return false


static func _has_wheel_ancestor(node: Node) -> bool:
	var cur := node.get_parent()
	while cur != null:
		if String(cur.name).begins_with("Wheel_"):
			return true
		cur = cur.get_parent()
	return false


static func _name_is_wheel(node_name: StringName) -> bool:
	var n := String(node_name).to_lower()
	return n.contains("wheel") or n.contains("tire") or n.contains("rim")
