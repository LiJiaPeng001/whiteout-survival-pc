extends Node
## Keeps the phase 3 visual runner alive across scene changes.

func _ready() -> void:
	var runner: Node = load("res://tests/phase3_visual.tscn").instantiate()
	get_tree().root.add_child.call_deferred(runner)
