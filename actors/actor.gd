@tool
extends CharacterBody2D
class_name PossessableActor

@export var outline_thickness_on_hover: float = 80.0

@export_category("Camera")
@export var possessed_zoom: Vector2 = Vector2.INF # INF = use level default

enum CameraReturnMode {
	RESTORE_PREVIOUS,
	LOCK_ON_RELEASE_POS,
	FOLLOW_ACTOR_BRIEFLY
}

@export var camera_return_mode: CameraReturnMode = CameraReturnMode.LOCK_ON_RELEASE_POS
@export var post_unpossess_follow_seconds: float = 0.8

@export_category("Unlock")
@export var initially_locked: bool = false
@export var unlocks_on_interact: Array[PossessableActor] = []

var _unlocked: bool = true
var _has_triggered_unlocks: bool = false

@export_category("Visual")
@export var actor_texture: Texture2D:
	set(value):
		actor_texture = value
		_apply_visual_overrides()

@export var actor_scale: Vector2 = Vector2(1, 1):
	set(value):
		actor_scale = value
		_apply_visual_overrides()

@onready var sprite: Sprite2D = $Sprite2D
@onready var hover_area: Area2D = $HoverArea
@onready var possess_prompt: Sprite2D = get_node_or_null("PossesPrompt") as Sprite2D

# Movement module (child node named "Movement" with movement_controller.gd)
@onready var movement := get_node_or_null("Movement")

var _controls_enabled: bool = false
var _hovered: bool = false
var _soul_inside: bool = false

func _ready() -> void:
	add_to_group("possessable")

	_unlocked = not initially_locked

	# If this actor has ScriptedPossession, unlock chain when it finishes.
	var sp := get_node_or_null("ScriptedPossession")
	if sp != null and sp.has_signal("finished"):
		var cb := Callable(self, "_on_interaction_completed")
		if not sp.is_connected("finished", cb):
			sp.connect("finished", cb)

	# Unique shader instance per actor (outline works per-instance)
	if sprite != null and sprite.material is ShaderMaterial:
		sprite.material = sprite.material.duplicate()

	if hover_area != null:
		if not hover_area.mouse_entered.is_connected(_on_hover_entered):
			hover_area.mouse_entered.connect(_on_hover_entered)
		if not hover_area.mouse_exited.is_connected(_on_hover_exited):
			hover_area.mouse_exited.connect(_on_hover_exited)

	if possess_prompt:
		possess_prompt.visible = false
		possess_prompt.modulate.a = 0.0

	_set_outline(0.0)

	# Start disabled until possessed (only in-game; keep editor view intact)
	if not Engine.is_editor_hint():
		set_controls_enabled(false)

	_apply_visual_overrides()
	_update_prompt()

func is_unlocked() -> bool:
	return _unlocked

func set_unlocked(value: bool) -> void:
	_unlocked = value
	if not _unlocked:
		_set_outline(0.0)
	_update_prompt()

func _apply_visual_overrides() -> void:
	if sprite == null:
		return

	if actor_texture != null:
		sprite.texture = actor_texture

	sprite.scale = actor_scale

func set_controls_enabled(value: bool) -> void:
	var was_enabled := _controls_enabled
	_controls_enabled = value

	# Forward to movement module if present
	if movement and movement.has_method("set_enabled"):
		movement.set_enabled(value)

	_update_prompt()

	# Interaction completed = possessed -> unpossessed (if your flow uses this)
	if was_enabled and not value:
		_on_interaction_completed()

func set_soul_inside(value: bool) -> void:
	_soul_inside = value
	_update_prompt()

func _on_hover_entered() -> void:
	_hovered = true
	if _unlocked:
		_set_outline(outline_thickness_on_hover)
	else:
		_set_outline(0.0)
	_update_prompt()

func _on_hover_exited() -> void:
	_hovered = false
	_set_outline(0.0)
	_update_prompt()

func _update_prompt() -> void:
	var should_show := _unlocked and _soul_inside and _hovered and not _controls_enabled
	_set_prompt_visible(should_show)

func _set_prompt_visible(value: bool) -> void:
	if not possess_prompt:
		return

	if Engine.is_editor_hint():
		possess_prompt.visible = value
		possess_prompt.modulate.a = 1.0 if value else 0.0
		return

	possess_prompt.visible = true
	var target_alpha := 1.0 if value else 0.0
	create_tween().tween_property(possess_prompt, "modulate:a", target_alpha, 0.15)

func _set_outline(value: float) -> void:
	if sprite == null:
		return
	var mat := sprite.material
	if mat is ShaderMaterial:
		(mat as ShaderMaterial).set_shader_parameter("outline_size", value)

func _on_interaction_completed() -> void:
	if _has_triggered_unlocks:
		return
	if unlocks_on_interact.is_empty():
		return

	_has_triggered_unlocks = true

	for a in unlocks_on_interact:
		if a != null:
			a.set_unlocked(true)
