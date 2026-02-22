extends Node
class_name MovementController

@export_category("Movement")
@export var move_speed: float = 450.0
@export var ground_accel: float = 2200.0
@export var air_accel: float = 1400.0
@export var ground_friction: float = 2400.0
@export var gravity: float = 1400.0
@export var jump_velocity: float = -620.0
@export var max_fall_speed: float = 1600.0

@export_category("Wiring (Option B)")
@export var body_path: NodePath # optional; if empty, auto-detect

@export_category("Animation")
@export var sprite_path: NodePath # optional; if empty, auto-detect AnimatedSprite2D near body
@export var anim_idle: StringName = &"idle"
@export var anim_run: StringName  = &"run"
@export var anim_jump: StringName = &"jump"
@export var anim_fall: StringName = &"fall"
@export var flip_with_direction: bool = true
@export var min_run_speed: float = 10.0 # px/s threshold to switch idle<->run

var _enabled: bool = false
var _body: CharacterBody2D
var _sprite: AnimatedSprite2D
var _last_anim: StringName = &""

func _ready() -> void:
	_body = _resolve_body()
	if _body == null:
		push_error("MovementController: could not find a CharacterBody2D. Put this node under ActorBody, or set body_path.")
		set_physics_process(false)
		return

	_sprite = _resolve_sprite()
	set_enabled(false)

func _resolve_body() -> CharacterBody2D:
	if body_path != NodePath():
		var n := get_node_or_null(body_path)
		if n is CharacterBody2D:
			return n as CharacterBody2D

	var p := get_parent()
	if p is CharacterBody2D:
		return p as CharacterBody2D

	if p != null:
		for c in p.get_children():
			if c is CharacterBody2D:
				return c as CharacterBody2D

	var cur := p
	while cur != null:
		if cur is CharacterBody2D:
			return cur as CharacterBody2D
		for c in cur.get_children():
			if c is CharacterBody2D:
				return c as CharacterBody2D
		cur = cur.get_parent()

	return null

func _resolve_sprite() -> AnimatedSprite2D:
	# 1) explicit path wins
	if sprite_path != NodePath():
		var n := get_node_or_null(sprite_path)
		if n is AnimatedSprite2D:
			return n as AnimatedSprite2D

	# 2) try body children
	if _body != null:
		for c in _body.get_children():
			if c is AnimatedSprite2D:
				return c as AnimatedSprite2D

	# 3) try siblings (common: Body and Sprite are siblings under Actor)
	var p := get_parent()
	if p != null:
		for c in p.get_children():
			if c is AnimatedSprite2D:
				return c as AnimatedSprite2D

	return null

func set_enabled(value: bool) -> void:
	_enabled = value
	set_physics_process(true)

	if not _enabled and _body != null:
		_body.velocity.x = 0.0

func _physics_process(delta: float) -> void:
	var velocity := _body.velocity

	# Gravity always (so actor falls even when not possessed)
	if not _body.is_on_floor():
		velocity.y = min(velocity.y + gravity * delta, max_fall_speed)
	else:
		# Jump only if possessed
		if _enabled and Input.is_action_just_pressed("jump"):
			velocity.y = jump_velocity

	# Horizontal only if possessed
	if _enabled:
		var input_x: float = Input.get_axis("left", "right")
		var target_vx: float = input_x * move_speed

		if abs(input_x) > 0.001:
			var accel := ground_accel if _body.is_on_floor() else air_accel
			velocity.x = move_toward(velocity.x, target_vx, accel * delta)
		else:
			if _body.is_on_floor():
				velocity.x = move_toward(velocity.x, 0.0, ground_friction * delta)
			else:
				velocity.x = move_toward(velocity.x, 0.0, (air_accel * 0.25) * delta)
	else:
		# Unpossessed: vertical-only fall (no horizontal momentum)
		velocity.x = 0.0

	_body.velocity = velocity
	_update_animation(velocity)
	_body.move_and_slide()

func _update_animation(v: Vector2) -> void:
	if _sprite == null:
		return

	# Optional: face direction based on movement
	if flip_with_direction and abs(v.x) > 0.01:
		_sprite.flip_h = v.x < 0.0

	var next: StringName

	if not _body.is_on_floor():
		# rising vs falling
		next = anim_jump if v.y < 0.0 else anim_fall
	else:
		# grounded idle vs run (based on actual velocity, not input)
		next = anim_run if abs(v.x) > min_run_speed else anim_idle

	if next != _last_anim:
		_last_anim = next
		if _sprite.sprite_frames != null and _sprite.sprite_frames.has_animation(next):
			_sprite.play(next)
