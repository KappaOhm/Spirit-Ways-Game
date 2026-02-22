extends Marker2D
class_name ScriptedWaypoint

@export_category("Scripted Waypoint")
@export var wait_seconds: float = 0.0
@export var move_anim: StringName = &""
@export var idle_anim: StringName = &""
@export var reverse_anim: StringName = &""
@export var speed_override: float = -1.0

func get_reverse_move_anim() -> StringName:
	return reverse_anim
