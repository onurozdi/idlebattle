extends Node2D

const CHART := preload("res://assets/open-seas.webp")
const BOAT := preload("res://assets/sea-boat.webp")
const BOAT_FLOW := preload("res://assets/sea-boat-flow.png")
const BOAT_HEADING_SHADER := preload("res://boat_heading.gdshader")
const GEOMETRY := preload("res://sea_geometry.gd")
const NAVIGATION_MARGIN := Vector2(484.0, 274.0)
const HEADING_COUNT := 16
const HEADING_STEP := TAU / HEADING_COUNT
const FRAME_SIZE := Vector2(132, 146)
const BOAT_DISPLAY_SIZE := Vector2(168, 176)
const FOAM_SIZE := Vector2(48, 34)
const CRUISE_SPEED := 218.0
const MIN_CRUISE_SPEED := 76.0
const REVERSE_SPEED_RATIO := .42
const ACCELERATION := 195.0
const COAST_DECELERATION := 164.0
const BRAKING := 285.0
const IDLE_TURN_RATE := .72
const TURN_RATE := 1.48
const MOOR_RANGE := 94.0
const WAKE_LIFETIME := 1.05
const WAKE_SPACING := 13.0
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
var speed := 0.0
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
var _boat_view: ColorRect
var _boat_material: ShaderMaterial
var _visual_yaw := INF
var _visual_frame := -1
var _stern_offset := Vector2.ZERO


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

	_boat_material = ShaderMaterial.new()
	_boat_material.shader = BOAT_HEADING_SHADER
	_boat_material.set_shader_parameter("boat_atlas", BOAT)
	_boat_material.set_shader_parameter("flow_atlas", BOAT_FLOW)
	_boat_material.set_shader_parameter("frame_size", FRAME_SIZE)
	_boat_material.set_shader_parameter("display_size", BOAT_DISPLAY_SIZE)
	_boat_view = ColorRect.new()
	_boat_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boat_view.size = BOAT_DISPLAY_SIZE
	_boat_view.material = _boat_material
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
	speed = 0.0
	impact_time = 0.0
	last_damage = 0
	_shore_contact_time = 0.0
	_shake_time = 0.0
	_wake_anchor = Vector2.INF
	_wake.clear()
	_update_boat_view()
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
	var throttle := clampf(-helm.y, -1.0, 1.0)
	var target_speed := top_speed() * throttle
	if throttle < 0.0:
		target_speed *= REVERSE_SPEED_RATIO
	var rate := ACCELERATION
	if speed * target_speed < 0.0:
		rate = BRAKING
	elif absf(target_speed) < absf(speed):
		rate = COAST_DECELERATION
	speed = move_toward(speed, target_speed, rate * delta)
	var turn_rate := lerpf(IDLE_TURN_RATE, TURN_RATE, clampf(absf(speed) / CRUISE_SPEED, 0.0, 1.0))
	ship.rotation = wrapf(ship.rotation + clampf(helm.x, -1.0, 1.0) * turn_rate * delta, -PI, PI)
	var velocity := Vector2.from_angle(ship.rotation) * speed
	var before := ship.position
	if not is_zero_approx(speed):
		var collision := ship.move_and_collide(velocity * delta)
		if collision != null:
			var normal := collision.get_normal()
			_hit_shore(-velocity.dot(normal), normal)
			ship.move_and_collide(collision.get_remainder().slide(normal))
	ship.position = ship.position.clamp(NAVIGATION_MARGIN, GEOMETRY.MAP_SIZE - NAVIGATION_MARGIN)
	camera.position = ship.position
	var shake := _shake_time / HIT_SHAKE_DURATION
	var wave := (1.0 - shake) * TAU * 2.5
	camera.offset = (_shake_impulse * cos(wave) + _shake_impulse.orthogonal() * sin(wave) * .32) * shake * shake
	_update_boat_view()
	_update_wake(delta, before.distance_to(ship.position) / delta)
	queue_redraw()


func _hit_shore(impact_speed: float, normal: Vector2) -> void:
	var new_contact := _shore_contact_time == 0.0
	_shore_contact_time = .14
	if impact_speed > 22.0:
		speed *= .38
		if new_contact and hull > 0:
			var force := clampf(impact_speed / CRUISE_SPEED, 0.0, 1.0)
			last_damage = mini(hull, roundi(lerpf(4.0, 18.0, force)))
			hull -= last_damage
			impact_time = .9
			_shake_time = HIT_SHAKE_DURATION
			_shake_impulse = normal * lerpf(1.5, 3.5, force)


func _update_boat_view() -> void:
	_boat_view.position = ship.position - BOAT_DISPLAY_SIZE * .5
	if _visual_yaw == ship.rotation:
		return
	_visual_yaw = ship.rotation
	var sector := ship.rotation / HEADING_STEP
	var base := floori(sector)
	var lower := posmod(base, HEADING_COUNT)
	var upper := (lower + 1) % HEADING_COUNT
	var previous := posmod(lower - 1, HEADING_COUNT)
	var following := (upper + 1) % HEADING_COUNT
	var weight := sector - base
	var stern_a: Vector2 = GEOMETRY.STERNS[lower]
	var stern_b: Vector2 = GEOMETRY.STERNS[upper]
	var bow_a: Vector2 = GEOMETRY.BOWS[lower]
	var bow_b: Vector2 = GEOMETRY.BOWS[upper]
	var stern_previous: Vector2 = GEOMETRY.STERNS[previous]
	var stern_following: Vector2 = GEOMETRY.STERNS[following]
	var bow_previous: Vector2 = GEOMETRY.BOWS[previous]
	var bow_following: Vector2 = GEOMETRY.BOWS[following]
	if _visual_frame != lower:
		_visual_frame = lower
		var frame_a := _frame_origin(lower)
		var frame_b := _frame_origin(upper)
		var stern_midpoint := stern_a.cubic_interpolate(stern_b, stern_previous, stern_following, .5)
		var bow_midpoint := bow_a.cubic_interpolate(bow_b, bow_previous, bow_following, .5)
		_boat_material.set_shader_parameter("frame_origins", Vector4(frame_a.x, frame_a.y, frame_b.x, frame_b.y))
		_boat_material.set_shader_parameter("first_hull", _hull_line(stern_a, bow_a))
		_boat_material.set_shader_parameter("second_hull", _hull_line(stern_b, bow_b))
		_boat_material.set_shader_parameter("midpoint_hull", _hull_line(stern_midpoint, bow_midpoint))
	# Keep the silhouette and prop wash on the same continuous hull path.
	_stern_offset = stern_a.cubic_interpolate(stern_b, stern_previous, stern_following, weight)
	var bow := bow_a.cubic_interpolate(bow_b, bow_previous, bow_following, weight)
	_boat_material.set_shader_parameter("blended_hull", _hull_line(_stern_offset, bow))
	_boat_material.set_shader_parameter("heading_weight", weight)


func _frame_origin(index: int) -> Vector2:
	return Vector2(index % 4, floori(float(index) / 4.0)) * FRAME_SIZE


func _hull_line(stern: Vector2, bow: Vector2) -> Vector4:
	var axis := bow - stern
	return Vector4(stern.x, stern.y, axis.x, axis.y)


func _update_wake(delta: float, water_speed: float) -> void:
	for i in range(_wake.size() - 1, -1, -1):
		_wake[i].age += delta
		if _wake[i].age >= WAKE_LIFETIME:
			_wake.remove_at(i)
	if water_speed < 23.0 or absf(speed) < 18.0:
		_wake_anchor = Vector2.INF
		return
	_wake_tip = ship.position + _stern_offset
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
	var size := Vector2(section.length() + 10.0, FOAM_SIZE.y * width)
	var opacity := (1.0 - lifetime) * lerpf(.32, .85, strength)
	var source := Rect2(Vector2(FOAM_SIZE.x * variant, FRAME_SIZE.y * 4), FOAM_SIZE)
	draw_set_transform(start.lerp(end, .5), section.angle())
	draw_texture_rect_region(BOAT, Rect2(-size * .5, size), source, Color(1, 1, 1, opacity))


func _draw() -> void:
	# Connected sections follow the recorded stern track in world space.
	for patch in _wake:
		_draw_wake_patch(patch.start, patch.end, patch.age, patch.strength, patch.variant)
	if _wake_anchor != Vector2.INF and _wake_tip.distance_squared_to(_wake_anchor) > 4.0:
		_draw_wake_patch(_wake_anchor, _wake_tip, 0.0, _wake_strength, _foam_variant)
