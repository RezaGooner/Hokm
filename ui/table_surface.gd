extends Control

const Appearance = preload("res://ui/appearance.gd")
var theme_index: int = 0
var is_game_table: bool = true

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)

func _draw() -> void:
	if size.x < 1 or size.y < 1:
		return
	var p := Appearance.palette(theme_index)
	var base: Color = p[0]
	var felt: Color = p[1]
	var trim: Color = p[2]
	draw_rect(Rect2(Vector2.ZERO, size), base)
	var frame := Rect2(Vector2(5, 5), size - Vector2(10, 10))
	var surface := Appearance.style(felt, trim, 24, 3)
	draw_style_box(surface, frame)
	var inner := Rect2(Vector2(15, 15), size - Vector2(30, 30))
	if inner.size.x < 20 or inner.size.y < 20:
		return
	draw_style_box(Appearance.style(felt.darkened(0.12), trim.darkened(0.35), 20, 1), inner)
	# Layered soft illumination, with deliberately restrained contrast under text.
	for layer in range(9):
		var inset := float(layer)*minf(inner.size.x,inner.size.y)*0.022+2.0
		var lit := inner.grow(-inset)
		if lit.size.x > 24.0 and lit.size.y > 24.0:
			draw_style_box(Appearance.style(Color(felt.lightened(0.10),0.045),Color.TRANSPARENT,18,0),lit)
	match theme_index:
		0:
			for y in range(25, int(size.y) - 25, 8):
				draw_line(Vector2(25, y), Vector2(size.x - 25, y), Color(1,1,1,0.015), 1)
		1:
			for i in range(3):
				var r := inner.grow(-5.0 - i * 4.0)
				if r.size.x > 0 and r.size.y > 0:
					draw_rect(r, Color(trim, 0.16), false, 1)
		2:
			draw_line(Vector2(25, 28), Vector2(size.x - 25, 28), Color(0.4,0.8,1,0.5), 2)
			draw_line(Vector2(25, size.y-28), Vector2(size.x-25,size.y-28), Color(0.9,0.3,1,0.5), 2)
			for i in range(3):
				var edge := inner.grow(-float(i)*3.0-2.0)
				if edge.size.x > 20 and edge.size.y > 20:
					draw_style_box(Appearance.style(Color.TRANSPARENT,Color(trim,0.08+0.03*i),18,2),edge)
		3:
			for i in range(18):
				var y := 24.0 + (size.y-48.0) * i / 18.0
				var points := PackedVector2Array()
				for x in range(24, int(size.x)-23, 12):
					points.append(Vector2(x,y+sin(x*0.035+i)*2.5))
				if points.size() > 1:
					draw_polyline(points, Color(0.17,0.07,0.03,0.20), 1.5, true)
		4:
			for x in range(28, int(size.x)-24, 26):
				for y in [28.0, size.y-28.0]:
					draw_colored_polygon(PackedVector2Array([Vector2(x,y-7),Vector2(x+6,y),Vector2(x,y+7),Vector2(x-6,y)]), Color(trim,0.38))
			for y in range(54, int(size.y)-46, 26):
				for x in [28.0, size.x-28.0]:
					draw_circle(Vector2(x,y), 3, Color(trim,0.38))
			for corner in [Vector2(35,35),Vector2(size.x-35,35),Vector2(35,size.y-35),size-Vector2(35,35)]:
				for angle in range(0,8):
					var direction := Vector2.from_angle(angle*TAU/8.0)
					draw_circle(corner+direction*10.0,3.0,Color(trim,0.28))
	if is_game_table:
		var center := size / 2.0
		draw_arc(center, minf(size.x,size.y)*0.27, 0.0, TAU, 64, Color(trim,0.15), 1.5, true)
