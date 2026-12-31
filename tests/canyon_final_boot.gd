extends Node
func _ready() -> void:
	var runner: Node = load("res://tests/canyon_final.tscn").instantiate()
	get_tree().root.add_child.call_deferred(runner)
