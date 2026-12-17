# hive2_swarm.gd
#
# Hive enemy 2's attack (enemies/enemy_hive_2.gd): a ring of flies, drawn
# like the Attracting Flys power-up's flies (status_effects/sticky_status.gd -
# tiny black dots buzzing around), only many more of them filling a whole
# disc around the hive - each fly orbits at its own distance from the center,
# so the circle is swarming all the way through, not just a ring.
#
#   GATHER - follow(hive): the flies spread out from the hive into a circle
#            and buzz around it, following it as it jitters.
#   LAUNCH - launch(dir): the whole circle flies off in `dir` at SPEED (slow,
#            but faster than the hive creeps) until it leaves the screen.
#   disperse() - the hive died first: the flies scatter and fade, harmless.
#
# Touching the swarm (either phase) hurts the player, but the swarm keeps
# going - it isn't used up. Staying inside it hurts again every REHIT_TIME. Player bullets pass straight through it.
# Built entirely in code (no .tscn) - add it with Hive2Swarm.new().
extends EnemyBullet

# ----- Look -----
const FLY_COUNT := 135          # spread over the whole disc (60 at the old 30px size - same density)
const FLY_COLOR := Color(0.05, 0.05, 0.05, 1.0)        # same near-black as Attracting Flys
const FLY_GLOW := Color(1.0, 0.85, 0.45, 0.45)         # faint halo so they read on a dark background
const FLY_RADIUS := 0.9
const RING_RADIUS := 45.0      # px - the swarm's outer edge, from the hive's center
const RING_WOBBLE := 6.0       # px each fly drifts in and out from its own orbit
const SPREAD_TIME := 0.3       # seconds for the flies to spread out into the ring
const ORBIT_SPEED_MIN := 2.5   # rad/s around the ring
const ORBIT_SPEED_MAX := 4.0

# ----- Attack -----
const SPEED := 70.0            # px/s once launched (the hive creeps at 40)
const DAMAGE := 1              # same as one of the normal hive's walls
const HIT_RADIUS := 42.0       # touching anywhere in the circle counts
const DISPERSE_TIME := 0.4
const REHIT_TIME := 1.0        # seconds between hits while the player stays inside

enum Phase { GATHER, LAUNCH, DISPERSE }

var _phase: int = Phase.GATHER
var _hive: Node2D = null
var _t := 0.0
var _spread := 0.0
var _fade := 1.0
var _flies: Array[Vector4] = []   # per fly: angle, orbit speed, wobble phase, wobble speed
var _orbits: Array[float] = []    # per fly: its distance from the center (0 - RING_RADIUS)
var _rehit := 0.0


func _ready():
	speed = 0.0
	damage = DAMAGE
	max_distance = 1000.0
	pierce_count = 0
	collision_layer = 3
	collision_mask = 3
	add_to_group("enemy_bullet")
	z_index = 3
	var shape := CircleShape2D.new()
	shape.radius = HIT_RADIUS
	var col := CollisionShape2D.new()
	col.shape = shape
	add_child(col)
	area_entered.connect(_on_area_entered)
	for i in FLY_COUNT:
		# sqrt spreads them evenly over the disc instead of bunching in the middle
		_orbits.append(sqrt(randf_range(0.02, 1.0)) * RING_RADIUS)
		_flies.append(Vector4(TAU * i / FLY_COUNT + randf_range(-0.2, 0.2),
			randf_range(ORBIT_SPEED_MIN, ORBIT_SPEED_MAX) * (1.0 if randf() < 0.75 else -1.0),
			randf() * TAU, randf_range(5.0, 9.0)))


## Start circling `hive` (call right after adding it to the tree).
func follow(hive: Node2D) -> void:
	_hive = hive
	_phase = Phase.GATHER
	global_position = hive.global_position


## Fly off in `dir` at SPEED.
func launch(dir: Vector2) -> void:
	if _phase == Phase.DISPERSE:
		return
	_phase = Phase.LAUNCH
	_hive = null
	spawn_position = global_position
	distance_traveled = 0.0
	set_direction(dir if dir != Vector2.ZERO else Vector2.DOWN)
	set_speed(SPEED)


## The hive is gone before launch - scatter harmlessly.
func disperse() -> void:
	_phase = Phase.DISPERSE
	_hive = null
	set_deferred("monitoring", false)
	set_deferred("monitorable", false)


func _process(delta: float) -> void:
	_t += delta
	if _phase != Phase.DISPERSE:
		_rehit -= delta
		if _rehit <= 0.0:
			for area in get_overlapping_areas():
				if area.name == "Player":
					_hit_player(area)
	_spread = minf(_spread + delta / SPREAD_TIME, 1.0)
	queue_redraw()
	match _phase:
		Phase.GATHER:
			if is_instance_valid(_hive) and _hive.is_inside_tree():
				global_position = _hive.global_position
			else:
				disperse()
		Phase.LAUNCH:
			super._process(delta)   # EnemyBullet movement / max distance
			var size := get_viewport_rect().size
			var m := RING_RADIUS + 8.0
			if position.x < -m or position.x > size.x + m or position.y < -m or position.y > size.y + m:
				queue_free()
		Phase.DISPERSE:
			_fade -= delta / DISPERSE_TIME
			if _fade <= 0.0:
				queue_free()


## Touching the player hurts it, but the swarm carries on (EnemyBullet's
## version would free it).
func _on_area_entered(area):
	if _phase == Phase.DISPERSE:
		return
	if area.name == "Player":
		_hit_player(area)


func _hit_player(player: Area2D) -> void:
	if player.has_method("take_damage"):
		# Its hive while it's still around (pollinated now?), else the tag
		# set when it launched (enemy_hive_2.gd).
		player.take_damage(damage, _hive if is_instance_valid(_hive) and not has_meta(PollinatedStatus.SHOT_META) else self)
	_rehit = REHIT_TIME


## Player bullets fly straight through the swarm.
func handle_player_bullet_collision(_area: Area2D) -> void:
	pass


func _draw() -> void:
	var grow := 1.0 + (1.0 - _fade) * 1.5   # scatter outward while dispersing
	for i in _flies.size():
		var f: Vector4 = _flies[i]
		var a: float = f.x + _t * f.y
		var r: float = absf(_orbits[i] + sin(f.z + _t * f.w) * RING_WOBBLE) * _spread * grow
		# A little buzz on top of the orbit, like the Attracting Flys.
		var p := Vector2(cos(a), sin(a)) * r + Vector2(sin(_t * 23.0 + f.z), cos(_t * 19.0 + f.z)) * 0.7
		draw_circle(p, FLY_RADIUS + 0.7, Color(FLY_GLOW, FLY_GLOW.a * _fade))
		draw_circle(p, FLY_RADIUS, Color(FLY_COLOR, _fade))
