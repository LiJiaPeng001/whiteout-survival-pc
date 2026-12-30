extends Node
func _ready() -> void:
	var runner: Node = load("res://tests/phase5_visual.tscn").instantiate()
	get_tree().root.add_child.call_deferred(runner)
