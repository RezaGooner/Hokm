extends Control

const WIN = Color("#38d596")
const LOSS = Color("#f17986")
const ROUND = Color("#69b9ff")
const KOT = Color("#f0c66c")
const HAKIM = Color("#c2a0ff")
const TRACK = Color("#405253")

var wins: int = 0
var losses: int = 0
var rounds: int = 0
var kots: int = 0
var hakim_kots: int = 0

func _ready() -> void:
	custom_minimum_size.y = 182
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)

func _draw() -> void:
	var total := wins+losses
	var radius := maxf(12.0,minf(size.x*0.28,size.y*0.36))
	var center := Vector2(size.x*0.5,size.y*0.5)
	var thickness := maxf(9.0,radius*0.20)
	draw_arc(center,radius,0.0,TAU,96,TRACK,thickness,true)
	if total > 0:
		var ratio := float(wins)/total
		if wins > 0:
			draw_arc(center,radius,-PI/2,-PI/2+TAU*ratio,96,WIN,thickness,true)
		if losses > 0:
			draw_arc(center,radius,-PI/2+TAU*ratio,3*PI/2,96,LOSS,thickness,true)
	var font := get_theme_default_font()
	var value := "—" if total == 0 else "%d%%" % roundi(100.0*wins/total)
	var font_size := clampi(int(radius*0.48),16,32)
	var measured := font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size)
	draw_string(font,center+Vector2(-measured.x*0.5,font.get_ascent(font_size)*0.45),value,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,Color("#fff6e2"))
