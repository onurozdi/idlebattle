extends Node2D

const CHART_PATH := "res://assets/open-seas.webp"
const FOAM_ATLAS := preload("res://assets/sea-boat.webp")
const BOAT_VIEW := preload("res://sea_boat_view.gd")
const GEOMETRY := preload("res://sea_geometry.gd")
const NAVIGATION_MARGIN := Vector2(484.0, 274.0)
const FOAM_SIZE := Vector2(48, 34)
const FOAM_ATLAS_Y := 584.0
const CRUISE_SPEED := 109.0
const MIN_CRUISE_SPEED := 38.0
const REVERSE_SPEED_RATIO := .42
const THRUST_PER_TOP_SPEED := .80
const REVERSE_THRUST_RATIO := .67
const THROTTLE_RESPONSE := 2.25
const NEUTRAL_RESPONSE := 3.6
const COUNTER_THRUST_RESPONSE := 4.7
const STEERING_RESPONSE := 7.0
const YAW_RESPONSE := 5.4
const SIDE_DRAG := 2.75
const MAX_OUTBOARD_ANGLE := .39
const IMPACT_SPEED_MIN := 11.0
const MOOR_RANGE := 94.0
const WAKE_LIFETIME := 1.05
const WAKE_SPACING := 8.0
const MAX_WAKE_PATCHES := 18
const SHORE_LAYER := 4
const HIT_SHAKE_DURATION := .24

class WakePatch:
	var start: Vector2
	var end: Vector2
	var strength: float
	var variant: int
	var age := 0.0

	func _init(from: Vector2, to: Vector2, force: float, pattern: int) -> void:
		start = from
		end = to
		strength = force
		variant = pattern

var ship: CharacterBody2D
var camera: Camera2D
var speed: float:
	get:
		return ship.velocity.dot(Vector2.from_angle(ship.rotation))
var hull := 100
var impact_time := 0.0
var last_damage := 0
var _wake: Array[WakePatch] = []
var _wake_anchor := Vector2.INF
var _wake_tip := Vector2.INF
var _wake_strength := 0.0
var _foam_variant := 0
var _shore_contact_time := 0.0
var _shake_time := 0.0
var _shake_impulse := Vector2.ZERO
var _boat_view: BOAT_VIEW
var _motor_throttle := 0.0
var _steering := 0.0
var _yaw_rate := 0.0


func _ready() -> void:
	var landscape := Sprite2D.new()
	landscape.texture = load(CHART_PATH)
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
	keel.radius = 10.4 * BOAT_VIEW.HULL_SCALE
	keel.height = 66.0 * BOAT_VIEW.HULL_SCALE
	collider.shape = keel
	collider.position.x = -3.0 * BOAT_VIEW.HULL_SCALE
	collider.rotation = PI * .5
	ship.add_child(collider)
	add_child(ship)

	_boat_view = BOAT_VIEW.new()
	add_child(_boat_view)

	camera = Camera2D.new()
	camera.enabled = false
	camera.process_callback = Camera2D.CAMERA2D_PROCESS_PHYSICS
	add_child(camera)
	hide()


func launch() -> void:
	ship.position = GEOMETRY.HARBOR
	ship.rotation = PI * .5
	camera.position = ship.position
	camera.offset = Vector2.ZERO
	ship.velocity = Vector2.ZERO
	_motor_throttle = 0.0
	_steering = 0.0
	_yaw_rate = 0.0
	impact_time = 0.0
	last_damage = 0
	_shore_contact_time = 0.0
	_shake_time = 0.0
	_wake_anchor = Vector2.INF
	_wake.clear()
	_boat_view.update_pose(ship.position, ship.rotation)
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


func advance(delta: float, helm: Vector2) -> void:
	impact_time = maxf(0.0, impact_time - delta)
	_shore_contact_time = maxf(0.0, _shore_contact_time - delta)
	_shake_time = maxf(0.0, _shake_time - delta)
	_integrate_motion(delta, helm)
	var before := ship.position
	if ship.velocity.length_squared() > 0.0:
		var collision := ship.move_and_collide(ship.velocity * delta)
		if collision != null:
			var normal := collision.get_normal()
			var impact_speed := -ship.velocity.dot(normal)
			_hit_shore(impact_speed, normal)
			if impact_speed > 0.0:
				ship.velocity = ship.velocity.slide(normal)
			ship.move_and_collide(collision.get_remainder().slide(normal))
	var chart_position := ship.position.clamp(NAVIGATION_MARGIN, GEOMETRY.MAP_SIZE - NAVIGATION_MARGIN)
	if chart_position.x != ship.position.x:
		ship.velocity.x = 0.0
	if chart_position.y != ship.position.y:
		ship.velocity.y = 0.0
	ship.position = chart_position
	camera.position = ship.position
	var shake := _shake_time / HIT_SHAKE_DURATION
	var wave := (1.0 - shake) * TAU * 2.5
	camera.offset = (_shake_impulse * cos(wave) + _shake_impulse.orthogonal() * sin(wave) * .32) * shake * shake
	_boat_view.update_pose(ship.position, ship.rotation)
	_update_wake(delta, before.distance_to(ship.position) / delta)
	queue_redraw()


func _integrate_motion(delta: float, helm: Vector2) -> void:
	var throttle := clampf(-helm.y, -1.0, 1.0)
	var response := THROTTLE_RESPONSE
	if is_zero_approx(throttle):
		response = NEUTRAL_RESPONSE
	elif throttle * speed < 0.0:
		response = COUNTER_THRUST_RESPONSE
	_motor_throttle = lerpf(_motor_throttle, throttle, 1.0 - exp(-response * delta))
	_steering = lerpf(_steering, clampf(helm.x, -1.0, 1.0), 1.0 - exp(-STEERING_RESPONSE * delta))

	var cruise := top_speed()
	# Both the prop wash and water moving along the hull help turn the boat.
	var desired_yaw := _steering * (.76 * _motor_throttle + .73 * clampf(speed / cruise, -1.0, 1.0))
	_yaw_rate = lerpf(_yaw_rate, desired_yaw, 1.0 - exp(-YAW_RESPONSE * delta))
	if absf(_yaw_rate) < .001 and absf(desired_yaw) < .001:
		_yaw_rate = 0.0
	ship.rotation = wrapf(ship.rotation + _yaw_rate * delta, -PI, PI)

	var forward := Vector2.from_angle(ship.rotation)
	var side := forward.orthogonal()
	var surge := ship.velocity.dot(forward)
	var full_thrust := cruise * THRUST_PER_TOP_SPEED
	var astern_thrust := full_thrust * REVERSE_THRUST_RATIO
	var thrust := _motor_throttle * (astern_thrust if _motor_throttle < 0.0 else full_thrust)
	# Drag is linear near rest and rises quadratically. A stern-first hull has a lower terminal speed.
	var drag_limit := cruise * REVERSE_SPEED_RATIO if surge < 0.0 else cruise
	var flow := absf(surge) / drag_limit
	var drag := signf(surge) * flow * (.43 + .57 * flow) * (astern_thrust if surge < 0.0 else full_thrust)
	var lateral_drag := side * ship.velocity.dot(side) * SIDE_DRAG
	var prop_direction := forward.rotated(-_steering * MAX_OUTBOARD_ANGLE)
	ship.velocity += (prop_direction * thrust - forward * drag - lateral_drag) * delta
	if is_zero_approx(throttle) and absf(_motor_throttle) < .004 and ship.velocity.length_squared() < .25:
		ship.velocity = Vector2.ZERO


func _hit_shore(impact_speed: float, normal: Vector2) -> void:
	var new_contact := _shore_contact_time == 0.0
	_shore_contact_time = .14
	if impact_speed > IMPACT_SPEED_MIN and new_contact and hull > 0:
		var force := clampf(impact_speed / CRUISE_SPEED, 0.0, 1.0)
		last_damage = mini(hull, roundi(lerpf(4.0, 18.0, force)))
		hull -= last_damage
		impact_time = .9
		_shake_time = HIT_SHAKE_DURATION
		_shake_impulse = normal * lerpf(1.5, 3.5, force)


func _update_wake(delta: float, water_speed: float) -> void:
	for i in range(_wake.size() - 1, -1, -1):
		_wake[i].age += delta
		if _wake[i].age >= WAKE_LIFETIME:
			_wake.remove_at(i)
	if water_speed < 12.0 or absf(speed) < 9.0:
		_wake_anchor = Vector2.INF
		return
	_wake_tip = ship.position - Vector2.from_angle(ship.rotation) * BOAT_VIEW.PROP_DISTANCE
	_wake_strength = clampf(water_speed / CRUISE_SPEED, .25, 1.0)
	if _wake_anchor == Vector2.INF:
		_wake_anchor = _wake_tip
	if _wake_tip.distance_squared_to(_wake_anchor) < WAKE_SPACING * WAKE_SPACING:
		return
	if _wake.size() == MAX_WAKE_PATCHES:
		_wake.pop_front()
	_wake.append(WakePatch.new(_wake_anchor, _wake_tip, _wake_strength, _foam_variant))
	_foam_variant = (_foam_variant + 1) % 3
	_wake_anchor = _wake_tip


func _draw_wake_patch(start: Vector2, end: Vector2, age: float, strength: float, variant: int) -> void:
	var section := end - start
	var lifetime := age / WAKE_LIFETIME
	var width := lerpf(.64, 1.64, lifetime) * lerpf(.72, 1.0, strength)
	var size := Vector2(section.length() + 10.0, FOAM_SIZE.y * width * .70 * BOAT_VIEW.HULL_SCALE)
	var opacity := (1.0 - lifetime) * lerpf(.32, .85, strength)
	var source := Rect2(Vector2(FOAM_SIZE.x * variant, FOAM_ATLAS_Y), FOAM_SIZE)
	draw_set_transform(start.lerp(end, .5), section.angle())
	draw_texture_rect_region(FOAM_ATLAS, Rect2(-size * .5, size), source, Color(1, 1, 1, opacity))


func _draw() -> void:
	# Connected sections follow the recorded stern track in world space.
	for patch in _wake:
		_draw_wake_patch(patch.start, patch.end, patch.age, patch.strength, patch.variant)
	if _wake_anchor != Vector2.INF and _wake_tip.distance_squared_to(_wake_anchor) > 4.0:
		_draw_wake_patch(_wake_anchor, _wake_tip, 0.0, _wake_strength, _foam_variant)
