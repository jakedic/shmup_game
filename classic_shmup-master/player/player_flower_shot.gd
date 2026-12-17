extends RefCounted

## Flower (white) form's shooting - what absorbing a flower enemy gives you
## (PlayerTransformations.transform_flower()). Called from
## PlayerShooting.handle_shoot_input() only while player.current_form == "flower".
## Load it with `const PlayerFlowerShot := preload("res://player/player_flower_shot.gd")`.
##
## The main shot is the flower enemy's laser, fired straight up. The beams
## themselves are bullets/player_laser_beam.gd - each one stops at the first
## enemy in its path and only hurts that enemy.
##
##   Tap shoot      -> the red aiming line appears, the shot charges for
##                     SINGLE_CHARGE_TIME, then ONE laser fires (letting go
##                     early doesn't cancel it - it finishes charging).
##   Hold shoot     -> once the single charge is done, two more aiming lines
##                     appear to the sides and it keeps charging. At
##                     TRIPLE_CHARGE_TIME THREE lasers fire side by side,
##                     like the flower squad. Let go before then and it fires
##                     just the one laser right away.
##   Keep holding   -> starts charging again as soon as the lasers are done.
##
## Sequential Shot (white power-up): the lasers fire again right after they
## end - once per extra shot, with a short REPEAT_GAP between - without
## charging again.
##
## Timing and fire rate: the lasers last BASE_LASER_TIME at the normal fire
## rate and longer/shorter in proportion to it (x2 fire rate = lasers last
## twice as long). The charge times scale the other way, same as the yellow
## form's charge shot (x2 fire rate = half the charge time).
##
## While charging, the ship blinks white (bright for the triple charge).
##
## Every enemy a laser hits becomes SEEDED (status_effects/seeded_status.gd):
## 3 seconds later (or once it has taken 3 damage) a flower blooms on it and
## deals back part of the damage it took meanwhile. Speedy Synthesis (white power-up, Stats
## "seed"/"laser_charge_mult") shortens both charge times.
##
## cancel() is called from PlayerAbsorption.reset_to_default_form() so no
## beam or aiming line is left behind when the form ends.

const LaserBeam := preload("res://bullets/player_laser_beam.gd")

# --- Charge ---
const SINGLE_CHARGE_TIME := 0.35   # seconds of charge before a single laser fires
const TRIPLE_CHARGE_TIME := 1.0    # seconds of holding before the triple laser fires
const CHARGE_BLINK_INTERVAL := 0.08

# --- Lasers ---
const BASE_LASER_TIME := 0.5       # seconds each laser lasts at the normal fire rate
const DAMAGE_INTERVAL := 0.1       # a laser hits its enemy this often (each hit = the bullet damage stat)
const TRIPLE_SPACING := 14.0       # px between the three lasers of the triple shot
const REPEAT_GAP := 0.08           # Sequential Shot: seconds between a laser ending and its repeat


static func fire_rate_mult() -> float:
	"""1.0 at the normal fire rate, 2.0 at twice the fire rate, etc."""
	var reference: float = float(Stats.default_stats["player"]["shoot_cooldown"])
	var current: float = maxf(float(Stats.get_stat("player", "shoot_cooldown")), 0.05)
	if reference <= 0.0:
		return 1.0
	return reference / current


static func laser_charge_mult() -> float:
	"""Speedy Synthesis: every player laser charges this much faster (1 = normal)."""
	var m = Stats.get_stat("seed", "laser_charge_mult")
	return clampf(float(m) if m != null else 1.0, 0.1, 1.0)


static func laser_duration() -> float:
	return BASE_LASER_TIME * fire_rate_mult()


static func handle_input(player: Player, delta: float) -> void:
	if not player.is_alive:
		return

	# Lasers still on - wait for them to finish, then the normal gun cooldown.
	if player.flower_firing:
		if _live_beams(player).is_empty() and player.flower_repeats_left > 0:
			# Sequential Shot: fire the same lasers again after a short gap.
			player.flower_repeat_gap -= delta
			if player.flower_repeat_gap <= 0.0:
				player.flower_repeats_left -= 1
				player.flower_repeat_gap = REPEAT_GAP
				_repeat_fire(player)
			return
		if _live_beams(player).is_empty():
			player.flower_firing = false
			player.flower_beams.clear()
			player.can_shoot = false
			player.get_node("GunCooldown").start(maxf(player.shoot_cooldown, 0.05))
		return

	if not player.flower_charging:
		if player.can_shoot and Input.is_action_pressed("shoot"):
			_start_charge(player)
		return

	player.flower_charge_time += delta
	if not Input.is_action_pressed("shoot"):
		player.flower_released = true

	var charge_mult := laser_charge_mult()
	var single_t := SINGLE_CHARGE_TIME / fire_rate_mult() * charge_mult
	var triple_t := TRIPLE_CHARGE_TIME / fire_rate_mult() * charge_mult
	var charge_t: float = player.flower_charge_time

	if player.flower_released:
		player.charge_flash_amount = _blink(charge_t)
		if charge_t >= single_t:
			_fire(player, false)
		return

	if charge_t >= single_t and _live_beams(player).size() < 3:
		# Still holding after the single charge: show the triple shot coming.
		for side in [-TRIPLE_SPACING, TRIPLE_SPACING]:
			_add_beam(player, side)
	# Blinking while the single charges, solid bright while the triple does.
	player.charge_flash_amount = 1.0 if charge_t >= single_t else _blink(charge_t)
	if charge_t >= triple_t:
		_fire(player, true)


static func cancel(player: Player) -> void:
	"""Stop charging/firing and remove every beam. Safe to call any time."""
	for beam in player.flower_beams:
		if is_instance_valid(beam):
			beam.queue_free()
	player.flower_beams.clear()
	player.flower_charging = false
	player.flower_firing = false
	player.flower_released = false
	player.flower_charge_time = 0.0
	player.flower_repeats_left = 0
	player.charge_flash_amount = 0.0


static func _start_charge(player: Player) -> void:
	player.flower_charging = true
	player.flower_released = false
	player.flower_charge_time = 0.0
	player.flower_beams.clear()
	_add_beam(player, 0.0)


static func _add_beam(player: Player, x_offset: float) -> void:
	var beam = LaserBeam.new()
	beam.setup(player, x_offset)
	beam.inflicts_seeded = true
	beam.is_primary_shot = true   # the flower form's laser is its main shot
	GameShell.game_root().add_child(beam)
	player.flower_beams.append(beam)


static func _fire(player: Player, triple: bool) -> void:
	player.flower_charging = false
	player.flower_firing = true
	player.can_shoot = false
	player.charge_flash_amount = 0.0
	var duration := laser_duration()
	var keep: Array = []
	for beam in _live_beams(player):
		if triple or is_equal_approx(beam.x_offset, 0.0):
			beam.fire(duration, DAMAGE_INTERVAL)
			keep.append(beam)
		else:
			beam.queue_free()   # let go early - drop the side lines
	player.flower_beams = keep
	player.flower_triple = triple
	player.flower_repeats_left = PlayerShooting.sequential_shot_count()
	player.flower_repeat_gap = REPEAT_GAP
	PlayerShooting.on_shoot(player)


static func _repeat_fire(player: Player) -> void:
	"""Sequential Shot: the same single/triple lasers again, no charge."""
	player.flower_beams.clear()
	var offsets: Array = [-TRIPLE_SPACING, 0.0, TRIPLE_SPACING] if player.flower_triple else [0.0]
	for x_offset in offsets:
		_add_beam(player, x_offset)
	for beam in player.flower_beams:
		beam.fire(laser_duration(), DAMAGE_INTERVAL)


static func _live_beams(player: Player) -> Array:
	var result: Array = []
	for beam in player.flower_beams:
		if is_instance_valid(beam) and not beam.is_queued_for_deletion():
			result.append(beam)
	return result


static func _blink(t: float) -> float:
	return 1.0 if fmod(t, CHARGE_BLINK_INTERVAL * 2.0) < CHARGE_BLINK_INTERVAL else 0.0
