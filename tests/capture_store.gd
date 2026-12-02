extends SceneTree

var main
func _initialize() -> void:
	call_deferred("_run")

func _capture(name: String) -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if img == null or img.is_empty():
		push_error("Screenshot capture failed: "+name)
		quit(1)
		return
	var path := "res://screenshots/raw/"+name+".png"
	if img.save_png(path) != OK:
		push_error("Screenshot save failed: "+name)
		quit(1)

func _run() -> void:
	root.size = Vector2i(720,1280)
	root.content_scale_size = Vector2i(640,480)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	var scene := load("res://ui/main.tscn") as PackedScene
	main = scene.instantiate()
	root.add_child(main)
	main.review_prompted_session = true
	main.profile.sound = false
	main.profile.saved = {}
	await create_timer(0.8).timeout
	await _capture("01-intro")
	main._show_menu()
	await _capture("02-menu")
	main._show_new()
	await _capture("03-level")
	main.game.start_match(1122)
	main.game.choose_trump(main.game.hakim,0)
	var guard := 0
	while main.game.turn != 0 and guard < 4:
		var actor: int = main.game.turn
		var legal: Array = main.game.legal_cards(actor)
		main.game.play_card(actor,int(legal[0]))
		guard += 1
	main.busy = false
	main._show_game()
	await create_timer(0.5).timeout
	await _capture("04-game")
	main._show_settings()
	await _capture("05-settings")
	main._show_tutorial()
	await _capture("06-tutorial")
	main._enter_lan()
	main.net.stop_discovery()
	await _capture("07-lan")
	main._exit_lan()
	main.queue_free()
	await process_frame
	quit(0)
