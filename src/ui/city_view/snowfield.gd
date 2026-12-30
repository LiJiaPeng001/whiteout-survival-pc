extends Node2D
## Drifting snow over the city map. Visual only.
## Clear weather uses light flakes; blizzards add dense, wind-driven streaks.

const CLEAR_FLAKES := 70
const BLIZZARD_FLAKES := 420

var _flakes: Array[Dictionary] = []
var _area := Vector2(1600, 900)


func _ready() -> void:
	randomize()
	_area = get_viewport_rect().size
	for i in BLIZZARD_FLAKES:
		_flakes.append({
			"pos": Vector2(randf() * _area.x, randf() * _area.y),
			"speed": 20.0 + randf() * 40.0,
			"drift": -15.0 + randf() * 30.0,
			"size": 1.5 + randf() * 2.5,
			"alpha": 0.25 + randf() * 0.45,
		})


func _is_blizzard() -> bool:
	return GameSession.sim != null and GameSession.sim.blizzard_remaining > 0.0


func _process(delta: float) -> void:
	_area = get_viewport_rect().size
	var blizzard := _is_blizzard()
	var count := BLIZZARD_FLAKES if blizzard else CLEAR_FLAKES
	for i in count:
		var flake := _flakes[i]
		var pos: Vector2 = flake["pos"]
		if blizzard:
			var strength := 2.5 + float(flake["size"]) * 0.65
			pos += Vector2(-105.0, 62.0) * strength * delta
		else:
			pos += Vector2(float(flake["drift"]), float(flake["speed"])) * delta
		if pos.y > _area.y + 20.0:
			pos.y = -20.0
			pos.x = randf() * (_area.x + 200.0)
		if pos.x < -20.0:
			pos.x = _area.x + 20.0
			pos.y = randf() * _area.y
		elif pos.x > _area.x + 220.0:
			pos.x = 0.0
		flake["pos"] = pos
	queue_redraw()


func _draw() -> void:
	var blizzard := _is_blizzard()
	var count := BLIZZARD_FLAKES if blizzard else CLEAR_FLAKES
	var night := GameSession.sim != null and GameSession.sim.is_night()
	for i in count:
		var flake := _flakes[i]
		var pos: Vector2 = flake["pos"]
		var flake_size := float(flake["size"])
		if blizzard:
			var alpha := 0.55 + float(flake["alpha"]) * 0.6
			var length := 10.0 + flake_size * 7.0
			var tail := pos + Vector2(1.0, -0.59).normalized() * length
			draw_line(tail, pos, Color(0.94, 0.98, 1.0, alpha), 1.5 + flake_size * 0.45, true)
			draw_circle(pos, flake_size * 0.75, Color(1, 1, 1, alpha))
		else:
			var color := Color(0.85, 0.91, 1.0, float(flake["alpha"])) if night else Color(1, 1, 1, float(flake["alpha"]))
			draw_circle(pos, flake_size, color)
