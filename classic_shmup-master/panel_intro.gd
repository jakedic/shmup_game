# panel_intro.gd
#
# The missions' entrance, shared by mission_panel.gd (level missions) and
# tutorial_panel.gd (tutorial missions): the box shows big in the middle of the
# play area with the game dimmed behind it, holds there, then shrinks and moves to
# its normal spot in the right side panel. The game is paused the whole time - see
# BaseLevel._pause_for_intro().
#
# Shoot / start skips the rest of the hold.
extends RefCounted

signal finished

const MenuKeys := preload("res://menu_keys.gd")

const MOVE_TIME := 0.6       # seconds to travel to the normal spot
const FADE_TIME := 0.25      # seconds to fade in
const SKIP_AFTER := 0.4      # seconds before a press can skip (so one still held from before doesn't)
const MAX_SCALE := 2.0       # most it's blown up in the middle...
const MARGIN := 10.0         # ...without getting closer to the play area's edges than this (px)
const DIM := 0.6             # how dark the game gets behind it

var active := false
var _t := 0.0
var _hold := 0.0


func start(hold: float) -> void:
	active = true
	_t = 0.0
	_hold = hold


## Done (also when the scene changes in the middle of it).
func stop() -> void:
	if active:
		active = false
		finished.emit()


func update(delta: float) -> void:
	if not active:
		return
	_t += delta
	if _t >= _hold + MOVE_TIME:
		stop()


## True if the press was used to skip.
func skip(event: InputEvent) -> bool:
	if not active or _t < SKIP_AFTER or _t >= _hold or not MenuKeys.is_confirm(event):
		return false
	_t = _hold
	return true


## 0 = in the middle, 1 = in its normal spot.
func _travel() -> float:
	return smoothstep(0.0, 1.0, (_t - _hold) / MOVE_TIME) if active else 1.0


## Puts `panel` where it should be right now. `spot` = its normal position.
func place(panel: Control, spot: Vector2, play_area: Rect2) -> void:
	if not active:
		panel.scale = Vector2.ONE
		panel.position = spot
		return
	var room := play_area.size - Vector2.ONE * MARGIN * 2.0
	var big: float = minf(minf(room.x / maxf(panel.size.x, 1.0), room.y / maxf(panel.size.y, 1.0)), MAX_SCALE)
	var middle := play_area.get_center() - panel.size * big * 0.5
	var k := _travel()
	panel.scale = Vector2.ONE * lerpf(big, 1.0, k)
	panel.position = middle.lerp(spot, k)
	panel.modulate.a = clampf(_t / FADE_TIME, 0.0, 1.0)


## Call from the panel's _draw(): darkens the play area behind it.
func draw_dim(canvas: CanvasItem, play_area: Rect2) -> void:
	if active:
		canvas.draw_rect(play_area, Color(0, 0, 0, DIM * clampf(_t / FADE_TIME, 0.0, 1.0) * (1.0 - _travel())), true)
