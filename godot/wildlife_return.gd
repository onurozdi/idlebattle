extends RefCounted

var elapsed := 0.0
var duration := 0.0
var start_x := 0.0
var home_x := 0.0
var start_health := 0.0
var progress := 1.0


func begin(at: float, home: float, health: float, walk_speed: float) -> void:
	start_x = at
	home_x = home
	start_health = health
	elapsed = 0.0
	var distance := absf(home - at)
	duration = distance / walk_speed if distance > .01 else 1.0
	progress = 0.0


func advance(delta: float) -> float:
	elapsed = minf(duration, elapsed + delta)
	progress = elapsed / duration
	return lerpf(start_x, home_x, progress)
