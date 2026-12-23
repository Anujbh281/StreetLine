extends Node

## Up to 4-player LAN Wi-Fi multiplayer manager using Godot 4's ENetMultiplayerPeer
## plus PacketPeerUDP subnet discovery (and manual IPv4 fallback).

signal lobby_updated(players: Array)
signal servers_updated(servers: Array)
signal connection_status_changed(status_text: String, is_error: bool)
signal race_start_received(config_dict: Dictionary)
signal waiting_for_players_updated(ready_count: int, total_count: int)
signal all_peers_ready_for_countdown(lead_in_sec: float)
signal peer_state_received(peer_id: int, snapshot: Dictionary)
signal peer_finished_received(peer_id: int, result_dict: Dictionary)
signal peer_disconnected_from_race(peer_id: int)
signal session_closed

@export var game_port: int = 7777
@export var discovery_port: int = 7778
@export var max_players: int = 4

const RACE_READY_TIMEOUT := 15.0
const COUNTDOWN_LEAD_IN := 0.25
const LAN_DISCOVERY_SCRIPT := preload("res://scripts/network/LanDiscoveryService.gd")

var is_host: bool = false
var is_connected_session: bool = false
var is_discovering: bool = false

# peer_id -> {id, name, color_index, car_index, ready, slot}
var players: Dictionary = {}
var discovered_servers: Dictionary = {}

var _enet_peer: ENetMultiplayerPeer
var _discovery: Node
var _last_snapshot_time: Dictionary = {}
var _race_ready_peers: Dictionary = {}
var _waiting_for_race_ready: bool = false
var _ready_timeout_timer: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_discovery = LAN_DISCOVERY_SCRIPT.new()
	_discovery.name = "LanDiscoveryService"
	add_child(_discovery)
	_discovery.servers_updated.connect(_on_discovery_servers_updated)
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


func _process(delta: float) -> void:
	# Host ready-barrier timeout so a dropped/hung client never stalls the race forever
	if is_host and _waiting_for_race_ready:
		_ready_timeout_timer -= delta
		if _ready_timeout_timer <= 0.0:
			_waiting_for_race_ready = false
			for pid in players.keys():
				if not _race_ready_peers.has(pid):
					if multiplayer.multiplayer_peer != null and int(pid) != 1:
						multiplayer.multiplayer_peer.disconnect_peer(int(pid))
					players.erase(pid)
			_broadcast_lobby_state()
			_rpc_begin_countdown.rpc(COUNTDOWN_LEAD_IN)


func get_local_lan_ip() -> String:
	var fallback := "127.0.0.1"
	for addr in IP.get_local_addresses():
		if addr.begins_with("192.168.") or addr.begins_with("10.") or addr.begins_with("172."):
			return addr
		if addr.contains(".") and not addr.begins_with("127.") and not addr.begins_with("169.254."):
			fallback = addr
	return fallback


func host_game() -> Error:
	leave_session()
	_enet_peer = ENetMultiplayerPeer.new()
	var err := _enet_peer.create_server(game_port, max_players - 1)
	if err != OK:
		_enet_peer = null
		connection_status_changed.emit("HOST FAILED (PORT %d BUSY?)" % game_port, true)
		return err

	multiplayer.multiplayer_peer = _enet_peer
	is_host = true
	is_connected_session = true
	players.clear()
	players[1] = _make_local_player_dict(1, 0)
	_discovery.start_broadcast(game_port, discovery_port)
	_configure_discovery_beacon()
	connection_status_changed.emit("HOSTING ON %s:%d" % [get_local_lan_ip(), game_port], false)
	lobby_updated.emit(get_sorted_players())
	return OK


func join_game(ip_address: String, port: int = -1) -> Error:
	var target_ip := ip_address.strip_edges()
	if target_ip.is_empty():
		connection_status_changed.emit("ENTER A VALID IPV4 ADDRESS", true)
		return ERR_INVALID_PARAMETER
	var target_port := game_port if port <= 0 else port
	leave_session()
	_enet_peer = ENetMultiplayerPeer.new()
	var err := _enet_peer.create_client(target_ip, target_port)
	if err != OK:
		_enet_peer = null
		connection_status_changed.emit("CONNECT FAILED (%s:%d)" % [target_ip, target_port], true)
		return err

	multiplayer.multiplayer_peer = _enet_peer
	is_host = false
	is_connected_session = false
	connection_status_changed.emit("CONNECTING TO %s:%d..." % [target_ip, target_port], false)
	return OK


func start_discovery() -> Error:
	var err: Error = _discovery.call("start_discovery", discovery_port)
	is_discovering = err == OK
	return err


func stop_discovery() -> void:
	is_discovering = false
	_discovery.stop_discovery()
	discovered_servers.clear()
	servers_updated.emit([])


func leave_session() -> void:
	_discovery.stop_all()
	is_discovering = false
	discovered_servers.clear()
	if _enet_peer != null:
		_enet_peer.close()
		_enet_peer = null
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer = null
	is_host = false
	is_connected_session = false
	players.clear()
	_last_snapshot_time.clear()
	_race_ready_peers.clear()
	_waiting_for_race_ready = false
	_ready_timeout_timer = 0.0
	RaceConfig.is_multiplayer = false
	session_closed.emit()


func get_sorted_players() -> Array:
	var list: Array = players.values()
	list.sort_custom(func(a, b): return int(a.get("slot", 0)) < int(b.get("slot", 0)))
	return list


func get_player_count() -> int:
	return players.size()


func get_discovered_servers_list() -> Array:
	if _discovery == null:
		return []
	return _discovery.get_discovered_servers()


func get_local_peer_id() -> int:
	if not is_connected_session or multiplayer.multiplayer_peer == null:
		return 1
	return multiplayer.get_unique_id()


func update_local_profile(player_name: String, color_index: int, car_index: int) -> void:
	var clean_name := player_name.strip_edges().to_upper().substr(0, 14)
	if clean_name.is_empty():
		clean_name = "RACER"
	RaceConfig.local_player_name = clean_name
	RaceConfig.local_color_index = posmod(color_index, RaceConfig.PLAYER_COLORS.size())
	GameManager.select_vehicle(car_index)

	if not is_connected_session:
		return
	var my_id := multiplayer.get_unique_id()
	if is_host:
		if players.has(1):
			players[1]["name"] = clean_name
			players[1]["color_index"] = RaceConfig.local_color_index
			players[1]["car_index"] = GameManager.selected_vehicle_index
			_broadcast_lobby_state()
	else:
		_rpc_register_player.rpc_id(1, clean_name, RaceConfig.local_color_index, GameManager.selected_vehicle_index)


func toggle_local_ready() -> void:
	if not is_connected_session:
		return
	var my_id := multiplayer.get_unique_id()
	if is_host:
		if players.has(1):
			players[1]["ready"] = not bool(players[1]["ready"])
			_broadcast_lobby_state()
	else:
		var next_ready := not bool(players.get(my_id, {}).get("ready", false))
		_rpc_set_ready.rpc_id(1, next_ready)


func host_push_race_config() -> void:
	if not is_host or not is_connected_session:
		return
	_configure_discovery_beacon()
	_rpc_sync_config.rpc(RaceConfig.get_summary_dict())


func host_start_race() -> void:
	if not is_host or not is_connected_session:
		return
	_discovery.stop_all()
	is_discovering = false
	discovered_servers.clear()
	_race_ready_peers.clear()
	_waiting_for_race_ready = true
	_ready_timeout_timer = RACE_READY_TIMEOUT
	var cfg := RaceConfig.get_summary_dict()
	if has_node("/root/AchievementManager"):
		AchievementManager.record_lan_race_started(players.size())
	_rpc_start_race.rpc(cfg)


func notify_race_scene_ready() -> void:
	if not is_connected_session or multiplayer.multiplayer_peer == null:
		return
	if is_host:
		_on_peer_scene_ready(1)
	else:
		_rpc_peer_scene_ready.rpc_id(1)


func _on_peer_scene_ready(peer_id: int) -> void:
	if not is_host or not _waiting_for_race_ready:
		return
	_race_ready_peers[peer_id] = true
	_rpc_waiting_status.rpc(_race_ready_peers.size(), players.size())
	_check_all_peers_ready()


func _check_all_peers_ready() -> void:
	if not is_host or not _waiting_for_race_ready:
		return
	for pid in players.keys():
		if not _race_ready_peers.has(pid):
			return
	_waiting_for_race_ready = false
	_rpc_begin_countdown.rpc(COUNTDOWN_LEAD_IN)


func send_vehicle_snapshot(snapshot: Dictionary) -> void:
	if not is_connected_session or multiplayer.multiplayer_peer == null:
		return
	_rpc_vehicle_snapshot.rpc(snapshot)


func send_finish_result(result_dict: Dictionary) -> void:
	if not is_connected_session or multiplayer.multiplayer_peer == null:
		return
	_rpc_player_finished.rpc(result_dict)


# ==============================================================================
# UDP DISCOVERY INTERNALS
# ==============================================================================

func _configure_discovery_beacon() -> void:
	if _discovery == null:
		return
	_discovery.configure_beacon(
		RaceConfig.local_player_name,
		RaceConfig.get_mode_id(),
		RaceConfig.selected_track_id,
		players.size(),
		max_players
	)


func _on_discovery_servers_updated(servers: Array) -> void:
	discovered_servers.clear()
	for server in servers:
		if typeof(server) == TYPE_DICTIONARY:
			var entry := server as Dictionary
			var ip := String(entry.get("ip", ""))
			var port := int(entry.get("port", game_port))
			discovered_servers["%s:%d" % [ip, port]] = entry
	servers_updated.emit(servers)


func _make_local_player_dict(peer_id: int, slot: int) -> Dictionary:
	return {
		"id": peer_id,
		"name": RaceConfig.local_player_name,
		"color_index": RaceConfig.local_color_index,
		"car_index": GameManager.selected_vehicle_index,
		"ready": peer_id == 1,
		"slot": slot,
	}


func _assign_next_slot() -> int:
	var used: Array[int] = []
	for p in players.values():
		used.append(int(p.get("slot", -1)))
	for s in max_players:
		if not (s in used):
			return s
	return players.size()


func _broadcast_lobby_state() -> void:
	if not is_host:
		return
	var list := get_sorted_players()
	_configure_discovery_beacon()
	_rpc_sync_lobby.rpc(list, RaceConfig.get_summary_dict())
	lobby_updated.emit(list)


# ==============================================================================
# ENET CALLBACKS
# ==============================================================================

func _on_peer_connected(peer_id: int) -> void:
	if not is_host:
		return
	if players.size() >= max_players:
		multiplayer.multiplayer_peer.disconnect_peer(peer_id)
		return
	players[peer_id] = {
		"id": peer_id,
		"name": "RACER %d" % (peer_id % 1000),
		"color_index": players.size() % RaceConfig.PLAYER_COLORS.size(),
		"car_index": 0,
		"ready": false,
		"slot": _assign_next_slot(),
	}
	_broadcast_lobby_state()


func _on_peer_disconnected(peer_id: int) -> void:
	if players.has(peer_id):
		players.erase(peer_id)
	if _race_ready_peers.has(peer_id):
		_race_ready_peers.erase(peer_id)
	if is_host:
		_broadcast_lobby_state()
		if _waiting_for_race_ready:
			_rpc_waiting_status.rpc(_race_ready_peers.size(), players.size())
			_check_all_peers_ready()
	else:
		lobby_updated.emit(get_sorted_players())
	peer_disconnected_from_race.emit(peer_id)


func _on_connected_to_server() -> void:
	is_connected_session = true
	connection_status_changed.emit("CONNECTED TO HOST", false)
	_rpc_register_player.rpc_id(1, RaceConfig.local_player_name, RaceConfig.local_color_index, GameManager.selected_vehicle_index)


func _on_connection_failed() -> void:
	leave_session()
	connection_status_changed.emit("CONNECTION FAILED — CHECK IP / FIREWALL", true)


func _on_server_disconnected() -> void:
	leave_session()
	connection_status_changed.emit("HOST DISCONNECTED", true)


# ==============================================================================
# RPC ENDPOINTS
# ==============================================================================

@rpc("any_peer", "reliable")
func _rpc_register_player(player_name: String, color_index: int, car_index: int) -> void:
	if not is_host:
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if not players.has(sender_id):
		return
	players[sender_id]["name"] = player_name.strip_edges().to_upper().substr(0, 14)
	players[sender_id]["color_index"] = posmod(color_index, RaceConfig.PLAYER_COLORS.size())
	players[sender_id]["car_index"] = posmod(car_index, GameManager.VEHICLE_CATALOG.size())
	_broadcast_lobby_state()


@rpc("any_peer", "reliable")
func _rpc_set_ready(ready_state: bool) -> void:
	if not is_host:
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if not players.has(sender_id):
		return
	players[sender_id]["ready"] = ready_state
	_broadcast_lobby_state()


@rpc("authority", "reliable")
func _rpc_sync_lobby(player_list: Array, config_dict: Dictionary) -> void:
	players.clear()
	for entry in player_list:
		if typeof(entry) == TYPE_DICTIONARY:
			var d := entry as Dictionary
			players[int(d["id"])] = d
	RaceConfig.apply_summary_dict(config_dict)
	lobby_updated.emit(get_sorted_players())


@rpc("authority", "reliable")
func _rpc_sync_config(config_dict: Dictionary) -> void:
	RaceConfig.apply_summary_dict(config_dict)
	lobby_updated.emit(get_sorted_players())


@rpc("authority", "call_local", "reliable")
func _rpc_start_race(config_dict: Dictionary) -> void:
	_discovery.stop_all()
	is_discovering = false
	discovered_servers.clear()
	RaceConfig.apply_summary_dict(config_dict)
	RaceConfig.is_multiplayer = true
	if has_node("/root/AchievementManager") and players.size() >= 2:
		AchievementManager.record_lan_race_started(players.size())
	race_start_received.emit(config_dict)
	RaceConfig.start_race(true)


@rpc("any_peer", "reliable")
func _rpc_peer_scene_ready() -> void:
	if not is_host:
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id == 0:
		sender_id = 1
	_on_peer_scene_ready(sender_id)


@rpc("authority", "call_local", "reliable")
func _rpc_waiting_status(ready_count: int, total_count: int) -> void:
	waiting_for_players_updated.emit(ready_count, total_count)


@rpc("authority", "call_local", "reliable")
func _rpc_begin_countdown(lead_in_sec: float) -> void:
	_waiting_for_race_ready = false
	all_peers_ready_for_countdown.emit(lead_in_sec)


@rpc("any_peer", "unreliable_ordered")
func _rpc_vehicle_snapshot(snapshot: Dictionary) -> void:
	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id == 0 or sender_id == get_local_peer_id():
		return
	peer_state_received.emit(sender_id, snapshot)


@rpc("any_peer", "call_local", "reliable")
func _rpc_player_finished(result_dict: Dictionary) -> void:
	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id == 0:
		sender_id = get_local_peer_id()
	peer_finished_received.emit(sender_id, result_dict)
