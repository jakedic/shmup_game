# flower2_roots.gd
#
# Flower enemy 2's burst (enemies/enemy_flower_2.gd): green roots shoot out
# in a circle from where the flower was, hang there for a moment, then
# shrink back and fade. Drawn with simple shapes (tapered lines, small
# side shoots and round tips) - no art yet.
#
# Hurts the player once if they're within reach while the roots are out.
# Built entirely in code - add it with Flower2Roots.new() and set position.
extends Area2D

# ----- Look -----
const ROOT_COUNT := 10
const ROOT_LENGTH := 66.24         # px from the center at full reach (46, then +20% twice)
const ROOT_SEGMENTS := 4           # kinks along each root
const ROOT_KINK_DEG := 22.0        # how much each segment can bend
const ROOT_WIDTH := 4.6            # at the base; tapers toward the tip (3.2, then +20% twice)
const ROOT_COLOR := Color(0.25, 0.7, 0.2, 1.0)        # green
const ROOT_DARK := Color(0.08, 0.32, 0.06, 1.0)       # darker green outline
const ROOT_TIP := Color(0.55, 0.9, 0.35, 1.0)         # light green tips
const SHOOTS_PER_ROOT := 2         # little side shoots off each root
const CORE_RADIUS := 7.2           # green knot in the middle (5, then +20% twice)

# ----- Timing -----
const GROW_TIME := 0.15            # seconds to shoot out to full length
const HOLD_TIME := 0.6             # seconds at full length
const SHRINK_TIME := 0.35          # seconds to pull back in and fade

# ----- Damage -----
const DAMAGE := 3
const HIT_REACH := 0.85            # hitbox radius as a fraction of the roots' current length

var _t := 0.0
var _hit_done := false
var _shape := CircleShape2D.new()
var _roots: Array = []   # per root: Array of points (at full length), plus side shoots


func _ready() -> void:
	collision_layer = 3
	collision_mask = 3
	z_index = 2
	monitorable = false
	_shape.radius = 1.0
	var col := CollisionShape2D.new()
	col.shape = _shape
	add_child(col)
	_build_roots()


func _build_roots() -> void:
	var start_angle := randf() * TAU
	for i in ROOT_COUNT:
		var angle := start_angle + TAU * i / ROOT_COUNT + randf_range(-0.15, 0.15)
		var length := ROOT_LENGTH * randf_range(0.8, 1.0)
		var pts := PackedVector2Array([Vector2.ZERO])
		var dir := Vector2.RIGHT.rotated(angle)
		var p := Vector2.ZERO
		for s in ROOT_SEGMENTS:
			dir = dir.rotated(deg_to_rad(randf_range(-ROOT_KINK_DEG, ROOT_KINK_DEG)))
			p += dir * length / ROOT_SEGMENTS
			pts.append(p)
		var shoots: Array = []
		for k in SHOOTS_PER_ROOT:
			var seg := randi_range(1, ROOT_SEGMENTS - 1)
			var side := 1.0 if randf() < 0.5 else -1.0
			var from: Vector2 = pts[seg]
			var sdir: Vector2 = (pts[seg + 1] - pts[seg]).normalized().rotated(side * deg_to_rad(randf_range(35.0, 60.0)))
			shoots.append([seg, from, from + sdir * length * randf_range(0.18, 0.3)])
		_roots.append([pts, shoots])


## 0..1 - how far out the roots are right now.
func _reach() -> float:
	if _t < GROW_TIME:
		var k := _t / GROW_TIME
		return 1.0 - (1.0 - k) * (1.0 - k)   # fast out, easing in at the end
	if _t < GROW_TIME + HOLD_TIME:
		return 1.0
	var k := (_t - GROW_TIME - HOLD_TIME) / SHRINK_TIME
	return clampf(1.0 - k, 0.0, 1.0)


func _alpha() -> float:
	if _t < GROW_TIME + HOLD_TIME:
		return 1.0
	return clampf(1.0 - (_t - GROW_TIME - HOLD_TIME) / SHRINK_TIME, 0.0, 1.0)


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()
	if _t >= GROW_TIME + HOLD_TIME + SHRINK_TIME:
		queue_free()
		return
	var active := _t < GROW_TIME + HOLD_TIME
	_shape.radius = maxf(ROOT_LENGTH * _reach() * HIT_REACH, 1.0)
	if active and not _hit_done:
		for area in get_overlapping_areas():
			if area.name == "Player" and area.has_method("take_damage"):
				area.take_damage(DAMAGE, self)
				_hit_done = true
				break


func _draw() -> void:
	var reach := _reach()
	var a := _alpha()
	if reach <= 0.0:
		return
	var dark := Color(ROOT_DARK, a)
	var green := Color(ROOT_COLOR, a)
	var tip := Color(ROOT_TIP, a)
	for r in _roots:
		var pts: PackedVector2Array = r[0]
		var n := pts.size() - 1
		# Each segment, scaled by reach, tapering toward the tip.
		for s in n:
			var w := lerpf(ROOT_WIDTH, ROOT_WIDTH * 0.35, float(s) / n)
			var p0: Vector2 = pts[s] * reach
			var p1: Vector2 = pts[s + 1] * reach
			draw_line(p0, p1, dark, w + 1.5)
			draw_circle(p0, (w + 1.5) * 0.5, dark)
		for s in n:
			var w := lerpf(ROOT_WIDTH, ROOT_WIDTH * 0.35, float(s) / n)
			var p0: Vector2 = pts[s] * reach
			var p1: Vector2 = pts[s + 1] * reach
			draw_line(p0, p1, green, w)
			draw_circle(p0, w * 0.5, green)
		for sh in r[1]:
			var from: Vector2 = sh[1] * reach
			var to: Vector2 = sh[2] * reach
			draw_line(from, to, dark, 2.2)
			draw_line(from, to, green, 1.2)
		draw_circle(pts[n] * reach, 1.6, tip)
	draw_circle(Vector2.ZERO, CORE_RADIUS * reach + 1.0, dark)
	draw_circle(Vector2.ZERO, CORE_RADIUS * reach, green)
