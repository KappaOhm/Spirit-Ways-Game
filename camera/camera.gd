extends Node2D
class_name CameraRig

enum Mode { LOCKED_REGION, FOLLOW_TARGET }

@export var camera: Camera2D
@export var background_sprite: Sprite2D

@export var mode: Mode = Mode.LOCKED_REGION

# In LOCKED_REGION, camera goes to this focus point (world coords).
@export var locked_focus: Vector2 = Vector2.ZERO

# In FOLLOW_TARGET, camera follows this node.
@export var follow_target: Node2D

# Camera feel
@export var follow_lerp_speed: float = 8.0   # higher = snappier
@export var locked_lerp_speed: float = 6.0

# Default zooms per mode (used if callers don't supply a zoom).
@export var locked_zoom: Vector2 = Vector2(1, 1)
@export var follow_zoom: Vector2 = Vector2(1, 1)

var _level_rect: Rect2

func _ready() -> void:
	if camera == null and has_node("Camera2D"):
		camera = $Camera2D

	if background_sprite == null or background_sprite.texture == null:
		push_error("CameraRig: background_sprite (Sprite2D with a texture) is not set.")
		return

	# Level bounds from the background sprite in world space.
	# This assumes Background Sprite2D is TOP-LEFT anchored:
	#   - Sprite2D.centered = false
	#   - background_sprite.global_position = top-left of the level image (commonly (0,0))
	var tex := background_sprite.texture
	var size := tex.get_size() * background_sprite.global_scale
	var top_left := background_sprite.global_position
	_level_rect = Rect2(top_left, size)

	if camera != null:
		locked_focus = camera.global_position
		# Apply the current mode zoom once on startup (so inspector isn't misleading).
		_apply_mode_zoom()

func _process(delta: float) -> void:
	if camera == null:
		return

	var desired_pos: Vector2
	var lerp_speed: float

	if mode == Mode.LOCKED_REGION:
		desired_pos = locked_focus
		lerp_speed = locked_lerp_speed
	else:
		if follow_target != null:
			desired_pos = follow_target.global_position
		else:
			desired_pos = camera.global_position
		lerp_speed = follow_lerp_speed

	# Smooth towards desired
	var current := camera.global_position
	var t := 1.0 - exp(-lerp_speed * delta)  # framerate-independent lerp
	var smoothed := current.lerp(desired_pos, t)

	# Clamp so we never show outside the art
	camera.global_position = _clamp_camera_to_level(smoothed)

func _clamp_camera_to_level(pos: Vector2) -> Vector2:
	if background_sprite == null:
		return pos

	var view_size_px := get_viewport().get_visible_rect().size
	# In Godot 4, zoom > 1 shows LESS world area; zoom < 1 shows MORE.
	var half_extents := (view_size_px * 0.5) / camera.zoom

	var min_x := _level_rect.position.x + half_extents.x
	var max_x := _level_rect.end.x - half_extents.x
	var min_y := _level_rect.position.y + half_extents.y
	var max_y := _level_rect.end.y - half_extents.y

	# If zoomed out so far that the viewport is bigger than the level, lock to center.
	var out := pos
	if min_x > max_x:
		out.x = _level_rect.get_center().x
	else:
		out.x = clamp(pos.x, min_x, max_x)

	if min_y > max_y:
		out.y = _level_rect.get_center().y
	else:
		out.y = clamp(pos.y, min_y, max_y)

	return out

func _apply_mode_zoom() -> void:
	if camera == null:
		return
	if mode == Mode.LOCKED_REGION:
		camera.zoom = locked_zoom
	else:
		camera.zoom = follow_zoom

# Public API

func set_locked_region(focus_world_pos: Vector2, zoom: Vector2 = Vector2.INF) -> void:
	mode = Mode.LOCKED_REGION
	locked_focus = focus_world_pos
	if zoom != Vector2.INF:
		locked_zoom = zoom
	_apply_mode_zoom()

func set_follow(node: Node2D, zoom: Vector2 = Vector2.INF) -> void:
	mode = Mode.FOLLOW_TARGET
	follow_target = node
	if zoom != Vector2.INF:
		follow_zoom = zoom
	_apply_mode_zoom()
