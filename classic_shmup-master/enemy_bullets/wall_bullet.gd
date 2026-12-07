# wall_bullet.gd
# The hive enemy's "wall" projectile (see enemies/hive_solo.gd): a wide, thin
# bar that travels broadside-first, rotated so its long edge is always
# perpendicular to its direction of travel. Drawn as a row of overlapping
# honey globs (the same glob shape as enemy_bullets/honey_glob.gd), slightly
# different sizes and gently wobbling, so it reads as a wall of honey rather
# than a flat bar. Tune the look with the HONEY_* constants below; swap in
# real art later by adding a Sprite2D named "Wall" to wall_bullet.tscn.
#
# Walls BLOCK player bullets: any player bullet that touches a wall is
# destroyed, while the wall itself is untouched and keeps travelling (see
# handle_player_bullet_collision below). This ignores the global
# Bullet.bullet_vs_bullet_collision_enabled switch on purpose - walls always
# block. Bubbles aren't in the "player_bullet" group, so they're unaffected.
extends EnemyBullet
class_name WallBullet

const WALL_SIZE := Vector2(24.0, 5.0)   # keep in sync with the collision shape in wall_bullet.tscn
const HoneyGlob := preload("res://enemy_bullets/honey_glob.gd")

# --- Honey wall look ---
const HONEY_GLOB_COUNT := 5          # globs across the wall
const HONEY_GLOB_RADIUS := 3.2       # middle globs; the two end globs are smaller
const HONEY_END_GLOB_RADIUS := 2.6   # rounds off the ends
const HONEY_SIZE_JITTER := 0.25      # random +/- on each glob's radius
const HONEY_OFFSET_JITTER := 0.6     # random +/- px each glob sits off the center line
const HONEY_SHINE_COLOR := Color(1.0, 0.82, 0.4, 0.9)   # small highlight on each glob
const HONEY_WOBBLE_AMOUNT := 0.08    # how much each glob swells/shrinks (0 = static)
const HONEY_WOBBLE_SPEED := 6.0      # radians/sec


func _ready():
	speed = 60.0
	damage = 1
	max_distance = 500.0
	pierce_count = 0
	homing_enabled = false
	bounce_count = 0

	add_to_group("enemy_bullet")
	_build_wall_shape()


func custom_start():
	# Art is wide along x; rotate so that width sits across the direction of travel.
	rotation = direction.angle() - Vector2.DOWN.angle()


func custom_process(delta: float):
	if HONEY_WOBBLE_AMOUNT <= 0.0:
		return
	_wobble_time += delta
	for i in _globs.size():
		var g: Node2D = _globs[i]
		g.scale = Vector2.ONE * (1.0 + sin(_wobble_time * HONEY_WOBBLE_SPEED + _glob_phases[i]) * HONEY_WOBBLE_AMOUNT)


func handle_player_bullet_collision(area: Area2D):
	# Wall survives; the player's bullet is absorbed.
	if is_queued_for_deletion() or area.is_queued_for_deletion():
		return
	area.queue_free()


var _globs: Array[Node2D] = []
var _glob_phases: Array[float] = []
var _wobble_time := 0.0


func _build_wall_shape() -> void:
	if has_node("Wall"):
		return
	var wall := Node2D.new()
	wall.name = "Wall"
	add_child(wall)
	# Globs evenly spaced so the outer edges of the end globs meet the
	# collision shape's ends (WALL_SIZE.x wide).
	var span: float = WALL_SIZE.x - HONEY_END_GLOB_RADIUS * 2.0
	for i in HONEY_GLOB_COUNT:
		var t: float = float(i) / float(max(HONEY_GLOB_COUNT - 1, 1))
		var is_end: bool = i == 0 or i == HONEY_GLOB_COUNT - 1
		var radius: float = (HONEY_END_GLOB_RADIUS if is_end else HONEY_GLOB_RADIUS) \
			+ randf_range(-HONEY_SIZE_JITTER, HONEY_SIZE_JITTER)
		var glob_root := Node2D.new()
		glob_root.position = Vector2(
			-span / 2.0 + span * t,
			0.0 if is_end else randf_range(-HONEY_OFFSET_JITTER, HONEY_OFFSET_JITTER))
		glob_root.add_child(HoneyGlob.make_glob(radius))
		var shine := HoneyGlob.make_glob(radius * 0.35, HONEY_SHINE_COLOR, 6)
		shine.position = Vector2(-radius * 0.35, -radius * 0.35)
		glob_root.add_child(shine)
		wall.add_child(glob_root)
		_globs.append(glob_root)
		_glob_phases.append(randf() * TAU)
