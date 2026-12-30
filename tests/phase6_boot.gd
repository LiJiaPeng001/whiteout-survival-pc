extends Node
## Keeps the phase 6 checker alive across scene changes.

func _ready() -> void:
	var checker: Node = load("res://tests/phase6_check.tscn").instantiate()
	get_tree().root.add_child.call_deferred(checker)
