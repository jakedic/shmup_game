extends AnimatedSprite2D
class_name HiveSprite

## The hive enemy's animated sprite (enemies/anim/hive_frames.tres).
##
## The art is split into four layers: this node draws the hive body ("body"),
## and its three children Ring1/Ring2/Ring3 draw the propulsion rings out the
## back, Ring1 being the one closest to the hive. The three rings play their
## own short loop together (a pulse runs Ring1 -> Ring2 -> Ring3, so one ring
## is always the big one), and the body plays forward-then-back on its own so
## its loop never jumps. Speed for all four is in hive_frames.tres.
##
## The rings push the hive forward and are made one at a time, so they switch
## on and off in order, always starting nearest the hive:
##   - stopping: rings stop being made - Ring1 goes away, then Ring2, then Ring3.
##   - starting: Ring1 appears, then Ring2, then Ring3.
## Once all three are gone the body animation pauses too.
##
## Driven by HiveEnemy.set_engine_on() (called by enemies/hive_solo.gd and
## enemies/hive_squad.gd when they stop to hold/shake and start moving again).

## Seconds between one ring switching on/off and the next.
@export var ring_step_time: float = 0.1

@onready var _rings: Array[AnimatedSprite2D] = [$Ring1, $Ring2, $Ring3]

var _engine_on: bool = true
var _step_timer: float = 0.0


func _ready() -> void:
	play(&"body")
	# Start all three rings together so they stay on the same frame.
	for i in _rings.size():
		_rings[i].visible = true
		_rings[i].play(StringName("ring%d" % (i + 1)))


func set_engine_on(on: bool) -> void:
	if on == _engine_on:
		return
	_engine_on = on
	_step_timer = 0.0   # the ring nearest the hive changes right away
	if on and not is_playing():
		play(&"body")


func _process(delta: float) -> void:
	# Next ring to change: the closest one that isn't in the wanted state yet.
	var next: AnimatedSprite2D = null
	for r in _rings:
		if r.visible != _engine_on:
			next = r
			break
	if next == null:
		return
	_step_timer -= delta
	if _step_timer > 0.0:
		return
	_step_timer = ring_step_time
	next.visible = _engine_on
	if not _engine_on and not _rings.any(func(r): return r.visible):
		pause()   # last ring gone - hold the body still
