extends CharacterBody2D
class_name Soul

@export var max_speed: float = 500.0
@export var accel: float = 2500.0
@export var drag: float = 4.0
@export var deadzone: float = 0.4
@export var settle_radius: float = 8.0
@export var settle_speed: float = 25.0
@export var detect_area: Area2D

var _controls_enabled: bool = true
var current_candidate: PossessableActor = null

func _ready() -> void:
	set_controls_enabled(true)

	if detect_area:
		detect_area.body_entered.connect(_on_body_entered)
		detect_area.body_exited.connect(_on_body_exited)

func set_controls_enabled(value: bool) -> void:
	_controls_enabled = value
	set_physics_process(value)
	set_process(value)
	if not value:
		velocity = Vector2.ZERO

func _process(_delta: float) -> void:
	# If something becomes unlocked while already overlapping, pick it up.
	if not detect_area:
		return

	if current_candidate != null and not current_candidate.is_unlocked():
		current_candidate = null

	if current_candidate == null:
		for b in detect_area.get_overlapping_bodies():
			if b is PossessableActor and (b as PossessableActor).is_unlocked():
				current_candidate = b
				break

func _physics_process(delta: float) -> void:
	if not _controls_enabled:
		return

	var target: Vector2 = get_global_mouse_position()
	var to_target: Vector2 = target - global_position
	var distance: float = to_target.length()

	if distance <= settle_radius and velocity.length() <= settle_speed:
		velocity = Vector2.ZERO
		global_position = global_position.lerp(target, 0.35)
		return

	if distance <= deadzone:
		velocity = Vector2.ZERO
		return

	var desired_direction: Vector2 = to_target / distance
	var desired_velocity: Vector2 = desired_direction * max_speed

	velocity = velocity.move_toward(desired_velocity, accel * delta)

	var drag_t: float = 1.0 - exp(-drag * delta)
	velocity = velocity.lerp(Vector2.ZERO, drag_t)

	move_and_slide()

func fade_out(duration: float = 0.2) -> void:
	var sprite := $Sprite2D
	sprite.visible = true
	var tween := create_tween()
	tween.tween_property(sprite, "modulate:a", 0.0, duration)

func fade_in(duration: float = 0.2) -> void:
	var sprite := $Sprite2D
	sprite.visible = true
	var tween := create_tween()
	tween.tween_property(sprite, "modulate:a", 1.0, duration)

func _on_body_entered(body: Node) -> void:
	if body is PossessableActor:
		var a := body as PossessableActor
		a.set_soul_inside(true)
		if a.is_unlocked():
			current_candidate = a

func _on_body_exited(body: Node) -> void:
	if body is PossessableActor:
		var a := body as PossessableActor
		a.set_soul_inside(false)
		if a == current_candidate:
			current_candidate = null
