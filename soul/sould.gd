extends CharacterBody2D
class_name Soul

@export var max_speed: float = 500.0
@export var accel: float = 2500.0
@export var drag: float = 4.0
@export var deadzone: float = 0.4

# New: settling (prevents vibration when cursor is still)
@export var settle_radius: float = 8.0          # how close is "close enough"
@export var settle_speed: float = 25.0          # how slow is "stopped enough"
@export var detect_area: Area2D

var _controls_enabled: bool = true

func _ready() -> void:
	set_controls_enabled(true)
	
	if detect_area:
		detect_area.body_entered.connect(_on_body_entered)
		detect_area.body_exited.connect(_on_body_exited)
	
func set_controls_enabled(value: bool) -> void:
	_controls_enabled = value
	set_physics_process(value)
	if not value:
		velocity = Vector2.ZERO

func _on_body_entered(body: Node) -> void:
	print("Soul detected body:", body.name, " path:", body.get_path())

func _on_body_exited(body: Node) -> void:
	print("Soul exited body:", body.name, " path:", body.get_path())


func _physics_process(delta: float) -> void:
	if not _controls_enabled:
		return

	var target: Vector2 = get_global_mouse_position()
	var to_target: Vector2 = target - global_position
	var distance: float = to_target.length()

	# If we are close AND already slow, stop completely (removes vibration)
	if distance <= settle_radius and velocity.length() <= settle_speed:
		velocity = Vector2.ZERO
		# Optional: nudge slightly toward target without a harsh snap
		global_position = global_position.lerp(target, 0.35)
		return

	# Ignore tiny noise region
	if distance <= deadzone:
		velocity = Vector2.ZERO
		return

	var desired_direction: Vector2 = to_target / distance
	var desired_velocity: Vector2 = desired_direction * max_speed

	velocity = velocity.move_toward(desired_velocity, accel * delta)

	# Exponential drag (stable)
	var drag_t: float = 1.0 - exp(-drag * delta)
	velocity = velocity.lerp(Vector2.ZERO, drag_t)

	move_and_slide()
