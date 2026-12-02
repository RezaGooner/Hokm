extends RefCounted
const Rules = preload("res://core/hokm_rules.gd")
var rng := RandomNumberGenerator.new()
var sample_budget: int = 8

func _init() -> void:
	rng.randomize()

func choose_trump(hand: Array) -> int:
	var values: Array = [0.0, 0.0, 0.0, 0.0]
	for c in hand:
		var card := int(c)
		values[Rules.suit(card)] += 4.0 + pow(Rules.rank_of(card) / 12.0, 2.0) * 3.0
	return values.find(values.max())

func choose_card(obs: Dictionary, difficulty: int) -> int:
	var hand: Array = obs["hand"]
	var trick: Array = obs["trick"]
	var legal := Rules.legal_from(hand, trick)
	if legal.is_empty():
		return -1
	if legal.size() == 1:
		return int(legal[0])
	if difficulty <= 0:
		return int(legal[rng.randi_range(0, legal.size()-1)])
	var seat: int = obs["seat"]
	var trump: int = obs["trump"]
	if difficulty == 1:
		return _medium(legal,trick,seat,trump)
	var info := infer(obs)
	var fallback := _hard(legal,trick,seat,trump,info)
	if difficulty == 2:
		return fallback
	return _monte_carlo(obs,legal,info,fallback)

func _cost(card: int, trump: int) -> float:
	return float(Rules.rank_of(card)) + (16.0 if Rules.suit(card) == trump else 0.0)

func _medium(legal: Array, trick: Array, seat: int, trump: int) -> int:
	var current := Rules.winning_seat(trick,trump)
	var best := int(legal[0])
	var best_score := -INF
	for value in legal:
		var card := int(value)
		var rank := Rules.rank_of(card)
		var score := -_cost(card,trump)
		if trick.is_empty():
			score = float(rank) - (7.0 if Rules.suit(card) == trump else 0.0)
		else:
			var candidate := trick.duplicate()
			candidate.append([seat,card])
			var wins := Rules.winning_seat(candidate,trump) == seat
			if current % 2 != seat % 2 and wins:
				score += 48.0 if trick.size() == 3 else 37.0
			elif current % 2 == seat % 2 and wins:
				score -= 3.0
		if score > best_score:
			best_score = score
			best = card
	return best

# Public information only: cards seen, unplayed cards unknown to this seat, and proven void suits.
func infer(obs: Dictionary) -> Dictionary:
	var known: Dictionary = {}
	var voids: Array = [[false,false,false,false],[false,false,false,false],[false,false,false,false],[false,false,false,false]]
	for card in obs["hand"]:
		known[int(card)] = true
	var groups: Array = obs["history"].duplicate()
	groups.append(obs["trick"])
	for group in groups:
		if group.is_empty():
			continue
		var lead := Rules.suit(int(group[0][1]))
		for entry in group:
			var card := int(entry[1])
			var seat := int(entry[0])
			known[card] = true
			if Rules.suit(card) != lead:
				voids[seat][lead] = true
	var unknown: Array = []
	for card in range(52):
		if not known.has(card):
			unknown.append(card)
	return {"unknown":unknown,"voids":voids}

func _hard(legal: Array, trick: Array, seat: int, trump: int, info: Dictionary) -> int:
	var current := Rules.winning_seat(trick,trump)
	var unknown: Array = info["unknown"]
	var voids: Array = info["voids"]
	var best := int(legal[0])
	var best_score := -INF
	for value in legal:
		var card := int(value)
		var suit := Rules.suit(card)
		var rank := Rules.rank_of(card)
		var higher := 0
		var trump_left := 0
		for other in unknown:
			if Rules.suit(int(other)) == suit and Rules.rank_of(int(other)) > rank:
				higher += 1
			if Rules.suit(int(other)) == trump:
				trump_left += 1
		var cut_risk := 0
		if suit != trump and trump_left > 0:
			for opponent in [(seat+1)%4,(seat+3)%4]:
				if voids[opponent][suit] and not voids[opponent][trump]:
					cut_risk += 1
		var score := -_cost(card,trump)
		if trick.is_empty():
			score = float(rank)*0.45 - float(higher)*2.1 - cut_risk*8.0
			if higher == 0:
				score += 15.0
			if suit == trump:
				score -= 4.0
		else:
			var candidate := trick.duplicate()
			candidate.append([seat,card])
			var winning := Rules.winning_seat(candidate,trump)
			var wins := winning == seat
			if current % 2 != seat % 2 and wins:
				score += 50.0 if trick.size() == 3 else 33.0
				if trick.size() < 3:
					score -= higher*1.1 + cut_risk*4.0
			elif current % 2 == seat % 2 and wins:
				score -= 8.0
			elif current % 2 != seat % 2 and not wins:
				score -= 5.0
		if score > best_score:
			best_score = score
			best = card
	return best

func _shuffle(items: Array) -> void:
	for i in range(items.size()-1,0,-1):
		var j := rng.randi_range(0,i)
		var temp = items[i]
		items[i] = items[j]
		items[j] = temp

# Draw a hypothetical world consistent with every public void and current hand size.
# Randomized constrained assignment, not a claim of exact uniform Bayesian sampling.
func sample_world(obs: Dictionary, info: Dictionary = {}) -> Array:
	if info.is_empty():
		info = infer(obs)
	var seat: int = obs["seat"]
	var counts: Array = obs["counts"].duplicate()
	var hands: Array = [[],[],[],[]]
	hands[seat] = obs["hand"].duplicate()
	counts[seat] = 0
	var cards: Array = info["unknown"].duplicate()
	var voids: Array = info["voids"]
	var eligible: Array = [[],[],[],[]]
	for s in range(4):
		for p in range(4):
			if p != seat and not voids[p][s]:
				eligible[s].append(p)
	_shuffle(cards)
	cards.sort_custom(func(a,b): return eligible[Rules.suit(int(a))].size() < eligible[Rules.suit(int(b))].size())
	var budget: Array = [700]
	if not _assign(cards,0,eligible,counts,hands,budget):
		return []
	return hands

func _assign(cards: Array, index: int, eligible: Array, counts: Array, hands: Array, budget: Array) -> bool:
	budget[0] -= 1
	if budget[0] < 0:
		return false
	if index == cards.size():
		return counts == [0,0,0,0]
	var card := int(cards[index])
	var candidates: Array = eligible[Rules.suit(card)].duplicate()
	_shuffle(candidates)
	for value in candidates:
		var p := int(value)
		if int(counts[p]) <= 0:
			continue
		counts[p] -= 1
		hands[p].append(card)
		if _assign(cards,index+1,eligible,counts,hands,budget):
			return true
		hands[p].pop_back()
		counts[p] += 1
	return false

# Evaluate each legal action against the same sampled worlds, then simulate legal
# team-aware medium-policy play until a team reaches seven tricks.
func _monte_carlo(obs: Dictionary, legal: Array, info: Dictionary, fallback: int) -> int:
	var worlds: Array = []
	var budget := clampi(sample_budget,1,16)
	for i in range(budget):
		var world := sample_world(obs,info)
		if not world.is_empty():
			worlds.append(world)
	if worlds.is_empty():
		return fallback
	var best := fallback
	var best_score := -INF
	for value in legal:
		var card := int(value)
		var score := 0.0
		for world in worlds:
			score += _rollout(obs,world,card)
		score /= worlds.size()
		# Prefer the count-based policy for exact ties; conserve strong cards secondarily.
		score += 0.0005 if card == fallback else 0.0
		score -= 0.00001 * _cost(card,int(obs["trump"]))
		if score > best_score:
			best_score = score
			best = card
	return best

func _rollout(obs: Dictionary, world: Array, first_card: int) -> float:
	var hands: Array = world.duplicate(true)
	var trick: Array = obs["trick"].duplicate(true)
	var taken: Array = obs["tricks"].duplicate()
	var seat: int = obs["seat"]
	var team := seat % 2
	var trump: int = obs["trump"]
	var p := seat
	var first := true
	for step in range(52):
		var legal := Rules.legal_from(hands[p],trick)
		if legal.is_empty():
			break
		var card := first_card if first else _medium(legal,trick,p,trump)
		first = false
		hands[p].erase(card)
		trick.append([p,card])
		if trick.size() == 4:
			p = Rules.winning_seat(trick,trump)
			taken[p%2] += 1
			trick = []
			if taken[p%2] >= 7:
				var winner := p%2
				var points := 1.0
				if taken[1-winner] == 0:
					points = 2.0 if int(obs["hakim"])%2 == winner else 3.0
				return (points if winner == team else -points) + 0.025*(int(taken[team])-int(taken[1-team]))
		else:
			p = (p+1)%4
	return 0.025*(int(taken[team])-int(taken[1-team]))
