extends RefCounted
class_name PlayerChargeShot

## Yellow form's charge shot: hold "shoot" to charge up (flashing yellow),
## and the single powerful, piercing bullet fires on its own the moment
## it's fully charged (holding keeps charging the next one). Releasing before it's fully charged no longer
## just cancels the shot - it fires a slow, harmless "pollen puff" instead
## (bullets/bullet_pollen_puff.gd), guaranteed to inflict "pollinated" on
## whatever it touches. See _release_charge()/_fire_pollen_puff() below.
##
## Called from PlayerShooting.handle_shoot_input() only while
## player.current_form == 'yellow'. charge_shot_duration/charge_flash_interval
## are synced from Stats on player.gd (same as absorb_cooldown etc, see
## stats.gd + transform_yellow()); damage/speed/pierce come straight from
## Stats.get_category("bullet") via PlayerShooting.configure_bullet(), same
## as a normal shot. The pollen puff similarly pulls its own stats from
## Stats.get_category("pollen_puff"). cancel_charge() is called from
## PlayerAbsorption.reset_to_default_form() so a charge can't get stuck
## if the form ends mid-charge (e.g. the auto-revert timer fires) - that
## path stays a true no-shot cancel, not a puff, since the player didn't
## choose to release it.

# True while the current charge was started automatically by still holding
# shoot after a charged shot went off (rather than a fresh press). Letting go
# of one of those just stops charging - no pollen puff - so releasing the
# button right after an auto-fired shot doesn't also spit out a puff.
static var _charge_is_repeat: bool = false

static func handle_input(player: Player, delta: float) -> void:
	# (2026-12-08) The charged shot fires by itself the moment it's fully
	# charged - no need to let go. Keep holding and it starts charging the
	# next one as soon as the gun cooldown is ready. Letting go of a fresh
	# charge early still fires the pollen puff, as before.
	if not player.is_charging_shot and player.can_shoot and player.is_alive:
		if Input.is_action_just_pressed("shoot"):
			_start_charge(player, false)
		elif Input.is_action_pressed("shoot"):
			_start_charge(player, true)

	if not player.is_charging_shot:
		return

	if Input.is_action_pressed("shoot"):
		_update_charge(player, delta)
		if player.charge_shot_time >= effective_charge_duration(player):
			_release_charge(player)
			return

	if Input.is_action_just_released("shoot") and player.is_charging_shot:
		if _charge_is_repeat:
			cancel_charge(player)
		else:
			_release_charge(player)

static func _start_charge(player: Player, is_repeat: bool) -> void:
	player.is_charging_shot = true
	player.charge_shot_time = 0.0
	_charge_is_repeat = is_repeat

# Seconds of invulnerability the player gets the moment the charge shot
# becomes fully charged - TURNED OFF for now (2026-11-11). Set
# FULL_CHARGE_INVINCIBILITY_ENABLED back to true to bring it back (blue blink
# + ring included).
const FULL_CHARGE_INVINCIBILITY_ENABLED := false
const FULL_CHARGE_INVINCIBILITY := 1.0


# The charged shot charges (and so fires) this much faster (2026-12-10: +30%).
const CHARGE_SPEED_MULT := 1.3


static func effective_charge_duration(player: Player) -> float:
	"""How long the charge takes right now. Scales with fire rate (not shot
	speed): at the default shot cooldown (Stats default "player"/
	"shoot_cooldown") it's exactly player.charge_shot_duration; a faster fire
	rate (Rapid Fire etc.) charges proportionally faster - x2 fire rate =
	half the charge time."""
	var reference: float = float(Stats.default_stats["player"]["shoot_cooldown"])
	var current: float = maxf(float(Stats.get_stat("player", "shoot_cooldown")), 0.05)
	if reference <= 0.0:
		return player.charge_shot_duration / CHARGE_SPEED_MULT
	return player.charge_shot_duration * current / reference / CHARGE_SPEED_MULT

static func _update_charge(player: Player, delta: float) -> void:
	var duration := effective_charge_duration(player)
	var was_full := player.charge_shot_time >= duration
	player.charge_shot_time += delta
	if FULL_CHARGE_INVINCIBILITY_ENABLED and not was_full and player.charge_shot_time >= duration:
		_grant_full_charge_invincibility(player)

	# Charge colors use the yellow tint shader's bright-yellow "flash"
	# (applied by PlayerVisuals.update_form_tint() via charge_flash_amount):
	#   charging      -> blinks bright yellow / normal yellow form
	#   fully charged -> solid bright yellow
	# Blue is kept for "can't be hurt": while intangible right after full
	# charge the ship flashes blue instead (same as the jump), so the yellow
	# is switched off for that second.
	if player.charge_shot_time >= duration:
		player.charge_flash_amount = 0.0 if player.is_charge_invincible else 1.0
	else:
		var phase = fmod(player.charge_shot_time, player.charge_flash_interval * 2.0)
		var flash_on = phase < player.charge_flash_interval
		player.charge_flash_amount = 1.0 if flash_on else 0.0

static func _grant_full_charge_invincibility(player: Player) -> void:
	"""FULL_CHARGE_INVINCIBILITY seconds of no damage (bullets or ship
	contact - see PlayerHealth.take_damage()/is_invincible()), counted from the
	moment the shot is fully charged whether or not it's released. A blue
	ring pops out from the ship, and the ship flashes blue (same as the
	jump's invincibility) for as long as it lasts
	(PlayerVisuals.update_form_tint())."""
	PlayerHealth.grant_intangible(player, FULL_CHARGE_INVINCIBILITY)
	var ring := FullChargeRing.new()
	player.add_child(ring)


class FullChargeRing extends Node2D:
	## Quick sky-blue ring that grows and fades around the ship when the
	## charge shot is fully charged (the invulnerability cue).
	const LIFE := 0.35
	var _t := 0.0

	func _process(delta: float) -> void:
		_t += delta
		if _t >= LIFE:
			queue_free()
		queue_redraw()

	func _draw() -> void:
		var k := clampf(_t / LIFE, 0.0, 1.0)
		draw_arc(Vector2.ZERO, lerpf(8.0, 22.0, k), 0.0, TAU, 32, Color(0.53, 0.81, 0.92, 1.0 - k), 2.0)


static func _release_charge(player: Player) -> void:
	var was_fully_charged = player.charge_shot_time >= effective_charge_duration(player)

	player.is_charging_shot = false
	player.charge_shot_time = 0.0
	player.charge_flash_amount = 0.0

	if was_fully_charged:
		_fire_charged_shot(player)
	else:
		# Released too early - consolation prize instead of nothing.
		_fire_pollen_puff(player)

static func cancel_charge(player: Player) -> void:
	"""Abort any in-progress charge without firing (used when the yellow
	form ends mid-charge). Safe to call even if not currently charging."""
	if not player.is_charging_shot:
		return
	player.is_charging_shot = false
	player.charge_shot_time = 0.0
	player.charge_flash_amount = 0.0

static func _fire_charged_shot(player: Player) -> void:
	player.can_shoot = false
	player.get_node("GunCooldown").start()
	if _spawn_charged_bullet(player):
		PlayerShooting.on_shoot(player)
	# Sequential Shot (white): more charged shots follow right behind.
	PlayerShooting.schedule_follow_ups(player, func(): _spawn_charged_bullet(player))

static func _spawn_charged_bullet(player: Player) -> bool:
	var bullet_type = player.bullet_yellow_scene if player.bullet_yellow_scene else player.bullet_scene
	var bullet = PlayerShooting.create_bullet(bullet_type)
	if not bullet:
		return false

	GameShell.game_root().add_child(bullet)
	# Lets pollen puffs notice this shot flying through them (see
	# bullets/bullet_pollen_puff.gd - they burst into pollen residue).
	bullet.add_to_group("yellow_charged_shot")

	# Configured exactly like a normal shot - damage/speed/pierce/max_distance
	# all come from Stats.get_category("bullet"), i.e. whatever the active
	# transform_yellow modifier currently has them set to. No separate
	# "charge shot" stats to keep in sync with the normal ones; bump the
	# numbers in transform_yellow() and both automatically match.
	PlayerShooting.configure_bullet(bullet)

	# Look: a stinger (placeholder black triangle - StingerLook below)
	# instead of the beam sprite. The bullet rotates to face where it's
	# flying, so the triangle always points forward.
	var sprite := bullet.get_node_or_null("Sprite2D")
	if sprite:
		sprite.visible = false
	bullet.add_child(StingerLook.new())

	if bullet.has_method("start"):
		bullet.start(PlayerShooting.muzzle(player))

	player.player_shot.emit(bullet)
	return true


class StingerLook extends Node2D:
	## Placeholder art for the yellow form's charged shot: a black triangle
	## pointing up (the bullet's forward), with a thin yellow edge so it
	## still shows against the dark background. Swap for real art later.
	const HALF_WIDTH := 2.5
	const LENGTH := 11.0
	const FILL := Color(0, 0, 0)
	const EDGE := Color(1.0, 0.85, 0.2, 0.9)

	func _draw() -> void:
		var tip := Vector2(0, -LENGTH * 0.5)
		var left := Vector2(-HALF_WIDTH, LENGTH * 0.5)
		var right := Vector2(HALF_WIDTH, LENGTH * 0.5)
		var pts := PackedVector2Array([tip, right, left])
		draw_colored_polygon(pts, FILL)
		draw_polyline(PackedVector2Array([tip, right, left, tip]), EDGE, 1.0)

static func _fire_pollen_puff(player: Player) -> void:
	"""Consolation prize for releasing the charge shot too early: a larger,
	slow-moving, pulsating pollen puff (bullets/bullet_pollen_puff.gd) that
	deals no damage but is guaranteed to inflict "pollinated". Configured
	from Stats.get_category("pollen_puff"), same pattern as
	PlayerPollenShot._spawn_one() uses for the "pollen" category."""
	if not player.bullet_pollen_puff_scene:
		return
	player.can_shoot = false
	player.get_node("GunCooldown").start()
	if _spawn_pollen_puff(player):
		PlayerShooting.on_shoot(player)
	# Sequential Shot (white): more puffs follow right behind.
	PlayerShooting.schedule_follow_ups(player, func(): _spawn_pollen_puff(player))

static func _spawn_pollen_puff(player: Player) -> bool:
	if not player.bullet_pollen_puff_scene:
		return false
	var bullet: Node2D = player.bullet_pollen_puff_scene.instantiate()
	if not bullet:
		return false

	# Add to the tree first so _ready() runs, then apply the live
	# Stats-driven values - same reason as _fire_charged_shot() above: the
	# bullet's own _ready() hardcodes fallback stats that would otherwise
	# clobber whatever we set beforehand.
	GameShell.game_root().add_child(bullet)

	var p: Dictionary = Stats.get_category("pollen_puff")
	if bullet.has_method("set_damage"):
		bullet.set_damage(p.get("damage", 1))
	if bullet.has_method("set_speed"):
		bullet.set_speed(p.get("speed", 60.75))
	if "max_distance" in bullet:
		bullet.max_distance = p.get("max_distance", 136.0)
	if "pulse_amplitude" in bullet:
		bullet.pulse_amplitude = p.get("pulse_amplitude", 0.25)
	if "pulse_frequency" in bullet:
		bullet.pulse_frequency = p.get("pulse_frequency", 3.0)
	if "status_effect_chance" in bullet:
		bullet.status_effect_chance = p.get("status_effect_chance", 1.0)

	if bullet.has_method("start"):
		bullet.start(PlayerShooting.muzzle(player))

	player.player_shot.emit(bullet)
	return true
