extends Node
class_name MovementController

@export_category("Movement")
@export var move_speed: float = 450.0
@export var ground_accel: float = 2200.0
@export var air_accel: float = 1400.0
@export var ground_friction: float = 2400.0
@export var gravity: float = 1400.0
@export var jump_velocity: float = -520.0
@export var max_fall_speed: float = 1600.0

@export_category("Wiring (Option B)")
@export var body_path: NodePath # optional; if empty, auto-detect

var _enabled: bool = false
var _body: CharacterBody2D

func _ready() -> void:
	_body = _resolve_body()
	if _body == null:
		push_error("MovementController: could not find a CharacterBody2D. Put this node under ActorBody, or set body_path.")
		set_physics_process(false)
		return

	set_enabled(false)

func _resolve_body() -> CharacterBody2D:
	# 1) Explicit path wins
	if body_path != NodePath():
		var n := get_node_or_null(body_path)
		if n is CharacterBody2D:
			return n as CharacterBody2D

	# 2) Parent is the body (classic layout)
	var p := get_parent()
	if p is CharacterBody2D:
		return p as CharacterBody2D

	# 3) Sibling body (common Option B mistake: Movement is sibling of ActorBody)
	if p != null:
		for c in p.get_children():
			if c is CharacterBody2D:
				return c as CharacterBody2D

	# 4) Walk up ancestors and look for a CharacterBody2D child
	var cur := p
	while cur != null:
		if cur is CharacterBody2D:
			return cur as CharacterBody2D
		for c in cur.get_children():
			if c is CharacterBody2D:
				return c as CharacterBody2D
		cur = cur.get_parent()

	return null

func set_enabled(value: bool) -> void:
	_enabled = value
	# Keep physics running so gravity resolves
	set_physics_process(true)

	# If disabling, immediately kill horizontal drift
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
	_body.move_and_slide()
