extends Node2D
class_name CameraRig

enum Mode { LOCKED_REGION, FOLLOW_TARGET }

@export var camera: Camera2D
@export var background_sprite: Sprite2D

@export var mode: Mode = Mode.LOCKED_REGION

@export var locked_focus: Vector2 = Vector2.ZERO
@export var follow_target: Node2D

@export var follow_lerp_speed: float = 2.0
@export var locked_lerp_speed: float = 0.5

@export var locked_zoom: Vector2 = Vector2(0.6, 0.6)
@export var follow_zoom: Vector2 = Vector2(0.8, 0.8)

@export var bounds_transition_time: float = 0.25 # seconds; 0 = instant
@export var fade_rect: ColorRect              # assign FadeLayer/FadeRect
@export var fade_time_out: float = 0.6
@export var fade_time_in: float = 0.7
@export var fade_enabled: bool = true

@export var zoom_transition_time: float = 0.25 # seconds; 0 = instant
var _zoom_tween: Tween = null

var _level_rect: Rect2
var _bounds_rect: Rect2

var _bounds_from: Rect2
var _bounds_to: Rect2
var _bounds_t: float = 1.0

var _fade_tween: Tween = null
var _pending_bounds: Rect2
var _has_pending_bounds: bool = false
var _is_fading: bool = false

func _ready() -> void:
	if camera == null and has_node("Camera2D"):
		camera = $Camera2D

	if background_sprite == null or background_sprite.texture == null:
		push_error("CameraRig: background_sprite (Sprite2D with a texture) is not set.")
		return

	var tex := background_sprite.texture
	var size := tex.get_size() * background_sprite.global_scale
	var top_left := background_sprite.global_position
	_level_rect = Rect2(top_left, size)

	_bounds_rect = _level_rect
	_bounds_from = _bounds_rect
	_bounds_to = _bounds_rect
	_bounds_t = 1.0

	if fade_rect != null:
		fade_rect.visible = true
		var c := fade_rect.color
		c.a = 0.0
		fade_rect.color = c

	if camera != null:
		locked_focus = camera.global_position
		_apply_mode_zoom()

func _process(delta: float) -> void:
	if camera == null:
		return

	# Advance bounds interpolation (when not mid-fade swap)
	if _bounds_t < 1.0 and bounds_transition_time > 0.0:
		_bounds_t = min(_bounds_t + (delta / bounds_transition_time), 1.0)
		_bounds_rect = _lerp_rect(_bounds_from, _bounds_to, _ease(_bounds_t))
	elif _bounds_t >= 1.0:
		_bounds_rect = _bounds_to

	var desired_pos: Vector2
	var lerp_speed: float

	if mode == Mode.LOCKED_REGION:
		desired_pos = locked_focus
		lerp_speed = locked_lerp_speed
	else:
		desired_pos = (follow_target.global_position if follow_target != null else camera.global_position)
		lerp_speed = follow_lerp_speed

	var current := camera.global_position
	var t := 1.0 - exp(-lerp_speed * delta)
	var smoothed := current.lerp(desired_pos, t)

	camera.global_position = _clamp_camera_to_level(smoothed)

func _clamp_camera_to_level(pos: Vector2) -> Vector2:
	if background_sprite == null:
		return pos

	var view_size_px := get_viewport().get_visible_rect().size
	var half_extents := (view_size_px * 0.5) / camera.zoom

	var min_x := _bounds_rect.position.x + half_extents.x
	var max_x := _bounds_rect.end.x - half_extents.x
	var min_y := _bounds_rect.position.y + half_extents.y
	var max_y := _bounds_rect.end.y - half_extents.y

	var out := pos
	if min_x > max_x:
		out.x = _bounds_rect.get_center().x
	else:
		out.x = clamp(pos.x, min_x, max_x)

	if min_y > max_y:
		out.y = _bounds_rect.get_center().y
	else:
		out.y = clamp(pos.y, min_y, max_y)

	return out

func _apply_mode_zoom() -> void:
	if camera == null:
		return

	var target := (locked_zoom if mode == Mode.LOCKED_REGION else follow_zoom)

	if zoom_transition_time <= 0.0:
		camera.zoom = target
		return

	if _zoom_tween != null and _zoom_tween.is_valid():
		_zoom_tween.kill()

	_zoom_tween = create_tween()
	_zoom_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_zoom_tween.tween_property(camera, "zoom", target, zoom_transition_time)

func _lerp_rect(a: Rect2, b: Rect2, t: float) -> Rect2:
	return Rect2(a.position.lerp(b.position, t), a.size.lerp(b.size, t))

func _ease(t: float) -> float:
	return t * t * (3.0 - 2.0 * t)

func get_rect_from_area(area: Area2D) -> Rect2:
	if area == null:
		return _level_rect

	var cs := area.get_node_or_null("CollisionShape2D") as CollisionShape2D
	if cs == null:
		push_warning("CameraRig: Area2D '%s' has no CollisionShape2D child." % area.name)
		return _level_rect

	var rect_shape := cs.shape as RectangleShape2D
	if rect_shape == null:
		push_warning("CameraRig: Area2D '%s' CollisionShape2D is not RectangleShape2D." % area.name)
		return _level_rect

	if abs(area.global_rotation) > 0.001 or abs(cs.global_rotation) > 0.001:
		push_warning("CameraRig: Area2D '%s' is rotated. Bounds assume axis-aligned rectangles." % area.name)

	var size := rect_shape.size * cs.global_scale
	var center := cs.global_position
	return Rect2(center - size * 0.5, size)

# Public API
func set_bounds_rect(world_rect: Rect2) -> void:
	# If fade is disabled (or no overlay), use smooth bounds interpolation only
	if not fade_enabled or fade_rect == null or (fade_time_out <= 0.0 and fade_time_in <= 0.0):
		_start_bounds_transition(world_rect)
		return

	# If we are already fading, just update pending target
	_pending_bounds = world_rect
	_has_pending_bounds = true

	if _is_fading:
		return

	_is_fading = true
	_kill_fade_tween()

	# Fade out -> swap bounds -> fade in
	_fade_tween = create_tween()
	_fade_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	var c := fade_rect.color
	c.a = 0.0
	fade_rect.color = c

	if fade_time_out > 0.0:
		_fade_tween.tween_property(fade_rect, "color:a", 1.0, fade_time_out)
	else:
		fade_rect.color.a = 1.0

	_fade_tween.tween_callback(Callable(self, "_apply_pending_bounds_under_fade"))

	if fade_time_in > 0.0:
		_fade_tween.tween_property(fade_rect, "color:a", 0.0, fade_time_in)
	else:
		fade_rect.color.a = 0.0

	_fade_tween.tween_callback(Callable(self, "_end_fade"))

func set_bounds_area(area: Area2D) -> void:
	set_bounds_rect(get_rect_from_area(area))

func clear_bounds_to_level() -> void:
	set_bounds_rect(_level_rect)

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

# Internals
func _start_bounds_transition(world_rect: Rect2) -> void:
	if bounds_transition_time <= 0.0:
		_bounds_rect = world_rect
		_bounds_from = _bounds_rect
		_bounds_to = world_rect
		_bounds_t = 1.0
		return

	_bounds_from = _bounds_rect
	_bounds_to = world_rect
	_bounds_t = 0.0

func _apply_pending_bounds_under_fade() -> void:
	if _has_pending_bounds:
		_has_pending_bounds = false
		_start_bounds_transition(_pending_bounds)

func _end_fade() -> void:
	_is_fading = false

func _kill_fade_tween() -> void:
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	_fade_tween = null
