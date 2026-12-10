extends Control

const PAINTING := preload("res://assets/menu-coast.webp")
const SKIFF := preload("res://assets/menu-skiff.webp")
const WATER := preload("res://menu_water.gdshader")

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
	boat.texture = SKIFF
	boat.modulate = Color("#c3c3c0")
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
	boat.position = size * Vector2(.706, .578) + Vector2(sin(time * .51), bob)
	boat.rotation = sin(time * 1.37 + .4) * .034
	boat.scale = Vector2.ONE * (size.x * .068 / boat.texture.get_width())
	shader.set_shader_parameter("motion_time", time)
	queue_redraw()


func _draw() -> void:
	var flight := fposmod(time + 3.7, 19.0)
	var color := Color("#23333bdb")
	for bird in 3:
		var progress := (flight - bird * .38) / 7.8
		if progress < 0.0 or progress > 1.0:
			continue
		var at := size * Vector2(lerpf(1.04, .40, progress), .26 + .020 * sin(progress * PI) + bird * .013)
		var span := lerpf(5.5, 4.2, progress) * (1.0 - bird * .09)
		var tip_y := -1.0 - 2.2 * sin(time * 5.8 + bird * .81)
		draw_polyline(PackedVector2Array([at + Vector2(-span, tip_y),
			at + Vector2(-span * .53, -1.7), at, at + Vector2(span * .51, -1.7),
			at + Vector2(span, tip_y - .25)]), color, 1.25, true)
