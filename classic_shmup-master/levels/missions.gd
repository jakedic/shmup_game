# missions.gd
#
# The missions every level (except the tutorial) gives the player - see
# "MISSIONS" in levels/base_level.gd for how they're tracked, and
# mission_panel.gd for how they're shown (top of the right side panel).
# Completing a mission earns a medal (GameProgress.add_medals()), kept across
# runs until New Game.
#
# Load with `const Missions := preload("res://levels/missions.gd")`.
#
# POOL is the "Missions" tab of the Powerup Ideas Google Sheet. Each level
# picks one mission of each difficulty (1, 2 and 3) at random
# (pick_for_level()).
#
# Each mission is:
#   id         - the kind of mission (what BaseLevel reports progress on)
#   difficulty - 1, 2 or 3
#   text       - shown in the panel
#   goal       - how many times it has to happen (1 = once; more shows "2/5")
#   min_health - COMPLETE_HEALTH only: health fraction you must finish above
extends RefCounted

const Upgrades := preload("res://upgrades.gd")

# Mission kinds BaseLevel reports progress on.
const COMPLETE_LEVEL := "complete_level"        # the level is cleared
const COMPLETE_HEALTH := "complete_health"      # cleared with more than min_health of max health
const SCORE := "score"                          # points scored this level (progress = the level's score)
const COLLECT_POWERUPS := "collect_powerups"    # a power-up is collected this level
const CHARGED_HITS := "charged_hits"            # a charged bubble hits an enemy (bullets/bubble.gd)
const CHARGED_KILLS := "charged_kills"          # an enemy dies from a charged bubble hitting it (not in the pool right now)
const BUBBLE_POP_KILLS := "bubble_pop_kills"    # an enemy dies from a bubble pop's explosion
const JUMP_KILLS := "jump_kills"                # an enemy dies from a jump's landing shockwave
const BUBBLE_BOUNCES := "bubble_bounces"        # a bubble bounces off the ship
const TRANSFORMED_KILLS := "transformed_kills"  # an enemy dies (from anything) while the ship is transformed

# Missions that can't be done without a permanent upgrade (upgrades.gd) - they
# don't come up until the player has all of the ones listed. (Power-ups come
# from combining bubbles, so they need absorbing too.)
const NEEDS := {
	COLLECT_POWERUPS: [Upgrades.ABSORB],
	TRANSFORMED_KILLS: [Upgrades.ABSORB],
	BUBBLE_BOUNCES: [Upgrades.ABSORB],
	CHARGED_HITS: [Upgrades.ABSORB, Upgrades.BUBBLE_CHARGE],
	CHARGED_KILLS: [Upgrades.ABSORB, Upgrades.BUBBLE_CHARGE],
	BUBBLE_POP_KILLS: [Upgrades.ABSORB, Upgrades.BUBBLE_POP],
}

const POOL := [
	# Difficulty 1
	{"id": COMPLETE_LEVEL, "difficulty": 1, "text": "Complete the level", "goal": 1},
	{"id": SCORE, "difficulty": 1, "text": "Earn 2000 points", "goal": 2000},
	{"id": COLLECT_POWERUPS, "difficulty": 1, "text": "Earn one power-up", "goal": 1},
	{"id": CHARGED_HITS, "difficulty": 1, "text": "Hit 5 enemies with a charged bubble", "goal": 5},
	{"id": BUBBLE_POP_KILLS, "difficulty": 1, "text": "Destroy 5 enemies by popping a bubble", "goal": 5},
	{"id": JUMP_KILLS, "difficulty": 1, "text": "Destroy 10 enemies with a jump", "goal": 10},
	{"id": BUBBLE_BOUNCES, "difficulty": 1, "text": "Bounce a bubble off of yourself 5 times", "goal": 5},
	{"id": TRANSFORMED_KILLS, "difficulty": 1, "text": "Destroy 5 enemies while transformed", "goal": 5},
	# Difficulty 2
	{"id": COMPLETE_HEALTH, "difficulty": 2, "text": "Complete the level with more than 50% of your health", "goal": 1, "min_health": 0.5},
	{"id": SCORE, "difficulty": 2, "text": "Earn 4000 points", "goal": 4000},
	{"id": COLLECT_POWERUPS, "difficulty": 2, "text": "Earn 3 power-ups", "goal": 3},
	{"id": CHARGED_HITS, "difficulty": 2, "text": "Hit 15 enemies with a charged bubble", "goal": 15},
	{"id": BUBBLE_POP_KILLS, "difficulty": 2, "text": "Destroy 15 enemies by popping a bubble", "goal": 15},
	{"id": JUMP_KILLS, "difficulty": 2, "text": "Destroy 20 enemies with a jump", "goal": 20},
	{"id": BUBBLE_BOUNCES, "difficulty": 2, "text": "Bounce a bubble off of yourself 15 times", "goal": 15},
	{"id": TRANSFORMED_KILLS, "difficulty": 2, "text": "Destroy 15 enemies while transformed", "goal": 15},
	# Difficulty 3
	{"id": COMPLETE_HEALTH, "difficulty": 3, "text": "Complete the level with more than 80% of your health", "goal": 1, "min_health": 0.8},
	{"id": SCORE, "difficulty": 3, "text": "Earn 8000 points", "goal": 8000},
	{"id": COLLECT_POWERUPS, "difficulty": 3, "text": "Earn 5 power-ups", "goal": 5},
	{"id": CHARGED_HITS, "difficulty": 3, "text": "Hit 30 enemies with a charged bubble", "goal": 30},
	{"id": BUBBLE_POP_KILLS, "difficulty": 3, "text": "Destroy 30 enemies by popping a bubble", "goal": 30},
	{"id": JUMP_KILLS, "difficulty": 3, "text": "Destroy 40 enemies with a jump", "goal": 40},
	{"id": BUBBLE_BOUNCES, "difficulty": 3, "text": "Bounce a bubble off of yourself 30 times", "goal": 30},
	{"id": TRANSFORMED_KILLS, "difficulty": 3, "text": "Destroy 30 enemies while transformed", "goal": 30},
]

# Damage sources (BaseEnemy.death_context "source") for each kill mission.
# Bubble pops: a shot pop, a jump pop and a bounce pop (bullets/bubble.gd
# create_pop_damage()). Charged bubble: hitting an enemy while charged by a
# jump or by shots. Jump: the landing shockwave (player/landing_shockwave.gd).
const BUBBLE_POP_SOURCES := ["bubble_pop", "bubble_jump_pop", "bubble_bounce_pop"]
const CHARGED_SOURCES := ["bubble_charged", "bubble_shot_charged"]
const JUMP_SOURCES := ["jump_landing"]


static func is_possible(mission: Dictionary) -> bool:
	"""False while the player is missing an ability this mission needs."""
	for ability in NEEDS.get(mission.id, []):
		if not Upgrades.ability_unlocked(ability):
			return false
	return true


static func pick_for_level() -> Array:
	"""One random (possible) mission of each difficulty (1, 2, 3, in that order), as
	fresh copies with progress 0 and not done."""
	var out: Array = []
	for difficulty in [1, 2, 3]:
		var options: Array = []
		for m in POOL:
			if int(m.difficulty) == difficulty and is_possible(m):
				options.append(m)
		if options.is_empty():
			continue
		var pick: Dictionary = (options[randi() % options.size()] as Dictionary).duplicate()
		pick["progress"] = 0
		pick["done"] = false
		out.append(pick)
	return out
