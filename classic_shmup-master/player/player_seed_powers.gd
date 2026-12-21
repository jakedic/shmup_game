extends RefCounted

## Shared pieces of the WHITE (flower) power-ups - see "WHITE POWER-UPS" in
## player/player_powerups.gd, and the seeded status they're built around
## (status_effects/seeded_status.gd). Load it with
## `const PlayerSeedPowers := preload("res://player/player_seed_powers.gd")`
## (no class_name on purpose, same as player_honey_powers.gd).
##
##   update()          - every frame from player.gd: Spreading Roots / Seed
##                       Dispersal (seeding radius + the dim white circle)
##                       and Secondary Shot: Flower Laser.
##   spawn_flowers()   - 1, 2 or 3 laser-firing bloom flowers
##                       (bullets/bloom_flower.gd) in a row / triangle.
##   on_enemy_died()   - BaseEnemy.die(): Battle Buds (primary-shot kills).
##   on_jump_start()   - PlayerMovement.start_dash(): Jumping Bloom.
##   on_bubble_bounce()- Bubble._bounce_off_player(): Bubble Bloom (1s cooldown).
##   seed_enemies_in_radius() - seeds every enemy within a radius.
##   heal_after_level()- BaseLevel.change_levels(): Meticulous Mending.
##
## Germination Blast and Seed Carrier live in bullets/bubble.gd, Bombastic
## Burst and Speedy Synthesis are plain stats, and Sequential Shot is in
## player/player_shooting.gd.

const BloomFlower := preload("res://bullets/bloom_flower.gd")
const LaserBeam := preload("res://bullets/player_laser_beam.gd")
const PowerAlterations := preload("res://player/power_alterations.gd")

# --- Spreading Roots / Seed Dispersal ---
# Base seeding radius = the normal jump shockwave size (Stats default
# "player"/"jump_shockwave_radius", 30px) - but fixed, so Wide Impact /
# Bombastic Burst don't change it.
const SEED_RADIUS_BASE := 30.0
const AURA_META := "seed_aura"

# --- Rebirth Budding / Jumping Bloom / Bubble Bloom flower groups ---
const FLOWER_SPACING := 9.0     # px between flowers in a group
const REBIRTH_CHANCE := 0.5     # Battle Buds: chance a primary-shot kill leaves flowers
const BUBBLE_BLOOM_COOLDOWN_MSEC := 1000   # Bubble Bloom: at most one set of flowers per second
static var _last_bubble_bloom_msec: int = -BUBBLE_BLOOM_COOLDOWN_MSEC

# --- Secondary Shot: Flower Laser ---
const SECONDARY_X_OFFSET := -10.0      # px left of the main shot
const SECONDARY_CHARGE_TIME := 0.9     # same as the flower enemy (Speedy Synthesis shortens it)
const SECONDARY_LASER_TIME := 0.5      # at level 1; x1.5 / x2 at levels 2 / 3
const SECONDARY_DAMAGE_INTERVAL := 0.15
const SECONDARY_DAMAGE := 0.5          # per hit (every 0.15s), averaged - 1, 0, 1, 0... (was 1 - 2026-12-17)
const SECONDARY_COOLDOWN := 0.5        # seconds after a laser ends before the next charge starts
const SECONDARY_META := "seed_secondary_laser"   # {beam, stage, t}


static func update(player: Player, delta: float) -> void:
	if not player.is_alive:
		_hide_aura(player)
		return
	_update_roots(player)
	_update_secondary_laser(player, delta)


# ===== Spreading Roots / Seed Dispersal =====

static func _update_roots(player: Player) -> void:
	# Rampant Roots only (it doesn't work while jumping). Dispersal Dive
	# seeds on landing instead - seed_with_landing_shockwave().
	var mult: float = 0.0 if player.is_dashing else float(Stats.get_stat("seed", "roots_radius_mult"))
	if mult <= 0.0:
		_hide_aura(player)
		return
	var radius := SEED_RADIUS_BASE * mult
	var source := "white_spreading_roots"
	var any_in_range := seed_enemies_in_radius(player, player.global_position, radius, source) > 0
	var aura := _get_aura(player)
	aura.global_position = player.global_position
	aura.radius = radius
	aura.visible = any_in_range


static func seed_with_landing_shockwave(player: Player, shockwave_radius: float) -> void:
	"""Dispersal Dive: when a jump lands, every enemy its shockwave reaches is
	seeded (before the shockwave hits). Leveling stretches the seeding past
	the shockwave: radius = the bigger of the shockwave and
	SEED_RADIUS_BASE x Stats "seed"/"dispersal_radius_mult" (30 / 45 / 52.5px)."""
	var mult := float(Stats.get_stat("seed", "dispersal_radius_mult"))
	if mult <= 0.0:
		return
	seed_enemies_in_radius(player, player.global_position, maxf(shockwave_radius, SEED_RADIUS_BASE * mult), "white_seed_dispersal")


static func seed_enemies_in_radius(from: Node, center: Vector2, radius: float, source: String = "") -> int:
	"""Seeds every living enemy whose center is within `radius` of `center`
	(already-seeded ones are left alone). Returns how many were in range."""
	var count := 0
	for enemy in from.get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(enemy) or not (enemy is Node2D) or enemy.is_queued_for_deletion():
			continue
		if "is_alive" in enemy and not enemy.is_alive:
			continue
		if center.distance_to(enemy.global_position) > radius:
			continue
		count += 1
		if enemy.has_method("apply_status_effect") and not enemy.has_status_effect(StatusEffects.SEEDED):
			enemy.apply_status_effect(StatusEffects.SEEDED, {"source": source} if source != "" else {})
	return count


static func _get_aura(player: Player) -> SeedAura:
	var aura = player.get_meta(AURA_META, null)
	if aura == null or not is_instance_valid(aura):
		aura = SeedAura.new()
		aura.follow = player
		GameShell.game_root().add_child(aura)
		player.set_meta(AURA_META, aura)
	return aura


static func _hide_aura(player: Player) -> void:
	var aura = player.get_meta(AURA_META, null)
	if aura != null and is_instance_valid(aura):
		aura.visible = false


## The dim white circle around the ship while an enemy is inside the
## seeding radius.
class SeedAura extends Node2D:
	const FILL := Color(1.0, 1.0, 1.0, 0.08)
	const EDGE := Color(1.0, 1.0, 1.0, 0.3)
	var radius := 30.0
	var follow: Node2D = null   # removed along with the ship (e.g. on a level change)

	func _process(_delta: float) -> void:
		if not is_instance_valid(follow) or follow.is_queued_for_deletion():
			queue_free()
			return
		queue_redraw()

	func _draw() -> void:
		draw_circle(Vector2.ZERO, radius, FILL)
		draw_arc(Vector2.ZERO, radius, 0.0, TAU, 40, EDGE, 1.0)


# ===== Secondary Shot: Flower Laser =====

static func _update_secondary_laser(player: Player, delta: float) -> void:
	var mult: float = float(Stats.get_stat("seed", "secondary_laser_mult"))
	var state: Dictionary = player.get_meta(SECONDARY_META, {"beam": null, "stage": "idle", "t": 0.0})
	var beam = state.beam
	if beam != null and not is_instance_valid(beam):
		beam = null
	if mult <= 0.0 or not player.shoot_enabled:
		if beam:
			beam.queue_free()
		player.set_meta(SECONDARY_META, {"beam": null, "stage": "idle", "t": 0.0})
		return

	var held := Input.is_action_pressed("shoot")
	state.t = float(state.t) + delta
	match String(state.stage):
		"idle":
			if held:
				beam = LaserBeam.new()
				beam.setup(player, SECONDARY_X_OFFSET)
				beam.damage_per_tick = SECONDARY_DAMAGE
				beam.damage_key = "secondary_flower_laser"
				beam.source_id = "white_flower_laser"   # power alterations
				GameShell.game_root().add_child(beam)
				state = {"beam": beam, "stage": "charging", "t": 0.0}
		"charging":
			if not held:
				# Let go before it charged - it fizzles.
				if beam:
					beam.queue_free()
				state = {"beam": null, "stage": "idle", "t": 0.0}
			elif float(state.t) >= SECONDARY_CHARGE_TIME * minf(_charge_mult(),
					PowerAlterations.value("white_flower_laser", "speedy_synthesis", 1.0)):   # Speedy Synthesis alteration
				if beam:
					beam.fire(SECONDARY_LASER_TIME * mult * PowerAlterations.value("white_flower_laser", "long_lasting_laser", 1.0),
						SECONDARY_DAMAGE_INTERVAL)
				state = {"beam": beam, "stage": "firing", "t": 0.0}
		"firing":
			if beam == null:   # the beam removes itself when its time is up
				state = {"beam": null, "stage": "cooldown", "t": 0.0}
		"cooldown":
			if float(state.t) >= SECONDARY_COOLDOWN:
				state = {"beam": null, "stage": "idle", "t": 0.0}
	player.set_meta(SECONDARY_META, state)


static func _charge_mult() -> float:
	var m = Stats.get_stat("seed", "laser_charge_mult")
	return clampf(float(m) if m != null else 1.0, 0.1, 1.0)


# ===== Bloom flowers (Rebirth Budding, Jumping Bloom, Bubble Bloom) =====

static func spawn_flowers(center: Vector2, count: int, source: String = "") -> void:
	"""1 flower at center, 2 side by side, or 3 in a triangle (one on top,
	two below). `source` = the ability making them (power alterations -
	Speedy Synthesis)."""
	if count <= 0:
		return
	var offsets: Array = [Vector2.ZERO]
	if count == 2:
		offsets = [Vector2(-FLOWER_SPACING * 0.5, 0.0), Vector2(FLOWER_SPACING * 0.5, 0.0)]
	elif count >= 3:
		offsets = [Vector2(0.0, -FLOWER_SPACING * 0.5),
			Vector2(-FLOWER_SPACING * 0.5, FLOWER_SPACING * 0.4),
			Vector2(FLOWER_SPACING * 0.5, FLOWER_SPACING * 0.4)]
	for offset in offsets:
		var f: Node2D = BloomFlower.new()
		f.source_id = source
		GameShell.game_root().add_child(f)
		f.global_position = center + offset


static func on_enemy_died(enemy: Node2D) -> void:
	"""Battle Buds (white_rebirth_budding): an enemy killed by the PRIMARY
	shot has a REBIRTH_CHANCE (50%) chance to leave laser flowers behind.
	(Since 2026-12-17 - other kills, including the flowers' own lasers,
	don't count, so the flowers no longer chain.)"""
	var n: int = int(Stats.get_stat("seed", "rebirth_flowers"))
	if n <= 0 or not is_instance_valid(enemy) or not enemy.is_inside_tree():
		return
	var by_primary: bool = "death_context" in enemy and bool(enemy.death_context.get("primary", false))
	if by_primary and randf() < REBIRTH_CHANCE:
		spawn_flowers(enemy.global_position, n, "white_rebirth_budding")


static func on_jump_start(player: Node2D) -> void:
	"""Jumping Bloom: jumping leaves laser flowers where you took off."""
	var n: int = int(Stats.get_stat("seed", "jump_flowers"))
	if n > 0 and is_instance_valid(player):
		spawn_flowers(player.global_position, n, "white_jumping_bloom")


static func on_bubble_bounce(pos: Vector2) -> void:
	"""Bubble Bloom: a bubble bouncing off the ship leaves laser flowers - at
	most once every BUBBLE_BLOOM_COOLDOWN_MSEC (1s)."""
	var n: int = int(Stats.get_stat("seed", "bubble_flowers"))
	if n <= 0:
		return
	var now := Time.get_ticks_msec()
	if now - _last_bubble_bloom_msec < BUBBLE_BLOOM_COOLDOWN_MSEC:
		return
	_last_bubble_bloom_msec = now
	spawn_flowers(pos, n, "white_bubble_bloom")


# ===== Meticulous Mending =====

static func heal_after_level(player: Node) -> void:
	"""Meticulous Mending (white) plus the Field Repairs permanent upgrade
	(upgrades.gd) - their percentages add up."""
	var pct: float = float(Stats.get_stat("seed", "level_heal_pct")) + load("res://upgrades.gd").level_heal_fraction()
	if pct <= 0.0 or not (player is Player) or not player.is_alive:
		return
	var amount := PlayerPowerUps.whole_damage("level_heal", float(player.max_shield) * pct)
	if amount > 0:
		PlayerHealth.heal(player, amount)
