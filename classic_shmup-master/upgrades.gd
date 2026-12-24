# upgrades.gd
#
# Permanent upgrades bought with medals (earned from level missions - see
# levels/missions.gd) on the upgrades menu (levels/upgrades_menu.gd), which
# opens at the start of every run started with Continue. Upgrade levels are
# saved by GameProgress and only reset by New Game. The full list is the
# "Permanent Upgrades" tab of the Powerup Ideas Google Sheet.
#
# Load with `const Upgrades := preload("res://upgrades.gd")`.
#
# PAGES AND STEPS: every upgrade sits on a page of the menu (`page`) at a
# step (`step`). A page shows its lowest step that isn't maxed yet; step 2
# only shows up (and can be bought) once every step-1 upgrade on that page is
# maxed, and so on - e.g. page 2 is Onsite Repairs, then Upgraded Onsite
# Repairs. Several upgrades can share a page AND a step (page 10's three
# Fusion Powers) - they're shown together, each with its own Buy button.
#
# LOCKED: nothing but Phase Absorption (ABSORB, page 1) can be bought
# until Phase Absorption is bought. Upgrades with an "after" list stay locked
# until those are maxed too. The menu shows a locked upgrade as just its name and
# a lock - no description, cost or requirements (is_locked()).
#
# ABILITIES (page 1): switch on things the player can't do without them.
# Gameplay code asks ability_unlocked(). The first three (ABILITY_CHAIN) open one
# at a time, in different runs: each one stays locked until the player has beaten
# the first level of a run with the one before it. That first level is the
# tutorial for the new ability (GameProgress.ABILITY_TUTORIALS).
#   Phase Absorption        absorbing, transformations
#   Bubble Bank             bubbles, power-ups, keeping them between levels, the
#                           ability boxes (menu and side bar), the full shop
#   Bubble Battery & Burst  charging and popping bubbles, bubble power-ups, the bubble box
#   Modifications           the modifier slot under each ability box
#
# Each upgrade:
#   id           - saved key; also what the game reads (see the helpers below)
#   page / step  - see above
#   name / description
#   max_level    - how many times it can be bought (1 = a one-off unlock)
#   cost         - medals per level
#   value_text   - (optional) how the current value reads, "%s" = the value:
#                  value_base + level * per_level. Left out for one-off
#                  unlocks, which just read "Not bought yet" / "Unlocked".
#   after        - (optional) other upgrade ids that must be MAXED before
#                  this one can be bought (on top of the step before it).
#   requirements - things the player has to have done before buying, on top
#                  of the medals. Each is one of:
#                    {"stat": "kills_yellow", "goal": 15, "text": "Destroy 15 bee enemies"}
#                      - a lifetime count GameProgress keeps (get_stat()),
#                        shown with progress ("7 / 15")
#                    {"id": "beat_badger", "text": "Beat the badger boss"}
#                      - met once GameProgress.complete_requirement() has
#                        been called with that id
#                  Add "from_level": N to only need it from level N up.
#
# Lifetime counts (GameProgress.get_stat(), all saved, all reset by New
# Game, only counted during a run):
#   transforms_<type>   absorbing an enemy of that type (yellow/hive/flower/gray)
#   kills_<type>        killing an enemy of that type
#   powerups_<type>     getting a power-up of that color (yellow/hive/flower/
#                       gray/cross): picked up in a level, bought in the shop,
#                       or the bonus gray card at the end of a level
#   powerups_lv2 / powerups_lv3
#                       a power-up reaching level 2 / 3 (once per power-up per run)
#   runs_started / runs_won   runs started (New Game or Continue) / run's final node beaten
#   shop_spent          $ spent in the shop
#   health_healed       health healed (petals, Meticulous Mending, Onsite Repairs...)
#
# To add an upgrade: add an entry here, then read its level where it
# matters with level_of("<id>").
extends RefCounted

const TestOptions := preload("res://test_options.gd")

# Abilities the player starts without (see ability_unlocked()).
const ABSORB := "ability_absorb"                 # the absorb beam and transformations
const BUBBLES := "ability_bubbles"               # bubbles, power-ups and keeping them for the run
const BUBBLE_POWERS := "ability_bubble_powers"   # charging / popping bubbles, bubble power-ups and their box
const MODIFICATIONS := "ability_modifications"   # modifier slots
# Bought one per run, in this order.
const ABILITY_CHAIN := [ABSORB, BUBBLES, BUBBLE_POWERS]

# Requirement id: all ability boxes filled in one run (GameProgress._check_full_boxes()).
const FULL_BOXES := "full_ability_boxes"

const LEVEL_HEAL := "level_heal"
const LEVEL_HEAL_2 := "level_heal_2"
const FUSION_DOUBLE := "fusion_double"
const FUSION_DOUBLE_2 := "fusion_double_2"
const FUSION_TRIPLE := "fusion_triple"
const BEE_EXPANSION_1 := "bee_expansion_1"
const BEE_EXPANSION_2 := "bee_expansion_2"
const HIVE_EXPANSION_1 := "hive_expansion_1"
const HIVE_EXPANSION_2 := "hive_expansion_2"
const FLOWER_EXPANSION_1 := "flower_expansion_1"
const FLOWER_EXPANSION_2 := "flower_expansion_2"
const EXTRA_LIFE_1 := "extra_life_1"
const EXTRA_LIFE_2 := "extra_life_2"
const AUTO_ENHANCE := "auto_enhance"
const EXTRA_PACKS := "extra_packs"
const EXTRA_BOTTOM := "extra_bottom"
const BOGO_POGO := "bogo_pogo"
const FUSION_HONEYED_POLLEN := "fusion_cross_pollen_sticky"
const FUSION_SEEDED_POLLEN := "fusion_cross_pollen_seed"
const FUSION_STICKY_ROOTS := "fusion_cross_sticky_seed"

# Bogo Pogo: a free bottom-row shop item every time this much is spent in a run.
const BOGO_POGO_SPEND := 30000

const ALL := [
	# ----- Page 1: Abilities, one after another, one per run (ABILITY_CHAIN) -----
	{
		"id": ABSORB, "page": 1, "step": 1,
		"name": "Phase Absorption",
		"description": "At 4x multiplier, press K to absorb an enemy ship and take on its form for a while.",
		"max_level": 1, "cost": 1,
		"requirements": [],
	},
	{
		"id": BUBBLES, "page": 1, "step": 2,
		"name": "Bubble Bank",
		"description": "Your form turns into a bubble when you press K or it runs out. Absorb the bubble at 4x multiplier to get a power-up, and keep one power-up after every level for the rest of the run.",
		"max_level": 1, "cost": 1,
		"requirements": [],
	},
	{
		"id": BUBBLE_POWERS, "page": 1, "step": 3,
		"name": "Bubble Battery & Burst",
		"description": "Shoot a bubble to charge it up, or jump on it to pop it in a big explosion. Also unlocks bubble power-ups and a box to equip them in.",
		"max_level": 1, "cost": 1,
		"requirements": [],
	},
	{
		"id": MODIFICATIONS, "page": 1, "step": 4,
		"name": "Modifications",
		"description": "Every ability box gets a modifier slot under it. A power-up placed there changes the one above it.",
		"max_level": 1, "cost": 3,
		"requirements": [{"id": FULL_BOXES, "text": "Have a run with all 5 power-up boxes filled"}],
	},
	# ----- Page 2: Onsite Repairs -----
	{
		"id": LEVEL_HEAL, "page": 2, "step": 1,
		"name": "Onsite Overhaul",
		"description": "Heal part of your max health every time you clear a level. Adds to Meticulous Mending.",
		"max_level": 10, "cost": 1,
		"value_base": 0, "per_level": 1, "value_text": "%s%% of max health after each level",
		"requirements": [],
	},
	{
		"id": LEVEL_HEAL_2, "page": 2, "step": 2,
		"name": "Optimized Onsite Overhaul",
		"description": "Heal even more of your max health every time you clear a level.",
		"max_level": 10, "cost": 2,
		"value_base": 10, "per_level": 1, "value_text": "%s%% of max health after each level",
		"requirements": [{"stat": "health_healed", "goal": 50, "text": "Heal 50 health in total"}],
	},
	# ----- Page 3: Rare Resources -----
	{
		"id": FUSION_DOUBLE, "page": 3, "step": 1,
		"after": [BUBBLES],
		"name": "Rare Resources",
		"description": "When a bubble gives you a power-up, there's a chance it comes in at level 2 (two levels at once).",
		"max_level": 10, "cost": 1,
		"value_base": 0, "per_level": 1, "value_text": "%s%% chance of a level 2 power-up",
		"requirements": [{"stat": "powerups_lv2", "goal": 5, "text": "Get 5 power-ups to level 2"}],
	},
	{
		"id": FUSION_DOUBLE_2, "page": 3, "step": 2,
		"name": "Refined Rare Resources",
		"description": "A bigger chance that a power-up from a bubble comes in at level 2.",
		"max_level": 10, "cost": 2,
		"value_base": 10, "per_level": 1, "value_text": "%s%% chance of a level 2 power-up",
		"requirements": [{"stat": "powerups_lv2", "goal": 20, "text": "Get 20 power-ups to level 2"}],
	},
	{
		"id": FUSION_TRIPLE, "page": 3, "step": 3,
		"name": "Elite Equipment",
		"description": "When a bubble gives you a power-up, there's a chance it comes in at level 3 (three levels at once).",
		"max_level": 5, "cost": 8,
		"value_base": 0, "per_level": 1, "value_text": "%s%% chance of a level 3 power-up",
		"requirements": [{"stat": "powerups_lv3", "goal": 20, "text": "Get 20 power-ups to level 3"}],
	},
	# ----- Page 4: Bee Powerup Expansion -----
	{
		"id": BEE_EXPANSION_1, "page": 4, "step": 1,
		"after": [BUBBLES],
		"name": "Bee Enhancement Expansion 1",
		"description": "Unlock more yellow power-ups: Soaring Sting, Stinging Sphere and Second Wind.",
		"max_level": 1, "cost": 5,
		"requirements": [
			{"stat": "transforms_yellow", "goal": 5, "text": "Transform into the bee 5 times"},
			{"stat": "kills_yellow", "goal": 15, "text": "Destroy 15 bee enemies"},
		],
	},
	{
		"id": BEE_EXPANSION_2, "page": 4, "step": 2,
		"name": "Bee Enhancement Expansion 2",
		"description": "Unlock more yellow power-ups: Long Shot, Sharp-eyed Shot and Focused Fire.",
		"max_level": 1, "cost": 10,
		"requirements": [
			{"stat": "powerups_yellow", "goal": 15, "text": "Get 15 yellow power-ups"},
			{"stat": "kills_yellow", "goal": 45, "text": "Destroy 45 bee enemies"},
		],
	},
	# ----- Page 5: Hive Powerup Expansion -----
	{
		"id": HIVE_EXPANSION_1, "page": 5, "step": 1,
		"after": [BUBBLES],
		"name": "Hive Enhancement Expansion 1",
		"description": "Unlock more orange power-ups: Rupturous Reconstruction, Comb Conversion and Waxy Windup.",
		"max_level": 1, "cost": 5,
		"requirements": [
			{"stat": "transforms_hive", "goal": 5, "text": "Transform into the hive 5 times"},
			{"stat": "kills_hive", "goal": 15, "text": "Destroy 15 hive enemies"},
		],
	},
	{
		"id": HIVE_EXPANSION_2, "page": 5, "step": 2,
		"name": "Hive Enhancement Expansion 2",
		"description": "Unlock more orange power-ups: Flawless Fabrication and Bullet Barrier.",
		"max_level": 1, "cost": 10,
		"requirements": [
			{"stat": "powerups_hive", "goal": 15, "text": "Get 15 orange power-ups"},
			{"stat": "kills_hive", "goal": 45, "text": "Destroy 45 hive enemies"},
		],
	},
	# ----- Page 6: Flower Powerup Expansion -----
	{
		"id": FLOWER_EXPANSION_1, "page": 6, "step": 1,
		"after": [BUBBLES],
		"name": "Flower Enhancement Expansion 1",
		"description": "Unlock more white power-ups: Battle Buds, Bouncing Bloom and Bubble Bloom.",
		"max_level": 1, "cost": 5,
		"requirements": [
			{"stat": "transforms_flower", "goal": 5, "text": "Transform into the flower 5 times"},
			{"stat": "kills_flower", "goal": 15, "text": "Destroy 15 flower enemies"},
		],
	},
	{
		"id": FLOWER_EXPANSION_2, "page": 6, "step": 2,
		"name": "Flower Enhancement Expansion 2",
		"description": "Unlock more white power-ups: Bombastic Burst, Meticulous Mending and Sequential Shot.",
		"max_level": 1, "cost": 10,
		"requirements": [
			{"stat": "powerups_flower", "goal": 15, "text": "Get 15 white power-ups"},
			{"stat": "kills_flower", "goal": 45, "text": "Destroy 45 flower enemies"},
		],
	},
	# ----- Page 7: Mechanical Rebirth -----
	{
		"id": EXTRA_LIFE_1, "page": 7, "step": 1,
		"name": "Remarkable Revival",
		"description": "Get an extra life: the first time you die in a run, you come back at full health instead.",
		"max_level": 1, "cost": 10,
		"requirements": [{"stat": "runs_started", "goal": 5, "text": "Play 5 runs"}],
	},
	{
		"id": EXTRA_LIFE_2, "page": 7, "step": 2,
		"name": "Remarkable Revival 2",
		"description": "Get one more extra life (2 per run).",
		"max_level": 1, "cost": 30,
		"requirements": [{"stat": "runs_won", "goal": 3, "text": "Beat the solar system 3 times"}],
	},
	# ----- Page 8: Auto-Enhancements -----
	{
		"id": AUTO_ENHANCE, "page": 8, "step": 1,
		"after": [BUBBLES],
		"name": "Auto-Advancements",
		"description": "If you haven't earned 3 power-ups in a level, a random gray power-up is added to your end-of-level choice.",
		"max_level": 1, "cost": 5,
		"requirements": [{"stat": "powerups_gray", "goal": 5, "text": "Get 5 gray power-ups"}],
	},
	# ----- Page 9: Extra Inventory -----
	{
		"id": EXTRA_PACKS, "page": 9, "step": 1,
		"after": [BUBBLES],
		"name": "Increased Inventory",
		"description": "The shop has three packs on the right side.",
		"max_level": 1, "cost": 10,
		"requirements": [{"stat": "shop_spent", "goal": 100000, "text": "Spend $100,000 at the shop", "money": true}],
	},
	{
		"id": EXTRA_BOTTOM, "page": 9, "step": 2,
		"name": "Increased Inventory II",
		"description": "The shop has three items along the bottom.",
		"max_level": 1, "cost": 10,
		"requirements": [{"stat": "shop_spent", "goal": 1000000, "text": "Spend $1,000,000 at the shop", "money": true}],
	},
	{
		"id": BOGO_POGO, "page": 9, "step": 3,
		"name": "Bogo Buyer",
		"description": "Every $30,000 you spend in the shop in a run earns you a free random item from the bottom of the shop.",
		"max_level": 1, "cost": 30,
		"requirements": [{"stat": "shop_spent", "goal": 5000000, "text": "Spend $5,000,000 at the shop", "money": true}],
	},
	# ----- Page 10: Fusion Powers (bought separately, all on one page) -----
	{
		"id": FUSION_HONEYED_POLLEN, "page": 10, "step": 1,
		"name": "Amalgamation Augmentations: Honeyed Pollen",
		"description": "Yellow + orange bubbles can give the Honeyed Pollen mixed power-up.",
		"max_level": 1, "cost": 20,
		"after": [BEE_EXPANSION_2, HIVE_EXPANSION_2, FLOWER_EXPANSION_2],
		"requirements": [],
	},
	{
		"id": FUSION_SEEDED_POLLEN, "page": 10, "step": 1,
		"name": "Amalgamation Augmentations: Seeded Pollen",
		"description": "Yellow + white bubbles can give the Seeded Pollen mixed power-up.",
		"max_level": 1, "cost": 20,
		"after": [BEE_EXPANSION_2, HIVE_EXPANSION_2, FLOWER_EXPANSION_2],
		"requirements": [],
	},
	{
		"id": FUSION_STICKY_ROOTS, "page": 10, "step": 1,
		"name": "Amalgamation Augmentations: Sticky Roots",
		"description": "Orange + white bubbles can give the Sticky Roots mixed power-up.",
		"max_level": 1, "cost": 20,
		"after": [BEE_EXPANSION_2, HIVE_EXPANSION_2, FLOWER_EXPANSION_2],
		"requirements": [],
	},
]


static func get_upgrade(id: String) -> Dictionary:
	for u in ALL:
		if u.id == id:
			return u
	return {}


static func level_of(id: String) -> int:
	return GameProgress.get_upgrade_level(id)


static func is_maxed(id: String) -> bool:
	var u := get_upgrade(id)
	return not u.is_empty() and level_of(id) >= int(u.max_level)


static func owns(id: String) -> bool:
	"""True once at least one level of this upgrade is bought."""
	return level_of(id) > 0


# ===== Pages =====

static func pages() -> Array:
	"""Page numbers in order."""
	var out: Array = []
	for u in ALL:
		if not out.has(int(u.page)):
			out.append(int(u.page))
	out.sort()
	return out


static func _page_entries(page: int, step: int) -> Array:
	var out: Array = []
	for u in ALL:
		if int(u.page) == page and int(u.step) == step:
			out.append(u)
	return out


static func page_steps(page: int) -> Array:
	var out: Array = []
	for u in ALL:
		if int(u.page) == page and not out.has(int(u.step)):
			out.append(int(u.step))
	out.sort()
	return out


static func current_step(page: int) -> int:
	"""The lowest step on this page that isn't fully maxed (the last step
	once everything is maxed)."""
	var steps := page_steps(page)
	for s in steps:
		for u in _page_entries(page, s):
			if not is_maxed(u.id):
				return s
	return steps.back() if not steps.is_empty() else 1


static func current_entries(page: int) -> Array:
	"""What the page shows right now (usually one upgrade)."""
	return _page_entries(page, current_step(page))


# ===== Buying =====

static func value_text(upgrade: Dictionary, level: int) -> String:
	if not upgrade.has("value_text"):
		return "Unlocked" if level > 0 else "Not bought yet"
	var value := int(upgrade.get("value_base", 0)) + level * int(upgrade.get("per_level", 1))
	return String(upgrade.value_text) % str(value)


static func unmet_after(upgrade: Dictionary) -> Array:
	"""Names of the upgrades that have to be maxed before this one (the
	"after" list - the step before it on its page is already handled by the
	page only showing it once that's done). Until Phase Absorption is bought
	it's what every other upgrade is waiting for."""
	if upgrade.id != ABSORB and not is_maxed(ABSORB):
		return [String(get_upgrade(ABSORB).name)]
	var out: Array = []
	for id in upgrade.get("after", []):
		if not is_maxed(String(id)):
			out.append(String(get_upgrade(String(id)).get("name", id)))
	return out


static func waiting_for_run(upgrade: Dictionary) -> String:
	"""ABILITY_CHAIN: the ability before this one, if the player hasn't beaten a
	run's first level (its tutorial) with it yet. "" = not waiting."""
	var i := ABILITY_CHAIN.find(upgrade.id)
	if i <= 0 or GameProgress.is_ability_tutorial_done(ABILITY_CHAIN[i - 1]):
		return ""
	return String(ABILITY_CHAIN[i - 1])


static func is_locked(upgrade: Dictionary) -> bool:
	"""Locked = the menu shows only the upgrade's name and a lock."""
	return not is_maxed(upgrade.id) and (not unmet_after(upgrade).is_empty() or waiting_for_run(upgrade) != "")


static func lock_text(upgrade: Dictionary) -> String:
	"""What the menu says under the lock."""
	var first := unmet_after(upgrade)
	if not first.is_empty():
		return "Buy first: " + ", ".join(first)
	return "Play a run with %s first" % String(get_upgrade(waiting_for_run(upgrade)).get("name", ""))


static func requirement_progress(req: Dictionary) -> int:
	if req.has("stat"):
		return GameProgress.get_stat(String(req.stat))
	return 1 if GameProgress.is_requirement_complete(String(req.get("id", ""))) else 0


static func requirement_goal(req: Dictionary) -> int:
	return int(req.get("goal", 1))


static func requirement_met(req: Dictionary) -> bool:
	return requirement_progress(req) >= requirement_goal(req)


static func requirements_for(upgrade: Dictionary, next_level: int) -> Array:
	"""Every requirement that applies to buying `next_level` (met or not)."""
	var out: Array = []
	for req in upgrade.get("requirements", []):
		if next_level >= int(req.get("from_level", 1)):
			out.append(req)
	return out


static func unmet_requirements(upgrade: Dictionary, next_level: int) -> Array:
	var out: Array = []
	for req in requirements_for(upgrade, next_level):
		if not requirement_met(req):
			out.append(req)
	return out


static func requirement_line(req: Dictionary) -> String:
	"""e.g. "Destroy 15 bee enemies (7 / 15)"."""
	var text := String(req.get("text", ""))
	if not req.has("stat"):
		return text
	var have := mini(requirement_progress(req), requirement_goal(req))
	if req.get("money", false):
		return "%s ($%s / $%s)" % [text, with_commas(have), with_commas(requirement_goal(req))]
	return "%s (%d / %d)" % [text, have, requirement_goal(req)]


static func with_commas(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out


## Why the next level can't be bought right now ("" = it can).
static func cannot_buy_reason(upgrade: Dictionary) -> String:
	var level := level_of(upgrade.id)
	if level >= int(upgrade.max_level):
		return "maxed"
	if is_locked(upgrade):
		return "locked"
	if not unmet_requirements(upgrade, level + 1).is_empty():
		return "requirements"
	if GameProgress.medals < int(upgrade.cost):
		return "medals"
	return ""


static func buy(upgrade: Dictionary) -> bool:
	if cannot_buy_reason(upgrade) != "":
		return false
	return GameProgress.buy_upgrade(upgrade.id, int(upgrade.cost))


# ===== What the game reads =====

## Can the player use this ability (ABSORB, BUBBLES, BUBBLE_POWERS, MODIFICATIONS)?
## Tutorials 2.1 - 2.4 say which ones they have (taught_abilities()), so they play
## the same from the Test menu as in a run. Otherwise: always yes in Test-menu launches,
## and in the original tutorial (TutorialLevel.all_abilities_unlocked()).
static func ability_unlocked(id: String) -> bool:
	var level = GameShell.current_scene()
	if level != null and level.has_method("taught_abilities"):
		return level.taught_abilities().has(id)
	if owns(id) or TestOptions.launched_from_test_menu:
		return true
	return level != null and level.has_method("all_abilities_unlocked") and level.all_abilities_unlocked()


## Onsite Repairs (both steps): fraction of max health healed when a level is cleared.
static func level_heal_fraction() -> float:
	return (level_of(LEVEL_HEAL) + level_of(LEVEL_HEAL_2)) * 0.01


## Rare Resources (both steps): chance a combined bubble's power-up gives 2 levels.
static func fusion_double_chance() -> float:
	return (level_of(FUSION_DOUBLE) + level_of(FUSION_DOUBLE_2)) * 0.01


## Elite Equipment: chance a combined bubble's power-up gives 3 levels.
static func fusion_triple_chance() -> float:
	return level_of(FUSION_TRIPLE) * 0.01


## Mechanical Rebirth (both steps): extra lives per run.
static func extra_lives() -> int:
	return (1 if owns(EXTRA_LIFE_1) else 0) + (1 if owns(EXTRA_LIFE_2) else 0)
