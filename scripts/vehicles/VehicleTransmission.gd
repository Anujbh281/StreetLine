class_name VehicleTransmission
extends RefCounted

signal gear_changed(previous_gear: int, current_gear: int)
signal shift_sound_requested(upshift: bool)

var gear_index: int = 1
var rpm_normalized: float = 0.16
var manual_mode: bool = false
var shift_cooldown: float = 0.12
var idle_rpm: float = 0.16
var redline_rpm: float = 1.0
var gear_ratios: Array[float] = [0.0, 3.20, 2.10, 1.50, 1.10, 0.85, 0.68]
var reverse_speed_ms: float = 12.5

var _cooldown_timer: float = 0.0


func configure(configuration: Resource) -> void:
	if configuration == null:
		return
	manual_mode = configuration.manual_transmission
	shift_cooldown = configuration.shift_cooldown
	idle_rpm = configuration.engine_idle_rpm
	redline_rpm = configuration.engine_redline_rpm
	gear_ratios = configuration.gear_ratios.duplicate()
	reverse_speed_ms = maxf(configuration.reverse_speed_kmh / 3.6, 4.0)
	reset()


func reset() -> void:
	gear_index = 1
	rpm_normalized = idle_rpm
	_cooldown_timer = 0.0


func update(delta: float, forward_speed: float, total_speed: float, throttle: float, brake: float, race_locked: bool) -> void:
	_cooldown_timer = maxf(0.0, _cooldown_timer - delta)
	if race_locked:
		gear_index = 1
		rpm_normalized = clampf(idle_rpm + throttle * 0.68, idle_rpm, 0.88)
		return

	var previous_gear := gear_index
	if brake > 0.05 and forward_speed < -1.2:
		gear_index = 0
	elif forward_speed >= -0.5:
		var automatic_gear := clampi(int(ceilf(maxf(total_speed, 0.0) / 9.8)), 1, 6)
		if manual_mode:
			gear_index = clampi(gear_index, 1, 6)
		else:
			gear_index = automatic_gear

	if previous_gear != gear_index:
		gear_changed.emit(previous_gear, gear_index)
		shift_sound_requested.emit(gear_index > previous_gear)

	rpm_normalized = calculate_rpm(forward_speed, total_speed)


func calculate_rpm(forward_speed: float, total_speed: float) -> float:
	if gear_index == 0:
		return clampf(absf(forward_speed) / maxf(reverse_speed_ms, 1.0), idle_rpm, redline_rpm)
	var gear_speed := fposmod(total_speed, 9.8) / 9.8
	return clampf(idle_rpm + gear_speed * (redline_rpm - idle_rpm), idle_rpm, redline_rpm)


func get_gear_text() -> String:
	if gear_index == 0:
		return "R"
	if gear_index < 1:
		return "N"
	return str(gear_index)


func request_shift_up() -> bool:
	if not manual_mode or _cooldown_timer > 0.0:
		return false
	var previous_gear := gear_index
	if gear_index == 0:
		gear_index = 1
	elif gear_index >= 1:
		gear_index = clampi(gear_index + 1, 1, 6)
	if previous_gear != gear_index:
		_cooldown_timer = shift_cooldown
		gear_changed.emit(previous_gear, gear_index)
		shift_sound_requested.emit(true)
		return true
	return false


func request_shift_down() -> bool:
	if not manual_mode or _cooldown_timer > 0.0:
		return false
	var previous_gear := gear_index
	if gear_index > 1:
		gear_index = gear_index - 1
	elif gear_index == 1:
		gear_index = 0
	if previous_gear != gear_index:
		_cooldown_timer = shift_cooldown
		gear_changed.emit(previous_gear, gear_index)
		shift_sound_requested.emit(false)
		return true
	return false
