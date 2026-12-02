extends Node

signal changed
const Rules = preload("res://core/hokm_rules.gd")
const Motion = preload("res://ui/card_motion.gd")
const AI = preload("res://core/hokm_ai.gd")
const PORT = 37821
const DISCOVERY_PORT = 37822
const PROTOCOL = 3
var peer: ENetMultiplayerPeer
var mode: String = "idle"
var status: String = ""
var game
var ai := AI.new()
var difficulty: int = 1
var speed: int = 1
var target: int = 7
var kot: int = 2
var hakim_kot: int = 3
var started: bool = false
var seats: Array = [1,0,0,0]
var names: Array = ["میزبان","","",""]
var tokens: Array = ["","","",""]
var peer_seat: Dictionary = {}
var pending: Dictionary = {}
var last_seen: Dictionary = {}
var last_host_seen: float = 0.0
var heartbeat_elapsed: float = 0.0
var revision: int = 0
var local_seat: int = -1
var view: Dictionary = {}
var lobby: Dictionary = {}
var address: String = ""
var port: int = PORT
var token: String = ""
var player_name: String = ""
var desired_seat: int = -1
var sent_hello: bool = false
var connect_deadline: float = 0.0
var bot_elapsed: float = 0.0
var collect_until: float = 0.0
var draw_until: float = 0.0
var auto_reconnect: bool = true
var reconnect_left: int = 0
var retry_at: float = 0.0
var previously_joined: bool = false
var discovery: PacketPeerUDP
var announcer: PacketPeerUDP
var rooms: Dictionary = {}
var announce_elapsed: float = 0.0
var discovery_enabled: bool = true

func _ready() -> void:
	set_process(true)

func _process(delta: float) -> void:
	_tick_discovery(delta)
	if peer == null:
		if mode == "lost" and auto_reconnect and reconnect_left > 0 and _now() >= retry_at:
			reconnect_left -= 1
			var remaining := reconnect_left
			var result := reconnect()
			reconnect_left = remaining
			if result != OK:
				retry_at = _now()+2.0
		return
	peer.poll()
	if peer == null:
		return
	if mode == "client":
		var connection := peer.get_connection_status()
		if connection == MultiplayerPeer.CONNECTION_CONNECTED and not sent_hello:
			sent_hello = true
			last_host_seen = _now()
			_send(1,{"kind":"hello","version":PROTOCOL,"token":token,"name":player_name,"seat":desired_seat})
		elif connection == MultiplayerPeer.CONNECTION_DISCONNECTED or (local_seat < 0 and _now() > connect_deadline):
			_client_lost("اتصال برقرار نشد یا میزبان قطع شد.")
			return
	if mode == "client" and sent_hello:
		heartbeat_elapsed += delta
		if heartbeat_elapsed >= 1.0:
			heartbeat_elapsed = 0.0
			_send(1,{"kind":"ping"})
		if local_seat >= 0 and _now()-last_host_seen > 8.0:
			_client_lost("ارتباط با میزبان قطع شد.")
			return
	var limit := 128
	while peer != null and peer.get_available_packet_count() > 0 and limit > 0:
		limit -= 1
		var sender := peer.get_packet_peer()
		var packet := peer.get_packet()
		if packet.size() > 16384:
			continue
		var data = bytes_to_var(packet)
		if not data is Dictionary:
			continue
		if mode == "host":
			_server_message(sender,data)
		elif mode == "client" and sender == 1:
			last_host_seen = _now()
			_client_message(data)
	if mode == "host" and peer != null:
		for id in pending.keys():
			if _now() > float(pending[id]):
				pending.erase(id)
				peer.disconnect_peer(int(id),true)
		for id in last_seen.keys():
			if _now()-float(last_seen[id]) > 6.0:
				_peer_disconnected(int(id))
				peer.disconnect_peer(int(id),true)
		if draw_until > 0.0:
			if _now() < draw_until:
				return
			draw_until = 0.0
			_publish()
		if collect_until > 0.0:
			if _now() < collect_until:
				return
			collect_until = 0.0
			_publish()
		if started and game != null and game.phase in ["choose_trump","play"]:
			var actor: int = game.hakim if game.phase == "choose_trump" else game.turn
			if seats[actor] == 0:
				bot_elapsed += delta
				if bot_elapsed >= [0.82,0.53,0.32][speed]:
					bot_elapsed = 0.0
					if game.phase == "choose_trump":
						_apply(actor,"trump",ai.choose_trump(game.hands[actor]),revision)
					else:
						_apply(actor,"card",ai.choose_card(game.observation(actor),difficulty),revision)

func _now() -> float:
	return Time.get_ticks_msec()/1000.0

func host(label: String, listen_port: int = PORT) -> Error:
	stop()
	mode = "host"
	port = listen_port
	player_name = _clean_name(label,"میزبان")
	names = [player_name,"","",""]
	seats = [1,0,0,0]
	tokens = ["","","",""]
	peer_seat = {1:0}
	local_seat = 0
	peer = ENetMultiplayerPeer.new()
	var result := peer.create_server(port,8)
	if result != OK:
		peer = null
		mode = "idle"
		status = "ساخت اتاق ناموفق بود."
		changed.emit()
		return result
	peer.peer_connected.connect(_peer_connected)
	peer.peer_disconnected.connect(_peer_disconnected)
	status = "اتاق آماده است."
	if discovery_enabled:
		announcer = PacketPeerUDP.new()
		announcer.set_broadcast_enabled(true)
		announcer.set_dest_address("255.255.255.255",DISCOVERY_PORT)
	_publish()
	return OK

func join(ip: String, label: String, seat: int = -1, connect_port: int = PORT, resume_token: String = "") -> Error:
	stop(false)
	if not ip.is_valid_ip_address():
		status = "نشانی IP معتبر وارد کنید."
		changed.emit()
		return ERR_INVALID_PARAMETER
	address = ip
	port = connect_port
	player_name = _clean_name(label,"بازیکن")
	desired_seat = seat
	token = resume_token if not resume_token.is_empty() else Crypto.new().generate_random_bytes(24).hex_encode()
	mode = "client"
	status = "در حال اتصال..."
	peer = ENetMultiplayerPeer.new()
	var result := peer.create_client(address,port)
	if result != OK:
		peer = null
		mode = "lost"
		status = "اتصال ناموفق بود."
	else:
		connect_deadline = _now()+10.0
	changed.emit()
	return result

func reconnect() -> Error:
	if address.is_empty() or token.is_empty():
		return ERR_UNCONFIGURED
	return join(address,player_name,desired_seat,port,token)

func stop(clear_identity: bool = true) -> void:
	mode = "idle"
	if peer != null:
		peer.close()
		peer = null
	if announcer != null:
		announcer.close()
		announcer = null
	stop_discovery()
	mode = "idle"
	status = ""
	started = false
	game = null
	view = {}
	lobby = {}
	local_seat = -1
	revision = 0
	peer_seat = {}
	pending = {}
	last_seen = {}
	heartbeat_elapsed = 0.0
	seats = [1,0,0,0]
	names = ["میزبان","","",""]
	tokens = ["","","",""]
	sent_hello = false
	bot_elapsed = 0.0
	collect_until = 0.0
	draw_until = 0.0
	if clear_identity:
		reconnect_left = 0
		previously_joined = false
		address = ""
		token = ""

func _client_lost(message: String, retry: bool = true) -> void:
	if peer != null:
		peer.close()
		peer = null
	mode = "lost"
	local_seat = -1
	status = message
	if retry and auto_reconnect and previously_joined and reconnect_left > 0:
		retry_at = _now()+6.5
		status += " — تلاش خودکار برای اتصال مجدد"
	else:
		reconnect_left = 0
	changed.emit()

func _clean_name(label: String, fallback: String) -> String:
	var name_text := label.strip_edges().replace("\n"," ").replace("\r"," ").left(24)
	return fallback if name_text.is_empty() else name_text

func _peer_connected(id: int) -> void:
	pending[id] = _now()+10.0

func _peer_disconnected(id: int) -> void:
	if mode != "host":
		return
	pending.erase(id)
	last_seen.erase(id)
	if not peer_seat.has(id):
		return
	var seat: int = peer_seat[id]
	peer_seat.erase(id)
	seats[seat] = 0
	if not started:
		tokens[seat] = ""
		names[seat] = ""
	bot_elapsed = 0.0
	_publish()

func _send(id: int, data: Dictionary) -> void:
	if peer == null:
		return
	peer.set_target_peer(id)
	peer.transfer_mode = MultiplayerPeer.TRANSFER_MODE_RELIABLE
	peer.put_packet(var_to_bytes(data))

func _reject(id: int, reason: String) -> void:
	_send(id,{"kind":"error","message":reason})

func _server_message(id: int, data: Dictionary) -> void:
	var kind = data.get("kind")
	if kind == "hello":
		if peer_seat.has(id):
			return
		var supplied = data.get("token")
		var requested = data.get("seat")
		var label = data.get("name")
		if data.get("version") != PROTOCOL or not supplied is String or not requested is int or not label is String:
			_reject(id,"نسخه یا پیام نامعتبر است.")
			return
		if supplied.length() != 48 or not supplied.is_valid_hex_number(false):
			_reject(id,"شناسه اتصال نامعتبر است.")
			return
		var seat := tokens.find(supplied)
		if seat > 0:
			if seats[seat] != 0:
				_reject(id,"این جایگاه هنوز متصل است.")
				return
		elif started:
			_reject(id,"مسابقه شروع شده است.")
			return
		else:
			var vacant: Array = []
			for s in range(1,4):
				if seats[s] == 0 and tokens[s].is_empty():
					vacant.append(s)
			if vacant.is_empty():
				_reject(id,"اتاق تکمیل است.")
				return
			if requested != -1 and not vacant.has(requested):
				_reject(id,"جایگاه انتخابی در دسترس نیست.")
				return
			seat = int(vacant.pick_random()) if requested == -1 else requested
			tokens[seat] = supplied
			names[seat] = _clean_name(label,"بازیکن")
		seats[seat] = id
		peer_seat[id] = seat
		pending.erase(id)
		last_seen[id] = _now()
		_send(id,{"kind":"welcome","seat":seat})
		_publish()
		return
	if not peer_seat.has(id):
		return
	last_seen[id] = _now()
	if kind == "ping":
		_send(id,{"kind":"pong"})
		return
	if kind == "move":
		var action = data.get("action")
		var value = data.get("value")
		var seq = data.get("revision")
		if action is String and value is int and seq is int:
			if not _apply(int(peer_seat[id]),action,value,seq):
				if started:
					_send(id,{"kind":"state","view":_snapshot(int(peer_seat[id]))})
				else:
					_reject(id,"مسابقه هنوز شروع نشده است.")

func _client_message(data: Dictionary) -> void:
	match data.get("kind"):
		"welcome":
			local_seat = int(data.get("seat",-1))
			previously_joined = true
			reconnect_left = 3
			status = "متصل شدید."
			changed.emit()
		"lobby":
			if data.get("lobby") is Dictionary:
				lobby = data["lobby"]
				changed.emit()
		"state":
			if data.get("view") is Dictionary:
				var next: Dictionary = data["view"]
				if int(next.get("revision",-1)) >= int(view.get("revision",-1)):
					view = next
					started = true
					status = ""
					changed.emit()
		"error":
			var reason := str(data.get("message","خطای اتصال"))
			_client_lost(reason,reason == "این جایگاه هنوز متصل است." and previously_joined)

func start_match() -> bool:
	if mode != "host" or started:
		return false
	game = Rules.new()
	game.target = target
	game.kot_points = kot
	game.hakim_kot_points = hakim_kot
	game.start_match()
	draw_until = _now()+Motion.ace_duration(game.ace_draw.size())
	started = true
	bot_elapsed = 0.0
	_publish()
	return true

func next_round() -> bool:
	if mode != "host" or not started or collect_until > 0.0:
		return false
	if game.phase == "round_over":
		game.start_round()
	elif game.phase == "match_over":
		game.start_match()
		draw_until = _now()+Motion.ace_duration(game.ace_draw.size())
	else:
		return false
	bot_elapsed = 0.0
	_publish()
	return true

func request(action: String, value: int) -> bool:
	if not started or local_seat < 0 or (bool(view.get("collecting",false)) or bool(view.get("drawing",false))):
		return false
	if mode == "host":
		return _apply(0,action,value,revision)
	if mode == "client" and peer != null:
		_send(1,{"kind":"move","action":action,"value":value,"revision":int(view.get("revision",-1))})
		return true
	return false

func _apply(seat: int, action: String, value: int, seq: int) -> bool:
	if not started or game == null or seq != revision or seat not in range(4) or collect_until > 0.0 or draw_until > 0.0:
		return false
	var ok := false
	var old_history: int = game.history.size()
	if action == "trump":
		ok = game.choose_trump(seat,value)
	elif action == "card" and value in range(52):
		ok = game.play_card(seat,value)
	if ok:
		if game.history.size() > old_history:
			collect_until = _now()+Motion.LAN_HOLD
		bot_elapsed = 0.0
		_publish()
	return ok

func _public_names() -> Array:
	var result: Array = []
	for s in range(4):
		var label: String = names[s]
		if seats[s] == 0:
			label = ("ربات %d" % (s+1)) if label.is_empty() else label+" (ربات)"
		result.append(label)
	return result

func _lobby_data() -> Dictionary:
	return {"names":_public_names(),"connected":seats.map(func(x): return x != 0),"started":started,"target":target,"difficulty":difficulty}

# Never transmit the authoritative game, deck, RNG, tokens or other hands.
# All public seats and team scores are rotated so the recipient is always seat zero.
func _snapshot(seat: int) -> Dictionary:
	var public_names := _public_names()
	var local_names: Array = []
	var humans: Array = []
	var counts: Array = []
	for i in range(4):
		var actual := (seat+i)%4
		local_names.append(public_names[actual])
		humans.append(seats[actual] != 0)
		counts.append(game.hands[actual].size())
	var history: Array = []
	for group in game.history:
		history.append(_rotate_group(group,seat))
	var team := seat%2
	return {"revision":revision,"drawing":draw_until > 0.0,"draw_remaining":maxf(0.0,draw_until-_now()),"ace_draw":_rotate_group(game.ace_draw,seat) if draw_until > 0.0 else [],"collecting":collect_until > 0.0,"hand":game.hands[seat].duplicate(),"counts":counts,"names":local_names,"humans":humans,"trick":_rotate_group(game.trick,seat),"history":history,"tricks":[game.tricks[team],game.tricks[1-team]],"scores":[game.scores[team],game.scores[1-team]],"hakim":posmod(game.hakim-seat,4),"turn":posmod(game.turn-seat,4),"trump":game.trump,"phase":game.phase,"target":game.target,"kot":game.kot_points,"hakim_kot":game.hakim_kot_points}

func _rotate_group(group: Array, seat: int) -> Array:
	var result: Array = []
	for entry in group:
		result.append([posmod(int(entry[0])-seat,4),entry[1]])
	return result

func _publish() -> void:
	revision += 1
	lobby = _lobby_data()
	if started:
		view = _snapshot(0)
	for id in peer_seat.keys():
		if id == 1:
			continue
		_send(int(id),{"kind":"lobby","lobby":lobby})
		if started:
			_send(int(id),{"kind":"state","view":_snapshot(int(peer_seat[id]))})
	changed.emit()

func start_discovery() -> void:
	if discovery != null or not discovery_enabled:
		return
	discovery = PacketPeerUDP.new()
	if discovery.bind(DISCOVERY_PORT) != OK:
		discovery = null

func stop_discovery() -> void:
	if discovery != null:
		discovery.close()
		discovery = null
	rooms = {}

func _tick_discovery(delta: float) -> void:
	if announcer != null and not started:
		announce_elapsed += delta
		if announce_elapsed >= 1.0:
			announce_elapsed = 0.0
			announcer.put_packet(JSON.stringify({"game":"hokm-lan","version":PROTOCOL,"name":player_name,"port":port}).to_utf8_buffer())
	if discovery == null:
		return
	var modified := false
	var count := 0
	while discovery.get_available_packet_count() > 0 and count < 30:
		count += 1
		var packet := discovery.get_packet()
		var ip := discovery.get_packet_ip()
		if packet.size() > 512:
			continue
		var info = JSON.parse_string(packet.get_string_from_utf8())
		if not info is Dictionary or info.get("game") != "hokm-lan" or int(info.get("version",0)) != PROTOCOL:
			continue
		var room_port := int(info.get("port",0))
		if room_port != PORT or not ip.is_valid_ip_address():
			continue
		var room_name := _clean_name(str(info.get("name","میزبان")),"میزبان")
		if not rooms.has(ip) or rooms[ip]["name"] != room_name:
			modified = true
		rooms[ip] = {"name":room_name,"time":_now()}
	for ip in rooms.keys():
		if _now()-float(rooms[ip]["time"]) > 4.0:
			rooms.erase(ip)
			modified = true
	if modified:
		changed.emit()

func _exit_tree() -> void:
	stop()
