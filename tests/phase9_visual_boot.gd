extends Node
## Keeps the phase 9 visual runner alive across scene changes.

func _ready() -> void:
	var runner: Node = load("res://tests/phase9_visual.tscn").instantiate()
	get_tree().root.add_child.call_deferred(runner)
