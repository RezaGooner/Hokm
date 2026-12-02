extends Control

const Appearance = preload("res://ui/appearance.gd")
const TEXTURES = [preload("res://assets/themes/classic.svg"),preload("res://assets/themes/luxury.svg"),preload("res://assets/themes/neon.svg"),preload("res://assets/themes/wood.svg"),preload("res://assets/themes/persian.svg")]
var theme_index: int = 0
var is_game_table: bool = true

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)

func _draw() -> void:
	if size.x < 32 or size.y < 32:
		return
	var p := Appearance.palette(theme_index)
	var trim: Color = p[2]
	draw_rect(Rect2(Vector2.ZERO,size),p[0])
	draw_texture_rect(TEXTURES[clampi(theme_index,0,4)],Rect2(Vector2.ZERO,size),false)
	draw_style_box(Appearance.style(Color(0,0,0,0.12 if is_game_table else 0.24),Color(trim,0.62),24,2),Rect2(Vector2(8,8),size-Vector2(16,16)))
	if is_game_table:
		var center := size*0.5
		var radius := minf(size.x,size.y)*0.27
		draw_arc(center,radius,0.0,TAU,96,Color(trim,0.14),1.5,true)
		draw_arc(center,radius+5.0,0.0,TAU,96,Color(trim,0.06),1.0,true)
