extends Node

signal level_lost
signal level_won(level_path: String)
@warning_ignore("unused_signal")
signal level_changed(level_path: String)

@export_file("*.tscn") var next_level_path: String

var level_state: LevelStateExample

@export var intro_duration: float = 6.0
@export var intro_zoom: Vector2 = Vector2(0.65, 0.65)

@export var camera_rig: CameraRig
@export var intro_from: Marker2D
@export var intro_to: Marker2D

@export var soul: Soul  # assign World/Soul in inspector

var input_enabled: bool = false
var possessed_actor: PossessableActor = null

func _ready() -> void:
	await get_tree().process_frame

	var vp := get_viewport()
	print("Level viewport:", vp)

	vp.gui_disable_input = false
	vp.physics_object_picking = true

	level_state = GameStateExample.get_level_state(scene_file_path)
	if not level_state.tutorial_read:
		open_tutorials()

	# Disable all gameplay input during intro
	set_input_enabled(false)

	# Safety
	if camera_rig == null or intro_from == null or intro_to == null:
		push_error("Level: camera_rig / intro_from / intro_to not assigned in the inspector.")
		set_input_enabled(true)
		return

	# Intro pan
	camera_rig.set_locked_region(intro_from.global_position, intro_zoom)

	var tween := create_tween()
	tween.tween_property(camera_rig, "locked_focus", intro_to.global_position, intro_duration) \
		.set_trans(Tween.TRANS_SINE) \
		.set_ease(Tween.EASE_IN_OUT)

	await tween.finished

	# Enable gameplay input after intro
	set_input_enabled(true)

func _unhandled_input(event: InputEvent) -> void:
	if not input_enabled:
		return

	if event is InputEventMouseButton and event.pressed:
		var mouse_event := event as InputEventMouseButton

		# Left click: possess current candidate (if any)
		if mouse_event.button_index == MOUSE_BUTTON_LEFT:
			if possessed_actor == null and soul != null and soul.current_candidate != null:
				_possess(soul.current_candidate)
				get_viewport().set_input_as_handled()

		# Right click: unpossess
		elif mouse_event.button_index == MOUSE_BUTTON_RIGHT:
			if possessed_actor != null:
				_unpossess()
				get_viewport().set_input_as_handled()

func _possess(actor: PossessableActor) -> void:
	possessed_actor = actor

	# Disable soul + fade out
	soul.set_controls_enabled(false)
	soul.fade_out()

	# Enable actor controls
	actor.set_controls_enabled(true)

	# Camera follows actor (use your preferred zoom)
	camera_rig.set_follow(actor, intro_zoom)

func _unpossess() -> void:
	if possessed_actor == null:
		return

	# Disable actor controls
	possessed_actor.set_controls_enabled(false)
	possessed_actor = null

	# Re-enable soul + fade in
	soul.fade_in()
	soul.set_controls_enabled(true)

	# Return camera to locked mode at current camera position
	camera_rig.set_locked_region(camera_rig.camera.global_position, intro_zoom)

func set_input_enabled(value: bool) -> void:
	input_enabled = value

	if soul == null:
		push_warning("Level: soul is not assigned in inspector.")
		return

	soul.set_controls_enabled(value)

func open_tutorials() -> void:
	%TutorialManager.open_tutorials()
	level_state.tutorial_read = true
	GlobalState.save()
