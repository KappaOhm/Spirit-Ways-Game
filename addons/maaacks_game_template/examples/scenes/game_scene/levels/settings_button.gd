extends Button

func _ready() -> void:
	pressed.connect(_on_pressed)

func _on_pressed() -> void:
	var ev := InputEventAction.new()
	ev.action = "ui_cancel"
	ev.pressed = true
	Input.parse_input_event(ev)

	ev = InputEventAction.new()
	ev.action = "ui_cancel"
	ev.pressed = false
	Input.parse_input_event(ev)
