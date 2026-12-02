extends SceneTree
const Rules = preload("res://core/hokm_rules.gd")
const AI = preload("res://core/hokm_ai.gd")
const Baseline = preload("res://tests/ai_015_baseline.gd")
var failures: int = 0
var sampled: int = 0
var attempted: int = 0
var pro_moves: int = 0
var pro_micros: int = 0
var pro_max_micros: int = 0

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func _check_world(ai, obs: Dictionary) -> void:
	var info: Dictionary = ai.infer(obs)
	attempted += 1
	var world: Array = ai.sample_world(obs,info)
	if world.is_empty():
		return
	sampled += 1
	var seat: int = obs["seat"]
	check(world[seat] == obs["hand"],"Own hand preserved")
	var all_cards: Array = []
	for p in range(4):
		check(world[p].size() == obs["counts"][p],"Sample respects counts")
		for c in world[p]:
			check(not all_cards.has(c),"Sample no duplicates")
			all_cards.append(c)
			if p != seat:
				check(info["unknown"].has(c),"Sample only unknown cards")
				check(not info["voids"][p][Rules.suit(int(c))],"Sample respects inferred void")
	var expected: Array = info["unknown"].duplicate()
	expected.append_array(obs["hand"])
	expected.sort()
	all_cards.sort()
	check(all_cards == expected,"Sample partitions unknown deck")

func _round(seed_value: int, stronger: int, stronger_team: int, compare_old: bool = false) -> Dictionary:
	var game := Rules.new()
	var ai := AI.new()
	ai.rng.seed = seed_value + 991
	ai.sample_budget = 6
	ai.enforce_time_budget = false
	var baseline := Baseline.new()
	baseline.rng.seed = seed_value+991
	baseline.sample_budget = 8
	game.start_match(seed_value)
	var contract := Rules.SARAS if seed_value%7 == 0 else Rules.NARAS if seed_value%7 == 1 else baseline.choose_trump(game.hands[game.hakim])
	game.choose_trump(game.hakim,contract)
	var moves := 0
	while game.phase == "play" and moves < 52:
		var seat := game.turn
		var obs := game.observation(seat)
		if moves % 8 == 0:
			_check_world(ai,obs)
		var difficulty := stronger if compare_old or seat%2 == stronger_team else stronger-1
		var old_player := compare_old and seat%2 != stronger_team
		var began := Time.get_ticks_usec()
		var card := baseline.choose_card(obs,difficulty) if old_player else ai.choose_card(obs,difficulty)
		if difficulty == 3 and not old_player:
			var spent := Time.get_ticks_usec()-began
			pro_moves += 1
			pro_micros += spent
			pro_max_micros = maxi(pro_max_micros,spent)
		if not game.legal_cards(seat).has(card):
			check(false,"Illegal AI action")
			break
		check(game.play_card(seat,card),"Play accepted")
		moves += 1
	check(game.phase != "play","Round terminated")
	return {"win":game.tricks[stronger_team] == 7,"tricks":game.tricks[stronger_team],"points":game.scores[stronger_team]}

func _initialize() -> void:
	var probe := AI.new()
	check(probe._tactical([0,12],[0,12],[[0,11],[1,1],[2,2]],3,1,[8191,8191,8191,8191])==12,"Fourth hand takes opposing winner")
	check(probe._tactical([0,12],[0,12],[[0,1],[1,11],[2,2]],3,1,[8191,8191,8191,8191])==0,"Conserve winner when partner already winning")
	var output: Dictionary = {}
	for level in range(1,6):
		var wins := 0
		var total := 0
		var tricks := 0
		var points := 0
		# Swap team assignment on identical deck seeds to reduce deal bias.
		for seed_value in range(16 if level >= 2 else 20):
			for side in range(2):
				var strength := level if level <= 3 else level-2
				var r := _round(seed_value+7313,strength,side,level >= 4)
				total += 1
				wins += 1 if r["win"] else 0
				tricks += int(r["tricks"])
				points += int(r["points"])
		output[("new_"+str(level-2)+"_vs_015") if level >= 4 else str(level)+"_vs_"+str(level-1)] = {"rounds":total,"wins":wins,"win_rate":float(wins)/total,"mean_tricks":float(tricks)/total,"points":points}
	check(sampled > 0 and sampled >= int(attempted*0.70),"Constrained sampling succeeds in most observed states")
	print("Hokm AI benchmark: ",JSON.stringify(output))
	print("Hokm professional latency ms: ",float(pro_micros)/maxi(1,pro_moves)/1000.0," mean / ",float(pro_max_micros)/1000.0," max across ",pro_moves," moves")
	print("Hokm sampled worlds: ",sampled,"/",attempted)
	print("Hokm AI test failures: ",failures)
	var file := FileAccess.open("user://ai_benchmark.json",FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify({"comparisons":output,"sampled":sampled,"attempted":attempted,"failures":failures},"\t"))
	quit(0 if failures == 0 else 1)
