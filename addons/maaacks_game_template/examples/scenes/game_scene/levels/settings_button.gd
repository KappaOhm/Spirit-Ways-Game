extends Button

func _ready() -> void:
	pressed.connect(_on_pressed)

func _on_pressed() -> void:
	Input.action_press("ui_cancel")
	Input.action_release("ui_cancel")
