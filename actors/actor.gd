extends CharacterBody2D
class_name PossessableActor

@export var outline_thickness_on_hover: float = 80.0

@onready var sprite: Sprite2D = $Sprite2D
@onready var hover_area: Area2D = $HoverArea
@onready var possess_prompt: Sprite2D = $PossesPrompt

var _controls_enabled: bool = false
var _hovered: bool = false
var _soul_inside: bool = false

func _ready() -> void:
	add_to_group("possessable")

	# Ensure unique shader instance per actor
	if sprite.material is ShaderMaterial:
		sprite.material = sprite.material.duplicate()

	hover_area.mouse_entered.connect(_on_hover_entered)
	hover_area.mouse_exited.connect(_on_hover_exited)

	possess_prompt.visible = false
	_set_outline(0.0)

func set_controls_enabled(value: bool) -> void:
	_controls_enabled = value
	set_physics_process(value)

func set_soul_inside(value: bool) -> void:
	_soul_inside = value
	_update_prompt()

func _on_hover_entered() -> void:
	_hovered = true
	_set_outline(outline_thickness_on_hover)
	_update_prompt()

func _on_hover_exited() -> void:
	_hovered = false
	_set_outline(0.0)
	_update_prompt()

func _update_prompt() -> void:
	# Show prompt only when soul is inside AND mouse is over actor AND actor not already possessed
	set_prompt_visible(_soul_inside and _hovered and not _controls_enabled)
	
	
func set_prompt_visible(value: bool) -> void:
	possess_prompt.visible = true
	var target_alpha := 1.0 if value else 0.0
	create_tween().tween_property(possess_prompt, "modulate:a", target_alpha, 0.15)

func _set_outline(value: float) -> void:
	var mat := sprite.material
	if mat is ShaderMaterial:
		(mat as ShaderMaterial).set_shader_parameter("outline_size", value)
