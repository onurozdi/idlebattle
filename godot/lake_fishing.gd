extends Node2D

signal leave_requested
signal fishing_notice(message: String)

const FISH_ATLAS := preload("res://assets/lake-fish.webp")
const INVENTORY_ART := preload("res://assets/inventory-art.webp")
const FISH_FIGHT := preload("res://fish_fight.gd")
const FISHING_BACKPACK := preload("res://fishing_backpack.gd")
const STARTER_GEAR := preload("res://starter_gear.gd")
const WATER_SPLASH := preload("res://water_splash.gd")
const CAST_SURFACE_Y := 468.0
const LAND_SURFACE_Y := 449.0
const OPEN_WATER_LEFT := 500.0
const CAST_RANGE := 294.0
const CAST_ARC_HEIGHT := 76.0
const LAND_NEAR := 95.0
const HANG_LENGTH := 49.0
const SWING_GRAVITY := 640.0
const LIFTED_FISH_SCALE := 1.12
const LINE_RELEASE := .49
const HOOK_WINDOW := 1.1
const HOOK_DURATION := .32
const FIRST_BITE_DELAY := Vector2(7.0, 13.0)
const NEXT_BITE_DELAY := Vector2(4.0, 8.0)
const BITE_CHANCE := .55
const EMPTY_REEL_SPEED := .55
const RETRIEVE_DURATION := .24
const LINE_WARNING_DURATION := 1.5
const SLACK_WARNING_DELAY := 1.0
const LAND_DURATION := .54
const RELEASE_SPLASH_DURATION := WATER_SPLASH.DURATION
const RIPPLE_LIFETIME := .88
const RIPPLE_SPACING := 6.0
const METER_BORDER := Color("#f1c674")
const METER_ALERT := Color("#ff4848")
const PERCH_SIZES := [
	{"length": 20.0, "kg": .24, "run_force": 28.0, "run_speed": 56.0, "run_seconds": .54},
	{"length": 29.0, "kg": .66, "run_force": 70.0, "run_speed": 92.0, "run_seconds": .90},
	{"length": 38.0, "kg": 1.45, "run_force": 95.0, "run_speed": 140.0, "run_seconds": 1.28},
]
const FISH := [
	{"label": "Lake Perch", "preferred_rod": 1, "chance": 55.0, "fight": .12, "length": 28.0, "kg": .65, "value_per_cell": 14, "inventory_shape": [Vector2i.ZERO], "region": Rect2(55, 210, 530, 290), "icon_region": Rect2(234, 78, 106, 71), "size_tuning": PERCH_SIZES},
	{"label": "Lake Trout", "preferred_rod": 2, "chance": 30.0, "fight": .32, "length": 39.0, "kg": 1.45, "value_per_cell": 24, "inventory_shape": [Vector2i.ZERO, Vector2i.RIGHT], "region": Rect2(697, 237, 644, 251), "icon_region": Rect2(234, 154, 106, 59)},
	{"label": "Northern Pike", "preferred_rod": 3, "chance": 15.0, "fight": .57, "length": 51.0, "kg": 3.90, "value_per_cell": 38, "inventory_shape": [Vector2i.ZERO, Vector2i.RIGHT, Vector2i(2, 0)], "region": Rect2(1420, 256, 719, 228), "icon_region": Rect2(234, 218, 106, 52)},
]
const SIZES := [
	{"label": "Small", "level": 1, "chance": .58, "length_scale": .78, "weight_scale": .54, "rarity_bonus": 1.0, "icon_scale": .68},
	{"label": "Medium", "level": 2, "chance": .34, "length_scale": 1.0, "weight_scale": 1.0, "rarity_bonus": 1.25, "icon_scale": .84},
	{"label": "Trophy", "level": 3, "chance": .08, "length_scale": 1.28, "weight_scale": 1.95, "rarity_bonus": 1.65, "icon_scale": 1.0},
]

enum Phase { READY, CASTING, WAITING, BITE, SETTING, REELING, LANDING, CAUGHT, RELEASING, RETRIEVING }

var actor: Node2D
var active := false
var phase := Phase.READY
var time := 0.0
var elapsed := 0.0
var wait_time := 0.0
var valid_cast := false
var retrieve_automatically := false
var level := 1
var fish: Dictionary = {}
var rng := RandomNumberGenerator.new()
var held: Dictionary = {}
var pulse := 0.0
var progress := 0.0
var tension := 0.0
var overload_time := 0.0
var slack_time := 0.0
var pulling := false
var cast_direction := 1.0
var cast_point := Vector2.ZERO
var cast_offshore := FISH_FIGHT.CAST_OFFSHORE
var landing_point := Vector2.ZERO
var flight_origin := Vector2.ZERO
var line_end := Vector2.ZERO
var splash := 0.0
var release_splash_age := RELEASE_SPLASH_DURATION
var release_splash_at := Vector2.ZERO
var release_splash_scale := 1.0
var wake_ripples: Array[Vector3] = []
var last_ripple := Vector2.INF
var line_length := 0.0
var line_start_length := 0.0
var swing_angle := 0.0
var swing_speed := 0.0
var previous_tip := Vector2.ZERO
var previous_tip_speed := Vector2.ZERO
var release_origin := Vector2.ZERO
var fight := FISH_FIGHT.new()
var drag_index := 1

var ui: CanvasLayer
var action_button: Button
var secondary_button: Button
var rod_label: Label
var prompt: Label
var tension_meter: ProgressBar
var reel_meter: ProgressBar
var meter_panel: PanelContainer
var meter_fill: StyleBoxFlat
var tension_outline: StyleBoxFlat
var drag_row: PanelContainer
var drag_button: Button
var distance_label: Label
var backpack: Panel


func _ready() -> void:
	z_index = 8
	rng.randomize()
	_make_ui()
	hide()
	ui.hide()


func enter(angler: Node2D, shore_has_water: bool) -> bool:
	if not angler.rod_in_hand or not angler.cast():
		return false
	actor = angler
	active = true
	actor.move_speed = 0.0
	level = int(backpack.held_item().get("level", 1))
	drag_index = int(backpack.held_item().get("drag_index", 1))
	actor.rod.set_level(level)
	release_splash_age = RELEASE_SPLASH_DURATION
	_reset_line()
	cast_direction = actor.facing
	var x: float = actor.anchor_x
	var end_x := x + cast_direction * CAST_RANGE
	valid_cast = shore_has_water and minf(x, end_x) > OPEN_WATER_LEFT and maxf(x, end_x) < actor.STAGE_RIGHT
	cast_point = Vector2(end_x, CAST_SURFACE_Y if valid_cast else actor.GROUND)
	landing_point = Vector2(x + cast_direction * LAND_NEAR, LAND_SURFACE_Y)
	_set_phase(Phase.CASTING)
	show()
	return true


func leave(close_bag := true) -> void:
	if not active:
		return
	active = false
	phase = Phase.READY
	time = 0.0
	held.clear()
	actor.fishing_stance = false
	actor.cast_time = -1.0
	actor.rod_lift = 0.0
	actor.rod_load = 0.0
	actor.reel_turn = 0.0
	if close_bag:
		backpack.close()
	visible = release_splash_age < RELEASE_SPLASH_DURATION
	ui.hide()
	leave_requested.emit()


func _process(delta: float) -> void:
	if not active and release_splash_age < RELEASE_SPLASH_DURATION:
		release_splash_age = minf(RELEASE_SPLASH_DURATION, release_splash_age + delta)
		queue_redraw()
		if release_splash_age >= RELEASE_SPLASH_DURATION:
			hide()


func set_action_input(source: Variant, down: bool) -> void:
	if not down:
		held.erase(source)
	elif not held.has(source):
		held[source] = true
		interact()


func interact() -> void:
	if backpack.visible:
		return
	match phase:
		Phase.WAITING: pulse = .19
		Phase.BITE:
			if fish.is_empty():
				fish = size_catch(select_fish(level, rng.randf()), rng.randf())
			retrieve_automatically = false
			_set_phase(Phase.SETTING)
		Phase.REELING:
			pulse = .19
		Phase.CAUGHT:
			backpack.open_catch(fish)


func secondary_action() -> void:
	if backpack.visible:
		backpack.close()
	elif phase in [Phase.WAITING, Phase.BITE]:
		retrieve_automatically = true
		if phase == Phase.BITE:
			_wait_for_bite(NEXT_BITE_DELAY, "Retrieving line")
		else:
			prompt.text = "Retrieving line"
	elif phase == Phase.REELING:
		_finish("Line cut")
	elif phase == Phase.CAUGHT:
		release_origin = suspended_fish_position()
		line_end = release_origin
		_set_phase(Phase.RELEASING)


func stop_fishing() -> void:
	if phase in [Phase.WAITING, Phase.BITE, Phase.CAUGHT, Phase.REELING]:
		secondary_action()
	elif phase == Phase.CASTING:
		_finish("")


func toggle_bag() -> void:
	if phase == Phase.READY or phase == Phase.CAUGHT:
		backpack.toggle()


static func select_fish(rod_level: int, sample: float) -> Dictionary:
	var total := 0.0
	for species in FISH:
		total += _species_chance(species, rod_level)
	var roll := sample * total
	for species in FISH:
		roll -= _species_chance(species, rod_level)
		if roll < 0.0:
			return species
	return FISH.back()


static func _species_chance(species: Dictionary, rod_level: int) -> float:
	return species.chance * pow(.25, maxi(0, species.preferred_rod - rod_level))


static func size_catch(species: Dictionary, sample: float) -> Dictionary:
	var size: Dictionary = SIZES.back()
	for option in SIZES:
		sample -= option.chance
		if sample < 0.0:
			size = option
			break
	var catch_data := species.duplicate()
	catch_data.icon_texture = INVENTORY_ART
	catch_data.size_label = size.label
	catch_data.level = size.level
	catch_data.length_scale = size.length_scale
	catch_data.length = species.length * size.length_scale
	catch_data.kg = snappedf(species.kg * size.weight_scale, .01)
	catch_data.cells = species.inventory_shape.size()
	catch_data.icon_scale = size.icon_scale
	catch_data.price = roundi(species.value_per_cell * catch_data.cells * size.rarity_bonus)
	if species.has("size_tuning"):
		catch_data.merge(species.size_tuning[size.level - 1], true)
	else:
		var run: Dictionary = PERCH_SIZES[size.level - 1]
		var species_grade: int = species.preferred_rod - 1
		catch_data.run_force = run.run_force + 8.0 * species_grade
		catch_data.run_speed = run.run_speed + 9.0 * species_grade
		catch_data.run_seconds = run.run_seconds + .12 * species_grade
	return catch_data


func _catch_summary() -> String:
	return "%s · %s Lv. %d · %.2f kg · $%d" % [fish.label, fish.size_label, fish.level, fish.kg, fish.price]


func _wait_for_bite(delay: Vector2, message := "") -> void:
	fish = {}
	wait_time = rng.randf_range(delay.x, delay.y)
	_set_phase(Phase.WAITING)
	if not message.is_empty():
		prompt.text = message


func _wait_on_water(delta: float) -> void:
	pulling = not held.is_empty() or pulse > 0.0 or retrieve_automatically
	if pulling:
		var route_scale := maxf(1.0, Vector2(cast_point.x - landing_point.x, cast_offshore - FISH_FIGHT.LAND_OFFSHORE).length() / 235.0)
		progress = minf(progress + delta * EMPTY_REEL_SPEED / route_scale, 1.0)
	_update_line_contact()
	if progress >= 1.0:
		_set_phase(Phase.RETRIEVING)
	elif time >= wait_time:
		if rng.randf() < BITE_CHANCE:
			_set_phase(Phase.BITE)
		else:
			time = 0.0
			wait_time = rng.randf_range(NEXT_BITE_DELAY.x, NEXT_BITE_DELAY.y)


func advance(delta: float) -> void:
	time += delta
	elapsed += delta
	splash = maxf(0.0, splash - delta)
	release_splash_age = minf(RELEASE_SPLASH_DURATION, release_splash_age + delta)
	_age_wake(delta)
	pulse = maxf(0.0, pulse - delta)
	pulling = false
	match phase:
		Phase.CASTING:
			if time >= LINE_RELEASE:
				if time - delta < LINE_RELEASE:
					flight_origin = actor.rod.line_tip()
				var flight := clampf(inverse_lerp(LINE_RELEASE, actor.CAST_LENGTH, time), 0.0, 1.0)
				line_end = flight_origin.lerp(cast_point, flight) - Vector2(0.0, sin(flight * PI) * CAST_ARC_HEIGHT)
			if time >= actor.CAST_LENGTH:
				if not valid_cast:
					_finish("No fishing spot")
					return
				actor.fishing_stance = true
				splash = .36
				_wait_for_bite(FIRST_BITE_DELAY)
				ui.show()
		Phase.WAITING:
			_wait_on_water(delta)
		Phase.BITE:
			line_end = cast_point.lerp(landing_point, progress) + Vector2(sin(time * 32.0) * 3.0, 4.0 + sin(time * 27.0) * 5.0)
			if time >= HOOK_WINDOW:
				_wait_for_bite(NEXT_BITE_DELAY, "Missed the bite")
		Phase.SETTING:
			if time >= HOOK_DURATION:
				_set_phase(Phase.REELING)
		Phase.REELING:
			_reel(delta)
		Phase.LANDING:
			line_length = lerpf(line_start_length, HANG_LENGTH, smoothstep(0.0, LAND_DURATION, time))
			_advance_swing(delta)
			if time >= LAND_DURATION:
				_set_phase(Phase.CAUGHT)
		Phase.CAUGHT:
			_advance_swing(delta)
		Phase.RELEASING:
			line_end = release_origin + Vector2(cast_direction * 84.0 * time, (SWING_GRAVITY * .5 * time - 20.0) * time)
			var tail: Vector2 = line_end + Vector2.from_angle(_fish_angle()) * fish.length * LIFTED_FISH_SCALE * .88
			var contact := tail if tail.y > line_end.y else line_end
			if contact.y >= landing_point.y and release_splash_age >= RELEASE_SPLASH_DURATION:
				release_splash_age = 0.0
				release_splash_at = Vector2(contact.x, landing_point.y)
				release_splash_scale = clampf(fish.length / 34.0, .72, 1.60)
			if line_end.y >= landing_point.y:
				_finish("Fish released")
		Phase.RETRIEVING:
			line_end = landing_point.lerp(actor.rod.line_tip(), smoothstep(0.0, RETRIEVE_DURATION, time))
			if time >= RETRIEVE_DURATION:
				_finish("")
	if not active:
		return
	var lifting := phase == Phase.LANDING or phase == Phase.CAUGHT
	var target_lift := .76 if lifting else (.44 if pulling else 0.0)
	if phase == Phase.SETTING:
		target_lift = sin(PI * clampf(time / HOOK_DURATION, 0.0, 1.0))
	actor.rod_lift = move_toward(actor.rod_lift, target_lift, delta * 7.0)
	var load := tension / 100.0 if phase == Phase.REELING else (.29 if lifting else 0.0)
	actor.rod_load = move_toward(actor.rod_load, load, delta * 4.0)
	if pulling:
		actor.reel_turn = fposmod(actor.reel_turn + delta * 17.0, TAU)
	_update_meters()
	queue_redraw()


func _reel(delta: float) -> void:
	pulling = not held.is_empty() or pulse > 0.0
	var resistance := maxf(0.0, fish.fight - (level - 1) * .14)
	var shortage := maxi(0, fish.level - level)
	var advantage := maxi(0, level - fish.level)
	var surge := maxf(0.0, sin(time * 3.0)) * 13.0
	var pull_load := (19.0 + surge + resistance * 25.0) * (1.0 + shortage * 1.25) * (1.0 - advantage * .18)
	var load_rate := pull_load if pulling else -34.0 + surge * .4 - advantage * 4.0
	var was_overloaded := tension >= 100.0
	var was_slack := tension == 0.0
	if fish.has("run_force"):
		fight.advance_burst(delta, fish.run_seconds, cast_direction, rng)
		if fight.burst_left > 0.0:
			var limit: float = FISH_FIGHT.DRAG_LIMITS[drag_index]
			var force := _fish_force()
			var target := minf(limit, force)
			var previous := tension
			tension = move_toward(tension, target, delta * (160.0 if tension < target else 45.0))
			if pulling:
				tension = maxf(tension, previous)
				load_rate = pull_load
			else:
				load_rate = 0.0
	tension = clampf(tension + delta * load_rate, 0.0, 100.0)
	if tension >= 100.0:
		pulse = 0.0
		if was_overloaded:
			overload_time += delta
		if overload_time >= LINE_WARNING_DURATION:
			_finish("Line snapped")
			return
	else:
		overload_time = 0.0
	if tension == 0.0:
		if was_slack:
			slack_time += delta
		if slack_time >= SLACK_WARNING_DELAY + LINE_WARNING_DURATION:
			_fish_escaped("Fish escaped")
			return
	else:
		slack_time = 0.0
	var pull_speed := 0.0
	if pulling and tension < 100.0:
		pull_speed = (.34 - resistance * .15) * (1.0 - shortage * .24) * (1.0 + advantage * .22)
	if fish.has("run_force"):
		var limit := drag_limit()
		var running := fight.burst_left > 0.0
		fight.payout_speed = _payout_speed(limit) if running and tension >= limit else 0.0
		if fight.opening_run or (running and fish.level == 3 and shortage > 0 and _fish_force() > limit):
			pull_speed = 0.0
		progress = fight.move(delta, pull_speed)
		line_end = fight.surface(LAND_SURFACE_Y)
		if fight.reaches_shore(OPEN_WATER_LEFT, actor.STAGE_RIGHT):
			_fish_escaped("Fish escaped · Reached shore")
			return
		if fight.distance() >= FISH_FIGHT.MAX_DISTANCE:
			_fish_escaped("Fish escaped · 20 m")
			return
		_record_wake(pulling or running, running)
	else:
		progress = minf(progress + delta * pull_speed, 1.0)
		_update_line_contact()
	if progress >= 1.0:
		splash = .32
		previous_tip = actor.rod.line_tip()
		previous_tip_speed = Vector2.ZERO
		var offset := line_end - previous_tip
		line_start_length = offset.length()
		line_length = line_start_length
		swing_angle = atan2(offset.x, offset.y)
		swing_speed = -.85 * cast_direction
		_set_phase(Phase.LANDING)


func _update_line_contact() -> void:
	line_end = cast_point.lerp(landing_point, progress)
	_record_wake(pulling)


func _record_wake(moving: bool, splash_in_place := false) -> void:
	var splash_due: bool = splash_in_place and (wake_ripples.is_empty() or wake_ripples.back().z >= .22)
	if moving and (splash_due or last_ripple == Vector2.INF or last_ripple.distance_to(line_end) >= RIPPLE_SPACING):
		wake_ripples.append(Vector3(line_end.x, line_end.y, 0.0))
		last_ripple = line_end


func _fish_force() -> float:
	return fish.run_force + (3 - level) * 9.0


func _payout_speed(limit: float) -> float:
	var opening_scale := 1.4 if fight.opening_run else 1.0
	return fish.run_speed * opening_scale * maxf(0.0, _fish_force() - limit) / 100.0


func _fish_escaped(message: String) -> void:
	if fish.has("run_force"):
		fight.at = fight.angler + (fight.at - fight.angler).limit_length(FISH_FIGHT.MAX_DISTANCE - 2.0)
		fight.at.x = clampf(fight.at.x, OPEN_WATER_LEFT + 2.0, actor.STAGE_RIGHT - 2.0)
		fight.at.y = maxf(fight.at.y, 2.0)
		cast_point = fight.surface(LAND_SURFACE_Y)
		cast_offshore = fight.at.y
		line_end = cast_point
		progress = 0.0
	pulse = 0.0
	tension = 12.0
	slack_time = 0.0
	_wait_for_bite(NEXT_BITE_DELAY, message)


func _advance_swing(delta: float) -> void:
	var tip: Vector2 = actor.rod.line_tip()
	var tip_speed := (tip - previous_tip) / delta
	var tip_acceleration := ((tip_speed - previous_tip_speed) / delta).limit_length(520.0)
	var tangent := Vector2(cos(swing_angle), -sin(swing_angle))
	var force := (Vector2(0, SWING_GRAVITY) - tip_acceleration).dot(tangent)
	swing_speed += (force / line_length - 2.2 * swing_speed) * delta
	swing_angle = clampf(swing_angle + swing_speed * delta, -1.35, 1.35)
	previous_tip = tip
	previous_tip_speed = tip_speed


func _age_wake(delta: float) -> void:
	for index in range(wake_ripples.size() - 1, -1, -1):
		wake_ripples[index].z += delta
		if wake_ripples[index].z >= RIPPLE_LIFETIME:
			wake_ripples.remove_at(index)


func suspended_fish_position() -> Vector2:
	return actor.rod.line_tip() + Vector2(sin(swing_angle), cos(swing_angle)) * line_length


func fish_visible() -> bool:
	if phase == Phase.LANDING or phase == Phase.CAUGHT:
		return suspended_fish_position().y + fish.length * LIFTED_FISH_SCALE < landing_point.y
	return phase == Phase.RELEASING and line_end.y < landing_point.y


func _set_phase(next: Phase) -> void:
	phase = next
	time = 0.0
	if phase == Phase.REELING and fish.has("run_force"):
		fight.begin(actor.anchor_x, Vector2(cast_point.x, cast_offshore), landing_point.x, progress, fish.level == 3, rng)
	_refresh_ui()


func _reset_line(message := "") -> void:
	fish = {}
	progress = 0.0
	cast_offshore = FISH_FIGHT.CAST_OFFSHORE
	tension = 12.0
	overload_time = 0.0
	slack_time = 0.0
	pulse = 0.0
	retrieve_automatically = false
	wake_ripples.clear()
	last_ripple = Vector2.INF
	_set_phase(Phase.READY)
	if not message.is_empty():
		prompt.text = message


func _finish(message: String, close_bag := true) -> void:
	_reset_line(message)
	leave(close_bag)
	if not message.is_empty():
		fishing_notice.emit(message)


func _draw() -> void:
	if release_splash_age < RELEASE_SPLASH_DURATION:
		WATER_SPLASH.draw(self, release_splash_at, release_splash_age, release_splash_scale)
	if not active or phase == Phase.READY or (phase == Phase.CASTING and time < LINE_RELEASE):
		return
	var tip: Vector2 = actor.rod.line_tip()
	_draw_wake()
	var suspended := phase == Phase.LANDING or phase == Phase.CAUGHT
	if suspended:
		draw_line(tip, suspended_fish_position(), Color("#e9e1cddc"), 1.1, true)
	elif phase != Phase.RELEASING:
		var line := PackedVector2Array()
		var slack := 8.0 * (1.0 - tension / 100.0) if phase == Phase.WAITING else 2.5
		for point in 17:
			var fraction := float(point) / 16.0
			line.append(tip.lerp(line_end, fraction) + Vector2(0.0, sin(fraction * PI) * slack))
		draw_polyline(line, Color("#e9e1cddc"), 1.1, true)
	if fish_visible():
		_draw_fish()
	elif phase in [Phase.CASTING, Phase.WAITING, Phase.BITE, Phase.SETTING, Phase.RETRIEVING]:
		draw_line(line_end + Vector2(0, -5), line_end + Vector2(0, 3), Color("#fff0b4"), 2.0)
		draw_rect(Rect2(line_end - Vector2(2, 2), Vector2(4, 4)), Color("#e3764f"))
	var surface := landing_point if phase == Phase.LANDING else cast_point.lerp(landing_point, progress)
	if splash > 0.0 or phase == Phase.BITE:
		var radius := 4.0 + 15.0 * (1.0 - splash / .36) if splash > 0.0 else 6.0 + fposmod(time * 38.0, 12.0)
		draw_set_transform(surface, 0.0, Vector2(1.0, .31))
		draw_arc(Vector2.ZERO, radius, 0.0, TAU, 25, Color("#cae6d99c"), 1.3, true)
		draw_set_transform(Vector2.ZERO)


func _draw_wake() -> void:
	for ripple in wake_ripples:
		var age := ripple.z / RIPPLE_LIFETIME
		var opacity := pow(1.0 - age, 1.45)
		var center := Vector2(ripple.x, ripple.y)
		var radius := lerpf(7.0, 32.0, pow(age, .76))
		var phase_offset := ripple.x * .19 + ripple.y * .12
		_draw_wave_crest(center + Vector2(0, 2), Vector2(radius, radius * .3), Vector2(.06, 3.02),
			phase_offset, Color(.025, .21, .25, opacity * .66), 2.2)
		_draw_wave_crest(center, Vector2(radius, radius * .3), Vector2(.12, 2.9),
			phase_offset, Color(.65, .90, .91, opacity * .92), 1.35)
		_draw_wave_crest(center, Vector2(radius * .92, radius * .24), Vector2(3.44, 5.88),
			phase_offset, Color(.31, .68, .75, opacity * .68), 1.0)
		for bead in 4:
			var angle := fposmod(phase_offset + float(bead) * 1.49, TAU)
			var spread := radius * (.61 + bead * .12)
			var crest := center + Vector2(cos(angle) * spread, sin(angle) * spread * .28)
			var shimmer := .65 + .35 * sin(elapsed * 14.0 + phase_offset + bead)
			draw_rect(Rect2(crest.round(), Vector2(2 + bead % 2, 1)), Color(.85, 1.0, .97, opacity * shimmer))
	var running := phase == Phase.REELING and fight.burst_left > 0.0
	if (phase in [Phase.WAITING, Phase.REELING] and pulling) or running:
		var wake_center := line_end
		var edge := Vector2(15.0 + tension * .09, 4.7)
		draw_set_transform(wake_center, 0.0, Vector2(1.0, .31))
		draw_circle(Vector2.ZERO, edge.x, Color(.15, .47, .56, .23))
		draw_set_transform(Vector2.ZERO)
		_draw_wave_crest(wake_center, edge, Vector2(.2, 2.91), elapsed * 17.0, Color("#c7f6eddb"), 1.65)
		_draw_wave_crest(wake_center, edge * .73, Vector2(3.46, 6.05), elapsed * 20.0, Color("#5ab7c5b0"), 1.1)
		_draw_wave_crest(wake_center, edge * 1.17, Vector2(.46, 2.34), elapsed * 12.0, Color("#84cfdb8c"), 1.1)
		var spray_direction := -cast_direction if running else cast_direction
		for drop in 5:
			var arc := fposmod(elapsed * (1.9 + drop * .26) + drop * .31, 1.0)
			var offset := Vector2(spray_direction * (3.0 + arc * (15.0 + drop * 3.0)), sin(arc * PI) * (-5.0 - drop * 1.9))
			draw_rect(Rect2((wake_center + offset).round(), Vector2(2, 2 if drop < 2 else 1)), Color(.77, .95, .96, sin(arc * PI) * .86))


func _draw_wave_crest(center: Vector2, radius: Vector2, span: Vector2, offset: float, color: Color, width: float) -> void:
	var points := PackedVector2Array()
	for vertex in 15:
		var angle := lerpf(span.x, span.y, float(vertex) / 14.0)
		var shimmer := sin(angle * 4.0 + offset) * .55
		points.append(center + Vector2(cos(angle) * radius.x, sin(angle) * radius.y + shimmer))
	draw_polyline(points, color, width, true)


func _fish_angle() -> float:
	var spin := cast_direction * time * 2.8 if phase == Phase.RELEASING else 0.0
	return PI * .5 - swing_angle + spin + sin(elapsed * 14.0) * .065


func _draw_fish() -> void:
	var region: Rect2 = fish.region
	var length: float = fish.length * LIFTED_FISH_SCALE
	var size := Vector2(length, length * region.size.y / region.size.x)
	var center := line_end if phase == Phase.RELEASING else suspended_fish_position()
	draw_set_transform(center, _fish_angle())
	var bounds := Rect2(-size * Vector2(.04, .59), size)
	draw_texture_rect_region(FISH_ATLAS, bounds.grow(.8), region, Color("#303224c4"))
	draw_texture_rect_region(FISH_ATLAS, bounds, region)
	draw_set_transform(Vector2.ZERO)


func _make_ui() -> void:
	ui = CanvasLayer.new()
	add_child(ui)
	var header := _panel_row(Vector2(22, 459), Vector2(180, 53))
	rod_label = Label.new()
	header.add_child(rod_label)
	prompt = Label.new()
	prompt.position = Vector2(204, 84)
	prompt.add_theme_color_override("font_color", Color("#ffe3b9"))
	prompt.add_theme_color_override("font_shadow_color", Color("#10141b"))
	prompt.add_theme_constant_override("shadow_offset_y", 2)
	ui.add_child(prompt)
	var actions := _panel_row(Vector2(623, 459), Vector2(315, 53))
	action_button = Button.new()
	action_button.focus_mode = Control.FOCUS_NONE
	action_button.custom_minimum_size = Vector2(153, 36)
	action_button.button_down.connect(set_action_input.bind("button", true))
	action_button.button_up.connect(set_action_input.bind("button", false))
	actions.add_child(action_button)
	secondary_button = _button("Break Line  F / B", secondary_action)
	secondary_button.custom_minimum_size.x = 124
	actions.add_child(secondary_button)
	var meters := _panel_row(Vector2(623, 106), Vector2(315, 53))
	meter_panel = meters.get_parent()
	tension_meter = _add_meter(meters, "Line tension", Color("#e5ad5e"))
	meter_fill = tension_meter.get_theme_stylebox("fill") as StyleBoxFlat
	tension_outline = (tension_meter.get_node("Outline") as Panel).get_theme_stylebox("panel") as StyleBoxFlat
	reel_meter = _add_meter(meters, "Reel progress", Color("#78bda9"))
	var drag_controls := _panel_row(Vector2(623, 164), Vector2(315, 46))
	drag_row = drag_controls.get_parent()
	drag_button = _button("Drag 60%   G / LB", cycle_drag)
	drag_button.custom_minimum_size.x = 150
	drag_controls.add_child(drag_button)
	distance_label = Label.new()
	distance_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	distance_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	drag_controls.add_child(distance_label)
	backpack = FISHING_BACKPACK.new()
	backpack.catch_placed.connect(func(label: String): _finish("%s kept" % label, false))
	ui.add_child(backpack)


func _panel_row(at: Vector2, dimensions: Vector2) -> HBoxContainer:
	var panel := PanelContainer.new()
	panel.position = at
	panel.custom_minimum_size = dimensions
	var style := _panel_style()
	style.content_margin_left = 12.0
	style.content_margin_right = 12.0
	style.content_margin_top = 5.0
	style.content_margin_bottom = 5.0
	panel.add_theme_stylebox_override("panel", style)
	ui.add_child(panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	panel.add_child(row)
	return row


func _panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#092034ed")
	style.border_color = Color("#ad8250")
	style.set_border_width_all(1)
	return style


func _button(label: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = label
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(action)
	return button


func _add_meter(row: HBoxContainer, label: String, color: Color) -> ProgressBar:
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(column)
	var caption := Label.new()
	caption.text = label
	column.add_child(caption)
	var track := Control.new()
	track.custom_minimum_size = Vector2(128, 13)
	column.add_child(track)
	var meter := ProgressBar.new()
	track.add_child(meter)
	meter.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	meter.show_percentage = false
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	meter.add_theme_stylebox_override("fill", fill)
	var border := StyleBoxFlat.new()
	border.draw_center = false
	border.border_color = METER_BORDER
	border.set_border_width_all(1)
	var outline := Panel.new()
	outline.name = "Outline"
	outline.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outline.add_theme_stylebox_override("panel", border)
	meter.add_child(outline)
	outline.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return meter


func _set_rod(index: int) -> void:
	var item: Dictionary = backpack.held_item()
	if phase != Phase.READY or item.get("gear") != STARTER_GEAR.ROD:
		return
	level = index + 1
	item.merge(STARTER_GEAR.casting_rod(level), true)
	actor.rod.set_level(level)


func cycle_drag() -> void:
	var item: Dictionary = backpack.held_item()
	if item.get("gear") != STARTER_GEAR.ROD or (active and phase not in [Phase.WAITING, Phase.BITE, Phase.REELING]):
		return
	drag_index = int(item.get("drag_index", 1))
	drag_index = (drag_index + 1) % FISH_FIGHT.DRAG_LIMITS.size()
	item.drag_index = drag_index
	_update_drag_controls()


func drag_limit() -> float:
	return FISH_FIGHT.DRAG_LIMITS[drag_index]


func _update_drag_controls() -> void:
	drag_button.text = "Drag %d%%  G / LB" % drag_limit()
	distance_label.text = "%d%% · %.1f/20 m" % [roundi(tension), fight.distance() / FISH_FIGHT.METRE]


func _refresh_ui() -> void:
	rod_label.text = "Casting Rod · Lv. %d" % level
	action_button.disabled = phase not in [Phase.WAITING, Phase.BITE, Phase.REELING, Phase.CAUGHT]
	secondary_button.disabled = phase not in [Phase.WAITING, Phase.BITE, Phase.REELING, Phase.CAUGHT]
	secondary_button.text = "Release  F / B" if phase == Phase.CAUGHT else ("Break Line  F / B" if phase == Phase.REELING else "Finish  F / B")
	meter_panel.visible = phase == Phase.REELING
	drag_row.visible = phase in [Phase.WAITING, Phase.BITE, Phase.REELING]
	distance_label.visible = phase == Phase.REELING
	_update_drag_controls()
	match phase:
		Phase.READY: _set_labels("Cast  E / X", "")
		Phase.CASTING: _set_labels("Casting…", "")
		Phase.WAITING: _set_labels("Reel In  E / X", "Watching the float")
		Phase.BITE: _set_labels("Set Hook  E / X", "Bite!")
		Phase.SETTING: _set_labels("Hooked", "")
		Phase.REELING: _set_labels("Reel In  E / X", _reel_hint())
		Phase.LANDING: _set_labels("Landing…", "")
		Phase.CAUGHT: _set_labels("Keep  E / X", _catch_summary())
		Phase.RELEASING: _set_labels("Releasing…", "")
		Phase.RETRIEVING: _set_labels("Retrieving…", "")


func _set_labels(action: String, message: String) -> void:
	action_button.text = action
	prompt.text = message


func _reel_hint() -> String:
	if tension >= 100.0:
		return "Line under strain · Release to ease tension!"
	if slack_time >= SLACK_WARNING_DELAY:
		return "Line slack · Reel in before the fish escapes!"
	if fish.has("run_force") and fight.burst_left > 0.0:
		if fight.payout_speed > 0.0:
			return "Fish running"
		return "Fish pulling"
	return "Fish Lv. %d · Reel in short bursts" % fish.level if fish.level > level else "Hold to reel · Release to ease tension"


func _update_meters() -> void:
	if phase == Phase.REELING:
		tension_meter.value = tension
		reel_meter.value = progress * 100.0
		meter_fill.bg_color = Color("#e06a55") if tension >= 75.0 else Color("#e5ad5e")
		tension_outline.border_color = METER_BORDER
		var shake := 0.0
		if tension >= 100.0:
			meter_fill.bg_color = Color("#ff3737")
			shake = sin(overload_time * TAU * 16.0) * 4.0
		elif slack_time >= SLACK_WARNING_DELAY:
			var warning := slack_time - SLACK_WARNING_DELAY
			tension_outline.border_color = METER_ALERT.lerp(METER_BORDER, .25 + .25 * cos(warning * TAU * 5.0))
			shake = sin(warning * TAU * 16.0) * 4.0
		tension_meter.position.x = shake
		prompt.text = _reel_hint()
		if drag_row.visible:
			_update_drag_controls()
