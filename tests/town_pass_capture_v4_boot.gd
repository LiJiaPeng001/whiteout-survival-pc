extends Node
func _ready() -> void:
	var runner: Node = load("res://tests/town_pass_capture_v4.tscn").instantiate()
	get_tree().root.add_child.call_deferred(runner)
