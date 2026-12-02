extends RefCounted
const Rules = preload("res://core/hokm_rules.gd")
var rng := RandomNumberGenerator.new()
var sample_budget: int = 8
var use_tree_search: bool = true

func _init() -> void:
	rng.randomize()

func choose_trump(hand: Array) -> int:
	var values: Array = [0.0, 0.0, 0.0, 0.0]
	for c in hand:
		var card := int(c)
		values[Rules.suit(card)] += 4.0 + pow(Rules.rank_of(card) / 12.0, 2.0) * 3.0
	var strongest := int(values.find(values.max()))
	var high := 0.0
	var low := 0.0
	var suit_counts := [0,0,0,0]
	for c in hand:
		var id := int(c)
		suit_counts[Rules.suit(id)] += 1
		high += pow(Rules.rank_of(id)/12.0,3.0)
		low += pow((12-Rules.rank_of(id))/12.0,3.0)
	# With no long suit, an unusually strong collection of high/low ranks
	# can benefit from no-trump. Evaluate only the five visible cards.
	if int(suit_counts.max()) <= 2:
		if low >= 2.45 and low > high+0.65:
			return Rules.NARAS
		if high >= 2.45 and high > low+0.65:
			return Rules.SARAS
	return strongest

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
	return _ismcts(obs,legal,info,fallback) if use_tree_search else _monte_carlo(obs,legal,info,fallback)

func _cost(card: int, trump: int) -> float:
	return float(Rules.strength(card,trump)) + (16.0 if Rules.suit(card) == trump else 0.0)

func _medium(legal: Array, trick: Array, seat: int, trump: int) -> int:
	var current := Rules.winning_seat(trick,trump)
	var best := int(legal[0])
	var best_score := -INF
	for value in legal:
		var card := int(value)
		var rank := Rules.strength(card,trump)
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
		var rank := Rules.strength(card,trump)
		var higher := 0
		var trump_left := 0
		for other in unknown:
			if Rules.suit(int(other)) == suit and Rules.strength(int(other),trump) > rank:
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
					points = float(obs.get("kot_points",2)) if int(obs["hakim"])%2 == winner else float(obs.get("hakim_kot_points",3))
				return (points if winner == team else -points) + 0.025*(int(taken[team])-int(taken[1-team]))
		else:
			p = (p+1)%4
	return 0.025*(int(taken[team])-int(taken[1-team]))

# Single-observer information-set MCTS: one shared tree indexed by public
# action sequences; sampled hidden hands only determine legal moves in simulation.
# Availability counts adjust exploration for actions not legal in every sample.
func _tree_node() -> Dictionary:
	return {"visits":0,"availability":0,"value":0.0,"children":{}}

func _sim_play(state: Dictionary, card: int, trump: int) -> void:
	var p: int = state["actor"]
	state["hands"][p].erase(card)
	state["trick"].append([p,card])
	if state["trick"].size() == 4:
		p = Rules.winning_seat(state["trick"],trump)
		state["taken"][p%2] += 1
		state["trick"] = []
		state["done"] = int(state["taken"][p%2]) >= 7
		state["actor"] = p
	else:
		state["actor"] = (p+1)%4

func _tree_reward(state: Dictionary, obs: Dictionary, team: int) -> float:
	var taken: Array = state["taken"]
	var diff := float(taken[team])-float(taken[1-team])
	if maxi(int(taken[0]),int(taken[1])) < 7:
		return 0.1*diff/7.0
	var winner := 0 if int(taken[0]) >= 7 else 1
	var points := 1.0
	if int(taken[1-winner]) == 0:
		points = float(obs.get("kot_points",2)) if int(obs["hakim"])%2 == winner else float(obs.get("hakim_kot_points",3))
	var scores: Array = obs["scores"]
	var target := int(obs.get("target",7))
	var magnitude := 0.60+0.07*minf(points,5.0)
	if float(scores[winner])+points >= target:
		magnitude = 1.0
	return (magnitude if winner == team else -magnitude)+0.01*diff/7.0

func _ismcts(obs: Dictionary, legal_root: Array, info: Dictionary, fallback: int) -> int:
	var worlds: Array = []
	for i in range(clampi(sample_budget*2,4,24)):
		var world := sample_world(obs,info)
		if not world.is_empty():
			worlds.append(world)
	if worlds.is_empty():
		return fallback
	var root := _tree_node()
	var seat: int = obs["seat"]
	var team := seat%2
	var trump: int = obs["trump"]
	var iterations := clampi(sample_budget*10,24,128)
	for iteration in range(iterations):
		var state := {"hands":worlds[rng.randi_range(0,worlds.size()-1)].duplicate(true),"trick":obs["trick"].duplicate(true),"taken":obs["tricks"].duplicate(),"actor":seat,"done":false}
		var node := root
		var path: Array = [node]
		# Select/expand with only actions legal in this determinization.
		for depth in range(52):
			if state["done"]:
				break
			var actor: int = state["actor"]
			var legal := Rules.legal_from(state["hands"][actor],state["trick"])
			if legal.is_empty():
				break
			var children: Dictionary = node["children"]
			var unvisited: Array = []
			for value in legal:
				var c := int(value)
				if not children.has(c):
					children[c] = _tree_node()
				var candidate: Dictionary = children[c]
				candidate["availability"] += 1
				if int(candidate["visits"]) == 0:
					unvisited.append(c)
			var chosen := int(legal[0])
			var expanded := not unvisited.is_empty()
			if expanded:
				chosen = int(unvisited[rng.randi_range(0,unvisited.size()-1)])
			else:
				var best_score := -INF
				for value in legal:
					var c := int(value)
					var child: Dictionary = children[c]
					var visits := float(child["visits"])
					var mean := float(child["value"])/visits
					var exploitation := mean if actor%2 == team else -mean
					var score := exploitation+0.85*sqrt(log(maxf(1.0,float(child["availability"])))/visits)
					if score > best_score:
						best_score = score
						chosen = c
			node = children[chosen]
			path.append(node)
			_sim_play(state,chosen,trump)
			if expanded:
				break
		# Rollout uses only the simulated acting player's legal hand and public trick.
		for step in range(52):
			if state["done"]:
				break
			var actor: int = state["actor"]
			var legal := Rules.legal_from(state["hands"][actor],state["trick"])
			if legal.is_empty():
				break
			_sim_play(state,_medium(legal,state["trick"],actor,trump),trump)
		var reward := _tree_reward(state,obs,team)
		for visited in path:
			visited["visits"] += 1
			visited["value"] += reward
	var best := fallback
	var best_score := -INF
	for value in legal_root:
		var c := int(value)
		var child: Dictionary = root["children"].get(c,{})
		if int(child.get("visits",0)) == 0:
			continue
		# Visit count is robust against high variance in rarely explored moves.
		var score := float(child["visits"])+0.15*float(child["value"])/float(child["visits"])
		if c == fallback:
			score += 0.001
		if score > best_score:
			best_score = score
			best = c
	return best
