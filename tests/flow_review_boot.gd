extends Node
## Keeps the flow review runner alive across scene changes.

func _ready() -> void:
	var runner: Node = load("res://tests/flow_review.tscn").instantiate()
	get_tree().root.add_child.call_deferred(runner)
