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

# Camera regions (assign World/CameraRegions)
@export var camera_regions: Node2D

# Region switching frequency
@export var region_update_hz: float = 10.0 # 0 = every frame

# Soul cannot change camera regions while unpossessed
@export var lock_soul_to_current_region: bool = true

var input_enabled: bool = false
var possessed_actor: PossessableActor = null

var _follow_target: Node2D = null
var _current_region: Area2D = null
var _region_accum: float = 0.0
var _soul_locked_region: Area2D = null

var _pre_cam_mode: CameraRig.Mode
var _pre_locked_focus: Vector2
var _pre_locked_zoom: Vector2
var _pre_follow_target: Node2D
var _pre_follow_zoom: Vector2
var _has_pre_cam: bool = false

var _post_follow_actor: PossessableActor = null
var _post_follow_until_msec: int = 0

# Scripted possession auto-release hook (internal)
var _scripted_finish_source: Object = null
var _scripted_finish_callable: Callable = Callable()

func _ready() -> void:
	add_to_group("level")

	# Disable fade during intro pan
	if camera_rig != null:
		camera_rig.fade_enabled = false

	await get_tree().process_frame

	var vp := get_viewport()
	vp.gui_disable_input = false
	vp.physics_object_picking = true

	level_state = GameStateExample.get_level_state(scene_file_path)
	#if not level_state.tutorial_read:
		#open_tutorials()

	set_input_enabled(false)

	if camera_rig == null:
		push_error("Level: camera_rig is not assigned in the inspector.")
		set_input_enabled(true)
		return

	# If intro nodes are missing, skip intro and start gameplay immediately.
	if intro_from == null or intro_to == null:
		_follow_target = soul
		_update_region_for_point(soul.global_position)
		_soul_locked_region = _current_region
		camera_rig.fade_enabled = true
		set_input_enabled(true)
		return

	# Intro pan
	camera_rig.set_locked_region(intro_from.global_position, intro_zoom)

	var tween := create_tween()
	tween.tween_property(camera_rig, "locked_focus", intro_to.global_position, intro_duration) \
		.set_trans(Tween.TRANS_SINE) \
		.set_ease(Tween.EASE_IN_OUT)

	await tween.finished

	# After intro: snap bounds to the region containing the soul, then enable fade for gameplay
	_follow_target = soul
	_update_region_for_point(soul.global_position)

	# lock soul to the starting region
	_soul_locked_region = _current_region

	if camera_rig != null:
		camera_rig.fade_enabled = true

	set_input_enabled(true)

func _process(delta: float) -> void:
	if _follow_target == null:
		return

	# Only drive region switching while an actor is possessed.
	# This prevents the soul from triggering camera transitions.
	if possessed_actor == null:
		# If we were following an actor briefly, end by centering the locked region (old “nice” behavior)
		if _post_follow_actor != null and Time.get_ticks_msec() >= _post_follow_until_msec:
			_post_follow_actor = null
			_post_follow_until_msec = 0

			_follow_target = soul

			# Center camera to the current locked region (not to soul position)
			if _soul_locked_region != null:
				var rr := camera_rig.get_rect_from_area(_soul_locked_region)
				var center := rr.position + rr.size * 0.5
				camera_rig.set_locked_region(center, intro_zoom)
			else:
				camera_rig.set_follow(soul, intro_zoom)
		return

	if region_update_hz <= 0.0:
		_update_region_for_point(_follow_target.global_position)
		return

	_region_accum += delta
	var step := 1.0 / region_update_hz
	if _region_accum >= step:
		_region_accum = 0.0
		_update_region_for_point(_follow_target.global_position)

func _physics_process(_delta: float) -> void:
	# keep soul inside the locked region while unpossessed (no camera transitions)
	if not lock_soul_to_current_region:
		return
	if possessed_actor != null:
		return
	if soul == null or _soul_locked_region == null:
		return

	var r := camera_rig.get_rect_from_area(_soul_locked_region)
	var p := soul.global_position
	if r.has_point(p):
		return

	var clamped := Vector2(
		clamp(p.x, r.position.x, r.end.x),
		clamp(p.y, r.position.y, r.end.y)
	)

	# Only kill velocity on the axis that hit the boundary
	if not is_equal_approx(clamped.x, p.x):
		soul.velocity.x = 0.0
	if not is_equal_approx(clamped.y, p.y):
		soul.velocity.y = 0.0

	soul.global_position = clamped

func _unhandled_input(event: InputEvent) -> void:
	if not input_enabled:
		return

	if event is InputEventMouseButton and event.pressed:
		var mouse_event := event as InputEventMouseButton

		if mouse_event.button_index == MOUSE_BUTTON_LEFT:
			if possessed_actor == null and soul != null and soul.current_candidate != null:
				_possess(soul.current_candidate)
				get_viewport().set_input_as_handled()

		elif mouse_event.button_index == MOUSE_BUTTON_RIGHT:
			if possessed_actor != null:
				# Block unpossess if scripted is running
				var sp := possessed_actor.get_node_or_null("ScriptedPossession")
				if sp != null and sp.has_method("can_unpossess") and not bool(sp.call("can_unpossess")):
					return

				_unpossess()
				get_viewport().set_input_as_handled()

func _clear_scripted_finish_hook() -> void:
	if _scripted_finish_source != null and is_instance_valid(_scripted_finish_source):
		if _scripted_finish_source.has_signal("finished") and _scripted_finish_source.is_connected("finished", _scripted_finish_callable):
			_scripted_finish_source.disconnect("finished", _scripted_finish_callable)
	_scripted_finish_source = null
	_scripted_finish_callable = Callable()

func _on_scripted_possession_finished(actor: PossessableActor) -> void:
	# Automatic unpossess when scripted path finishes for the currently possessed actor.
	if actor == null:
		return
	if possessed_actor != actor:
		return
	_clear_scripted_finish_hook()
	_unpossess()

func _possess(actor: PossessableActor) -> void:
	possessed_actor = actor

	soul.set_controls_enabled(false)
	soul.fade_out()

	# Save camera state so we can restore it on unpossess
	_pre_cam_mode = camera_rig.mode
	_pre_locked_focus = camera_rig.locked_focus
	_pre_locked_zoom = camera_rig.locked_zoom
	_pre_follow_target = camera_rig.follow_target
	_pre_follow_zoom = camera_rig.follow_zoom
	_has_pre_cam = true

	# Per-actor zoom (fallback to intro_zoom)
	var z := actor.possessed_zoom
	if z == Vector2.INF:
		z = intro_zoom

	camera_rig.set_follow(actor, z)

	_follow_target = actor
	_update_region_for_point(actor.global_position)

	# Scripted vs manual
	var sp := actor.get_node_or_null("ScriptedPossession")
	if sp != null and sp.has_method("start"):
		actor.set_controls_enabled(false)
		sp.call("start")

		# Auto-unpossess when the scripted path finishes (no per-animal wiring)
		_clear_scripted_finish_hook()
		if sp.has_signal("finished"):
			_scripted_finish_source = sp
			_scripted_finish_callable = Callable(self, "_on_scripted_possession_finished").bind(actor)
			sp.connect("finished", _scripted_finish_callable)
	else:
		actor.set_controls_enabled(true)

func _unpossess() -> void:
	if possessed_actor == null:
		return

	_clear_scripted_finish_hook()

	var released_actor := possessed_actor
	var release_pos := released_actor.global_position

	released_actor.set_controls_enabled(false)
	possessed_actor = null

	# Move soul to release position before showing it
	soul.global_position = release_pos
	soul.velocity = Vector2.ZERO

	soul.fade_in()
	soul.set_controls_enabled(true)

	# Clear any previous post-follow state by default
	_post_follow_actor = null
	_post_follow_until_msec = 0

	# Ensure bounds/region reflect where the soul reappeared
	_update_region_for_point(release_pos)
	_soul_locked_region = _current_region

	# Per-actor camera return behavior (RESTORED)
	match released_actor.camera_return_mode:
		PossessableActor.CameraReturnMode.RESTORE_PREVIOUS:
			if _has_pre_cam:
				_has_pre_cam = false
				if _pre_cam_mode == CameraRig.Mode.LOCKED_REGION:
					camera_rig.set_locked_region(_pre_locked_focus, _pre_locked_zoom)
				else:
					camera_rig.set_follow(_pre_follow_target, _pre_follow_zoom)
			else:
				# fallback: center region
				if _soul_locked_region != null:
					var rr := camera_rig.get_rect_from_area(_soul_locked_region)
					camera_rig.set_locked_region(rr.position + rr.size * 0.5, intro_zoom)
				else:
					camera_rig.set_follow(soul, intro_zoom)

			_follow_target = soul

		PossessableActor.CameraReturnMode.LOCK_ON_RELEASE_POS:
			_has_pre_cam = false
			_follow_target = soul
			camera_rig.set_locked_region(release_pos, intro_zoom)

		PossessableActor.CameraReturnMode.FOLLOW_ACTOR_BRIEFLY:
			_has_pre_cam = false

			_post_follow_actor = released_actor
			_post_follow_until_msec = Time.get_ticks_msec() + int(released_actor.post_unpossess_follow_seconds * 1000.0)

			var z := released_actor.possessed_zoom
			if z == Vector2.INF:
				z = intro_zoom

			_follow_target = released_actor
			camera_rig.set_follow(released_actor, z)

func _update_region_for_point(p: Vector2) -> void:
	var region := _find_region_for_point(p)
	if region == _current_region:
		return

	_current_region = region
	if _current_region != null:
		camera_rig.set_bounds_area(_current_region)
	else:
		camera_rig.clear_bounds_to_level()

func _find_region_for_point(p: Vector2) -> Area2D:
	if camera_regions == null:
		return null

	for child in camera_regions.get_children():
		var area := child as Area2D
		if area == null:
			continue

		var r := camera_rig.get_rect_from_area(area)
		if r.has_point(p):
			return area

	return null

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

# Called by ScriptedPossession (optional) to trigger the template's LevelManager flow.
func win_level(path: String = "") -> void:
	var p: String = path
	if p == "":
		p = next_level_path
	if p == "":
		push_warning("Level.win_level(): next_level_path is empty.")
		return
	level_won.emit(p)
