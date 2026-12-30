extends Control
## Forwards _draw to a Callable set by WorldMapView.

var drawer: Callable = Callable()


func _draw() -> void:
	if drawer.is_valid():
		drawer.call()
