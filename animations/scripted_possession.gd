extends Node
class_name ScriptedPossession

@export_category("Scripted Path")
@export var waypoints_root: Node2D            # assign ScriptedPath (can be child of actor)
@export var speed_px_per_sec: float = 120.0

@export_category("Unpossess Rules")
@export var lock_unpossess: bool = true

@export_category("Ping-Pong")
@export var ping_pong: bool = true
@export var flip_visual_on_reverse: bool = true

@export_category("Animation (optional)")
@export var animated_sprite_path: NodePath
@export var animation_player_path: NodePath
@export var default_move_anim: StringName = &""
@export var default_idle_anim: StringName = &""
@export var default_reverse_move_anim: StringName = &"" # NEW

@export_category("On Finish (optional)")
@export var win_level_on_finish: bool = false
@export_file("*.tscn") var win_level_path_override: String = "" # empty = use Level.next_level_path
@export var debug_logs: bool = false

signal finished

var _running: bool = false
var _tween: Tween = null

var _forward: bool = true
var _baked_steps: Array = [] # Array[Dictionary] baked on first run

var _base_flip_h_set: bool = false
var _base_flip_h: bool = false

func _ready() -> void:
	var s := get_node_or_null(animated_sprite_path) as AnimatedSprite2D
	# Ensure default idle is playing before any interaction
	if s != null:
		if default_idle_anim != &"":
			s.play(default_idle_anim)
		else:
			s.play()

func can_unpossess() -> bool:
	return not (_running and lock_unpossess)

func start() -> void:
	if _running:
		return

	var actor := get_parent() as Node2D
	if actor == null:
		finished.emit()
		_try_win_level()
		return

	# Bake once (CRITICAL when waypoints are parented to the moving actor)
	if _baked_steps.is_empty():
		_baked_steps = _collect_steps_baked()

	if _baked_steps.is_empty():
		finished.emit()
		_try_win_level()
		return

	var steps: Array = _baked_steps.duplicate(true)
	if ping_pong and not _forward:
		steps.reverse()

	if flip_visual_on_reverse:
		_apply_facing(_forward)

	_running = true

	if _tween != null and _tween.is_valid():
		_tween.kill()

	_tween = create_tween()
	_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	for step in steps:
		var target_pos: Vector2 = step["pos"]
		var wait_s: float = step["wait"]
		var move_anim: StringName = step["move_anim"]
		var idle_anim: StringName = step["idle_anim"]
		var reverse_move_anim: StringName = step["reverse_move_anim"] # NEW (per-waypoint optional)
		var seg_speed: float = step["speed"]

		# Choose move animation depending on forward/reverse
		var chosen_default_move: StringName = default_move_anim if _forward else (
			default_reverse_move_anim if default_reverse_move_anim != &"" else default_move_anim
		)

		var anim_to_play: StringName
		if _forward:
			anim_to_play = move_anim if move_anim != &"" else chosen_default_move
		else:
			# reverse: prefer per-waypoint reverse anim, else default reverse, else default move
			anim_to_play = reverse_move_anim if reverse_move_anim != &"" else chosen_default_move

		if anim_to_play != &"":
			_tween.tween_callback(Callable(self, "_play_anim").bind(anim_to_play))

		var dist := actor.global_position.distance_to(target_pos)
		var safe_speed: float = max(float(seg_speed), 0.001)
		var duration: float = max(dist / safe_speed, 0.01)
		_tween.tween_property(actor, "global_position", target_pos, duration)

		if wait_s > 0.0:
			var idle_to_play: StringName = idle_anim if idle_anim != &"" else default_idle_anim
			if idle_to_play != &"":
				_tween.tween_callback(Callable(self, "_play_anim").bind(idle_to_play))
			_tween.tween_interval(wait_s)

	_tween.tween_callback(Callable(self, "_end"))

func _collect_steps_baked() -> Array:
	var out: Array = []
	if waypoints_root == null:
		return out

	for c in waypoints_root.get_children():
		var m := c as Marker2D
		if m == null:
			continue

		var wait_s := 0.0
		var move_anim: StringName = &""
		var idle_anim: StringName = &""
		var reverse_move_anim: StringName = &"" # NEW
		var seg_speed := speed_px_per_sec

		if m is ScriptedWaypoint:
			var sw := m as ScriptedWaypoint
			wait_s = sw.wait_seconds
			move_anim = sw.move_anim
			idle_anim = sw.idle_anim
			# Optional field (only works if you add it to ScriptedWaypoint.gd)
			if sw.has_method("get_reverse_move_anim"):
				reverse_move_anim = sw.get_reverse_move_anim()
			elif sw.has_meta("reverse_move_anim"):
				reverse_move_anim = sw.get_meta("reverse_move_anim")
			# speed override
			if sw.speed_override > 0.0:
				seg_speed = sw.speed_override

		out.append({
			"pos": m.global_position,
			"wait": wait_s,
			"move_anim": move_anim,
			"idle_anim": idle_anim,
			"reverse_move_anim": reverse_move_anim, # NEW
			"speed": seg_speed
		})

	return out

func _apply_facing(forward_now: bool) -> void:
	var flip_node: Node = _get_flip_node()
	if flip_node == null:
		return

	if flip_node is Sprite2D:
		var sp := flip_node as Sprite2D
		if not _base_flip_h_set:
			_base_flip_h = sp.flip_h
			_base_flip_h_set = true
		sp.flip_h = _base_flip_h if forward_now else (not _base_flip_h)
	elif flip_node is AnimatedSprite2D:
		var asp := flip_node as AnimatedSprite2D
		if not _base_flip_h_set:
			_base_flip_h = asp.flip_h
			_base_flip_h_set = true
		asp.flip_h = _base_flip_h if forward_now else (not _base_flip_h)

func _get_flip_node() -> Node:
	# 1) Prefer explicit AnimatedSprite2D path if provided
	if animated_sprite_path != NodePath():
		var a := get_node_or_null(animated_sprite_path)
		if a is AnimatedSprite2D:
			return a

	# 2) If parent is your PossessableActor, it has a $Sprite2D
	var actor := get_parent()
	if actor != null:
		var s := actor.get_node_or_null("Sprite2D")
		if s is Sprite2D:
			return s

	return null

func _play_anim(anim_name: StringName) -> void:
	if animated_sprite_path != NodePath():
		var s := get_node_or_null(animated_sprite_path) as AnimatedSprite2D
		if s != null:
			s.play(anim_name)
			return

	if animation_player_path != NodePath():
		var ap := get_node_or_null(animation_player_path) as AnimationPlayer
		if ap != null:
			ap.play(anim_name)
			return

func _end() -> void:
	_running = false

	if ping_pong:
		_forward = not _forward

	finished.emit()
	_try_win_level()

func _log(msg: String) -> void:
	if debug_logs:
		print("[ScriptedPossession] " + msg)

func _try_win_level() -> void:
	if not win_level_on_finish:
		return

	# 1) If an explicit target scene is provided, just load it (works regardless of LevelManager wiring).
	if win_level_path_override != "":
		_log("SceneLoader.load_scene('%s')" % win_level_path_override)
		SceneLoader.load_scene(win_level_path_override)
		return

	# 2) Otherwise, try to delegate to the level (so it can use next_level_path).
	var level: Node = _find_level_node()
	if level == null:
		_log("win_level_on_finish: no override path and could not find level node")
		return

	if level.has_method("win_level"):
		_log("calling level.win_level('') to use level.next_level_path")
		level.call("win_level", "")
		return

	_log("win_level_on_finish: no override path and level has no win_level()")

func _find_level_node() -> Node:
	# If your level root calls add_to_group('level'), this will find it reliably.
	var g: Node = get_tree().get_first_node_in_group("level")
	if g != null:
		return g

	# Otherwise walk up ancestors looking for a node that can win_level or emits level_won.
	var cur: Node = self
	while cur != null:
		if cur.has_method("win_level") or cur.has_signal("level_won"):
			return cur
		cur = cur.get_parent()
	return null
