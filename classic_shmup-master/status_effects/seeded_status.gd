# seeded_status.gd
## Behavior for the "seeded" status condition (see
## status_effects/status_effect_registry.gd - StatusEffects.SEEDED).
##
## Inflicted by the flower (white) form's laser (bullets/player_laser_beam.gd
## inflicts_seeded) and the white power-ups that seed (Spreading Roots, Seed
## Dispersal, Germination Blast, Seed Carrier - player/player_seed_powers.gd
## and bullets/bubble.gd).
##
## A seeded enemy has roots growing over it for DURATION (1) second, then a
## flower blooms on it for BLOOM_DAMAGE_PER_SECOND (1) x the seconds it was
## seeded (Strengthened Seeds: 1.1 / 1.2 / 1.3s = 1.1 / 1.2 / 1.3 damage),
## x Nourishing Nutrients (1.25 / 1.5 / 1.75), x Photosynthesis (1.5 / 2 /
## 2.5) if any laser hit it while it was seeded. Fractions are averaged over
## blooms. The bloom hit counts pollination like any other hit. (Changed
## 2026-12-17 - it used to store the damage taken while seeded, bloom early
## at 3 stored and deal back 50%.)
## If it dies while seeded (from anything) or the bloom kills it, it drops a
## petal (BloomPetal below) that heals the player Stats "seed"/"petal_heal"
## (1) when they fly into it.
##
## Seeding an enemy that's already seeded does nothing - the countdown keeps
## going, so an enemy you keep hitting still blooms on time. An enemy that
## dies before blooming doesn't bloom, but still drops its petal.
##
## Power alterations (player/power_alterations.gd) on the ability that seeded
## the enemy (data "source"), for that seed only: Strengthened Seeds (longer
## until it blooms), Nourishing Nutrients (bloom damage), Photosynthesis
## (laser damage counts extra), Pharmacutical Petals (its petals heal more).
extends StatusEffectHandler

const PowerAlterations := preload("res://player/power_alterations.gd")

const STATUS_NAME := "seeded"   # same as StatusEffects.SEEDED
const DURATION := 1.0           # seconds from seeding to bloom (Strengthened Seeds makes it longer)
const BLOOM_DAMAGE_PER_SECOND := 1.0   # bloom damage per second the enemy was seeded

const TIMER_NAME := "SeededTimer"
const VISUAL_NAME := "SeededRoots"
const META_SECONDS := "seed_seconds"     # how long this seed lasts (= bloom damage x1)
const META_LASER := "seed_laser_hit"     # a laser hit it while seeded (Photosynthesis)
# Nourishing Nutrients only boosts a bloom on an enemy with no other enemy
# this close: 60% of the jump-pop blast radius (bubble.gd: 80 x 0.9 = 72px).
const NOURISHING_ALONE_RADIUS := 43.2
# Pharmacutical Petals: every this many of its petals picked up in a level
# gives +1 max health for the run.
const PETALS_FOR_MAX_HEALTH := 20

const FLOWER_TEXTURE := preload("res://Art assets/Player assets and transformations/Flower.png")
const FLOWER_REGION := Rect2(1010, 627, 807, 805)   # same crop as the flower enemy


func on_apply(enemy: BaseEnemy, data: Dictionary) -> void:
	var duration := DURATION * PowerAlterations.value(String(data.get("source", "")), "strengthened_seeds", 1.0)
	enemy.set_meta(META_SECONDS, duration)
	enemy.set_meta(META_LASER, false)

	var timer := Timer.new()
	timer.name = TIMER_NAME
	timer.one_shot = true   # pauses with the game
	enemy.add_child(timer)
	timer.timeout.connect(func():
		if is_instance_valid(enemy):
			_bloom(enemy))
	timer.start(duration)

	if enemy.get_node_or_null(VISUAL_NAME) == null:
		var roots := RootsVisual.new()
		roots.name = VISUAL_NAME
		roots.duration = duration
		enemy.add_child(roots)


func on_reapply(_enemy: BaseEnemy, _data: Dictionary) -> void:
	pass   # already seeded - let the bloom come on time


func on_owner_damaged(enemy: BaseEnemy, _amount: int, context: Dictionary) -> void:
	# Photosynthesis: remember a laser hit it while seeded. (Any player laser -
	# flower form, Blossoming Beam, bloom flowers - tags its hits "laser".)
	if context.get("laser", false):
		enemy.set_meta(META_LASER, true)


func on_owner_died(enemy: BaseEnemy, _context: Dictionary) -> void:
	"""Killed while still seeded (by anything) - it drops a petal. (A kill
	by the bloom itself drops one from _bloom() instead; the status is
	already gone by then, so this isn't called for it.)"""
	spawn_petal(enemy.global_position, source_of(enemy, STATUS_NAME))


func on_remove(enemy: BaseEnemy) -> void:
	for node_name in [TIMER_NAME, VISUAL_NAME]:
		var node := enemy.get_node_or_null(node_name)
		if node:
			node.queue_free()


static func bloom_damage(seconds: float, laser_hit: bool, source: String = "", alone: bool = true) -> float:
	"""BLOOM_DAMAGE_PER_SECOND x seconds seeded x Nourishing Nutrients (only
	when `alone` - no other enemy within NOURISHING_ALONE_RADIUS) x
	Photosynthesis (if a laser hit it) - the alterations on the ability that
	seeded it (or the old retired power-up stats)."""
	var growth: float = float(Stats.get_stat("seed", "bloom_damage_mult"))
	if alone:
		growth = maxf(growth, PowerAlterations.value(source, "nourishing_nutrients", 1.0))
	var dmg := BLOOM_DAMAGE_PER_SECOND * seconds * growth
	if laser_hit:
		dmg *= maxf(float(Stats.get_stat("seed", "laser_bloom_mult")),
			PowerAlterations.value(source, "photosynthesis", 1.0))
	return dmg


func _bloom(enemy: BaseEnemy) -> void:
	if not enemy.has_status_effect(STATUS_NAME):
		return   # already bloomed or died
	var source := source_of(enemy, STATUS_NAME)
	var seconds := float(enemy.get_meta(META_SECONDS, DURATION))
	var laser_hit := bool(enemy.get_meta(META_LASER, false))
	enemy.remove_status_effect(STATUS_NAME)
	if not enemy.is_alive:
		return
	var pos: Vector2 = enemy.global_position
	spawn_bloom_visual(pos)
	var photo := laser_hit and maxf(float(Stats.get_stat("seed", "laser_bloom_mult")),
		PowerAlterations.value(source, "photosynthesis", 1.0)) > 1.0
	if photo:
		spawn_photo_burst(pos)   # Photosynthesis: a small explosion marks the extra damage
	var dmg := PlayerPowerUps.whole_damage("bloom", bloom_damage(seconds, laser_hit, source, _is_alone(enemy)))
	if dmg <= 0:
		return
	var died: bool = enemy.take_damage(dmg, {"source": "bloom"})
	if died:
		spawn_petal(pos, source)


static func _is_alone(enemy: BaseEnemy) -> bool:
	"""No other living enemy within NOURISHING_ALONE_RADIUS (Nourishing Nutrients)."""
	for e in enemy.get_tree().get_nodes_in_group("enemies"):
		if e == enemy or not is_instance_valid(e) or not (e is Node2D):
			continue
		if "is_alive" in e and not e.is_alive:
			continue
		if enemy.global_position.distance_to(e.global_position) <= NOURISHING_ALONE_RADIUS:
			return false
	return true


static func spawn_photo_burst(pos: Vector2) -> void:
	var b := PhotoBurst.new()
	GameShell.game_root().add_child(b)
	b.global_position = pos


static func spawn_bloom_visual(pos: Vector2) -> void:
	var v := BloomVisual.new()
	v.texture = FLOWER_TEXTURE
	v.region_enabled = true
	v.region_rect = FLOWER_REGION
	GameShell.game_root().add_child(v)
	v.global_position = pos


static func spawn_petal(pos: Vector2, source: String = "") -> void:
	var p := BloomPetal.new()
	# Pharmacutical Petals: the old power-up, or the alteration on the
	# ability that seeded the enemy.
	p.heal_amount = maxf(float(Stats.get_stat("seed", "petal_heal")),
		PowerAlterations.value(source, "pharmacutical_petals", 0.0))
	p.counts_for_max_health = PowerAlterations.level(source, "pharmacutical_petals") > 0
	GameShell.game_root().add_child(p)
	p.global_position = pos


## Roots creeping up over the enemy while it's seeded - a few thin brown
## lines with green leaf dots, growing longer as the bloom gets closer.
## Drawn as an overlay (like the sticky drips) because the enemy's own
## modulate is used for its damage flash.
class RootsVisual extends Node2D:
	const ROOT_COLOR := Color(0.45, 0.3, 0.15, 0.95)
	const LEAF_COLOR := Color(0.35, 0.8, 0.3, 0.95)
	# Each root: start point (enemy-local px, along the bottom) and the
	# direction it creeps in.
	const ROOTS := [
		[Vector2(-5.0, 6.0), Vector2(-0.5, -1.0)],
		[Vector2(0.0, 7.0), Vector2(0.15, -1.0)],
		[Vector2(5.0, 6.0), Vector2(0.6, -1.0)],
	]
	const MAX_LENGTH := 11.0

	var duration := 2.0
	var _t := 0.0

	func _ready() -> void:
		z_index = 1

	func _process(delta: float) -> void:
		_t += delta
		# Stay upright even if the enemy spins (flowers, astroids).
		global_rotation = 0.0
		queue_redraw()

	func _draw() -> void:
		var grow := clampf(_t / maxf(duration, 0.01), 0.15, 1.0)
		for r in ROOTS:
			var start: Vector2 = r[0]
			var dir: Vector2 = (r[1] as Vector2).normalized()
			var mid := start + dir * MAX_LENGTH * grow * 0.5 + Vector2(dir.y, -dir.x) * 1.5
			var tip := start + dir * MAX_LENGTH * grow
			draw_line(start, mid, ROOT_COLOR, 1.0)
			draw_line(mid, tip, ROOT_COLOR, 1.0)
			draw_circle(tip, 1.2, LEAF_COLOR)


## The flower that pops open when a seeded enemy blooms: the flower enemy's
## art, growing quickly from nothing, then fading.
class BloomVisual extends Sprite2D:
	const GROW_TIME := 0.15
	const FADE_TIME := 0.45
	const END_SCALE := 0.022

	func _ready() -> void:
		z_index = 2
		scale = Vector2.ZERO
		var tw := create_tween()
		tw.tween_property(self, "scale", Vector2.ONE * END_SCALE, GROW_TIME).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(self, "rotation", PI * 0.5, GROW_TIME + FADE_TIME)
		tw.tween_property(self, "modulate:a", 0.0, FADE_TIME)
		tw.tween_callback(queue_free)


## A petal left behind when a bloom kills an enemy. It drifts down, swaying,
## and heals the player Stats "seed"/"petal_heal" when they fly into it.
class BloomPetal extends Node2D:
	const PICKUP_RADIUS := 10.0
	const FALL_SPEED := 22.0
	const SWAY := 6.0
	const LIFETIME := 8.0          # fades out over the last FADE seconds
	const FADE := 1.5
	const PETAL_COLOR := Color(1.0, 1.0, 1.0, 0.95)
	const EDGE_COLOR := Color(1.0, 0.75, 0.9, 0.95)

	var heal_amount := 1.0   # set by spawn_petal()
	var counts_for_max_health := false   # Pharmacutical Petals - see _on_picked_up()
	var _t := 0.0
	var _base_x := NAN   # set on the first frame, once it's been placed

	func _ready() -> void:
		z_index = 2

	func _process(delta: float) -> void:
		if is_nan(_base_x):
			_base_x = global_position.x
		_t += delta
		global_position.y += FALL_SPEED * delta
		global_position.x = _base_x + sin(_t * 2.5) * SWAY
		rotation = sin(_t * 2.5) * 0.6
		if _t >= LIFETIME or global_position.y > get_viewport_rect().size.y + 12.0:
			queue_free()
			return
		if _t > LIFETIME - FADE:
			modulate.a = (LIFETIME - _t) / FADE
		var player = get_tree().get_first_node_in_group("player")
		if player is Node2D and player.get("is_alive") \
				and player.global_position.distance_to(global_position) <= PICKUP_RADIUS:
			var heal := PlayerPowerUps.whole_damage("petal_heal", heal_amount)
			if heal > 0 and player is Player:
				PlayerHealth.heal(player, heal)
			if counts_for_max_health:
				_count_for_max_health()
			queue_free()
			return
		queue_redraw()

	func _count_for_max_health() -> void:
		"""Pharmacutical Petals: every 20 of its petals picked up this level
		(Stats.level_petals_collected, reset each level) = +1 max health for
		the rest of the run (added to current health too - player.gd)."""
		Stats.level_petals_collected += 1
		if Stats.level_petals_collected % 20 == 0:
			Stats.add_run_modifier("petal_max_health_%d" % Time.get_ticks_usec(),
				{"player": {"max_shield": {"op": "add", "value": 1.0}}})

	func _draw() -> void:
		var pts := PackedVector2Array()
		for i in 12:
			var a := TAU * float(i) / 12.0
			pts.append(Vector2(cos(a) * 2.2, sin(a) * 3.6))
		draw_colored_polygon(pts, PETAL_COLOR)
		pts.append(pts[0])
		draw_polyline(pts, EDGE_COLOR, 0.8)


## Photosynthesis: a small burst where a laser-boosted bloom goes off - a
## quick expanding ring and flash in the flower's colors.
class PhotoBurst extends Node2D:
	const LIFE := 0.3
	const MAX_R := 11.0
	var _t := 0.0

	func _ready() -> void:
		z_index = 3

	func _process(delta: float) -> void:
		_t += delta
		if _t >= LIFE:
			queue_free()
			return
		queue_redraw()

	func _draw() -> void:
		var k := _t / LIFE
		var a := 1.0 - k
		draw_circle(Vector2.ZERO, MAX_R * 0.6 * (1.0 - k * 0.5), Color(1.0, 0.95, 0.6, 0.55 * a))
		draw_arc(Vector2.ZERO, MAX_R * (0.3 + 0.7 * k), 0.0, TAU, 20, Color(1.0, 0.6, 0.85, a), 2.0)
