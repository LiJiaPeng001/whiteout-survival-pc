extends Node
## Launches the phase 1 checks as a child of the root viewport, so the
## checker survives scene changes between the menu and the city.

func _ready() -> void:
	var checker: Node = load("res://tests/phase1_check.tscn").instantiate()
	get_tree().root.add_child.call_deferred(checker)
