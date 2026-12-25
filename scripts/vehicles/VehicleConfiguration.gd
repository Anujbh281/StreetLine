class_name VehicleConfiguration
extends Resource

@export var display_name: String = "CORVETTE STINGRAY"
@export_file("*.gltf") var model_path: String = "res://CarsModel/corvette_stingray__low_poly_stylized/scene.gltf"
@export var vehicle_class: String = "SPORTS"

@export_group("Engine")
@export var max_speed_kmh: float = 210.0
@export var acceleration: float = 15.5
@export var brake_force: float = 26.0
@export var reverse_speed_kmh: float = 45.0
@export var rolling_resistance: float = 2.4
@export var aero_drag: float = 0.0016
@export var engine_idle_rpm: float = 0.16
@export var engine_redline_rpm: float = 1.0
@export var engine_base_hz: float = 58.0
@export var engine_top_pitch: float = 2.05
@export var engine_cadence_hz: float = 14.0
@export var engine_grit: float = 1.85

@export_group("Transmission")
@export var gear_ratios: Array[float] = [0.0, 3.20, 2.10, 1.50, 1.10, 0.85, 0.68]
@export var final_drive_ratio: float = 3.70
@export var manual_transmission: bool = false
@export var shift_cooldown: float = 0.12

@export_group("Steering and Grip")
@export var vehicle_mass_kg: float = 1600.0
@export var downforce_coeff: float = 0.012
@export var max_steer_angle_deg: float = 34.0
@export var min_steer_angle_deg: float = 15.0
@export var steer_speed: float = 8.5
@export var steer_return_speed: float = 12.0
@export var max_low_speed_yaw_rate: float = 2.35
@export var max_high_speed_yaw_rate: float = 1.15
@export var yaw_response: float = 11.0
@export var wheelbase: float = 2.65
@export var grip_lateral: float = 11.2
@export var wheel_radius: float = 0.36

@export_group("Drift")
@export var drift_min_speed_kmh: float = 25.0
@export var drift_grip_lateral: float = 2.45
@export var drift_turn_rate: float = 1.65
@export var drift_counter_steer_authority: float = 1.35
@export var max_drift_angle_deg: float = 48.0
@export var drift_scrub_drag: float = 7.2
@export var drift_straighten_grace_time: float = 0.18
@export var drift_recovery_rate: float = 4.2
@export var enable_drift_boost: bool = true
@export var drift_boost_min_charge: float = 0.45
@export var drift_boost_multiplier: float = 0.14
@export var drift_boost_duration: float = 0.72

@export_group("Suspension")
@export var suspension_stiffness: float = 46.0
@export var suspension_damping: float = 10.0
