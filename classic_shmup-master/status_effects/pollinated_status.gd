# pollinated_status.gd
## Behavior for the "pollinated" status condition (see
## status_effects/status_effect_registry.gd).
##
## Inflicted by pollen bullets / puffs / residue / Cross-Pollination etc. via
## Bullet's generic status_effect_name / status_effect_chance /
## status_effect_data, or
## apply_status_effect() directly - this handler doesn't care where it came
## from.
##
## Rules (reworked 2026-12-10):
##   - Pollinated enemies take 25% more damage from every hit (Debilitating
##     Dust: 27.5 / 30 / 32.5%) - damage_taken_mult(), applied in
##     BaseEnemy.take_damage().
##   - Pollinated enemies also DEAL 25% less damage to the player
##     (OUTGOING_DAMAGE_MULT) - bullets they fire while pollinated, their
##     lasers, blasts and ramming. See weakens() / tag_shot() below and
##     PlayerHealth.take_damage(). (Added 2026-12-17.)
##   - When a pollinated enemy dies (from anything), it leaves a small patch
##     of pollen residue (status_effects/pollen_residue.gd, DEATH_RESIDUE_*)
##     where it was - enemies passing through can get pollinated in turn.
##     Widespread Powder makes the patch bigger (x1.25 / 1.5 / 1.75).
##   - Pollination isn't used up by hits, but it WEARS OFF (since 2026-12-17
##     every pollination does, not just Secondary Shot: Pollen Pellets'). It
##     lasts Stats "pollen"/"pollination_duration" seconds - 4s normally,
##     6 / 7s with Pollen Pellets at level 2 / 3 - or whatever {"duration"}
##     the apply data passes. Getting pollinated again restarts the
##     countdown but never shortens it. Power Pollen (alteration) on the
##     ability that pollinated it makes it last longer.
##
## (Removed 2026-12-10: shots bouncing from a pollinated enemy to the next,
## the 50% bonus damage roll, and the Pollen Reach / Spore Scatter stats
## that fed them. Older: pollinated enemies exploding on death.)
class_name PollinatedStatus
extends StatusEffectHandler

const PollenResidue := preload("res://status_effects/pollen_residue.gd")
const PowerAlterations := preload("res://player/power_alterations.gd")
# Power alterations on the ability that pollinated the enemy (data "source"):
#   Debilitating Dust - more damage taken (damage_taken_mult_for()),
#   Pervasive Powder  - bigger death residue (on_owner_died()),
#   Power Pollen      - timed pollination lasts longer (_duration()).

# Pollinated enemies take this much damage from every hit (1.25 = +25%) -
# the default; Debilitating Dust raises it (Stats "pollen"/"pollinated_damage_bonus").
const DAMAGE_TAKEN_MULT := 1.25
# ...and deal this much of their normal damage to the player (0.75 = -25%).
const OUTGOING_DAMAGE_MULT := 0.75
const SHOT_META := "pollinated_shot"   # on an enemy bullet fired while its shooter was pollinated
# The patch of pollen a pollinated enemy leaves when it dies (smaller than
# the normal RADIUS 26 patch).
const DEATH_RESIDUE_RADIUS := 14.0
const DEATH_RESIDUE_DURATION := 2.5

# Old default used by PollenExplosionVisual (still used for small pollen
# bursts) - unrelated to the bounce radius.
const EXPLOSION_RADIUS := 40.0

const STATUS_NAME := "pollinated"   # same as StatusEffects.POLLINATED
const TIMER_NAME := "PollinatedTimer"


func on_apply(enemy: BaseEnemy, data: Dictionary) -> void:
	"""Newly pollinated - wears off after _duration(data) seconds."""
	if enemy.get_node_or_null("PollinatedVisual") == null:
		var visual := PollenVisual.new()
		visual.name = "PollinatedVisual"
		enemy.add_child(visual)
	var duration := _duration(data)
	if duration > 0.0:
		_start_timer(enemy, duration)
	# Debilitating Dust: the next hit on this newly pollinated enemy does
	# +0.5 (BaseEnemy.take_damage()).
	if PowerAlterations.value(String(data.get("source", "")), "debilitating_dust", 0.0) > 0.0:
		enemy.set_meta(BaseEnemy.DUST_FIRST_HIT_META, true)


func on_reapply(enemy: BaseEnemy, data: Dictionary) -> void:
	"""Already pollinated: restart the countdown (never shortened)."""
	var duration := _duration(data)
	var timer := enemy.get_node_or_null(TIMER_NAME) as Timer
	if timer == null:
		_start_timer(enemy, duration)
	elif timer.is_stopped() or timer.time_left < duration:
		timer.start(duration)


func _duration(data: Dictionary) -> float:
	"""How long this pollination lasts: the apply data's "duration", else the
	same time as Pollen Pellets (Stats "pollen"/"pollination_duration": 4s,
	6 / 7s with Pollen Pellets Lv2 / 3) - with Power Pollen on top."""
	var duration := float(data.get("duration", 0.0))
	if duration <= 0.0:
		duration = maxf(float(Stats.get_stat("pollen", "pollination_duration")), 0.1)
	return duration * PowerAlterations.value(String(data.get("source", "")), "power_pollen", 1.0)


func _start_timer(enemy: BaseEnemy, duration: float) -> void:
	var timer := Timer.new()
	timer.name = TIMER_NAME
	timer.one_shot = true   # pauses with the game, like everything else in a level
	enemy.add_child(timer)
	timer.timeout.connect(func():
		if is_instance_valid(enemy):
			enemy.remove_status_effect(STATUS_NAME))
	timer.start(duration)


# ===== Pollinated enemies deal less damage =====

static func weakens(from: Node) -> bool:
	"""True if damage coming from `from` should be cut by OUTGOING_DAMAGE_MULT:
	an enemy bullet/blast tagged by tag_shot() (its shooter was pollinated
	when it fired), a pollinated enemy itself (lasers, ramming), or a boss
	with any pollinated piece (pollination_pieces() - same idea as Sticky)."""
	if from == null or not is_instance_valid(from):
		return false
	if from.has_meta(SHOT_META):
		return bool(from.get_meta(SHOT_META))
	if from is BaseEnemy and (from as BaseEnemy).has_status_effect(STATUS_NAME):
		return true
	if from.has_method("pollination_pieces"):
		for piece in from.pollination_pieces():
			if is_instance_valid(piece) and piece is BaseEnemy and piece.has_status_effect(STATUS_NAME):
				return true
	return false

static func tag_shot(shot: Node, shooter: Node) -> void:
	"""Call when an enemy fires something: remembers whether the shooter was
	pollinated right then, so the shot does less damage even if the shooter
	dies or the pollination wears off before it lands."""
	if is_instance_valid(shot) and weakens(shooter):
		shot.set_meta(SHOT_META, true)

static func outgoing_mult(from: Node) -> float:
	return OUTGOING_DAMAGE_MULT if weakens(from) else 1.0


func damage_taken_mult() -> float:
	return maxf(1.0 + float(Stats.get_stat("pollen", "pollinated_damage_bonus")), DAMAGE_TAKEN_MULT)


func damage_taken_mult_for(enemy: BaseEnemy) -> float:
	# Debilitating Dust on the ability that pollinated this enemy.
	var dust := PowerAlterations.value(source_of(enemy, STATUS_NAME), "debilitating_dust", 0.0)
	return maxf(damage_taken_mult(), 1.0 + dust)


func on_remove(enemy: BaseEnemy) -> void:
	for node_name in ["PollinatedVisual", TIMER_NAME]:
		var node := enemy.get_node_or_null(node_name)
		if node:
			node.queue_free()


func on_owner_died(enemy: BaseEnemy, _context: Dictionary) -> void:
	"""Leave a small circle of pollen residue where the enemy died."""
	if not is_instance_valid(enemy) or not enemy.is_inside_tree():
		return
	var residue = PollenResidue.new()
	# Pervasive Powder makes it bigger - the old power-up stat, or the
	# alteration on the ability that pollinated this enemy.
	var source := source_of(enemy, STATUS_NAME)
	var mult := maxf(float(Stats.get_stat("pollen", "death_residue_mult")),
		PowerAlterations.value(source, "pervasive_powder", 1.0))
	residue.radius = DEATH_RESIDUE_RADIUS * maxf(mult, 1.0)
	residue.duration = DEATH_RESIDUE_DURATION
	residue.source_id = source   # its pollen still counts as that ability's
	# Deferred: deaths usually happen mid-physics (area callbacks).
	_place_residue.call_deferred(residue, enemy.global_position)


func _place_residue(residue: Node2D, pos: Vector2) -> void:
	GameShell.game_root().add_child(residue)
	residue.global_position = pos
