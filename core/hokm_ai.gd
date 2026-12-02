extends RefCounted
const Rules = preload("res://core/hokm_rules.gd")
var rng := RandomNumberGenerator.new()

func _init() -> void:
	rng.randomize()

func choose_trump(hand: Array) -> int:
	var values: Array = [0.0, 0.0, 0.0, 0.0]
	for c in hand:
		var card := int(c)
		values[Rules.suit(card)] += 4.0 + pow(Rules.rank_of(card) / 12.0, 2.0) * 3.0
	return values.find(values.max())

# Initial heuristic baseline. Levels 2/3 are NOT yet full inference/ISMCTS.
func choose_card(obs: Dictionary, difficulty: int) -> int:
	var hand: Array = obs["hand"]
	var trick: Array = obs["trick"]
	var legal := Rules.legal_from(hand, trick)
	if legal.is_empty():
		return -1
	if difficulty == 0:
		return int(legal[rng.randi_range(0, legal.size() - 1)])
	var seat: int = obs["seat"]
	var trump: int = obs["trump"]
	var current := Rules.winning_seat(trick, trump)
	var best_card := int(legal[0])
	var best_score := -INF
	for c in legal:
		var card := int(c)
		var rank := Rules.rank_of(card)
		var trump_card := Rules.suit(card) == trump
		var candidate := trick.duplicate(true)
		candidate.append([seat, card])
		var wins := Rules.winning_seat(candidate, trump) == seat
		var cost := float(rank) + (15.0 if trump_card else 0.0)
		var score := -cost
		if trick.is_empty():
			score = float(rank) - (6.0 if trump_card else 0.0)
		elif current % 2 != seat % 2 and wins:
			score += 40.0 if trick.size() == 3 else 28.0
		if difficulty >= 2 and not trick.is_empty() and current % 2 == seat % 2 and wins:
			score -= 14.0
		if difficulty >= 3 and trick.is_empty() and rank == 12 and not trump_card:
			score += 8.0
		if score > best_score:
			best_score = score
			best_card = card
	return best_card
