extends RefCounted

const DURATION := .72


static func draw(canvas: CanvasItem, at: Vector2, age: float, size: float) -> void:
	var fraction := clampf(age / DURATION, 0.0, 1.0)
	var fade := 1.0 - fraction
	var radius := lerpf(4.0, 42.0, pow(fraction, .65)) * size
	for ring in 2:
		var points := PackedVector2Array()
		var width := radius * (1.0 if ring == 0 else .65)
		for point in 25:
			var angle := TAU * point / 24.0
			points.append(at + Vector2(cos(angle) * width, sin(angle) * width * .28 + sin(angle * 4.0 + ring * 2.0) * .55))
		canvas.draw_polyline(points, Color(.69, .91, .94, fade * (.82 + ring * .1)), 1.4, true)
	for index in 10:
		var spread := (index - 4.5) * 17.0
		var lift := 100.0 + (index * 7 % 5) * 19.0
		var height := (-lift + 320.0 * age) * age
		if height < 0.0:
			var droplet := at + Vector2(spread * age, height) * size
			canvas.draw_rect(Rect2(droplet.round(), Vector2(2, 2 + index % 2)), Color(.79, .96, 1.0, fade))
