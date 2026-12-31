extends Node
## Unified simulation clock.
##
## All gameplay systems read simulation time from here instead of using
## real time directly, so pause and speed controls affect everything.

signal time_advanced(sim_seconds: float, delta_sim: float, delta_real: float)
signal pause_changed(paused: bool)
signal speed_changed(speed: float)
signal day_changed(day: int)

## Selectable speed multipliers.
const SPEEDS: Array[float] = [1.0, 2.0, 4.0]
## Real seconds that make up one in-game day at 1x speed. Provisional value.
const SECONDS_PER_DAY := 480.0

## Total simulated seconds since the game started.
var sim_seconds: float = 0.0
var paused: bool = false
var speed: float = 1.0
## The clock only advances while a game session is active.
var running: bool = false

var _last_day: int = 1


func _process(delta: float) -> void:
	advance(delta)


## Advances the clock by a real-time delta. Public so tests can drive it.
func advance(delta: float) -> void:
	if not running or paused or delta <= 0.0:
		return
	var delta_sim := delta * speed
	sim_seconds += delta_sim
	time_advanced.emit(sim_seconds, delta_sim, delta)
	var day := get_day()
	if day != _last_day:
		_last_day = day
		day_changed.emit(day)


func start() -> void:
	running = true


func stop() -> void:
	running = false


func reset() -> void:
	sim_seconds = 0.0
	paused = false
	speed = 1.0
	_last_day = 1
	pause_changed.emit(paused)
	speed_changed.emit(speed)


func set_paused(value: bool) -> void:
	if paused == value:
		return
	paused = value
	pause_changed.emit(paused)


func toggle_pause() -> void:
	set_paused(not paused)


func set_speed(value: float) -> void:
	if value <= 0.0 or is_equal_approx(value, speed):
		return
	speed = value
	speed_changed.emit(speed)


func cycle_speed() -> void:
	var idx := SPEEDS.find(speed)
	idx = (idx + 1) % SPEEDS.size()
	set_speed(SPEEDS[idx])


func get_day() -> int:
	return int(sim_seconds / SECONDS_PER_DAY) + 1


## Fraction of the current day that has passed, 0.0 to 1.0.
func get_day_progress() -> float:
	return fmod(sim_seconds, SECONDS_PER_DAY) / SECONDS_PER_DAY


func get_hour() -> int:
	return int(get_day_progress() * 24.0) % 24


func get_minute() -> int:
	return int(get_day_progress() * 24.0 * 60.0) % 60


func get_time_text() -> String:
	return "%02d:%02d" % [get_hour(), get_minute()]


func to_dict() -> Dictionary:
	return {
		"sim_seconds": sim_seconds,
		"paused": paused,
		"speed": speed,
	}


func from_dict(data: Dictionary) -> void:
	sim_seconds = maxf(0.0, float(data.get("sim_seconds", 0.0)))
	paused = bool(data.get("paused", false))
	var loaded_speed := float(data.get("speed", 1.0))
	speed = loaded_speed if loaded_speed > 0.0 else 1.0
	_last_day = get_day()
