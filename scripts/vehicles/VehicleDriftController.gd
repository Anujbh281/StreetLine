class_name VehicleDriftController
extends RefCounted

enum DriftState {
	GRIP,
	DRIFTING,
	RECOVERING,
}

var state: DriftState = DriftState.GRIP
var drift_dir: float = 0.0
var drift_charge_time: float = 0.0
var drift_straight_timer: float = 0.0
var grip_blend: float = 1.0
var boost_timer: float = 0.0
var boost_amount: float = 0.0

var drift_min_speed_ms: float = 25.0 / 3.6
var drift_grip_lateral: float = 2.45
var drift_turn_rate: float = 1.65
var drift_counter_steer_authority: float = 1.35
var drift_recovery_rate: float = 4.2
var drift_straighten_grace_time: float = 0.18
var enable_drift_boost: bool = true
var drift_boost_min_charge: float = 0.45
var drift_boost_multiplier: float = 0.14
var drift_boost_duration: float = 0.72


func configure(configuration: Resource) -> void:
	if configuration != null:
		drift_min_speed_ms = float(configuration.get("drift_min_speed_kmh")) / 3.6
		drift_grip_lateral = float(configuration.get("drift_grip_lateral"))
		drift_turn_rate = float(configuration.get("drift_turn_rate"))
		drift_counter_steer_authority = float(configuration.get("drift_counter_steer_authority"))
		drift_recovery_rate = float(configuration.get("drift_recovery_rate"))
		drift_straighten_grace_time = float(configuration.get("drift_straighten_grace_time"))
		enable_drift_boost = bool(configuration.get("enable_drift_boost"))
		drift_boost_min_charge = float(configuration.get("drift_boost_min_charge"))
		drift_boost_multiplier = float(configuration.get("drift_boost_multiplier"))
		drift_boost_duration = float(configuration.get("drift_boost_duration"))
	reset()


func reset() -> void:
	state = DriftState.GRIP
	drift_dir = 0.0
	drift_charge_time = 0.0
	drift_straight_timer = 0.0
	grip_blend = 1.0
	boost_timer = 0.0
	boost_amount = 0.0


func update(delta: float, handbrake: bool, forward_speed: float, horizontal_speed: float, steer_input: float, slip_angle: float) -> Dictionary:
	if boost_timer > 0.0:
		boost_timer = maxf(0.0, boost_timer - delta)
		var boost_ratio := boost_timer / maxf(drift_boost_duration, 0.01)
		boost_amount = drift_boost_multiplier * smoothstep(0.0, 1.0, boost_ratio)
	else:
		boost_amount = 0.0

	match state:
		DriftState.GRIP:
			grip_blend = move_toward(grip_blend, 1.0, drift_recovery_rate * delta)
			drift_straight_timer = 0.0
			drift_charge_time = 0.0
			if handbrake and forward_speed > drift_min_speed_ms and absf(steer_input) > 0.12:
				state = DriftState.DRIFTING
				drift_dir = -signf(steer_input)
				drift_charge_time = 0.0
				drift_straight_timer = 0.0

		DriftState.DRIFTING:
			grip_blend = move_toward(grip_blend, 0.0, 7.5 * delta)
			drift_charge_time = minf(drift_charge_time + delta, 1.2)
			if absf(slip_angle) < deg_to_rad(8.0):
				drift_straight_timer += delta
			else:
				drift_straight_timer = 0.0

			var should_exit: bool = (
				not handbrake
				or horizontal_speed < drift_min_speed_ms * 0.85
				or forward_speed < 2.0
				or drift_straight_timer >= drift_straighten_grace_time
			)
			if should_exit:
				return exit_drift(not handbrake and horizontal_speed >= drift_min_speed_ms)

		DriftState.RECOVERING:
			grip_blend = move_toward(grip_blend, 1.0, drift_recovery_rate * delta)
			if handbrake and forward_speed > drift_min_speed_ms and absf(steer_input) > 0.15:
				state = DriftState.DRIFTING
				drift_dir = -signf(steer_input)
				drift_charge_time = 0.0
				drift_straight_timer = 0.0
			elif grip_blend >= 0.98 and absf(slip_angle) < deg_to_rad(6.0):
				state = DriftState.GRIP
				drift_dir = 0.0

	return {"exited": false, "boost_earned": false}


func exit_drift(allow_boost: bool) -> Dictionary:
	var earned_boost: bool = (
		enable_drift_boost
		and allow_boost
		and drift_charge_time >= drift_boost_min_charge
	)
	state = DriftState.RECOVERING
	drift_charge_time = 0.0
	drift_straight_timer = 0.0
	if earned_boost:
		boost_timer = drift_boost_duration
		boost_amount = drift_boost_multiplier
	return {"exited": true, "boost_earned": earned_boost}
