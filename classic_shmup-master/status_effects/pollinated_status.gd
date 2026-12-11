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
##   - Pollinated enemies take 50% more damage from every hit (Weakening
##     Dust: 55 / 60 / 65%) - damage_taken_mult(), applied in
##     BaseEnemy.take_damage().
##   - When a pollinated enemy dies (from anything), it leaves a small patch
##     of pollen residue (status_effects/pollen_residue.gd, DEATH_RESIDUE_*)
##     where it was - enemies passing through can get pollinated in turn.
##     Widespread Powder makes the patch bigger (x1.25 / 1.5 / 1.75).
##   - Pollination isn't used up by hits. It lasts until the enemy dies,
##     EXCEPT when it comes from Secondary Shot: Pollen, which passes
##     {"duration": seconds} as the apply data (4 / 6 / 7s by level). A
##     timed pollination wears off after that long; another timed hit
##     restarts the countdown but never shortens it, and any lasting
##     pollination (residue, cone, puff...) replaces it for good.
##
## (Removed 2026-12-10: shots bouncing from a pollinated enemy to the next,
## the 50% bonus damage roll, and the Pollen Reach / Spore Scatter stats
## that fed them. Older: pollinated enemies exploding on death.)
class_name PollinatedStatus
extends StatusEffectHandler

const PollenResidue := preload("res://status_effects/pollen_residue.gd")

# Pollinated enemies take this much damage from every hit (1.5 = +50%) -
# the default; Weakening Dust raises it (Stats "pollen"/"pollinated_damage_bonus").
const DAMAGE_TAKEN_MULT := 1.5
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
	"""Newly pollinated. Timed if data has a "duration", lasting otherwise."""
	if enemy.get_node_or_null("PollinatedVisual") == null:
		var visual := PollenVisual.new()
		visual.name = "PollinatedVisual"
		enemy.add_child(visual)
	var duration := float(data.get("duration", 0.0))
	if duration > 0.0:
		_start_timer(enemy, duration)


func on_reapply(enemy: BaseEnemy, data: Dictionary) -> void:
	"""Already pollinated. A lasting one is never cut back to timed; a timed
	one becomes lasting if this hit is lasting, otherwise its countdown is
	restarted (never shortened)."""
	var timer := enemy.get_node_or_null(TIMER_NAME) as Timer
	if timer == null:
		return   # already lasting
	var duration := float(data.get("duration", 0.0))
	if duration <= 0.0:
		timer.stop()   # now lasts until the enemy dies
		timer.name = TIMER_NAME + "_old"
		timer.queue_free()
	elif timer.is_stopped() or timer.time_left < duration:
		timer.start(duration)


func _start_timer(enemy: BaseEnemy, duration: float) -> void:
	var timer := Timer.new()
	timer.name = TIMER_NAME
	timer.one_shot = true   # pauses with the game, like everything else in a level
	enemy.add_child(timer)
	timer.timeout.connect(func():
		if is_instance_valid(enemy):
			enemy.remove_status_effect(STATUS_NAME))
	timer.start(duration)


func damage_taken_mult() -> float:
	return maxf(1.0 + float(Stats.get_stat("pollen", "pollinated_damage_bonus")), DAMAGE_TAKEN_MULT)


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
	# Widespread Powder makes it bigger.
	residue.radius = DEATH_RESIDUE_RADIUS * maxf(float(Stats.get_stat("pollen", "death_residue_mult")), 1.0)
	residue.duration = DEATH_RESIDUE_DURATION
	# Deferred: deaths usually happen mid-physics (area callbacks).
	_place_residue.call_deferred(residue, enemy.global_position)


func _place_residue(residue: Node2D, pos: Vector2) -> void:
	GameShell.game_root().add_child(residue)
	residue.global_position = pos
