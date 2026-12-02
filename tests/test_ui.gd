extends SceneTree

var failures: int = 0

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var scene = load("res://ui/main.tscn")
	if scene == null:
		push_error("Main scene missing")
		quit(1)
		return
	var main = scene.instantiate()
	root.add_child(main)
	await process_frame
	check(main.current_screen == "intro", "Intro loads")
	main._show_menu()
	await process_frame
	check(main.current_screen == "menu", "Menu loads")
	for i in range(5):
		main.profile.theme_index = i
		main.profile.face_pack = i
		main.profile.back_index = i + 6
		main._show_settings()
		await process_frame
		check(main.current_screen == "settings", "Theme settings load")
	main._show_stats()
	await process_frame
	check(main.current_screen == "stats", "Statistics load")
	main.profile.sound = false
	main.profile.speed = 2
	main._start_match()
	await process_frame
	check(main.current_screen == "game", "Table loads")
	check(main.game.hands.size() == 4, "Four seats")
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
