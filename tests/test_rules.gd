extends SceneTree
const Rules = preload("res://core/hokm_rules.gd")
const AI = preload("res://core/hokm_ai.gd")
const Profile = preload("res://core/local_profile.gd")
const Appearance = preload("res://ui/appearance.gd")
var failures := 0

func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)

func _initialize() -> void:
	check(Rules.suit(12) == 0 and Rules.suit(13) == 1, "Card suit mapping")
	check(Rules.legal_from([0,13,26], [[1,14]]) == [13], "Must follow suit")
	check(Rules.legal_from([0,26], [[1,14]]) == [0,26], "Void suit allows discard")
	check(Rules.winning_seat([[0,12],[1,13],[2,11],[3,25]], 1) == 3, "Trump wins")
	check(Rules.winning_seat([[0,12],[1,25],[2,11],[3,38]], 3) == 0, "Off suit cannot win")
	check(Rules.winning_seat([[0,12],[1,25],[2,11],[3,0]],Rules.SARAS) == 0,"Saras: highest lead wins, no cut")
	check(Rules.winning_seat([[0,12],[1,25],[2,11],[3,0]],Rules.NARAS) == 3,"Naras: lowest lead wins")
	check(Rules.winning_seat([[0,11],[1,13],[2,12],[3,10]],Rules.NARAS) == 3,"Naras: off-suit two cannot win")
	check(Appearance.face_path(12,0).ends_with("/s01.webp"), "Ace image mapping")
	check(Appearance.face_path(11,5).ends_with("/s13.webp"), "King image mapping")
	check(Appearance.back_path(11).ends_with("pack4_04.webp"), "Independent back mapping")
	check(Rules.cut_event([[0,0]],13,1)==1,"First successful cut")
	check(Rules.cut_event([[0,0],[1,14]],15,1)==2,"Higher trump overcuts")
	check(Rules.cut_event([[0,0],[1,14]],13,1)==0,"Lower trump does not overcut")
	check(Rules.cut_event([[0,13]],14,1)==0,"Trump-led trick is not cut")
	check(Rules.cut_event([[0,0]],13,Rules.SARAS)==0,"No cut in Saras")
	var ai := AI.new()
	for seed_value in range(100):
		var game := Rules.new()
		game.start_match(seed_value)
		check(not game.ace_draw.is_empty() and Rules.rank_of(game.ace_draw.back()[1])==12 and game.ace_draw.back()[0]==game.hakim,"Actual first ace determines hakim")
		for i in range(game.ace_draw.size()-1):
			check(Rules.rank_of(game.ace_draw[i][1])!=12 and game.ace_draw[i+1][0]==(game.ace_draw[i][0]+1)%4,"Sequential ace draw stops at first ace")
		check(game.hands[game.hakim].size() == 5, "Hakim receives five first")
		check(not game.choose_trump((game.hakim + 1) % 4, 0), "Non-hakim cannot select")
		check(not game.choose_trump(game.hakim,6),"Reject invalid contract")
		var contract := Rules.SARAS if seed_value%5 == 0 else Rules.NARAS if seed_value%5 == 1 else ai.choose_trump(game.hands[game.hakim])
		check(game.choose_trump(game.hakim, contract), "Trump selection")
		var cards: Array = []
		for hand in game.hands:
			check(hand.size() == 13, "Each player receives 13")
			cards.append_array(hand)
		cards.sort()
		check(cards == range(52), "Unique complete deck")
		var snapshot := Profile.snapshot(game)
		var restored = Profile.restore(snapshot)
		check(restored != null, "Snapshot restore")
		if restored != null:
			check(restored.hands == game.hands and restored.trump == game.trump and restored.turn == game.turn, "Restore round state")
		var steps := 0
		while game.phase == "play" and steps < 52:
			var seat := game.turn
			var obs := game.observation(seat)
			check(not obs.has("hands") and not obs.has("deck"), "No hidden card disclosure")
			var chosen := ai.choose_card(obs, seed_value % 4)
			check(game.legal_cards(seat).has(chosen), "AI legal move")
			if not game.play_card(seat, chosen):
				check(false, "Play rejected")
				break
			steps += 1
		check(game.phase == "round_over" or game.phase == "match_over", "Round ends")
		check(game.tricks.max() == 7, "Seven tricks wins")
		check(Profile.restore(Profile.snapshot(game)) != null, "Round end restore")
		check(game.scores.max() >= 1 and game.scores.max() <= 3, "Scoring range")
	print("Hokm rules test failures: ", failures)
	quit(0 if failures == 0 else 1)
