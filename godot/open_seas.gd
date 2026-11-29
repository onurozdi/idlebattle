extends Node2D

const CHART := preload("res://assets/open-seas.webp")
const BOAT := preload("res://assets/sea-boat.webp")
const GEOMETRY := preload("res://sea_geometry.gd")
const NAVIGATION_MARGIN := Vector2(480.0, 270.0)
const HEADING_COUNT := 16
const HEADING_STEP := TAU / HEADING_COUNT
const FRAME_SIZE := Vector2(132, 146)
const FOAM_SIZE := Vector2(48, 34)
const CRUISE_SPEED := 218.0
const MIN_CRUISE_SPEED := 76.0
const ACCELERATION := 195.0
const DECELERATION := 256.0
const TURN_RATE := 3.5
const MOOR_RANGE := 94.0
const WAKE_LIFETIME := 1.05
const WAKE_SPACING := 15.0
const MAX_WAKE_PATCHES := 16
const SHORE_LAYER := 4

class WakePatch:
	var position: Vector2
	var angle: float
	var strength: float
	var variant: int
	var age := 0.0

	func _init(at: Vector2, travel_angle: float, throttle: float, pattern: int) -> void:
		position = at
		angle = travel_angle
		strength = throttle
		variant = pattern

var ship: CharacterBody2D
var camera: Camera2D
var speed := 0.0
var hull := 100
var impact_time := 0.0
var last_damage := 0
var _wake: Array[WakePatch] = []
var _previous_stern := Vector2.INF
var _foam_variant := 0
var _shore_contact_time := 0.0


func _ready() -> void:
	var landscape := Sprite2D.new()
	landscape.texture = CHART
	landscape.centered = false
	landscape.show_behind_parent = true
	add_child(landscape)

	var shore := StaticBody2D.new()
	shore.collision_layer = SHORE_LAYER
	shore.collision_mask = 0
	for coordinates: Array in GEOMETRY.SHORES:
		var outline := PackedVector2Array()
		for i in range(0, coordinates.size(), 2):
			outline.append(Vector2(coordinates[i], coordinates[i + 1]))
		var collider := CollisionPolygon2D.new()
		collider.polygon = outline
		shore.add_child(collider)
	add_child(shore)

	ship = CharacterBody2D.new()
	ship.motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	ship.collision_layer = 0
	ship.collision_mask = SHORE_LAYER
	ship.position = GEOMETRY.HARBOR
	var collider := CollisionShape2D.new()
	var keel := CapsuleShape2D.new()
	keel.radius = 14.0
	keel.height = 94.0
	collider.shape = keel
	collider.rotation = PI * .5
	ship.add_child(collider)
	add_child(ship)

	camera = Camera2D.new()
	camera.enabled = false
	camera.process_callback = Camera2D.CAMERA2D_PROCESS_PHYSICS
	add_child(camera)
	hide()


func launch() -> void:
	ship.position = GEOMETRY.HARBOR
	ship.rotation = PI * .5
	camera.position = ship.position
	speed = 0.0
	impact_time = 0.0
	last_damage = 0
	_shore_contact_time = 0.0
	_previous_stern = Vector2.INF
	_wake.clear()
	show()
	camera.enabled = true
	camera.make_current()
	camera.force_update_scroll()
	queue_redraw()


func moor() -> void:
	camera.enabled = false
	hide()


func can_moor() -> bool:
	return ship.position.distance_squared_to(GEOMETRY.HARBOR) <= MOOR_RANGE * MOOR_RANGE


func top_speed() -> float:
	return lerpf(MIN_CRUISE_SPEED, CRUISE_SPEED, float(hull) / 100.0)


func advance(delta: float, course: Vector2) -> void:
	impact_time = maxf(0.0, impact_time - delta)
	_shore_contact_time = maxf(0.0, _shore_contact_time - delta)
	var throttle := minf(1.0, course.length())
	var target_speed := 0.0
	if throttle > 0.0:
		ship.rotation = rotate_toward(ship.rotation, course.angle(), TURN_RATE * delta)
		var alignment := maxf(0.0, Vector2.from_angle(ship.rotation).dot(course.normalized()))
		target_speed = top_speed() * throttle * alignment
	speed = move_toward(speed, target_speed, delta * (ACCELERATION if target_speed > speed else DECELERATION))
	var travel := Vector2.from_angle(ship.rotation)
	var before := ship.position
	if speed > 0.0:
		var collision := ship.move_and_collide(travel * speed * delta)
		if collision != null:
			_hit_shore(speed * -travel.dot(collision.get_normal()))
			# Keep the part of this movement parallel to the coast.
			ship.move_and_collide(collision.get_remainder().slide(collision.get_normal()))
	ship.position = ship.position.clamp(NAVIGATION_MARGIN, GEOMETRY.MAP_SIZE - NAVIGATION_MARGIN)
	camera.position = ship.position
	_update_wake(delta, before.distance_to(ship.position) / delta)
	queue_redraw()


func _hit_shore(impact_speed: float) -> void:
	var new_contact := _shore_contact_time == 0.0
	_shore_contact_time = .14
	if impact_speed > 22.0:
		speed *= .38
		if new_contact and hull > 0:
			last_damage = mini(hull, roundi(lerpf(4.0, 18.0, clampf(impact_speed / CRUISE_SPEED, 0.0, 1.0))))
			hull -= last_damage
			impact_time = .9


func _stern_position() -> Vector2:
	var sector := fposmod(ship.rotation / HEADING_STEP, HEADING_COUNT)
	var lower := floori(sector)
	var first: Vector2 = GEOMETRY.STERNS[lower]
	var second: Vector2 = GEOMETRY.STERNS[(lower + 1) % HEADING_COUNT]
	return ship.position + first.lerp(second, sector - lower)


func _update_wake(delta: float, water_speed: float) -> void:
	for i in range(_wake.size() - 1, -1, -1):
		_wake[i].age += delta
		if _wake[i].age >= WAKE_LIFETIME:
			_wake.remove_at(i)
	if water_speed < 23.0 or speed < 18.0:
		_previous_stern = Vector2.INF
		return
	var stern := _stern_position()
	if _previous_stern != Vector2.INF and stern.distance_squared_to(_previous_stern) < WAKE_SPACING * WAKE_SPACING:
		return
	if _wake.size() == MAX_WAKE_PATCHES:
		_wake.pop_front()
	var strength := clampf(water_speed / CRUISE_SPEED, .25, 1.0)
	_wake.append(WakePatch.new(stern, ship.rotation, strength, _foam_variant))
	_foam_variant = (_foam_variant + 1) % 3
	_previous_stern = stern


func _draw() -> void:
	# All foam patches are small shared-atlas draws that stay where the stern passed.
	for patch in _wake:
		var lifetime := patch.age / WAKE_LIFETIME
		var width := lerpf(.64, 1.64, lifetime) * lerpf(.72, 1.0, patch.strength)
		var size := Vector2(FOAM_SIZE.x, FOAM_SIZE.y * width)
		var opacity := (1.0 - lifetime) * lerpf(.32, .85, patch.strength)
		var source := Rect2(Vector2(FOAM_SIZE.x * patch.variant, FRAME_SIZE.y * 4), FOAM_SIZE)
		draw_set_transform(patch.position, patch.angle)
		draw_texture_rect_region(BOAT, Rect2(Vector2(-size.x * .80, -size.y * .5), size), source, Color(1, 1, 1, opacity))
	draw_set_transform(Vector2.ZERO)
	if ship == null:
		return
	var heading := posmod(roundi(ship.rotation / HEADING_STEP), HEADING_COUNT)
	var tile := Vector2(heading % 4, floori(float(heading) / 4.0))
	var source := Rect2(tile * FRAME_SIZE, FRAME_SIZE)
	draw_texture_rect_region(BOAT, Rect2(ship.position - FRAME_SIZE * .5, FRAME_SIZE), source)
