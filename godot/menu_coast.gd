extends Control

const PAINTING := preload("res://assets/menu-sunset.webp")
const WORKBOAT := preload("res://assets/menu-workboat.webp")
const WATER := preload("res://menu_water.gdshader")
const BOAT_WATERLINE := Vector2(.469, .536)
const ROD_TIP := Vector2(.917, .353)
const GULL_PASS_SECONDS := 13.0

var shader: ShaderMaterial
var boat: Sprite2D
var time := 0.0
var motion := true


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	var landscape := TextureRect.new()
	landscape.texture = PAINTING
	landscape.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	landscape.mouse_filter = MOUSE_FILTER_IGNORE
	landscape.show_behind_parent = true
	shader = ShaderMaterial.new()
	shader.shader = WATER
	landscape.material = shader
	add_child(landscape)
	landscape.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	boat = Sprite2D.new()
	boat.texture = WORKBOAT
	boat.offset.y = -WORKBOAT.get_height() * .46
	boat.modulate = Color("#bfc0ba")
	add_child(boat)
	resized.connect(_pose)
	_pose()


func _process(delta: float) -> void:
	if motion:
		time += delta
		_pose()


func _pose() -> void:
	if boat == null:
		return
	var bob := sin(time * 1.37) * 1.24 + sin(time * .70) * .5
	boat.position = size * BOAT_WATERLINE + Vector2(sin(time * .51) * 1.6, bob)
	boat.rotation = sin(time * 1.37 + .4) * .024
	boat.scale = Vector2.ONE * (size.x * .100 / boat.texture.get_width())
	shader.set_shader_parameter("motion_time", time)
	queue_redraw()


func _draw() -> void:
	if boat == null:
		return
	_draw_fishing()
	var flight := fposmod(time + 2.7, 25.0)
	for bird in 3:
		var progress := (flight - bird * .54) / GULL_PASS_SECONDS
		if progress < 0.0 or progress > 1.0:
			continue
		var at := size * Vector2(lerpf(1.035, -.036, progress), .23 + .037 * sin(progress * PI) + bird * .017)
		var span := lerpf(6.1, 5.0, progress) * (1.0 - bird * .07)
		var flap := sin(time * 7.0 + bird * .98) * smoothstep(-.28, .88, sin(time * 1.42 + bird))
		var shoulder := -1.5 + flap * .95
		var tip := -1.2 - flap * 3.4
		var lit := smoothstep(0.11, .42, at.x / size.x)
		var ink := Color("#6d8182d9").lerp(Color("#182a34e6"), lit)
		draw_polyline(PackedVector2Array([at + Vector2(-span, tip),
			at + Vector2(-span * .49, shoulder), at, at + Vector2(span * .55, shoulder - .24),
			at + Vector2(span, tip - .45)]), ink, 1.30, true)
		draw_line(at + Vector2(-1.7, .18), at + Vector2(1.4, .6), ink, 1.05, true)


func _draw_fishing() -> void:
	var baseline := size * BOAT_WATERLINE
	var rod_tip := boat.transform * ((ROD_TIP - Vector2(.5, .5)) * WORKBOAT.get_size() + boat.offset)
	var float_at := baseline + Vector2(size.x * .089 + sin(time * .65), 3.4 + sin(time * 2.35) * .9)
	var slack := rod_tip.lerp(float_at, .48) + Vector2(2.5, 2.0)
	draw_polyline(PackedVector2Array([rod_tip, slack, float_at]), Color("#ecd4b387"), .60, true)
	draw_line(float_at - Vector2(0, 1.8), float_at + Vector2(0, .65), Color("#f9bc72ba"), .80, true)
	for rip in 4:
		var width := size.x * (.091 - .013 * rip) * (1.0 + sin(time * 2.2 + rip) * .11)
		var center := Vector2(boat.position.x + sin(time * 1.7 + rip * 2.2) * 2.0, baseline.y + 2.0 + rip * 1.8)
		draw_line(center - Vector2(width * .5, 0), center + Vector2(width * .5, 0), Color(.13, .11, .10, .32 - rip * .056), 1.1, true)
