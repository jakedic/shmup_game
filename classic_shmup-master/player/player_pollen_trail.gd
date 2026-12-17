# player_pollen_trail.gd
## "Pollen Path" yellow power-up (player/player_powerups.gd -
## yellow_pollen_trail). Since 2026-12-17: every shot the ship fires has a
## DROP_CHANCE (10%) chance to leave a patch of pollen residue
## (status_effects/pollen_residue.gd) right where the ship is. "A shot" =
## one firing of the current form's main shot (PlayerShooting.on_shoot()
## calls on_shot_fired() once per shot - Sequential Shot follow-ups and
## secondary shots don't roll again).
##
## (It used to drop a patch about once a second while moving, just behind
## the ship. update() is still called every frame from player.gd's
## _process() but now only cleans up the old state.)
##
## Each patch pollinates every enemy passing through, and lasts BASE_DURATION
## x the power-up's level multiplier (Stats "pollen"/"trail_duration_mult":
## 0 = off, 1 / 1.25 / 1.5 at levels 1 / 2 / 3).
extends RefCounted

const POLLEN_RESIDUE_SCRIPT := preload("res://status_effects/pollen_residue.gd")

const DROP_CHANCE := 0.1       # per shot fired
const PATCH_RADIUS := 20.0
const BASE_DURATION := 2.5     # seconds at level 1 (same as the yellow form's residue)

const META := "pollen_trail_state"   # old per-frame state - removed if still there


static func on_shot_fired(player: Node2D) -> void:
	var mult: float = float(Stats.get_stat("pollen", "trail_duration_mult"))
	if mult <= 0.0 or not is_instance_valid(player) or randf() >= DROP_CHANCE:
		return
	var patch: Node2D = POLLEN_RESIDUE_SCRIPT.new()
	patch.radius = PATCH_RADIUS
	patch.duration = BASE_DURATION * mult
	patch.source_id = "yellow_pollen_trail"   # for power alterations
	GameShell.game_root().add_child(patch)
	patch.global_position = player.global_position


static func update(player: Node2D) -> void:
	if player.has_meta(META):
		player.remove_meta(META)
