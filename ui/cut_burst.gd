extends Control

# Brief cosmetic crack / flying fragments. No input and no rules mutation.
var overcut: bool = false
var elapsed: float = 0.0
const DURATION: float = 0.72

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 25
	set_process(true)

func _process(delta: float) -> void:
	elapsed += delta
	if elapsed >= DURATION:
		queue_free()
	else:
		queue_redraw()

func _draw() -> void:
	var t := clampf(elapsed/DURATION,0.0,1.0)
	var alpha := 1.0-t
	var tint := Color("#fff4d0") if not overcut else Color("#ffcf66")
	draw_arc(Vector2.ZERO,14.0+62.0*t,0.0,TAU,48,Color(tint,alpha*0.65),3.0,true)
	for i in range(8):
		var angle := TAU*i/8.0+0.21
		var axis := Vector2.from_angle(angle)
		var side := Vector2(-axis.y,axis.x)
		var start := axis*4.0
		var end := axis*(27.0+16.0*t)
		draw_polyline(PackedVector2Array([start,axis*13.0+side*7.0,axis*20.0-side*4.0,end]),Color(tint,alpha),2.6,true)
		var shard := axis*(19.0+68.0*t)
		draw_colored_polygon(PackedVector2Array([shard+axis*7.0,shard-side*4.0,shard-axis*5.0+side*5.0]),Color(tint,alpha))
