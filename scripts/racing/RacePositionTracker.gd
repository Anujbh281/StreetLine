class_name RacePositionTracker
extends RefCounted

## Pure race-position calculations shared by RaceController and future position systems.
## This intentionally contains no scene, autoload, or UI dependencies.


static func crossed_finish_plane(
	prev_pos: Vector3,
	curr_pos: Vector3,
	finish_origin: Vector3,
	finish_forward: Vector3,
	finish_right: Vector3,
	road_half_width: float
) -> bool:
	var prev_rel := Vector3(
		prev_pos.x - finish_origin.x,
		0.0,
		prev_pos.z - finish_origin.z
	)
	var curr_rel := Vector3(
		curr_pos.x - finish_origin.x,
		0.0,
		curr_pos.z - finish_origin.z
	)
	var prev_distance := prev_rel.dot(finish_forward)
	var curr_distance := curr_rel.dot(finish_forward)
	if prev_distance > 0.0 or curr_distance <= 0.0:
		return false
	if curr_distance - prev_distance <= 0.001:
		return false

	var t := -prev_distance / (curr_distance - prev_distance)
	var hit_rel := prev_rel.lerp(curr_rel, t)
	var lateral_distance := hit_rel.dot(finish_right)
	return absf(lateral_distance) <= maxf(road_half_width * 1.6, road_half_width + 4.5)


static func nearest_path_index(position: Vector3, path_points: PackedVector3Array) -> int:
	var result := 0
	var best_distance_squared := INF
	for i in path_points.size():
		var point := path_points[i]
		var distance_squared := Vector2(position.x, position.z).distance_squared_to(
			Vector2(point.x, point.z)
		)
		if distance_squared < best_distance_squared:
			best_distance_squared = distance_squared
			result = i
	return result


static func clamp_progress(index: int, path_points: PackedVector3Array) -> float:
	if path_points.is_empty():
		return 0.0
	if path_points.size() == 1:
		return 1.0
	return clampf(float(index) / float(path_points.size() - 1), 0.0, 1.0)
