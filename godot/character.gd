extends Node2D

const ART := preload("res://assets/character-parts.webp")
const CASTING_ROD := preload("res://casting_rod.gd")
const STARTER_GEAR := preload("res://starter_gear.gd")
const RIFLE_ART := preload("res://rifle_art.gd")
const HINGE := preload("res://ragdoll_hinge.gd")
const SCRATCH_SHADER := preload("res://claw_scratch.gdshader")
const SCRATCH_MARKS_PER_PART := 4
const GROUND := 378.0
const LEG := 21.0
const SHIN := 19.0
const ARM := 15.0
const FOREARM := 14.0
const CAST_LENGTH := .87
const CAST_WINDUP_TIME := .35
const CAST_RELEASE_TIME := .49
const MAGAZINE_CAPACITY := 12
const RIFLE_CAPACITY := 30
const RELOAD_DURATION := .82
const RIFLE_RELOAD_DURATION := 1.04
enum Weapon { PISTOL, RIFLE }
const WEAPON_CAPACITIES := [MAGAZINE_CAPACITY, RIFLE_CAPACITY]
const WALK_SPEED := 132.0
const RUN_SPEED := 184.0
const ACCELERATION := 930.0
const WALK_HEALTH_THRESHOLD := 50
const CROUCH_SPEED_SCALE := .36
const WALK_STRIDE := 68.0
const RUN_STRIDE := 96.0
const BOOT_SIZE := Vector2(20, 16)
const BOOT_COLLAR := Vector2(5.5, 4.0)
const BOOT_HURT_CENTER := Vector2(5.5, 4.0)
const BOOT_HEEL := -2.5
const BOOT_TOE := 12.5
const BOOT_SOLE := 11.0
const KNEE_LIMIT := 2.26
const LEG_MIN_REACH := sqrt(LEG * LEG + SHIN * SHIN + 2.0 * LEG * SHIN * cos(KNEE_LIMIT))
const LEG_MAX_REACH := LEG + SHIN - .05
const FALL_SETTLE_DELAY := .30
const FALL_REST_BLEND := .32
# Time, shoulder, elbow, and rod angle. The other hand follows the reel.
const CAST_KEYS := [
	Vector4(0, .13, -1.32, -.57),
	Vector4(.17, -.60, -1.85, -1.35),
	Vector4(CAST_WINDUP_TIME, -2.30, -.83, -2.03),
	Vector4(.46, -2.04, -.02, -1.55),
	Vector4(.60, -1.51, -.04, -.22),
	Vector4(.72, -1.30, -.15, .19),
	Vector4(.87, .04, -1.33, -.51),
]
const ART_REGIONS := [
	Rect2(88, 118, 272, 254), Rect2(556, 153, 153, 241), Rect2(947, 252, 162, 137),
	Rect2(176, 506, 105, 244), Rect2(584, 539, 95, 192), Rect2(991, 581, 97, 112),
	Rect2(159, 888, 123, 252), Rect2(573, 900, 104, 233), Rect2(957, 956, 174, 157),
]

var parts: Dictionary = {}
var joints: Array[PinJoint2D] = []
var last_pose: Dictionary = {}
var velocities: Dictionary = {}
var angular_velocities: Dictionary = {}
var scratch_marks: Dictionary = {}
var rod: Node2D
var weapons: Array[Node2D] = []
var equipped := Weapon.PISTOL
var weapon: Node2D
var muzzle: Marker2D
var magazine: Polygon2D
var magazine_rounds: Array[int] = [MAGAZINE_CAPACITY, RIFLE_CAPACITY]
var rounds_in_magazine: int:
	get:
		return magazine_rounds[equipped]
var reload_time := -1.0
var aim := Vector2(650, 313)
var recoil := 0.0
var facing := 1.0
var fallen := false
var fall_settled := false
var fall_time := 0.0
var fall_direction := 1.0
var grounded_time := 0.0
var rest_elapsed := -1.0
var rest_hip_pose := Transform2D.IDENTITY
var rest_hip_angle := 0.0
var rest_floor_offset := 0.0
var rest_joint_angles := PackedVector2Array()
var fall_rng := RandomNumberGenerator.new()
var cast_time := -1.0
var cast_winding_up := false
var cast_drawback := 0.0
var gait_phase := 0.0
var gait_weight := 0.0
var run_blend := 1.0
var gait_direction := 1.0
const START_X := 135.0
const STAGE_WIDTH := 1440.0
const STAGE_LEFT := 32.0
const STAGE_RIGHT := STAGE_WIDTH - 33.0
var anchor_x := START_X
var ragdoll_right_edge := STAGE_WIDTH
var walking_surface: Callable
var _surface_grade := 0.0
var move_speed := 0.0
var fishing_stance := false
var holstered := false
var pistol_available := true
var rod_in_hand := false
var held_prop: Sprite2D
var cave_prop: Sprite2D
var cave_pose := false
var cave_feet := INF
var cave_grip := Vector2.INF
var cave_hang_swing := 0.0
var cave_climb := -1.0
var cave_dig_phase := -1.0
var cave_tool: Dictionary = {}
var cave_lamp: Dictionary = {}
var cave_lamp_clip: Sprite2D
var pickup_prop: Sprite2D
var pickup_target := Vector2.ZERO
var pickup_fraction := -1.0
var crouching := false
var crouch_blend := 0.0
var rod_lift := 0.0
var rod_load := 0.0
var reel_turn := 0.0
var elapsed := 0.0


func _ready() -> void:
	_part("hips", 2, Vector2(24, 19), Vector2(12, 8), Vector2(0, 1), Vector2(20, 16), 2.1, 2)
	_part("torso", 1, Vector2(29, 39), Vector2(14.5, 36), Vector2(0, -16), Vector2(24, 31), 3.4, 3)
	_part("head", 0, Vector2(35, 36), Vector2(17.5, 33), Vector2(0, -16), Vector2(27, 30), 1.6, 4)
	for side in ["far", "near"]:
		var layer: int = 1 if side == "far" else 4
		_part(side + "_thigh", 6, Vector2(17, 27), Vector2(8.5, 3), Vector2(0, LEG * .5), Vector2(13, LEG + 2), 1.3, layer)
		_part(side + "_shin", 7, Vector2(15, 24), Vector2(7.5, 3), Vector2(0, SHIN * .5), Vector2(11, SHIN + 2), .9, layer)
		_part(side + "_boot", 8, BOOT_SIZE, BOOT_COLLAR, BOOT_HURT_CENTER, Vector2(17, 11), .6, layer + 1)
		_part(side + "_arm", 3, Vector2(15, 20), Vector2(7.5, 3), Vector2(0, ARM * .5), Vector2(11, ARM + 2), .6, layer + 1 if side == "near" else 0)
		_part(side + "_forearm", 4, Vector2(13, 18), Vector2(6.5, 3), Vector2(0, FOREARM * .5), Vector2(9, FOREARM + 2), .46, layer + 2 if side == "near" else 0)
	_part("far_hand", 5, Vector2(10, 10), Vector2(5, 5), Vector2.ZERO, Vector2(8, 8), .22, 1)
	_part("hand", 5, Vector2(11, 11), Vector2(5.5, 5.5), Vector2.ZERO, Vector2(9, 9), .26, 8)

	rod = CASTING_ROD.new()
	rod.z_index = 7
	add_child(rod)
	held_prop = Sprite2D.new()
	held_prop.z_index = 7
	held_prop.hide()
	add_child(held_prop)
	cave_prop = Sprite2D.new()
	cave_prop.z_index = 7
	cave_prop.hide()
	add_child(cave_prop)
	cave_lamp_clip = Sprite2D.new()
	cave_lamp_clip.z_index = 7
	cave_lamp_clip.hide()
	add_child(cave_lamp_clip)
	pickup_prop = Sprite2D.new()
	pickup_prop.z_index = 7
	pickup_prop.hide()
	add_child(pickup_prop)
	_make_pistol()
	var rifle := RIFLE_ART.new()
	rifle.z_index = 7
	rifle.hide()
	add_child(rifle)
	weapons.append(rifle)
	reset_pose()


func _make_pistol() -> void:
	var pistol := Node2D.new()
	pistol.z_index = 7
	add_child(pistol)
	for detail in STARTER_GEAR.pistol_shapes():
		var shape := Polygon2D.new()
		shape.polygon = detail[0]
		shape.color = detail[1]
		pistol.add_child(shape)
	var magazine := Polygon2D.new()
	magazine.name = "Magazine"
	magazine.polygon = PackedVector2Array([Vector2(-3, -2), Vector2(2, -2), Vector2(2, 2), Vector2(-3, 2)])
	magazine.color = Color("#64717f")
	magazine.position = Vector2(-2.5, 6.0)
	pistol.add_child(magazine)
	var muzzle := Marker2D.new()
	muzzle.name = "Muzzle"
	muzzle.position = Vector2(18, -5)
	pistol.add_child(muzzle)
	weapons.append(pistol)


func _equip(selected: Weapon) -> void:
	if weapon != null:
		weapon.hide()
	equipped = selected
	weapon = weapons[equipped]
	muzzle = weapon.get_node("Muzzle")
	magazine = weapon.get_node("Magazine")


func switch_weapon() -> bool:
	if fallen or cast_time >= 0.0 or reload_time >= 0.0:
		return false
	if equipped == Weapon.RIFLE and not pistol_available:
		return false
	recoil = 0.0
	_equip(Weapon.RIFLE if equipped == Weapon.PISTOL else Weapon.PISTOL)
	return true


func empty_handed() -> bool:
	return not rod_in_hand and held_prop.texture == null and not fishing_stance and cast_time < 0.0 \
		and (holstered or (equipped == Weapon.PISTOL and not pistol_available))


func set_held_prop(item: Dictionary) -> void:
	held_prop.hide()
	if item.is_empty():
		held_prop.texture = null
		return
	held_prop.texture = _item_texture(item)
	held_prop.scale = Vector2.ONE * (clampf(float(item.get("length", 23.0)), 15.0, 32.0) / held_prop.texture.get_width())


func _item_texture(item: Dictionary) -> Texture2D:
	var texture: Texture2D = item.get("texture", preload("res://assets/lake-fish.webp"))
	var region: Rect2 = item.get("region", Rect2())
	if region.has_area():
		var atlas := AtlasTexture.new()
		atlas.atlas = texture
		atlas.region = region
		atlas.filter_clip = true
		return atlas
	return texture


func begin_ground_pickup(item: Dictionary, at: Vector2) -> void:
	pickup_target = to_local(at)
	pickup_fraction = 0.0
	pickup_prop.texture = _item_texture(item)
	var width := clampf(float(item.get("length", 23.0)), 15.0, 43.0)
	pickup_prop.scale = Vector2.ONE * (width / pickup_prop.texture.get_width())
	move_speed = 0.0
	reload_time = -1.0
	facing = 1.0 if pickup_target.x >= anchor_x else -1.0


func end_ground_pickup() -> void:
	pickup_fraction = -1.0
	pickup_prop.hide()


func magazine_capacity() -> int:
	return WEAPON_CAPACITIES[equipped]


func _reload_duration() -> float:
	return RIFLE_RELOAD_DURATION if equipped == Weapon.RIFLE else RELOAD_DURATION


func _part(key: String, tile: int, size: Vector2, pivot: Vector2, shape_center: Vector2, shape_size: Vector2, mass: float, layer: int) -> void:
	var body := RigidBody2D.new()
	body.name = key
	body.freeze = true
	body.mass = mass
	body.collision_layer = 2
	body.collision_mask = 0
	body.continuous_cd = RigidBody2D.CCD_MODE_CAST_SHAPE
	body.linear_damp = 1.8
	body.angular_damp = 3.0
	body.z_index = layer
	body.max_contacts_reported = 2

	var image := Sprite2D.new()
	var texture := AtlasTexture.new()
	texture.atlas = ART
	texture.region = ART_REGIONS[tile]
	texture.filter_clip = true
	image.texture = texture
	image.centered = false
	image.position = -pivot
	image.scale = size / texture.region.size
	if key.begins_with("far_"):
		image.modulate = Color("#acb2c0")
	var art := Node2D.new()
	art.name = "Art"
	image.name = "Sprite"
	art.add_child(image)
	body.add_child(art)

	var collider := CollisionShape2D.new()
	collider.name = "HurtShape"
	var shape := CapsuleShape2D.new()
	shape.radius = minf(shape_size.x, shape_size.y) * .5
	shape.height = shape_size.y
	collider.shape = shape
	collider.position = shape_center
	body.add_child(collider)
	add_child(body)
	parts[key] = body


func cast(hold_for_release := false) -> bool:
	if not fallen and cast_time < 0.0 and reload_time < 0.0:
		cast_time = 0.0
		cast_winding_up = hold_for_release
		cast_drawback = 0.0
		return true
	return false


func stop_cast() -> void:
	cast_time = -1.0
	cast_winding_up = false
	cast_drawback = 0.0


func reload() -> void:
	if fallen or not weapon.visible or cast_time >= 0.0 or reload_time >= 0.0 or rounds_in_magazine == magazine_capacity():
		return
	reload_time = 0.0


func fire_weapon() -> bool:
	if fallen or not weapon.visible or cast_time >= 0.0 or reload_time >= 0.0 or rounds_in_magazine <= 0:
		return false
	magazine_rounds[equipped] -= 1
	recoil = .10 if equipped == Weapon.RIFLE else .16
	if rounds_in_magazine == 0:
		reload()
	return true


func advance(delta: float, movement: float, left := STAGE_LEFT, right := STAGE_RIGHT, health_percent := 100,
		terrain_step := Callable(), running := true) -> void:
	if fallen:
		if not fall_settled:
			_advance_fall(delta)
		return
	elapsed += delta
	recoil = move_toward(recoil, 0.0, delta * 2.8)
	if reload_time >= 0.0:
		reload_time += delta
		if reload_time >= _reload_duration():
			magazine_rounds[equipped] = magazine_capacity()
			reload_time = -1.0
	var low_stance := crouching and not fishing_stance
	crouch_blend = move_toward(crouch_blend, float(low_stance), delta * 7.0)
	var health_scale := clampf(health_percent / 100.0, 0.0, 1.0)
	var speed_limit := (RUN_SPEED if running else WALK_SPEED) * health_scale
	var speed_cap := RUN_SPEED * health_scale
	if low_stance:
		speed_limit = WALK_SPEED * health_scale * CROUCH_SPEED_SCALE
		speed_cap = speed_limit
	run_blend = move_toward(run_blend, float(running and not low_stance and health_percent >= WALK_HEALTH_THRESHOLD), delta * 8.0)
	if cast_time < 0.0:
		var fixed_facing: bool = cave_grip != Vector2.INF or pickup_fraction >= 0.0 \
			or cave_tool.get("gear") == STARTER_GEAR.SHOVEL
		var aiming_lamp := not cave_lamp.is_empty() and not cave_tool.is_empty() and cave_dig_phase < 0.0
		var moving_with_aim := aiming_lamp or (not holstered and not empty_handed() and not rod_in_hand and held_prop.texture == null)
		if not fixed_facing and not moving_with_aim and not is_zero_approx(movement) and not fishing_stance:
			facing = signf(movement)
		elif not fixed_facing and moving_with_aim and not fishing_stance and absf(aim.x - anchor_x) > 14.0:
			facing = signf(aim.x - anchor_x)
		move_speed = clampf(move_toward(move_speed, movement * speed_limit, delta * ACCELERATION), -speed_cap, speed_cap)
	else:
		move_speed = 0.0
		cast_time += delta
		if cast_winding_up:
			cast_time = minf(cast_time, CAST_WINDUP_TIME)
	var previous_x := anchor_x
	var next_x := anchor_x + move_speed * delta
	anchor_x = clampf(next_x, left, right)
	if not is_equal_approx(anchor_x, next_x):
		move_speed = 0.0
	if terrain_step.is_valid():
		terrain_step.call(previous_x, delta)
	_surface_grade = (_ground_at(anchor_x + 14.0) - _ground_at(anchor_x - 14.0)) / 28.0
	if not is_zero_approx(move_speed):
		gait_direction = signf(move_speed)
		gait_phase = fposmod(gait_phase + delta * absf(move_speed) / _stride_length(), 1.0)
	gait_weight = move_toward(gait_weight, float(not is_zero_approx(move_speed)), delta * 10.0)
	_pose(delta)
	if cast_time >= CAST_LENGTH:
		stop_cast()
	queue_redraw()


func _process(_delta: float) -> void:
	if fallen and not fall_settled:
		for joint in joints:
			joint.sync_art()


func _pose(delta: float) -> void:
	var holding_rod := cast_time >= 0.0 or fishing_stance or rod_in_hand
	var cave_action := cave_pose and (not cave_tool.is_empty() or cave_grip != Vector2.INF)
	var free_hands := empty_handed() or cave_action
	var free_run := run_blend * (1.0 - crouch_blend) if free_hands else 0.0
	var holding_rifle := not holding_rod and equipped == Weapon.RIFLE
	var reload_frame := reload_time * RELOAD_DURATION / _reload_duration()
	var reload_pose := smoothstep(0.0, .18, reload_frame) * (1.0 - smoothstep(.62, RELOAD_DURATION, reload_frame))
	var reload_tilt := -.56 if holding_rifle else -.74
	var rest := Vector4(0, .09, -1.34, -.22).lerp(Vector4(0, -.40, -1.29, -.85), rod_lift)
	var key := _cast_pose() if cast_time >= 0.0 else rest
	var travel := gait_direction * facing
	var lean := lerpf(.035, .14, run_blend) * gait_weight * travel
	lean += .33 * crouch_blend
	if cast_time >= 0.0:
		lean += sin(cast_time / CAST_LENGTH * TAU) * -.09
	var walk_bob := 3.8 + 1.2 * cos(gait_phase * TAU * 2.0)
	var run_bob := 2.4 + 2.7 * cos((gait_phase - .08) * TAU * 2.0)
	var bob := lerpf(walk_bob, run_bob, run_blend) * gait_weight * (1.0 - .61 * crouch_blend)
	bob *= 1.0 - .28 * free_run
	var knee_flex := minf(absf(_surface_grade) * 12.0, 8.0)
	var root := Vector2(anchor_x, _ground_at(anchor_x) - 50 + bob + knee_flex + 18.0 * crouch_blend)
	var digging := cave_dig_phase >= 0.0
	var near_boot := Vector3.ZERO
	var far_boot := Vector3.ZERO
	if cave_feet < INF:
		root.y = cave_feet - 50.0
		lean = -.12 + cave_hang_swing * .13 if cave_grip != Vector2.INF else .13
		if cave_climb >= 0.0:
			var over_edge := smoothstep(.18, .65, cave_climb) * (1.0 - smoothstep(.84, 1.0, cave_climb))
			root.y += 19.0 * over_edge
			lean = lerpf(lean, .62, over_edge)
	elif digging:
		var stroke := (1.0 - cos(cave_dig_phase * TAU)) * .5
		lean = lerpf(.30, .70, stroke)
		root.y += lerpf(7.0, 30.0, stroke)
		near_boot = _dig_boot(19.0)
		far_boot = _dig_boot(-11.0)
		var near_bounds := _dig_hip_bounds(near_boot, root.x + 4.0 * facing)
		var far_bounds := _dig_hip_bounds(far_boot, root.x - 4.0 * facing)
		root.y = clampf(root.y, maxf(near_bounds.x, far_bounds.x), minf(near_bounds.y, far_bounds.y))
	elif cave_pose:
		root.y += sin(elapsed * 3.6) * .85 * (1.0 - gait_weight)
	if pickup_fraction >= 0.0:
		var bend := smoothstep(0.0, .43, pickup_fraction) * (1.0 - smoothstep(.53, 1.0, pickup_fraction))
		root.y = _ground_at(anchor_x) - 50.0 + 37.0 * bend
		lean = .94 * bend
	_move_part("hips", root, lean, delta)
	_move_part("torso", root, lean, delta)
	_move_part("head", root + _flip(Vector2(-1, -35).rotated(lean)), lean * .4, delta)

	var near_hip := root + _flip(Vector2(4.0, 0.0))
	var far_hip := root + _flip(Vector2(-4.0, 0.0))
	if digging:
		_solve_leg("near", near_hip, _flip(Vector2(near_boot.x, near_boot.y) - near_hip), near_boot.z, delta)
		_solve_leg("far", far_hip, _flip(Vector2(far_boot.x, far_boot.y) - far_hip), far_boot.z, delta)
	else:
		_pose_leg("near", gait_phase, near_hip, travel, delta, free_run)
		_pose_leg("far", fposmod(gait_phase + .5, 1.0), far_hip, travel, delta, free_run)

	var shoulder := root + _flip(Vector2(-4, -29).rotated(lean))
	cave_prop.hide()
	cave_lamp_clip.hide()
	if pickup_fraction >= 0.0:
		_pose_pickup(shoulder, delta)
		return
	if cave_action:
		_pose_cave_arms(shoulder, delta, free_run)
		return
	if free_hands or held_prop.texture != null:
		_pose_relaxed_arms(shoulder, delta, free_run)
		held_prop.visible = held_prop.texture != null
		held_prop.position = parts.hand.position + _flip(Vector2(3, 9))
		held_prop.rotation = -PI * .43 * facing
		held_prop.flip_h = facing < 0.0
		return
	held_prop.hide()
	var stock := shoulder + _flip(Vector2(-2, 1).rotated(lean))
	var upper := key.y
	var fore := upper + key.z
	var aim_in_pose := _flip(aim - shoulder)
	if not holding_rod:
		var pointing := clampf(aim_in_pose.angle(), -1.16, 1.16) - recoil
		if holding_rifle:
			var from_stock := _flip(aim - stock)
			var sight_offset := asin((RIFLE_ART.STOCK_CONTACT.y - muzzle.position.y) / maxf(from_stock.length(), 24.0))
			pointing = clampf(from_stock.angle() + sight_offset, -PI * .5, PI * .5) - recoil
		pointing = lerpf(pointing, reload_tilt, reload_pose)
		var elbow_bend := lerpf(1.68, 2.04, reload_pose) if holding_rifle else lerpf(.23, 1.74, reload_pose)
		upper = pointing - PI * .5 + elbow_bend
		fore = upper - elbow_bend
		key.w = pointing
	var elbow := shoulder + _down(ARM, upper)
	var hand := elbow + _down(FOREARM, fore)
	if holding_rifle:
		var shouldered_grip := stock - _flip(RIFLE_ART.STOCK_CONTACT.rotated(key.w))
		hand = shouldered_grip.lerp(hand, reload_pose)
		var trigger_reach := _flip(hand - shoulder)
		upper = _elbow_angle(trigger_reach, trigger_reach.length())
		elbow = shoulder + _down(ARM, upper)
		fore = _flip(hand - elbow).angle() - PI * .5
	_move_part("near_arm", shoulder, upper, delta)
	_move_part("near_forearm", elbow, fore, delta)
	_move_part("hand", hand, key.w, delta)
	rod.visible = holding_rod
	rod.position = hand
	rod.rotation = key.w * facing
	rod.scale.x = facing
	var cast_flex := sin(cast_time / CAST_LENGTH * TAU) * -12.0 if cast_time >= 0.0 else 0.0
	rod.flex(cast_flex + rod_load * 20.0)

	weapon.visible = not holding_rod
	weapon.global_position = hand + global_position
	if holding_rifle:
		weapon.rotation = _flip(Vector2.RIGHT.rotated(key.w)).angle()
	else:
		var to_aim := aim - weapon.global_position
		var barrel_offset := asin(-muzzle.position.y * facing / maxf(to_aim.length(), 20.0))
		var aim_rotation := to_aim.angle() + barrel_offset - recoil * facing
		var reload_rotation := _flip(Vector2.RIGHT.rotated(reload_tilt)).angle()
		weapon.rotation = lerp_angle(aim_rotation, reload_rotation, reload_pose)
	weapon.scale.y = facing
	var magazine_drop := smoothstep(.17, .34, reload_frame) * (1.0 - smoothstep(.42, .60, reload_frame))
	var magazine_hold := Vector2(0.0, 2.0)
	if holding_rifle:
		weapon.reverse = facing < 0.0
		magazine.position = RIFLE_ART.MAGAZINE_SEAT + Vector2(0.0, 8.0 * magazine_drop)
		magazine_hold = RIFLE_ART.MAGAZINE_GRIP
	else:
		magazine.position.y = 6.0 + 7.0 * magazine_drop

	var rear_shoulder := shoulder + _flip(Vector2(8, 1))
	var rear_hand := hand
	if holding_rod:
		rear_hand = rod.reel_grip(reel_turn) - global_position
	elif holding_rifle:
		rear_shoulder = shoulder + _flip(Vector2(lerpf(13.0, 6.0, reload_pose), 1.0).rotated(key.w))
		rear_hand = weapon.to_global(RIFLE_ART.FOREGRIP) - global_position
	var magazine_grip := magazine.to_global(magazine_hold) - global_position
	rear_hand = rear_hand.lerp(magazine_grip, reload_pose)
	var reach := Vector2((rear_hand.x - rear_shoulder.x) * facing, rear_hand.y - rear_shoulder.y)
	var distance := clampf(reach.length(), 7.8, ARM + FOREARM - .3)
	var rear_upper := _elbow_angle(reach, distance)
	var rear_elbow := rear_shoulder + _down(ARM, rear_upper)
	rear_hand = rear_shoulder + _flip(reach.normalized() * distance)
	var rear_fore := (rear_hand - rear_elbow).angle() if facing > 0.0 else Vector2(-(rear_hand.x - rear_elbow.x), rear_hand.y - rear_elbow.y).angle()
	_move_part("far_arm", rear_shoulder, rear_upper, delta)
	_move_part("far_forearm", rear_elbow, rear_fore - PI * .5, delta)
	_move_part("far_hand", rear_hand, key.w, delta)
	parts.far_arm.visible = not holding_rifle
	parts.far_forearm.visible = not holding_rifle
	parts.far_hand.visible = holding_rod or holding_rifle or reload_pose > .05
	parts.far_hand.z_index = 8 if reload_pose > .3 else (6 if holding_rifle or holding_rod else 1)


func _pose_relaxed_arms(shoulder: Vector2, delta: float, free_run: float) -> void:
	weapon.hide()
	rod.hide()
	var swing := sin(gait_phase * TAU) * gait_weight * .42
	var run_swing := cos(gait_phase * TAU) * gait_weight
	for side in ["far", "near"]:
		var far: bool = side == "far"
		var pivot := shoulder + _flip(Vector2(8.0, 1.0)) if far else shoulder
		var side_sign := -1.0 if far else 1.0
		var walk_upper := .1 + crouch_blend * .28 + side_sign * swing
		var run_upper := .10 + side_sign * run_swing * .51
		var upper := lerpf(walk_upper, run_upper, free_run)
		var elbow_bend := lerpf(.23, .23 + gait_weight * .72 - side_sign * run_swing * .20, free_run)
		var lower := upper - elbow_bend
		var elbow := pivot + _down(ARM, upper)
		var hand_key := "far_hand" if far else "hand"
		_move_part(side + "_arm", pivot, upper, delta)
		_move_part(side + "_forearm", elbow, lower, delta)
		_move_part(hand_key, elbow + _down(FOREARM, lower), lower, delta)
		parts[side + "_arm"].show()
		parts[side + "_forearm"].show()
		parts[hand_key].show()
	parts.far_hand.z_index = 1


func clear_cave_pose() -> void:
	cave_pose = false
	cave_feet = INF
	cave_grip = Vector2.INF
	cave_hang_swing = 0.0
	cave_climb = -1.0
	cave_dig_phase = -1.0
	cave_tool = {}
	cave_lamp = {}
	cave_prop.hide()
	cave_lamp_clip.hide()


func _pose_cave_arms(shoulder: Vector2, delta: float, free_run: float) -> void:
	held_prop.hide()
	_pose_relaxed_arms(shoulder, delta, free_run)
	var gripping := cave_grip != Vector2.INF
	var digging := cave_dig_phase >= 0.0
	var holding_light := not gripping and not digging and not cave_lamp.is_empty()
	if gripping:
		var left_hand: Vector2 = parts.hand.position
		var right_hand: Vector2 = parts.far_hand.position
		var near_release := smoothstep(.72, .99, cave_climb)
		var far_release := smoothstep(.59, .88, cave_climb)
		_reach_arm("near", shoulder, (cave_grip + Vector2(2, 1)).lerp(left_hand, near_release), -.42, delta)
		_reach_arm("far", shoulder + _flip(Vector2(5, 2)), (cave_grip + Vector2(8, 1)).lerp(right_hand, far_release), -.32, delta)
	elif digging:
		var stroke := (1.0 - cos(cave_dig_phase * TAU)) * .5
		var target := shoulder + _flip(Vector2(lerpf(15.0, 26.0, stroke), lerpf(1.0, 19.0, stroke)))
		var angle := lerpf(-1.4, 1.08, stroke)
		var hand := _reach_arm("near", shoulder, target, angle, delta)
		_reach_arm("far", shoulder + _flip(Vector2(5, 2)), hand - _flip(Vector2.from_angle(angle)) * 7.0, angle, delta)
		_place_cave_prop(cave_prop, cave_tool.texture, hand, _flip(Vector2.from_angle(angle)), 12.0, 1.73)
	elif holding_light:
		var direction := _lamp_direction(shoulder)
		var hand := _reach_arm("near", shoulder, shoulder + direction * 24.0, _flip(direction).angle(), delta)
		_place_cave_prop(cave_prop, cave_lamp.texture, hand, direction, 6.0, .86)
	if not cave_lamp.is_empty() and not holding_light:
		var origin: Vector2 = parts.torso.position + _flip(Vector2(9, -20))
		_place_cave_prop(cave_lamp_clip, cave_lamp.texture, origin, _lamp_direction(origin), 2.0, .66)


func _reach_arm(side: String, pivot: Vector2, target: Vector2, hand_angle: float, delta: float) -> Vector2:
	var reach := _flip(target - pivot).limit_length(ARM + FOREARM - .05)
	var upper := _elbow_angle(reach, maxf(5.0, reach.length()))
	var elbow := pivot + _down(ARM, upper)
	var hand := pivot + _flip(reach)
	var fore := _flip(hand - elbow).angle() - PI * .5
	_move_part(side + "_arm", pivot, upper, delta)
	_move_part(side + "_forearm", elbow, fore, delta)
	_move_part("far_hand" if side == "far" else "hand", hand, hand_angle, delta)
	return hand


func _pose_pickup(shoulder: Vector2, delta: float) -> void:
	held_prop.hide()
	_pose_relaxed_arms(shoulder, delta, 0.0)
	var reach := smoothstep(.10, .43, pickup_fraction) * (1.0 - smoothstep(.53, .91, pickup_fraction))
	var resting: Vector2 = parts.hand.position
	var hand := _reach_arm("near", shoulder, resting.lerp(pickup_target, reach), .45 * reach, delta)
	pickup_prop.visible = pickup_fraction >= .45
	pickup_prop.position = hand.lerp(pickup_target, 1.0 - smoothstep(.45, .56, pickup_fraction))
	pickup_prop.rotation = -.18 * facing * smoothstep(.46, .94, pickup_fraction)
	if not cave_lamp.is_empty():
		var origin: Vector2 = parts.torso.position + _flip(Vector2(9, -20))
		_place_cave_prop(cave_lamp_clip, cave_lamp.texture, origin, _lamp_direction(origin), 2.0, .66)


func _lamp_direction(origin: Vector2) -> Vector2:
	var to_cursor := to_local(aim) - origin
	return to_cursor.normalized() if to_cursor.length() > 10.0 else Vector2(facing, 0)


func _place_cave_prop(prop: Sprite2D, texture: Texture2D, pivot: Vector2, direction: Vector2, offset: float, art_scale: float) -> void:
	prop.texture = texture
	prop.position = pivot + direction * offset
	prop.flip_h = facing < 0.0
	prop.rotation = direction.angle() if facing > 0.0 else direction.angle() + PI
	prop.scale = Vector2.ONE * art_scale
	prop.show()


func cave_lamp_sprite() -> Sprite2D:
	if cave_lamp.is_empty():
		return null
	if cave_lamp_clip.visible:
		return cave_lamp_clip
	return cave_prop if cave_prop.visible else null



func _elbow_angle(reach: Vector2, distance: float) -> float:
	var offset := acos(clampf((ARM * ARM + distance * distance - FOREARM * FOREARM) / (2.0 * ARM * distance), -1, 1))
	return reach.angle() - PI * .5 + offset


func _ground_at(x: float) -> float:
	return float(walking_surface.call(x)) if walking_surface.is_valid() else GROUND


func _stride_length() -> float:
	var flat_stride := lerpf(lerpf(WALK_STRIDE, RUN_STRIDE, run_blend), 34.0, crouch_blend)
	return flat_stride * (1.0 - minf(absf(_surface_grade) * .42, .30))


func _dig_boot(offset: float) -> Vector3:
	var x := anchor_x + offset * facing
	var roll := atan2(_ground_at(x + 6.0) - _ground_at(x - 6.0), 12.0) * facing
	var sole := Vector2((BOOT_HEEL + BOOT_TOE) * .5, BOOT_SOLE)
	var ankle := Vector2(x, _ground_at(x)) - _flip(sole.rotated(roll))
	return Vector3(ankle.x, ankle.y, roll)


func _dig_hip_bounds(boot: Vector3, hip_x: float) -> Vector2:
	var horizontal := (hip_x - boot.x) ** 2
	# Keep both planted ankles reachable as the hips move through the stroke.
	var max_drop := sqrt(maxf(0.0, LEG_MAX_REACH * LEG_MAX_REACH - horizontal))
	var min_drop := sqrt(maxf(0.0, LEG_MIN_REACH * LEG_MIN_REACH - horizontal))
	return Vector2(boot.y - max_drop, boot.y - min_drop)


func _pose_leg(side: String, phase: float, hip: Vector2, travel: float, delta: float, free_run: float) -> void:
	var stance := lerpf(lerpf(.63, .42, run_blend), .74, crouch_blend)
	var stride := _stride_length()
	var half_step := stance * stride * .5
	var x: float
	var height := 0.0
	var roll: float
	var toe_off := lerpf(lerpf(.38, .72, run_blend), .48, free_run)
	if phase < stance:
		var planted := phase / stance
		# Move the planted sole back at the same rate the body moves forward.
		x = half_step - phase * stride
		roll = -.24 * (1.0 - smoothstep(0.0, .25, planted))
		roll += toe_off * smoothstep(.65, 1.0, planted)
	else:
		var swing := inverse_lerp(stance, 1.0, phase)
		var recovery := pow(swing, lerpf(lerpf(1.0, .72, run_blend), .91, free_run))
		x = lerpf(-half_step, half_step, smoothstep(0.0, 1.0, swing))
		x -= (1.0 - stance) * stride * swing * (1.0 - swing) * (1.0 - 2.0 * swing)
		var clearance := lerpf(lerpf(7.5, 19.0, run_blend), 4.0, crouch_blend)
		height = lerpf(clearance, 10.5, free_run) * sin(PI * recovery)
		roll = lerpf(toe_off, -.24, smoothstep(.12, .85, swing))
	roll *= travel * gait_weight
	var step_x := x * travel * gait_weight
	var tread_x := hip.x + step_x * facing
	if walking_surface.is_valid():
		roll += atan2(_ground_at(tread_x + 6.0) - _ground_at(tread_x - 6.0), 12.0) * facing
	var pivot := Vector2(BOOT_TOE if roll > 0.0 else BOOT_HEEL, BOOT_SOLE)
	var ground := _ground_at(tread_x + pivot.x * facing)
	var ankle_target := Vector2(step_x + pivot.x, ground - hip.y - height * gait_weight)
	if cave_feet < INF:
		var near := side == "near"
		roll = -.25 if near else .22
		pivot = Vector2(BOOT_HEEL, BOOT_SOLE)
		ankle_target = Vector2(11.0 if near else -9.0, cave_feet - hip.y - (15.0 if near else 8.0))
		if cave_grip != Vector2.INF:
			ankle_target.x += cave_hang_swing * (12.0 if near else 15.0)
			if cave_climb >= 0.0:
				var step := smoothstep(.27, .69, cave_climb) if near else smoothstep(.63, .99, cave_climb)
				var rock := _flip(cave_grip + Vector2(16.0 if near else 26.0, -1.0) - hip)
				ankle_target = ankle_target.lerp(rock, step)
				roll = lerpf(roll, .05, step)
	ankle_target -= pivot.rotated(roll)
	_solve_leg(side, hip, ankle_target, roll, delta)


func _solve_leg(side: String, hip: Vector2, ankle_target: Vector2, roll: float, delta: float) -> void:
	var reach := clampf(ankle_target.length(), LEG_MIN_REACH, LEG_MAX_REACH)
	var offset := acos(clampf((LEG * LEG + reach * reach - SHIN * SHIN) / (2.0 * LEG * reach), -1.0, 1.0))
	var thigh := ankle_target.angle() - PI * .5 - offset
	var knee_offset := Vector2.DOWN.rotated(thigh) * LEG
	var shin := (ankle_target.normalized() * reach - knee_offset).angle() - PI * .5
	var knee := hip + _flip(knee_offset)
	_move_part(side + "_thigh", hip, thigh, delta)
	_move_part(side + "_shin", knee, shin, delta)
	_move_part(side + "_boot", knee + _down(SHIN, shin), roll, delta)


func _cast_pose() -> Vector4:
	for i in range(1, CAST_KEYS.size()):
		var later: Vector4 = CAST_KEYS[i]
		if later.x >= cast_time:
			var earlier: Vector4 = CAST_KEYS[i - 1]
			var key := earlier.lerp(later, smoothstep(earlier.x, later.x, cast_time))
			var follow_through := 1.0 - smoothstep(CAST_WINDUP_TIME, CAST_RELEASE_TIME, cast_time)
			return key + Vector4(0.0, -.20, .12, -.24) * cast_drawback * follow_through
	return CAST_KEYS.back()


func _flip(point: Vector2) -> Vector2:
	return Vector2(point.x * facing, point.y)


func _down(length: float, angle: float) -> Vector2:
	return _flip(Vector2(0, length).rotated(angle))


func mark_scratch_contact(sweep_from: Vector2, sweep_to: Vector2, radius: float, lines: int) -> bool:
	var hit := swept_body_contact(sweep_from, sweep_to, radius)
	if hit.is_empty():
		return false
	var struck: RigidBody2D = hit.body
	_apply_scratch(struck.get_node("Art/Sprite"), hit.point, (sweep_to - sweep_from).normalized(), lines)
	return true


func swept_body_contact(sweep_from: Vector2, sweep_to: Vector2, radius: float) -> Dictionary:
	var best_score := INF
	var contact := Vector2.ZERO
	var struck: RigidBody2D
	for body: RigidBody2D in parts.values():
		var collider: CollisionShape2D = body.get_node("HurtShape")
		var capsule := collider.shape as CapsuleShape2D
		var axis := Vector2(0.0, maxf(0.0, capsule.height * .5 - capsule.radius))
		var nearest := Geometry2D.get_closest_points_between_segments(sweep_from, sweep_to,
			collider.to_global(-axis), collider.to_global(axis))
		var distance := nearest[0].distance_to(nearest[1])
		if distance > capsule.radius + radius:
			continue
		var score := distance - capsule.radius - body.z_index * .18
		if score < best_score:
			best_score = score
			struck = body
			contact = nearest[1] + (nearest[0] - nearest[1]).limit_length(capsule.radius * .46)
	return {} if struck == null else {"body": struck, "point": contact}


func _apply_scratch(sprite: Sprite2D, world_point: Vector2, swipe: Vector2, lines: int) -> void:
	var atlas := sprite.texture as AtlasTexture
	var local_point := sprite.to_local(world_point) * sprite.scale
	var direction := swipe.rotated(-sprite.global_rotation)
	if direction.is_zero_approx():
		direction = Vector2.DOWN
	if sprite.flip_h:
		local_point.x = atlas.region.size.x * sprite.scale.x - local_point.x
		direction.x *= -1.0
	var marks: Array = scratch_marks.get(sprite, [])
	if marks.size() == SCRATCH_MARKS_PER_PART:
		marks.pop_front()
	marks.append({"stroke": Vector4(local_point.x, local_point.y, direction.x, direction.y), "lines": lines})
	scratch_marks[sprite] = marks
	var material := sprite.material as ShaderMaterial
	if material == null:
		material = ShaderMaterial.new()
		material.shader = SCRATCH_SHADER
		material.set_shader_parameter("atlas_origin", atlas.region.position)
		material.set_shader_parameter("sprite_scale", sprite.scale)
		sprite.material = material
	material.set_shader_parameter("contact_count", marks.size())
	var shader_marks := PackedVector4Array()
	shader_marks.resize(SCRATCH_MARKS_PER_PART)
	var cut_counts := PackedFloat32Array()
	cut_counts.resize(SCRATCH_MARKS_PER_PART)
	for i in marks.size():
		shader_marks[i] = marks[i].stroke
		cut_counts[i] = marks[i].lines
	material.set_shader_parameter("contacts", shader_marks)
	material.set_shader_parameter("cut_counts", cut_counts)


func _move_part(key: String, at: Vector2, angle: float, delta: float) -> void:
	var body: RigidBody2D = parts[key]
	var previous: Vector3 = last_pose.get(key, Vector3(at.x, at.y, angle * facing))
	body.position = at
	body.rotation = angle * facing
	var sprite: Sprite2D = body.get_node("Art/Sprite")
	sprite.flip_h = facing < 0.0
	if key.ends_with("_boot"):
		# Mirror the off-center boot around its collar, where the pant cuff ends.
		sprite.position.x = BOOT_COLLAR.x - BOOT_SIZE.x if sprite.flip_h else -BOOT_COLLAR.x
		body.get_node("HurtShape").position = _flip(BOOT_HURT_CENTER)
	last_pose[key] = Vector3(at.x, at.y, body.rotation)
	velocities[key] = ((at - Vector2(previous.x, previous.y)) / delta).limit_length(220)
	angular_velocities[key] = clampf(angle_difference(previous.z, body.rotation) / delta, -7, 7)


func _connect_bodies(a: String, b: String, clockwise: float, counterclockwise: float) -> void:
	var joint := HINGE.new()
	var bounds := Vector2(-counterclockwise, clockwise) if facing > 0 else Vector2(-clockwise, counterclockwise)
	add_child(joint)
	joint.configure(parts[a], parts[b], bounds)
	joints.append(joint)


func fall(push_direction := 0.0) -> void:
	if fallen:
		return
	fallen = true
	end_ground_pickup()
	stop_cast()
	reload_time = -1.0
	fishing_stance = false
	held_prop.hide()
	rod.hide()
	weapon.hide()
	parts.far_arm.show()
	parts.far_forearm.show()
	parts.far_hand.show()
	_connect_bodies("hips", "torso", .48, .56)
	_connect_bodies("torso", "head", .65, .65)
	for side in ["far", "near"]:
		_connect_bodies("hips", side + "_thigh", 1.12, 1.05)
		_connect_bodies(side + "_thigh", side + "_shin", 2.30, 0.0)
		_connect_bodies(side + "_shin", side + "_boot", .5, .5)
		_connect_bodies("torso", side + "_arm", 2.58, 2.58)
		_connect_bodies(side + "_arm", side + "_forearm", 0.0, 2.64)
		_connect_bodies(side + "_forearm", "far_hand" if side == "far" else "hand", 1.67, 1.67)
	fall_direction = signf(push_direction)
	if is_zero_approx(fall_direction):
		fall_direction = -1.0 if fall_rng.randf() < .5 else 1.0
	var spin := fall_direction * fall_rng.randf_range(3.3, 4.3)
	var carry := Vector2(fall_direction * 12.0 + move_speed * .18, 8.0)
	var hip: Vector2 = parts.hips.global_position
	for key: String in parts:
		var body: RigidBody2D = parts[key]
		var offset := body.global_position - hip
		var tangent := Vector2(-offset.y, offset.x)
		body.collision_mask = 1
		body.freeze = false
		body.sleeping = false
		body.linear_velocity = carry + tangent * spin + velocities[key] * .18
		body.angular_velocity = spin + angular_velocities[key] * .18 + fall_rng.randf_range(-1.2, 1.2)
	queue_redraw()


func _advance_fall(delta: float) -> void:
	if rest_elapsed >= 0.0:
		_blend_fall_rest(delta)
		return
	fall_time += delta
	for joint in joints:
		joint.enforce(delta)
	var torso: RigidBody2D = parts.torso
	var lean := angle_difference(0.0, torso.rotation)
	var lying_down := absf(sin(lean)) >= .80 and torso.position.y >= GROUND - 23.0
	var supported := false
	for body: RigidBody2D in parts.values():
		if body.get_contact_count() > 0:
			supported = true
			break
	if not lying_down:
		if fall_time < .55 and lean * fall_direction < 1.28:
			# Carry the upper body past the knees before ground contact settles the pose.
			torso.angular_velocity += fall_direction * 27.0 * delta
		elif supported and fall_time >= 1.05:
			_begin_fall_rest(lean)
		grounded_time = 0.0
		return
	if not supported:
		grounded_time = maxf(0.0, grounded_time - delta)
		return
	grounded_time += delta
	var drag := exp(-9.0 * delta)
	for body: RigidBody2D in parts.values():
		body.linear_velocity.x *= drag
		body.angular_velocity *= drag
	var torso_moving := torso.linear_velocity.length() > 18.0 or absf(torso.angular_velocity) > 1.4
	if grounded_time < FALL_SETTLE_DELAY or (torso_moving and grounded_time < .60):
		return
	_stop_fall_bodies()
	for joint in joints:
		joint.sync_art()
	fall_settled = true


func _stop_fall_bodies() -> void:
	for body: RigidBody2D in parts.values():
		body.linear_velocity = Vector2.ZERO
		body.angular_velocity = 0.0
		body.freeze = true


func _begin_fall_rest(lean: float) -> void:
	# If a limb still props up the body, finish at floor level from the current pose.
	_stop_fall_bodies()
	rest_hip_pose = parts.hips.global_transform
	var direction := signf(lean) if absf(lean) > .35 else fall_direction
	rest_hip_angle = direction * fall_rng.randf_range(1.45, 1.64)
	rest_floor_offset = _ragdoll_bounds().end.y - (global_position.y + GROUND)
	var near_fold := fall_rng.randf_range(.25, .70) * facing
	var far_fold := fall_rng.randf_range(.20, .53) * facing
	rest_joint_angles.resize(joints.size())
	for i in joints.size():
		var joint: PinJoint2D = joints[i]
		var limb := String(joint.child_body.name)
		var fold := far_fold if limb.begins_with("far_") else near_fold
		var rest_angle := 0.0
		match limb.get_slice("_", 1):
			"thigh": rest_angle = -.5 * fold
			"shin": rest_angle = fold
			"arm": rest_angle = .5 * fold
			"forearm": rest_angle = -fold
		rest_joint_angles[i] = Vector2(clampf(joint.relative_angle(), joint.lower, joint.upper), clampf(rest_angle, joint.lower, joint.upper))
	rest_elapsed = 0.0


func _blend_fall_rest(delta: float) -> void:
	rest_elapsed += delta
	var blend := smoothstep(0.0, FALL_REST_BLEND, rest_elapsed)
	parts.hips.global_transform = Transform2D(lerp_angle(rest_hip_pose.get_rotation(), rest_hip_angle, blend), rest_hip_pose.origin)
	for i in joints.size():
		var joint: PinJoint2D = joints[i]
		var angles := rest_joint_angles[i]
		var angle := lerpf(angles.x, angles.y, blend)
		joint.child_body.global_transform = Transform2D(joint.parent_body.global_rotation + angle, joint.parent_body.to_global(joint.parent_socket))
	var floor_y := global_position.y + GROUND + rest_floor_offset * (1.0 - blend)
	var bounds := _ragdoll_bounds()
	var correction := Vector2(
		maxf(0.0, global_position.x - bounds.position.x) + minf(0.0, global_position.x + ragdoll_right_edge - bounds.end.x),
		floor_y - bounds.end.y)
	for body: RigidBody2D in parts.values():
		body.global_position += correction
	for joint in joints:
		joint.sync_art()
	fall_settled = rest_elapsed >= FALL_REST_BLEND


func _ragdoll_bounds() -> Rect2:
	var bounds := Rect2()
	for body: RigidBody2D in parts.values():
		var collider: CollisionShape2D = body.get_node("HurtShape")
		var capsule := collider.shape as CapsuleShape2D
		var shaft := capsule.height * .5 - capsule.radius
		var extent := Vector2.ONE * capsule.radius + Vector2.DOWN.rotated(collider.global_rotation).abs() * shaft
		var part_bounds := Rect2(collider.global_position - extent, extent * 2.0)
		bounds = bounds.merge(part_bounds) if bounds.has_area() else part_bounds
	return bounds


func reset_pose() -> void:
	for sprite: Sprite2D in scratch_marks:
		sprite.material = null
	scratch_marks.clear()
	for joint in joints:
		remove_child(joint)
		joint.queue_free()
	joints.clear()
	for body: RigidBody2D in parts.values():
		body.freeze = true
		body.linear_velocity = Vector2.ZERO
		body.angular_velocity = 0
		body.collision_mask = 0
		body.get_node("Art").transform = Transform2D.IDENTITY
	fallen = false
	fall_settled = false
	fall_time = 0.0
	grounded_time = 0.0
	rest_elapsed = -1.0
	stop_cast()
	fishing_stance = false
	crouching = false
	crouch_blend = 0.0
	rod_lift = 0.0
	rod_load = 0.0
	reel_turn = 0.0
	reload_time = -1.0
	magazine_rounds = [MAGAZINE_CAPACITY, RIFLE_CAPACITY]
	_equip(equipped)
	anchor_x = START_X
	_surface_grade = 0.0
	move_speed = 0
	gait_phase = 0.0
	gait_weight = 0.0
	run_blend = 1.0
	gait_direction = 1.0
	recoil = 0.0
	last_pose.clear()
	_pose(1.0 / 60.0)
	queue_redraw()
