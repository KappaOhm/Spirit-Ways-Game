extends CharacterBody2D

@export var outline_thickness_on_hover: float = 100.0

@onready var sprite: Sprite2D = $Sprite2D
@onready var hover_area: Area2D = $HoverArea

func _ready() -> void:
	print("Actor ready:", name, " path:", get_path())
	hover_area.mouse_entered.connect(_on_hover_entered)
	hover_area.mouse_exited.connect(_on_hover_exited)
	_set_outline(0.0)


func _on_hover_entered() -> void:
	_set_outline(outline_thickness_on_hover)

func _on_hover_exited() -> void:
	_set_outline(0.0)

func _set_outline(value: float) -> void:
	var mat := sprite.material
	print("Outline set:", value, " material:", mat)

	if mat is ShaderMaterial:
		(mat as ShaderMaterial).set_shader_parameter("outline_size", value)

	print("Outline param now:", (mat as ShaderMaterial).get_shader_parameter("outline_size"))
