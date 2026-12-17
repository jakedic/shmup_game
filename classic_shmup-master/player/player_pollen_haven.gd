## Residue Refuge - pollen residue (group "pollen_residue",
## status_effects/pollen_residue.gd) that puts you in stinger mode. Was the
## "Pollen Haven" yellow power-up (yellow_pollen_haven, retired 2026-12-17)
## and is now a Pollen + Yellow power alteration.
##
## Called every frame from player.gd's _process() as POLLEN_HAVEN.update(self).
extends RefCounted

const PowerAlterations := preload("res://player/power_alterations.gd")

## Residue Refuge (since 2026-12-17): stepping into a pollen patch puts you
## in STINGER MODE (player/player_stinger.gd - invulnerable, with a stinger
## that stings the first enemy you touch for 3) - ONCE per patch. Staying in
## the same patch doesn't refresh it; only entering a different patch does.
## As a power alteration (player/power_alterations.gd) only patches left by
## the ability it's attached to count (patch.source_id), and its level sets
## how long stinger mode lasts (0.5 / 0.75 / 1s before the x2 on all
## invulnerability = 1 / 1.5 / 2s). The old power-up (Stats
## "player"/"has_pollen_haven") makes every patch count (1s).
const USED_META := "residue_refuge_used"   # set on a patch once it has given stinger mode
const OLD_POWERUP_DURATION := 0.5

static func is_in_residue(player: Node2D) -> bool:
	for patch in player.get_tree().get_nodes_in_group("pollen_residue"):
		if is_instance_valid(patch) and player.global_position.distance_to(patch.global_position) <= float(patch.radius):
			return true
	return false

static func _refuge_duration(patch: Node) -> float:
	"""Stinger-mode time this patch gives (before the x2), 0 if it doesn't."""
	var best := 0.0
	if bool(Stats.get_stat("player", "has_pollen_haven")):
		best = OLD_POWERUP_DURATION
	var src: String = String(patch.get("source_id")) if patch.get("source_id") != null else ""
	if src != "" and PowerAlterations.level(src, "residue_refuge") > 0:
		best = maxf(best, PowerAlterations.value(src, "residue_refuge", 0.0))
	return best

static func update(player: Player) -> void:
	if not player.is_alive:
		return
	for patch in player.get_tree().get_nodes_in_group("pollen_residue"):
		if not is_instance_valid(patch) or patch.is_queued_for_deletion() or patch.has_meta(USED_META):
			continue
		if player.global_position.distance_to(patch.global_position) > float(patch.radius):
			continue
		var duration := _refuge_duration(patch)
		if duration <= 0.0:
			continue
		patch.set_meta(USED_META, true)   # this patch won't do it again
		PlayerHealth.grant_intangible(player, duration, "residue_refuge")
