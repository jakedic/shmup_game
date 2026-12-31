# a_test.gd
#
# Scratch level. Right now: opens the shop (levels/shop.tscn), for testing it.
# It's the real shop, so any change to shop.gd shows up here. You start with
# START_MONEY and RANDOM_POWERUPS random power-ups kept for the run, different
# ones every time (upgrading, scrapping and recycling need some you already
# have). Leaving the shop goes back to the Test menu; launch a_test again for
# new stock.
extends BaseLevel

const START_MONEY := 50000
const RANDOM_POWERUPS := 5


# No super(): nothing of a normal level is needed.
func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	TestOptions.launched_from_test_menu = true   # also when this scene is run directly
	Stats.clear_currency()
	Stats.add_currency(START_MONEY)
	_give_random_powerups()
	GameShell.change_scene("res://levels/shop.tscn")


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
