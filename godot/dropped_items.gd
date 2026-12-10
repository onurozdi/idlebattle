extends Node2D

const FISH_ATLAS := preload("res://assets/lake-fish.webp")
const WATER_SPLASH := preload("res://water_splash.gd")
const RUN_SAVE := preload("res://run_save.gd")
const PICKUP_TIME := 30.0
const FADE_TIME := 1.0
const PICKUP_RANGE := 36.0
const GRAVITY := 680.0

class Drop:
	var item: Dictionary
	var at: Vector2
	var velocity: Vector2
	var angle := 0.0
	var spin := 0.0
	var surface_y: float
	var water: bool
	var settled := false
	var bounced := false
	var age := 0.0
	var size: Vector2
	var surface_at: Callable
	var reserved := false
	var hidden_from_floor := false

var drops: Array[Drop] = []
var horizontal_limits := Vector2(-INF, INF)
var walking_surface: Callable


func checkpoint() -> Array:
	var saved: Array = []
	for drop in drops:
		if not drop.water:
			saved.append({
				"item": RUN_SAVE.pack_item(drop.item), "at": drop.at, "velocity": drop.velocity,
				"angle": drop.angle, "spin": drop.spin, "surface_y": drop.surface_y,
				"settled": drop.settled, "bounced": drop.bounced, "age": drop.age, "size": drop.size,
			})
	return saved


func restore_checkpoint(saved: Array, cave_surface := Callable()) -> void:
	drops.clear()
	for entry in saved:
		var drop := Drop.new()
		drop.item = RUN_SAVE.unpack_item(entry.item)
		drop.at = entry.at
		drop.velocity = entry.velocity
		drop.angle = entry.angle
		drop.spin = entry.spin
		drop.surface_y = entry.surface_y
		drop.settled = entry.settled
		drop.bounced = entry.bounced
		drop.age = entry.age
		drop.size = entry.size
		drop.surface_at = walking_surface
		if cave_surface.is_valid():
			var above := absf(drop.surface_y - float(cave_surface.call(drop.at.x, false))) > 50.0
			drop.surface_at = cave_surface.bind(above)
		drops.append(drop)
	queue_redraw()


func throw_item(item: Dictionary, at: Vector2, direction: float, surface_y: float, water: bool, surface_at := Callable()) -> Drop:
	var drop := Drop.new()
	drop.item = item
	drop.at = at
	drop.velocity = Vector2(direction * (105.0 if water else 50.0), -52.0)
	drop.angle = -direction * .28
	drop.spin = direction * 7.4
	drop.surface_y = surface_y
	drop.water = water
	drop.surface_at = surface_at if surface_at.is_valid() else walking_surface
	var width := clampf(float(item.get("length", 24.0)), 18.0, 56.0)
	var region: Rect2 = item.get("region", Rect2())
	var aspect := region.size.y / region.size.x if region.has_area() else .67
	drop.size = Vector2(width, width * aspect)
	drops.append(drop)
	queue_redraw()
	return drop


func advance(delta: float) -> void:
	for index in range(drops.size() - 1, -1, -1):
		var drop := drops[index]
		if drop.settled:
			if drop.reserved:
				continue
			drop.age += delta
			var lifetime := WATER_SPLASH.DURATION if drop.water else PICKUP_TIME + FADE_TIME
			if drop.age >= lifetime:
				drops.remove_at(index)
			continue
		_advance_drop(drop, delta)
	queue_redraw()


func _advance_drop(drop: Drop, delta: float) -> void:
	drop.velocity.y += GRAVITY * delta
	drop.at += drop.velocity * delta
	if not drop.water:
		drop.at.x = clampf(drop.at.x, horizontal_limits.x, horizontal_limits.y)
		if drop.surface_at.is_valid():
			drop.surface_y = drop.surface_at.call(drop.at.x)
	drop.angle += drop.spin * delta
	var along := Vector2.from_angle(drop.angle) * drop.size.x * .5
	var across := Vector2(-along.normalized().y, along.normalized().x) * drop.size.y * _roll_scale(drop) * .5
	var lowest := (along if along.y >= 0.0 else -along) + (across if across.y >= 0.0 else -across)
	if drop.at.y + lowest.y < drop.surface_y:
		return
	if drop.water:
		drop.at.x += lowest.x
		drop.at.y = drop.surface_y
		drop.settled = true
	elif not drop.bounced:
		drop.at.y = drop.surface_y - lowest.y
		drop.velocity *= Vector2(.46, -.27)
		drop.spin *= .36
		drop.bounced = true
	else:
		drop.angle = 0.0 if cos(drop.angle) >= 0.0 else PI
		var slope := 0.0
		if drop.surface_at.is_valid():
			var span := drop.size.x * .5
			slope = atan2(drop.surface_at.call(drop.at.x + span) - drop.surface_at.call(drop.at.x - span), drop.size.x)
		drop.angle += slope
		drop.at.y = drop.surface_y - drop.size.y * .32 * cos(slope)
		drop.settled = true


func is_available(drop: Drop) -> bool:
	return drop != null and drops.has(drop) and drop.settled and not drop.water and drop.age < PICKUP_TIME


func nearest(at: float, floor_y := INF) -> Drop:
	var result: Drop
	var distance := PICKUP_RANGE
	for drop in drops:
		var gap := absf(drop.at.x - at)
		if not drop.reserved and gap <= distance and (floor_y == INF or absf(floor_y - drop.surface_y) < PICKUP_RANGE) and is_available(drop):
			result = drop
			distance = gap
	return result


func take(drop: Drop) -> void:
	drops.erase(drop)
	queue_redraw()


func _roll_scale(drop: Drop) -> float:
	return .64 if drop.settled else lerpf(.51, 1.0, absf(cos(drop.angle * 1.7)))


func _draw() -> void:
	for drop in drops:
		if drop.hidden_from_floor:
			continue
		if drop.water and drop.settled:
			WATER_SPLASH.draw(self, drop.at, drop.age, clampf(drop.size.x / 34.0, .72, 1.60))
			continue
		var fade := clampf(1.0 - (drop.age - PICKUP_TIME) / FADE_TIME, 0.0, 1.0)
		if not drop.water:
			draw_set_transform(Vector2(drop.at.x, drop.surface_y), 0.0, Vector2(1.0, .22))
			draw_circle(Vector2.ZERO, drop.size.x * .45, Color(.07, .07, .08, fade * .5))
		draw_set_transform(drop.at, drop.angle, Vector2(1.0, _roll_scale(drop)))
		var bounds := Rect2(-drop.size * .5, drop.size)
		var texture: Texture2D = drop.item.get("texture", FISH_ATLAS)
		var region: Rect2 = drop.item.get("region", Rect2())
		if region.has_area():
			draw_texture_rect_region(texture, bounds, region, Color(1, 1, 1, fade))
		elif drop.item.has("texture"):
			draw_texture_rect(texture, bounds, false, Color(1, 1, 1, fade))
		else:
			draw_rect(bounds, Color(.64, .45, .29, fade))
			draw_rect(bounds.grow(-1.0), Color(.86, .70, .48, fade), false)
		draw_set_transform(Vector2.ZERO)
