extends Node

const SETTINGS_PATH: String = "user://settings.cfg"
const DEFAULT_SETTINGS: Dictionary = {
	"graphics": {
		"vsync_enabled": true,
		"render_scale": 1.0,
	},
	"audio": {
		"master_volume": 1.0,
		"music_volume": 1.0,
		"sfx_volume": 1.0,
	},
	"gameplay": {
		"camera_sensitivity": 1.0,
	},
}

signal setting_changed(section: String, key: String, value: Variant)

var _config: ConfigFile = ConfigFile.new()


func _ready() -> void:
	var load_result: Error = _config.load(SETTINGS_PATH)
	if load_result != OK and load_result != ERR_FILE_NOT_FOUND:
		push_warning("SettingsManager: settings could not be loaded (error %d)." % load_result)
	_apply_audio_settings()


func get_setting(section: String, key: String) -> Variant:
	if not DEFAULT_SETTINGS.has(section):
		return null
	var section_defaults: Dictionary = DEFAULT_SETTINGS[section]
	if not section_defaults.has(key):
		return null
	return _config.get_value(section, key, section_defaults[key])


func set_setting(section: String, key: String, value: Variant) -> Error:
	if not DEFAULT_SETTINGS.has(section):
		return ERR_INVALID_PARAMETER
	var section_defaults: Dictionary = DEFAULT_SETTINGS[section]
	if not section_defaults.has(key) or typeof(value) != typeof(section_defaults[key]):
		return ERR_INVALID_PARAMETER

	_config.set_value(section, key, value)
	var save_result: Error = _config.save(SETTINGS_PATH)
	if save_result != OK:
		push_warning("SettingsManager: settings could not be saved (error %d)." % save_result)
		return save_result

	if section == "audio":
		_apply_audio_settings()
	setting_changed.emit(section, key, value)
	return OK


func _apply_audio_settings() -> void:
	_set_bus_linear("Master", float(get_setting("audio", "master_volume")))
	_set_bus_linear("Music", float(get_setting("audio", "music_volume")))
	_set_bus_linear("SFX", float(get_setting("audio", "sfx_volume")))


func _set_bus_linear(bus_name: String, volume: float) -> void:
	var bus_index: int = AudioServer.get_bus_index(bus_name)
	if bus_index < 0:
		return
	var clamped: float = clampf(volume, 0.0, 1.0)
	var volume_db: float = linear_to_db(clamped) if clamped > 0.0 else -80.0
	AudioServer.set_bus_volume_db(bus_index, volume_db)
