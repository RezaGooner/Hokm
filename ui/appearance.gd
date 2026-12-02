extends RefCounted

const Rules = preload("res://core/hokm_rules.gd")
const SUIT_NAMES = ["پیک","دل","خشت","گشنیز"]
const SUIT_ICONS = [preload("res://assets/suits/spade.svg"),preload("res://assets/suits/heart.svg"),preload("res://assets/suits/diamond.svg"),preload("res://assets/suits/club.svg")]
const NAMES = ["کلاسیک", "لوکس", "نئون", "چوبی", "فرش ایرانی"]
const COLORS = [
	["#091d18", "#15533c", "#bfa46b"],
	["#101014", "#27282e", "#d9b35f"],
	["#11112b", "#202450", "#5deaff"],
	["#27150e", "#704329", "#e7b888"],
	["#20192d", "#742d3b", "#e1c47b"]
]
const FACE_COLORS = ["#fffaf0", "#ffffff", "#eee9d9", "#f7e6bf", "#e4f1f9", "#f4e9f9"]
const BACK_COLORS = ["#274f83", "#923342", "#3c7052", "#504184", "#b17832", "#303746", "#156e80", "#a24a63", "#6a391e", "#744f90", "#17483f", "#222c66"]
const FACE_PACKS = [0,1,2,3,5]
const BACK_PACKS = [0,1,2,4,8,9]
const BACK_IDS = ["pack1_01","pack1_02","pack2_01","pack2_02","pack2_03","pack2_04","pack2_05","pack2_06","pack4_01","pack4_02","pack4_03","pack4_04"]

static func normalize_face(index: int) -> int:
	return index if index in FACE_PACKS else 0

static func normalize_back(index: int) -> int:
	return index if index in BACK_PACKS else 0

static func palette(index: int) -> Array:
	var row: Array = COLORS[clampi(index, 0, 4)]
	return [Color(row[0]), Color(row[1]), Color(row[2])]

static func style(fill: Color, edge: Color, radius: int = 12, border: int = 1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fill
	s.border_color = edge
	s.set_border_width_all(border)
	s.set_corner_radius_all(radius)
	s.content_margin_left = 8
	s.content_margin_right = 8
	s.content_margin_top = 4
	s.content_margin_bottom = 4
	return s

static func texture_at(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	return null

static func face_path(card: int, pack: int, _alternate: bool = false) -> String:
	var letter: String = ["s", "h", "d", "c"][Rules.suit(card)]
	var number := 1 if Rules.rank_of(card) == 12 else Rules.rank_of(card) + 2
	return "res://assets/cards/pack%d/%s%02d.webp" % [normalize_face(pack) + 1, letter, number]

static func back_path(index: int) -> String:
	return "res://assets/cards/backs/%s.webp" % BACK_IDS[normalize_back(index)]

static func make_card(card: int, pack: int, back: int, card_size: Vector2, enabled: bool = false, concealed: bool = false, alternate: bool = false) -> Button:
	var b := Button.new()
	b.clip_contents = true
	b.custom_minimum_size = card_size
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if enabled else Control.CURSOR_ARROW
	b.disabled = not enabled
	var base := Color(BACK_COLORS[normalize_back(back)]) if concealed else Color(FACE_COLORS[normalize_face(pack)])
	var ink := Color("#fff2cf") if concealed else Color("#bc293e") if Rules.suit(card) in [1, 2] else Color("#172535")
	var edge := Color("#d4c29a")
	var normal := style(base, edge, 7, 2)
	normal.content_margin_left = 3
	normal.content_margin_right = 3
	normal.content_margin_top = 3
	normal.content_margin_bottom = 3
	normal.shadow_color = Color(0,0,0,0.30)
	normal.shadow_size = 3
	normal.shadow_offset = Vector2(0,2)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("disabled", normal)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = base.lightened(0.06)
	hover.border_color = Color("#e8bf5c")
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = base.darkened(0.08)
	pressed.border_color = Color("#e8bf5c")
	b.add_theme_stylebox_override("hover",hover)
	b.add_theme_stylebox_override("pressed",pressed)
	for key in ["font_color", "font_disabled_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(key, ink)
	b.add_theme_font_size_override("font_size", maxi(12, int(card_size.x * 0.30)))
	var tex := texture_at(back_path(back) if concealed else face_path(card, pack, alternate))
	if tex != null:
		var art := TextureRect.new()
		art.texture = tex
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(art)
		art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT,Control.PRESET_MODE_KEEP_SIZE,1)
		b.set_meta("original_card_art",true)
		b.tooltip_text = "پشت کارت" if concealed else Rules.card_label(card)
	else:
		if not concealed:
			var rank_label := Label.new()
			rank_label.text = Rules.RANKS[Rules.rank_of(card)]
			rank_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			rank_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			rank_label.text_direction = Control.TEXT_DIRECTION_LTR
			rank_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			rank_label.add_theme_font_size_override("font_size", maxi(13,int(card_size.x*0.39)))
			rank_label.add_theme_color_override("font_color",ink)
			b.add_child(rank_label)
			rank_label.anchor_right = 1.0
			rank_label.anchor_bottom = 0.49
		var suit_icon := TextureRect.new()
		suit_icon.texture = SUIT_ICONS[back%4 if concealed else Rules.suit(card)]
		suit_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		suit_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		suit_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if concealed:
			suit_icon.modulate = Color("#eed6a4")
		b.add_child(suit_icon)
		suit_icon.anchor_left = 0.25
		suit_icon.anchor_right = 0.75
		suit_icon.anchor_top = 0.23 if concealed else 0.49
		suit_icon.anchor_bottom = 0.77 if concealed else 0.89
		b.tooltip_text = "پشت کارت" if concealed else Rules.card_label(card)
	return b
