extends RefCounted

const Rules = preload("res://core/hokm_rules.gd")
const Appearance = preload("res://ui/appearance.gd")
const PATH = "user://hokm_profile_v2.cfg"
var theme_index: int = 0
var unlocked_themes: int = 1
var face_pack: int = 0
var face_alternate: bool = false
var back_index: int = 0
var difficulty: int = 1
var speed: int = 1
var sound: bool = true
var sound_volume: int = 75
var target: int = 7
var kot: int = 2
var hakim_kot: int = 3
var wins: int = 0
var losses: int = 0
var rounds: int = 0
var kots: int = 0
var hakim_kots: int = 0
var saved: Dictionary = {}
var review_records: Dictionary = {}

func load_profile() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	theme_index = clampi(int(cfg.get_value("settings", "theme", 0)),0,4)
	unlocked_themes = (int(cfg.get_value("settings","unlocked_themes",1 | (1 << theme_index))) & 31) | 1
	if not theme_unlocked(theme_index):
		theme_index = 0
	face_pack = Appearance.normalize_face(int(cfg.get_value("settings", "face", 0)))
	face_alternate = false
	back_index = Appearance.normalize_back(int(cfg.get_value("settings", "back", 0)))
	difficulty = clampi(int(cfg.get_value("settings","difficulty",1)),0,3)
	speed = clampi(int(cfg.get_value("settings","speed",1)),0,2)
	sound = bool(cfg.get_value("settings","sound",true))
	sound_volume = clampi(int(cfg.get_value("settings","sound_volume",75)),0,100)
	target = clampi(int(cfg.get_value("settings","target",7)),1,21)
	kot = clampi(int(cfg.get_value("settings","kot",2)),1,5)
	hakim_kot = clampi(int(cfg.get_value("settings","hakim_kot",3)),1,5)
	wins = maxi(0,int(cfg.get_value("stats","wins",0)))
	losses = maxi(0,int(cfg.get_value("stats","losses",0)))
	rounds = maxi(0,int(cfg.get_value("stats","rounds",0)))
	kots = maxi(0,int(cfg.get_value("stats","kots",0)))
	hakim_kots = maxi(0,int(cfg.get_value("stats","hakim_kots",0)))
	var data = cfg.get_value("match","snapshot",{})
	saved = data if data is Dictionary else {}
	var records = cfg.get_value("review","stores",{})
	review_records = records if records is Dictionary else {}

func write_profile() -> Error:
	var cfg := ConfigFile.new()
	for pair in [["theme",theme_index],["unlocked_themes",unlocked_themes],["face",face_pack],["face_alternate",face_alternate],["back",back_index],["difficulty",difficulty],["speed",speed],["sound",sound],["sound_volume",sound_volume],["target",target],["kot",kot],["hakim_kot",hakim_kot]]:
		cfg.set_value("settings",pair[0],pair[1])
	for pair in [["wins",wins],["losses",losses],["rounds",rounds],["kots",kots],["hakim_kots",hakim_kots]]:
		cfg.set_value("stats",pair[0],pair[1])
	cfg.set_value("match","snapshot",saved)
	cfg.set_value("review","stores",review_records)
	return cfg.save(PATH)

func review_record(store: String) -> Dictionary:
	var data = review_records.get(store,{})
	return data if data is Dictionary else {}

func review_launch(store: String) -> void:
	var record := review_record(store)
	record["launches"] = maxi(0,int(record.get("launches",0)))+1
	review_records[store] = record

func review_match(store: String) -> void:
	var record := review_record(store)
	record["matches"] = maxi(0,int(record.get("matches",0)))+1
	review_records[store] = record

func review_due(store: String, now: int) -> bool:
	if store not in ["myket","bazaar"]:
		return false
	var record := review_record(store)
	return not bool(record.get("done",false)) and (int(record.get("launches",0)) >= 3 or int(record.get("matches",0)) >= 2) and now >= int(record.get("next",0))

func review_defer(store: String, now: int) -> void:
	var record := review_record(store)
	var attempts := clampi(int(record.get("attempts",0)),0,3)
	record["next"] = now+86400*int([7,14,30,45][attempts])
	record["attempts"] = mini(3,attempts+1)
	review_records[store] = record

func review_confirm(store: String) -> void:
	var record := review_record(store)
	record["done"] = true
	review_records[store] = record

func theme_unlocked(index: int) -> bool:
	return index in range(5) and (unlocked_themes & (1 << index)) != 0

func unlock_theme(index: int) -> void:
	if index in range(5):
		unlocked_themes |= (1 << index)

static func snapshot(game) -> Dictionary:
	var data := {}
	for key in ["hands","trick","history","tricks","scores","hakim","turn","trump","target","kot_points","hakim_kot_points","phase","last_winner","round_points","deck"]:
		var value = game.get(key)
		data[key] = value.duplicate(true) if value is Array else value
	data["rng_state"] = game.rng.state
	data["version"] = 1
	return data

static func restore(data: Dictionary):
	if data.get("version") != 1 or not data.get("phase","") in ["choose_trump","play","round_over","match_over"]:
		return null
	for key in ["hands","trick","history","tricks","scores","deck"]:
		if not data.get(key) is Array:
			return null
	for key in ["hakim","turn","trump","target","kot_points","hakim_kot_points","last_winner","round_points","rng_state"]:
		if not data.get(key) is int:
			return null
	if data["hands"].size() != 4 or data["tricks"].size() != 2 or data["scores"].size() != 2 or data["trick"].size() > 3:
		return null
	if data["hakim"] not in range(4) or data["turn"] not in range(4) or data["trump"] not in range(-1,6):
		return null
	if data["target"] not in range(1,22) or data["kot_points"] not in range(1,6) or data["hakim_kot_points"] not in range(1,6):
		return null
	var all_cards: Array = []
	for hand in data["hands"]:
		if not hand is Array or hand.size() > 13:
			return null
		all_cards.append_array(hand)
	all_cards.append_array(data["deck"])
	var past: Array = data["history"].duplicate()
	past.append(data["trick"])
	for group in past:
		if not group is Array or group.size() > 4:
			return null
		for entry in group:
			if not entry is Array or entry.size() != 2 or not entry[0] is int or entry[0] not in range(4):
				return null
			all_cards.append(entry[1])
	if all_cards.size() != 52:
		return null
	for card in all_cards:
		if not card is int or card not in range(52):
			return null
	all_cards.sort()
	if all_cards != range(52):
		return null
	var game := Rules.new()
	for key in ["hands","trick","history","tricks","scores","hakim","turn","trump","target","kot_points","hakim_kot_points","phase","last_winner","round_points","deck"]:
		var value = data[key]
		game.set(key,value.duplicate(true) if value is Array else value)
	game.rng.state = data["rng_state"]
	return game
