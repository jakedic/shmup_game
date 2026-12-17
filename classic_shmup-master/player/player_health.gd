extends RefCounted
class_name PlayerHealth

## Handles shield/damage/healing, death and revive, and the enemy-collision
## response (dash damage vs. taking damage vs. dash invincibility - see
## is_invincible()). Called from player.gd as e.g.
## PlayerHealth.take_damage(self, 1).
##
## set_shield() is NOT here - it has to stay directly on player.gd's own
## setter (the `set = set_shield` property) or it causes infinite
## recursion. See the comment on set_shield() in player.gd.

# After a hit the player can't be hurt again for this long, and blinks the
# whole time (the side-panel portrait also shows the nervous face for it).
const HIT_INVINCIBILITY_DURATION := 1.0
const HIT_BLINK_INTERVAL := 0.07     # seconds per half-blink
const HIT_BLINK_ALPHA := 0.25        # how see-through the ship gets on the "off" beat

# Armor (gray Plating power-up, Stats "player"/"armor") can never take a hit
# below this much damage - otherwise armor 1 would make the player immune to
# every 1-damage enemy bullet.
const ARMOR_MIN_DAMAGE := 1

const PlayerHoneycombs := preload("res://player/player_honeycombs.gd")
const PlayerHoneyPowers := preload("res://player/player_honey_powers.gd")

static func take_damage(player: Player, damage_amount: int = 1, from: Node = null) -> void:
	"""Take damage from enemies or hazards. `from` = what dealt it (the enemy,
	or its bullet/blast) - a pollinated enemy deals 25% less
	(PollinatedStatus.weakens())."""
	if not player.is_alive:
		return
	# Still blinking from the last hit - ignore.
	if player.is_hit_invincible:
		return
	# Yellow form just finished charging its shot (PlayerChargeShot).
	if player.is_charge_invincible:
		return
	# Pollinated enemies (and shots they fired while pollinated) deal 25% less.
	# Health is whole numbers, so the fraction is averaged over hits
	# (1-damage shots: 1, 1, 1, 0...). A hit cut to 0 does nothing at all.
	if PollinatedStatus.weakens(from):
		damage_amount = PlayerPowerUps.whole_damage("pollinated_enemy_hit", damage_amount * PollinatedStatus.OUTGOING_DAMAGE_MULT)
		if damage_amount <= 0:
			return
	# Orange honeycombs: one breaks instead and the hit does nothing.
	if PlayerHoneycombs.try_block_hit(player):
		return

	var armor: float = float(Stats.get_stat("player", "armor"))
	if armor > 0.0:
		# Fractional armor (Impenetrable Plating Lv2 = 1.5) is averaged over
		# hits - 1, 2, 1, 2... - the same way fractional damage is.
		var soak := PlayerPowerUps.whole_damage("armor", armor)
		damage_amount = maxi(damage_amount - soak, mini(damage_amount, ARMOR_MIN_DAMAGE))

	# Cloaking Comb (alteration): less damage for each honeycomb held from
	# an ability that has it. (Normally a honeycomb blocks the hit outright -
	# see try_block_hit() above - so this only matters for hits that get
	# through.) Never below 1, capped at 50% off.
	var cloak := PlayerHoneycombs.damage_reduction(player)
	if cloak > 0.0 and damage_amount > 0:
		var reduced := PlayerPowerUps.whole_damage("cloaking_comb", damage_amount * (1.0 - minf(cloak, 0.5)))
		damage_amount = maxi(reduced, 1)

	player.shield -= damage_amount
	player.time_since_last_damage = 0.0

	# Visual feedback
	flash_damage(player)
	GameShell.shake_screen()

	# Getting hit drops the score multiplier one step (see base_level.gd).
	GameShell.multiplier_on_player_hit()

	if player.is_alive:
		start_hit_invincibility(player)
		GameShell.on_player_hit(hit_invincibility_duration())
		# Waxy Reconstruction (orange): a honeycomb after every hit taken.
		PlayerHoneyPowers.grant_comb(player, float(Stats.get_stat("honey", "waxy_comb_mult")), "hive_waxy_reconstruction")

static func hit_invincibility_duration() -> float:
	"""Seconds of invulnerability after a hit: HIT_INVINCIBILITY_DURATION by
	default, longer with the yellow Second Wind power-up (Stats
	"player"/"hit_invincibility_duration")."""
	return float(Stats.get_stat("player", "hit_invincibility_duration")) * invincibility_mult()

static func invincibility_mult() -> float:
	"""Stinger power-up: every invulnerability lasts this many times longer
	(1 without it)."""
	return maxf(float(Stats.get_stat("player", "invincibility_mult")), 1.0)

static func grant_intangible(player: Player, duration: float, source: String = "") -> void:
	"""Ignore all damage (bullets + ship contact) for `duration` seconds,
	with the ship blinking blue like the jump (PlayerVisuals.update_form_tint()).
	Shares the is_charge_invincible flag with the full-charge invulnerability.
	A new grant never cuts an existing, longer one short. `source` = the
	ability that granted it (Secure Splashdown, Safety Sphere...), for power
	alterations - see note_invulnerability()."""
	if duration <= 0.0 or not player.is_alive:
		return
	duration *= invincibility_mult()
	var now := Time.get_ticks_msec() / 1000.0
	var until := now + duration
	note_invulnerability(player, source, duration)
	if player.is_charge_invincible and float(player.get_meta("intangible_until", 0.0)) >= until:
		return
	player.set_meta("intangible_until", until)
	player.is_charge_invincible = true
	player._charge_invincible_token += 1
	var token: int = player._charge_invincible_token
	# process_always = false: pausing the game pauses the countdown too.
	player.get_tree().create_timer(duration, false).timeout.connect(func():
		if is_instance_valid(player) and player._charge_invincible_token == token:
			player.is_charge_invincible = false
	)

# ===== Which ability made you invulnerable (power alterations) =====
# Invulnerability-type abilities (Secure Splashdown, Safety Sphere, Second
# Wind) note when they make the ship invulnerable, so their alterations only
# work during THEIR invulnerability: Severe Stinger / Salvation Sting
# (player_stinger.gd) and Silt Shelter (here). Kept as a meta dict
# source -> time (s, Time.get_ticks_msec) it runs out.
const INVULN_META := "invuln_sources"
const PowerAlterations := preload("res://player/power_alterations.gd")
const PollenResidue := preload("res://status_effects/pollen_residue.gd")

static func note_invulnerability(player: Player, source: String, duration: float) -> void:
	if source == "" or duration <= 0.0:
		return
	var now := Time.get_ticks_msec() / 1000.0
	var sources: Dictionary = player.get_meta(INVULN_META, {})
	sources[source] = maxf(float(sources.get(source, 0.0)), now + duration)
	player.set_meta(INVULN_META, sources)
	# Stinger mode (Secure Splashdown, Safety Sphere, Second Wind): a fresh
	# stinger under the ship - player/player_stinger.gd. (Loaded at runtime:
	# player_stinger.gd uses PlayerHealth.)
	var stinger = load("res://player/player_stinger.gd")
	if source in stinger.STINGER_MODE_SOURCES:
		stinger.enter_stinger_mode(player, source, duration)
	# Silt Shelter: a circle of pollen residue where you entered stinger mode.
	var silt := PowerAlterations.value(source, "silt_shelter", 0.0)
	if silt > 0.0:
		var patch: Node2D = PollenResidue.new()
		patch.duration = PollenResidue.DURATION * silt
		patch.set_meta("residue_refuge_used", true)   # can't set off Residue Refuge (player_pollen_haven.gd)
		GameShell.game_root().add_child(patch)
		patch.global_position = player.global_position

static func invulnerability_sources(player: Player) -> Array:
	"""Abilities whose invulnerability is running right now."""
	var now := Time.get_ticks_msec() / 1000.0
	var out: Array = []
	var sources: Dictionary = player.get_meta(INVULN_META, {})
	for s in sources:
		if float(sources[s]) > now:
			out.append(s)
	return out

static func start_hit_invincibility(player: Player) -> void:
	"""Blink and ignore all damage for hit_invincibility_duration() seconds."""
	player.is_hit_invincible = true
	if is_instance_valid(player._hit_blink_tween):
		player._hit_blink_tween.kill()
	# Blink by fading the ship in/out (alpha only, so it doesn't fight the
	# red hit flash / dash tint, which change the colour).
	var tween := player.create_tween()
	tween.set_loops()
	tween.tween_property(player, "modulate:a", HIT_BLINK_ALPHA, HIT_BLINK_INTERVAL)
	tween.tween_property(player, "modulate:a", 1.0, HIT_BLINK_INTERVAL)
	player._hit_blink_tween = tween
	# Second Wind (when switched on) is the ability behind this one.
	if Stats.get_powerup_level("yellow_second_wind") > 0:
		note_invulnerability(player, "yellow_second_wind", hit_invincibility_duration())
	# process_always = false so pausing the game pauses the countdown too.
	var timer := player.get_tree().create_timer(hit_invincibility_duration(), false)
	timer.timeout.connect(func():
		if is_instance_valid(player) and tween == player._hit_blink_tween:
			end_hit_invincibility(player)
	)

static func end_hit_invincibility(player: Player) -> void:
	player.is_hit_invincible = false
	if is_instance_valid(player._hit_blink_tween):
		player._hit_blink_tween.kill()
	player._hit_blink_tween = null
	player.modulate.a = 1.0

static func flash_damage(player: Player) -> void:
	"""Visual feedback when taking damage"""
	var original_color = player.modulate
	player.modulate = Color.RED

	var timer = player.get_tree().create_timer(0.1)
	# Restore the colour but keep whatever alpha the hit blink is on.
	timer.timeout.connect(func(): player.modulate = Color(original_color, player.modulate.a))

static func heal(player: Player, amount: int) -> void:
	"""Heal the player"""
	if not player.is_alive:
		return

	var old_shield = player.shield
	player.shield = min(player.shield + amount, player.max_shield)

	if player.shield > old_shield:
		player.player_healed.emit(player.shield - old_shield)
		# Lifetime count for permanent upgrade requirements (upgrades.gd).
		GameProgress.add_stat("health_healed", player.shield - old_shield)

		# Visual feedback
		player.modulate = Color.GREEN
		var timer = player.get_tree().create_timer(0.2)
		timer.timeout.connect(func(): player.modulate = player.player_color)

static func process_shield_regen(player: Player, delta: float) -> void:
	"""Process automatic shield regeneration"""
	if player.shield_regen_rate > 0 and player.shield < player.max_shield:
		player.time_since_last_damage += delta

		if player.time_since_last_damage >= player.shield_regen_delay:
			player.shield += int(player.shield_regen_rate * delta)
			player.shield = min(player.shield, player.max_shield)

static func die(player: Player) -> void:
	"""Handle player death"""
	if not player.is_alive:
		return

	player.is_alive = false
	player.hide()
	player.died.emit()

	# Custom death behavior
	custom_die(player)

static func custom_die(player: Player) -> void:
	"""Override this for custom death behavior"""
	pass

static func revive(player: Player) -> void:
	"""Revive the player"""
	if not player.is_alive:
		player.is_alive = true
		player.initialize_player()

static func on_area_entered(player: Player, area: Area2D) -> void:
	"""Handle collision with enemies"""
	if area.is_in_group("enemies"):
		handle_enemy_collision(player, area)

## Damage an enemy takes when the ship flies into it (armor applies).
const CONTACT_DAMAGE_TO_ENEMY := 2

static func handle_enemy_collision(player: Player, area: Area2D) -> void:
	"""Handle collision with enemy"""

	# Check if we're dashing and should damage enemies instead of taking damage
	if player.is_dashing and player.do_dash_damage_to_enemies:
		var damage_dealt = false

		if area.has_method("take_damage"):
			area.take_damage(player.dash_damage_amount)
			damage_dealt = true
		elif area.has_method("explode"):
			area.explode()
			damage_dealt = true

		# Optional: Apply knockback to enemy
		if area.has_method("apply_knockback") and damage_dealt:
			var knockback_direction = (area.global_position - player.global_position).normalized()
			area.apply_knockback(knockback_direction, player.dash_speed * 0.5)

		# Optional: Add visual feedback for damaging enemies during dash
		if damage_dealt:
			if player.has_node("DashDamageParticles"):
				player.get_node("DashDamageParticles").global_position = area.global_position
				player.get_node("DashDamageParticles").emitting = true

			# Optional screen shake effect
			if player.get_tree().has_group("camera"):
				player.get_tree().call_group("camera", "add_trauma", 0.3)

		# Return early - player doesn't take damage during dash
		return

	# Dash invincibility (see is_invincible()) covers ship contact too, not
	# just enemy bullets - the ship just passes through harmlessly: no
	# damage to the player, and (unlike the do_dash_damage_to_enemies branch
	# above) no forced kill either, since the player isn't choosing to ram
	# it, just surviving contact with it.
	if is_invincible(player):
		return

	# Normal collision handling: the player takes damage, and the enemy takes
	# CONTACT_DAMAGE_TO_ENEMY (through its armor) instead of always exploding -
	# so tough or armored enemies survive being flown into. (Changed
	# 2026-11-06; it used to be an instant kill via explode().)
	if area.has_method("take_damage"):
		area.take_damage(CONTACT_DAMAGE_TO_ENEMY, {"source": "ship_contact"})
	elif area.has_method("explode"):
		area.explode()

	# Take damage
	take_damage(player, 4.0, area)

static func is_invincible(player: Player) -> bool:
	"""True while the player should take no damage from enemy ship contact -
	either mid-dash with dash_invincible active, or during the brief grace
	window right after the dash ends (post_dash_invincibility_duration, see
	PlayerMovement.on_dash_end()/_begin_post_dash_grace()). Enemy bullets are
	handled separately/physically (collision layer toggle in
	player_movement.gd), but ship contact is detected through the player's
	own Area2D, so it needs this explicit check instead."""
	# Every dash is a jump now, so the ship is untouchable for the whole
	# dash (not just with dash_invincible) - see PlayerMovement.start_dash().
	return player.is_dashing or player.is_post_dash_invincible or player.is_landing_grace or player.is_hit_invincible or player.is_charge_invincible
