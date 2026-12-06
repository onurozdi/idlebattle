extends Node2D

const MODEL_PATH := "res://assets/starter-skiff.glb"
const HELMSMAN_PATH := "res://assets/skiff-helmsman.glb"
const VIEW_SIZE := 104
const RENDER_SCALE := 2
const CAMERA_AT := Vector3(0.0, 200.0, 211.0)
const HULL_SCALE := .83
const PROP_DISTANCE := 38.0 * HULL_SCALE

var _viewport: SubViewport
var _boat: Node3D
var _heading := INF


func _ready() -> void:
	_viewport = SubViewport.new()
	_viewport.size = Vector2i.ONE * VIEW_SIZE * RENDER_SCALE
	_viewport.own_world_3d = true
	_viewport.transparent_bg = true
	_viewport.msaa_3d = Viewport.MSAA_2X
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_viewport)

	var model: PackedScene = load(MODEL_PATH)
	_boat = model.instantiate()
	_boat.scale = Vector3.ONE * HULL_SCALE
	_viewport.add_child(_boat)
	var helmsman: PackedScene = load(HELMSMAN_PATH)
	_boat.add_child(helmsman.instantiate())
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = VIEW_SIZE
	camera.position = CAMERA_AT
	_viewport.add_child(camera)
	camera.look_at(Vector3.ZERO)
	camera.make_current()

	var sprite := Sprite2D.new()
	sprite.texture = _viewport.get_texture()
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	# Cancel the camera tilt's foreshortening on the water plane.
	sprite.scale = Vector2(1.0, CAMERA_AT.length() / CAMERA_AT.y) / RENDER_SCALE
	add_child(sprite)


func update_pose(at: Vector2, yaw: float) -> void:
	position = at
	if _heading != yaw:
		_heading = yaw
		_boat.rotation.y = -yaw
		_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
