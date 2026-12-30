extends Control
## Placeholder art: a snowy field drawn with simple shapes.

func _ready() -> void:
	resized.connect(queue_redraw)


func _draw() -> void:
	var w := size.x
	var h := size.y
	# Sky gradient bands.
	var bands := 24
	for i in bands:
		var t := float(i) / float(bands)
		var c := Color("1b2f4a").lerp(Color("4a6a8f"), t)
		draw_rect(Rect2(0, h * 0.62 * t, w, h * 0.62 / bands + 1.0), c)
	# Ground.
	draw_rect(Rect2(0, h * 0.62, w, h * 0.38), Color("d9e4ef"))
	# Distant hills.
	draw_colored_polygon(PackedVector2Array([
		Vector2(0, h * 0.62), Vector2(w * 0.18, h * 0.46), Vector2(w * 0.36, h * 0.62)
	]), Color("b9cadd"))
	draw_colored_polygon(PackedVector2Array([
		Vector2(w * 0.55, h * 0.62), Vector2(w * 0.78, h * 0.42), Vector2(w, h * 0.60), Vector2(w, h * 0.62)
	]), Color("c5d4e4"))
	# Empty central plot where the core building will stand.
	var center := Vector2(w * 0.5, h * 0.76)
	var plot := PackedVector2Array()
	for i in 40:
		var a := TAU * float(i) / 40.0
		plot.append(center + Vector2(cos(a) * w * 0.11, sin(a) * h * 0.06))
	draw_colored_polygon(plot, Color("c3d2e2"))
	var outline := plot.duplicate()
	outline.append(plot[0])
	draw_polyline(outline, Color("8aa2ba"), 3.0, true)
