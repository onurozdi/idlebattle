extends Node2D

signal menu_requested

const CHARACTER := preload("res://character.gd")
const STARTER_GEAR := preload("res://starter_gear.gd")
const DEER := preload("res://deer.gd")
const BEAR := preload("res://bear.gd")
const SNAKE := preload("res://snake.gd")
const BOAR := preload("res://boar.gd")
const SHOT_RANGE := preload("res://shot_range.gd")
const LAKE_FISHING := preload("res://lake_fishing.gd")
const DROPPED_ITEMS := preload("res://dropped_items.gd")
const CAVE_ROOM := preload("res://cave_room.gd")
const LAKE_PATH := "res://assets/lake-woods.webp"
const TOWN_PATH := "res://assets/town-waterfront-skiff.webp"
const OPEN_SEAS := preload("res://open_seas.gd")
const HELM_STICK := preload("res://helm_stick.gd")
const DECK_Y := 378.0
const HITS_PER_LEVEL := 4
const STAGE_WIDTH := CHARACTER.STAGE_WIDTH
const WOODS_WIDTH := STAGE_WIDTH * 2.0
const WOODS_RIGHT := WOODS_WIDTH - 33.0
const PIER_END_X := 1712.0
const CAVE_MOUTH_X := 2500.0
const VIEW_ZOOM := .85
const HALF_VIEW := 480.0 / VIEW_ZOOM
const PISTOL_INTERVAL := .24
const RIFLE_INTERVAL := .20
const RIFLE_SPREAD_PER_SHOT := .65
const RIFLE_MAX_EXTRA_SPREAD := 7.0
const EXIT_RANGE := 34.0
const PICKUP_DURATION := .66
const MARKET_X := 735.0
const WATERFRONT_LEFT := -1010.0
const BOAT_WALK_LIMIT := -805.0
const RAMP_DECK_X := -651.0
const RAMP_PIER_X := -569.0
const BOAT_DECK_Y := DECK_Y + 54.0
const BOAT_BOARDING_X := -696.0
const PIER_ENTRY_X := -503.0
enum Target { DEER, BEAR, SNAKE, BOAR }
enum WorldAction { NONE, TOWN, WOODS, TAKE, SELL, SAIL, ENTER_CAVE, LEAVE_CAVE, DIG, COLLECT }
const ANIMALS := [DEER, BEAR, SNAKE, BOAR]
const ANIMAL_NAMES := ["Deer", "Bear", "Snake", "Boar"]
const PAD_ACTIONS := {JOY_BUTTON_X: "cast", JOY_BUTTON_B: "fall", JOY_BUTTON_Y: "reset",
	JOY_BUTTON_LEFT_SHOULDER: "reload", JOY_BUTTON_RIGHT_SHOULDER: "switch_weapon",
	JOY_BUTTON_BACK: "backpack", JOY_BUTTON_LEFT_STICK: "crouch", JOY_BUTTON_START: "demo", JOY_BUTTON_A: "jump"}
const BAG_DIRECTIONS := {JOY_BUTTON_DPAD_LEFT: Vector2i.LEFT, JOY_BUTTON_DPAD_RIGHT: Vector2i.RIGHT,
	JOY_BUTTON_DPAD_UP: Vector2i.UP, JOY_BUTTON_DPAD_DOWN: Vector2i.DOWN}

var actor: Node2D
var animal: Node2D
var shot_range: Node2D
var camera: Camera2D
var sea: OPEN_SEAS
var _lake_art: Texture2D
var _town_art: Texture2D
var helm_stick: HELM_STICK
var helm_hint: Label
var fishing: Node2D
var woods_drops: Node2D
var town_drops: Node2D
var cave_drops: Node2D
var cave: CAVE_ROOM
var pickup: DROPPED_ITEMS.Drop
var pickup_item: Dictionary = {}
var pickup_time := -1.0
var pickup_stand_x := 0.0
var in_town := false
var in_cave := false
var jump_requested := false
var cave_jump_hint: Label
var at_sea := false
var cash := 0
var context_button: Button
var backpack_button: Button
var inventory_dock: ColorRect
var crouch_button: Button
var title_label: Label
var money_label: Label
var equipped_label: Label
var combat_buttons: Array[Button] = []
var target_picker: Button
var player_health_label: Label
var player_health_meter: ProgressBar
var ammo_button: Button
var shoot_button: Button
var footer: Panel
var shore_actions: HBoxContainer
var demo_toggle: Button
var demo_menu: PanelContainer
var demo_rod_button: Button
var demo_entries: Array[Button] = []
var demo_index := 0
@export var demo_tools_enabled := true
var fishing_notice: Label
var notice_time := 0.0
var weapon_button: Button
var target := Target.DEER
var player_health := 100
var mouse_aim := false
var pad_buttons: Dictionary = {}
var aim_point := Vector2(650, 315)
var held_fire: Dictionary = {}
var fire_pending := false
var shot_cooldown := 0.0
var rifle_burst_shots := 0
var deck_blocks := [
	Rect2(0, DECK_Y, WOODS_WIDTH, 162),
	Rect2(-20, 205, 20, 260),
	Rect2(WOODS_WIDTH, 205, 20, 260),
]
var status: Label
var skill_status: Label
var training_hits := 0
var run_data: Dictionary = {}


func _ready() -> void:
	for rect: Rect2 in deck_blocks:
		var platform := StaticBody2D.new()
		var collider := CollisionShape2D.new()
		var shape := RectangleShape2D.new()
		shape.size = rect.size
		collider.shape = shape
		platform.position = rect.get_center()
		platform.add_child(collider)
		add_child(platform)

	actor = CHARACTER.new()
	actor.ragdoll_right_edge = WOODS_WIDTH
	add_child(actor)
	camera = Camera2D.new()
	camera.zoom = Vector2.ONE * VIEW_ZOOM
	camera.position = Vector2(HALF_VIEW, 270.0)
	add_child(camera)
	shot_range = SHOT_RANGE.new()
	shot_range.z_index = 15
	add_child(shot_range)
	shot_range.live_target_hit.connect(_train_shooting)
	fishing = LAKE_FISHING.new()
	fishing.actor = actor
	add_child(fishing)
	fishing.leave_requested.connect(_leave_fishing)
	fishing.fishing_notice.connect(_show_fishing_notice)
	var inventory_layer := CanvasLayer.new()
	inventory_layer.layer = 4
	add_child(inventory_layer)
	fishing.backpack.reparent(inventory_layer)
	fishing.reel_indicator.reparent(inventory_layer)
	fishing.backpack.item_dropped.connect(_drop_item)
	fishing.backpack.ground_placed.connect(_finish_pickup)
	fishing.backpack.held_changed.connect(_held_item_changed)
	if demo_tools_enabled:
		for tool in [STARTER_GEAR.LANTERN, STARTER_GEAR.SHOVEL]:
			fishing.backpack.set_demo_gear(tool, STARTER_GEAR.cave_tool(tool, 1))
	woods_drops = DROPPED_ITEMS.new()
	town_drops = DROPPED_ITEMS.new()
	for drops in [woods_drops, town_drops]:
		drops.z_index = 6
		drops.horizontal_limits = Vector2(CHARACTER.STAGE_LEFT, CHARACTER.STAGE_RIGHT)
		add_child(drops)
	town_drops.horizontal_limits.x = BOAT_WALK_LIMIT
	woods_drops.horizontal_limits.y = WOODS_RIGHT
	town_drops.walking_surface = _harbor_floor_y
	town_drops.hide()
	var dock_layer := CanvasLayer.new()
	add_child(dock_layer)
	inventory_dock = ColorRect.new()
	inventory_dock.color = Color("#091a29")
	inventory_dock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inventory_dock.hide()
	dock_layer.add_child(inventory_dock)
	_make_controls()
	fishing.backpack.visibility_changed.connect(_inventory_visibility_changed)
	demo_menu.visibility_changed.connect(_demo_visibility_changed)
	_held_item_changed({})
	Input.joy_connection_changed.connect(_on_joy_connection_changed)
	_select_target(0)
	var args := OS.get_cmdline_user_args()
	if "--self-test" in args:
		_lake_art = load(LAKE_PATH)
		_self_test.call_deferred()
	elif "--harbor-start" in args:
		_switch_room(true, PIER_ENTRY_X)
	else:
		_lake_art = load(LAKE_PATH)
		if "--cave-start" in args:
			if demo_tools_enabled:
				fishing.backpack.set_demo_gear(STARTER_GEAR.LANTERN, STARTER_GEAR.cave_tool(STARTER_GEAR.LANTERN))
			actor.anchor_x = CAVE_MOUTH_X - 24.0
			actor.advance(1.0 / Engine.physics_ticks_per_second, 0.0, CHARACTER.STAGE_LEFT, WOODS_RIGHT, player_health)
			camera.position.x = WOODS_WIDTH - HALF_VIEW
			camera.force_update_scroll()
			_update_world_action()
		elif run_data.has("inventory"):
			_restore_checkpoint()


func checkpoint() -> Dictionary:
	var data := run_data.duplicate()
	data["inventory"] = fishing.backpack.checkpoint()
	data["room"] = "sea" if at_sea else ("cave" if in_cave else ("town" if in_town else "woods"))
	data["x"] = actor.anchor_x
	data["facing"] = actor.facing
	data["health"] = player_health
	data["cash"] = cash
	data["training"] = training_hits
	data["magazines"] = actor.magazine_rounds.duplicate()
	data["rifle_held"] = actor.equipped == CHARACTER.Weapon.RIFLE
	data["cave_upper"] = in_cave and cave.upper
	data["mound_states"] = cave.mound_states() if cave != null else run_data.get("mound_states", [])
	data["drops_woods"] = woods_drops.checkpoint()
	data["drops_town"] = town_drops.checkpoint()
	data["drops_cave"] = cave_drops.checkpoint() if cave_drops != null else run_data.get("drops_cave", [])
	if sea != null:
		data["hull"] = sea.hull
		data["boat_position"] = sea.ship.position
		data["boat_heading"] = sea.ship.rotation
	return data


func _restore_checkpoint() -> void:
	fishing.backpack.restore_checkpoint(run_data.inventory)
	player_health = clampi(int(run_data.get("health", 100)), 1, 100)
	cash = int(run_data.get("cash", 0))
	money_label.text = "$%d" % cash
	training_hits = int(run_data.get("training", 0))
	actor.magazine_rounds.assign(run_data.get("magazines", [12, 30]))
	if run_data.get("rifle_held", false):
		actor._equip(CHARACTER.Weapon.RIFLE)
	woods_drops.restore_checkpoint(run_data.get("drops_woods", []))
	town_drops.restore_checkpoint(run_data.get("drops_town", []))
	var x := float(run_data.get("x", CHARACTER.START_X))
	var direction := float(run_data.get("facing", 1.0))
	var step := 1.0 / Engine.physics_ticks_per_second
	match run_data.get("room"):
		"town":
			_switch_room(true, clampf(x, BOAT_WALK_LIMIT, CHARACTER.STAGE_RIGHT))
		"cave":
			_enter_cave()
			actor.anchor_x = clampf(x, CAVE_ROOM.LEFT, CAVE_ROOM.RIGHT)
			actor.facing = direction
			cave.upper = run_data.get("cave_upper", false)
			cave.advance(step, 0.0, false, false, player_health)
			_follow_camera(10.0)
			camera.force_update_scroll()
			cave.update_lighting()
		"sea":
			_switch_room(true, BOAT_BOARDING_X)
			_sail()
			sea.ship.position = run_data.get("boat_position", sea.ship.position)
			sea.ship.rotation = run_data.get("boat_heading", sea.ship.rotation)
			sea.advance(0.0, Vector2.ZERO)
			_update_helm()
		_:
			actor.anchor_x = clampf(x, CHARACTER.STAGE_LEFT, WOODS_RIGHT)
			actor.facing = direction
			actor.advance(step, 0.0, CHARACTER.STAGE_LEFT, WOODS_RIGHT, player_health)
			_follow_camera(10.0)
			camera.force_update_scroll()
	if not at_sea:
		_update_player_health()
		_update_ammo()
		_update_world_action()
	_update_skill_status()


func _physics_process(delta: float) -> void:
	if at_sea:
		_advance_sea(delta)
		return
	_update_fishing_notice(delta)
	woods_drops.advance(delta)
	town_drops.advance(delta)
	if cave_drops != null:
		cave_drops.advance(delta)
	if fishing.active:
		_advance_fishing(delta)
		return
	if demo_menu.visible:
		_poll_demo_pads()
		return
	if mouse_aim:
		aim_point = get_global_mouse_position()
	var movement := float(Input.is_physical_key_pressed(KEY_RIGHT) or Input.is_physical_key_pressed(KEY_D))
	movement -= float(Input.is_physical_key_pressed(KEY_LEFT) or Input.is_physical_key_pressed(KEY_A))
	var running := Input.is_physical_key_pressed(KEY_SHIFT)
	for pad: int in Input.get_connected_joypads():
		var axis := Input.get_joy_axis(pad, JOY_AXIS_LEFT_X)
		if absf(axis) > .22:
			movement = axis
		running = running or Input.get_joy_axis(pad, JOY_AXIS_TRIGGER_LEFT) > .48
		var look := Vector2(Input.get_joy_axis(pad, JOY_AXIS_RIGHT_X), Input.get_joy_axis(pad, JOY_AXIS_RIGHT_Y))
		if look.length() > .26:
			mouse_aim = false
			aim_point = actor.parts.torso.position + look.normalized() * 340
		for control in PAD_ACTIONS.keys() + BAG_DIRECTIONS.keys():
			var key := Vector2i(pad, control)
			var down := Input.is_joy_button_pressed(pad, control)
			if down and not pad_buttons.get(key, false):
				if fishing.backpack.visible:
					_bag_pad_action(control)
				elif PAD_ACTIONS.has(control):
					var command: String = PAD_ACTIONS[control]
					if control == JOY_BUTTON_LEFT_SHOULDER and actor.rod_in_hand:
						command = "drag"
					_command(command, pad)
			pad_buttons[key] = down
		_set_fire_input(pad, Input.get_joy_axis(pad, JOY_AXIS_TRIGGER_RIGHT) > .45)
	if at_sea or fishing.active:
		return
	if pickup_time >= 0.0:
		_advance_ground_pickup(delta)
		movement = 0.0
		jump_requested = false
	var bag_open: bool = fishing.backpack.visible
	var wants_fire: bool = not in_town and not bag_open and pickup_time < 0.0 \
		and (fire_pending or (actor.equipped == CHARACTER.Weapon.RIFLE and not held_fire.is_empty()))
	actor.aim = aim_point
	if in_cave:
		cave.advance(delta, movement, jump_requested, bag_open, player_health, running)
		jump_requested = false
		animal.return_home(delta)
	elif in_town:
		actor.advance(delta, 0.0 if bag_open else movement, BOAT_WALK_LIMIT, CHARACTER.STAGE_RIGHT, player_health, Callable(), running)
		animal.return_home(delta)
	else:
		_advance_combatants(delta, 0.0 if bag_open else movement, running)
	_follow_camera(delta)
	shot_cooldown = maxf(0.0, shot_cooldown - delta)
	fire_pending = false
	if actor.reload_time >= 0.0 or actor.cast_time >= 0.0 or actor.fallen:
		rifle_burst_shots = 0
	if wants_fire and shot_cooldown <= .00001:
		_fire()
	shot_range.advance(delta)
	if in_cave:
		camera.force_update_scroll()
		cave.update_lighting()
	_update_ammo()
	_update_world_action()
	if actor.fallen:
		status.text = "Player down" if player_health == 0 else "Ragdoll"
	elif in_town or in_cave:
		status.text = "Crouching" if actor.crouching else ""
	elif animal.fallen:
		status.text = "%s down" % ANIMAL_NAMES[target]
	elif target == Target.BEAR and animal.aggro:
		status.text = "Claw swipe" if animal.attack_time >= 0.0 else "Charging"
	elif target == Target.SNAKE and animal.aggro:
		status.text = "Strike" if animal.attack_time >= 0.0 else "Chasing"
	elif target == Target.BOAR and animal.aggro:
		status.text = "Ram" if animal.attack_time >= 0.0 else "Charging"
	else:
		status.text = "Crouching" if actor.crouching else ""
	queue_redraw()


func _follow_camera(delta: float) -> void:
	var camera_left := WATERFRONT_LEFT + HALF_VIEW if in_town else HALF_VIEW
	var look_ahead: float = actor.facing * 180.0 if in_town or in_cave else 180.0
	var width := CAVE_ROOM.SIZE.x if in_cave else (STAGE_WIDTH if in_town else WOODS_WIDTH)
	var target_x := clampf(actor.anchor_x + look_ahead, camera_left, width - HALF_VIEW)
	if fishing.backpack.visible:
		target_x = maxf(target_x, _inventory_safe_camera_x())
	camera.position.x = move_toward(camera.position.x, target_x, delta * 335.0)
	if in_cave:
		var half_height := get_viewport_rect().size.y * .5 / camera.zoom.y
		var target_y := clampf(cave.feet_y - 151.0, CAVE_ROOM.ORIGIN_Y + half_height, CAVE_ROOM.ORIGIN_Y + CAVE_ROOM.SIZE.y - half_height)
		camera.position.y = move_toward(camera.position.y, target_y, delta * 310.0)


func _inventory_safe_camera_x() -> float:
	var rightmost_player_x: float = fishing.backpack.position.x - 30.0
	return actor.anchor_x + (get_viewport_rect().size.x * .5 - rightmost_player_x) / camera.zoom.x


func _inventory_visibility_changed() -> void:
	inventory_dock.visible = fishing.backpack.visible
	if not fishing.backpack.visible and not pickup_item.is_empty():
		_clear_ground_pickup()
	if fishing.backpack.visible:
		inventory_dock.position = Vector2(fishing.backpack.position.x - 3.0, 0.0)
		inventory_dock.size = get_viewport_rect().size - inventory_dock.position
		camera.position.x = maxf(camera.position.x, _inventory_safe_camera_x())
	fishing._update_reel_indicator()
	fishing.layout_actions()


func _demo_visibility_changed() -> void:
	fishing.reel_hud_covered = demo_menu.visible
	fishing._update_reel_indicator()


func _enter_fishing(source: Variant = null) -> void:
	if fishing.active or not fishing.enter(actor, not in_town, source):
		return
	fire_pending = false
	held_fire.clear()
	rifle_burst_shots = 0
	actor.crouching = false
	context_button.hide()
	backpack_button.disabled = true
	crouch_button.hide()
	for button in combat_buttons:
		button.disabled = true
	shore_actions.hide()
	demo_toggle.disabled = true
	status.text = "Casting"
	queue_redraw()


func _leave_fishing() -> void:
	fire_pending = false
	held_fire.clear()
	for button in combat_buttons:
		button.disabled = in_town
	crouch_button.show()
	demo_toggle.disabled = false
	_update_world_action()
	_update_ammo()
	queue_redraw()


func _advance_fishing(delta: float) -> void:
	for pad: int in Input.get_connected_joypads():
		for control in [JOY_BUTTON_X, JOY_BUTTON_B, JOY_BUTTON_Y, JOY_BUTTON_BACK, JOY_BUTTON_RIGHT_SHOULDER, JOY_BUTTON_LEFT_SHOULDER,
				JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN]:
			var key := Vector2i(pad, control)
			var down := Input.is_joy_button_pressed(pad, control)
			var was_down: bool = pad_buttons.get(key, false)
			pad_buttons[key] = down
			if control == JOY_BUTTON_X and not down and was_down:
				fishing.set_action_input(pad, false)
			if not down or was_down:
				continue
			if fishing.backpack.visible:
				_bag_pad_action(control)
				continue
			match control:
				JOY_BUTTON_Y:
					fishing.stop_fishing()
					if not fishing.active:
						return
				JOY_BUTTON_B: fishing.secondary_action()
				JOY_BUTTON_LEFT_SHOULDER: fishing.cycle_drag()
				JOY_BUTTON_X: fishing.set_action_input(pad, true)
				JOY_BUTTON_BACK: fishing.toggle_bag()
	fishing.advance(delta)
	if in_town:
		actor.advance(delta, 0.0, CHARACTER.STAGE_LEFT, CHARACTER.STAGE_RIGHT, player_health)
		animal.return_home(delta)
	else:
		_advance_combatants(delta, 0.0)
	if fishing.active and actor.fishing_stance:
		status.text = "Fishing"
		backpack_button.disabled = fishing.phase != LAKE_FISHING.Phase.CAUGHT
	_follow_camera(delta)
	shot_cooldown = maxf(0.0, shot_cooldown - delta)
	shot_range.advance(delta)
	if actor.fallen:
		fishing.leave()
	queue_redraw()


func _advance_combatants(delta: float, movement: float, running := true) -> void:
	var left := CHARACTER.STAGE_LEFT
	var right := WOODS_RIGHT
	var blocks_player := target == Target.BEAR or target == Target.BOAR
	animal.detection_scale = .5 if actor.crouching else 1.0
	if target != Target.DEER:
		animal.hunter_active = not actor.fallen
	if blocks_player:
		var approach_side := -1.0 if actor.anchor_x < animal.lane else 1.0
		animal.advance(delta, actor.anchor_x)
		if not animal.fallen:
			var stop_x := clampf(animal.player_stop_x(approach_side), left, right)
			if approach_side < 0.0:
				right = minf(right, stop_x)
			else:
				left = maxf(left, stop_x)
	actor.advance(delta, movement, left, right, player_health, Callable(), running)
	if not blocks_player:
		animal.advance(delta, actor.anchor_x)
	match target:
		Target.BEAR: animal.resolve_claw_hit(actor)
		Target.SNAKE: animal.resolve_bite(actor)
		Target.BOAR: animal.resolve_ram(actor)


func _set_fire_input(source: Variant, pressed: bool) -> void:
	if in_town:
		return
	if pressed:
		if not held_fire.has(source):
			held_fire[source] = true
			_command("fire")
	elif held_fire.erase(source) and held_fire.is_empty():
		rifle_burst_shots = 0


func _on_joy_connection_changed(device: int, connected: bool) -> void:
	if not connected:
		_set_fire_input(device, false)
		if fishing.cast_source == device:
			fishing.stop_fishing()
		else:
			fishing.set_action_input(device, false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		held_fire.clear()
		fire_pending = false
		rifle_burst_shots = 0
		if helm_stick != null:
			helm_stick.release()
		if fishing != null:
			fishing.held.clear()
			if fishing.cast_source != null:
				fishing.stop_fishing()


func _input(event: InputEvent) -> void:
	if at_sea:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		_set_fire_input("mouse", false)
		_set_fire_input("button", false)
		if fishing.active:
			fishing.set_action_input("button", false)
	elif event is InputEventKey and event.physical_keycode == KEY_SPACE and not event.pressed:
		_set_fire_input("key", false)
	elif event is InputEventKey and event.physical_keycode == KEY_E and not event.pressed and fishing.active:
		fishing.set_action_input("key", false)


func _bag_pad_action(control: int) -> void:
	match control:
		JOY_BUTTON_X: fishing.backpack.use_selected()
		JOY_BUTTON_B: fishing.backpack.drop_selection()
		JOY_BUTTON_Y: fishing.backpack.stow_held()
		JOY_BUTTON_BACK: fishing.backpack.close()
		JOY_BUTTON_RIGHT_SHOULDER: fishing.backpack.rotate()
		JOY_BUTTON_LEFT_SHOULDER: fishing.backpack.select_for_move()
		_:
			if BAG_DIRECTIONS.has(control):
				fishing.backpack.move_cursor(BAG_DIRECTIONS[control])


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE \
			and not demo_menu.visible and not fishing.backpack.visible and not fishing.active:
		menu_requested.emit()
		return
	if at_sea:
		if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_E:
			_moor_boat()
		return
	if demo_menu.visible:
		if event is InputEventKey and event.pressed and not event.echo:
			match event.physical_keycode:
				KEY_TAB, KEY_ESCAPE: _toggle_demo()
				KEY_UP: _move_demo_focus(-1)
				KEY_DOWN: _move_demo_focus(1)
				KEY_LEFT: _use_demo_entry(-1)
				KEY_RIGHT, KEY_E, KEY_ENTER: _use_demo_entry(1)
		return
	if fishing.backpack.visible:
		if event is InputEventKey and event.pressed and not event.echo:
			match event.physical_keycode:
				KEY_E: fishing.backpack.use_selected()
				KEY_R: fishing.backpack.rotate()
				KEY_M: fishing.backpack.select_for_move()
				KEY_G: fishing.backpack.stow_held()
				KEY_LEFT, KEY_A: fishing.backpack.move_cursor(Vector2i.LEFT)
				KEY_RIGHT, KEY_D: fishing.backpack.move_cursor(Vector2i.RIGHT)
				KEY_UP, KEY_W: fishing.backpack.move_cursor(Vector2i.UP)
				KEY_DOWN, KEY_S: fishing.backpack.move_cursor(Vector2i.DOWN)
				KEY_F: fishing.backpack.drop_selection()
				KEY_I, KEY_ESCAPE, KEY_BACKSPACE: fishing.backpack.close()
		return
	if fishing.active:
		if event is InputEventKey and event.pressed and not event.echo:
			match event.physical_keycode:
				KEY_E: fishing.set_action_input("key", true)
				KEY_F: fishing.secondary_action()
				KEY_G: fishing.cycle_drag()
				KEY_I: fishing.toggle_bag()
				KEY_ESCAPE, KEY_BACKSPACE: fishing.stop_fishing()
		return
	if event is InputEventMouseMotion:
		mouse_aim = true
		aim_point = get_global_mouse_position()
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		mouse_aim = true
		aim_point = get_global_mouse_position()
		_set_fire_input("mouse", true)
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_E: _command("cast", "key")
			KEY_F: _command("fall")
			KEY_R: _command("reload")
			KEY_Q: _command("switch_weapon")
			KEY_BACKSPACE: _command("reset")
			KEY_I: _command("backpack")
			KEY_C: _command("crouch")
			KEY_G: _command("drag")
			KEY_TAB: _command("demo")
			KEY_UP, KEY_W: _command("jump")
			KEY_SPACE:
				if in_cave and not actor.weapon.visible:
					_command("jump")
				else:
					_set_fire_input("key", true)
			KEY_1: _select_target(0)
			KEY_2: _select_target(1)
			KEY_3: _select_target(2)
			KEY_4: _select_target(3)


func _command(command: String, source: Variant = null) -> void:
	if at_sea:
		if command == "cast":
			_moor_boat()
		return
	if pickup_time >= 0.0:
		return
	if command == "demo":
		_toggle_demo()
		return
	if demo_menu.visible and command != "reset":
		return
	if command == "backpack":
		if in_cave and cave.dig_state == CAVE_ROOM.Dig.DIGGING:
			return
		if fishing.active:
			fishing.toggle_bag()
		else:
			fishing.backpack.toggle()
			_update_world_action()
		return
	if fishing.backpack.visible:
		return
	if fishing.active:
		if command == "cast":
			fishing.interact()
		return
	if in_town and command in ["fall", "reload", "switch_weapon", "fire"]:
		return
	if in_cave and (command == "fall" or (cave.hands_busy() and command in ["reload", "switch_weapon", "fire"])):
		return
	match command:
		"cast": _use_world_action(source)
		"jump": jump_requested = in_cave
		"drag":
			fishing.cycle_drag()
			_update_world_action()
		"crouch":
			if not actor.fallen and not (in_cave and cave.dig_state == CAVE_ROOM.Dig.DIGGING):
				actor.crouching = not actor.crouching
		"fall": actor.fall()
		"reload": actor.reload()
		"switch_weapon":
			if _switch_demo_weapon():
				rifle_burst_shots = 0
				_update_ammo()
		"fire": fire_pending = true
		"reset":
			actor.reset_pose()
			if in_cave:
				cave.reset_traversal()
				actor.cave_pose = true
				cave.advance(1.0 / Engine.physics_ticks_per_second, 0.0, false, false, 100)
				_reset_cave_camera()
				player_health = 100
				_update_player_health()
				_update_world_action()
				return
			animal.reset_pose()
			actor.holstered = in_town
			if in_town:
				actor.anchor_x = CHARACTER.STAGE_RIGHT - 22.0
			camera.position.x = STAGE_WIDTH - HALF_VIEW if in_town else HALF_VIEW
			player_health = 100
			_update_player_health()
			_update_ammo()
			mouse_aim = false
			aim_point = animal.head.global_position if target == Target.SNAKE else animal.parts.body.global_position
			shot_range.clear()
			fire_pending = false
			held_fire.clear()
			rifle_burst_shots = 0
			shot_cooldown = 0.0


func _room_drops() -> Node2D:
	if in_cave:
		return cave_drops
	return town_drops if in_town else woods_drops


func _switch_demo_weapon() -> bool:
	if in_town or actor.fallen or actor.reload_time >= 0.0 or actor.cast_time >= 0.0:
		return false
	if actor.equipped == CHARACTER.Weapon.RIFLE:
		return fishing.backpack.equip_gear(STARTER_GEAR.PISTOL)
	if not actor.pistol_available and not actor.rod_in_hand and fishing.backpack.held_item().is_empty() \
			and fishing.backpack.equip_gear(STARTER_GEAR.PISTOL):
		return true
	if not fishing.backpack.stow_held():
		_show_fishing_notice("No room in backpack")
		return false
	return actor.switch_weapon()


func _held_item_changed(item: Dictionary) -> void:
	var kind: Variant = item.get("gear")
	if fishing.active and kind != STARTER_GEAR.ROD:
		if fishing.phase == LAKE_FISHING.Phase.CAUGHT:
			woods_drops.throw_item(fishing.fish, fishing.suspended_fish_position(), fishing.cast_direction, LAKE_FISHING.LAND_SURFACE_Y, true)
		fishing.leave(false)
	actor.pistol_available = kind == STARTER_GEAR.PISTOL
	actor.rod_in_hand = kind == STARTER_GEAR.ROD
	actor.set_held_prop(item if kind != STARTER_GEAR.PISTOL and kind != STARTER_GEAR.ROD else {})
	actor.reload_time = -1.0
	actor._equip(CHARACTER.Weapon.PISTOL)
	if actor.rod_in_hand:
		fishing._set_rod(int(item.level) - 1)
	if in_cave:
		_refresh_cave_tools()
	_update_ammo()


func _drop_item(item: Dictionary, from_catch: bool) -> void:
	if from_catch:
		fishing.secondary_action()
		return
	var over_water: bool = not in_town and not in_cave and (fishing.active or (
		actor.anchor_x >= LAKE_FISHING.OPEN_WATER_LEFT and actor.anchor_x < LAKE_FISHING.OPEN_WATER_RIGHT))
	var at: Vector2 = actor.parts.hand.global_position
	var surface := LAKE_FISHING.LAND_SURFACE_Y if over_water else _room_floor_y(at.x)
	var surface_at := cave.drop_floor.bind(cave.upper) if in_cave else Callable()
	_room_drops().throw_item(item, at, actor.facing, surface, over_water, surface_at)
	if in_cave:
		_refresh_cave_tools()


func _finish_pickup() -> void:
	if in_cave and pickup == null and cave.dig_state == CAVE_ROOM.Dig.EXPOSED:
		cave.collect()
	else:
		_room_drops().take(pickup)
	_clear_ground_pickup()
	fishing.backpack.close()


func _begin_ground_pickup(item: Dictionary, at: Vector2) -> void:
	pickup_item = item
	pickup_time = 0.0
	actor.begin_ground_pickup(item, at)
	pickup_stand_x = at.x - actor.facing * 24.0
	if pickup != null:
		pickup.reserved = true
	fire_pending = false
	held_fire.clear()
	_update_world_action()


func _advance_ground_pickup(delta: float) -> void:
	if actor.fallen:
		_clear_ground_pickup()
		return
	pickup_time = minf(PICKUP_DURATION, pickup_time + delta)
	actor.pickup_fraction = pickup_time / PICKUP_DURATION
	if actor.pickup_fraction < .40:
		actor.anchor_x = move_toward(actor.anchor_x, pickup_stand_x, delta * 156.0)
	elif actor.pickup_fraction >= .45:
		if pickup != null:
			pickup.hidden_from_floor = true
		elif not cave.find_hidden:
			cave.hide_find(true)
	if pickup_time >= PICKUP_DURATION:
		pickup_time = -1.0
		actor.end_ground_pickup()
		fishing.backpack.open_catch(pickup_item, true)


func _clear_ground_pickup() -> void:
	if pickup != null:
		pickup.reserved = false
		pickup.hidden_from_floor = false
	elif in_cave and not pickup_item.is_empty():
		cave.hide_find(false)
	pickup = null
	pickup_item = {}
	pickup_time = -1.0
	actor.end_ground_pickup()


func _world_action() -> WorldAction:
	if at_sea or actor.fallen or fishing.active or fishing.backpack.visible or pickup_time >= 0.0:
		return WorldAction.NONE
	if in_cave:
		if cave.motion != CAVE_ROOM.Motion.GROUND or cave.dig_state == CAVE_ROOM.Dig.DIGGING:
			return WorldAction.NONE
		if actor.anchor_x <= CAVE_ROOM.EXIT_X:
			return WorldAction.LEAVE_CAVE
		if _nearest_drop() != null:
			return WorldAction.TAKE
		if cave.near_mound() and cave.dig_state != CAVE_ROOM.Dig.TAKEN:
			return WorldAction.DIG if cave.dig_state == CAVE_ROOM.Dig.MOUND else WorldAction.COLLECT
		return WorldAction.NONE
	if not in_town and absf(actor.anchor_x - CAVE_MOUTH_X) <= 48.0:
		return WorldAction.ENTER_CAVE
	if not in_town and actor.anchor_x <= CHARACTER.STAGE_LEFT + EXIT_RANGE:
		return WorldAction.TOWN
	if in_town and actor.anchor_x >= CHARACTER.STAGE_RIGHT - EXIT_RANGE:
		return WorldAction.WOODS
	if _nearest_drop() != null:
		return WorldAction.TAKE
	if in_town and actor.anchor_x <= RAMP_DECK_X:
		return WorldAction.SAIL
	if in_town and absf(actor.anchor_x - MARKET_X) <= 70.0:
		return WorldAction.SELL
	return WorldAction.NONE


func _nearest_drop() -> DROPPED_ITEMS.Drop:
	return _room_drops().nearest(actor.anchor_x, cave.feet_y if in_cave else INF)


func _use_world_action(source: Variant = null) -> void:
	match _world_action():
		WorldAction.TOWN: _switch_room(true)
		WorldAction.WOODS: _switch_room(false)
		WorldAction.TAKE:
			pickup = _nearest_drop()
			_begin_ground_pickup(pickup.item, pickup.at)
		WorldAction.SELL:
			cash += fishing.backpack.sell_fish()
			_update_world_action()
		WorldAction.SAIL: _sail()
		WorldAction.ENTER_CAVE: _enter_cave()
		WorldAction.LEAVE_CAVE: _leave_cave()
		WorldAction.DIG:
			if cave.shovel_level == 0:
				_show_fishing_notice("You don't have a shovel")
			else:
				notice_time = 0.0
				fishing_notice.hide()
				if fishing.backpack.held_item().get("gear") == STARTER_GEAR.LANTERN:
					fishing.backpack.stow_held()
				cave.start_dig()
				actor.move_speed = 0.0
				_update_world_action()
		WorldAction.COLLECT:
			var x := cave.active_mound.x
			_begin_ground_pickup(cave.find, Vector2(x, cave.base_floor(x) - 5.0))
		WorldAction.NONE:
			if not in_town and not in_cave:
				_enter_fishing(source)


func _enter_cave() -> void:
	if cave == null:
		cave = CAVE_ROOM.new()
		cave.actor = actor
		if run_data.has("mounds"):
			cave.set_mounds(run_data.mounds, run_data.get("mound_states", []))
		add_child(cave)
		cave_drops = DROPPED_ITEMS.new()
		cave_drops.z_index = 6
		cave_drops.horizontal_limits = Vector2(CAVE_ROOM.LEFT, CAVE_ROOM.RIGHT)
		add_child(cave_drops)
		cave_drops.restore_checkpoint(run_data.get("drops_cave", []), cave.drop_floor)
	in_cave = true
	cave.enter()
	cave_drops.show()
	_refresh_cave_tools()
	actor.holstered = false
	actor.crouching = false
	actor.cave_pose = true
	mouse_aim = true
	actor.aim = Vector2(CAVE_ROOM.SPAWN_X + 160.0, CAVE_ROOM.ORIGIN_Y + 440.0)
	actor.last_pose.clear()
	cave.advance(1.0 / Engine.physics_ticks_per_second, 0.0, false, false, player_health)
	animal.begin_return_home()
	animal.hide()
	woods_drops.hide()
	shot_range.clear()
	held_fire.clear()
	fire_pending = false
	rifle_burst_shots = 0
	notice_time = 0.0
	fishing_notice.hide()
	title_label.text = "Cave"
	status.text = ""
	cave_jump_hint.show()
	_reset_cave_camera()
	_update_ammo()
	_update_world_action()
	queue_redraw()


func _leave_cave() -> void:
	in_cave = false
	cave.leave()
	cave_drops.hide()
	cave_jump_hint.hide()
	actor.holstered = false
	actor.walking_surface = Callable()
	actor.anchor_x = CAVE_MOUTH_X - 23.0
	actor.facing = -1.0
	actor.move_speed = 0.0
	actor.last_pose.clear()
	actor.advance(1.0 / Engine.physics_ticks_per_second, 0.0, CHARACTER.STAGE_LEFT, WOODS_RIGHT, player_health)
	camera.position = Vector2(WOODS_WIDTH - HALF_VIEW, 270.0)
	camera.force_update_scroll()
	woods_drops.show()
	animal.show()
	if target != Target.DEER:
		animal.hunter_active = true
	title_label.text = "Woods"
	notice_time = 0.0
	fishing_notice.hide()
	_update_ammo()
	_update_world_action()
	queue_redraw()


func _reset_cave_camera() -> void:
	camera.position = Vector2(HALF_VIEW, cave.feet_y - 151.0)
	camera.force_update_scroll()
	cave.update_lighting()


func _cave_gear(kind: String) -> Dictionary:
	var hand: Dictionary = fishing.backpack.held_item()
	return hand if hand.get("gear") == kind else fishing.backpack.gear_item(kind)


func _refresh_cave_tools() -> void:
	cave.lantern = _cave_gear(STARTER_GEAR.LANTERN)
	cave.shovel = _cave_gear(STARTER_GEAR.SHOVEL)
	cave.lantern_level = int(cave.lantern.get("level", 0))
	cave.shovel_level = int(cave.shovel.get("level", 0))


func _switch_room(to_town: bool, dock_entry := INF) -> void:
	if to_town and _town_art == null:
		_town_art = load(TOWN_PATH)
	elif not to_town and _lake_art == null:
		_lake_art = load(LAKE_PATH)
	in_town = to_town
	fishing.backpack.allow_firearms = not to_town
	if to_town and fishing.backpack.held_item().get("gear") == STARTER_GEAR.PISTOL:
		fishing.backpack.stow_held()
	actor.walking_surface = _harbor_floor_y if to_town else Callable()
	actor.holstered = to_town
	actor.move_speed = 0.0
	actor.anchor_x = CHARACTER.STAGE_RIGHT - 22.0 if to_town else CHARACTER.STAGE_LEFT + 22.0
	actor.facing = -1.0 if to_town else 1.0
	if dock_entry != INF:
		actor.anchor_x = dock_entry
		actor.facing = 1.0 if dock_entry <= RAMP_DECK_X else -1.0
	aim_point = Vector2(STAGE_WIDTH - 150.0 if to_town else 410.0, 315.0)
	actor.aim = aim_point
	actor.last_pose.clear()
	var left := BOAT_WALK_LIMIT if to_town else CHARACTER.STAGE_LEFT
	actor.advance(1.0 / Engine.physics_ticks_per_second, 0.0, left, CHARACTER.STAGE_RIGHT, player_health)
	camera.position.x = STAGE_WIDTH - HALF_VIEW if to_town else HALF_VIEW
	if dock_entry != INF:
		camera.position.x = maxf(WATERFRONT_LEFT + HALF_VIEW, actor.anchor_x + actor.facing * 180.0)
	camera.force_update_scroll()
	woods_drops.visible = not to_town
	town_drops.visible = to_town
	animal.visible = not to_town
	if target != Target.DEER:
		animal.hunter_active = not to_town
	if to_town:
		animal.begin_return_home()
	shot_range.clear()
	held_fire.clear()
	fire_pending = false
	rifle_burst_shots = 0
	title_label.text = "Harbor Town" if to_town else "Woods"
	_update_player_health()
	_update_ammo()
	for button in combat_buttons:
		button.disabled = to_town
	_update_world_action()
	queue_redraw()


func _harbor_floor_y(x: float) -> float:
	var position_on_ramp := clampf(inverse_lerp(RAMP_DECK_X, RAMP_PIER_X, x), 0.0, 1.0)
	return lerpf(BOAT_DECK_Y, DECK_Y, position_on_ramp)


func _room_floor_y(x: float) -> float:
	if in_cave:
		return cave.drop_floor(x, cave.upper)
	return _harbor_floor_y(x) if in_town else DECK_Y


func _sail() -> void:
	if sea == null:
		sea = OPEN_SEAS.new()
		add_child(sea)
		sea.hull = int(run_data.get("hull", 100))
	at_sea = true
	actor.hide()
	town_drops.hide()
	camera.enabled = false
	notice_time = 0.0
	fishing_notice.hide()
	fishing.reel_indicator.hide()
	shore_actions.hide()
	backpack_button.hide()
	crouch_button.hide()
	demo_toggle.hide()
	helm_stick.show()
	helm_hint.show()
	title_label.text = "Open Seas"
	equipped_label.text = ""
	sea.launch()
	_update_helm()
	queue_redraw()


func _moor_boat() -> void:
	if not sea.can_moor():
		return
	at_sea = false
	sea.moor()
	camera.enabled = true
	camera.make_current()
	actor.show()
	helm_stick.release()
	helm_stick.hide()
	helm_hint.hide()
	backpack_button.show()
	crouch_button.show()
	demo_toggle.visible = demo_tools_enabled
	_switch_room(true, BOAT_BOARDING_X)
	_update_ammo()


func _advance_sea(delta: float) -> void:
	var helm := Vector2(
		float(Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT)) -
		float(Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT)),
		float(Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN)) -
		float(Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP)))
	for pad: int in Input.get_connected_joypads():
		var stick := Vector2(Input.get_joy_axis(pad, JOY_AXIS_LEFT_X), Input.get_joy_axis(pad, JOY_AXIS_LEFT_Y))
		if stick.length_squared() > .22 * .22:
			helm = stick
		var key := Vector2i(pad, JOY_BUTTON_X)
		var interact := Input.is_joy_button_pressed(pad, JOY_BUTTON_X)
		var was_down: bool = pad_buttons.get(key, false)
		pad_buttons[key] = interact
		if interact and not was_down and sea.can_moor():
			_moor_boat()
			return
	if helm_stick.axes != Vector2.ZERO:
		helm = helm_stick.axes
	sea.advance(delta, helm)
	animal.return_home(delta)
	woods_drops.advance(delta)
	town_drops.advance(delta)
	_update_helm()


func _update_helm() -> void:
	player_health_label.text = "Hull  %d%%" % sea.hull
	player_health_meter.value = sea.hull
	if sea.impact_time > 0.0:
		status.text = "Hull damage  −%d%%" % sea.last_damage
	else:
		status.text = ""
	var show_moor := sea.can_moor()
	context_button.show()
	_set_footer_action("Moor" if show_moor else "Action", not show_moor)


func _update_world_action() -> void:
	var action := _world_action()
	var normal_controls: bool = not fishing.active and not fishing.backpack.visible
	context_button.visible = normal_controls
	var digging := in_cave and cave.dig_state == CAVE_ROOM.Dig.DIGGING
	backpack_button.disabled = actor.fallen or digging or pickup_time >= 0.0
	crouch_button.disabled = actor.fallen or fishing.backpack.visible or digging or pickup_time >= 0.0
	crouch_button.button_pressed = actor.crouching
	shore_actions.visible = normal_controls and shoot_button.visible
	if shore_actions.visible:
		_layout_footer()
	money_label.text = "$%d" % cash
	var caption := "Action"
	var disabled := false
	match action:
		WorldAction.TOWN: caption = "To the Town"
		WorldAction.WOODS: caption = "To the Woods"
		WorldAction.SAIL: caption = "Set Sail"
		WorldAction.ENTER_CAVE: caption = "Enter the Cave"
		WorldAction.LEAVE_CAVE: caption = "Exit the Cave"
		WorldAction.DIG: caption = "Dig"
		WorldAction.COLLECT: caption = "Collect"
		WorldAction.TAKE: caption = "Take %s" % _nearest_drop().item.label
		WorldAction.SELL:
			var value: int = fishing.backpack.fish_sale_value()
			caption = "Sell Fish · $%d" % value if value > 0 else "Fish Market"
			disabled = value == 0
		WorldAction.NONE:
			var can_cast: bool = normal_controls and not actor.fallen and not in_town and not in_cave and actor.rod_in_hand
			caption = "Cast" if can_cast else ("Digging…" if digging else "Action")
			disabled = not can_cast or actor.reload_time >= 0.0
	_set_footer_action(caption, disabled)


func _set_footer_action(caption: String, disabled: bool) -> void:
	var text := "%s  E / X" % caption
	if context_button.text != text:
		context_button.text = text
		_layout_footer()
	context_button.disabled = disabled


func _layout_footer() -> void:
	context_button.reset_size()
	context_button.position = Vector2((footer.size.x - context_button.size.x) * .5, 3)
	shore_actions.reset_size()
	shore_actions.position = Vector2(footer.size.x - shore_actions.size.x - 14.0, 3)


func _select_target(index: int) -> void:
	if in_town or in_cave:
		return
	if fishing.active:
		fishing.leave()
	if is_instance_valid(animal):
		remove_child(animal)
		animal.queue_free()
	target = index as Target
	target_picker.text = "Animal  ·  %s" % ANIMAL_NAMES[index]
	animal = ANIMALS[target].new()
	add_child(animal)
	if target == Target.BEAR:
		animal.claw_hit.connect(_take_animal_damage)
	elif target == Target.SNAKE:
		animal.bite_hit.connect(_take_animal_damage)
	elif target == Target.BOAR:
		animal.ram_hit.connect(_take_animal_damage)
	_command("reset")


func _take_animal_damage(damage: int) -> void:
	if actor.fallen:
		return
	player_health = maxi(0, player_health - damage)
	_update_player_health()
	if player_health == 0:
		actor.fall(actor.anchor_x - animal.lane)


func _update_player_health() -> void:
	player_health_label.text = "Health  %d" % player_health
	player_health_meter.value = player_health


func _update_ammo() -> void:
	var item: Dictionary = fishing.backpack.held_item()
	var weapon_equipped: bool = actor.pistol_available or actor.equipped == CHARACTER.Weapon.RIFLE
	if in_town and weapon_equipped:
		equipped_label.text = "Holstered"
	elif in_cave and not actor.cave_tool.is_empty():
		equipped_label.text = actor.cave_tool.label
	else:
		equipped_label.text = item.label if not item.is_empty() else ("G3" if actor.equipped == CHARACTER.Weapon.RIFLE else "Empty hands")
	fishing._update_reel_indicator()
	var armed: bool = not in_town and not actor.fallen and not actor.rod_in_hand and weapon_equipped
	if pickup_time >= 0.0:
		armed = false
	if in_cave and cave.hands_busy():
		armed = false
	ammo_button.visible = armed
	weapon_button.visible = armed
	shoot_button.visible = armed
	var action := "Reloading" if actor.reload_time >= 0.0 else "R / LB"
	ammo_button.text = "%d/%d  %s" % [actor.rounds_in_magazine, actor.magazine_capacity(), action]
	weapon_button.text = "Switch  Q / RB"


func _show_fishing_notice(message: String) -> void:
	fishing_notice.text = message
	fishing_notice.reset_size()
	notice_time = 1.45
	_update_fishing_notice(0.0)


func _update_fishing_notice(delta: float) -> void:
	notice_time = maxf(0.0, notice_time - delta)
	fishing_notice.visible = notice_time > 0.0
	if not fishing_notice.visible:
		return
	var anchor := Vector2(actor.anchor_x, _room_floor_y(actor.anchor_x) - 130.0 - (1.45 - notice_time) * 28.0)
	var screen := get_viewport().get_canvas_transform() * anchor
	fishing_notice.position = Vector2(clampf(screen.x - fishing_notice.size.x * .5, 8.0, get_viewport_rect().size.x - fishing_notice.size.x - 8.0), screen.y)
	fishing_notice.modulate.a = minf(1.0, notice_time / .48)


func _fire() -> void:
	if not actor.weapon.visible or not actor.fire_weapon():
		return
	var rifle: bool = actor.equipped == CHARACTER.Weapon.RIFLE
	var gun: Node2D = actor.weapon
	var muzzle: Node2D = actor.muzzle
	var barrel := Vector2.RIGHT.rotated(gun.global_rotation)
	var extra_spread := _rifle_extra_spread() if rifle else 0.0
	var direction := SHOT_RANGE.spread_direction(barrel, _shooting_level(), randf_range(-1.0, 1.0), extra_spread)
	shot_range.shoot(muzzle.global_position, direction, .65 if rifle else 1.0)
	if in_cave:
		cave.muzzle_flash(muzzle.global_position)
	shot_cooldown = RIFLE_INTERVAL if rifle else PISTOL_INTERVAL
	if rifle and actor.reload_time < 0.0 and not held_fire.is_empty():
		rifle_burst_shots += 1
	else:
		rifle_burst_shots = 0


func _rifle_extra_spread() -> float:
	return minf(rifle_burst_shots * RIFLE_SPREAD_PER_SHOT, RIFLE_MAX_EXTRA_SPREAD)


func _shooting_level() -> int:
	return 1 + floori(float(training_hits) / HITS_PER_LEVEL)


func _train_shooting() -> void:
	if _shooting_level() < SHOT_RANGE.MAX_SKILL:
		training_hits += 1
		_update_skill_status()


func _update_skill_status() -> void:
	var level := _shooting_level()
	skill_status.text = "Shooting Lv. %s" % level
	if level < SHOT_RANGE.MAX_SKILL:
		skill_status.text += "  %s/%s" % [training_hits % HITS_PER_LEVEL, HITS_PER_LEVEL]


func _make_controls() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 2
	add_child(layer)
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color("#091b2beF")
	panel.border_color = Color("#8f754a")
	panel.set_border_width_all(1)
	panel.content_margin_left = 14
	panel.content_margin_right = 14
	panel.content_margin_top = 7
	panel.content_margin_bottom = 7

	var bar := PanelContainer.new()
	var header_style := panel.duplicate() as StyleBoxFlat
	header_style.set_border_width_all(0)
	header_style.border_width_bottom = 1
	header_style.content_margin_top = 3
	header_style.content_margin_bottom = 3
	bar.add_theme_stylebox_override("panel", header_style)
	layer.add_child(bar)
	bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	bar.offset_bottom = 43
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 13)
	bar.add_child(row)

	var place := VBoxContainer.new()
	place.custom_minimum_size.x = 125
	place.add_theme_constant_override("separation", 0)
	row.add_child(place)
	title_label = Label.new()
	title_label.text = "Woods"
	title_label.add_theme_font_size_override("font_size", 17)
	title_label.add_theme_color_override("font_color", Color("#f3ddaf"))
	place.add_child(title_label)
	status = Label.new()
	status.add_theme_font_size_override("font_size", 10)
	status.add_theme_color_override("font_color", Color("#bdcbd1"))
	place.add_child(status)

	var health := VBoxContainer.new()
	health.add_theme_constant_override("separation", 2)
	row.add_child(health)
	player_health_label = Label.new()
	player_health_label.add_theme_font_size_override("font_size", 13)
	player_health_label.add_theme_color_override("font_color", Color("#e1ded3"))
	health.add_child(player_health_label)
	player_health_meter = ProgressBar.new()
	player_health_meter.custom_minimum_size = Vector2(104, 6)
	player_health_meter.show_percentage = false
	var health_fill := StyleBoxFlat.new()
	health_fill.bg_color = Color("#81a887")
	var health_track := StyleBoxFlat.new()
	health_track.bg_color = Color("#293e48")
	player_health_meter.add_theme_stylebox_override("fill", health_fill)
	player_health_meter.add_theme_stylebox_override("background", health_track)
	health.add_child(player_health_meter)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(spacer)
	equipped_label = Label.new()
	equipped_label.add_theme_font_size_override("font_size", 15)
	equipped_label.add_theme_color_override("font_color", Color("#f3ddaf"))
	row.add_child(equipped_label)
	var equip_spacer := Control.new()
	equip_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	equip_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(equip_spacer)
	money_label = Label.new()
	money_label.text = "$0"
	money_label.add_theme_font_size_override("font_size", 20)
	money_label.add_theme_color_override("font_color", Color("#f0c981"))
	row.add_child(money_label)
	backpack_button = _hud_button("Backpack  I / Back", _command.bind("backpack"), panel)
	row.add_child(backpack_button)
	demo_toggle = _hud_button("Demo", _command.bind("demo"), panel)
	demo_toggle.add_theme_font_size_override("font_size", 12)
	demo_toggle.tooltip_text = "Tab / Start"
	demo_toggle.visible = demo_tools_enabled
	row.add_child(demo_toggle)
	var menu_button := _hud_button("Menu", func(): menu_requested.emit(), panel)
	menu_button.tooltip_text = "Save and return to the main menu"
	row.add_child(menu_button)

	footer = Panel.new()
	footer.mouse_filter = Control.MOUSE_FILTER_STOP
	var footer_style := panel.duplicate() as StyleBoxFlat
	footer_style.set_border_width_all(0)
	footer_style.border_width_top = 1
	footer.add_theme_stylebox_override("panel", footer_style)
	layer.add_child(footer)
	footer.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	footer.offset_top = -36
	shore_actions = HBoxContainer.new()
	shore_actions.add_theme_constant_override("separation", 6)
	footer.add_child(shore_actions)
	shoot_button = _hud_button("Shoot  Space / RT", Callable(), panel)
	shoot_button.button_down.connect(_set_fire_input.bind("button", true))
	shoot_button.button_up.connect(_set_fire_input.bind("button", false))
	ammo_button = _hud_button("", _command.bind("reload"), panel)
	weapon_button = _hud_button("", _command.bind("switch_weapon"), panel)
	for button in [weapon_button, ammo_button, shoot_button]:
		button.add_theme_font_size_override("font_size", 12)
		shore_actions.add_child(button)
	combat_buttons.assign([shoot_button, weapon_button, ammo_button])

	crouch_button = _hud_button("Crouch  C / L3", _command.bind("crouch"), panel)
	crouch_button.position = Vector2(14, 3)
	crouch_button.toggle_mode = true
	footer.add_child(crouch_button)
	cave_jump_hint = Label.new()
	cave_jump_hint.position = Vector2(145, 8)
	cave_jump_hint.text = "Jump W / A   ·   Run Shift / LT"
	cave_jump_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cave_jump_hint.add_theme_font_size_override("font_size", 12)
	cave_jump_hint.add_theme_color_override("font_outline_color", Color("#111923"))
	cave_jump_hint.add_theme_constant_override("outline_size", 5)
	cave_jump_hint.hide()
	footer.add_child(cave_jump_hint)
	context_button = _hud_button("Action  E / X", Callable(), panel)
	context_button.button_down.connect(_command.bind("cast", "button"))
	context_button.custom_minimum_size = Vector2(154, 29)
	footer.add_child(context_button)
	footer.resized.connect(_layout_footer)
	fishing.attach_footer(footer, context_button.get_theme_stylebox("normal"))
	_layout_footer()
	helm_stick = HELM_STICK.new()
	helm_stick.position = Vector2(24, 420)
	layer.add_child(helm_stick)
	helm_hint = Label.new()
	helm_hint.text = "W / S  Throttle     A / D  Turn"
	helm_hint.position = Vector2(14, 8)
	helm_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	helm_hint.add_theme_font_size_override("font_size", 13)
	helm_hint.add_theme_color_override("font_color", Color("#f3ddaf"))
	helm_hint.add_theme_color_override("font_outline_color", Color("#112737"))
	helm_hint.add_theme_constant_override("outline_size", 5)
	helm_hint.hide()
	footer.add_child(helm_hint)
	fishing_notice = Label.new()
	fishing_notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fishing_notice.add_theme_color_override("font_color", Color("#ffe3ba"))
	fishing_notice.add_theme_color_override("font_outline_color", Color("#18212a"))
	fishing_notice.add_theme_constant_override("outline_size", 5)
	fishing_notice.hide()
	layer.add_child(fishing_notice)
	_make_demo_menu(layer, panel)


func _hud_button(caption: String, action: Callable, panel: StyleBoxFlat) -> Button:
	var button := Button.new()
	button.text = caption
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", 14)
	var normal := panel.duplicate() as StyleBoxFlat
	normal.bg_color = Color("#112737")
	normal.content_margin_left = 9
	normal.content_margin_right = 9
	normal.content_margin_top = 5
	normal.content_margin_bottom = 5
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color("#244455")
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", hover)
	button.add_theme_stylebox_override("disabled", normal)
	if action.is_valid():
		button.pressed.connect(action)
	return button


func _make_demo_menu(layer: CanvasLayer, panel: StyleBoxFlat) -> void:
	demo_menu = PanelContainer.new()
	demo_menu.position = Vector2(746, 49)
	demo_menu.custom_minimum_size.x = 192
	demo_menu.add_theme_stylebox_override("panel", panel)
	layer.add_child(demo_menu)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 5)
	demo_menu.add_child(column)
	for caption in ["Animal", "Rod", "Fall", "Reset", "Flashlight", "Shovel"]:
		var button := _hud_button(caption, _click_demo_entry.bind(demo_entries.size()), panel)
		button.add_theme_font_size_override("font_size", 12)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		column.add_child(button)
		demo_entries.append(button)
	target_picker = demo_entries[0]
	demo_rod_button = demo_entries[1]
	skill_status = Label.new()
	skill_status.add_theme_font_size_override("font_size", 11)
	skill_status.add_theme_color_override("font_color", Color("#bdcbd1"))
	column.add_child(skill_status)
	var hint := Label.new()
	hint.text = "D-pad / Arrows     X / E"
	hint.add_theme_font_size_override("font_size", 11)
	hint.add_theme_color_override("font_color", Color("#bdcbd1"))
	column.add_child(hint)
	_update_skill_status()
	demo_menu.hide()


func _toggle_demo() -> void:
	if not demo_tools_enabled or fishing.active or fishing.backpack.visible or (in_cave and cave.dig_state == CAVE_ROOM.Dig.DIGGING):
		return
	demo_menu.visible = not demo_menu.visible
	if demo_menu.visible:
		actor.move_speed = 0.0
		held_fire.clear()
		fire_pending = false
		_update_demo_menu()


func _demo_rod() -> Dictionary:
	var hand: Dictionary = fishing.backpack.held_item()
	return hand if hand.get("gear") == STARTER_GEAR.ROD else fishing.backpack.gear_item(STARTER_GEAR.ROD)


func _update_demo_menu() -> void:
	target_picker.text = "Animal  ·  %s" % ANIMAL_NAMES[target]
	target_picker.disabled = in_town or in_cave
	var item := _demo_rod()
	demo_rod_button.text = "Rod  ·  Lv. %d" % item.level if not item.is_empty() else "Rod  ·  Out of reach"
	demo_rod_button.disabled = item.is_empty() or in_cave
	demo_entries[2].disabled = in_town or in_cave
	for i in range(4, 6):
		var button := demo_entries[i]
		button.visible = in_cave
		button.disabled = not in_cave
		if in_cave:
			var level := cave.lantern_level if i == 4 else cave.shovel_level
			var name := "Flashlight" if i == 4 else "Shovel"
			button.text = "%s  ·  Lv. %d" % [name, level] if level > 0 else "%s  ·  None" % name
	if demo_entries[demo_index].disabled:
		demo_index = 4 if in_cave else (1 if not demo_rod_button.disabled else 3)
	demo_menu.reset_size()
	for i in demo_entries.size():
		demo_entries[i].add_theme_color_override("font_color", Color("#f0c981") if i == demo_index else Color("#ecedea"))


func _move_demo_focus(direction: int) -> void:
	for attempt in demo_entries.size():
		demo_index = posmod(demo_index + direction, demo_entries.size())
		if not demo_entries[demo_index].disabled:
			break
	_update_demo_menu()


func _click_demo_entry(index: int) -> void:
	demo_index = index
	_use_demo_entry(1)


func _use_demo_entry(direction: int) -> void:
	if demo_entries[demo_index].disabled:
		return
	match demo_index:
		0:
			_select_target(posmod(target + direction, ANIMALS.size()))
		1:
			var item := _demo_rod()
			var index := posmod(int(item.level) - 1 + direction, 3)
			if actor.rod_in_hand:
				fishing._set_rod(index)
			else:
				item.merge(STARTER_GEAR.casting_rod(index + 1), true)
		2, 3:
			demo_menu.hide()
			_command("fall" if demo_index == 2 else "reset")
		4, 5:
			var tool := STARTER_GEAR.LANTERN if demo_index == 4 else STARTER_GEAR.SHOVEL
			var current := cave.lantern_level if demo_index == 4 else cave.shovel_level
			var level := posmod(current + direction, 4)
			if not fishing.backpack.set_demo_gear(tool, STARTER_GEAR.cave_tool(tool, level) if level > 0 else {}):
				_show_fishing_notice("No room in backpack")
			_refresh_cave_tools()
			cave.sync_held_tools()
			actor._pose(1.0 / Engine.physics_ticks_per_second)
			cave.update_lighting()
			_update_ammo()
	_update_demo_menu()


func _poll_demo_pads() -> void:
	for pad: int in Input.get_connected_joypads():
		for button in [JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_X, JOY_BUTTON_B, JOY_BUTTON_START]:
			var key := Vector2i(pad, button)
			var down := Input.is_joy_button_pressed(pad, button)
			var was_down: bool = pad_buttons.get(key, false)
			pad_buttons[key] = down
			if not down or was_down:
				continue
			match button:
				JOY_BUTTON_DPAD_UP: _move_demo_focus(-1)
				JOY_BUTTON_DPAD_DOWN: _move_demo_focus(1)
				JOY_BUTTON_DPAD_LEFT: _use_demo_entry(-1)
				JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_X: _use_demo_entry(1)
				JOY_BUTTON_B, JOY_BUTTON_START: _toggle_demo()
			if not demo_menu.visible:
				return



func _draw() -> void:
	if at_sea or in_cave:
		return
	if in_town:
		draw_texture_rect(_town_art, Rect2(Vector2(WATERFRONT_LEFT, -51.0), _town_art.get_size()), false)
		return
	draw_texture_rect(_lake_art, Rect2(0, -51, WOODS_WIDTH, 642), false)
	var deck := Rect2(0.0, DECK_Y, PIER_END_X, 24.0)
	for x in range(18, int(PIER_END_X), 92):
		draw_rect(Rect2(x, DECK_Y, 10, 76), Color("#4b3429"))
		draw_rect(Rect2(x + 2, DECK_Y, 3, 75), Color("#8e6242"))
	draw_rect(Rect2(deck.position, Vector2(deck.size.x, 24)), Color("#4e352a"))
	draw_rect(Rect2(deck.position, Vector2(deck.size.x, 10)), Color("#b8814f"))
	draw_line(deck.position, deck.position + Vector2(deck.size.x, 0), Color("#eac78b"), 2)
	for x in range(11, int(PIER_END_X) - 2, 25):
		draw_line(Vector2(x, DECK_Y + 2), Vector2(x, DECK_Y + 9), Color("#6e492f"))
	if actor != null and not actor.fallen and actor.weapon.visible:
		var at := aim_point.round()
		var color := Color("#f1dab1")
		for axis in [Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT, Vector2.UP]:
			draw_line(at + axis * 5, at + axis * 9, Color("#152129"), 3)
			draw_line(at + axis * 5, at + axis * 9, color, 1)


func _self_test() -> void:
	fishing.backpack.equip_gear(STARTER_GEAR.PISTOL)
	var deer := animal
	var ticks := Engine.physics_ticks_per_second / 60
	actor.cast()
	for step in 20 * ticks:
		await get_tree().physics_frame
	var hand: RigidBody2D = actor.parts.hand
	var grip: Node2D = actor.rod
	var before := hand.position
	if before.y > DECK_Y - 85.0 or grip.position.distance_to(before) > 1.0:
		push_error("Cast failed to raise the hand and keep the rod anchored.")
		get_tree().quit(1)
		return
	actor.fall_rng.seed = 12345
	actor.fall(1.0)
	if hand.position.distance_to(before) > 1.0 or actor.joints.size() != actor.parts.size() - 1:
		push_error("Ragdoll did not inherit the current animation pose.")
		get_tree().quit(1)
		return
	for step in 205 * ticks:
		await get_tree().physics_frame
	var torso: RigidBody2D = actor.parts.torso
	if not actor.fall_settled or absf(sin(torso.rotation)) < .80 \
			or torso.position.y < DECK_Y - 23.0 or torso.position.y > DECK_Y + 4.0:
		push_error("Ragdoll did not settle on the deck: %s, %s" % [torso.position, torso.linear_velocity])
		get_tree().quit(1)
		return
	var resting_parts := {}
	for part: RigidBody2D in actor.parts.values():
		resting_parts[part] = part.global_transform
	for step in 45 * ticks:
		await get_tree().physics_frame
	for part: RigidBody2D in resting_parts:
		if part.global_transform != resting_parts[part] or not part.freeze:
			push_error("A settled player limb moved after the fall.")
			get_tree().quit(1)
			return
	for joint in actor.joints:
		var drawn_angle := angle_difference(joint.parent_art.global_rotation, joint.child_art.global_rotation)
		if drawn_angle < joint.lower - .001 or drawn_angle > joint.upper + .001 \
				or joint.child_art.global_position.distance_to(joint.parent_art.to_global(joint.parent_socket)) > .01:
			push_error("A settled player limb broke its hinge arc or socket alignment.")
			get_tree().quit(1)
			return
	actor.reset_pose()
	if actor.fallen or actor.fall_settled or not torso.freeze or not actor.joints.is_empty():
		push_error("Reset failed to restore animation.")
		get_tree().quit(1)
		return
	deer.pace = false
	deer.reset_pose()
	if deer.health_meter.visible:
		push_error("An unharmed deer showed health.")
		get_tree().quit(1)
		return
	for count in range(1, 11):
		var target: Vector2 = deer.parts.body.global_position
		shot_range.shoot(target - Vector2(159, 0), Vector2.RIGHT)
		if deer.fallen or shot_range.rounds.size() != 1:
			push_error("The shot or the health threshold skipped projectile flight.")
			get_tree().quit(1)
			return
		for tick in 24 * ticks:
			await get_tree().physics_frame
		if deer.health != 100 - count * 10 or deer.health_meter.visible != (count < 10) or deer.fallen != (count == 10):
			push_error("Incorrect body damage or health meter after hit %s." % count)
			get_tree().quit(1)
			return
	if deer.marks.size() != 10 or deer.joints.size() != deer.parts.size() - 1 or _shooting_level() != 3:
		push_error("Missing hit marks, ragdoll links or shooting progression.")
		get_tree().quit(1)
		return
	var mark: Node2D = deer.marks[0]
	var original_offset := mark.position
	var original_world := mark.global_position
	for frame in 115:
		await get_tree().physics_frame
		for joint in deer.joints:
			joint.sync_art()
			var drawn_angle := angle_difference(joint.parent_art.global_rotation, joint.child_art.global_rotation)
			if drawn_angle < joint.lower - .001 or drawn_angle > joint.upper + .001:
				push_error("A rendered ragdoll hinge exceeded its working arc.")
				get_tree().quit(1)
				return
			if joint.child_art.global_position.distance_to(joint.parent_art.to_global(joint.parent_socket)) > .01:
				push_error("A rendered joint separated during the fall.")
				get_tree().quit(1)
				return
	if mark.position != original_offset or mark.global_position.distance_to(original_world) < 3.0:
		push_error("The entrance mark did not follow the part as the animal fell.")
		get_tree().quit(1)
		return
	for part: RigidBody2D in deer.parts.values():
		if part.position.y > DECK_Y + 9.0:
			push_error("An animal limb sank through the deck: %s %s" % [part.name, part.position])
			get_tree().quit(1)
			return
	_command("reset")
	if deer.fallen or deer.health != 100 or not deer.marks.is_empty() or not deer.joints.is_empty() or _shooting_level() != 3:
		push_error("Reset did not clean up the animal ragdoll.")
		get_tree().quit(1)
		return
	deer.facing = -1.0
	for tick in 2 * ticks:
		await get_tree().physics_frame
	var head: Node2D = deer.parts.head.get_node("HurtShape")
	shot_range.shoot(head.global_position - Vector2(115, 0), Vector2.RIGHT)
	for tick in 19 * ticks:
		await get_tree().physics_frame
	if not deer.fallen or deer.health != 0 or deer.marks.size() != 1:
		push_error("One head hit on the mirrored deer must be lethal.")
		get_tree().quit(1)
		return
	_command("reset")
	shot_range.shoot(Vector2(470, 345), Vector2.DOWN)
	for tick in 5 * ticks:
		await get_tree().physics_frame
	if shot_range.hits.is_empty() or shot_range.hits[0].target or deer.fallen:
		push_error("A projectile hitting the deck must stop without damaging the deer.")
		get_tree().quit(1)
		return
	for roll in [-1.0, 1.0]:
		var novice := SHOT_RANGE.spread_direction(Vector2.RIGHT, 1, roll)
		var expert := SHOT_RANGE.spread_direction(Vector2.RIGHT, 5, roll)
		if signf(novice.angle()) != roll or signf(expert.angle()) != roll or absf(expert.angle()) >= absf(novice.angle()):
			push_error("Shooting spread must narrow with training in both directions.")
			get_tree().quit(1)
			return
	deer.pace = true
	for tick in 18 * ticks:
		await get_tree().physics_frame
	var death_origin: Vector2 = deer.parts.body.global_position
	deer.receive_shot(deer.parts.head, deer.parts.head.global_position, Vector2.RIGHT)
	for part: RigidBody2D in deer.parts.values():
		if part.linear_velocity != Vector2.ZERO or not is_zero_approx(part.angular_velocity):
			push_error("The deer inherited movement or received an impulse on death.")
			get_tree().quit(1)
			return
	for frame in 94:
		await get_tree().process_frame
		if absf(deer.parts.body.global_position.x - death_origin.x) > 1.1:
			push_error("The ragdoll slid away from the spot where the deer died.")
			get_tree().quit(1)
			return
	if deer.parts.body.global_position.y - death_origin.y < 27.0:
		push_error("The deer did not collapse under gravity.")
		get_tree().quit(1)
		return
	var body: RigidBody2D = deer.parts.body
	var velocity := body.linear_velocity
	var spin := body.angular_velocity
	deer.receive_shot(body, body.global_position, Vector2.LEFT)
	if not body.linear_velocity.is_equal_approx(velocity) or not is_equal_approx(body.angular_velocity, spin):
		push_error("An impact moved the corpse.")
		get_tree().quit(1)
		return
	var oldest: Node2D = deer.marks[0]
	while deer.marks.size() < DEER.MAX_MARKS:
		deer.receive_shot(body, body.global_position, Vector2.RIGHT)
	if not deer.marks.has(oldest) or deer.marks.size() != 32:
		push_error("The first entry mark disappeared before the 32-mark limit.")
		get_tree().quit(1)
		return
	deer.receive_shot(body, body.global_position, Vector2.RIGHT)
	if deer.marks.has(oldest) or deer.marks.size() != 32:
		push_error("Only the oldest entry mark should be dropped when the limit is exceeded.")
		get_tree().quit(1)
		return
	if not _check_deer_leg_skins(deer):
		push_error("A folded leg has a break at the joint.")
		get_tree().quit(1)
		return
	var gait_error := await _check_deer_gait(deer)
	if not gait_error.is_empty():
		push_error(gait_error)
		get_tree().quit(1)
		return
	if not _check_deer_leg_skins(deer):
		push_error("A running leg has a break at the joint.")
		get_tree().quit(1)
		return
	var falloff_error := await _check_damage_falloff(deer)
	if not falloff_error.is_empty():
		push_error(falloff_error)
		get_tree().quit(1)
		return
	var bear_error := await _check_bear()
	if not bear_error.is_empty():
		push_error(bear_error)
		get_tree().quit(1)
		return
	var snake_error := await _check_snake()
	if not snake_error.is_empty():
		push_error(snake_error)
		get_tree().quit(1)
		return
	var boar_error := await _check_boar()
	if not boar_error.is_empty():
		push_error(boar_error)
		get_tree().quit(1)
		return
	var player_gait_error := _check_player_gait()
	if player_gait_error.is_empty():
		player_gait_error = _check_empty_run()
	if not player_gait_error.is_empty():
		push_error(player_gait_error)
		get_tree().quit(1)
		return
	var reload_error := await _check_pistol_reload()
	if not reload_error.is_empty():
		push_error(reload_error)
		get_tree().quit(1)
		return
	var rifle_error := await _check_rifle()
	if not rifle_error.is_empty():
		push_error(rifle_error)
		get_tree().quit(1)
		return
	var fishing_error := _check_lake_fishing()
	if not fishing_error.is_empty():
		push_error(fishing_error)
		get_tree().quit(1)
		return
	var world_error := _check_demo_hud()
	if world_error.is_empty():
		world_error = _check_town_wildlife()
	if world_error.is_empty():
		world_error = _check_gear_inventory()
	if world_error.is_empty():
		world_error = _check_inventory_drops()
	if world_error.is_empty():
		world_error = _check_sailing()
	if not world_error.is_empty():
		push_error(world_error)
		get_tree().quit(1)
		return
	print("Character test passed: lake fishing, item drops, town, wildlife, weapons, player gaits and sailing.")
	get_tree().quit()


func _check_demo_hud() -> String:
	if demo_menu.visible or not money_label.visible:
		return "The money display must be visible while the demo menu starts closed."
	var previous_animal := target
	var previous_rod := int(_demo_rod().level)
	_command("demo")
	_click_demo_entry(0)
	if not demo_menu.visible or target != posmod(previous_animal + 1, ANIMALS.size()):
		return "Demo animal selection must switch the target without closing the menu."
	_move_demo_focus(1)
	_use_demo_entry(1)
	if int(_demo_rod().level) != posmod(previous_rod, 3) + 1:
		return "The demo menu must expose rod level cycling to keyboard and pad navigation."
	_command("demo")
	return ""


func _check_town_wildlife() -> String:
	var dt := 1.0 / Engine.physics_ticks_per_second
	var sight_ranges := [DEER.ALERT_DISTANCE, BEAR.SIGHT_RANGE, SNAKE.ALERT_RANGE, BOAR.SIGHT_RANGE]
	for index in ANIMALS.size():
		_select_target(index)
		if index != Target.DEER:
			actor.anchor_x = animal.lane - sight_ranges[index] * .70
			_command("crouch")
			_advance_combatants(dt, 0.0)
			if animal.aggro:
				return "Crouching failed to halve the charge detection range for %s." % ANIMAL_NAMES[index]
			_command("crouch")
			_advance_combatants(dt, 0.0)
			if not animal.aggro:
				return "Standing must restore the normal charge detection range."
		animal.lane = 640.0
		animal.health = 40.0
		actor.anchor_x = CHARACTER.STAGE_LEFT
		_command("cast")
		if not in_town or animal.visible or animal.lane != 640.0 or animal.health != 40.0:
			return "Entering town must keep the animal in the woods at its current position and health."
		_command("cast")
		if in_town or not animal.visible or animal.lane != 640.0:
			return "Returning immediately must leave the animal in the same place."
		_command("cast")
		animal.return_home(animal.homecoming.duration * .5)
		if not is_equal_approx(animal.lane, 790.0) or not is_equal_approx(animal.health, 70.0):
			return "Health and homeward distance must recover at the same relative rate."
		animal.return_home(animal.homecoming.duration)
		if not is_equal_approx(animal.lane, 940.0) or not is_equal_approx(animal.health, 100.0):
			return "The animal must reach its original position at full health."
		_command("cast")
	actor.reset_pose()
	actor.crouching = true
	for tick in 50:
		actor.advance(dt, 1.0)
	if actor.crouch_blend != 1.0 or absf(actor.move_speed) > CHARACTER.RUN_SPEED * CHARACTER.CROUCH_SPEED_SCALE + .01 \
			or actor.parts.hips.position.y < DECK_Y - 32.0:
		return "Crouch walking must lower the body and cap movement speed."
	actor.reset_pose()
	return ""


func _check_sailing() -> String:
	var step := 1.0 / Engine.physics_ticks_per_second
	actor.reset_pose()
	_switch_room(true, PIER_ENTRY_X)
	for tick in 155:
		actor.advance(step, -1.0, BOAT_WALK_LIMIT, CHARACTER.STAGE_RIGHT)
	if _world_action() != WorldAction.SAIL:
		return "Walking over the harbor gangway must reach the Set Sail action."
	_command("cast")
	if not at_sea or actor.visible or not sea.camera.is_current():
		return "Set Sail must hand the view and controls over to the boat."
	var mooring: Vector2 = sea.ship.position
	for tick in 60:
		sea.advance(step, Vector2.RIGHT)
	if sea.ship.position != mooring or not is_equal_approx(sea.ship.rotation, PI * .5):
		return "An idle outboard must not spin the boat in place."
	for tick in 510:
		sea.advance(step, Vector2.UP)
		if tick == 35 and (sea.speed <= 0.0 or sea.speed > OPEN_SEAS.CRUISE_SPEED * .20):
			return "The boat must ease into its acceleration from rest."
	if (sea.can_moor() or sea.hull != 100 or sea.camera.position != sea.ship.position
			or sea._wake.is_empty() or sea._wake.size() > OPEN_SEAS.MAX_WAKE_PATCHES):
		return "Leaving harbor must center the camera, preserve the hull and emit a bounded wake."
	if sea.speed < OPEN_SEAS.CRUISE_SPEED * .88 or sea.speed > OPEN_SEAS.CRUISE_SPEED:
		return "Forward throttle must approach the new cruising speed."
	var original_patch := sea._wake.back() as OPEN_SEAS.WakePatch
	var original_start := original_patch.start
	var original_end := original_patch.end
	for tick in 72:
		sea.advance(step, Vector2(1.0, -1.0))
	var newest_patch := sea._wake.back() as OPEN_SEAS.WakePatch
	if (not sea._wake.has(original_patch) or original_patch.start != original_start or original_patch.end != original_end
			or absf((original_end - original_start).angle_to(newest_patch.end - newest_patch.start)) < .15):
		return "Foam must preserve its original position and follow the curve of the turn."
	if absf(sea.ship.velocity.angle_to(Vector2.from_angle(sea.ship.rotation))) < .08:
		return "The boat's momentum must carry it through a turn."
	var braking_error := _check_boat_braking(step)
	if not braking_error.is_empty():
		return braking_error
	sea.launch()
	# Approach the exposed reef southeast of the harbor.
	sea.ship.position = mooring + Vector2(352.0, 0.0)
	for tick in 630:
		sea.advance(step, Vector2.UP)
		if sea.hull < 100:
			break
	if sea.hull >= 100 or sea.top_speed() >= OPEN_SEAS.CRUISE_SPEED:
		return "A head-on reef collision must damage the hull and reduce top speed."
	if sea.camera.offset.length() <= 0.0 or sea.camera.offset.length() > 3.5:
		return "Hull damage must give the camera a small impact shake."
	for tick in 32:
		sea.advance(step, Vector2.ZERO)
	if sea.camera.offset != Vector2.ZERO:
		return "The impact shake must settle back to a centered view."
	var after_reef := sea.hull
	sea.launch()
	sea.ship.position = mooring + Vector2(-78, 13)
	sea.ship.rotation = -PI * .5
	for tick in 570:
		sea.advance(step, Vector2.UP)
	if sea.hull >= after_reef:
		return "Running into the island coastline must damage the hull."
	sea.ship.position = mooring
	_command("cast")
	if (at_sea or not in_town or not actor.visible or actor.anchor_x != BOAT_BOARDING_X
			or not camera.is_current() or sea.hull >= after_reef):
		return "Mooring must return the player to the same deck and retain hull damage."
	return ""


func _check_boat_braking(step: float) -> String:
	sea.launch()
	for tick in 510:
		sea.advance(step, Vector2.UP)
	var cruise := sea.speed
	for tick in 120:
		sea.advance(step, Vector2.ZERO)
	var coast := sea.speed
	if coast >= cruise or coast < cruise * .4:
		return "Releasing throttle must let the skiff coast and slow progressively."

	sea.launch()
	for tick in 510:
		sea.advance(step, Vector2.UP)
	for tick in 120:
		sea.advance(step, Vector2.DOWN)
	if sea.speed >= coast - 20.0:
		return "Counter-thrust must brake faster than passive water drag."
	var heading := sea.ship.rotation
	for tick in 210:
		sea.advance(step, Vector2.DOWN)
	if sea.speed >= -10.0 or not is_equal_approx(heading, sea.ship.rotation):
		return "Holding reverse past the stop must move the skiff stern-first."
	return ""


func _check_gear_inventory() -> String:
	var dt := 1.0 / Engine.physics_ticks_per_second
	var bag: Panel = fishing.backpack
	var layout := LAKE_FISHING.FISHING_BACKPACK
	bag.stow_held()
	actor.anchor_x = CHARACTER.STAGE_RIGHT
	bag.open()
	var projected_x: float = get_viewport_rect().size.x * .5 + (actor.anchor_x - camera.position.x) * camera.zoom.x
	if bag.position.x < get_viewport_rect().size.x * .5 or projected_x > bag.position.x - 29.0:
		return "The right-side inventory must leave the character visible at the edge of the stage."
	bag.close()
	_command("reset")
	for kind in [STARTER_GEAR.PISTOL, STARTER_GEAR.ROD]:
		var is_rod: bool = kind == STARTER_GEAR.ROD
		var cell: Vector2i = layout.ROD_START_CELL if is_rod else layout.PISTOL_START_CELL
		bag.open()
		bag.cursor = cell
		bag.confirm()
		if bag.pending.get("gear") != kind or bag.footprint() != Vector2i(1, 4 if is_rod else 1):
			return "The starter pistol and rod must occupy one and four real inventory cells."
		if is_rod:
			bag.rotate()
			if bag.footprint() != Vector2i(4, 1) or bag.can_place():
				return "The starter rod rotates as a straight strip, which is too wide for this bag."
		bag.close()
		bag.open()
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = true
		click.position = layout.GRID_ORIGIN + (Vector2(cell) + Vector2(.5, .5)) * layout.CELL
		bag._gui_input(click)
		if not bag.held_item().is_empty() or bag.gear_item(kind).is_empty() or bag.equip_button.disabled:
			return "A left click must select gear without equipping or removing it."
		bag.equip_button.pressed.emit()
		if bag.held_item().get("gear") != kind or not bag.gear_item(kind).is_empty():
			return "Equipping an item must move it from the grid into the hand."
		if is_rod != actor.rod_in_hand or (not is_rod and not actor.pistol_available):
			return "Equipping starter gear must update the actor's held tool."
		bag.drop_selection()
		if not bag.gear_item(kind).is_empty():
			return "Dropped gear must be removed from the bag."
		if is_rod:
			_enter_fishing()
			if fishing.active:
				return "Fishing must require a rod in hand."
		elif not actor.empty_handed() or actor.fire_weapon():
			return "Dropping the equipped pistol must leave the player empty-handed."
		var drop: DROPPED_ITEMS.Drop = woods_drops.drops.back()
		for tick in 120:
			woods_drops.advance(dt)
		actor.anchor_x = drop.at.x
		_command("cast")
		_advance_ground_pickup(PICKUP_DURATION)
		if not bag.pending_ground:
			return "Dropped gear must remain recoverable on dry ground."
		bag.cursor = cell
		bag.confirm()
		if bag.gear_item(kind).is_empty() or woods_drops.drops.has(drop):
			return "Picking up the gear must restore its bag entry exactly once."
		actor.anchor_x = CHARACTER.START_X
		actor.advance(dt, 0.0)
	return ""


func _check_inventory_drops() -> String:
	var dt := 1.0 / Engine.physics_ticks_per_second
	var backpack: Panel = fishing.backpack
	backpack.close()
	backpack.items.clear()
	var item := LAKE_FISHING.size_catch(LAKE_FISHING.FISH[0], .2)
	backpack.items.append({"fish": item, "cell": Vector2i.ZERO, "vertical": false})
	actor.anchor_x = CHARACTER.STAGE_LEFT
	_command("cast")
	actor.anchor_x = MARKET_X
	actor.advance(dt, 0.0)
	_command("backpack")
	backpack.cursor = Vector2i.ZERO
	backpack.confirm()
	if backpack.drop_button.disabled:
		return "A stored item must enable Drop when selected."
	backpack.drop_selection()
	for tick in 120:
		town_drops.advance(dt)
	var drop: DROPPED_ITEMS.Drop = town_drops.nearest(actor.anchor_x)
	if not backpack.items.is_empty() or drop == null or not drop.settled or drop.water:
		return "Dropping a stored item on land must remove it from the bag and leave a pickup."
	actor.anchor_x = drop.at.x
	_command("cast")
	_advance_ground_pickup(PICKUP_DURATION)
	if not backpack.pending_ground or not town_drops.is_available(drop):
		return "Take must open placement while the dropped item remains on land."
	backpack.confirm()
	if backpack.items.size() != 1 or not town_drops.drops.is_empty():
		return "Placing the grounded item must take it exactly once."
	var expired: DROPPED_ITEMS.Drop = town_drops.throw_item(item, Vector2(MARKET_X, DECK_Y - 24), 1.0, DECK_Y, false)
	for tick in 120:
		town_drops.advance(dt)
	town_drops.advance(DROPPED_ITEMS.PICKUP_TIME)
	if town_drops.is_available(expired) or not town_drops.drops.has(expired):
		return "An expired pickup must become unavailable before its fade finishes."
	town_drops.advance(DROPPED_ITEMS.FADE_TIME)
	if town_drops.drops.has(expired):
		return "An expired pickup must be removed after fading."
	actor.anchor_x = MARKET_X
	_command("cast")
	if cash != item.price or not backpack.items.is_empty():
		return "Selling from the fish market must grant the listed value and consume the catch."
	actor.anchor_x = CHARACTER.STAGE_RIGHT
	_command("cast")
	actor.anchor_x = LAKE_FISHING.OPEN_WATER_LEFT + 120.0
	actor.advance(dt, 0.0)
	backpack.items.append({"fish": item, "cell": Vector2i.ZERO, "vertical": false})
	_command("backpack")
	backpack.cursor = Vector2i.ZERO
	backpack.confirm()
	backpack.drop_selection()
	var wet_drop: DROPPED_ITEMS.Drop = woods_drops.drops.back()
	for tick in 120:
		woods_drops.advance(dt)
		if wet_drop.settled:
			break
	if not wet_drop.water or not wet_drop.settled or woods_drops.is_available(wet_drop) \
			or wet_drop.at.y != LAKE_FISHING.LAND_SURFACE_Y or not backpack.items.is_empty():
		return "Dropping at the lake must splash at the surface and sink without a pickup."
	return ""


func _check_pistol_reload() -> String:
	_select_target(Target.DEER)
	var ticks := Engine.physics_ticks_per_second
	var capacity := CHARACTER.MAGAZINE_CAPACITY
	for direction: float in [-1.0, 1.0]:
		for elevation: float in [-300.0, 0.0, 300.0]:
			actor.aim = actor.parts.torso.global_position + Vector2(direction * 240.0, elevation)
			actor.advance(1.0 / ticks, 0.0)
			if actor.parts.far_hand.visible or actor.parts.far_hand.position.distance_to(actor.parts.hand.position) > .01:
				return "The supporting hand must align behind the front hand while aiming."
	aim_point = Vector2(220, 50)
	_command("reload")
	if capacity != 12 or actor.rounds_in_magazine != capacity or actor.reload_time >= 0.0:
		return "The pistol must start with twelve rounds and skip reload while full."
	for remaining in range(capacity - 1, -1, -1):
		_command("fire")
		for tick in 2:
			await get_tree().physics_frame
		if actor.rounds_in_magazine != remaining or (actor.reload_time >= 0.0) != (remaining == 0):
			return "Each shot must spend one round, and only the last shot must start an automatic reload."
		if remaining > 0:
			for tick in ceili(.25 * ticks):
				await get_tree().physics_frame
	for tick in ceili(.34 * ticks):
		await get_tree().physics_frame
	if actor.rounds_in_magazine != 0 or actor.magazine.position.y < 12.0 or not actor.parts.far_hand.visible \
			or not ammo_button.text.contains("Reloading"):
		return "The empty magazine did not animate before refilling."
	for tick in ticks:
		await get_tree().physics_frame
	if actor.rounds_in_magazine != capacity or actor.reload_time >= 0.0:
		return "The automatic reload did not restore all twelve rounds."
	_command("fire")
	for tick in 2:
		await get_tree().physics_frame
	var reload_key := InputEventKey.new()
	reload_key.physical_keycode = KEY_R
	reload_key.pressed = true
	_unhandled_input(reload_key)
	if actor.rounds_in_magazine != capacity - 1 or actor.reload_time < 0.0:
		return "R did not start a manual reload for a partially used magazine."
	for tick in ceili(.3 * ticks):
		await get_tree().physics_frame
	var progress: float = actor.reload_time
	_unhandled_input(reload_key)
	_command("fire")
	_command("cast")
	for tick in 2:
		await get_tree().physics_frame
	if actor.reload_time <= progress or actor.cast_time >= 0.0 or actor.rounds_in_magazine != capacity - 1:
		return "An input interrupted or restarted an active reload."
	for tick in ticks:
		await get_tree().physics_frame
	if actor.rounds_in_magazine != capacity or actor.reload_time >= 0.0 or actor.magazine.position.y != 6.0:
		return "The manual reload did not finish with a full, seated magazine."
	return ""


func _check_rifle() -> String:
	_select_target(Target.DEER)
	var ticks := Engine.physics_ticks_per_second
	var switch_key := InputEventKey.new()
	switch_key.physical_keycode = KEY_Q
	switch_key.pressed = true
	_unhandled_input(switch_key)
	if actor.equipped != CHARACTER.Weapon.RIFLE or actor.magazine_capacity() != 30 or actor.rounds_in_magazine != 30:
		return "Q did not equip a loaded thirty-round rifle."
	var stock_art: Node2D = actor.weapon.get_node("Stock")
	if stock_art.z_as_relative or stock_art.z_index >= actor.parts.torso.z_index:
		return "The rifle stock must be drawn behind the character's shoulder."
	for side: float in [-1.0, 1.0]:
		actor.aim = actor.parts.torso.global_position + Vector2(side * 220.0, -90.0)
		actor.advance(1.0 / ticks, 0.0)
		var grip: Vector2 = actor.weapon.to_global(CHARACTER.RIFLE_ART.FOREGRIP)
		var stock: Vector2 = actor.weapon.to_global(CHARACTER.RIFLE_ART.STOCK_CONTACT)
		var shoulder: Vector2 = actor.parts.near_arm.global_position + Vector2(-2.0 * side, 1.0)
		if stock.distance_to(shoulder) > .01:
			return "The rifle stock did not stay against the shoulder while aiming."
		if actor.weapon.reverse != (side < 0.0) or actor.parts.far_arm.visible or actor.parts.far_forearm.visible \
				or actor.parts.far_hand.global_position.distance_to(grip) > .01:
			return "The rifle must show the correct side and keep the left hand on the foregrip."
	aim_point = Vector2(220.0, 50.0)
	var fire_key := InputEventKey.new()
	fire_key.physical_keycode = KEY_SPACE
	fire_key.pressed = true
	_unhandled_input(fire_key)
	for tick in 2:
		await get_tree().physics_frame
	if actor.rounds_in_magazine != 29 or shot_range.rounds.size() != 1:
		return "The rifle did not fire immediately when pressed."
	var first: Dictionary = shot_range.rounds[0]
	if first.visual_scale >= 1.0 or absf(first.velocity.length() - SHOT_RANGE.FLIGHT_SPEED) > 2.0:
		return "The rifle projectile must be smaller and fly at pistol speed."
	var first_growth := _rifle_extra_spread()
	for tick in ceili(.22 * ticks):
		await get_tree().physics_frame
	if actor.rounds_in_magazine != 28 or _rifle_extra_spread() <= first_growth:
		return "Holding fire did not add a faster second shot and grow its spread budget."
	fire_key.pressed = false
	_input(fire_key)
	for tick in ticks / 3:
		await get_tree().physics_frame
	if actor.rounds_in_magazine != 28 or not is_zero_approx(_rifle_extra_spread()):
		return "Releasing the trigger must stop fire and clear the burst spread."
	_command("switch_weapon")
	if actor.rounds_in_magazine != 12:
		return "The pistol and rifle shared ammunition."
	_command("switch_weapon")
	if actor.rounds_in_magazine != 28:
		return "Switching weapons did not preserve the rifle magazine."
	fire_key.pressed = true
	_unhandled_input(fire_key)
	for tick in 7 * ticks:
		await get_tree().physics_frame
		if actor.reload_time >= 0.0:
			break
	if actor.rounds_in_magazine != 0 or actor.reload_time < 0.0:
		return "A continuous burst did not empty all thirty rounds and start reloading."
	fire_key.pressed = false
	_input(fire_key)
	for tick in ceili(.43 * ticks):
		await get_tree().physics_frame
	var magazine_grip: Vector2 = actor.magazine.to_global(CHARACTER.RIFLE_ART.MAGAZINE_GRIP)
	if actor.magazine.position.y < 7.0 or actor.parts.far_hand.global_position.distance_to(magazine_grip) > 1.0:
		return "The rifle's left hand did not follow its magazine during reload."
	for tick in ticks:
		await get_tree().physics_frame
	if actor.rounds_in_magazine != 30 or actor.reload_time >= 0.0:
		return "Reload did not refill the rifle to thirty rounds."
	return ""


func _check_lake_fishing() -> String:
	_select_target(Target.DEER)
	var dt := 1.0 / Engine.physics_ticks_per_second
	var ticks := Engine.physics_ticks_per_second
	actor.anchor_x = 790.0
	_command("cast")
	if fishing.active:
		return "A packed rod must be equipped before casting."
	if not fishing.backpack.equip_gear(STARTER_GEAR.ROD):
		return "The casting rod could not be equipped from the grid."
	_command("drag")
	if fishing.backpack.held_item().drag_index != 2 or fishing.reel_indicator.drag_percent != 80:
		return "The drag must be adjustable before casting and kept with the rod."
	_command("drag")
	_command("drag")
	var gear_count: int = fishing.backpack.items.size()
	for position: float in [CHARACTER.START_X, 664.0, 1545.0, PIER_END_X + 110.0]:
		actor.anchor_x = position
		actor.facing = 1.0 if position < 1000.0 else -1.0
		camera.position.x = clampf(position + 180.0, HALF_VIEW, WOODS_WIDTH - HALF_VIEW)
		var original_camera := camera.position
		_command("cast")
		if not fishing.active or actor.fishing_stance or actor.cast_time < 0.0 or actor.weapon.visible:
			return "The fishing action did not cast directly in the play area."
		if not is_equal_approx(actor.anchor_x, position) or not camera.position.is_equal_approx(original_camera) or not animal.visible:
			return "Starting fishing must preserve the current character, animal and camera view."
		for tick in ticks:
			if fishing.active:
				_advance_fishing(dt)
		if position < LAKE_FISHING.OPEN_WATER_LEFT or position > LAKE_FISHING.OPEN_WATER_RIGHT:
			if fishing.active or actor.fishing_stance or not actor.rod_in_hand or fishing_notice.text != "No fishing spot":
				return "A dry cast must show a brief warning and return the rod to hand."
			continue
		if not fishing.active or not actor.fishing_stance or not fishing.ui.visible \
				or fishing.cast_point.y <= fishing.landing_point.y or fishing.cast_point.y - DECK_Y < 80.0:
			return "The float must land well in front of the pier."
		fishing.leave()
		if not is_equal_approx(actor.anchor_x, position):
			return "Leaving fishing moved the player."
	actor.anchor_x = 790.0
	actor.facing = 1.0
	var retrieval_error := _check_cast_charge(dt, ticks)
	if retrieval_error.is_empty():
		retrieval_error = _check_empty_retrieval(dt, ticks)
	if not retrieval_error.is_empty():
		return retrieval_error
	for level in range(1, 4):
		var species: Dictionary = LAKE_FISHING.FISH[level - 1]
		var small := LAKE_FISHING.size_catch(species, .2)
		var medium := LAKE_FISHING.size_catch(species, .8)
		var trophy := LAKE_FISHING.size_catch(species, .96)
		if small.size_label != "Small" or medium.size_label != "Medium" or trophy.size_label != "Trophy" \
				or small.level != 1 or medium.level != 2 or trophy.level != 3 \
				or not (small.length < medium.length and medium.length < trophy.length) \
				or not (small.kg < medium.kg and medium.kg < trophy.kg) \
				or not (small.price < medium.price and medium.price < trophy.price):
			return "Every species needs three distinct sizes, weights and prices."
		if small.cells != species.inventory_shape.size() or medium.cells != small.cells or trophy.cells != small.cells \
				or small.inventory_shape != trophy.inventory_shape or small.icon_region != trophy.icon_region \
				or not (small.icon_scale < medium.icon_scale and medium.icon_scale < trophy.icon_scale):
			return "The footprint must stay fixed by species while the natural silhouette grows by size."
		fishing.backpack.open_catch(small)
		fishing.backpack.rotate()
		if fishing.backpack.footprint() != Vector2i(1, small.cells) or not fishing.backpack.can_place():
			return "Rotating a fish must preserve its species footprint."
		fishing.backpack.close()
		fishing._set_rod(level - 1)
		if actor.rod.to_local(actor.rod.reel_grip(0.0)).y <= 0.0:
			return "A casting rod must keep its reel under the grip."
	fishing._set_rod(0)
	if LAKE_FISHING.select_fish(1, .999).label != "Northern Pike" or LAKE_FISHING.select_fish(1, .80).label != "Lake Perch" \
			or LAKE_FISHING.select_fish(3, .80).label != "Lake Trout":
		return "Rare species must still bite on a basic rod and appear more often on higher-level rods."
	var counts := {"Small": 0, "Medium": 0, "Trophy": 0}
	for sample in 100:
		var sized := LAKE_FISHING.size_catch(LAKE_FISHING.FISH[0], (sample + .5) / 100.0)
		counts[sized.size_label] += 1
	if counts.Small != 58 or counts.Medium != 34 or counts.Trophy != 8:
		return "Trophy fish must have the rarest size roll."
	fishing.rng.seed = 423
	for outcome in ["miss", "snap", "slack", "keep", "release", "drop"]:
		var trophy_catch: bool = outcome == "keep"
		fishing._set_rod(2 if trophy_catch else (1 if outcome == "drop" else 0))
		_enter_fishing()
		if actor.cast_time < 0.0 or fishing.phase != LAKE_FISHING.Phase.CASTING:
			return "The lake action did not start the casting animation."
		for tick in ticks * 2:
			if fishing.phase == LAKE_FISHING.Phase.WAITING:
				fishing.wait_time = 0.0
			_advance_fishing(dt)
			if fishing.phase == LAKE_FISHING.Phase.BITE:
				break
		if fishing.phase != LAKE_FISHING.Phase.BITE:
			return "A cast with the first rod did not reach a perch bite."
		fishing.fish = LAKE_FISHING.size_catch(LAKE_FISHING.FISH[0], .97 if trophy_catch else (.7 if outcome == "drop" else .2))
		if outcome == "miss":
			for tick in ceili(1.2 * ticks):
				_advance_fishing(dt)
			if fishing.phase != LAKE_FISHING.Phase.WAITING or not fishing.prompt.text.contains("Missed"):
				return "The hook timing window never expired."
			fishing.leave()
			continue
		fishing.set_action_input("test", true)
		for tick in ticks / 2:
			_advance_fishing(dt)
		if fishing.phase != LAKE_FISHING.Phase.REELING or actor.reel_turn <= 0.0:
			return "Following a hook set, the reeling hand must start turning the reel."
		if fishing.prompt.text.contains("Lv."):
			return "The fight must not reveal a fish's level before it is landed."
		if fishing.fish_visible():
			return "The fish appeared while still being reeled underwater."
		if fishing.wake_ripples.is_empty():
			return "Reeling did not produce ripples on the surface."
		if fishing.line_end != fishing.fight.surface(LAKE_FISHING.LAND_SURFACE_Y):
			return "The reeled line must end at the surface contact."
		if outcome == "slack":
			var previous_ripple: Vector2 = fishing.last_ripple
			for tick in ticks / 2:
				_advance_fishing(dt)
				if previous_ripple != fishing.last_ripple:
					break
			if previous_ripple == fishing.last_ripple or fishing.last_ripple != fishing.line_end:
				return "A new ripple must start exactly where the line touches water."
			fishing.set_action_input("test", false)
			var slack_error := _check_slack_line(dt, ticks)
			if not slack_error.is_empty():
				return slack_error
			fishing.leave()
			continue
		if outcome == "snap":
			fishing.tension = 99.9
			var overloaded_progress: float = fishing.progress
			_advance_fishing(dt)
			if fishing.phase != LAKE_FISHING.Phase.REELING or fishing.reel_indicator.load_percent != 100.0 \
					or fishing.reel_indicator.arc_color != Color("#ff3737") or not fishing.prompt.text.contains("Release"):
				return "Maximum tension must show a full red warning before the line snaps."
			_advance_fishing(dt)
			if absf(fishing.reel_indicator.arc_shake) < 1.0:
				return "The tension bar must shake during the overload warning."
			for tick in ceili(1.4 * ticks):
				_advance_fishing(dt)
			if fishing.phase != LAKE_FISHING.Phase.REELING or not is_equal_approx(fishing.progress, overloaded_progress):
				return "A loaded line must leave time to react without landing the fish."
			fishing.set_action_input("test", false)
			_advance_fishing(dt)
			if fishing.phase != LAKE_FISHING.Phase.REELING or fishing.tension >= 100.0 \
					or fishing.reel_indicator.arc_shake != 0.0 or fishing.prompt.text.contains("under strain"):
				return "Releasing the reel must relieve the line and stop the warning."
			fishing.set_action_input("test", true)
			fishing.tension = 99.9
			_advance_fishing(dt)
			for tick in ceili(1.45 * ticks):
				_advance_fishing(dt)
			if fishing.phase != LAKE_FISHING.Phase.REELING:
				return "A second overload must start a fresh warning."
			for tick in ceili(.1 * ticks):
				_advance_fishing(dt)
			fishing.set_action_input("test", false)
			if fishing.phase != LAKE_FISHING.Phase.READY or fishing_notice.text != "Line broke":
				return "The line did not snap after 1.5 seconds at maximum tension."
			continue
		for tick in 28 * ticks:
			if fishing.phase == LAKE_FISHING.Phase.REELING:
				if fishing.tension >= 76.0:
					fishing.set_action_input("test", false)
				elif fishing.tension <= 48.0:
					fishing.set_action_input("test", true)
			_advance_fishing(dt)
			if fishing.phase == LAKE_FISHING.Phase.CAUGHT or not fishing.active:
				break
		fishing.set_action_input("test", false)
		var tip: Vector2 = actor.rod.line_tip()
		var fish_at: Vector2 = fishing.suspended_fish_position()
		if fishing.phase != LAKE_FISHING.Phase.CAUGHT or not fishing.fish_visible() or fish_at.y <= tip.y \
				or not is_equal_approx(tip.distance_to(fish_at), LAKE_FISHING.HANG_LENGTH):
			return "The fish did not hang beneath the raised rod (%s, phase %d, progress %.2f, tension %.1f)." % [outcome, fishing.phase, fishing.progress, fishing.tension]
		if not fishing.prompt.text.contains("%.2f kg" % fishing.fish.kg) \
				or not fishing.prompt.text.contains("$%d" % fishing.fish.price):
			return "Show the catch's weight and price before keep or release."
		var start_angle: float = fishing.swing_angle
		for tick in ticks / 4:
			_advance_fishing(dt)
		if absf(fishing.swing_angle - start_angle) < .025:
			return "The lifted catch did not swing under the line."
		if outcome == "keep":
			fishing.set_action_input("test", true)
			fishing.set_action_input("test", false)
			var backpack: Panel = fishing.backpack
			if not backpack.visible or backpack.footprint() != Vector2i.ONE or backpack.items.size() != gear_count \
					or backpack.pending.level != 3 or not backpack.can_place():
				return "A trophy perch must open a visible one-cell preview in an available spot."
			backpack.move_cursor(LAKE_FISHING.FISHING_BACKPACK.PISTOL_START_CELL)
			backpack.confirm()
			if backpack.can_place() or backpack.items.size() != gear_count:
				return "A preview on the packed pistol must stay unplaced."
			backpack.move_cursor(Vector2i(0, -4))
			var rotate_key := InputEventKey.new()
			rotate_key.physical_keycode = KEY_R
			rotate_key.pressed = true
			_unhandled_input(rotate_key)
			if backpack.footprint() != Vector2i.ONE or not backpack.can_place():
				return "Rotating the perch must keep its one-cell footprint."
			var place_key := InputEventKey.new()
			place_key.physical_keycode = KEY_E
			place_key.pressed = true
			_unhandled_input(place_key)
			if backpack.items.size() != gear_count + 1 or not backpack.items.back().vertical or fishing.phase != LAKE_FISHING.Phase.READY:
				return "The rotated catch was not committed to the chosen cells."
			backpack.confirm()
			backpack.rotate()
			backpack.close()
			if not backpack.items.back().vertical:
				return "Closing a move must preserve the stored fish's orientation."
		else:
			if outcome == "drop":
				fishing.interact()
				fishing.backpack.move_cursor(LAKE_FISHING.FISHING_BACKPACK.PISTOL_START_CELL)
				fishing.backpack.rotate()
				if fishing.backpack.can_place():
					return "A rotated preview must collide with an occupied cell."
				fishing.backpack.drop_button.pressed.emit()
			else:
				fishing.secondary_action()
			for tick in ticks:
				_advance_fishing(dt)
				if fishing.phase == LAKE_FISHING.Phase.READY:
					break
			if fishing.phase != LAKE_FISHING.Phase.READY or fishing.backpack.items.size() != gear_count + 1:
				return "Releasing the catch must leave the backpack empty of that fish."
			if fishing.release_splash_age >= LAKE_FISHING.RELEASE_SPLASH_DURATION \
					or fishing.release_splash_at.y != fishing.landing_point.y:
				return "Releasing or dropping a fish must leave a splash at the water surface."
	var difficulty_error := _check_trophy_run(dt, ticks)
	if difficulty_error.is_empty():
		difficulty_error = _check_perch_drag(dt, ticks)
	if difficulty_error.is_empty():
		difficulty_error = _check_fishing_difficulty()
	if not difficulty_error.is_empty():
		return difficulty_error
	fishing.leave()
	if fishing.active or actor.fishing_stance or not is_equal_approx(actor.anchor_x, 790.0):
		return "Leaving fishing changed the player's position or stance."
	return ""


func _check_cast_charge(dt: float, ticks: int) -> String:
	var key := InputEventKey.new()
	key.physical_keycode = KEY_E
	key.pressed = true
	var release_key := key.duplicate() as InputEventKey
	release_key.pressed = false
	_unhandled_input(key)
	for tick in 12:
		_advance_fishing(dt)
	_input(release_key)
	if actor.cast_winding_up or not is_equal_approx(fishing.cast_point.x - actor.anchor_x, LAKE_FISHING.CAST_RANGE):
		return "A quick tap must keep the standard casting animation and range."
	fishing.leave()
	_unhandled_input(key)
	for tick in ceili(CHARACTER.CAST_WINDUP_TIME * ticks):
		_advance_fishing(dt)
	var raised_arm: float = actor.parts.near_arm.rotation
	var half_charge_time := lerpf(CHARACTER.CAST_WINDUP_TIME, LAKE_FISHING.CAST_HOLD_LIMIT, .5)
	for tick in roundi((half_charge_time - CHARACTER.CAST_WINDUP_TIME) * ticks):
		_advance_fishing(dt)
	if not actor.cast_winding_up or not is_equal_approx(actor.cast_time, CHARACTER.CAST_WINDUP_TIME) \
			or not is_equal_approx(fishing.time, CHARACTER.CAST_WINDUP_TIME) or actor.parts.near_arm.rotation > raised_arm - .08:
		return "Holding cast must gradually draw the raised arm back while keeping the float in hand."
	fishing.set_action_input("button", false)
	if not actor.cast_winding_up:
		return "Releasing another input must not fire a held cast."
	_input(release_key)
	if not is_equal_approx(fishing.cast_point.x - actor.anchor_x, LAKE_FISHING.CAST_RANGE * 1.5):
		return "Letting go halfway through the charge must cast one and a half times as far."
	fishing.leave()
	actor.anchor_x = 1304.0
	actor.facing = -1.0
	_command("cast", 0)
	for tick in roundi(LAKE_FISHING.CAST_HOLD_LIMIT * ticks) - 1:
		_advance_fishing(dt)
	if not actor.cast_winding_up:
		return "The maximum-range cast must wait for the full five-second hold."
	_advance_fishing(dt)
	if actor.cast_winding_up or not is_equal_approx(actor.anchor_x - fishing.cast_point.x, LAKE_FISHING.CAST_RANGE * 2.0):
		return "Five seconds must automatically release one cast at twice the range, including facing left."
	for tick in ticks:
		_advance_fishing(dt)
	if fishing.phase != LAKE_FISHING.Phase.WAITING or not is_zero_approx(fishing.progress):
		return "Keeping the cast button held after automatic release must not recast or reel in."
	fishing.set_action_input(0, false)
	fishing.leave()
	actor.anchor_x = 790.0
	actor.facing = 1.0
	return ""


func _check_empty_retrieval(dt: float, ticks: int) -> String:
	_enter_fishing()
	for tick in 6 * ticks:
		_advance_fishing(dt)
	if fishing.phase != LAKE_FISHING.Phase.WAITING or fishing.wait_time < LAKE_FISHING.FIRST_BITE_DELAY.x:
		return "A fresh cast must give the float a longer wait before the first bite roll."
	fishing.set_action_input("retrieve", true)
	for tick in ticks / 3:
		_advance_fishing(dt)
	if not fishing.pulling or fishing.progress <= 0.0 or fishing.wake_ripples.is_empty():
		return "Reeling before a bite must pull the float and move its wake."
	for tick in ticks / 2:
		fishing.wait_time = 0.0
		_advance_fishing(dt)
		if fishing.phase == LAKE_FISHING.Phase.BITE:
			break
	if fishing.phase != LAKE_FISHING.Phase.BITE:
		return "A bite must remain possible during an empty retrieve."
	fishing.set_action_input("retrieve", false)
	fishing.stop_fishing()
	for tick in 3 * ticks:
		_advance_fishing(dt)
		if not fishing.active:
			break
	if fishing.active or actor.fishing_stance or not actor.rod_in_hand:
		return "Fishing must release movement once the whole line returns to the rod in hand."
	return ""


func _check_slack_line(dt: float, ticks: int) -> String:
	fishing.fight.burst_left = 0.0
	fishing.fight.pause_left = 12.0
	for tick in ticks:
		_advance_fishing(dt)
		if fishing.tension == 0.0:
			break
	for tick in ceili(.85 * ticks):
		_advance_fishing(dt)
	if fishing.reel_indicator.load_percent != 0.0 or fishing.reel_indicator.track_color != LAKE_FISHING.FISHING_REEL.TRACK:
		return "Brief slack should leave the empty meter visible without an alarm."
	for tick in ceili(.25 * ticks):
		_advance_fishing(dt)
	if fishing.reel_indicator.track_color == LAKE_FISHING.FISHING_REEL.TRACK or not fishing.prompt.text.contains("Line slack"):
		return "Sustained slack should warn on the empty meter before the fish escapes."
	fishing.set_action_input("test", true)
	_advance_fishing(dt)
	fishing.set_action_input("test", false)
	if fishing.slack_time != 0.0 or fishing.reel_indicator.track_color != LAKE_FISHING.FISHING_REEL.TRACK:
		return "Reeling during the warning must recover tension and cancel the alert."
	for tick in ceili(2.4 * ticks):
		_advance_fishing(dt)
	if fishing.phase != LAKE_FISHING.Phase.REELING:
		return "Recovering the line must restart the full slack grace period."
	for tick in ceili(.5 * ticks):
		_advance_fishing(dt)
	if fishing.phase != LAKE_FISHING.Phase.WAITING or not fishing.prompt.text.contains("Fish escaped"):
		return "The fish must escape after the line stays slack through the warning."
	return ""


func _check_trophy_run(dt: float, ticks: int) -> String:
	fishing._set_rod(0)
	_enter_fishing()
	actor.cast_time = -1.0
	actor.fishing_stance = true
	fishing.progress = .996
	fishing.fish = LAKE_FISHING.size_catch(LAKE_FISHING.FISH[0], .97)
	fishing.drag_index = 2
	fishing._set_phase(LAKE_FISHING.Phase.REELING)
	var start_distance: float = fishing.fight.distance()
	fishing.set_action_input("trophy-test", true)
	for tick in ticks:
		_advance_fishing(dt)
	if fishing.phase != LAKE_FISHING.Phase.REELING or fishing.fight.distance() < start_distance + 12.0:
		return "A trophy hooked beside the pier must take line before a basic rod can lift it."
	if fishing.wake_ripples.is_empty() or fishing.last_ripple.distance_to(fishing.line_end) > LAKE_FISHING.RIPPLE_SPACING:
		return "The fish's opening run must make the reel wake at the line's actual water contact."
	fishing.leave()
	return ""


func _check_perch_drag(dt: float, ticks: int) -> String:
	var medium := LAKE_FISHING.size_catch(LAKE_FISHING.FISH[0], .70)
	var trophy := LAKE_FISHING.size_catch(LAKE_FISHING.FISH[0], .96)
	var model := LAKE_FISHING.FISH_FIGHT
	fishing._set_rod(2)
	_enter_fishing()
	actor.cast_time = -1.0
	actor.fishing_stance = true
	for index in 3:
		fishing._reset_line()
		fishing.fish = medium
		fishing.drag_index = index
		fishing._set_phase(LAKE_FISHING.Phase.REELING)
		fishing.fight.burst_left = 2.0
		fishing.fight.run_direction = Vector2.DOWN
		for tick in ticks / 2:
			_advance_fishing(dt)
		var expected := minf(70.0, model.DRAG_LIMITS[index])
		var payout := 92.0 * maxf(0.0, 70.0 - model.DRAG_LIMITS[index]) / 100.0
		if not is_equal_approx(fishing.tension, expected) or not is_equal_approx(fishing.fight.payout_speed, payout):
			return "A Lv. 2 perch and Lv. 3 rod must pay out 30%, 10% or nothing at the three drag settings."
		if (payout > 0.0) != (fishing.fight.at.y > model.CAST_OFFSHORE):
			return "Only a fish that overcomes the drag should pull line off the reel."
	fishing.set_action_input("drag-test", true)
	_advance_fishing(dt)
	fishing.set_action_input("drag-test", false)
	if fishing.tension <= 70.0:
		return "Reeling into a run must add load beyond the fish's own pull."
	fishing.fight.burst_left = 0.0
	fishing.fight.pause_left = 1.0
	for tick in ticks / 3:
		_advance_fishing(dt)
	if fishing.tension >= 70.0 or fishing.fight.payout_speed > 0.0:
		return "A resting fish must stop paying out line and let tension fall."
	for edge in ["shore", "distance"]:
		if not fishing.active:
			_enter_fishing()
			actor.cast_time = -1.0
			actor.fishing_stance = true
		fishing.fish = trophy
		fishing._set_phase(LAKE_FISHING.Phase.REELING)
		fishing.fight.at = Vector2(LAKE_FISHING.OPEN_WATER_LEFT, 200.0) if edge == "shore" \
			else fishing.fight.angler + Vector2(0.0, model.MAX_DISTANCE + 1.0)
		_advance_fishing(dt)
		if fishing.active or fishing.phase != LAKE_FISHING.Phase.READY or fishing_notice.text != "Line broke":
			return "The line must break and show the same notice at the shore and at twenty metres."
	fishing.leave()
	return ""


func _check_fishing_difficulty() -> String:
	var ticks := Engine.physics_ticks_per_second
	var dt := 1.0 / ticks
	var perch := LAKE_FISHING.size_catch(LAKE_FISHING.FISH[0], .7)
	var weak_tension := 0.0
	var weak_progress := 0.0
	for rod_level in [1, 2]:
		_enter_fishing()
		fishing._reset_line()
		actor.cast_time = -1.0
		actor.fishing_stance = true
		fishing._set_rod(rod_level - 1)
		fishing.fish = perch
		fishing._set_phase(LAKE_FISHING.Phase.REELING)
		fishing.set_action_input("difficulty", true)
		for tick in ceili(.6 * ticks):
			_advance_fishing(dt)
		if rod_level == 1:
			weak_tension = fishing.tension
			weak_progress = fishing.progress
			if weak_tension < 45.0 or not fishing.prompt.text.contains("short bursts"):
				return "A level-two perch should quickly load a level-one rod."
		elif fishing.tension >= weak_tension or fishing.progress <= weak_progress:
			return "The stronger rod must make more progress at lower tension on the same catch."
		for tick in 14 * ticks:
			if rod_level == 2 and fishing.phase == LAKE_FISHING.Phase.REELING:
				if fishing.tension >= 76.0:
					fishing.set_action_input("difficulty", false)
				elif fishing.tension <= 48.0:
					fishing.set_action_input("difficulty", true)
			_advance_fishing(dt)
			if fishing.phase == LAKE_FISHING.Phase.CAUGHT or fishing.phase == LAKE_FISHING.Phase.READY:
				break
		fishing.set_action_input("difficulty", false)
		if rod_level == 1 and (fishing.phase != LAKE_FISHING.Phase.READY or fishing_notice.text != "Line broke"):
			return "Holding the reel on an under-level rod should snap the line before landing the fish."
		if rod_level == 2 and fishing.phase != LAKE_FISHING.Phase.CAUGHT:
			return "A matching rod should land the same perch with pauses during runs."
		fishing.leave()
	_enter_fishing()
	fishing._reset_line()
	actor.cast_time = -1.0
	actor.fishing_stance = true
	fishing._set_rod(0)
	fishing.fish = perch
	fishing._set_phase(LAKE_FISHING.Phase.REELING)
	var pauses := 0
	for tick in 36 * ticks:
		if fishing.tension >= 86.0 and fishing.held.has("difficulty"):
			fishing.set_action_input("difficulty", false)
			pauses += 1
		elif fishing.tension <= 50.0:
			fishing.set_action_input("difficulty", true)
		_advance_fishing(dt)
		if fishing.phase == LAKE_FISHING.Phase.CAUGHT or fishing.phase == LAKE_FISHING.Phase.READY:
			break
	fishing.set_action_input("difficulty", false)
	if fishing.phase != LAKE_FISHING.Phase.CAUGHT or pauses < 2:
		return "The basic rod must still be able to land the stronger fish with repeated pulls and pauses (phase %d, progress %.2f, tension %.1f, pauses %d)." % [fishing.phase, fishing.progress, fishing.tension, pauses]
	return ""


func _check_player_gait() -> String:
	var dt := 1.0 / Engine.physics_ticks_per_second
	for direction: float in [-1.0, 1.0]:
		actor.reset_pose()
		actor.anchor_x = STAGE_WIDTH * .5
		actor.aim = Vector2(actor.anchor_x + direction * 650.0, 313.0)
		for health: int in [100, 99, 67, 50, 49, 34, 1, 0]:
			var expected := CHARACTER.RUN_SPEED * (health / 100.0)
			actor.advance(dt, direction, CHARACTER.STAGE_LEFT, CHARACTER.STAGE_RIGHT, health)
			if absf(actor.move_speed) > expected + .001:
				return "The top speed did not decrease immediately with health."
			for tick in 40:
				actor.advance(dt, direction, CHARACTER.STAGE_LEFT, CHARACTER.STAGE_RIGHT, health)
			if not is_equal_approx(actor.move_speed, direction * expected):
				return "Movement speed is incorrect at %d%% health." % health
			var should_run: bool = health >= 50
			if not is_equal_approx(actor.run_blend, float(should_run)):
				return "The gait did not switch below 50 percent health."
			if health != 100 and health != 49:
				continue
			var airborne := false
			for sample in 40:
				actor.gait_phase = sample / 40.0
				actor._pose(dt)
				var soles := []
				for side in ["near", "far"]:
					var thigh: Node2D = actor.parts[side + "_thigh"]
					var shin: Node2D = actor.parts[side + "_shin"]
					var boot: Node2D = actor.parts[side + "_boot"]
					var bend: float = angle_difference(thigh.rotation, shin.rotation) * direction
					if bend < 0.0 or bend > CHARACTER.KNEE_LIMIT + .001:
						return "A knee bent outside its forward hinge range."
					var boot_art: Sprite2D = boot.get_node("Art/Sprite")
					var collar := CHARACTER.BOOT_COLLAR
					if boot_art.flip_h:
						collar.x = CHARACTER.BOOT_SIZE.x - collar.x
					if boot_art.to_global(collar / boot_art.scale).distance_to(shin.to_global(Vector2(0, CHARACTER.SHIN))) > .01:
						return "A boot collar moved away from the pant cuff."
					var sole_x := (CHARACTER.BOOT_TOE if boot.rotation * direction > 0.0 else CHARACTER.BOOT_HEEL) * direction
					soles.append(boot.to_global(Vector2(sole_x, CHARACTER.BOOT_SOLE)).y)
				airborne = airborne or maxf(soles[0], soles[1]) < DECK_Y - .2
			if airborne != should_run:
				return "Running must have a flight phase and walking must keep one foot down."
	return ""


func _check_empty_run() -> String:
	var dt := 1.0 / Engine.physics_ticks_per_second
	for direction in [-1.0, 1.0]:
		var armed_bend := 0.0
		for free_hands in [false, true]:
			actor.holstered = free_hands
			actor.reset_pose()
			actor.anchor_x = STAGE_WIDTH * .5
			actor.aim = Vector2(actor.anchor_x + direction * 650.0, 313.0)
			for tick in 45:
				actor.advance(dt, direction)
			if not is_equal_approx(absf(actor.move_speed), CHARACTER.RUN_SPEED):
				return "Running speed must stay the same with and without a weapon."
			var peak_bend := 0.0
			for sample in 60:
				actor.gait_phase = sample / 60.0
				actor._pose(dt)
				for side in ["near", "far"]:
					var thigh: Node2D = actor.parts[side + "_thigh"]
					var shin: Node2D = actor.parts[side + "_shin"]
					var bend := angle_difference(thigh.rotation, shin.rotation) * float(direction)
					peak_bend = maxf(peak_bend, bend)
			if not free_hands:
				armed_bend = peak_bend
			elif peak_bend > armed_bend - .20:
				return "The empty-handed running pose must bend the knees less than the armed pose."
		actor.gait_phase = 0.0
		actor._pose(dt)
		if (actor.parts.near_arm.rotation - actor.parts.far_arm.rotation) * direction < .80:
			return "Empty-handed running must swing each arm against its matching leg."
	actor.holstered = false
	actor.reset_pose()
	return ""


func _check_deer_gait(deer: Node2D) -> String:
	var ticks := Engine.physics_ticks_per_second
	_command("reset")
	deer.pace = true
	for tick in ticks / 4:
		await get_tree().physics_frame
	if deer.alarm > 0.0 or deer.speed > DEER.WALK_SPEED or deer.lane <= DEER.SPAWN_X:
		return "The deer did not patrol with the player outside the twelve-metre radius."
	_command("reset")
	actor.anchor_x = deer.lane - DEER.ALERT_DISTANCE + .5
	for tick in ticks / 2:
		await get_tree().physics_frame
	if deer.alarm <= 0.0 or deer.speed <= DEER.WALK_SPEED or deer.lane <= DEER.SPAWN_X:
		return "A nearby player did not trigger an escape away from them."
	_command("reset")
	var shot_lane := 520.0
	deer.lane = shot_lane
	deer._pose()
	actor.anchor_x = 1380.0
	var body: RigidBody2D = deer.parts.body
	shot_range.shoot(Vector2(actor.anchor_x - 25.0, body.global_position.y - 9.0), Vector2.LEFT)
	for tick in ticks:
		await get_tree().physics_frame
	if deer.fallen or deer.health >= DEER.MAX_HEALTH or deer.speed <= DEER.WALK_SPEED or deer.lane >= shot_lane:
		return "The first non-lethal hit did not trigger an escape from outside the radius."
	var first := DEER.hoof_cycle(.1, .64, 35.0, 11.0)
	var later := DEER.hoof_cycle(.2, .64, 35.0, 11.0)
	if first.y != 0.0 or later.y != 0.0 or not is_equal_approx(first.x - later.x, 3.5):
		return "A grounded walking hoof slipped relative to the deer stride."
	if DEER.hoof_cycle(.6, .31, 113.0, 27.0).y > -20.0:
		return "The running hoof did not lift during its swing."
	return ""


func _check_damage_falloff(deer: Node2D) -> String:
	for sample: Vector2 in [Vector2(0, 1), Vector2(2, 1), Vector2(7, 2.0 / 3.0),
			Vector2(12, 1.0 / 3.0), Vector2(17, 0), Vector2(18, 0)]:
		if absf(SHOT_RANGE.damage_multiplier(sample.x * SHOT_RANGE.METRE) - sample.y) > .00001:
			return "Incorrect linear falloff at %s metres." % sample.x
	_command("reset")
	deer.pace = false
	actor.anchor_x = 550.0
	var hurt_shape: CollisionShape2D = deer.parts.body.get_node("HurtShape")
	var half_width := (hurt_shape.shape as CapsuleShape2D).height * .5
	var distance := SHOT_RANGE.THIRD_DAMAGE_RANGE + half_width
	shot_range.shoot(hurt_shape.global_position - Vector2(distance, 8.0), Vector2.RIGHT)
	if not is_equal_approx(shot_range.rounds[0].velocity.length(), 2655.0):
		return "The pistol projectile did not launch at 150 percent of its previous speed."
	for tick in Engine.physics_ticks_per_second / 2:
		await get_tree().physics_frame
	if absf(deer.health - (100.0 - 10.0 / 3.0)) > .015 or not deer.health_meter.visible:
		return "A real projectile at twelve metres did not apply fractional body damage."
	return ""


func _check_snake() -> String:
	_select_target(Target.SNAKE)
	var snake := animal
	var ticks := Engine.physics_ticks_per_second
	var starting_x: float = snake.lane
	var starting_bend: float = snake.spine[9].y - snake.spine[15].y
	actor.anchor_x = snake.lane - 5.0 * SNAKE.METRE - 30.0
	for tick in ticks / 3:
		await get_tree().physics_frame
	if snake.aggro or snake.lane >= starting_x or absf(snake.spine[9].y - snake.spine[15].y - starting_bend) < 1.0:
		return "The snake did not patrol normally outside five metres."
	if not is_equal_approx(snake.speed, -28.0):
		return "The snake's normal patrol must retain its original crawl speed."
	_command("reset")
	actor.anchor_x = snake.lane - 5.0 * SNAKE.METRE + 1.0
	for tick in ticks / 2:
		await get_tree().physics_frame
	if not snake.aggro or not is_equal_approx(snake.speed, -146.0):
		return "A player within five metres must trigger the doubled chase speed."
	for side: float in [-1.0, 1.0]:
		_command("reset")
		actor.anchor_x = snake.lane + side * 95.0
		for tick in ticks:
			await get_tree().physics_frame
			if player_health < 100:
				break
		if player_health != 85 or snake.facing != side or not snake.bite_connected:
			return "The snake failed to lunge and bite for fifteen health."
		for tick in ticks / 5:
			await get_tree().physics_frame
		if player_health != 85:
			return "One snake bite dealt damage more than once."
	_command("reset")
	actor.anchor_x = snake.lane - SNAKE.ATTACK_DISTANCE
	actor.aim = snake.head.global_position
	_advance_combatants(1.0 / ticks, 0.0)
	for tick in ceili(.28 * ticks):
		_advance_combatants(1.0 / ticks, -1.0)
		if player_health < 100:
			break
	if player_health != 85 or snake.attack_time > SNAKE.LUNGE_END:
		return "The fast lunge failed to catch a player retreating from bite range."
	_command("reset")
	var expected_rng := RandomNumberGenerator.new()
	expected_rng.seed = 5849
	shot_range.impact_rng.seed = expected_rng.seed
	var saw_miss := false
	var saw_roll := false
	for attempt in 26:
		shot_range.clear()
		var should_hit := expected_rng.randf() < .33
		var before: float = snake.health
		var was_aggro: bool = snake.aggro
		var center: Vector2 = snake.to_global(snake.spine[11])
		shot_range.shoot(center - Vector2(0.0, 76.0), Vector2.DOWN)
		for tick in 9:
			await get_tree().physics_frame
		var expected_health := maxf(0.0, before - (40.0 if should_hit else 0.0))
		if snake.health != expected_health or shot_range.impact_rng.state != expected_rng.state:
			return "The snake did not roll exactly once per projectile or apply forty damage on a close hit."
		if shot_range.hits.is_empty() or shot_range.hits[0].target != should_hit:
			return "A missed snake shot did not continue through to the deck."
		if snake.aggro != (was_aggro or should_hit):
			return "The snake must start chasing a distant shooter on a registered hit."
		saw_miss = saw_miss or not should_hit
		if snake.fallen:
			var death_x: float = snake.lane
			var back_uv: Vector2 = snake.skin.uv[18]
			for tick in 2 * ticks / 3:
				await get_tree().physics_frame
			if snake.lane != death_x or snake.head.scale.y >= 0.0 or snake.skin.uv[18].y <= back_uv.y:
				return "The snake did not stop and turn belly-up when killed."
			saw_roll = true
			snake.reset_pose()
	if not saw_miss or not saw_roll:
		return "The snake fixture did not exercise a projectile miss and a lethal roll."
	return ""


func _check_deer_leg_skins(deer: Node2D) -> bool:
	deer._update_skin()
	var row := DEER.LEG_SKIN.KNEE_ROW
	for i in DEER.LEGS.size():
		var leg: String = DEER.LEGS[i]
		var mesh: Polygon2D = deer.leg_skins[i]
		var first := 2 * row
		var second := first + 1
		# Both sides of the bend must use the same vertex pair at the joint.
		for face_index in [2 * row - 1, 2 * row]:
			var face: PackedInt32Array = mesh.polygons[face_index]
			if not face.has(first) or not face.has(second):
				return false
		var center := mesh.polygon[first].lerp(mesh.polygon[second], .5)
		var knee: Node2D = deer.parts[leg + "_lower"].get_node("Art")
		if center.distance_to(deer.to_local(knee.global_position)) > .01:
			return false
	return true


func _check_boar() -> String:
	_select_target(Target.BOAR)
	var boar := animal
	var ticks := Engine.physics_ticks_per_second
	actor.anchor_x = boar.lane - 10.0 * BOAR.METRE - 20.0
	for tick in ticks / 4:
		await get_tree().physics_frame
	if boar.aggro or boar.lane >= BOAR.SPAWN_X:
		return "The boar did not patrol normally outside ten metres."
	actor.anchor_x = boar.lane - 10.0 * BOAR.METRE + .5
	for tick in ticks / 3:
		await get_tree().physics_frame
	if not boar.aggro or boar.speed <= 44.0 or boar.facing > 0.0:
		return "A player just inside ten metres did not trigger a charge."
	for side: float in [-1.0, 1.0]:
		_command("reset")
		if side > 0.0:
			boar.lane = 490.0
			boar._pose()
		actor.anchor_x = boar.lane + side * 13.5 * BOAR.METRE
		var body: RigidBody2D = boar.parts.body
		shot_range.shoot(Vector2(actor.anchor_x - side * 27.0, body.global_position.y - 3.0), Vector2(-side, 0.0))
		for tick in ticks:
			await get_tree().physics_frame
			if not boar.marks.is_empty():
				break
			if boar.aggro:
				return "The boar charged before the distant projectile hit."
		if boar.health >= BOAR.MAX_HEALTH or not boar.aggro or absf(actor.anchor_x - boar.lane) <= BOAR.SIGHT_RANGE:
			return "A hit from outside ten metres did not trigger the boar's charge."
		for tick in 6 * ticks:
			await get_tree().physics_frame
			if player_health < 100:
				break
		if player_health != 72 or boar.facing != side:
			return "The boar did not ram the distant shooter for 28 health."
		for tick in ticks / 4:
			await get_tree().physics_frame
		if player_health != 72:
			return "A single boar ram dealt damage more than once."
	_command("reset")
	boar.pace = false
	var torso: RigidBody2D = boar.parts.body
	for hit in range(1, 40):
		boar.receive_shot(torso, torso.global_position, Vector2.LEFT)
		if boar.health != 100.0 - hit * 2.5 or boar.fallen:
			return "The boar's close body-shot damage is incorrect."
	shot_range.shoot(torso.global_position + Vector2(110.0, 0.0), Vector2.LEFT)
	for tick in ticks:
		await get_tree().physics_frame
	if not boar.fallen or boar.health != 0.0 or absf(torso.global_position.x - torso.death_x) > 1.0:
		return "The fortieth close body shot did not drop the boar in place."
	if not _check_deer_leg_skins(boar):
		return "A boar leg separated during its fall."
	return _check_boar_contact(boar)


func _check_boar_contact(boar: Node2D) -> String:
	var ticks := Engine.physics_ticks_per_second
	var dt := 1.0 / ticks
	for side: float in [-1.0, 1.0]:
		_command("reset")
		boar.pace = true
		actor.anchor_x = boar.lane + side * 115.0
		actor.aim = boar.parts.body.global_position
		var reached_stop := false
		var windup_angle := 0.0
		var strike_angle := 0.0
		for tick in 2 * ticks:
			_advance_combatants(dt, -side)
			var clearance: float = (actor.anchor_x - boar.player_stop_x(side)) * side
			if clearance < -.01:
				return "The player or boar crossed the live contact boundary."
			reached_stop = reached_stop or absf(clearance) < .01
			var neck_angle: float = boar.parts.neck.rotation * side
			if boar.attack_time < BOAR.WINDUP_END:
				windup_angle = maxf(windup_angle, neck_angle)
			elif boar.attack_time <= BOAR.RAM_END:
				strike_angle = minf(strike_angle, neck_angle)
			if player_health == 72:
				break
		if not reached_stop or player_health != 72 or actor.scratch_marks.size() != 1:
			return "The closest ram must still hit and scratch the stopped player."
		var impact_x: float = boar.lane
		for tick in ticks / 5:
			_advance_combatants(dt, -side)
			strike_angle = minf(strike_angle, boar.parts.neck.rotation * side)
		if not is_equal_approx(boar.lane, impact_x) or player_health != 72:
			return "The boar kept moving or struck again during the same ram."
		if windup_angle - strike_angle < .5:
			return "The boar's neck did not pull back and snap forward."
		var scratch: Array = actor.scratch_marks.values()[0]
		if scratch.size() != 1 or scratch[0].lines != 1:
			return "A tusk hit must leave one red scratch on the contacted body part."
		var head: RigidBody2D = boar.parts.head
		for hit in 3:
			boar.receive_shot(head, head.global_position, Vector2(-side, 0.0))
		for tick in 2 * ticks:
			_advance_combatants(dt, -side)
		if (actor.anchor_x - boar.lane) * side >= 0.0:
			return "A downed boar still blocked the player."
	return ""


func _check_bear() -> String:
	var dt := 1.0 / Engine.physics_ticks_per_second
	_select_target(1)
	var bear := animal
	bear.advance(dt, bear.lane - BEAR.SIGHT_RANGE - 1.0)
	bear.advance(dt, bear.lane + 100.0)
	if bear.aggro:
		return "The bear saw the player outside its sight range or behind it."
	bear.advance(dt, bear.lane - BEAR.SIGHT_RANGE + .5)
	if not bear.aggro or bear.speed <= 0.0:
		return "The bear did not chase a visible player within twelve metres."
	if not _check_bear_paws(bear):
		return "A planted bear paw rolled outward during a charge."
	if not _check_single_paw_swipe(bear):
		return "The bear must keep its far paw in place while the near paw swipes."
	var retaliation_error := await _check_bear_long_range_retaliation(bear)
	if not retaliation_error.is_empty():
		return retaliation_error
	_command("reset")
	bear.pace = false
	var torso: RigidBody2D = bear.parts.body
	for hit in range(1, 50):
		bear.receive_shot(torso, torso.global_position, Vector2.LEFT)
		if bear.health != 100 - hit * 2 or bear.fallen:
			return "Bear body-hit damage is incorrect after hit %s." % hit
	shot_range.shoot(torso.global_position + Vector2(170, -8), Vector2.LEFT)
	for frame in 16:
		await get_tree().process_frame
	if not bear.fallen or bear.health != 0 or bear.marks.size() != 32:
		return "The fiftieth body shot must kill the bear without exceeding 32 marks."
	_command("reset")
	bear.pace = false
	for head_hit in range(1, 4):
		var head: Node2D = bear.parts.head.get_node("HurtShape")
		shot_range.shoot(head.global_position - Vector2(115, 0), Vector2.RIGHT)
		for frame in 12:
			await get_tree().process_frame
		if bear.health != maxi(0, 100 - head_hit * 34) or bear.fallen != (head_hit == 3):
			return "Close bear head hits must remove 34 percent of maximum health."
	_command("reset")
	bear.pace = true
	actor.anchor_x = bear.lane - 82.0
	for frame in 26:
		await get_tree().process_frame
	actor.anchor_x = bear.lane - 190.0
	for frame in 24:
		await get_tree().process_frame
	if player_health != 100:
		return "The bear hit the player outside its claw reach."
	if not actor.scratch_marks.is_empty():
		return "A missed swipe left a claw mark."
	_command("reset")
	actor.anchor_x = bear.lane - 82.0
	var health_samples: Array[int] = []
	var last := player_health
	for frame in 320:
		await get_tree().process_frame
		if player_health != last:
			health_samples.append(player_health)
			last = player_health
	if health_samples != [67, 34, 1, 0] or not actor.fallen:
		return "Each connected claw swipe must remove 33 percent once."
	var marks := 0
	for sprite: Sprite2D in actor.scratch_marks:
		marks += actor.scratch_marks[sprite].size()
		for scratch in actor.scratch_marks[sprite]:
			if scratch.lines != 3:
				return "A bear claw must still leave three scratches."
		if sprite.material == null:
			return "A claw mark did not stay on the struck sprite through the fall."
	if marks != 4:
		return "Each connected swipe must leave one local mark."
	_command("reset")
	if not actor.scratch_marks.is_empty():
		return "Claw marks remained after resetting the encounter."
	return _check_close_bear_swipes(bear, dt)


func _check_bear_long_range_retaliation(bear: Node2D) -> String:
	var ticks := Engine.physics_ticks_per_second
	for side: float in [-1.0, 1.0]:
		_command("reset")
		if side > 0.0:
			bear.lane = 490.0
			bear._pose()
		actor.anchor_x = bear.lane + side * 13.5 * BEAR.METRE
		var torso: RigidBody2D = bear.parts.body
		var muzzle := Vector2(actor.anchor_x - side * 27.0, torso.global_position.y - 8.0)
		shot_range.shoot(muzzle, Vector2(-side, 0.0))
		for tick in ticks:
			await get_tree().physics_frame
			if not bear.marks.is_empty():
				break
			if bear.aggro:
				return "The bear charged before the distant bullet hit."
		if bear.marks.is_empty() or bear.health >= BEAR.MAX_HEALTH or not bear.aggro \
				or absf(actor.anchor_x - bear.lane) <= BEAR.SIGHT_RANGE:
			return "A bullet outside the bear's sight range did not trigger retaliation."
		for tick in 6 * ticks:
			await get_tree().physics_frame
			if player_health < 100:
				break
		if bear.facing != side or player_health != 67:
			return "The bear did not turn toward and strike the distant shooter."
	return ""


func _check_close_bear_swipes(bear: Node2D, dt: float) -> String:
	for side in [-1.0, 1.0]:
		_command("reset")
		bear.facing = side
		actor.anchor_x = bear.lane + side * 120.0
		actor.aim = bear.parts.body.global_position
		var reached_stop := false
		for tick in 5 * Engine.physics_ticks_per_second:
			_advance_combatants(dt, -side)
			var clearance: float = (actor.anchor_x - bear.player_stop_x(side)) * side
			if clearance < -.01 or actor.fallen:
				return "The player crossed the live bear or took more than three swipes."
			reached_stop = reached_stop or is_zero_approx(clearance)
			if player_health == 1:
				break
		var scratched_parts: Array = actor.scratch_marks.keys().map(func(sprite: Sprite2D):
			return String(sprite.get_parent().get_parent().name))
		if not reached_stop or player_health != 1 or not scratched_parts.has("head"):
			return "Closest approach failed (side %s, reached stop %s, health %s, marked parts %s)." % [
				side, reached_stop, player_health, scratched_parts]
		if not scratched_parts.any(func(part: String):
			return part == "torso" or part.ends_with("arm") or part.ends_with("hand")):
			return "A mid-height swipe could not scratch the torso, arm, or hand."
		if not scratched_parts.any(func(part: String):
			return part.ends_with("thigh") or part.ends_with("shin") or part.ends_with("boot")):
			return "A low swipe could not scratch a leg."
		var head: RigidBody2D = bear.parts.head
		for hit in 3:
			bear.receive_shot(head, head.global_position, Vector2(-side, 0.0))
		player_health = 100
		for tick in 2 * Engine.physics_ticks_per_second:
			_advance_combatants(dt, -side)
		if (actor.anchor_x - bear.lane) * side >= 0.0:
			return "A downed bear still blocked movement."
	return ""


func _check_bear_paws(bear: Node2D) -> bool:
	var saved_speed: float = bear.speed
	var saved_step: float = bear.step
	var saved_facing: float = bear.facing
	bear.speed = BEAR.CHARGE_SPEED
	for facing in [-1.0, 1.0]:
		bear.facing = facing
		for phase in range(0, 16):
			bear.step = float(phase) / 16.0
			bear._pose()
			bear._update_skin()
			for i in DEER.LEGS.size():
				if fposmod(bear.step - DEER.WALK_CONTACT[i], 1.0) >= bear._stance():
					continue
				var vertices: PackedVector2Array = bear.leg_skins[i].polygon
				var heel := vertices[vertices.size() - 2]
				var toe := vertices[vertices.size() - 1]
				if absf(heel.y - toe.y) > .03 or (toe.x - heel.x) * facing <= 0.0:
					return false
	bear.speed = saved_speed
	bear.step = saved_step
	bear.facing = saved_facing
	bear._pose()
	bear._update_skin()
	return true


func _check_single_paw_swipe(bear: Node2D) -> bool:
	var saved_facing: float = bear.facing
	var saved_speed: float = bear.speed
	bear.speed = 0.0
	for facing in [-1.0, 1.0]:
		bear.facing = facing
		bear.attack_time = .43
		bear._pose()
		var striking: RigidBody2D = bear.parts.near_front_lower
		var tucked: RigidBody2D = bear.parts.far_front_lower
		var paw_offset := Vector2(BEAR.PAW_SOCKET.x * facing, BEAR.PAW_SOCKET.y)
		var start := striking.to_global(paw_offset)
		var brace := tucked.to_global(paw_offset)
		for frame in 15:
			bear.attack_time = lerpf(.44, .71, float(frame) / 14.0)
			bear._pose()
			if tucked.to_global(paw_offset).distance_to(brace) > .01:
				return false
			if striking.to_global(paw_offset).distance_to(brace) < 17.0:
				return false
		if striking.to_global(paw_offset).distance_to(start) < 30.0:
			return false
	bear.attack_time = -1.0
	bear.facing = saved_facing
	bear.speed = saved_speed
	bear._pose()
	return true
