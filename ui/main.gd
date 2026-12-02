extends Control

const Rules = preload("res://core/hokm_rules.gd")
const AI = preload("res://core/hokm_ai.gd")
const Appearance = preload("res://ui/appearance.gd")
const Surface = preload("res://ui/table_surface.gd")
const Profile = preload("res://core/local_profile.gd")
const LAN = preload("res://core/lan_session.gd")
const Ads = preload("res://core/ads_controller.gd")
const Store = preload("res://core/store_config.gd")
const Motion = preload("res://ui/card_motion.gd")
const StatsChart = preload("res://ui/stats_charts.gd")
const CutBurst = preload("res://ui/cut_burst.gd")
const Crown = preload("res://assets/branding/crown.svg")
const NAMES = ["شما", "حریف چپ", "یار شما", "حریف راست"]
const DIFFICULTIES = ["آسان", "متوسط", "سخت", "حرفه‌ای (شبیه‌سازی)"]
var game := Rules.new()
var ai := AI.new()
var profile := Profile.new()
var difficulty: int = 1
var busy := false
var generation := 0
var root: VBoxContainer
var title_label: Label
var trump_holder: HBoxContainer
var shown_trump: int = -2
var theme_request: int = -1
var theme_status: String = ""
var status_label: Label
var score_label: Label
var board: Control
var actions: HBoxContainer
var cards: Control
var trump_dialog: Panel
var ace_drawing: bool = false
var ace_sequence: Array = []
var ace_started: float = 0.0
var ace_visible: int = 0
var trump_choice_pending: bool = false
var hand_scroll: ScrollContainer
var current_screen := "intro"
var save_error := false
var audio: AudioStreamPlayer
var sound_cache: Dictionary = {}
var animated_card: int = -1
var deal_pending: bool = false
var net := LAN.new()
var ads := Ads.new()
var gate_action: Callable
var gate_dialog: ConfirmationDialog
var lan_mode: bool = false
var lan_revision: int = -1
var lan_names: Array = []
var lan_humans: Array = []
var lan_name: String = "بازیکن"
var lan_ip: String = ""
var lan_seat: int = -1
var lan_team_random: bool = true
var font_family_used: String = ""
var review_dialog: ConfirmationDialog
var review_awaiting_return: bool = false
var review_prompted_session: bool = false
var heading_font: Font
var sound_bus: String = "Master"
var end_ad_attempted: bool = false
var flight_times: Dictionary = {}
var flight_sources: Dictionary = {}
var flight_views: Array = []
var collect_cards: Array = []
var collect_team: int = -1
var collect_started: int = 0
var collect_duration: float = 1.10
var collect_nodes: Array = []
var collect_origins: Array = []
var collect_destination := Vector2.ZERO
var lan_collect_locked: bool = false
var menu_content: VBoxContainer
var menu_scroll: ScrollContainer
var menu_holder: CenterContainer
var stat_grid: GridContainer
var stats_graph_grid: GridContainer
var safe_poll: float = 0.0
var last_safe: Vector4 = Vector4(-1,-1,-1,-1)

func _ready() -> void:
	profile.load_profile()
	if Store.STORE in ["myket","bazaar"]:
		profile.review_launch(Store.STORE)
		profile.write_profile()
	add_child(net)
	add_child(ads)
	ads.gate_finished.connect(_gate_finished)
	net.changed.connect(_lan_changed)
	_apply_persian_font()
	audio = AudioStreamPlayer.new()
	add_child(audio)
	get_viewport().size_changed.connect(_resize)
	_show_intro()

func _apply_persian_font() -> void:
	for path in ["res://assets/fonts/BYekan+.ttf","res://assets/fonts/Vazirmatn-Regular.ttf"]:
		if ResourceLoader.exists(path):
			var loaded := load(path) as Font
			if loaded != null:
				theme = Theme.new()
				theme.default_font = loaded
				font_family_used = loaded.get_font_name()
				var bold_path: String = "res://assets/fonts/BYekan+ Bold.ttf" if path.contains("BYekan") else "res://assets/fonts/Vazirmatn-Bold.ttf"
				if ResourceLoader.exists(bold_path):
					heading_font = load(bold_path) as Font
				return
	push_warning("Persian bundled font missing")

func _clear() -> void:
	trump_dialog = null
	trump_choice_pending = false
	if current_screen != "game":
		ace_drawing = false
		ace_sequence = []
		_reset_collection()
	menu_content = null
	menu_scroll = null
	menu_holder = null
	stat_grid = null
	stats_graph_grid = null
	ads.set_banner(current_screen == "game")
	for child in get_children():
		if child == audio or child == net or child == ads or child == gate_dialog or child == review_dialog:
			continue
		remove_child(child)
		child.queue_free()
	var background := Surface.new()
	background.theme_index = profile.theme_index
	background.is_game_table = current_screen == "game"
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root = VBoxContainer.new()
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_KEEP_SIZE, 12)
	_reserve_banner()
	root.add_theme_constant_override("separation", 6)

func _label(value: String, font_size: int = 20) -> Label:
	var label := Label.new()
	label.text = value
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.text_direction = Control.TEXT_DIRECTION_AUTO
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size",font_size)
	if heading_font != null and font_size >= 24:
		label.add_theme_font_override("font",heading_font)
	label.add_theme_color_override("font_color",Color("#fff6e2"))
	return label

func _button(value: String, height: int = 44) -> Button:
	var button := Button.new()
	button.text = value
	button.custom_minimum_size = Vector2(0,height)
	button.add_theme_font_size_override("font_size",19)
	var p := Appearance.palette(profile.theme_index)
	button.add_theme_stylebox_override("normal",Appearance.style(Color(p[0],0.92),p[2],10,1))
	button.add_theme_stylebox_override("hover",Appearance.style(p[1].lightened(0.10),p[2],10,2))
	button.add_theme_stylebox_override("pressed",Appearance.style(p[0],p[2],10,2))
	button.add_theme_stylebox_override("disabled",Appearance.style(Color("#343a40"),Color("#545960")))
	return button

func _logo(dimension: int) -> TextureRect:
	var logo := TextureRect.new()
	logo.texture = preload("res://assets/branding/icon.svg")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.custom_minimum_size = Vector2(dimension,dimension)
	logo.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	return logo

func _center_menu() -> VBoxContainer:
	menu_scroll = ScrollContainer.new()
	menu_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	menu_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	menu_scroll.follow_focus = true
	root.add_child(menu_scroll)
	menu_holder = CenterContainer.new()
	menu_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	menu_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	menu_scroll.add_child(menu_holder)
	var panel := PanelContainer.new()
	var p := Appearance.palette(profile.theme_index)
	var style := Appearance.style(Color(p[0],0.68),Color(p[2],0.42),18,1)
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 16
	style.content_margin_bottom = 16
	panel.add_theme_stylebox_override("panel",style)
	menu_holder.add_child(panel)
	menu_content = VBoxContainer.new()
	menu_content.add_theme_constant_override("separation",10)
	panel.add_child(menu_content)
	_size_menu.call_deferred()
	return menu_content

func _size_menu() -> void:
	if not is_instance_valid(menu_content) or not is_instance_valid(menu_scroll):
		return
	var usable := maxf(210.0,menu_scroll.size.x-30.0)
	var landscape := get_viewport_rect().size.x > get_viewport_rect().size.y
	var desired := minf(usable,780.0 if current_screen == "stats" and landscape else (480.0 if current_screen in ["intro","menu"] else 560.0))
	menu_content.custom_minimum_size.x = maxf(180.0,desired-28.0)
	if is_instance_valid(stat_grid):
		stat_grid.columns = 4 if desired >= 680.0 else 2
	if is_instance_valid(stats_graph_grid):
		stats_graph_grid.columns = 2 if desired >= 680.0 else 1

func _section(parent: Node, title: String) -> void:
	var heading := _label(title,20)
	if heading_font != null:
		heading.add_theme_font_override("font",heading_font)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	heading.add_theme_color_override("font_color",Appearance.palette(profile.theme_index)[2])
	parent.add_child(heading)

func _primary(parent: Node, title: String, callback: Callable) -> void:
	var button := _button(title,54 if current_screen in ["intro","menu"] else 48)
	var p := Appearance.palette(profile.theme_index)
	button.add_theme_stylebox_override("normal",Appearance.style(p[2],p[2],10,1))
	button.add_theme_stylebox_override("hover",Appearance.style(Color(p[2]).lightened(0.1),p[2],10,1))
	button.add_theme_color_override("font_color",Color("#14211e"))
	button.add_theme_color_override("font_hover_color",Color("#14211e"))
	parent.add_child(button)
	button.pressed.connect(callback)

func _menu_button(parent: Node, title: String, callback: Callable) -> void:
	var button := _button(title,50 if current_screen == "menu" else 44)
	parent.add_child(button)
	button.pressed.connect(callback)

func _show_intro() -> void:
	current_screen = "intro"
	_clear()
	var col := _center_menu()
	col.add_theme_constant_override("separation",14)
	var emblem := _logo(142)
	col.add_child(emblem)
	var gold := _label("♠   ♥   ♦   ♣",24)
	gold.add_theme_color_override("font_color",Color("#eacb85"))
	col.add_child(gold)
	col.add_child(_label("حکم",56))
	col.add_child(_label("بازی چهار نفره ایرانی",20))
	var rule := HSeparator.new()
	col.add_child(rule)
	col.add_child(_label("ساخته شده توسط رضا اسدی",19))
	_primary(col,"ورود به بازی",_show_menu)
	var anim := emblem.create_tween()
	emblem.modulate.a = 0.0
	anim.tween_property(emblem,"modulate:a",1.0,0.65).set_trans(Tween.TRANS_SINE)


func _show_menu() -> void:
	generation += 1
	busy = false
	current_screen = "menu"
	_clear()
	var col := _center_menu()
	col.add_theme_constant_override("separation",8)
	col.add_child(_logo(86))
	col.add_child(_label("حکم",38))
	col.add_child(_label("بازی چهار نفره ایرانی",16))
	_primary(col,"بازی تک‌نفره جدید",_show_new)
	if not profile.saved.is_empty():
		_menu_button(col,"ادامه بازی ذخیره‌شده",_resume)
	_menu_button(col,"بازی چندنفره محلی",_enter_lan)
	_menu_button(col,"تنظیمات",_show_settings)
	_menu_button(col,"آمار بازی",_show_stats)
	_menu_button(col,"آموزش و قوانین حکم",_show_tutorial)
	_menu_button(col,"درباره بازی و حریم خصوصی",_show_about)
	if Store.STORE != "debug":
		_menu_button(col,"صفحه بازی و ثبت نظر در "+("مایکت" if Store.STORE == "myket" else "کافه‌بازار"),_open_store)
	col.add_child(_label("نسخه ۱٫۰٫۰ بتا (آزمایشی) • ساخته شده توسط رضا اسدی",14))
	_maybe_review.call_deferred()

func _select(parent: Node, title: String, options: Array, selected: int, callback: Callable) -> void:
	var heading := _label(title,17)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	parent.add_child(heading)
	var choice := OptionButton.new()
	choice.custom_minimum_size.y = 46
	choice.fit_to_longest_item = false
	choice.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var p := Appearance.palette(profile.theme_index)
	choice.add_theme_stylebox_override("normal",Appearance.style(Color(p[0],0.9),Color(p[2],0.55),8,1))
	choice.add_theme_font_size_override("font_size",18)
	for option in options:
		choice.add_item(str(option))
	choice.select(selected)
	parent.add_child(choice)
	choice.item_selected.connect(callback)

func _show_new() -> void:
	current_screen = "new"
	_clear()
	root.add_child(_label("مسابقه جدید",30))
	var col := _center_menu()
	_select(col,"سطح هوش مصنوعی",DIFFICULTIES,profile.difficulty,func(i): profile.difficulty = i; profile.write_profile())
	_section(col,"قوانین مسابقه")
	var rules_grid := GridContainer.new()
	rules_grid.columns = 3
	col.add_child(rules_grid)
	_stat_tile(rules_grid,"امتیاز پایان",str(profile.target),StatsChart.ROUND)
	_stat_tile(rules_grid,"کوت",str(profile.kot),StatsChart.KOT)
	_stat_tile(rules_grid,"حاکم‌کوت",str(profile.hakim_kot),StatsChart.HAKIM)
	if not profile.saved.is_empty():
		col.add_child(_label("شروع مسابقه جدید، بازی ذخیره‌شده قبلی را جایگزین می‌کند.",17))
	_primary(col,"شروع مسابقه",_start_match)
	_menu_button(root,"بازگشت",_show_menu)

func _preview() -> void:
	_show_settings()

func _show_settings() -> void:
	current_screen = "settings"
	_clear()
	root.add_child(_label("تنظیمات",30))
	var col := _center_menu()
	_section(col,"ظاهر بازی")
	var theme_choices: Array = []
	for i in range(5):
		theme_choices.append(str(Appearance.NAMES[i]) + (" — باز" if profile.theme_unlocked(i) else " — قفل؛ ویدئو"))
	_select(col,"تم میز",theme_choices,profile.theme_index,_choose_theme)
	col.add_child(_label("کلاسیک رایگان است. برای باز کردن هر تم دیگر، یک ویدئوی کامل تماشا کنید.",14))
	if not theme_status.is_empty():
		col.add_child(_label(theme_status,15))
	var faces: Array = []
	for i in range(6):
		var exists := ResourceLoader.exists(Appearance.face_path(12,i))
		faces.append("پک %d%s" % [i+1, "" if exists else " (طرح موقت)"])
	_select(col,"روی کارت",faces,profile.face_pack,func(i): profile.face_pack = i; profile.write_profile(); _preview.call_deferred())
	if profile.face_pack == 4:
		_select(col,"طرح کارت‌های ویژه پک پنجم",["اصلی","جایگزین"],1 if profile.face_alternate else 0,func(i): profile.face_alternate = i == 1; profile.write_profile(); _preview.call_deferred())
	var backs: Array = []
	for i in range(12):
		backs.append("پشت کارت %d%s" % [i+1,"" if ResourceLoader.exists(Appearance.back_path(i)) else " (طرح موقت)"])
	_select(col,"پشت کارت",backs,profile.back_index,func(i): profile.back_index = i; profile.write_profile(); _preview.call_deferred())
	var previews := HBoxContainer.new()
	previews.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(previews)
	previews.add_child(Appearance.make_card(12,profile.face_pack,profile.back_index,Vector2(62,88),false,false,profile.face_alternate))
	previews.add_child(Appearance.make_card(25,profile.face_pack,profile.back_index,Vector2(62,88)))
	previews.add_child(Appearance.make_card(0,profile.face_pack,profile.back_index,Vector2(62,88),false,true))
	_section(col,"صدا و سرعت")
	_select(col,"سرعت بازی",["آرام","معمولی","سریع"],profile.speed,func(i): profile.speed = i; profile.write_profile())
	var sound := CheckButton.new()
	sound.text = "جلوه‌های صوتی"
	sound.button_pressed = profile.sound
	col.add_child(sound)
	sound.toggled.connect(func(on): profile.sound = on; profile.write_profile())
	var volume := HSlider.new()
	volume.min_value = 0
	volume.max_value = 100
	volume.step = 5
	volume.value = profile.sound_volume
	volume.custom_minimum_size.y = 30
	col.add_child(_label("بلندی صدا",16))
	col.add_child(volume)
	volume.value_changed.connect(func(value): profile.sound_volume = int(value); profile.write_profile())
	_section(col,"قوانین امتیازدهی")
	_select(col,"امتیاز پایان مسابقه",range(1,22),profile.target-1,func(i): profile.target = i+1; profile.write_profile())
	_select(col,"امتیاز کوت",range(1,6),profile.kot-1,func(i): profile.kot = i+1; profile.write_profile())
	_select(col,"امتیاز حاکم‌کوت",range(1,6),profile.hakim_kot-1,func(i): profile.hakim_kot = i+1; profile.write_profile())
	col.add_child(_label("قوانین امتیازی از مسابقه جدید اعمال می‌شوند.",15))
	_menu_button(root,"بازگشت",_show_menu)

func _choose_theme(index: int) -> void:
	if ads.pending or is_instance_valid(gate_dialog):
		_show_settings()
		return
	if profile.theme_unlocked(index):
		profile.theme_index = index
		profile.write_profile()
		theme_status = ""
		_show_settings.call_deferred()
		return
	theme_request = index
	gate_dialog = ConfirmationDialog.new()
	gate_dialog.title = "باز کردن تم"
	gate_dialog.dialog_text = "برای باز کردن دائمی تم " + str(Appearance.NAMES[index]) + "، ویدئوی جایزه‌دار را کامل تماشا کنید."
	gate_dialog.ok_button_text = "تماشای ویدئو"
	gate_dialog.cancel_button_text = "انصراف"
	add_child(gate_dialog)
	gate_dialog.confirmed.connect(func(): _close_gate_dialog(); ads.begin_gate())
	gate_dialog.canceled.connect(func(): theme_request = -1; _close_gate_dialog(); _show_settings.call_deferred())
	gate_dialog.popup_centered()

func _stat_tile(parent: Node, caption: String, value: String, tint: Color) -> void:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel",Appearance.style(Color(tint,0.11),Color(tint,0.55),12,1))
	parent.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation",2)
	panel.add_child(col)
	var number := _label(value,27)
	number.add_theme_color_override("font_color",tint)
	col.add_child(number)
	col.add_child(_label(caption,14))

func _chart_bar(parent: Node, caption: String, value: int, maximum: int, tint: Color) -> void:
	var line := HBoxContainer.new()
	parent.add_child(line)
	var heading := _label(caption,15)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	line.add_child(heading)
	var number := _label(str(value),16)
	number.add_theme_color_override("font_color",tint)
	line.add_child(number)
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.min_value = 0
	bar.max_value = maxi(1,maximum)
	bar.value = value
	bar.custom_minimum_size.y = 13
	bar.add_theme_stylebox_override("background",Appearance.style(Color("#405253"),Color.TRANSPARENT,6,0))
	bar.add_theme_stylebox_override("fill",Appearance.style(tint,Color.TRANSPARENT,6,0))
	parent.add_child(bar)

func _show_stats() -> void:
	current_screen = "stats"
	_clear()
	root.add_child(_label("آمار شما",28))
	var col := _center_menu()
	var total := profile.wins + profile.losses
	stat_grid = GridContainer.new()
	stat_grid.columns = 2
	stat_grid.add_theme_constant_override("h_separation",8)
	stat_grid.add_theme_constant_override("v_separation",8)
	col.add_child(stat_grid)
	_stat_tile(stat_grid,"برد",str(profile.wins),StatsChart.WIN)
	_stat_tile(stat_grid,"باخت",str(profile.losses),StatsChart.LOSS)
	_stat_tile(stat_grid,"دست‌های پایان‌یافته",str(profile.rounds),StatsChart.ROUND)
	_stat_tile(stat_grid,"درصد برد","—" if total == 0 else "%.1f%%" % (100.0*profile.wins/total),StatsChart.KOT)
	stats_graph_grid = GridContainer.new()
	stats_graph_grid.columns = 1
	stats_graph_grid.add_theme_constant_override("h_separation",12)
	stats_graph_grid.add_theme_constant_override("v_separation",12)
	col.add_child(stats_graph_grid)
	var donut_col := VBoxContainer.new()
	donut_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats_graph_grid.add_child(donut_col)
	_section(donut_col,"نسبت برد و باخت")
	var donut := StatsChart.new()
	donut.wins = profile.wins
	donut.losses = profile.losses
	donut_col.add_child(donut)
	donut_col.add_child(_label("سبز: برد   |   قرمز: باخت",14))
	if total == 0:
		donut_col.add_child(_label("هنوز مسابقه کاملی ثبت نشده است.",14))
	var bars := VBoxContainer.new()
	bars.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bars.add_theme_constant_override("separation",8)
	stats_graph_grid.add_child(bars)
	_section(bars,"نتایج مسابقات")
	_chart_bar(bars,"برد",profile.wins,maxi(profile.wins,profile.losses),StatsChart.WIN)
	_chart_bar(bars,"باخت",profile.losses,maxi(profile.wins,profile.losses),StatsChart.LOSS)
	_section(bars,"عملکرد در دست‌ها")
	_chart_bar(bars,"دست‌های پایان‌یافته",profile.rounds,profile.rounds,StatsChart.ROUND)
	_chart_bar(bars,"کوت تیم شما",profile.kots,profile.rounds,StatsChart.KOT)
	_chart_bar(bars,"حاکم‌کوت تیم شما",profile.hakim_kots,profile.rounds,StatsChart.HAKIM)
	col.add_child(_label("آمار بازی تک‌نفره در این دستگاه",13))
	_menu_button(root,"بازگشت",_show_menu)

func _start_match() -> void:
	_reset_collection()
	end_ad_attempted = false
	generation += 1
	busy = false
	difficulty = profile.difficulty
	game = Rules.new()
	game.target = profile.target
	game.kot_points = profile.kot
	game.hakim_kot_points = profile.hakim_kot
	game.start_match()
	_begin_ace_draw(game.ace_draw)
	animated_card = -1
	deal_pending = true
	_save_match()
	_play_sound("shuffle")
	_show_game()

func _resume() -> void:
	ace_drawing = false
	ace_sequence = []
	_reset_collection()
	end_ad_attempted = false
	var restored = Profile.restore(profile.saved)
	if restored == null:
		profile.saved = {}
		profile.write_profile()
		_show_menu()
		root.add_child(_label("فایل ذخیره معتبر نبود.",17))
		return
	generation += 1
	busy = false
	game = restored
	animated_card = -1
	deal_pending = false
	difficulty = clampi(int(profile.saved.get("difficulty",profile.difficulty)),0,3)
	_show_game()
	_advance()

func _save_match() -> void:
	if lan_mode:
		return
	profile.saved = {} if game.phase == "match_over" else Profile.snapshot(game)
	if not profile.saved.is_empty():
		profile.saved["difficulty"] = difficulty
	save_error = profile.write_profile() != OK

func _show_game() -> void:
	current_screen = "game"
	_clear()
	trump_holder = HBoxContainer.new()
	trump_holder.alignment = BoxContainer.ALIGNMENT_CENTER
	trump_holder.add_theme_constant_override("separation",8)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation",16)
	root.add_child(header)
	header.add_child(trump_holder)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	header.add_child(info)
	shown_trump = -2
	score_label = _label("",17)
	info.add_child(score_label)
	status_label = _label("",17)
	info.add_child(status_label)
	board = Control.new()
	board.custom_minimum_size.y = 155
	board.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(board)
	board.resized.connect(func(): _redraw_board.call_deferred())
	actions = HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	root.add_child(actions)
	hand_scroll = ScrollContainer.new()
	hand_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	hand_scroll.custom_minimum_size.y = 70
	root.add_child(hand_scroll)
	hand_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	cards = Control.new()
	cards.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cards.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cards.clip_contents = false
	hand_scroll.add_child(cards)
	var leave := _button("خروج از اتاق" if lan_mode else "ذخیره و بازگشت",36)
	root.add_child(leave)
	leave.pressed.connect(_leave_game)
	_refresh()

func _leave_game() -> void:
	ads.cancel_interstitial()
	if lan_mode:
		_exit_lan()
		return
	_save_match()
	_show_menu()

func _resize() -> void:
	_reserve_banner()
	_size_menu.call_deferred()
	if current_screen == "game" and is_instance_valid(cards):
		_refresh.call_deferred()
		_center_trump_dialog.call_deferred()

func _empty(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()

func _position(node: Control, anchor: Vector2, dimensions: Vector2) -> void:
	board.add_child(node)
	node.anchor_left = anchor.x
	node.anchor_right = anchor.x
	node.anchor_top = anchor.y
	node.anchor_bottom = anchor.y
	node.offset_left = -dimensions.x / 2.0
	node.offset_right = dimensions.x / 2.0
	node.offset_top = -dimensions.y / 2.0
	node.offset_bottom = dimensions.y / 2.0

func _redraw_board() -> void:
	if current_screen == "game" and is_instance_valid(board):
		_draw_board()

func _seat_panel(seat: int, pos: Vector2, dimensions: Vector2) -> void:
	var panel := PanelContainer.new()
	var p := Appearance.palette(profile.theme_index)
	var highlighted := not ace_drawing and ((game.phase == "play" and game.turn == seat) or (game.phase == "choose_trump" and game.hakim == seat))
	var is_hakim := seat == game.hakim and (not ace_drawing or ace_visible >= ace_sequence.size())
	var frame := Appearance.style(Color(p[0],0.90),Color("#ffe29b") if is_hakim else (Color(p[2]) if highlighted else Color(p[2],0.28)),10,3 if is_hakim else (2 if highlighted else 1))
	if is_hakim:
		frame.shadow_color = Color("#ffc44d88")
		frame.shadow_size = 8
	panel.add_theme_stylebox_override("panel",frame)
	panel.name = "Seat%d" % seat
	panel.set_meta("hakim",is_hakim)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",5)
	panel.add_child(row)
	var avatar := TextureRect.new()
	avatar.texture = preload("res://assets/avatars/human.svg") if (bool(lan_humans[seat]) if lan_mode and lan_humans.size() == 4 else seat == 0) else preload("res://assets/avatars/robot.svg")
	avatar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	avatar.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	avatar.custom_minimum_size = Vector2(30,30)
	var avatar_wrap := Control.new()
	avatar_wrap.custom_minimum_size = Vector2(36,36)
	row.add_child(avatar_wrap)
	avatar_wrap.add_child(avatar)
	avatar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT,Control.PRESET_MODE_KEEP_SIZE,3)
	if is_hakim:
		var crown := TextureRect.new()
		crown.name = "HakimCrown"
		crown.texture = Crown
		crown.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		crown.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		crown.mouse_filter = Control.MOUSE_FILTER_IGNORE
		avatar_wrap.add_child(crown)
		crown.position = Vector2(4,-9)
		crown.size = Vector2(28,19)
		crown.z_index = 2
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation",0)
	row.add_child(col)
	var name_label := _label(_seat_name(seat),15)
	name_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	col.add_child(name_label)
	var count: int = game.hands[seat].size()
	if ace_drawing:
		count = 0
		for i in range(ace_visible):
			if int(ace_sequence[i][0]) == seat:
				count += 1
	var detail := _label("%d کارت" % count,12)
	detail.autowrap_mode = TextServer.AUTOWRAP_OFF
	detail.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	col.add_child(detail)
	_position(panel,pos,dimensions)

func _draw_board() -> void:
	_empty(board)
	collect_nodes = []
	collect_origins = []
	flight_views = []
	var width := maxf(board.size.x,320.0)
	var height := maxf(board.size.y,185.0)
	var portrait := get_viewport_rect().size.y > get_viewport_rect().size.x
	var panel_size := Vector2(clampf(width*0.23,118.0,166.0),48.0)
	var card_w := clampf(minf(minf(width*0.12,(width-2.0*panel_size.x-24.0)/3.2),(height-2.0*panel_size.y-18.0)/2.9),22.0,80.0)
	var card_size := Vector2(card_w,card_w*1.35)
	var dx := minf(width*0.5-panel_size.x*0.5-5.0,maxf(width*0.34,panel_size.x*0.5+card_w*1.6+10.0))
	var dy := minf(height*0.5-panel_size.y*0.5-6.0,maxf(card_size.y+panel_size.y*0.5+10.0,height*0.29 if portrait else 0.0))
	var origins: Array = [Vector2(0.5,0.5+dy/height),Vector2(0.5-dx/width,0.5),Vector2(0.5,0.5-dy/height),Vector2(0.5+dx/width,0.5)]
	for seat in [2,1,3,0]:
		_seat_panel(seat,origins[seat],panel_size)
	var shown: Array = collect_cards if not collect_cards.is_empty() else game.trick
	var side_x := minf(dx-panel_size.x*0.5-card_size.x*0.5-4.0,card_size.x+9.0)
	var vertical_y := minf(dy-panel_size.y*0.5-card_size.y*0.5-4.0,card_size.y*0.62+6.0)
	var positions: Array = [Vector2(0.5,0.5+maxf(0.0,vertical_y)/height),Vector2(0.5-maxf(0.0,side_x)/width,0.5),Vector2(0.5,0.5-maxf(0.0,vertical_y)/height),Vector2(0.5+maxf(0.0,side_x)/width,0.5)]
	if ace_drawing:
		_draw_ace_cards(positions,card_size,Vector2(width,height))
		return
	for entry in shown:
		var seat := int(entry[0])
		var card := Appearance.make_card(int(entry[1]),profile.face_pack,profile.back_index,card_size,false,false,profile.face_alternate)
		_position(card,positions[seat],card_size)
		card.set_meta("table_face",true)
		card.set_meta("played_seat",seat)
		var anchor: Vector2 = positions[seat]
		var finish := anchor*Vector2(width,height)-card_size*0.5
		var id := int(entry[1])
		var source: Vector2 = flight_sources.get(id,origins[seat])
		var start := source*Vector2(width,height)-card_size*0.5
		card.pivot_offset = card_size*0.5
		if not collect_cards.is_empty():
			collect_nodes.append(card)
			collect_origins.append(finish)
		if flight_times.has(id):
			flight_views.append({"node":card,"start":start,"end":finish,"time":int(flight_times[id]),"seat":seat})
	if shown.is_empty():
		var label := _label("میز حکم",16)
		_position(label,Vector2(0.5,0.5),Vector2(130,24))
	_draw_won_stacks(origins,panel_size,Vector2(width,height),portrait)
	_animate_collection()
	_animate_flights()

func _update_trump_card() -> void:
	if shown_trump == game.trump:
		return
	shown_trump = game.trump
	_empty(trump_holder)
	var heading := _label("حکم",20)
	heading.autowrap_mode = TextServer.AUTOWRAP_OFF
	heading.custom_minimum_size.x = 53
	heading.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	trump_holder.add_child(heading)
	if game.trump in range(4):
		var ace := Appearance.make_card(game.trump*13+12,profile.face_pack,profile.back_index,Vector2(57,77),false,false,profile.face_alternate)
		ace.name = "TrumpAce"
		ace.set_meta("trump_card",game.trump*13+12)
		trump_holder.add_child(ace)
	elif game.trump in [Rules.SARAS,Rules.NARAS]:
		var mode := _label("سرس" if game.trump == Rules.SARAS else "نرس",22)
		mode.autowrap_mode = TextServer.AUTOWRAP_OFF
		mode.custom_minimum_size.x = 64
		mode.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mode.add_theme_color_override("font_color",Color("#ffe29b"))
		trump_holder.add_child(mode)
	else:
		trump_holder.add_child(_label("؟",22))

func _sync_trump_dialog() -> void:
	var wanted := game.phase == "choose_trump" and game.hakim == 0 and not ace_drawing
	if not wanted:
		trump_choice_pending = false
		if is_instance_valid(trump_dialog):
			trump_dialog.queue_free()
			trump_dialog = null
		return
	if trump_choice_pending or is_instance_valid(trump_dialog) or (busy and not lan_mode):
		return
	# Plain Panel, not Container: no wrapping/minimum-size feedback loop.
	trump_dialog = Panel.new()
	trump_dialog.name = "TrumpDialog"
	trump_dialog.z_index = 20
	trump_dialog.clip_contents = true
	var frame := Appearance.style(Color("#11251f"),Color("#ffe29b"),16,2)
	frame.shadow_size = 10
	frame.shadow_color = Color("#00000099")
	trump_dialog.add_theme_stylebox_override("panel",frame)
	add_child(trump_dialog)
	trump_dialog.set_anchors_preset(Control.PRESET_TOP_LEFT)
	trump_dialog.size = Vector2(350,204)
	var heading := _label("حاکم، حکم را انتخاب کنید",20)
	heading.autowrap_mode = TextServer.AUTOWRAP_OFF
	heading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	trump_dialog.add_child(heading)
	heading.position = Vector2(10,8)
	heading.size = Vector2(330,37)
	for mode in range(6):
		var caption: String = str(Appearance.SUIT_NAMES[mode]) if mode < 4 else ("سرس" if mode == Rules.SARAS else "نرس")
		var choice := _button(caption,48)
		choice.custom_minimum_size = Vector2(0,0)
		choice.set_meta("contract",mode)
		choice.name = "Contract%d" % mode
		if mode < 4:
			choice.icon = Appearance.SUIT_ICONS[mode]
			choice.expand_icon = true
			choice.add_theme_constant_override("icon_max_width",21)
		trump_dialog.add_child(choice)
		choice.position = Vector2(12+(mode%3)*110,52+floori(mode/3.0)*53)
		choice.size = Vector2(106,48)
		choice.pressed.connect(_choose_contract.bind(mode))
	var note := _label("سرس: آس بزرگ‌تر  •  نرس: ۲ بزرگ‌تر",14)
	note.autowrap_mode = TextServer.AUTOWRAP_OFF
	trump_dialog.add_child(note)
	note.position = Vector2(8,165)
	note.size = Vector2(334,28)
	_center_trump_dialog()

func _center_trump_dialog() -> void:
	if is_instance_valid(trump_dialog):
		var bounds := get_viewport_rect().size
		trump_dialog.size = Vector2(350,204)
		trump_dialog.position = (bounds-trump_dialog.size)*0.5

func _choose_contract(mode: int) -> void:
	if game.phase != "choose_trump" or game.hakim != 0 or busy or trump_choice_pending or ace_drawing:
		return
	trump_choice_pending = true
	if is_instance_valid(trump_dialog):
		trump_dialog.queue_free()
		trump_dialog = null
	_on_trump(mode)

func _refresh() -> void:
	if current_screen != "game" or not is_instance_valid(board):
		return
	_update_trump_card()
	score_label.text = "امتیاز ما %d : %d حریف  •  دورها %d : %d" % [game.scores[0],game.scores[1],game.tricks[0],game.tricks[1]]
	_draw_board()
	_empty(actions)
	_empty(cards)
	_sync_trump_dialog()
	if ace_drawing:
		status_label.text = "آس‌کشی — اولین آس، حاکم" if ace_visible < ace_sequence.size() else "حاکم: "+_seat_name(game.hakim)
		hand_scroll.custom_minimum_size.y = 56
		cards.custom_minimum_size.y = 56
		return
	if game.phase == "choose_trump":
		status_label.text = "انتخاب حکم: " + _seat_name(game.hakim)
	elif game.phase == "play":
		status_label.text = "نوبت: " + _seat_name(game.turn)
		if save_error:
			status_label.text += " — خطای ذخیره"
	else:
		var winner := 0 if game.tricks[0] == 7 else 1
		status_label.text = ("برد شما" if winner == 0 else "برد حریف") + (" — پایان مسابقه" if game.phase == "match_over" else " — پایان دست")
		if not lan_mode or net.mode == "host":
			var button := _button(("پایان اتاق" if lan_mode else "مسابقه جدید") if game.phase == "match_over" else "دست بعدی",38)
			actions.add_child(button)
			button.pressed.connect(_on_next)
		else:
			status_label.text += " — منتظر میزبان"
	if _collection_locked():
		status_label.text = ("دور برای تیم شما" if collect_team == 0 else "دور برای تیم حریف" if collect_team == 1 else "دور پایان یافت") + " — جمع کردن کارت‌ها"
		for child in actions.get_children():
			if child is Button:
				child.disabled = true
	elif game.phase in ["play","round_over","match_over"]:
		var history_button := _button("کارت‌های بازی‌شده",34)
		actions.add_child(history_button)
		history_button.pressed.connect(_show_history)
	var viewport_size := get_viewport_rect().size
	var portrait := viewport_size.y > viewport_size.x
	var available := maxf(220.0,viewport_size.x-root.offset_left+root.offset_right-28.0)
	var count: int = game.hands[0].size()
	var cw := clampf(available/(1.0+maxi(0,count-1)*0.43),44.0,112.0 if portrait else 72.0)
	var ch := cw*1.35
	var step := minf(cw*0.52,maxf(0.0,(available-cw)/maxi(1,count-1)))
	var fan_width := cw+maxi(0,count-1)*step
	var start_x := (available+28.0-fan_width)*0.5
	var lift := 14.0 if portrait else 10.0
	var curve := 15.0 if portrait else 9.0
	hand_scroll.custom_minimum_size.y = ch+lift+curve+22.0
	cards.custom_minimum_size.y = hand_scroll.custom_minimum_size.y
	var legal := game.legal_cards(0)
	for index in range(count):
		var card := int(game.hands[0][index])
		var enabled := not busy and not _collection_locked() and legal.has(card)
		var button := Appearance.make_card(card,profile.face_pack,profile.back_index,Vector2(cw,ch),enabled,false,profile.face_alternate)
		var t := 0.0 if count <= 1 else 2.0*index/(count-1)-1.0
		if game.phase == "play" and game.turn == 0 and not legal.has(card):
			button.modulate = Color(0.69,0.69,0.69,0.92)
		cards.add_child(button)
		button.size = Vector2(cw,ch)
		button.position = Vector2(start_x+index*step,8.0+lift+curve*t*t-(lift if enabled else 0.0))
		button.pivot_offset = Vector2(cw*0.5,ch*0.85)
		button.rotation = t*0.12
		button.set_meta("hand_card",card)
		button.set_meta("raised_legal",enabled)
		button.pressed.connect(_on_card.bind(card))
		if enabled:
			var glow := Panel.new()
			glow.name = "LegalGlow"
			glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var edge := Appearance.style(Color.TRANSPARENT,Color("#ffe27d"),7,3)
			edge.shadow_color = Color("#ffd55f99")
			edge.shadow_size = 5
			glow.add_theme_stylebox_override("panel",edge)
			button.clip_contents = false
			button.add_child(glow)
			glow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		if deal_pending:
			var alpha := button.modulate.a
			button.modulate.a = 0.0
			button.scale = Vector2(0.92,0.92)
			var animation := button.create_tween().set_parallel(true)
			var stagger := minf(0.34,index*0.024)
			animation.tween_property(button,"modulate:a",alpha,0.30).set_delay(stagger).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
			animation.tween_property(button,"scale",Vector2.ONE,0.36).set_delay(stagger).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	deal_pending = false
	if game.phase == "match_over" and not _collection_locked() and not end_ad_attempted:
		end_ad_attempted = true
		_request_end_ad.call_deferred()

func _begin_ace_draw(sequence: Array, elapsed: float = 0.0) -> void:
	ace_sequence = sequence.duplicate(true)
	ace_drawing = not ace_sequence.is_empty()
	ace_started = Time.get_ticks_msec()/1000.0-maxf(0.0,elapsed)
	ace_visible = mini(ace_sequence.size(),floori(maxf(0.0,elapsed)/Motion.ACE_STEP)+1) if ace_drawing else 0

func _draw_ace_cards(positions: Array, card_size: Vector2, dimensions: Vector2) -> void:
	var latest: Dictionary = {}
	for i in range(ace_visible):
		var entry: Array = ace_sequence[i]
		latest[int(entry[0])] = int(entry[1])
	for seat in latest.keys():
		var id: int = latest[seat]
		var face := Appearance.make_card(id,profile.face_pack,profile.back_index,card_size,false,false,profile.face_alternate)
		face.set_meta("ace_draw_face",true)
		_position(face,positions[int(seat)],card_size)
		if ace_visible > 0 and int(ace_sequence[ace_visible-1][1]) == id:
			var dest: Vector2 = positions[int(seat)]*dimensions-card_size*0.5
			face.position = dimensions*0.5-card_size*0.5
			var tween := face.create_tween()
			tween.tween_property(face,"position",dest,Motion.ACE_STEP*0.8).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		if Rules.rank_of(id) == 12:
			var edge := Panel.new()
			edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var style := Appearance.style(Color.TRANSPARENT,Color("#ffe27d"),7,3)
			style.shadow_size = 5
			style.shadow_color = Color("#ffd55f99")
			edge.add_theme_stylebox_override("panel",style)
			face.clip_contents = false
			face.add_child(edge)
			edge.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _tick_ace_draw() -> void:
	if not ace_drawing or current_screen != "game":
		return
	var elapsed := Time.get_ticks_msec()/1000.0-ace_started
	var shown := mini(ace_sequence.size(),floori(elapsed/Motion.ACE_STEP)+1)
	if shown != ace_visible:
		ace_visible = shown
		_play_sound("contact1")
		_draw_board()
		status_label.text = "حاکم: "+_seat_name(game.hakim) if ace_visible == ace_sequence.size() else "آس‌کشی — اولین آس، حاکم"
	if not lan_mode and elapsed >= Motion.ace_duration(ace_sequence.size()):
		ace_drawing = false
		ace_sequence = []
		deal_pending = true
		_play_sound("shuffle")
		_refresh()
		_advance()

func _show_cut_effect(seat: int, kind: int) -> void:
	if current_screen != "game" or not is_instance_valid(board):
		return
	for node in board.get_children():
		if node is Control and int(node.get_meta("played_seat",-1)) == seat:
			var burst := CutBurst.new()
			burst.overcut = kind == 2
			add_child(burst)
			burst.position = node.get_global_rect().get_center()-global_position
			return

func _request_end_ad() -> void:
	if current_screen == "game" and game.phase == "match_over":
		if Store.STORE in ["myket","bazaar"]:
			profile.review_match(Store.STORE)
			profile.write_profile()
		ads.begin_interstitial()

func _on_trump(s: int) -> void:
	if lan_mode:
		if not net.request("trump",s):
			trump_choice_pending = false
			_refresh.call_deferred()
		return
	if not busy and game.choose_trump(0,s):
		deal_pending = true
		_save_match()
		_play_sound("shuffleandbridge")
		_advance()

func _apply_card(seat: int, card: int) -> bool:
	var cut := Rules.cut_event(game.trick,card,game.trump)
	var broken := Rules.winning_seat(game.trick,game.trump) if cut > 0 else -1
	var old_phase := game.phase
	var old_hakim := game.hakim
	var old_history := game.history.size()
	if not game.play_card(seat,card):
		return false
	animated_card = card
	_start_flight(card)
	if cut > 0:
		_show_cut_effect.call_deferred(broken,cut)
	if game.history.size() > old_history:
		_begin_collection(game.history.back())
	_play_sound("contact1" if (game.history.size()+game.trick.size())%2 == 0 else "contact2")
	if old_phase == "play" and game.phase in ["round_over","match_over"]:
		profile.rounds += 1
		if game.tricks[0] == 7 and game.tricks[1] == 0:
			if old_hakim % 2 == 0:
				profile.kots += 1
			else:
				profile.hakim_kots += 1
		if game.phase == "match_over":
			if game.scores[0] >= game.target:
				profile.wins += 1
			else:
				profile.losses += 1
			_play_sound("finish")
	_save_match()
	return true

func _on_card(card: int) -> void:
	if ace_drawing or _collection_locked() or busy or not game.legal_cards(0).has(card):
		return
	_capture_hand_origin(card)
	if lan_mode:
		net.request("card",card)
		return
	if not busy and _apply_card(0,card):
		_advance()

func _on_next() -> void:
	if _collection_locked():
		return
	if game.phase == "match_over":
		ads.cancel_interstitial()
	if lan_mode:
		if game.phase == "match_over":
			_exit_lan()
		else:
			net.next_round()
		return
	if game.phase == "match_over":
		_show_new()
	elif game.phase == "round_over":
		game.start_round()
		animated_card = -1
		deal_pending = true
		_save_match()
		_play_sound("shuffle")
		_advance()

func _advance() -> void:
	if ace_drawing or busy or current_screen != "game":
		return
	var token := generation
	busy = true
	_refresh()
	while current_screen == "game" and token == generation:
		while _collection_locked() and token == generation:
			await get_tree().create_timer(0.05).timeout
		if token != generation:
			return
		var delay: float = [0.82,0.53,0.32][profile.speed]
		if game.phase == "choose_trump" and game.hakim != 0:
			await get_tree().create_timer(delay).timeout
			if token != generation:
				return
			game.choose_trump(game.hakim,ai.choose_trump(game.hands[game.hakim]))
			deal_pending = true
			_save_match()
		elif game.phase == "play" and game.turn != 0:
			await get_tree().create_timer(delay).timeout
			if token != generation:
				return
			var seat := game.turn
			var card := ai.choose_card(game.observation(seat),difficulty)
			if not _apply_card(seat,card):
				push_error("AI move failed")
				break
		else:
			break
		_refresh()
	if token == generation:
		await get_tree().create_timer(0.34 if profile.speed == 0 else 0.24 if profile.speed == 1 else 0.13).timeout
		if token != generation:
			return
		busy = false
		_refresh()

func _play_sound(key: String) -> void:
	if not profile.sound or profile.sound_volume == 0:
		return
	if not sound_cache.has(key):
		var path := "res://assets/sounds/%s.wav" % key
		if ResourceLoader.exists(path):
			sound_cache[key] = load(path)
		else:
			# Short original synthesized fallback, no third-party sample.
			var stream := AudioStreamWAV.new()
			stream.format = AudioStreamWAV.FORMAT_16_BITS
			stream.mix_rate = 22050
			var duration := 0.30 if key in ["shuffle","shuffleandbridge","finish"] else 0.10
			var samples := int(duration*stream.mix_rate)
			var bytes := PackedByteArray()
			bytes.resize(samples*2)
			for i in range(samples):
				var t := float(i)/stream.mix_rate
				var env := pow(1.0-float(i)/samples,2.0)
				var wave := sin(TAU*(620.0 if key == "finish" else 140.0)*t)*0.45 + randf_range(-0.65,0.65)
				bytes.encode_s16(i*2,int(clampf(wave*env,-1.0,1.0)*6200))
			stream.data = bytes
			sound_cache[key] = stream
	audio.stream = sound_cache[key]
	audio.volume_db = linear_to_db(maxf(0.001,float(profile.sound_volume)/100.0))-8.0
	audio.play()

func _seat_name(seat: int) -> String:
	if lan_mode and lan_names.size() == 4:
		return "شما" if seat == 0 else str(lan_names[seat])
	return str(NAMES[seat])

func _enter_lan() -> void:
	_reset_collection()
	end_ad_attempted = false
	generation += 1
	busy = false
	lan_mode = true
	lan_revision = -1
	net.stop()
	net.start_discovery()
	_show_lan()

func _exit_lan() -> void:
	ads.cancel_interstitial()
	gate_action = Callable()
	_close_gate_dialog()
	lan_mode = false
	net.stop()
	lan_revision = -1
	_show_menu()

func _show_lan() -> void:
	current_screen = "lan"
	_clear()
	root.add_child(_label("بازی چندنفره محلی",29))
	var col := _center_menu()
	col.add_child(_label("همه گوشی‌ها را به یک Wi-Fi یا هات‌اسپات متصل کنید.",17))
	_section(col,"اتصال محلی")
	if not net.status.is_empty():
		col.add_child(_label(net.status,18))
	if net.mode == "idle" or net.mode == "lost":
		var name_field := LineEdit.new()
		name_field.placeholder_text = "نام بازیکن"
		name_field.text = lan_name
		name_field.max_length = 24
		name_field.custom_minimum_size.y = 42
		col.add_child(name_field)
		name_field.text_changed.connect(func(value): lan_name = value)
		_select(col,"سطح ربات‌های میزبان",DIFFICULTIES,profile.difficulty,func(i): profile.difficulty = i; profile.write_profile())
		_menu_button(col,"ساخت اتاق (۱ تا ۴ بازیکن)",_host_lan)
		_section(col,"پیوستن به اتاق")
		_select(col,"جایگاه شما",["تصادفی","حریف چپ میزبان","یار میزبان","حریف راست میزبان"],maxi(lan_seat,0),func(i): lan_seat = -1 if i == 0 else i)
		var ip_field := LineEdit.new()
		ip_field.placeholder_text = "IP میزبان، مانند 192.168.43.1"
		ip_field.text = lan_ip
		ip_field.custom_minimum_size.y = 42
		col.add_child(ip_field)
		ip_field.text_changed.connect(func(value): lan_ip = value)
		_menu_button(col,"اتصال با IP",func(): _join_lan(lan_ip.strip_edges()))
		if net.mode == "lost" and not net.token.is_empty():
			_menu_button(col,"اتصال مجدد به جایگاه قبلی",func(): net.reconnect())
		for ip in net.rooms.keys():
			var found_ip: String = str(ip)
			_menu_button(col,"اتاق %s (%s)" % [net.rooms[ip]["name"],found_ip],_join_lan.bind(found_ip))
		if net.rooms.is_empty():
			col.add_child(_label("جستجوی اتاق‌ها... در صورت پیدا نشدن، IP را دستی وارد کنید.",15))
	else:
		if net.mode == "host":
			var addresses: Array = []
			for ip in IP.get_local_addresses():
				if ip.is_valid_ip_address() and not ip.contains(":") and not ip.begins_with("127."):
					addresses.append(ip)
			col.add_child(_label("IP میزبان: "+", ".join(addresses),17))
		var labels: Array = net.lobby.get("names",[])
		var connected: Array = net.lobby.get("connected",[])
		for i in range(labels.size()):
			var team := "تیم میزبان" if i%2 == 0 else "تیم حریف"
			col.add_child(_label("%d • %s — %s%s" % [i+1,labels[i],team," (متصل)" if connected[i] else ""],18))
		if net.mode == "host":
			col.add_child(_label("جایگاه‌های خالی با ربات پر می‌شوند.",17))
			_menu_button(col,"شروع مسابقه",func(): net.start_match())
		else:
			col.add_child(_label("منتظر شروع مسابقه توسط میزبان",17))
	_menu_button(root,"بازگشت / قطع اتصال",_exit_lan)

func _host_lan() -> void:
	_gate(_host_after_gate)

func _host_after_gate() -> void:
	net.difficulty = profile.difficulty
	net.speed = profile.speed
	net.target = profile.target
	net.kot = profile.kot
	net.hakim_kot = profile.hakim_kot
	net.host(lan_name)

func _join_lan(ip: String) -> void:
	if not ip.is_valid_ip_address():
		net.status = "نشانی IP معتبر وارد کنید."
		_show_lan()
		return
	lan_ip = ip
	_gate(func(): net.join(ip,lan_name,lan_seat))

func _lan_changed() -> void:
	if ads.pending or is_instance_valid(gate_dialog):
		return
	if not lan_mode:
		return
	if net.mode == "lost" or net.mode == "idle":
		lan_revision = -1
		net.start_discovery()
		_show_lan()
		return
	if net.started and not net.view.is_empty():
		var data: Dictionary = net.view
		var rev: int = data.get("revision",-1)
		if current_screen == "game" and rev == lan_revision:
			return
		var was_game := current_screen == "game"
		var old_count: int = game.hands[0].size()
		var old_history: int = game.history.size() if was_game else 0
		var old_seen: Array = game.trick.duplicate(true)
		if old_seen.is_empty() and not game.history.is_empty():
			old_seen = game.history.back().duplicate(true)
		game = Rules.new()
		game.hands[0] = data["hand"].duplicate()
		for s in range(1,4):
			game.hands[s].resize(int(data["counts"][s]))
			game.hands[s].fill(-1)
		for key in ["trick","history","tricks","scores","hakim","turn","trump","phase","target"]:
			game.set(key,data[key])
		game.kot_points = data["kot"]
		game.hakim_kot_points = data["hakim_kot"]
		lan_names = data["names"].duplicate()
		lan_humans = data["humans"].duplicate()
		lan_revision = rev
		lan_collect_locked = bool(data.get("collecting",false))
		var draw_active := bool(data.get("drawing",false))
		var draw_finished := ace_drawing and not draw_active
		if draw_active and not ace_drawing:
			var seq: Array = data.get("ace_draw",[])
			_begin_ace_draw(seq,Motion.ace_duration(seq.size())-float(data.get("draw_remaining",0.0)))
		elif not draw_active and ace_drawing:
			ace_drawing = false
			ace_sequence = []
			deal_pending = true
		if was_game and game.history.size() > old_history and lan_collect_locked:
			_begin_collection(game.history.back())
		elif game.history.is_empty() and (old_history > 0 or not was_game):
			_reset_collection()
		deal_pending = draw_finished or not was_game or game.hands[0].size() > old_count
		var new_seen: Array = collect_cards if not collect_cards.is_empty() else game.trick
		animated_card = -1
		if was_game and not new_seen.is_empty() and new_seen != old_seen:
			animated_card = int(new_seen.back()[1])
			_start_flight(animated_card)
			var previous: Array = new_seen.slice(0,new_seen.size()-1)
			var cut := Rules.cut_event(previous,animated_card,game.trump)
			if cut > 0:
				_show_cut_effect.call_deferred(Rules.winning_seat(previous,game.trump),cut)
			_play_sound("contact1")
		if was_game:
			_refresh()
		else:
			_show_game()
		return
	_show_lan()

func _process(delta: float) -> void:
	_tick_ace_draw()
	if not collect_cards.is_empty():
		if current_screen != "game":
			_reset_collection()
		elif _collection_progress() >= 1.0:
			collect_cards = []
			collect_team = -1
			collect_nodes = []
			collect_origins = []
			flight_times.clear()
			flight_sources.clear()
			flight_views = []
			animated_card = -1
			_refresh()
		else:
			_animate_collection()
	_animate_flights()
	safe_poll += delta
	if safe_poll >= 0.35:
		safe_poll = 0.0
		_reserve_banner()

func _reserve_banner() -> void:
	if not is_instance_valid(root):
		return
	var vp := get_viewport_rect().size
	var window_size := Vector2(get_window().size)
	var factor := Vector2(vp.x/maxf(1.0,window_size.x),vp.y/maxf(1.0,window_size.y))
	var inset := Vector4(12,12,12,12)
	if OS.get_name() == "Android":
		var safe := DisplayServer.get_display_safe_area()
		var screen_size := Vector2(DisplayServer.screen_get_size())
		if safe.size.x > 0 and safe.size.y > 0 and screen_size.x > 0 and screen_size.y > 0:
			var physical_to_view := Vector2(vp.x/screen_size.x,vp.y/screen_size.y)
			inset.x += maxf(0.0,safe.position.x*physical_to_view.x)
			inset.y += maxf(0.0,safe.position.y*physical_to_view.y)
			inset.z += maxf(0.0,(screen_size.x-safe.end.x)*physical_to_view.x)
			inset.w += maxf(0.0,(screen_size.y-safe.end.y)*physical_to_view.y)
		# Protect navigation overlays even when OEMs report an edge-to-edge safe rectangle.
		inset.y = maxf(inset.y,30.0)
		inset.w = maxf(inset.w,30.0)
	inset.w += ads.banner_height()*factor.y
	if inset != last_safe or root.offset_bottom != -inset.w:
		last_safe = inset
		root.offset_left = inset.x
		root.offset_top = inset.y
		root.offset_right = -inset.z
		root.offset_bottom = -inset.w
		_size_menu.call_deferred()

func _gate(action: Callable) -> void:
	if ads.pending or is_instance_valid(gate_dialog):
		return
	gate_action = action
	if not ads.available():
		ads.begin_gate()
		return
	gate_dialog = ConfirmationDialog.new()
	gate_dialog.title = "ورود به بازی محلی"
	gate_dialog.dialog_text = "برای ورود، ویدئوی تبلیغاتی را تماشا کنید. اگر تبلیغ در دسترس نباشد، ورود آزاد است. می‌توانید به منو برگردید."
	gate_dialog.ok_button_text = "تماشای ویدئو و ادامه"
	gate_dialog.cancel_button_text = "انصراف"
	add_child(gate_dialog)
	gate_dialog.confirmed.connect(func(): _close_gate_dialog(); ads.begin_gate())
	gate_dialog.canceled.connect(func(): _close_gate_dialog(); gate_action = Callable())
	gate_dialog.popup_centered()

func _close_gate_dialog() -> void:
	if is_instance_valid(gate_dialog):
		gate_dialog.queue_free()
	gate_dialog = null

func _gate_finished(allowed: bool, result: String) -> void:
	if theme_request >= 0:
		var requested := theme_request
		theme_request = -1
		if result == "rewarded":
			profile.unlock_theme(requested)
			profile.theme_index = requested
			profile.write_profile()
			theme_status = "تم باز و اعمال شد."
		else:
			theme_status = "ویدئو کامل نشد." if result == "closed_early" else "ویدئو در دسترس نیست؛ بعداً دوباره تلاش کنید."
		if current_screen == "settings":
			_show_settings.call_deferred()
		return
	if not lan_mode or current_screen != "lan":
		gate_action = Callable()
		return
	if allowed:
		var action := gate_action
		gate_action = Callable()
		if action.is_valid():
			action.call()
	elif result == "closed_early":
		net.status = "ویدئو کامل نشد. برای ورود دوباره درخواست دهید."
		gate_action = Callable()
		_show_lan()

func _store_url() -> String:
	return "https://myket.ir/app/ir.rezagooner.hokm" if Store.STORE == "myket" else "https://cafebazaar.ir/app/ir.rezagooner.hokm"

func _open_store() -> void:
	if Store.STORE not in ["myket","bazaar"]:
		return
	if OS.shell_open(_store_url()) == OK:
		if not bool(profile.review_record(Store.STORE).get("done",false)):
			review_awaiting_return = true

func _close_review() -> void:
	if is_instance_valid(review_dialog):
		review_dialog.queue_free()
	review_dialog = null

func _maybe_review() -> void:
	if current_screen != "menu" or is_instance_valid(review_dialog) or ads.pending or ads.interstitial_pending or Store.STORE not in ["myket","bazaar"]:
		return
	if review_awaiting_return:
		review_awaiting_return = false
		_show_review_confirmation()
		return
	if review_prompted_session or not profile.review_due(Store.STORE,int(Time.get_unix_time_from_system())):
		return
	review_prompted_session = true
	profile.review_defer(Store.STORE,int(Time.get_unix_time_from_system()))
	profile.write_profile()
	review_dialog = ConfirmationDialog.new()
	review_dialog.title = "نظر شما"
	var market := "مایکت" if Store.STORE == "myket" else "کافه‌بازار"
	review_dialog.dialog_text = "با ثبت نظر در "+market+" به بهبود بازی حکم کمک کنید. ثبت نظر کاملاً اختیاری است."
	review_dialog.ok_button_text = "ثبت نظر"
	review_dialog.cancel_button_text = "بعداً"
	review_dialog.add_button("قبلاً نظر داده‌ام",true,"done")
	review_dialog.add_button("دیگر نپرس",true,"stop")
	add_child(review_dialog)
	review_dialog.confirmed.connect(func(): _close_review(); _open_store())
	review_dialog.canceled.connect(_close_review)
	review_dialog.custom_action.connect(func(action): 
		if action in ["done","stop"]:
			profile.review_confirm(Store.STORE)
			profile.write_profile()
			_close_review())
	review_dialog.popup_centered(Vector2i(430,220))

func _show_review_confirmation() -> void:
	review_dialog = ConfirmationDialog.new()
	review_dialog.title = "ثبت نظر"
	review_dialog.dialog_text = "آیا نظر خود را در فروشگاه ثبت کردید؟"
	review_dialog.ok_button_text = "بله، ثبت کردم"
	review_dialog.cancel_button_text = "هنوز نه"
	add_child(review_dialog)
	review_dialog.confirmed.connect(func(): profile.review_confirm(Store.STORE); profile.write_profile(); _close_review())
	review_dialog.canceled.connect(_close_review)
	review_dialog.popup_centered(Vector2i(370,170))

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_IN and review_awaiting_return:
		_maybe_review.call_deferred()

# Each marker represents exactly one completed trick, not a real card.
# Both offline rules and LAN snapshots use the local player's team at index zero.
static func stack_seat(team: int) -> int:
	return 0 if team == 0 else 3

func _draw_won_stacks(origins: Array, panel_size: Vector2, dimensions: Vector2, portrait: bool) -> void:
	var w := dimensions.x
	var h := dimensions.y
	var marker_w := clampf(w*0.042,20.0,30.0)
	var marker_h := marker_w*1.35
	var gap := marker_w*0.38
	for team in range(2):
		var count := clampi(int(game.tricks[team])-(1 if team == collect_team and not collect_cards.is_empty() else 0),0,7)
		var seat := stack_seat(team)
		var center: Vector2 = origins[seat]*dimensions
		var stack_width := marker_w+6.0*gap+25.0
		var pos := center
		if seat == 0:
			pos.x -= panel_size.x*0.5+stack_width*0.5+8.0
		else:
			pos.y += panel_size.y*0.5+marker_h*0.5+10.0
		pos.x = clampf(pos.x,stack_width*0.5+4.0,maxf(stack_width*0.5+4.0,w-stack_width*0.5-4.0))
		pos.y = clampf(pos.y,marker_h*0.5+4.0,maxf(marker_h*0.5+4.0,h-marker_h*0.5-4.0))
		var group := Control.new()
		group.name = "WonTricksLocal" if team == 0 else "WonTricksOpponent"
		group.mouse_filter = Control.MOUSE_FILTER_IGNORE
		group.set_meta("seat",seat)
		group.set_meta("count",count)
		_position(group,pos/dimensions,Vector2(stack_width,marker_h+2.0))
		if team == collect_team:
			collect_destination = pos-Vector2(stack_width*0.5-marker_w*0.5-minf(count,6)*gap,0)
		for i in range(count):
			var back := Appearance.make_card(0,profile.face_pack,profile.back_index,Vector2(marker_w,marker_h),false,true)
			back.mouse_filter = Control.MOUSE_FILTER_IGNORE
			back.tooltip_text = ""
			back.set_meta("won_marker",true)
			group.add_child(back)
			back.position = Vector2(i*gap,0)
			back.size = Vector2(marker_w,marker_h)
		var label := _label(str(count),15)
		label.autowrap_mode = TextServer.AUTOWRAP_OFF
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.position = Vector2(stack_width-23.0,0)
		label.size = Vector2(23.0,marker_h)
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		group.add_child(label)

func _reset_collection() -> void:
	flight_times.clear()
	flight_sources.clear()
	flight_views = []
	collect_cards = []
	collect_team = -1
	collect_nodes = []
	collect_origins = []
	lan_collect_locked = false

func _collection_locked() -> bool:
	return not collect_cards.is_empty() or (lan_mode and lan_collect_locked)

func _begin_collection(group: Array) -> void:
	if group.size() != 4:
		return
	collect_cards = group.duplicate(true)
	collect_team = Rules.winning_seat(group,game.trump)%2
	collect_duration = Motion.LAN_COLLECTION if lan_mode else Motion.collect_duration(profile.speed)
	collect_started = Time.get_ticks_msec()
	animated_card = -1
	_play_sound("cut")

func _collection_progress() -> float:
	return clampf((Time.get_ticks_msec()-collect_started)/(1000.0*collect_duration),0.0,1.0)

func _animate_collection() -> void:
	if collect_cards.is_empty():
		return
	var progress := _collection_progress()
	# Hold the last played card on the table, then collect with a small stagger.
	for i in range(collect_nodes.size()):
		var card = collect_nodes[i]
		if not is_instance_valid(card):
			continue
		var origin: Vector2 = collect_origins[i]
		var delay := 0.43+0.035*i
		var local := clampf((progress-delay)/(0.96-delay),0.0,1.0)
		var t := Motion.glide(local)
		card.position = Motion.arc(origin,collect_destination-card.size*0.5,local,13.0)
		card.modulate.a = 1.0-Motion.glide(clampf((local-0.72)/0.28,0.0,1.0))
		card.scale = Vector2.ONE.lerp(Vector2(0.53,0.53),t)
		card.rotation = (0.055 if i%2 == 0 else -0.055)*sin(PI*t)
		card.pivot_offset = card.size*0.5

func _capture_hand_origin(id: int) -> void:
	if not is_instance_valid(cards) or not is_instance_valid(board):
		return
	for child in cards.get_children():
		if child is Control and int(child.get_meta("hand_card",-1)) == id:
			var pos: Vector2 = child.get_global_rect().get_center()-board.get_global_rect().position
			var bounds := board.size
			if bounds.x > 0.0 and bounds.y > 0.0:
				flight_sources[id] = pos/bounds
			return

func _start_flight(id: int) -> void:
	flight_times[id] = Time.get_ticks_msec()

func _animate_flights() -> void:
	if flight_views.is_empty():
		return
	var duration := Motion.play_duration(1 if lan_mode else profile.speed)
	var now := Time.get_ticks_msec()
	for entry in flight_views:
		var card = entry["node"]
		if not is_instance_valid(card):
			continue
		var t := clampf((now-int(entry["time"]))/(1000.0*duration),0.0,1.0)
		if t >= 1.0:
			# Collection owns the transform after a flight has landed.
			if collect_cards.is_empty():
				card.position = entry["end"]
				card.scale = Vector2.ONE
				card.rotation = 0.0
				card.modulate.a = 1.0
			continue
		if not collect_cards.is_empty() and _collection_progress() >= 0.43:
			continue
		var s := Motion.glide(t)
		card.position = Motion.arc(entry["start"],entry["end"],t,12.0)
		card.scale = Vector2.ONE*lerpf(0.88,1.0,s)
		card.rotation = sin(PI*s)*(0.07 if int(entry["seat"])%2 == 0 else -0.07)
		card.modulate.a = lerpf(0.65,1.0,s)

func _show_tutorial() -> void:
	current_screen = "tutorial"
	_clear()
	root.add_child(_label("آموزش حکم",28))
	var col := _center_menu()
	for pair in [
		["۱. تیم‌ها","چهار بازیکن در دو تیم دونفره؛ بازیکن روبه‌روی شما یار شماست."],
		["۲. انتخاب حاکم","در شروع مسابقه، آس‌کشی حاکم را مشخص می‌کند. پس از پنج کارت اولیه، حاکم خال حکم را انتخاب می‌کند."],
		["حالت‌های سرس و نرس","سرس: بدون حکم، آس قوی‌ترین. نرس: بدون حکم، ۲ قوی‌ترین و ترتیب ارزش معکوس. در هر دو، پیروی از خال شروع الزامی است و برش وجود ندارد."],
		["۳. پخش کارت","پس از انتخاب حکم، کارت‌های باقی‌مانده در دو نوبت چهارتایی پخش می‌شوند."],
		["۴. بازی هر دور","اگر خال شروع را دارید باید از همان خال بازی کنید. اگر ندارید، هر کارت مجاز است. بالاترین حکم یا بالاترین کارت خال شروع برنده است."],
		["۵. شمارش دورها","هر چهار کارت یک دور است؛ کارت‌ها جمع می‌شوند و یک کارت پشت‌رو به پشته تیم برنده اضافه می‌شود. تیمی که هفت دور بگیرد دست را می‌برد."],
		["۶. امتیاز","برد عادی یک امتیاز، کوت و حاکم‌کوت طبق تنظیمات بازی است. اگر تیم حاکم ببرد حاکم باقی می‌ماند؛ در غیر این صورت نوبت حاکم عوض می‌شود."],
		["۷. پایان مسابقه","اولین تیمی که به امتیاز هدف برسد برنده مسابقه است. پیش‌فرض هفت امتیاز است."]
	]:
		_section(col,pair[0])
		var explanation := _label(pair[1],16)
		explanation.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		col.add_child(explanation)
	_menu_button(root,"بازگشت",_show_menu)

func _show_history() -> void:
	if current_screen != "game":
		return
	var dialog := AcceptDialog.new()
	dialog.title = "کارت‌های بازی‌شده"
	dialog.ok_button_text = "بستن"
	var lines: PackedStringArray = []
	for i in range(game.history.size()):
		var group: Array = game.history[i]
		var values: PackedStringArray = []
		for entry in group:
			var c := int(entry[1])
			values.append("%s: %s %s" % [_seat_name(int(entry[0])),Rules.RANKS[Rules.rank_of(c)],Appearance.SUIT_NAMES[Rules.suit(c)]])
		lines.append("دور %d — %s" % [i+1," | ".join(values)])
		if group.size() == 4:
			lines.append("برنده: "+_seat_name(Rules.winning_seat(group,game.trump)))
	if not game.trick.is_empty():
		var values: PackedStringArray = []
		for entry in game.trick:
			var c := int(entry[1])
			values.append("%s: %s %s" % [_seat_name(int(entry[0])),Rules.RANKS[Rules.rank_of(c)],Appearance.SUIT_NAMES[Rules.suit(c)]])
		lines.append("دور جاری — "+" | ".join(values))
	if lines.is_empty():
		lines.append("هنوز کارتی بازی نشده است.")
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(minf(440.0,get_viewport_rect().size.x*0.76),minf(310.0,get_viewport_rect().size.y*0.56))
	dialog.add_child(scroll)
	var content := _label("\n\n".join(lines),15)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	scroll.add_child(content)
	add_child(dialog)
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered()

func _show_privacy_details() -> void:
	current_screen = "privacy_details"
	_clear()
	root.add_child(_label("سیاست حریم خصوصی",28))
	var col := _center_menu()
	for paragraph in [
		"اطلاعات تنظیمات، آمار، یادآوری نظر و ذخیره مسابقه تک‌نفره در حافظه دستگاه نگهداری می‌شوند.",
		"در شبکه محلی، نام انتخابی، نشانی شبکه و داده‌های لازم برای اجرای بازی میان دستگاه‌های اتاق رد و بدل می‌شوند. از شبکه مورد اعتماد استفاده کنید.",
		"نسخه دارای تبلیغات از SDK تپسل پلاس استفاده می‌کند. برای دریافت تبلیغات ممکن است سرویس تبلیغاتی داده‌های دستگاه و اتصال را طبق سیاست خود پردازش کند. بازی تک‌نفره بدون اینترنت قابل انجام است.",
		"ثبت نظر اختیاری است و در فروشگاه انجام می‌شود. بازی به متن یا نتیجه نظر ثبت‌شده دسترسی ندارد.",
		"پاک کردن داده‌های برنامه از تنظیمات اندروید، اطلاعات محلی را حذف می‌کند."
	]:
		col.add_child(_label(paragraph,16))
	_menu_button(root,"بازگشت",_show_about)

func _show_about() -> void:
	current_screen = "about"
	_clear()
	root.add_child(_label("درباره حکم",30))
	var col := _center_menu()
	col.add_child(_logo(94))
	col.add_child(_label("ساخته شده توسط رضا اسدی",19))
	_section(col,"حریم خصوصی")
	for paragraph in [
		"تنظیمات، آمار و بازی ذخیره‌شده تک‌نفره در حافظه محلی دستگاه نگهداری می‌شوند.",
		"بازی چندنفره از شبکه محلی و نشانی IP میزبان استفاده می‌کند. نام انتخابی و وضعیت بازی برای بازیکنان همان اتاق ارسال می‌شود. از شبکه مورد اعتماد استفاده کنید.",
		"پاک کردن داده‌های برنامه از تنظیمات اندروید، آمار و تنظیمات ذخیره‌شده محلی را حذف می‌کند."
	]:
		col.add_child(_label(paragraph,16))
	_menu_button(col,"سیاست کامل حریم خصوصی",_show_privacy_details)
	_menu_button(root,"بازگشت",_show_menu)
