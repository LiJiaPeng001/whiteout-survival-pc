extends Node
## Keeps the town-pass capture runner alive across scene changes.

func _ready() -> void:
	var runner: Node = load("res://tests/town_pass_capture.tscn").instantiate()
	get_tree().root.add_child.call_deferred(runner)
