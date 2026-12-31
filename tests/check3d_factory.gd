extends SceneTree
func _init() -> void:
	call_deferred("_go")
func _go() -> void:
	print("factory class ", BuildingFactory3D)
	var n := BuildingFactory3D.build("hearth", "暖核", Vector2(2, 2))
	print("hearth children ", n.get_child_count())
	var k := BuildingFactory3D.build("kitchen", "炊房", Vector2(2, 1))
	print("kitchen children ", k.get_child_count())
	var l := BuildingFactory3D.build("lumber_camp", "伐木场", Vector2(2, 2))
	print("lumber children ", l.get_child_count())
	var tree_ok := ResourceLoader.exists("res://assets/kenney/nature/tree_pineDefaultA.glb")
	print("tree exists ", tree_ok)
	print("CHECK3D_OK")
	quit(0)
