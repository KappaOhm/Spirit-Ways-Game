extends Node
class_name ScriptedPossession

@export_category("Scripted Path")
@export var waypoints_root: Node2D            # assign ScriptedPath
@export var speed_px_per_sec: float = 120.0

@export_category("Unpossess Rules")
@export var lock_unpossess: bool = true

@export_category("Animation (optional)")
@export var animated_sprite_path: NodePath
@export var animation_player_path: NodePath
@export var default_move_anim: StringName = &""
@export var default_idle_anim: StringName = &""

signal finished

var _running: bool = false
var _tween: Tween = null

func can_unpossess() -> bool:
	return not (_running and lock_unpossess)

func start() -> void:
	if _running:
		return

	var actor := get_parent() as Node2D
	if actor == null:
		finished.emit()
		return

	var steps := _collect_steps()
	if steps.is_empty():
		finished.emit()
		return

	_running = true

	if _tween != null and _tween.is_valid():
		_tween.kill()

	_tween = create_tween()
	_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	for s in steps:
		var target_pos: Vector2 = s["pos"]
		var wait_s: float = s["wait"]
		var move_anim: StringName = s["move_anim"]
		var idle_anim: StringName = s["idle_anim"]
		var seg_speed: float = s["speed"]

		var anim_to_play := move_anim if move_anim != &"" else default_move_anim
		if anim_to_play != &"":
			_tween.tween_callback(Callable(self, "_play_anim").bind(anim_to_play))

		var dist := actor.global_position.distance_to(target_pos)
		var safe_speed: float = max(float(seg_speed), 0.001)
		var duration: float = max(dist / safe_speed, 0.01)
		_tween.tween_property(actor, "global_position", target_pos, duration)

		if wait_s > 0.0:
			var idle_to_play := idle_anim if idle_anim != &"" else default_idle_anim
			if idle_to_play != &"":
				_tween.tween_callback(Callable(self, "_play_anim").bind(idle_to_play))
			_tween.tween_interval(wait_s)

	_tween.tween_callback(Callable(self, "_end"))

func _collect_steps() -> Array:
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
		var seg_speed := speed_px_per_sec

		if m is ScriptedWaypoint:
			var sw := m as ScriptedWaypoint
			wait_s = sw.wait_seconds
			move_anim = sw.move_anim
			idle_anim = sw.idle_anim
			if sw.speed_override > 0.0:
				seg_speed = sw.speed_override

		out.append({
			"pos": m.global_position,
			"wait": wait_s,
			"move_anim": move_anim,
			"idle_anim": idle_anim,
			"speed": seg_speed
		})

	return out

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
	finished.emit()
