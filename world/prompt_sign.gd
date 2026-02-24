@tool
extends Area2D
class_name PromptSign

@export_category("Prompt")
@export_multiline var prompt_text: String = "Hello" :
	set(value):
		prompt_text = value
		_apply_text()

# IMPORTANT: default false so the sign is visible when you just run the scene.
@export var show_only_when_player_in_range: bool = false :
	set(value):
		show_only_when_player_in_range = value
		_apply_visibility()

@export var dismiss_on_click: bool = true
@export var dismiss_on_interact_action: bool = false
@export var interact_action: StringName = &"ui_accept"

@onready var _panel: PanelContainer = $PanelContainer
@onready var _label: Label = $PanelContainer/MarginContainer/Label

var _player_in_range := false
var _dismissed := false

func _ready() -> void:
	monitoring = true
	monitorable = true

	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)
	if not body_exited.is_connected(_on_body_exited):
		body_exited.connect(_on_body_exited)

	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	if not _panel.gui_input.is_connected(_on_panel_gui_input):
		_panel.gui_input.connect(_on_panel_gui_input)

	_apply_text()
	_apply_visibility()

func _apply_text() -> void:
	if not is_node_ready():
		return
	_label.text = prompt_text

func _apply_visibility() -> void:
	if not is_node_ready():
		return

	# In editor, keep it visible so you can work with it.
	if Engine.is_editor_hint():
		_panel.visible = true
		return

	if show_only_when_player_in_range:
		_panel.visible = _player_in_range
	else:
		_panel.visible = true

func _unhandled_input(event: InputEvent) -> void:
	if _dismissed:
		return
	if dismiss_on_interact_action and _player_in_range and event.is_action_pressed(interact_action):
		dismiss()

func _on_panel_gui_input(event: InputEvent) -> void:
	if _dismissed:
		return
	if not dismiss_on_click:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		# If range-only, only allow dismiss while in range.
		if (not show_only_when_player_in_range) or _player_in_range:
			dismiss()

func _on_body_entered(body: Node) -> void:
	if _dismissed:
		return
	if body.is_in_group("player"):
		_player_in_range = true
		_apply_visibility()

func _on_body_exited(body: Node) -> void:
	if _dismissed:
		return
	if body.is_in_group("player"):
		_player_in_range = false
		_apply_visibility()

func dismiss() -> void:
	_dismissed = true
	queue_free()
