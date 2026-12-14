# bee2_reticle.gd
#
# The aiming reticle bee enemy 2 (enemies/enemy_bee_2.gd) puts on the player
# while it charges a shot. Drawn in code - no art yet. While tracking it
# slowly spins; once lock() is called it stops, tightens and blinks so the
# player can tell the shot is about to go.
extends Node2D

const COLOR := Color(1.0, 0.15, 0.1, 0.9)        # red
const LOCK_COLOR := Color(1.0, 0.9, 0.2, 1.0)    # flashes to yellow once locked
const RADIUS := 8.0
const LOCK_RADIUS := 6.0
const TICK := 4.0            # length of the four crosshair ticks
const SPIN_SPEED := 2.5      # rad/s while tracking
const BLINK_INTERVAL := 0.08

var _locked := false
var _blink := 0.0
var _blink_on := true


func _ready() -> void:
	z_index = 50   # above enemies and bullets


func lock() -> void:
	_locked = true
	rotation = 0.0
	queue_redraw()


func _process(delta: float) -> void:
	if _locked:
		_blink += delta
		if _blink >= BLINK_INTERVAL:
			_blink = 0.0
			_blink_on = not _blink_on
			queue_redraw()
	else:
		rotation += SPIN_SPEED * delta


func _draw() -> void:
	var r := LOCK_RADIUS if _locked else RADIUS
	var c := (LOCK_COLOR if _blink_on else COLOR) if _locked else COLOR
	draw_arc(Vector2.ZERO, r, 0.0, TAU, 24, c, 1.0)
	for i in 4:
		var d := Vector2.RIGHT.rotated(i * PI * 0.5)
		draw_line(d * (r - 2.0), d * (r + TICK), c, 1.0)
	draw_circle(Vector2.ZERO, 1.0, c)
