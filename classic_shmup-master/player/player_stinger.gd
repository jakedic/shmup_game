## Stinger - two parts.
##
## 1. STINGER MODE (since 2026-12-17) - what the yellow "stinger mode"
##    power-ups give instead of plain invulnerability: Soaring Sting
##    (for the whole jump), Stinging Sphere (when a bubble bounces off you, at
##    most once every 1.5s) and Second Wind (after getting hit - 3s), plus
##    the Residue Refuge alteration
##    (once per pollen patch you enter - player_pollen_haven.gd). While in
##    stinger mode:
##      - you're invulnerable (the same invulnerability as before -
##        PlayerHealth.grant_intangible() / the post-hit blink),
##      - a stinger hangs below the ship (StingerVisual),
##      - the first enemy you touch (with the ship or the stinger tip) takes
##        STINGER_MODE_DAMAGE (3) x the power-up's level (x1.2 / x1.4 / x1.6 -
##        LEVEL_DAMAGE_MULT) and the stinger is used up - it only comes back
##        the next time one of those power-ups puts you in stinger mode.
##    The stinger looks like the yellow form's charged shot - a black
##    triangle (PlayerChargeShot.StingerLook), pointing down.
##    PlayerHealth.note_invulnerability() calls enter_stinger_mode() for the
##    STINGER_MODE_SOURCES. Stinger-mode power alterations
##    (player/power_alterations.gd) on the ability that put you in stinger
##    mode: Severe Stinger (more damage - multiplies with the level bonus),
##    Supplementary Stinging (RECHARGE_TIME after a sting, 1 / 2 / 3 extra
##    stingers shoot out forward, EXTRA_SPREAD_DEG apart, each half damage -
##    only if stinger mode is still running then), Salvation Sting (heals a
##    share of it), Silt Shelter (a long-lasting patch of pollen residue
##    where the sting landed, with a small stinger left in the middle).
##
## (Continuous stinging - 1 damage every 0.25s to anything the ship touched
## while invulnerable, on by default from 2026-12-10 - was REMOVED on
## 2026-12-17: the one-time stinger above is the only sting now. Every
## invulnerability still lasts Stats "player"/"invincibility_mult" (x2) as
## long - applied in PlayerHealth.)
##
## Called every frame from player.gd's _process() as STINGER.update(self, delta).
extends RefCounted

const PowerAlterations := preload("res://player/power_alterations.gd")


# --- Stinger mode ---
const STINGER_MODE_SOURCES := ["yellow_safe_landing", "yellow_bubble_guard", "yellow_second_wind", "residue_refuge"]
const STINGER_MODE_DAMAGE := 3
const LEVEL_DAMAGE_MULT := [1.2, 1.4, 1.6]   # by the stinger-mode power-up's level (1-3)
const RECHARGE_TIME := 0.25            # Supplementary Stinging: the extra stingers fire this long after a sting
const EXTRA_STING_MULT := 0.5          # ...and each does half the sting's damage
const EXTRA_SPREAD_DEG := 30.0         # ...and they fan out this far apart, centered on straight ahead
const SILT_STINGER_SCALE := 0.65       # Silt Shelter: size of the stinger left in its pollen patch (1 = the normal stinger)
const STINGER_OFFSET := Vector2(0, 0)   # where the stinger hangs from, relative to the ship's bottom-center
const STINGER_LENGTH := 11.0            # px (PlayerChargeShot.StingerLook.LENGTH)
const TIP_REACH := 9.0                  # an enemy this close to the stinger tip counts as touched
const MODE_META := "stinger_mode"       # {"until": s, "source": id, "ready": bool}
const VISUAL_META := "stinger_visual"

const PollenResidue := preload("res://status_effects/pollen_residue.gd")


static func is_owned() -> bool:
	return bool(Stats.get_stat("player", "has_stinger"))

static func is_invulnerable(player: Player) -> bool:
	"""Invulnerable from an ability/hit - not mid-jump (the ship is in the
	air then; the landing shockwave handles what it lands on)."""
	if player.is_dashing:
		return false
	return player.is_charge_invincible or player.is_hit_invincible or player.is_post_dash_invincible


# ===== Stinger mode =====

static func enter_stinger_mode(player: Player, source: String, duration: float) -> void:
	"""One of the stinger-mode power-ups just made the ship invulnerable for
	`duration` seconds: stinger mode until then, with a fresh stinger."""
	if duration <= 0.0 or not player.is_alive:
		return
	var now := Time.get_ticks_msec() / 1000.0
	var mode: Dictionary = player.get_meta(MODE_META, {})
	mode["until"] = maxf(float(mode.get("until", 0.0)), now + duration)
	mode["source"] = source
	mode["ready"] = true
	mode["volley_at"] = 0.0
	# Supplementary Stinging: how many extra stingers fire after the sting.
	mode["extra"] = int(PowerAlterations.value(source, "supplementary_stinging", 0.0))
	player.set_meta(MODE_META, mode)

static func in_stinger_mode(player: Player) -> bool:
	var mode: Dictionary = player.get_meta(MODE_META, {})
	return float(mode.get("until", 0.0)) > Time.get_ticks_msec() / 1000.0 and player.is_alive

static func _stinger_base(player: Player) -> Vector2:
	"""Where the stinger hangs from: the bottom-center of the ship."""
	return PlayerShooting.ship_center(player) + Vector2(0, -1) + STINGER_OFFSET

static func _update_stinger_mode(player: Player) -> void:
	var active := in_stinger_mode(player)
	var mode: Dictionary = player.get_meta(MODE_META, {})
	# Supplementary Stinging: RECHARGE_TIME after the sting, the extra
	# stingers shoot out forward - only if stinger mode is still running.
	var now := Time.get_ticks_msec() / 1000.0
	if float(mode.get("volley_at", 0.0)) > 0.0 and now >= float(mode["volley_at"]):
		if active:
			_fire_extra_stingers(player, int(mode.get("extra", 0)), float(mode.get("volley_damage", 0.0)))
		mode["volley_at"] = 0.0
		player.set_meta(MODE_META, mode)
	var ready: bool = active and bool(mode.get("ready", false))
	_show_visual(player, ready)
	if not ready:
		return
	var target := _stinger_target(player)
	if target == null:
		return
	# Used up - back only when stinger mode starts again.
	mode["ready"] = false
	player.set_meta(MODE_META, mode)
	_show_visual(player, false)
	var src := String(mode.get("source", ""))
	# Silt Shelter: a long-lasting patch of pollen residue where the sting landed.
	var silt := PowerAlterations.value(src, "silt_shelter", 0.0)
	if silt > 0.0:
		var patch: Node2D = PollenResidue.new()
		patch.duration = PollenResidue.DURATION * silt
		patch.set_meta("residue_refuge_used", true)   # can't set off Residue Refuge (player_pollen_haven.gd)
		# The stinger left behind in the middle of it: the same black
		# triangle as the stinger, smaller, pointing down. It goes when
		# the patch does.
		var left_stinger: Node2D = PlayerChargeShot.StingerLook.new()
		left_stinger.rotation = PI
		left_stinger.scale = Vector2.ONE * SILT_STINGER_SCALE
		left_stinger.z_index = 1
		patch.add_child(left_stinger)
		GameShell.game_root().add_child(patch)
		patch.global_position = target.global_position
	if target.has_method("take_damage"):
		var mult := maxf(float(Stats.get_stat("player", "stinger_damage_mult")), 1.0)
		# The stinger-mode power-up's own level: x1.2 / x1.4 / x1.6.
		var lv := Stats.get_powerup_level(src) if src.begins_with("yellow_") else 0
		if lv > 0:
			mult *= float(LEVEL_DAMAGE_MULT[clampi(lv, 1, 3) - 1])
		mult *= PowerAlterations.value(src, "severe_stinger", 1.0)   # Severe Stinger
		# Supplementary Stinging: line up the extra stingers (half damage each).
		if int(mode.get("extra", 0)) > 0:
			mode["volley_at"] = now + RECHARGE_TIME
			mode["volley_damage"] = STINGER_MODE_DAMAGE * mult * EXTRA_STING_MULT
			player.set_meta(MODE_META, mode)
		var dmg := PlayerPowerUps.whole_damage("stinger_mode", STINGER_MODE_DAMAGE * mult)
		if dmg > 0:
			target.take_damage(dmg, {"source": "stinger"})
			var heal_frac := PowerAlterations.value(src, "salvation_sting", 0.0)   # Salvation Sting
			if heal_frac > 0.0:
				var heal := PlayerPowerUps.whole_damage("salvation_sting", dmg * heal_frac)
				if heal > 0:
					PlayerHealth.heal(player, heal)
	elif target.has_method("explode"):
		target.explode()

static func _fire_extra_stingers(player: Player, count: int, damage: float) -> void:
	"""Supplementary Stinging: `count` stingers shoot out forward,
	EXTRA_SPREAD_DEG apart and centered on straight ahead (1 = straight up,
	2 = 15 degrees either side, 3 = 30 left / straight / 30 right). Each one
	is a normal shot with the stinger look, doing `damage`."""
	if count <= 0 or player.bullet_scene == null:
		return
	var speed = Stats.get_stat("bullet", "speed")
	for i in count:
		var angle := deg_to_rad(EXTRA_SPREAD_DEG * (i - (count - 1) * 0.5))
		var bullet = PlayerShooting.create_bullet(player.bullet_scene)
		if bullet == null:
			return
		GameShell.game_root().add_child(bullet)
		if speed != null and bullet.has_method("set_speed"):
			bullet.set_speed(float(speed))
		if bullet.has_method("set_damage"):
			bullet.set_damage(PlayerPowerUps.whole_damage("supplementary_stinging", damage))
		var sprite := bullet.get_node_or_null("Sprite2D")
		if sprite:
			sprite.visible = false
		bullet.add_child(PlayerChargeShot.StingerLook.new())
		bullet.start(PlayerShooting.muzzle(player), Vector2.UP.rotated(angle))

static func _stinger_target(player: Player) -> Node2D:
	"""First living enemy the ship overlaps, or that's at the stinger tip."""
	var touching := _touching_enemies(player)
	if not touching.is_empty():
		return touching[0]
	var tip := _stinger_base(player) + Vector2(0, STINGER_LENGTH)
	for enemy in player.get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(enemy) or not (enemy is Node2D) or enemy.is_queued_for_deletion():
			continue
		if "is_alive" in enemy and not enemy.is_alive:
			continue
		if tip.distance_to(enemy.global_position) <= TIP_REACH:
			return enemy
	return null

static func _show_visual(player: Player, on: bool) -> void:
	var v = player.get_meta(VISUAL_META, null)
	if v == null or not is_instance_valid(v):
		if not on:
			return
		v = StingerVisual.new()
		v.follow = player
		GameShell.game_root().add_child(v)
		player.set_meta(VISUAL_META, v)
	v.visible = on
	if on:
		v.global_position = _stinger_base(player)


# ===== Touching enemies =====

static func _touching_enemies(player: Player) -> Array:
	var out: Array = []
	for area in player.get_overlapping_areas():
		if not is_instance_valid(area) or area.is_queued_for_deletion():
			continue
		if not (area.is_in_group("enemies") or area.is_in_group("enemy")):
			continue
		if "is_alive" in area and not area.is_alive:
			continue
		out.append(area)
	return out

static func update(player: Player, _delta: float) -> void:
	_update_stinger_mode(player)
	# Undo a jump-cooldown pause left over from the old continuous stinging.
	var cooldown: Timer = player.dash_cooldown_timer
	if cooldown and cooldown.paused and bool(player.get_meta("stinger_paused_cooldown", false)):
		cooldown.paused = false
		player.set_meta("stinger_paused_cooldown", false)


## The stinger hanging below the ship in stinger mode: the yellow form's
## charged-shot stinger (PlayerChargeShot.StingerLook - a black triangle with
## a thin yellow edge), pointing down, with a slight sway.
class StingerVisual extends Node2D:
	var follow: Node2D = null   # the player - gone with it
	var _t := 0.0

	func _ready() -> void:
		z_index = 10   # just under the ship (Player.PLAYER_Z_INDEX 11)
		var look: Node2D = PlayerChargeShot.StingerLook.new()
		look.rotation = PI                                         # point down
		look.position = Vector2(0, PlayerChargeShot.StingerLook.LENGTH * 0.5)   # hang from its base
		add_child(look)

	func _process(delta: float) -> void:
		if not is_instance_valid(follow):
			queue_free()
			return
		_t += delta
		rotation = sin(_t * 6.0) * 0.12
