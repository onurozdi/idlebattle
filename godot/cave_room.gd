extends Node2D

const LIGHT := preload("res://cave_light.gdshader")
const GEAR := preload("res://starter_gear.gd")
const ART_PATH := "res://assets/cave-interior.webp"
const ORIGIN_Y := 830.0
const SIZE := Vector2(1774, 887)
const LEFT := 32.0
const RIGHT := 1618.0
const SPAWN_X := 114.0
const EXIT_X := 164.0
const LEDGE_START := Vector2(795, ORIGIN_Y + 454)
const LEDGE_END := Vector2(1490, ORIGIN_Y + 424)
const MOUND_X := 1206.0
const MOUND_RANGE := 45.0
const DAYLIGHT_REACH := 384.0
const LAMP_RADII := [0.0, 233.0, 322.0, 435.0]
const DIG_TIMES := [0.0, 3.2, 2.3, 1.4]
const JUMP_SPEED := 515.0
const GRAVITY := 1150.0
const GRAB_REACH := 102.0
const CLIMB_DURATION := .43
const FLOOR_PROFILE := [
	Vector2(0, 542), Vector2(485, 542), Vector2(637, 591),
	Vector2(775, 637), Vector2(899, 680), Vector2(1265, 676),
	Vector2(1410, 640), Vector2(1500, 617), Vector2(1618, 611),
]

enum Motion { GROUND, AIR, HANG, CLIMB }
enum Dig { MOUND, DIGGING, EXPOSED, TAKEN }

var actor: Node2D
var art: Texture2D
var shade: ColorRect
var light: ShaderMaterial
var feet_y := 0.0
var vertical_speed := 0.0
var motion := Motion.GROUND
var upper := false
var may_grab := false
var hang_time := 0.0
var climb_time := 0.0
var dig_state := Dig.MOUND
var dig_remaining := 0.0
var dig_duration := 0.0
var dig_x := 0.0
var lantern_level := 0
var shovel_level := 0
var lantern: Dictionary = {}
var shovel: Dictionary = {}
var find: Dictionary


func _ready() -> void:
	art = load(ART_PATH)
	find = GEAR.cave_relic()
	var layer := CanvasLayer.new()
	layer.layer = 1
	add_child(layer)
	shade = ColorRect.new()
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	light = ShaderMaterial.new()
	light.shader = LIGHT
	shade.material = light


func base_floor(x: float) -> float:
	for i in range(1, FLOOR_PROFILE.size()):
		var end: Vector2 = FLOOR_PROFILE[i]
		if x <= end.x:
			var start: Vector2 = FLOOR_PROFILE[i - 1]
			return ORIGIN_Y + lerpf(start.y, end.y, clampf(inverse_lerp(start.x, end.x, x), 0.0, 1.0))
	return ORIGIN_Y + FLOOR_PROFILE.back().y


func ledge_floor(x: float) -> float:
	return lerpf(LEDGE_START.y, LEDGE_END.y, clampf(inverse_lerp(LEDGE_START.x, LEDGE_END.x, x), 0.0, 1.0))


func drop_floor(x: float, on_ledge: bool) -> float:
	return ledge_floor(x) if on_ledge and x >= LEDGE_START.x and x <= LEDGE_END.x else base_floor(x)


func enter() -> void:
	show()
	shade.show()
	reset_traversal()


func leave() -> void:
	hide()
	shade.hide()
	actor.clear_cave_pose()


func reset_traversal() -> void:
	motion = Motion.GROUND
	upper = false
	may_grab = false
	vertical_speed = 0.0
	if dig_state == Dig.DIGGING:
		dig_state = Dig.MOUND
		queue_redraw()
	feet_y = base_floor(SPAWN_X)
	actor.anchor_x = SPAWN_X
	actor.move_speed = 0.0
	actor.facing = 1.0
	actor.walking_surface = base_floor
	actor.clear_cave_pose()


func advance(delta: float, movement: float, jump: bool, bag_open: bool, health: int) -> void:
	var grounded := motion == Motion.GROUND
	var digging := dig_state == Dig.DIGGING
	if not bag_open and jump and grounded and not actor.crouching and not digging:
		motion = Motion.AIR
		vertical_speed = -JUMP_SPEED
		may_grab = true
	elif motion == Motion.HANG:
		hang_time += delta
		if movement < -.2 or actor.crouching:
			motion = Motion.AIR
			may_grab = false
		elif jump or (movement > .2 and hang_time > .16):
			motion = Motion.CLIMB
			climb_time = 0.0
	if digging and not bag_open:
		actor.anchor_x = move_toward(actor.anchor_x, dig_x, delta * 118.0)
		dig_remaining = maxf(0.0, dig_remaining - delta)
		if dig_remaining <= 0.0:
			dig_state = Dig.EXPOSED
		queue_redraw()
	var pinned := motion in [Motion.HANG, Motion.CLIMB]
	var axis := 0.0 if bag_open or digging or pinned else movement
	actor.cave_tool = shovel if dig_state == Dig.DIGGING else lantern
	actor.cave_dig_phase = (dig_duration - dig_remaining) * 1.8 if dig_state == Dig.DIGGING else -1.0
	actor.advance(delta, axis, LEFT, RIGHT, health, _resolve_motion)


func _resolve_motion(previous_x: float, delta: float) -> void:
	var x: float = actor.anchor_x
	var on_shelf := x >= LEDGE_START.x and x <= LEDGE_END.x
	match motion:
		Motion.GROUND:
			if upper and not on_shelf:
				motion = Motion.AIR
				vertical_speed = 0.0
				upper = false
			else:
				feet_y = drop_floor(x, upper)
		Motion.AIR:
			var previous_y := feet_y
			vertical_speed += GRAVITY * delta
			feet_y += vertical_speed * delta
			var shelf_y := ledge_floor(x)
			# The lip has a solid underside, while the tunnel stays open below it.
			if on_shelf and previous_y - 112.0 >= shelf_y + 24.0 and feet_y - 112.0 < shelf_y + 24.0:
				feet_y = shelf_y + 136.0
				vertical_speed = 0.0
			if on_shelf and (previous_x < LEDGE_START.x or previous_x > LEDGE_END.x) \
					and feet_y > shelf_y and feet_y - 112.0 < shelf_y + 24.0:
				actor.anchor_x = LEDGE_START.x - 1.0 if previous_x < LEDGE_START.x else LEDGE_END.x + 1.0
				on_shelf = false
			if may_grab and x >= LEDGE_START.x - 35.0 and x <= LEDGE_START.x + 4.0 \
					and x >= previous_x and actor.facing > 0.0 and feet_y > LEDGE_START.y + 36.0 \
					and feet_y <= LEDGE_START.y + GRAB_REACH:
				motion = Motion.HANG
				hang_time = 0.0
				vertical_speed = 0.0
				actor.move_speed = 0.0
				actor.anchor_x = LEDGE_START.x - 19.0
				feet_y = LEDGE_START.y + 92.0
			elif on_shelf and previous_y <= shelf_y + 1.0 and feet_y >= shelf_y:
				_land(shelf_y, true)
			elif feet_y >= base_floor(x):
				_land(base_floor(x), false)
		Motion.CLIMB:
			climb_time += delta
			var fraction := clampf(climb_time / CLIMB_DURATION, 0.0, 1.0)
			actor.anchor_x = LEDGE_START.x + lerpf(-19.0, 24.0, smoothstep(.38, 1.0, fraction))
			feet_y = LEDGE_START.y + lerpf(92.0, -5.0, smoothstep(0.0, .85, fraction))
			if fraction >= 1.0:
				_land(ledge_floor(actor.anchor_x), true)
	actor.walking_surface = ledge_floor if upper else base_floor
	actor.cave_feet = feet_y if motion != Motion.GROUND else INF
	actor.cave_grip = LEDGE_START if motion == Motion.HANG else Vector2.INF
	if motion == Motion.CLIMB and climb_time < CLIMB_DURATION * .64:
		actor.cave_grip = LEDGE_START


func _land(y: float, on_ledge: bool) -> void:
	motion = Motion.GROUND
	feet_y = y
	vertical_speed = 0.0
	upper = on_ledge
	may_grab = false


func near_mound() -> bool:
	return motion == Motion.GROUND and not upper and absf(actor.anchor_x - MOUND_X) <= MOUND_RANGE


func start_dig() -> void:
	dig_state = Dig.DIGGING
	dig_duration = DIG_TIMES[shovel_level]
	dig_remaining = dig_duration
	actor.facing = 1.0 if actor.anchor_x <= MOUND_X else -1.0
	dig_x = MOUND_X - actor.facing * 31.0
	actor.crouching = false


func collect() -> void:
	dig_state = Dig.TAKEN
	queue_redraw()


func update_lighting() -> void:
	var viewport := get_viewport()
	var world_to_screen := viewport.get_canvas_transform()
	var source: Vector2 = actor.parts.hand.global_position
	if actor.cave_grip != Vector2.INF or dig_state == Dig.DIGGING:
		source = actor.parts.torso.global_position
	else:
		source.x += 17.0 * actor.facing
	var zoom: float = world_to_screen.x.length()
	light.set_shader_parameter("view_size", viewport.get_visible_rect().size)
	light.set_shader_parameter("lamp_position", world_to_screen * source)
	light.set_shader_parameter("mouth_x", (world_to_screen * Vector2.ZERO).x)
	light.set_shader_parameter("daylight_reach", DAYLIGHT_REACH * zoom)
	light.set_shader_parameter("lamp_radius", LAMP_RADII[lantern_level] * zoom)


func _draw() -> void:
	draw_texture(art, Vector2(0, ORIGIN_Y))
	if dig_state == Dig.TAKEN:
		return
	var floor_y := base_floor(MOUND_X)
	var at := Vector2(MOUND_X, floor_y)
	draw_set_transform(at)
	if dig_state in [Dig.MOUND, Dig.DIGGING]:
		draw_colored_polygon(PackedVector2Array([Vector2(-19, 1), Vector2(-13, -4),
			Vector2(-7, -6), Vector2(1, -11), Vector2(11, -8), Vector2(19, 0)]), Color("#5f4937"))
		draw_line(Vector2(-13, -4), Vector2(1, -10), Color("#8d7357"), 2)
		draw_line(Vector2(3, -9), Vector2(13, -5), Color("#a58a62"), 2)
		draw_rect(Rect2(-4, -4, 3, 2), Color("#92745a"))
		if dig_state == Dig.DIGGING:
			var phase := fposmod((dig_duration - dig_remaining) * 1.8 + .5, 1.0)
			for i in 4:
				var at_x := float(i * 5 - 8) * (1.0 + phase * 2.0)
				draw_rect(Rect2(at_x, -8.0 - sin(phase * PI) * (12.0 + i * 3.0), 2, 2), Color(.62, .48, .34, 1.0 - phase))
	else:
		draw_colored_polygon(PackedVector2Array([Vector2(-16, 0), Vector2(-10, 5),
			Vector2(11, 4), Vector2(18, 0), Vector2(12, -4), Vector2(-9, -4)]), Color("#392a24"))
		draw_texture_rect(find.texture, Rect2(-8, -11, 16, 12), false)
	draw_set_transform(Vector2.ZERO)
