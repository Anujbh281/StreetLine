extends Node

## Emitted when a valid scene transition has been requested.
signal scene_change_started(target_path: String)
## Emitted after SceneTree reports that the new scene is active.
signal scene_change_completed(target_path: String)

var _transition_in_progress: bool = false
var _pending_target_path: String = ""


func _ready() -> void:
	get_tree().scene_changed.connect(_on_scene_changed)


func change_scene(target_path: String) -> Error:
	if _transition_in_progress:
		return ERR_BUSY
	if target_path.is_empty() or not ResourceLoader.exists(target_path, "PackedScene"):
		push_warning("SceneManager: scene does not exist or is not a PackedScene: %s" % target_path)
		return ERR_FILE_NOT_FOUND

	var packed_scene: PackedScene = ResourceLoader.load(target_path) as PackedScene
	if packed_scene == null:
		push_warning("SceneManager: could not load scene: %s" % target_path)
		return ERR_CANT_OPEN

	_transition_in_progress = true
	_pending_target_path = target_path
	scene_change_started.emit(target_path)
	var result: Error = get_tree().change_scene_to_packed(packed_scene)
	if result != OK:
		_transition_in_progress = false
		_pending_target_path = ""
		push_warning("SceneManager: scene transition failed with error %d." % result)
	return result


func _on_scene_changed() -> void:
	if not _transition_in_progress:
		return
	var completed_path: String = _pending_target_path
	_transition_in_progress = false
	_pending_target_path = ""
	scene_change_completed.emit(completed_path)
