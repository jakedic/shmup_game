# sticky_status.gd
## Behavior for the "sticky" status condition (see
## status_effects/status_effect_registry.gd - StatusEffects.STICKY).
##
## Inflicted by the hive (orange) form's honey wall shots
## (bullets/honey_wall_shot.gd) on every enemy they hit.
##
## A sticky enemy moves at SPEED_MULT of its normal speed for DURATION
## seconds. Hitting it again while it's still sticky restarts the
## DURATION countdown; it doesn't stack (it never gets slower than SPEED_MULT).
##
## How the slow works: every enemy has BaseEnemy.move_speed_mult (normally
## 1.0). This sets it to SPEED_MULT (BOSS_SPEED_MULT for bosses), and
## everything that moves enemies uses it:
##   - enemies that move themselves (astroids, falling bees, flowers) run
##     their whole frame slower (BaseEnemy._process),
##   - the solo path controllers (hive_solo.gd, yellow_solo.gd) run slower,
##   - squads/formations slow ONLY the sticky member, which falls behind
##     and breaks formation (BaseEnemy.squad_move_to(); flower squads slow
##     that flower's own swing/fall),
##   - bosses (boss_badger.gd, boss_rainbow_astroid.gd, yellow_miniboss.gd)
##     move AND run their attacks 20% slower while any of their pieces is
##     sticky - their per-frame timing, tweens and waits all slow down.
##
## Orange power-ups that change sticky (see player/player_powerups.gd):
##   - a source can make it last longer by passing {"duration_mult": x} as
##     the apply data (Secondary Shot: Honey, Gooey Landing/Liftoff, Adhesive
##     Bubble). A re-hit never cuts the time already left short.
##   - Extra Sticky multiplies the slow (Stats "honey"/"sticky_slow_mult"):
##     40% -> 50 / 60 / 70% (bosses 20% -> 25 / 30 / 35%).
##   - Attracting Flys adds a FlySwarm (Stats "honey"/"fly_damage_mult"):
##     FLY_DAMAGE x that every FLY_TICK seconds while the enemy is sticky.
##
## Power alterations (player/power_alterations.gd) on the ability that made
## the enemy sticky (data "source") work the same way, for that sticky only:
## Extra Sticky (slow), Attracting Flys (flies), Hardy Honey (lasts longer).
extends StatusEffectHandler

const PowerAlterations := preload("res://player/power_alterations.gd")

const STATUS_NAME := "sticky"   # same as StatusEffects.STICKY
const SPEED_MULT := 0.6         # 40% slower
const BOSS_SPEED_MULT := 0.8    # bosses: 20% slower (BaseEnemy.is_boss)
const DURATION := 4.0           # seconds
const MAX_SLOW := 0.9           # Extra Sticky can never slow an enemy more than 90%

# Attracting Flys
const FLY_DAMAGE := 0.15        # per tick, before the power-up's multiplier
const FLY_TICK := 0.5           # seconds

const TIMER_NAME := "StickyTimer"
const VISUAL_NAME := "StickyVisual"
const FLIES_NAME := "StickyFlies"


# Extra Sticky (alteration): enemies within this fraction of the jump
# shockwave radius of a sticky enemy get its slow too, while they're close.
const SPREAD_RADIUS_FRAC := 0.8
const SPREAD_NAME := "StickySpread"


static func speed_mult_for(enemy: BaseEnemy, source: String = "") -> float:
	"""How fast a sticky enemy moves (1 = normal), with Extra Sticky (the old
	power-up, or the alteration on the ability that made it sticky)."""
	return speed_mult_for_kind(enemy.is_boss, source)


static func speed_mult_for_kind(boss: bool, source: String = "") -> float:
	var slow: float = 1.0 - (BOSS_SPEED_MULT if boss else SPEED_MULT)
	slow *= maxf(maxf(float(Stats.get_stat("honey", "sticky_slow_mult")), 1.0),
		PowerAlterations.value(source, "extra_sticky", 1.0))
	return 1.0 - minf(slow, MAX_SLOW)


func on_apply(enemy: BaseEnemy, data: Dictionary) -> void:
	var source := String(data.get("source", ""))
	enemy.move_speed_mult = speed_mult_for(enemy, source)
	var duration: float = DURATION * maxf(float(data.get("duration_mult", 1.0)), 0.1)
	duration *= PowerAlterations.value(source, "hardy_honey", 1.0)   # Hardy Honey

	var timer := enemy.get_node_or_null(TIMER_NAME) as Timer
	if timer == null:
		timer = Timer.new()
		timer.name = TIMER_NAME
		timer.one_shot = true   # pauses with the game, like everything else in a level
		enemy.add_child(timer)
		timer.timeout.connect(func():
			if is_instance_valid(enemy):
				enemy.remove_status_effect(STATUS_NAME))
	# A re-hit restarts the countdown - but never shortens what's left.
	if timer.is_stopped() or timer.time_left < duration:
		timer.start(duration)

	# Extra Sticky (alteration): the slow spreads to enemies near this one.
	if PowerAlterations.value(source, "extra_sticky", 0.0) > 0.0 and enemy.get_node_or_null(SPREAD_NAME) == null:
		var spread := StickySpread.new()
		spread.name = SPREAD_NAME
		spread.radius_frac = SPREAD_RADIUS_FRAC
		spread.mult_normal = speed_mult_for_kind(false, source)
		spread.mult_boss = speed_mult_for_kind(true, source)
		enemy.add_child(spread)
	if enemy.get_node_or_null(VISUAL_NAME) == null:
		var visual := StickyVisual.new()
		visual.name = VISUAL_NAME
		enemy.add_child(visual)

	# Attracting Flys: the old power-up, or the alteration on this sticky's ability.
	var fly_mult: float = maxf(float(Stats.get_stat("honey", "fly_damage_mult")),
		PowerAlterations.value(source, "attracting_flys", 0.0))
	if fly_mult > 0.0:
		var flies = enemy.get_node_or_null(FLIES_NAME)
		if flies == null:
			flies = FlySwarm.new()
			flies.name = FLIES_NAME
			enemy.add_child(flies)
		flies.fly_mult = maxf(flies.fly_mult, fly_mult)


func on_remove(enemy: BaseEnemy) -> void:
	enemy.move_speed_mult = 1.0
	for node_name in [TIMER_NAME, VISUAL_NAME, FLIES_NAME, SPREAD_NAME]:
		var node := enemy.get_node_or_null(node_name)
		if node:
			node.queue_free()


## Extra Sticky (alteration): every frame, enemies within radius_frac x the
## jump shockwave radius (Stats "player"/"jump_shockwave_radius" - 24px
## normally) of this sticky enemy are slowed the same amount
## (BaseEnemy.apply_temp_slow()) - only while they stay close.
class StickySpread extends Node:
	var radius_frac := 0.8
	var mult_normal := 1.0
	var mult_boss := 1.0

	func _process(_delta: float) -> void:
		var me := get_parent() as Node2D
		if me == null:
			return
		var radius: float = radius_frac * float(Stats.get_stat("player", "jump_shockwave_radius"))
		for e in get_tree().get_nodes_in_group("enemies"):
			if e == me or not is_instance_valid(e) or not e.has_method("apply_temp_slow"):
				continue
			if "is_alive" in e and not e.is_alive:
				continue
			if me.global_position.distance_to(e.global_position) <= radius:
				e.apply_temp_slow("sticky_spread", mult_boss if e.is_boss else mult_normal)


## Honey dripping off the enemy: a few amber drops along its underside that
## slowly stretch and fall, then start over. Drawn as an overlay (like
## PollenVisual) instead of tinting the enemy, because the enemy's own
## `modulate` is used for its damage flash.
class StickyVisual extends Node2D:
	# Deep orange (was a yellow-orange 0.85/0.55/0.05) so sticky reads clearly
	# as the orange status next to yellow pollen.
	const DROP_COLOR := Color(1.0, 0.36, 0.0, 1.0)
	const SHINE_COLOR := Color(1.0, 0.62, 0.3, 0.9)
	# Where the drops hang from (enemy-local px; enemy sprites are ~16x16)
	# and how far each one falls before starting over.
	const DROP_X := [-5.0, 1.0, 6.0]
	const DROP_TOP_Y := 4.0
	const DROP_FALL := 6.0
	const DROP_RADIUS := 1.9
	const DRIP_SPEED := 0.9   # drips per second, per drop

	var _phases: Array[float] = []

	func _ready() -> void:
		z_index = 1   # on top of the enemy sprite
		for i in DROP_X.size():
			_phases.append(randf())

	func _process(delta: float) -> void:
		for i in _phases.size():
			_phases[i] = fmod(_phases[i] + delta * DRIP_SPEED, 1.0)
		queue_redraw()

	func _draw() -> void:
		# The enemy may be rotated (hives turn to face their path); keep the
		# drips falling straight down the screen.
		draw_set_transform(Vector2.ZERO, -get_parent().global_rotation if get_parent() is Node2D else 0.0, Vector2.ONE)
		for i in DROP_X.size():
			var p: float = _phases[i]
			var y: float = DROP_TOP_Y + DROP_FALL * p * p   # speeds up as it falls
			var r: float = DROP_RADIUS * (1.0 - 0.35 * p)
			var top := Vector2(DROP_X[i], DROP_TOP_Y)
			var drop := Vector2(DROP_X[i], y)
			# Thin strand back up to where it hangs from, then the drop.
			draw_line(top, drop, Color(DROP_COLOR, DROP_COLOR.a * (1.0 - p)), maxf(r * 0.8, 0.6))
			draw_circle(drop, r, DROP_COLOR)
			draw_circle(drop + Vector2(-r * 0.35, -r * 0.35), r * 0.35, SHINE_COLOR)


## Attracting Flys (orange power-up): tiny black dots buzzing around a sticky
## enemy. Every FLY_TICK seconds they do FLY_DAMAGE x Stats
## "honey"/"fly_damage_mult" to it - fractions build up until they make a
## whole point (enemy health is whole numbers), so 0.15 every 0.5s comes to
## 1 damage about every 3.3 seconds. Removed with the sticky status.
class FlySwarm extends Node2D:
	const FLY_COUNT := 5
	const FLY_COLOR := Color(0.05, 0.05, 0.05, 1.0)
	const ORBIT := Vector2(9.0, 6.0)   # how far they buzz around (x, y), px
	var fly_mult := 0.0   # damage multiplier (set by on_apply - the power-up or the alteration)
	var _t := 0.0
	var _tick := 0.0
	var _carry := 0.0
	var _seeds: Array[Vector3] = []   # per fly: phase, speed, wobble

	func _ready() -> void:
		z_index = 2
		for i in FLY_COUNT:
			_seeds.append(Vector3(randf() * TAU, randf_range(4.0, 7.0), randf_range(0.5, 1.0)))

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()
		_tick += delta
		if _tick < FLY_TICK:
			return
		_tick -= FLY_TICK
		var enemy := get_parent()
		if not is_instance_valid(enemy) or not enemy.has_method("take_damage") \
				or ("is_alive" in enemy and not enemy.is_alive):
			return
		_carry += FLY_DAMAGE * maxf(fly_mult, float(Stats.get_stat("honey", "fly_damage_mult")))
		var whole := floori(_carry + 0.001)
		if whole > 0:
			_carry -= whole
			enemy.take_damage(whole, {"source": "flies"})

	func _draw() -> void:
		draw_set_transform(Vector2.ZERO, -get_parent().global_rotation if get_parent() is Node2D else 0.0, Vector2.ONE)
		for f in _seeds:
			var a: float = f.x + _t * f.y
			var p := Vector2(cos(a) * ORBIT.x, sin(a * 1.7) * ORBIT.y * f.z)
			draw_circle(p, 0.8, FLY_COLOR)
