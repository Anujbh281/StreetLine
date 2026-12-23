class_name LanDiscoveryService
extends Node

## LAN UDP discovery only. ENet session and lobby state remain in LanManager.

signal servers_updated(servers: Array)

const BROADCAST_INTERVAL := 1.0
const STALE_TIMEOUT := 3.5

var is_discovering: bool = false
var is_broadcasting: bool = false

var game_port: int = 7777
var discovery_port: int = 7778
var max_players: int = 4
var host_name: String = "HOST"
var mode_id: String = "CIRCUIT"
var track_id: String = "circuit"
var player_count: int = 1

var _udp_broadcaster: PacketPeerUDP
var _udp_listener: PacketPeerUDP
var _discovered_servers: Dictionary = {}
var _broadcast_timer: float = 0.0
var _local_time: float = 0.0
var _last_prune_time: float = 0.0


func _process(delta: float) -> void:
	_local_time += delta

	if is_broadcasting and _udp_broadcaster != null:
		_broadcast_timer -= delta
		if _broadcast_timer <= 0.0:
			_broadcast_timer = BROADCAST_INTERVAL
			_send_discovery_beacon()

	if not is_discovering or _udp_listener == null:
		return

	var dirty := false
	while _udp_listener.get_available_packet_count() > 0:
		var packet := _udp_listener.get_packet()
		var sender_ip := _udp_listener.get_packet_ip()
		var parsed: Variant = JSON.parse_string(packet.get_string_from_utf8())
		if typeof(parsed) != TYPE_DICTIONARY:
			continue
		var data := parsed as Dictionary
		if String(data.get("game", "")) != "street-line":
			continue
		var port := int(data.get("port", game_port))
		var key := "%s:%d" % [sender_ip, port]
		_discovered_servers[key] = {
			"ip": sender_ip,
			"port": port,
			"host_name": String(data.get("host_name", "HOST")),
			"mode": String(data.get("mode", "CIRCUIT")),
			"track": String(data.get("track", "circuit")),
			"players": int(data.get("players", 1)),
			"max_players": int(data.get("max_players", max_players)),
			"last_seen": _local_time,
		}
		dirty = true

	if _local_time - _last_prune_time > 0.5:
		_last_prune_time = _local_time
		for key in _discovered_servers.keys():
			if _local_time - float(_discovered_servers[key].get("last_seen", 0.0)) > STALE_TIMEOUT:
				_discovered_servers.erase(key)
				dirty = true

	if dirty:
		servers_updated.emit(get_discovered_servers())


func start_discovery(port: int) -> Error:
	stop_discovery()
	_udp_listener = PacketPeerUDP.new()
	_udp_listener.set_broadcast_enabled(true)
	var err := _udp_listener.bind(port)
	if err != OK:
		_udp_listener = null
		return err
	is_discovering = true
	_discovered_servers.clear()
	servers_updated.emit([])
	return OK


func stop_discovery() -> void:
	is_discovering = false
	if _udp_listener != null:
		_udp_listener.close()
		_udp_listener = null
	_discovered_servers.clear()


func start_broadcast(game_server_port: int, udp_discovery_port: int) -> void:
	stop_broadcast()
	game_port = game_server_port
	discovery_port = udp_discovery_port
	_udp_broadcaster = PacketPeerUDP.new()
	_udp_broadcaster.set_broadcast_enabled(true)
	_udp_broadcaster.set_dest_address("255.255.255.255", discovery_port)
	is_broadcasting = true
	_broadcast_timer = 0.0


func stop_broadcast() -> void:
	is_broadcasting = false
	if _udp_broadcaster != null:
		_udp_broadcaster.close()
		_udp_broadcaster = null


func stop_all() -> void:
	stop_broadcast()
	stop_discovery()


func configure_beacon(
	p_host_name: String,
	p_mode_id: String,
	p_track_id: String,
	p_player_count: int,
	p_max_players: int
) -> void:
	host_name = p_host_name
	mode_id = p_mode_id
	track_id = p_track_id
	player_count = p_player_count
	max_players = p_max_players


func get_discovered_servers() -> Array:
	return _discovered_servers.values()


func get_discovered_server_count() -> int:
	return _discovered_servers.size()


func _send_discovery_beacon() -> void:
	if _udp_broadcaster == null:
		return
	var payload := {
		"game": "street-line",
		"host_name": host_name,
		"mode": mode_id,
		"track": track_id,
		"players": player_count,
		"max_players": max_players,
		"port": game_port,
	}
	var bytes := JSON.stringify(payload).to_utf8_buffer()
	_udp_broadcaster.put_packet(bytes)
