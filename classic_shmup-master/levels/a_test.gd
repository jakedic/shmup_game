# a_test.gd
#
# Scratch level. Right now: a blank level for testing the Abilities menu.
# Nothing spawns and it never ends. The player starts with RANDOM_POWERUPS
# random power-ups kept for the run, different ones every time: one that fits
# each type of ability box, and spares to try in the modifier boxes. Open the menu with P (pause) > Abilities.
extends BaseLevel

const Upgrades := preload("res://upgrades.gd")

const RANDOM_POWERUPS := 8


# What the player can do here. Take out Upgrades.MODIFICATIONS to see the menu
# without modifier boxes.
func taught_abilities() -> Array:
	return [Upgrades.ABSORB, Upgrades.BUBBLES, Upgrades.BUBBLE_POWERS, Upgrades.MODIFICATIONS]


func _ready() -> void:
	enemy_scenes = []
	max_waves = 1
	super()
	_give_random_powerups()


func has_missions() -> bool:
	return false


# Nothing to spawn, and no enemies left doesn't end the level.
func spawn_enemies() -> void:
	pass


func handle_wave_completion() -> void:
	pass


func _give_random_powerups() -> void:
	var pool: Array = []
	for page in PlayerPowerUps.get_powerup_pages():
		for powerup in page["powerups"]:
			if not powerup.get("retired", false) and not PlayerPowerUps.get_categories(powerup["id"]).is_empty():
				pool.append(powerup["id"])
	pool.shuffle()
	# One for each type of box first, then whatever's next.
	var picks: Array = Stats.run_powerup_ids()
	for type in ["primary", "secondary", "bubble", "jump", "stats", ""]:
		for id in pool:
			if picks.size() >= RANDOM_POWERUPS:
				return
			if not picks.has(id) and PlayerPowerUps.fits_box(id, type):
				picks.append(id)
				PlayerPowerUps.grant_for_run(id)
				if type != "":
					break
