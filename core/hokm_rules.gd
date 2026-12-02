extends RefCounted

# Card IDs: suit * 13 + rank, rank 0 = 2, rank 12 = ace.
# Seats advance counterclockwise in the UI; opposite seats are partners.
const SUITS = ["♠", "♥", "♦", "♣"]
const SARAS: int = 4
const NARAS: int = 5
const RANKS = ["2","3","4","5","6","7","8","9","10","J","Q","K","A"]
var hands: Array = [[], [], [], []]
var trick: Array = []
var history: Array = []
var tricks: Array = [0, 0]
var scores: Array = [0, 0]
var hakim: int = 0
var turn: int = 0
var trump: int = -1
var target: int = 7
var kot_points: int = 2
var hakim_kot_points: int = 3
var phase: String = "idle"
var last_winner: int = -1
var round_points: int = 0
var deck: Array = []
var ace_draw: Array = []
var rng := RandomNumberGenerator.new()

static func suit(card: int) -> int:
	return card / 13

static func rank_of(card: int) -> int:
	return card % 13

static func card_label(card: int) -> String:
	return RANKS[rank_of(card)] + SUITS[suit(card)]

func start_match(seed_value: int = -1) -> void:
	if seed_value == -1:
		rng.randomize()
	else:
		rng.seed = seed_value
	scores = [0, 0]
	ace_draw = []
	var draw_pile: Array = range(52)
	var seat := rng.randi_range(0, 3)
	while not draw_pile.is_empty():
		var idx := rng.randi_range(0, draw_pile.size() - 1)
		var card := int(draw_pile.pop_at(idx))
		ace_draw.append([seat,card])
		if rank_of(card) == 12:
			hakim = seat
			break
		seat = (seat + 1) % 4
	start_round()

func start_round() -> void:
	hands = [[], [], [], []]
	trick = []
	history = []
	tricks = [0, 0]
	trump = -1
	last_winner = -1
	round_points = 0
	deck = range(52)
	for i in range(51, 0, -1):
		var j := rng.randi_range(0, i)
		var temp = deck[i]
		deck[i] = deck[j]
		deck[j] = temp
	for offset in range(4):
		var seat := (hakim + offset) % 4
		for i in range(5):
			hands[seat].append(deck.pop_back())
		hands[seat].sort()
	turn = hakim
	phase = "choose_trump"

func choose_trump(seat: int, chosen_suit: int) -> bool:
	if phase != "choose_trump" or seat != hakim or chosen_suit < 0 or chosen_suit > NARAS:
		return false
	trump = chosen_suit
	for batch in range(2):
		for offset in range(4):
			var player := (hakim + offset) % 4
			for i in range(4):
				hands[player].append(deck.pop_back())
			hands[player].sort()
	phase = "play"
	return true

static func legal_from(hand: Array, current_trick: Array) -> Array:
	if current_trick.is_empty():
		return hand.duplicate()
	var lead := suit(int(current_trick[0][1]))
	var matching: Array = []
	for card in hand:
		if suit(int(card)) == lead:
			matching.append(card)
	return hand.duplicate() if matching.is_empty() else matching

func legal_cards(seat: int) -> Array:
	if phase != "play" or seat != turn:
		return []
	return legal_from(hands[seat], trick)

static func strength(card: int, contract: int) -> int:
	return 12-rank_of(card) if contract == NARAS else rank_of(card)

static func winning_seat(played: Array, trump_suit: int) -> int:
	if played.is_empty():
		return -1
	var lead := suit(int(played[0][1]))
	var best_value := -1
	var winner := -1
	for entry in played:
		var card := int(entry[1])
		var card_suit := suit(card)
		var value := strength(card,trump_suit)
		if card_suit == trump_suit:
			value += 26
		elif card_suit == lead:
			value += 13
		else:
			value = -1
		if value > best_value:
			best_value = value
			winner = int(entry[0])
	return winner

# Returns 1 for the first successful cut, 2 for a higher trump over a cut.
# A trump-led trick and both no-trump contracts never trigger the effect.
static func cut_event(played: Array, card: int, contract: int) -> int:
	if played.is_empty() or contract not in range(4) or suit(card) != contract:
		return 0
	if suit(int(played[0][1])) == contract:
		return 0
	var best_trump := -1
	for entry in played:
		var old := int(entry[1])
		if suit(old) == contract:
			best_trump = maxi(best_trump,rank_of(old))
	if best_trump < 0:
		return 1
	return 2 if rank_of(card) > best_trump else 0

func play_card(seat: int, card: int) -> bool:
	if seat != turn or not legal_cards(seat).has(card):
		return false
	hands[seat].erase(card)
	trick.append([seat, card])
	if trick.size() < 4:
		turn = (seat + 1) % 4
		return true
	last_winner = winning_seat(trick, trump)
	history.append(trick.duplicate(true))
	tricks[last_winner % 2] += 1
	turn = last_winner
	trick = []
	if tricks[last_winner % 2] == 7:
		var team := last_winner % 2
		round_points = 1
		if tricks[1 - team] == 0:
			round_points = kot_points if hakim % 2 == team else hakim_kot_points
		scores[team] += round_points
		phase = "match_over" if scores[team] >= target else "round_over"
		if hakim % 2 != team:
			hakim = (hakim + 1) % 4
	return true

# Explicit information boundary: bots receive only their hand and public observations.
func observation(seat: int) -> Dictionary:
	return {
		"seat": seat, "hand": hands[seat].duplicate(), "trump": trump,
		"trick": trick.duplicate(true), "history": history.duplicate(true),
		"tricks": tricks.duplicate(), "scores": scores.duplicate(),
		"hakim": hakim, "counts": hands.map(func(h): return h.size()),
		"kot_points": kot_points, "hakim_kot_points": hakim_kot_points, "target": target
	}
