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
const LAMP_REACH := [0.0, 252.0, 360.0, 460.0]
const LAMP_SPREAD := [0.0, .40, .52, .58]
const LAMP_GLOW_RADIUS := 36.0
const FLASH_TIME := .075
const FLASH_RADIUS := 141.0
const METRE := preload("res://world_units.gd").METRE
const AMBIENT_REACH := METRE * 2.0
const DIG_GLIMPSE := METRE * .90
const SILHOUETTE_SIZE := Vector2i(192, 176)
const DIG_TIMES := [0.0, 3.2, 2.3, 1.4]
const JUMP_SPEED := 366.0
const GRAVITY := 1150.0
const GRAB_REACH := 114.0
const HANG_SETTLE := .18
const HANG_OFFSET := Vector2(-22, 94)
const CLIMB_DURATION := .66
const FLOOR_PROFILE := [
	Vector2(0, 542), Vector2(485, 542), Vector2(637, 591),
	Vector2(775, 637), Vector2(899, 680), Vector2(1265, 676),
	Vector2(1410, 640), Vector2(1500, 617), Vector2(1618, 611),
]

enum Motion { GROUND, AIR, HANG, CLIMB }
enum Dig { MOUND, DIGGING, EXPOSED, TAKEN }

class Mound:
	var x: float
	var state := Dig.MOUND
	var hidden := false

var actor: Node2D
var art: Texture2D
var shade: ColorRect
var light: ShaderMaterial
var silhouette_view: SubViewport
var silhouette_sources: Array[Sprite2D] = []
var silhouette_parts: Array[Sprite2D] = []
var feet_y := 0.0
var vertical_speed := 0.0
var motion := Motion.GROUND
var upper := false
var may_grab := false
var hang_time := 0.0
var hang_start := Vector2.ZERO
var climb_time := 0.0
var mounds: Array[Mound] = []
var active_mound: Mound
var dig_state: Dig:
	get:
		return active_mound.state if active_mound != null else Dig.MOUND
	set(value):
		if active_mound != null:
			active_mound.state = value
var dig_remaining := 0.0
var dig_duration := 0.0
var dig_x := 0.0
var lantern_level := 0
var shovel_level := 0
var lantern: Dictionary = {}
var prevent_auto_lantern := false
var shovel: Dictionary = {}
var find: Dictionary
var find_hidden: bool:
	get:
		return active_mound != null and active_mound.hidden
var flash_origin := Vector2.ZERO
var flash_left := 0.0


func _ready() -> void:
	art = load(ART_PATH)
	find = GEAR.cave_relic()
	if mounds.is_empty():
		set_mounds([MOUND_X], [])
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
	_make_silhouette()
	var rock := StaticBody2D.new()
	rock.collision_mask = 0
	add_child(rock)
	for i in range(1, FLOOR_PROFILE.size()):
		_add_rock_edge(rock, FLOOR_PROFILE[i - 1] + Vector2(0, ORIGIN_Y), FLOOR_PROFILE[i] + Vector2(0, ORIGIN_Y))
	_add_rock_edge(rock, LEDGE_START, LEDGE_END)
	_add_rock_edge(rock, LEDGE_START + Vector2(0, 24), LEDGE_END + Vector2(0, 24))
	_add_rock_edge(rock, LEDGE_START, LEDGE_START + Vector2(0, 24))
	_add_rock_edge(rock, LEDGE_END, LEDGE_END + Vector2(0, 24))
	_add_rock_edge(rock, Vector2(RIGHT, ORIGIN_Y + 130), Vector2(RIGHT, base_floor(RIGHT)))


func _add_rock_edge(rock: StaticBody2D, start: Vector2, end: Vector2) -> void:
	var edge := SegmentShape2D.new()
	edge.a = start
	edge.b = end
	var collision := CollisionShape2D.new()
	collision.shape = edge
	rock.add_child(collision)


func _make_silhouette() -> void:
	silhouette_view = SubViewport.new()
	silhouette_view.size = SILHOUETTE_SIZE
	silhouette_view.world_2d = World2D.new()
	silhouette_view.transparent_bg = true
	silhouette_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(silhouette_view)
	for body: RigidBody2D in actor.parts.values():
		silhouette_sources.append(body.get_node("Art/Sprite") as Sprite2D)
	silhouette_sources.append(actor.cave_prop)
	silhouette_sources.append(actor.cave_lamp_clip)
	for source in silhouette_sources:
		var part := Sprite2D.new()
		part.texture = source.texture
		part.centered = source.centered
		part.offset = source.offset
		silhouette_view.add_child(part)
		silhouette_parts.append(part)
	light.set_shader_parameter("player_mask", silhouette_view.get_texture())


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
	silhouette_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	prevent_auto_lantern = false
	reset_traversal()


func leave() -> void:
	hide()
	shade.hide()
	silhouette_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	actor.clear_cave_pose()


func reset_traversal() -> void:
	motion = Motion.GROUND
	upper = false
	may_grab = false
	vertical_speed = 0.0
	flash_left = 0.0
	if dig_state == Dig.DIGGING:
		dig_state = Dig.MOUND
		queue_redraw()
	feet_y = base_floor(SPAWN_X)
	actor.anchor_x = SPAWN_X
	actor.move_speed = 0.0
	actor.facing = 1.0
	actor.walking_surface = base_floor
	actor.clear_cave_pose()


func set_mounds(positions: Array, states: Array) -> void:
	mounds.clear()
	for i in positions.size():
		var mound := Mound.new()
		mound.x = float(positions[i])
		if i < states.size():
			var saved := int(states[i])
			if saved in [Dig.EXPOSED, Dig.TAKEN]:
				mound.state = saved as Dig
		mounds.append(mound)
	active_mound = mounds[0] if not mounds.is_empty() else null
	queue_redraw()


func mound_states() -> Array:
	var states: Array = []
	for mound in mounds:
		states.append(mound.state if mound.state != Dig.DIGGING else Dig.MOUND)
	return states


func advance(delta: float, movement: float, jump: bool, bag_open: bool, health: int, running := false) -> void:
	flash_left = maxf(0.0, flash_left - delta)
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
		elif hang_time >= HANG_SETTLE and (jump or movement > .2):
			motion = Motion.CLIMB
			climb_time = 0.0
	var lining_up: bool = digging and absf(actor.anchor_x - dig_x) > .5
	if digging and not lining_up and not bag_open:
		actor.anchor_x = dig_x
		actor.move_speed = 0.0
		dig_remaining = maxf(0.0, dig_remaining - delta)
		if dig_remaining <= 0.0:
			dig_state = Dig.EXPOSED
		queue_redraw()
	var pinned := motion in [Motion.HANG, Motion.CLIMB]
	var axis := 0.0 if bag_open or digging or pinned else movement
	if lining_up and not bag_open:
		axis = signf(dig_x - actor.anchor_x) * .43
	sync_held_tools()
	actor.cave_dig_phase = (dig_duration - dig_remaining) * 1.8 if dig_state == Dig.DIGGING and not lining_up else -1.0
	actor.advance(delta, axis, LEFT, RIGHT, health, _resolve_motion, running and not digging)


func sync_held_tools() -> void:
	var digging := dig_state == Dig.DIGGING
	var holding_lantern: bool = not lantern.is_empty() and (actor.held_prop.texture == lantern.texture
		or (actor.empty_handed() and not prevent_auto_lantern))
	actor.cave_lamp = lantern if holding_lantern and not digging else {}
	actor.cave_tool = shovel if digging else actor.cave_lamp


func hands_busy() -> bool:
	return motion in [Motion.HANG, Motion.CLIMB] or dig_state == Dig.DIGGING


func _resolve_motion(previous_x: float, delta: float) -> void:
	var x: float = actor.anchor_x
	if dig_state == Dig.DIGGING and (previous_x - dig_x) * (x - dig_x) <= 0.0:
		x = dig_x
		actor.anchor_x = x
		actor.move_speed = 0.0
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
			if may_grab and x >= LEDGE_START.x - 39.0 and x <= LEDGE_START.x + 4.0 \
					and x >= previous_x and feet_y > LEDGE_START.y + 36.0 \
					and feet_y <= LEDGE_START.y + GRAB_REACH:
				motion = Motion.HANG
				hang_time = 0.0
				vertical_speed = 0.0
				actor.move_speed = 0.0
				actor.facing = 1.0
				hang_start = Vector2(actor.anchor_x, feet_y)
			elif on_shelf and previous_y <= shelf_y + 1.0 and feet_y >= shelf_y:
				_land(shelf_y, true)
			elif feet_y >= base_floor(x):
				_land(base_floor(x), false)
		Motion.HANG:
			var settled := hang_start.lerp(LEDGE_START + HANG_OFFSET, smoothstep(0.0, HANG_SETTLE, hang_time))
			actor.anchor_x = settled.x
			feet_y = settled.y
		Motion.CLIMB:
			climb_time += delta
			var fraction := clampf(climb_time / CLIMB_DURATION, 0.0, 1.0)
			actor.anchor_x = LEDGE_START.x + lerpf(HANG_OFFSET.x, 27.0, smoothstep(.24, .92, fraction))
			feet_y = LEDGE_START.y + lerpf(HANG_OFFSET.y, -1.0, smoothstep(0.0, .91, fraction))
			if fraction >= 1.0:
				_land(ledge_floor(actor.anchor_x), true)
	actor.walking_surface = ledge_floor if upper else base_floor
	actor.cave_feet = feet_y if motion != Motion.GROUND else INF
	actor.cave_grip = LEDGE_START if motion in [Motion.HANG, Motion.CLIMB] else Vector2.INF
	actor.cave_hang_swing = sin(hang_time * 13.0) * exp(-hang_time * 4.5) if motion == Motion.HANG else 0.0
	actor.cave_climb = climb_time / CLIMB_DURATION if motion == Motion.CLIMB else -1.0


func _land(y: float, on_ledge: bool) -> void:
	motion = Motion.GROUND
	feet_y = y
	vertical_speed = 0.0
	upper = on_ledge
	may_grab = false


func near_mound() -> bool:
	if motion != Motion.GROUND or upper:
		return false
	for mound in mounds:
		if mound.state != Dig.TAKEN and absf(actor.anchor_x - mound.x) <= MOUND_RANGE:
			active_mound = mound
			return true
	return false


func start_dig() -> void:
	dig_state = Dig.DIGGING
	prevent_auto_lantern = true
	dig_duration = DIG_TIMES[shovel_level]
	dig_remaining = dig_duration
	actor.facing = 1.0 if actor.anchor_x <= active_mound.x else -1.0
	dig_x = active_mound.x - actor.facing * 31.0
	actor.crouching = false


func collect() -> void:
	dig_state = Dig.TAKEN
	queue_redraw()


func hide_find(hidden: bool) -> void:
	if active_mound != null:
		active_mound.hidden = hidden
	queue_redraw()


func muzzle_flash(at: Vector2) -> void:
	flash_origin = at
	flash_left = FLASH_TIME


func update_lighting() -> void:
	var viewport := get_viewport()
	var world_to_screen := viewport.get_canvas_transform()
	var lamp: Sprite2D = actor.cave_lamp_sprite()
	var zoom: float = world_to_screen.x.length()
	light.set_shader_parameter("view_size", viewport.get_visible_rect().size)
	if lamp != null:
		var facing := -1.0 if lamp.flip_h else 1.0
		var source := lamp.to_global(Vector2(lamp.texture.get_width() * .45 * facing, 0))
		var direction := (world_to_screen.basis_xform(Vector2(facing, 0).rotated(lamp.global_rotation))).normalized()
		light.set_shader_parameter("lamp_position", world_to_screen * source)
		light.set_shader_parameter("lamp_direction", direction)
	light.set_shader_parameter("lamp_reach", LAMP_REACH[lantern_level] * zoom if lamp != null else 0.0)
	light.set_shader_parameter("lamp_spread", LAMP_SPREAD[lantern_level])
	light.set_shader_parameter("lamp_glow_radius", LAMP_GLOW_RADIUS * zoom)
	light.set_shader_parameter("mouth_x", (world_to_screen * Vector2.ZERO).x)
	light.set_shader_parameter("daylight_reach", DAYLIGHT_REACH * zoom)
	light.set_shader_parameter("flash_position", world_to_screen * flash_origin)
	light.set_shader_parameter("flash_radius", FLASH_RADIUS * zoom)
	light.set_shader_parameter("flash_strength", .93 * ease(flash_left / FLASH_TIME, 2.2))
	var player: Vector2 = actor.parts.torso.global_position + Vector2(0, 18)
	light.set_shader_parameter("player_position", world_to_screen * player)
	light.set_shader_parameter("ambient_radius", AMBIENT_REACH * zoom)
	light.set_shader_parameter("dig_radius", DIG_GLIMPSE * zoom if dig_state == Dig.DIGGING else 0.0)
	_update_silhouette(world_to_screen)


func _update_silhouette(world_to_screen: Transform2D) -> void:
	var center: Vector2 = actor.parts.torso.global_position
	var mask_origin := center.round() - Vector2(SILHOUETTE_SIZE) * .5
	for i in silhouette_parts.size():
		var source := silhouette_sources[i]
		var part := silhouette_parts[i]
		var pose := source.global_transform
		pose.origin -= mask_origin
		part.transform = pose
		part.flip_h = source.flip_h
		part.visible = source.is_visible_in_tree()
		if part.texture != source.texture:
			part.texture = source.texture
	light.set_shader_parameter("player_mask_origin", world_to_screen * mask_origin)
	light.set_shader_parameter("player_mask_size", world_to_screen.basis_xform(Vector2(SILHOUETTE_SIZE)))


func _draw() -> void:
	draw_texture(art, Vector2(0, ORIGIN_Y))
	for mound in mounds:
		if mound.state != Dig.TAKEN:
			_draw_mound(mound)
	draw_set_transform(Vector2.ZERO)


func _draw_mound(mound: Mound) -> void:
	draw_set_transform(Vector2(mound.x, base_floor(mound.x)))
	if mound.state in [Dig.MOUND, Dig.DIGGING]:
		draw_colored_polygon(PackedVector2Array([Vector2(-19, 1), Vector2(-13, -4),
			Vector2(-7, -6), Vector2(1, -11), Vector2(11, -8), Vector2(19, 0)]), Color("#5f4937"))
		draw_line(Vector2(-13, -4), Vector2(1, -10), Color("#8d7357"), 2)
		draw_line(Vector2(3, -9), Vector2(13, -5), Color("#a58a62"), 2)
		draw_rect(Rect2(-4, -4, 3, 2), Color("#92745a"))
		if mound.state == Dig.DIGGING:
			var phase := fposmod((dig_duration - dig_remaining) * 1.8 + .5, 1.0)
			for i in 4:
				var at_x := float(i * 5 - 8) * (1.0 + phase * 2.0)
				draw_rect(Rect2(at_x, -8.0 - sin(phase * PI) * (12.0 + i * 3.0), 2, 2), Color(.62, .48, .34, 1.0 - phase))
	else:
		draw_colored_polygon(PackedVector2Array([Vector2(-16, 0), Vector2(-10, 5),
			Vector2(11, 4), Vector2(18, 0), Vector2(12, -4), Vector2(-9, -4)]), Color("#392a24"))
		if not mound.hidden:
			draw_texture_rect(find.texture, Rect2(-8, -11, 16, 12), false)
