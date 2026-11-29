extends RefCounted

const DRAG_LIMITS := [40.0, 60.0, 80.0]
const CAST_OFFSHORE := 190.0
const LAND_OFFSHORE := 65.0
const METRE := preload("res://world_units.gd").METRE
const MAX_DISTANCE := 20.0 * METRE

var at := Vector2.ZERO
var angler := Vector2.ZERO
var landing := Vector2.ZERO
var route_length := 1.0
var burst_left := 0.0
var pause_left := 0.0
var run_direction := Vector2.ZERO
var payout_speed := 0.0
var opening_run := false


func begin(origin_x: float, cast: Vector2, landing_x: float, progress: float, trophy: bool, random: RandomNumberGenerator) -> void:
	angler = Vector2(origin_x, 0.0)
	landing = Vector2(landing_x, LAND_OFFSHORE)
	route_length = maxf(cast.distance_to(landing), 1.0)
	at = cast.lerp(landing, progress)
	burst_left = 0.0
	opening_run = trophy
	pause_left = 0.0 if opening_run else random.randf_range(.90, 1.30)
	payout_speed = 0.0


func advance_burst(delta: float, burst_seconds: float, direction: float, random: RandomNumberGenerator) -> void:
	if burst_left > 0.0:
		burst_left = maxf(0.0, burst_left - delta)
		if burst_left == 0.0:
			opening_run = false
		return
	pause_left -= delta
	if pause_left > 0.0:
		return
	var duration_scale := 1.48 if opening_run else 1.0
	burst_left = burst_seconds * random.randf_range(.86, 1.18) * duration_scale
	pause_left = random.randf_range(.8, 1.65)
	var lateral := random.randf_range(.72, .98) if random.randf() < .33 else random.randf_range(.12, .38)
	run_direction = Vector2(direction * lateral, sqrt(1.0 - lateral * lateral))


func move(delta: float, reel_speed: float) -> float:
	at += run_direction * payout_speed * delta
	at = at.move_toward(landing, reel_speed * route_length * delta)
	return clampf(1.0 - at.distance_to(landing) / route_length, 0.0, 1.0)


func distance() -> float:
	return at.distance_to(angler)


func reaches_shore(left: float, right: float) -> bool:
	return at.x <= left or at.x >= right or at.y <= 0.0


func surface(landing_y: float) -> Vector2:
	var depth := at.y - LAND_OFFSHORE
	# Compress offshore distance into the visible water without shortening the actual line.
	return Vector2(at.x, landing_y + depth * .171 / (1.0 + maxf(0.0, depth) * .001))
