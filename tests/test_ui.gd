extends SceneTree

const Motion = preload("res://ui/card_motion.gd")
const CardArt = preload("res://ui/appearance.gd")
var failures: int = 0

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	if ResourceLoader.exists(CardArt.face_path(12,0)):
		for pack in CardArt.FACE_PACKS:
			for id in range(52):
				check(CardArt.texture_at(CardArt.face_path(id,pack)) != null,"Original face imports")
		for i in CardArt.BACK_PACKS:
			check(CardArt.texture_at(CardArt.back_path(i)) != null,"Original back imports")
		check(CardArt.FACE_PACKS == [0,1,2,3,5],"Only retained face packs")
		check(CardArt.BACK_PACKS == [0,1,2,4,8,9],"Only retained backs")
		check(CardArt.face_path(12,4,true)==CardArt.face_path(12,0),"Removed face migrates to first pack")
		check(CardArt.back_path(11)==CardArt.back_path(0),"Removed back migrates to first back")
		check(not ResourceLoader.exists("res://assets/cards/pack5/s01.webp"),"Removed art not imported")
		check(not ResourceLoader.exists("res://assets/cards/alternates/pack5/s01.webp"),"Removed alternate not imported")
		for index in [3,5,6,7,10,11]:
			check(not ResourceLoader.exists("res://assets/cards/backs/%s.webp" % CardArt.BACK_IDS[index]),"Removed back not imported")
		var sample := CardArt.make_card(12,5,9,Vector2(70,98),false,false)
		check(sample.has_meta("original_card_art"),"Original image used in card control")
		sample.free()
	check(is_equal_approx(Motion.glide(0.0),0.0) and is_equal_approx(Motion.glide(1.0),1.0),"Animation endpoints")
	check(Motion.arc(Vector2.ZERO,Vector2(100,50),0.0,12.0).is_equal_approx(Vector2.ZERO),"Flight starts at origin")
	check(Motion.arc(Vector2.ZERO,Vector2(100,50),1.0,12.0).is_equal_approx(Vector2(100,50)),"Flight ends at destination")
	check(Motion.LAN_HOLD > Motion.LAN_COLLECTION,"Host collection lock exceeds visual duration")
	var scene = load("res://ui/main.tscn")
	if scene == null:
		push_error("Main scene missing")
		quit(1)
		return
	var main = scene.instantiate()
	root.add_child(main)
	await process_frame
	check(main.current_screen == "intro", "Intro loads")
	var unlock_profile := preload("res://core/local_profile.gd").new()
	check(unlock_profile.theme_unlocked(0) and not unlock_profile.theme_unlocked(4),"Default theme only")
	unlock_profile.review_launch("myket")
	unlock_profile.review_launch("myket")
	check(not unlock_profile.review_due("myket",100),"No early review")
	unlock_profile.review_launch("myket")
	check(unlock_profile.review_due("myket",100),"Review after three launches")
	unlock_profile.review_defer("myket",100)
	check(not unlock_profile.review_due("myket",101) and unlock_profile.review_due("myket",100+7*86400),"Review cooldown")
	unlock_profile.review_confirm("myket")
	check(not unlock_profile.review_due("myket",999999999),"Review permanently suppressed")
	unlock_profile.review_match("bazaar")
	unlock_profile.review_match("bazaar")
	check(unlock_profile.review_due("bazaar",100),"Store-specific review state")
	unlock_profile.unlock_theme(4)
	check(unlock_profile.theme_unlocked(4),"Theme unlock stored in profile")
	check(main.theme != null and main.theme.default_font != null, "Bundled Persian font loaded")
	check(not main.font_family_used.is_empty(), "Font family detected")
	main._show_menu()
	await process_frame
	check(main.current_screen == "menu", "Menu loads")
	main._show_about()
	await process_frame
	check(main.current_screen == "about","About and privacy page")
	main._show_menu()
	await process_frame
	main._show_tutorial()
	await process_frame
	check(main.current_screen == "tutorial","Tutorial loads")
	main._show_menu()
	await process_frame
	for i in range(5):
		main.profile.theme_index = i
		main.profile.face_pack = CardArt.FACE_PACKS[i]
		main.profile.back_index = CardArt.BACK_PACKS[i]
		main._show_settings()
		await process_frame
		check(main.current_screen == "settings", "Theme settings load")
	main._show_stats()
	await process_frame
	check(main.current_screen == "stats", "Statistics load")
	check(main.stat_grid.get_child_count() == 4,"Four statistic tiles")
	check(main.stats_graph_grid.get_child_count() == 2,"Two chart sections")
	main._show_new()
	await process_frame
	check(main.current_screen == "new","New game page")
	main._enter_lan()
	await process_frame
	check(main.current_screen == "lan","LAN page")
	main._exit_lan()
	await process_frame
	main._show_stats()
	for dims in [Vector2i(640,1280),Vector2i(960,480)]:
		root.size = dims
		await process_frame
		await process_frame
		check(main.menu_scroll != null,"Responsive scroll")
		check(main.menu_content.custom_minimum_size.x > 0,"Responsive content width")
		check(main.root.offset_bottom < 0,"Bottom safe margin")
	root.size = Vector2i(640,480)
	await process_frame
	main.profile.sound = false
	main.profile.speed = 2
	main._start_match()
	await process_frame
	check(main.current_screen == "game", "Table loads")
	check(main.game.hands.size() == 4, "Four seats")
	check(main.ace_drawing and main.ace_sequence.size() > 0,"Actual ace draw animation active")
	check(main.ace_sequence.back()[0] == main.game.hakim,"Ace animation winner equals rules hakim")
	main.ace_drawing = false
	main.game.hakim = 0
	main.game.turn = 0
	main._refresh()
	for dims in [Vector2i(640,1280),Vector2i(960,480)]:
		root.size = dims
		await process_frame
		await process_frame
		check(is_instance_valid(main.trump_dialog),"Hakim chooser visible")
		check(main.trump_dialog.size == Vector2(350,204),"Chooser bounded in both orientations")
		for mode in range(6):
			var choice = main.trump_dialog.get_node("Contract%d" % mode)
			check(choice.size.x <= 110 and choice.size.y <= 55,"Contract button bounded")
	root.size = Vector2i(640,480)
	await process_frame
	var old_tricks: Array = main.game.tricks.duplicate()
	main.game.tricks = [3,2]
	main._draw_board()
	var own = main.board.get_node("WonTricksLocal")
	var rival = main.board.get_node("WonTricksOpponent")
	check(own.get_meta("seat") == 0 and rival.get_meta("seat") == 3,"Local trick stack seat mapping")
	check(own.get_meta("count") == 3 and rival.get_meta("count") == 2,"Trick stack counts")
	check(own.get_child_count() == 4 and rival.get_child_count() == 3,"One concealed marker per trick plus count label")
	for group in [own,rival]:
		for child in group.get_children():
			if child is Button:
				check(child.has_meta("won_marker") and child.disabled and child.tooltip_text.is_empty(),"Concealed count marker")
	main.game.tricks = old_tricks
	main._draw_board()
	var old_history: Array = main.game.history.duplicate(true)
	var old_trump: int = main.game.trump
	main.game.trump = 0
	var example: Array = [[0,12],[1,1],[2,2],[3,3]]
	main.game.history = [example]
	main.game.tricks = [1,0]
	main._begin_collection(example)
	main._draw_board()
	check(main._collection_locked(),"Collection locks input")
	check(main.collect_nodes.size() == 4,"Four cards held for collection")
	var anchors: Dictionary = {}
	for face in main.collect_nodes:
		anchors[face.get_meta("played_seat")] = Vector2(face.anchor_left,face.anchor_top)
	check(anchors[0].y > 0.5 and anchors[2].y < 0.5 and anchors[1].x < 0.5 and anchors[3].x > 0.5,"Cards in their seat directions")
	check(main.board.get_node("Seat%d" % main.game.hakim).get_meta("hakim"),"Hakim highlight")
	main._update_trump_card()
	check(main.trump_holder.get_node("TrumpAce").get_meta("trump_card") == 12,"Trump ace graphic")
	check(main.board.get_node("WonTricksLocal").get_meta("count") == 0,"Marker arrives only after collection")
	main.collect_started -= 3000
	main._process(0.0)
	check(not main._collection_locked(),"Collection clears")
	check(main.board.get_node("WonTricksLocal").get_meta("count") == 1,"Marker arrives after collection")
	for child in main.board.get_children():
		check(not child.has_meta("table_face"),"Completed cards removed from center")
	main.game.history = old_history
	main.game.trump = old_trump
	main.game.tricks = old_tricks
	main._draw_board()
	for dims in [Vector2i(640,1280),Vector2i(960,480),Vector2i(640,480)]:
		root.size = dims
		await process_frame
		await process_frame
		main._refresh()
		await process_frame
		check(main.cards.get_child_count() == main.game.hands[0].size(),"One fan card per hand card")
		for hand_card in main.cards.get_children():
			check(absf(hand_card.rotation) <= 0.13,"Gentle hand fan rotation")
			check(hand_card.has_node("LegalGlow") == bool(hand_card.get_meta("raised_legal")),"Legal card glow matches raised state")
		check(main.hand_scroll.size.y+2.0 >= main.hand_scroll.custom_minimum_size.y,"Hand height reserved")
	root.size = Vector2i(640,480)
	await process_frame
	main._leave_game()
	await process_frame
	check(not main.profile.saved.is_empty(), "Game stored")
	main._resume()
	await process_frame
	check(main.current_screen == "game", "Resume loads")
	main._leave_game()
	await process_frame
	main.queue_free()
	await process_frame
	print("Hokm UI test failures: ", failures)
	quit(0 if failures == 0 else 1)
