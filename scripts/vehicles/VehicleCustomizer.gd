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

	var geom := _collect_body_geometry(car_root)
	var body_aabb: AABB = geom["aabb"]
	var triangles: PackedVector3Array = geom["triangles"]
	var wheel_aabbs: Array[AABB] = geom["wheels"]
	if body_aabb.size == Vector3.ZERO:
		return

	var root := Node3D.new()
	root.name = "AeroKit"
	car_root.add_child(root)

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#111827")
	mat.metallic = 0.72
	mat.roughness = 0.30

	var center_x := body_aabb.get_center().x
	var width := clampf(body_aabb.size.x * 0.88, 1.25, 1.90)

	# Front splitter / street lip (Kit 1 & Kit 3)
	if kit_idx == 1 or kit_idx == 3:
		var chin_y_limit := body_aabb.position.y + 0.14
		var front_chin_z := -INF
		for v in triangles:
			if v.z > body_aabb.get_center().z and v.y <= chin_y_limit and absf(v.x - center_x) <= width * 0.36:
				front_chin_z = maxf(front_chin_z, v.z)
		if is_inf(front_chin_z):
			front_chin_z = body_aabb.end.z - 0.18
		var lip_depth := 0.24
		var lip_z := front_chin_z + 0.01 - lip_depth * 0.5
		var sample_y := INF
		for sx: float in [-0.24, 0.0, 0.24]:
			for sz: float in [front_chin_z - 0.04, front_chin_z - 0.12]:
				var hit_y := _raycast_body_y(triangles, center_x + sx * width, sz, body_aabb.position.y - 0.5, 1.0)
				if not is_nan(hit_y):
					sample_y = minf(sample_y, hit_y)
		if is_inf(sample_y):
			sample_y = body_aabb.position.y + 0.04
		var lip := MeshInstance3D.new()
		lip.name = "FrontSplitter"
		var lm := BoxMesh.new()
		lm.size = Vector3(width, 0.05, lip_depth)
		lip.mesh = lm
		# Top of splitter tucks ~0.015m into the bumper underside for zero gap.
		lip.position = Vector3(center_x, sample_y - 0.010, lip_z)
		lip.material_override = mat
		root.add_child(lip)

	# Rear GT wing / spoiler (Kit 2 & Kit 3)
	if kit_idx >= 2:
		var wing_width := clampf(body_aabb.size.x * 0.84, 1.20, 1.80)
		var strut_half_x := wing_width * 0.30
		var wing_z := body_aabb.position.z + 0.24
		var left_deck_y := NAN
		var right_deck_y := NAN
		var best_score := -INF
		var min_deck_y := body_aabb.position.y + body_aabb.size.y * 0.42
		var max_allowed_deck_y := body_aabb.end.y - 0.05

		for z_off: float in [0.16, 0.22, 0.28, 0.34, 0.40, 0.46]:
			var candidate_z := body_aabb.position.z + z_off
			var ly := _sample_strut_deck_y(triangles, center_x - strut_half_x, candidate_z, body_aabb.end.y + 0.5)
			var ry := _sample_strut_deck_y(triangles, center_x + strut_half_x, candidate_z, body_aabb.end.y + 0.5)
			if not is_nan(ly) and not is_nan(ry):
				var avg_y := (ly + ry) * 0.5
				if avg_y >= min_deck_y and avg_y <= max_allowed_deck_y:
					var score := avg_y - z_off * 0.12
					if score > best_score:
						best_score = score
						wing_z = candidate_z
						left_deck_y = ly
						right_deck_y = ry

		if is_nan(left_deck_y):
			left_deck_y = body_aabb.position.y + body_aabb.size.y * 0.55
		if is_nan(right_deck_y):
			right_deck_y = left_deck_y

		var max_deck_y := maxf(left_deck_y, right_deck_y)
		var wing_y := minf(max_deck_y + 0.20, body_aabb.end.y + 0.10)
		wing_y = maxf(wing_y, max_deck_y + 0.15)

		var wing := MeshInstance3D.new()
		wing.name = "RearWing"
		var wm := BoxMesh.new()
		wm.size = Vector3(wing_width, 0.055, 0.26)
		wing.mesh = wm
		wing.position = Vector3(center_x, wing_y, wing_z)
		wing.material_override = mat
		root.add_child(wing)

		# Endplates on the wing tips
		for side_sign: float in [-1.0, 1.0]:
			var plate := MeshInstance3D.new()
			plate.name = "WingEndplate"
			var pm := BoxMesh.new()
			pm.size = Vector3(0.03, 0.13, 0.30)
			plate.mesh = pm
			plate.position = Vector3(center_x + side_sign * (wing_width * 0.5 + 0.01), wing_y - 0.01, wing_z)
			plate.material_override = mat
			root.add_child(plate)

		var strut_specs := [
			{"x": center_x - strut_half_x, "deck_y": left_deck_y},
			{"x": center_x + strut_half_x, "deck_y": right_deck_y},
		]
		for spec in strut_specs:
			var deck_y: float = float(spec["deck_y"])
			# Embed strut base 0.025m into the trunk deck so there is zero hairline gap.
			var strut_bottom := deck_y - 0.025
			var strut_top := wing_y
			var strut_h := maxf(0.08, strut_top - strut_bottom)
			var strut := MeshInstance3D.new()
			strut.name = "WingStrut"
			var sm := BoxMesh.new()
			sm.size = Vector3(0.045, strut_h, 0.12)
			strut.mesh = sm
			strut.position = Vector3(float(spec["x"]), (strut_top + strut_bottom) * 0.5, wing_z)
			strut.material_override = mat
			root.add_child(strut)

	# Side skirts & rear diffuser (Kit 3 Track Kit)
	if kit_idx == 3:
		_add_track_skirts_and_diffuser(root, mat, body_aabb, triangles, wheel_aabbs, center_x, width)


static func _add_track_skirts_and_diffuser(
	root: Node3D,
	mat: StandardMaterial3D,
	body_aabb: AABB,
	triangles: PackedVector3Array,
	wheel_aabbs: Array[AABB],
	center_x: float,
	width: float
) -> void:
	var rear_wheel_front_z := -INF
	var front_wheel_rear_z := INF
	for wa in wheel_aabbs:
		if wa.get_center().z < body_aabb.get_center().z:
			rear_wheel_front_z = maxf(rear_wheel_front_z, wa.end.z)
		else:
			front_wheel_rear_z = minf(front_wheel_rear_z, wa.position.z)

	if not is_inf(rear_wheel_front_z) and not is_inf(front_wheel_rear_z):
		var skirt_len := (front_wheel_rear_z - rear_wheel_front_z) - 0.14
		if skirt_len > 0.5:
			var skirt_z := (front_wheel_rear_z + rear_wheel_front_z) * 0.5
			var half_w := body_aabb.size.x * 0.45
			for side_sign: float in [-1.0, 1.0]:
				var sx := center_x + side_sign * half_w
				var hit_y := _raycast_body_y(triangles, center_x + side_sign * (half_w * 0.85), skirt_z, body_aabb.position.y - 0.5, 1.0)
				if is_nan(hit_y):
					hit_y = body_aabb.position.y + 0.03
				var skirt := MeshInstance3D.new()
				skirt.name = "SideSkirt"
				var sm := BoxMesh.new()
				sm.size = Vector3(0.08, 0.045, skirt_len)
				skirt.mesh = sm
				skirt.position = Vector3(sx, hit_y - 0.008, skirt_z)
				skirt.material_override = mat
				root.add_child(skirt)

	# Rear diffuser tucked under rear bumper
	var diff_z := body_aabb.position.z + 0.12
	var diff_y := INF
	for sx: float in [-0.22, 0.0, 0.22]:
		var hit_y := _raycast_body_y(triangles, center_x + sx * width, diff_z, body_aabb.position.y - 0.5, 1.0)
		if not is_nan(hit_y):
			diff_y = minf(diff_y, hit_y)
	if is_inf(diff_y):
		diff_y = body_aabb.position.y + 0.05
	var diff_w := clampf(body_aabb.size.x * 0.50, 0.82, 1.15)
	var diff := MeshInstance3D.new()
	diff.name = "RearDiffuser"
	var dm := BoxMesh.new()
	dm.size = Vector3(diff_w, 0.05, 0.22)
	diff.mesh = dm
	diff.position = Vector3(center_x, diff_y - 0.01, diff_z)
	diff.material_override = mat
	root.add_child(diff)


static func _sample_strut_deck_y(triangles: PackedVector3Array, x: float, z: float, y_start: float) -> float:
	var min_hit := INF
	for dz: float in [-0.04, 0.0, 0.04]:
		var hy := _raycast_body_y(triangles, x, z + dz, y_start, -1.0)
		if not is_nan(hy):
			min_hit = minf(min_hit, hy)
	return NAN if is_inf(min_hit) else min_hit


static func _raycast_body_y(triangles: PackedVector3Array, x: float, z: float, y_start: float, dir_y: float) -> float:
	var from := Vector3(x, y_start, z)
	var dir := Vector3(0.0, dir_y, 0.0)
	var best_y := -INF if dir_y < 0.0 else INF
	var found := false
	var count := triangles.size()
	var i := 0
	while i + 2 < count:
		var hit: Variant = Geometry3D.ray_intersects_triangle(from, dir, triangles[i], triangles[i + 1], triangles[i + 2])
		if hit != null:
			var hy: float = (hit as Vector3).y
			if dir_y < 0.0:
				best_y = maxf(best_y, hy)
			else:
				best_y = minf(best_y, hy)
			found = true
		i += 3
	return best_y if found else NAN


static func _collect_body_geometry(car_root: Node3D) -> Dictionary:
	var body_aabb := AABB()
	var has_any := false
	var triangles := PackedVector3Array()
	var wheels: Array[AABB] = []
	for obj in car_root.find_children("*", "MeshInstance3D", true, false):
		var mi := obj as MeshInstance3D
		if mi.mesh == null or _is_custom_addon(mi):
			continue
		var xf := _relative_transform(car_root, mi)
		var wa := _transformed_aabb(xf, mi.mesh.get_aabb())
		if _has_wheel_ancestor(mi) or _name_is_wheel(mi.name):
			wheels.append(wa)
			continue
		body_aabb = wa if not has_any else body_aabb.merge(wa)
		has_any = true
		for s in mi.mesh.get_surface_count():
			var arrays := mi.mesh.surface_get_arrays(s)
			if arrays.size() <= Mesh.ARRAY_VERTEX or arrays[Mesh.ARRAY_VERTEX] == null:
				continue
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			if arrays.size() > Mesh.ARRAY_INDEX and arrays[Mesh.ARRAY_INDEX] != null:
				var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
				var j := 0
				while j + 2 < idx.size():
					triangles.append(xf * verts[idx[j]])
					triangles.append(xf * verts[idx[j + 1]])
					triangles.append(xf * verts[idx[j + 2]])
					j += 3
			else:
				var j := 0
				while j + 2 < verts.size():
					triangles.append(xf * verts[j])
					triangles.append(xf * verts[j + 1])
					triangles.append(xf * verts[j + 2])
					j += 3
	return {"aabb": body_aabb, "triangles": triangles, "wheels": wheels}


static func _relative_transform(ancestor: Node3D, node: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = node
	while cur != null and cur != ancestor:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf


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
