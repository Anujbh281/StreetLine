extends Node

signal profile_changed(profile: Dictionary)

const SAVE_PATH := "user://profile.json"
const TEMP_PATH := "user://profile.json.tmp"
const BACKUP_PATH := "user://profile.json.bak"

var profile: Dictionary = {}


func _ready() -> void:
	_load_profile()


func _default_profile() -> Dictionary:
	return {
		"coins": 28500,
		"gems": 420,
		"tokens": 18,
		"xp": 12680,
		"level": 12,
		"trophies": 1250,
		"daily_claim_date": "",
		"daily_streak": 0,
		"challenge_date": "",
		"challenge_ready": false,
		"challenge_claimed": false,
		"unlocked_paints": ["default"],
		"selected_paint": "default",
		"garage_vehicle": 0,
		"garage_paint": 2,
		"garage_finish": "Gloss",
		"garage_finish_index": 0,
		"garage_rim": "Silver",
		"garage_rim_style": 0,
		"garage_rim_color": 0,
		"garage_kit": 0,
		"garage_tint": 0.18,
		"garage_caliper": "Red",
		"garage_caliper_index": 0,
		"garage_underglow": true,
		"garage_underglow_color": 2,
		"upgrades": {},
		"personal_bests": {},
		"race_history": [],
	}


func _load_profile() -> void:
	profile = _default_profile()
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file == null:
		push_warning("ProfileManager: Could not read profile.json (error %d)." % FileAccess.get_open_error())
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if not parsed is Dictionary:
		push_warning("ProfileManager: profile.json is invalid; starting a fresh local profile.")
		save_profile()
		return
	for key in profile:
		if parsed.has(key):
			profile[key] = parsed[key]
	profile["coins"] = maxi(0, int(profile.get("coins", 0)))
	profile["gems"] = maxi(0, int(profile.get("gems", 0)))
	profile["tokens"] = maxi(0, int(profile.get("tokens", 0)))
	profile["xp"] = maxi(0, int(profile.get("xp", 0)))
	profile["level"] = maxi(1, int(profile.get("level", 1)))
	profile["trophies"] = maxi(0, int(profile.get("trophies", 0)))
	if not (profile["unlocked_paints"] is Array):
		profile["unlocked_paints"] = ["default"]
	if not (profile["upgrades"] is Dictionary):
		profile["upgrades"] = {}
	if not (profile["personal_bests"] is Dictionary):
		profile["personal_bests"] = {}
	if not (profile["race_history"] is Array):
		profile["race_history"] = []
	_refresh_challenge_day()


func save_profile() -> Error:
	var file := FileAccess.open(TEMP_PATH, FileAccess.WRITE)
	if file == null:
		var open_error := FileAccess.get_open_error()
		push_error("ProfileManager: Could not write temporary profile (error %d)." % open_error)
		return open_error
	file.store_string(JSON.stringify(profile, "\t"))
	file.flush()
	var write_error := file.get_error()
	file.close()
	if write_error != OK:
		push_error("ProfileManager: Could not flush profile data (error %d)." % write_error)
		return write_error

	var target := ProjectSettings.globalize_path(SAVE_PATH)
	var temp := ProjectSettings.globalize_path(TEMP_PATH)
	var backup := ProjectSettings.globalize_path(BACKUP_PATH)
	if FileAccess.file_exists(BACKUP_PATH):
		var remove_backup_error := DirAccess.remove_absolute(backup)
		if remove_backup_error != OK:
			push_error("ProfileManager: Could not remove old profile backup (error %d)." % remove_backup_error)
			return remove_backup_error
	var had_profile := FileAccess.file_exists(SAVE_PATH)
	if had_profile:
		var backup_error := DirAccess.rename_absolute(target, backup)
		if backup_error != OK:
			push_error("ProfileManager: Could not preserve the previous profile (error %d)." % backup_error)
			return backup_error
	var save_error := DirAccess.rename_absolute(temp, target)
	if save_error != OK:
		if had_profile:
			DirAccess.rename_absolute(backup, target)
		push_error("ProfileManager: Could not replace profile.json (error %d)." % save_error)
		return save_error
	if had_profile:
		DirAccess.remove_absolute(backup)
	profile_changed.emit(profile.duplicate(true))
	return OK


func has_claimed_daily() -> bool:
	return String(profile.get("daily_claim_date", "")) == _today_key()


func claim_daily_reward() -> bool:
	if has_claimed_daily():
		return false
	var previous := profile.duplicate(true)
	var last_claim := String(profile.get("daily_claim_date", ""))
	var streak := int(profile.get("daily_streak", 0)) + 1 if last_claim == _yesterday_key() else 1
	profile["daily_claim_date"] = _today_key()
	profile["daily_streak"] = streak
	profile["coins"] = int(profile.get("coins", 0)) + 500 + mini(int(profile["daily_streak"]) - 1, 7) * 100
	profile["gems"] = int(profile.get("gems", 0)) + 5
	profile["tokens"] = int(profile.get("tokens", 0)) + 1
	if save_profile() != OK:
		profile = previous
		return false
	return true


func record_race(mode_id: String, track_id: String, race_time: float, drift_score: int, position: int) -> void:
	var previous_profile := profile.duplicate(true)
	_refresh_challenge_day()
	var key := "%s:%s" % [mode_id.to_upper(), track_id]
	var bests: Dictionary = profile.get("personal_bests", {})
	var previous: Dictionary = bests.get(key, {})
	var metric := float(drift_score) if mode_id.to_upper() == "DRIFT" else race_time
	var previous_metric := float(previous.get("metric", -INF if mode_id.to_upper() == "DRIFT" else INF))
	var improved := metric > previous_metric if mode_id.to_upper() == "DRIFT" else metric < previous_metric
	if improved:
		bests[key] = {
			"mode": mode_id.to_upper(),
			"track": track_id,
			"time": race_time,
			"score": drift_score,
			"metric": metric,
		}
	profile["personal_bests"] = bests
	profile["coins"] = int(profile.get("coins", 0)) + 250 + (150 if position == 1 else 0)
	profile["xp"] = int(profile.get("xp", 0)) + 100 + (50 if position == 1 else 0)
	profile["level"] = maxi(int(profile.get("level", 1)), floori(float(profile["xp"]) / 1000.0) + 1)
	if position == 1:
		profile["trophies"] = int(profile.get("trophies", 0)) + 25
	var history: Array = profile.get("race_history", [])
	history.push_front({
		"mode": mode_id.to_upper(),
		"track": track_id,
		"time": race_time,
		"score": drift_score,
		"position": position,
	})
	while history.size() > 20:
		history.pop_back()
	profile["race_history"] = history
	if position == 1 or (mode_id.to_upper() == "DRIFT" and drift_score >= 2500) or (mode_id.to_upper() == "DRAG" and race_time <= 18.0):
		profile["challenge_ready"] = true
	if save_profile() != OK:
		profile = previous_profile


func purchase_paint(paint_id: String, cost: int, currency: String = "coins") -> bool:
	var paints: Array = profile.get("unlocked_paints", [])
	if not (currency in ["coins", "gems", "tokens"]) or paint_id in paints or cost < 0 or int(profile.get(currency, 0)) < cost:
		return false
	var previous := profile.duplicate(true)
	profile[currency] = int(profile.get(currency, 0)) - cost
	paints.append(paint_id)
	profile["unlocked_paints"] = paints
	if save_profile() != OK:
		profile = previous
		return false
	return true


func select_paint(paint_id: String) -> bool:
	var paints: Array = profile.get("unlocked_paints", [])
	if not (paint_id in paints):
		return false
	var previous := profile.duplicate(true)
	profile["selected_paint"] = paint_id
	if save_profile() != OK:
		profile = previous
		return false
	return true


func claim_challenge_reward() -> bool:
	_refresh_challenge_day()
	if not bool(profile.get("challenge_ready", false)) or bool(profile.get("challenge_claimed", false)):
		return false
	var previous := profile.duplicate(true)
	profile["challenge_claimed"] = true
	profile["coins"] = int(profile.get("coins", 0)) + 1000
	profile["gems"] = int(profile.get("gems", 0)) + 10
	if save_profile() != OK:
		profile = previous
		return false
	return true


func buy_upgrade(upgrade_id: String, cost: int, currency: String = "coins") -> bool:
	var upgrades: Dictionary = profile.get("upgrades", {})
	if not (currency in ["coins", "gems", "tokens"]) or cost < 0 or int(profile.get(currency, 0)) < cost:
		return false
	var previous := profile.duplicate(true)
	profile[currency] = int(profile.get(currency, 0)) - cost
	upgrades[upgrade_id] = int(upgrades.get(upgrade_id, 0)) + 1
	profile["upgrades"] = upgrades
	if save_profile() != OK:
		profile = previous
		return false
	return true


func _today_key() -> String:
	var date := Time.get_date_dict_from_system()
	return "%04d-%02d-%02d" % [date["year"], date["month"], date["day"]]


func _yesterday_key() -> String:
	var now := Time.get_date_dict_from_system()
	var current_date := {
		"year": now["year"],
		"month": now["month"],
		"day": now["day"],
		"hour": 12,
		"minute": 0,
		"second": 0,
	}
	var yesterday := Time.get_datetime_dict_from_unix_time(Time.get_unix_time_from_datetime_dict(current_date) - 86400)
	return "%04d-%02d-%02d" % [yesterday["year"], yesterday["month"], yesterday["day"]]


func _refresh_challenge_day() -> void:
	var today := _today_key()
	if String(profile.get("challenge_date", "")) != today:
		profile["challenge_date"] = today
		profile["challenge_ready"] = false
		profile["challenge_claimed"] = false
