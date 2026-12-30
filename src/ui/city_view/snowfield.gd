extends Node2D
## Soft drifting snow over the city map. Visual only.

var _flakes: Array[Dictionary] = []
var _area := Vector2(1600, 900)


func _ready() -> void:
	randomize()
	for i in 70:
		_flakes.append({
			"pos": Vector2(randf() * _area.x, randf() * _area.y),
			"speed": 20.0 + randf() * 40.0,
			"drift": -15.0 + randf() * 30.0,
			"size": 1.5 + randf() * 2.5,
			"alpha": 0.25 + randf() * 0.45,
		})


func _process(delta: float) -> void:
	var blizzard := false
	if GameSession.sim != null:
		blizzard = GameSession.sim.blizzard_remaining > 0.0
	var mult := 2.4 if blizzard else 1.0
	for flake in _flakes:
		flake.pos.y += float(flake.speed) * delta * mult
		flake.pos.x += float(flake.drift) * delta * mult
		if flake.pos.y > _area.y:
			flake.pos.y = -4.0
			flake.pos.x = randf() * _area.x
		if flake.pos.x < -10.0:
			flake.pos.x = _area.x + 4.0
		elif flake.pos.x > _area.x + 10.0:
			flake.pos.x = -4.0
	queue_redraw()


func _draw() -> void:
	for flake in _flakes:
		draw_circle(flake.pos, float(flake.size), Color(1, 1, 1, float(flake.alpha)))
