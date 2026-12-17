# seeded_status.gd
## Behavior for the "seeded" status condition (see
## status_effects/status_effect_registry.gd - StatusEffects.SEEDED).
##
## Inflicted by the flower (white) form's laser (bullets/player_laser_beam.gd
## inflicts_seeded) and the white power-ups that seed (Spreading Roots, Seed
## Dispersal, Germination Blast, Seed Carrier - player/player_seed_powers.gd
## and bullets/bubble.gd).
##
## A seeded enemy has roots growing over it for DURATION (3) seconds. Every
## bit of damage it takes in that time is stored. When the time is up - or
## as soon as it has taken BLOOM_TRIGGER_DAMAGE (3) damage, whichever comes
## first - a flower blooms on it and it takes back Stats
## "seed"/"bloom_damage_pct" (50%) of everything stored, in one hit:
##
##     bloom = 50% x Growing Nutrients x (other damage + laser damage x Photosynthesis)
##
## (Growing Nutrients = Stats "seed"/"bloom_damage_mult", Photosynthesis =
## "seed"/"laser_bloom_mult" - laser damage is any hit tagged {"laser": true}.)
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
const DURATION := 3.0           # seconds from seeding to bloom
const BLOOM_TRIGGER_DAMAGE := 3 # ...or it blooms early once it has taken this much damage

const TIMER_NAME := "SeededTimer"
const VISUAL_NAME := "SeededRoots"
const META_DAMAGE := "seed_stored_damage"
const META_LASER := "seed_stored_laser_damage"
const META_BLOOMING := "seed_blooming"   # an early bloom is already on its way

const FLOWER_TEXTURE := preload("res://Art assets/Player assets and transformations/Flower.png")
const FLOWER_REGION := Rect2(1010, 627, 807, 805)   # same crop as the flower enemy


func on_apply(enemy: BaseEnemy, data: Dictionary) -> void:
	var duration := DURATION * PowerAlterations.value(String(data.get("source", "")), "strengthened_seeds", 1.0)
	enemy.set_meta(META_DAMAGE, 0.0)
	enemy.set_meta(META_LASER, 0.0)
	enemy.set_meta(META_BLOOMING, false)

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


func on_owner_damaged(enemy: BaseEnemy, amount: int, context: Dictionary) -> void:
	if context.get("source", "") == "bloom" or amount <= 0:
		return
	if context.get("laser", false):
		enemy.set_meta(META_LASER, float(enemy.get_meta(META_LASER, 0.0)) + amount)
	else:
		enemy.set_meta(META_DAMAGE, float(enemy.get_meta(META_DAMAGE, 0.0)) + amount)
	# Enough damage stored - bloom now instead of waiting for the timer.
	# Deferred, because this runs in the middle of the enemy's take_damage()
	# (before this hit's damage is subtracted).
	var stored: float = float(enemy.get_meta(META_DAMAGE, 0.0)) + float(enemy.get_meta(META_LASER, 0.0))
	if stored >= BLOOM_TRIGGER_DAMAGE and not enemy.get_meta(META_BLOOMING, false):
		enemy.set_meta(META_BLOOMING, true)
		(func():
			if is_instance_valid(enemy):
				_bloom(enemy)).call_deferred()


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


static func bloom_damage(other_damage: float, laser_damage: float, source: String = "") -> float:
	var s: Dictionary = Stats.get_category("seed")
	var pct: float = float(s.get("bloom_damage_pct", 0.5))
	var growth: float = maxf(float(s.get("bloom_damage_mult", 1.0)),
		PowerAlterations.value(source, "nourishing_nutrients", 1.0))
	var photo: float = maxf(float(s.get("laser_bloom_mult", 1.0)),
		PowerAlterations.value(source, "photosynthesis", 1.0))
	return pct * growth * (other_damage + laser_damage * photo)


func _bloom(enemy: BaseEnemy) -> void:
	if not enemy.has_status_effect(STATUS_NAME):
		return   # already bloomed (timer and early trigger both fired) or died
	var other: float = float(enemy.get_meta(META_DAMAGE, 0.0))
	var laser: float = float(enemy.get_meta(META_LASER, 0.0))
	var source := source_of(enemy, STATUS_NAME)
	enemy.remove_status_effect(STATUS_NAME)
	if not enemy.is_alive:
		return
	var pos: Vector2 = enemy.global_position
	spawn_bloom_visual(pos)
	var dmg := PlayerPowerUps.whole_damage("bloom", bloom_damage(other, laser, source))
	if dmg <= 0:
		return
	var died: bool = enemy.take_damage(dmg, {"source": "bloom"})
	if died:
		spawn_petal(pos, source)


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
			queue_free()
			return
		queue_redraw()

	func _draw() -> void:
		var pts := PackedVector2Array()
		for i in 12:
			var a := TAU * float(i) / 12.0
			pts.append(Vector2(cos(a) * 2.2, sin(a) * 3.6))
		draw_colored_polygon(pts, PETAL_COLOR)
		pts.append(pts[0])
		draw_polyline(pts, EDGE_COLOR, 0.8)
