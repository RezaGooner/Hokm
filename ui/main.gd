extends Control

const Rules = preload("res://core/hokm_rules.gd")
const AI = preload("res://core/hokm_ai.gd")
var game := Rules.new()
var ai := AI.new()
var difficulty: int = 1
var busy := false
var generation := 0
var root: VBoxContainer
var title_label: Label
var status_label: Label
var table_label: Label
var score_label: Label
var actions: HBoxContainer
var cards: GridContainer
var difficulty_select: OptionButton
var new_button: Button
var current_screen := "intro"
const NAMES = ["شما", "ربات حریف", "ربات یار", "ربات حریف"]

func _ready() -> void:
	get_viewport().size_changed.connect(_resize_cards)
	_show_intro()

func _clear() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	root = VBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_KEEP_SIZE, 16)
	root.add_theme_constant_override("separation", 10)
	add_child(root)

func _label(text: String, size: int = 22) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", size)
	return label

func _button(text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(0, 52)
	button.add_theme_font_size_override("font_size", 22)
	return button

func _show_intro() -> void:
	_clear()
	current_screen = "intro"
	root.alignment = BoxContainer.ALIGNMENT_CENTER
	root.add_child(_label("♠  حکم  ♥", 52))
	root.add_child(_label("ساخته شده توسط رضا اسدی", 23))
	var button := _button("ورود به بازی")
	root.add_child(button)
	button.pressed.connect(_show_menu)

func _show_menu() -> void:
	generation += 1
	busy = false
	current_screen = "menu"
	_clear()
	root.alignment = BoxContainer.ALIGNMENT_CENTER
	root.add_child(_label("حکم", 45))
	root.add_child(_label("نسخه آزمایشی — بازی تک‌نفره", 22))
	difficulty_select = OptionButton.new()
	for name in ["آسان", "متوسط", "سخت (آزمایشی)", "حرفه‌ای (آزمایشی)"]:
		difficulty_select.add_item(name)
	difficulty_select.select(difficulty)
	difficulty_select.custom_minimum_size.y = 48
	root.add_child(difficulty_select)
	var button := _button("شروع بازی")
	root.add_child(button)
	button.pressed.connect(func():
		difficulty = difficulty_select.selected
		_start_match()
	)
	root.add_child(_label("شبکه محلی، تبلیغات و تم‌های کامل هنوز در حال توسعه‌اند.", 16))

func _start_match() -> void:
	generation += 1
	busy = false
	game.start_match()
	_show_game()
	_advance()

func _show_game() -> void:
	current_screen = "game"
	_clear()
	title_label = _label("♠ حکم ♥", 30)
	root.add_child(title_label)
	score_label = _label("", 19)
	root.add_child(score_label)
	status_label = _label("", 21)
	root.add_child(status_label)
	table_label = _label("", 22)
	table_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	table_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	root.add_child(table_label)
	actions = HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	root.add_child(actions)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	cards = GridContainer.new()
	cards.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(cards)
	_resize_cards()
	var footer := _button("بازگشت به منو")
	root.add_child(footer)
	footer.pressed.connect(_show_menu)
	_refresh()

func _resize_cards() -> void:
	if current_screen != "game" or not is_instance_valid(cards):
		return
	cards.columns = clampi(int((get_viewport_rect().size.x - 32.0) / 75.0), 4, 13)

func _empty(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()

func _refresh() -> void:
	if current_screen != "game":
		return
	score_label.text = "امتیاز شما: %d | حریف: %d    —    دورها: %d : %d" % [game.scores[0], game.scores[1], game.tricks[0], game.tricks[1]]
	var trump_text := "—" if game.trump < 0 else str(Rules.SUITS[game.trump])
	title_label.text = "حکم: " + trump_text + " | حاکم: " + NAMES[game.hakim]
	var lines: Array[String] = []
	for entry in game.trick:
		lines.append(NAMES[int(entry[0])] + ": " + Rules.card_label(int(entry[1])))
	if lines.is_empty() and not game.history.is_empty():
		var previous: Array[String] = []
		for entry in game.history.back():
			previous.append(NAMES[int(entry[0])] + ": " + Rules.card_label(int(entry[1])))
		lines.append("دور قبلی: " + "  |  ".join(previous))
	table_label.text = "\n".join(lines) if not lines.is_empty() else "میز بازی"
	_empty(actions)
	_empty(cards)
	if game.phase == "choose_trump":
		status_label.text = "انتخاب خال حکم: " + NAMES[game.hakim]
		if game.hakim == 0:
			for s in range(4):
				var button := _button(str(Rules.SUITS[s]))
				button.custom_minimum_size.x = 62
				actions.add_child(button)
				button.pressed.connect(_on_trump.bind(s))
	elif game.phase == "play":
		status_label.text = "نوبت: " + NAMES[game.turn]
	else:
		status_label.text = "پایان مسابقه" if game.phase == "match_over" else "پایان دست"
		var button := _button("مسابقه جدید" if game.phase == "match_over" else "دست بعدی")
		actions.add_child(button)
		button.pressed.connect(_on_next)
	var legal := game.legal_cards(0)
	for c in game.hands[0]:
		var card := int(c)
		var button := _button(Rules.card_label(card))
		button.custom_minimum_size = Vector2(65, 75)
		if Rules.suit(card) == 1 or Rules.suit(card) == 2:
			button.add_theme_color_override("font_color", Color("#ff8b89"))
		button.disabled = busy or not legal.has(card)
		cards.add_child(button)
		button.pressed.connect(_on_card.bind(card))

func _on_trump(s: int) -> void:
	if game.choose_trump(0, s):
		_advance()

func _on_card(card: int) -> void:
	if not busy and game.play_card(0, card):
		_advance()

func _on_next() -> void:
	if game.phase == "match_over":
		_start_match()
	elif game.phase == "round_over":
		game.start_round()
		_advance()

func _advance() -> void:
	if busy or current_screen != "game":
		return
	var token := generation
	busy = true
	_refresh()
	while current_screen == "game" and token == generation:
		if game.phase == "choose_trump" and game.hakim != 0:
			await get_tree().create_timer(0.35).timeout
			if token != generation:
				return
			game.choose_trump(game.hakim, ai.choose_trump(game.hands[game.hakim]))
		elif game.phase == "play" and game.turn != 0:
			await get_tree().create_timer(0.45).timeout
			if token != generation:
				return
			var seat := game.turn
			var card := ai.choose_card(game.observation(seat), difficulty)
			if not game.play_card(seat, card):
				push_error("AI move failed")
				break
		else:
			break
		_refresh()
	if token == generation:
		busy = false
		_refresh()
