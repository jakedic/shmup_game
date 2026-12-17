## Stinger - two parts.
##
## 1. STINGER MODE (since 2026-12-17) - what the yellow "stinger mode"
##    power-ups give instead of plain invulnerability: Secure Splashdown
##    (for the whole jump), Safety Sphere (when a bubble bounces off you, at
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
##        the next time one of those power-ups puts you in stinger mode
##        (or, with Supplementary Stinging, after RECHARGE_TIME, at half damage).
##    The stinger looks like the yellow form's charged shot - a black
##    triangle (PlayerChargeShot.StingerLook), pointing down.
##    PlayerHealth.note_invulnerability() calls enter_stinger_mode() for the
##    STINGER_MODE_SOURCES. Stinger-mode power alterations
##    (player/power_alterations.gd) on the ability that put you in stinger
##    mode: Severe Stinger (more damage - multiplies with the level bonus),
##    Supplementary Stinging (1 / 2 / 3 extra stings, each half damage,
##    0.25s to come back), Salvation Sting (heals a share of it); Silt
##    Shelter is in PlayerHealth.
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
const RECHARGE_TIME := 0.25            # Supplementary Stinging: an extra sting comes back after this
const EXTRA_STING_MULT := 0.5          # ...and does half damage
const STINGER_OFFSET := Vector2(0, 0)   # where the stinger hangs from, relative to the ship's bottom-center
const STINGER_LENGTH := 11.0            # px (PlayerChargeShot.StingerLook.LENGTH)
const TIP_REACH := 9.0                  # an enemy this close to the stinger tip counts as touched
const MODE_META := "stinger_mode"       # {"until": s, "source": id, "ready": bool}
const VISUAL_META := "stinger_visual"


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
	mode["half"] = false
	mode["recharge_at"] = 0.0
	# Supplementary Stinging: extra stings after the first.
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
	# Supplementary Stinging: an extra sting comes back after RECHARGE_TIME.
	var now := Time.get_ticks_msec() / 1000.0
	if active and not bool(mode.get("ready", false)) and float(mode.get("recharge_at", 0.0)) > 0.0 \
			and now >= float(mode["recharge_at"]):
		mode["ready"] = true
		mode["recharge_at"] = 0.0
		player.set_meta(MODE_META, mode)
	var ready: bool = active and bool(mode.get("ready", false))
	_show_visual(player, ready)
	if not ready:
		return
	var target := _stinger_target(player)
	if target == null:
		return
	# Used up - back only when stinger mode starts again (or, with extra
	# stings left from Supplementary Stinging, after RECHARGE_TIME).
	var half := bool(mode.get("half", false))
	mode["ready"] = false
	if int(mode.get("extra", 0)) > 0:
		mode["extra"] = int(mode["extra"]) - 1
		mode["recharge_at"] = now + RECHARGE_TIME
		mode["half"] = true
	player.set_meta(MODE_META, mode)
	_show_visual(player, false)
	var src := String(mode.get("source", ""))
	if target.has_method("take_damage"):
		var mult := maxf(float(Stats.get_stat("player", "stinger_damage_mult")), 1.0)
		# The stinger-mode power-up's own level: x1.2 / x1.4 / x1.6.
		var lv := Stats.get_powerup_level(src) if src.begins_with("yellow_") else 0
		if lv > 0:
			mult *= float(LEVEL_DAMAGE_MULT[clampi(lv, 1, 3) - 1])
		mult *= PowerAlterations.value(src, "severe_stinger", 1.0)   # Severe Stinger
		if half:
			mult *= EXTRA_STING_MULT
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
