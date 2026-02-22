@tool
extends CharacterBody2D
class_name PossessableActor

@export var outline_thickness_on_hover: float = 3.0
@export var outline_material: ShaderMaterial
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

@export_category("Prompt")
# If false, the prompt uses the position/scale as authored in actor.tscn.
# If true, the overrides below are applied per-instance.
@export var override_prompt_transform: bool = false:
	set(value):
		override_prompt_transform = value
		_apply_prompt_overrides()

# Local position relative to this actor (same space as PossesPrompt.position).
@export var prompt_position_override: Vector2 = Vector2.ZERO:
	set(value):
		prompt_position_override = value
		_apply_prompt_overrides()

# Optional; if you don't want scale override, leave at (1,1) and keep override_prompt_transform=false.
@export var prompt_scale_override: Vector2 = Vector2.ONE:
	set(value):
		prompt_scale_override = value
		_apply_prompt_overrides()

@onready var sprite: Sprite2D = $Sprite2D
@onready var hover_area: Area2D = $HoverArea
@onready var possess_prompt: Sprite2D = get_node_or_null("PossesPrompt") as Sprite2D

# Movement module (child node named "Movement" with movement_controller.gd)
@onready var movement := get_node_or_null("Movement")

var _controls_enabled: bool = false
var _hovered: bool = false
var _soul_inside: bool = false

# The node we actually outline (AnimatedSprite2D if present on the instance, else Sprite2D)
var _outline_visual: CanvasItem = null

# Cached defaults from actor.tscn authoring (per-instance cache, not shared)
var _prompt_default_pos: Vector2 = Vector2.ZERO
var _prompt_default_scale: Vector2 = Vector2.ONE
var _prompt_defaults_cached: bool = false

func _ready() -> void:
	add_to_group("possessable")
	_unlocked = not initially_locked

	_outline_visual = _resolve_outline_visual()

	# If this actor has ScriptedPossession, unlock chain when it finishes.
	var sp := get_node_or_null("ScriptedPossession")
	if sp != null and sp.has_signal("finished"):
		var cb := Callable(self, "_on_interaction_completed")
		if not sp.is_connected("finished", cb):
			sp.connect("finished", cb)

	# Make outline material exist on the visible renderer.
	# - Base actor.tscn already has the ShaderMaterial on Sprite2D.
	# - Instance AnimatedSprite2D usually has no material; copy it over.
	if _outline_visual != null:
		if outline_material != null:
			_outline_visual.material = outline_material
		elif _outline_visual.material is ShaderMaterial:
			outline_material = _outline_visual.material as ShaderMaterial

	# Hover signals (keep hover ONLY for prompt; outline is driven by soul overlap)
	if hover_area != null:
		if not hover_area.mouse_entered.is_connected(_on_hover_entered):
			hover_area.mouse_entered.connect(_on_hover_entered)
		if not hover_area.mouse_exited.is_connected(_on_hover_exited):
			hover_area.mouse_exited.connect(_on_hover_exited)

	if possess_prompt:
		possess_prompt.visible = false
		possess_prompt.modulate.a = 0.0

	_cache_prompt_defaults_if_needed()
	_apply_prompt_overrides()

	# Start at configured thickness if you want it visible immediately, otherwise 0.
	_set_outline(outline_thickness_on_hover if (_unlocked and _soul_inside) else 0.0)

	# Start disabled until possessed (only in-game; keep editor view intact)
	if not Engine.is_editor_hint():
		set_controls_enabled(false)

	_apply_visual_overrides()
	_update_prompt()

func _process(_delta: float) -> void:
	# Editor-only: keep prompt overrides reacting to inspector changes live
	if Engine.is_editor_hint():
		_apply_prompt_overrides()

func _resolve_outline_visual() -> CanvasItem:
	# Prefer any AnimatedSprite2D anywhere under this actor instance.
	var anim := _find_first_animated_sprite(self)
	if anim != null:
		return anim
	return sprite

func _find_first_animated_sprite(n: Node) -> AnimatedSprite2D:
	for c in n.get_children():
		if c is AnimatedSprite2D:
			return c
		var found := _find_first_animated_sprite(c)
		if found != null:
			return found
	return null

func is_unlocked() -> bool:
	return _unlocked

func set_unlocked(value: bool) -> void:
	_unlocked = value
	# Outline depends on soul overlap only
	_set_outline(outline_thickness_on_hover if (_unlocked and _soul_inside) else 0.0)
	_update_prompt()

func _apply_visual_overrides() -> void:
	# Texture override only applies to Sprite2D (AnimatedSprite2D uses SpriteFrames)
	if sprite != null and actor_texture != null:
		sprite.texture = actor_texture

	# Scale should apply to whichever node is actually visible
	if _outline_visual != null:
		_outline_visual.scale = actor_scale
	elif sprite != null:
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
	# Outline shows ONLY when soul overlaps + unlocked
	_set_outline(outline_thickness_on_hover if (_unlocked and _soul_inside) else 0.0)
	_update_prompt()

func _on_hover_entered() -> void:
	_hovered = true
	_update_prompt()

func _on_hover_exited() -> void:
	_hovered = false
	_update_prompt()

func _update_prompt() -> void:
	# Prompt uses hover+overlap as before; outline does NOT.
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
	if _outline_visual == null:
		return
	var mat := _outline_visual.material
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

# -------------------------
# Prompt override helpers
# -------------------------

func _cache_prompt_defaults_if_needed() -> void:
	if _prompt_defaults_cached:
		return
	if not possess_prompt:
		return
	_prompt_default_pos = possess_prompt.position
	_prompt_default_scale = possess_prompt.scale
	_prompt_defaults_cached = true

func _apply_prompt_overrides() -> void:
	if not possess_prompt:
		return
	_cache_prompt_defaults_if_needed()

	if override_prompt_transform:
		possess_prompt.position = prompt_position_override
		possess_prompt.scale = prompt_scale_override
	else:
		possess_prompt.position = _prompt_default_pos
		possess_prompt.scale = _prompt_default_scale
