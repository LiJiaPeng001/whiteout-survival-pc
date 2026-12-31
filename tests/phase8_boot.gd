extends Node
## Keeps the phase 8 checker alive across scene changes.

func _ready() -> void:
	var checker: Node = load("res://tests/phase8_check.tscn").instantiate()
	get_tree().root.add_child.call_deferred(checker)
