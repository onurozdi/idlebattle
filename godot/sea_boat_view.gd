extends Node2D

const MODEL_PATH := "res://assets/sea-workboat.glb"
const CRANE_PATH := "res://assets/deck-crane.glb"
const TEXTURE_SIZE := 152
const CAMERA_AT := Vector3(0.0, 200.0, 211.0)
const STERN_DISTANCE := 52.0

var _viewport: SubViewport
var _boat: Node3D
var _heading := INF


func _ready() -> void:
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(TEXTURE_SIZE, TEXTURE_SIZE)
	_viewport.own_world_3d = true
	_viewport.transparent_bg = true
	_viewport.msaa_3d = Viewport.MSAA_2X
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_viewport)

	var model: PackedScene = load(MODEL_PATH)
	_boat = model.instantiate()
	_viewport.add_child(_boat)
	var crane_model: PackedScene = load(CRANE_PATH)
	var crane: Node3D = crane_model.instantiate()
	crane.position = Vector3(-15.2, 9.5, 0.0)
	_boat.add_child(crane)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = TEXTURE_SIZE
	camera.position = CAMERA_AT
	_viewport.add_child(camera)
	camera.look_at(Vector3.ZERO)
	camera.make_current()

	var sprite := Sprite2D.new()
	sprite.texture = _viewport.get_texture()
	# Cancel the camera tilt's foreshortening on the water plane.
	sprite.scale.y = CAMERA_AT.length() / CAMERA_AT.y
	add_child(sprite)


func update_pose(at: Vector2, yaw: float) -> void:
	position = at
	if _heading != yaw:
		_heading = yaw
		_boat.rotation.y = -yaw
		_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
