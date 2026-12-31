# power_alterations.gd
## POWER ALTERATIONS - what a power-up in an ability's MODIFIER box does
## (Options "Ability modifier boxes"; the "Power Alterations" tab of the
## design sheet). Load with
## `const PowerAlterations := preload("res://player/power_alterations.gd")`.
##
## How an alteration is picked (2026-12-17, Jake's rules):
##   - the ABILITY (the power-up in the ability box) has an alteration type -
##     ALTERATION_TYPES below, the sheet's "Alteration Type" column on Color
##     Powerups Sheets: pollen, honey, seeded, stinger mode, comb, laser
##     or stat;
##   - the MODIFIER (the power-up in the modifier box under it) gives a
##     color - yellow, orange, white or gray. Which power-up it is doesn't
##     matter, only its color and its level;
##   - type + color -> one row of the Power Alterations tab (ALTERATIONS);
##     the alteration's level = the modifier's level (1-3).
##   - "stat" abilities get Additional Power from any color: the ability
##     acts as level 4 / 5 / 6 (Stats._apply_leveled_powerups(),
##     PlayerPowerUps.get_level_stats() extrapolates the levels).
##   - Mixed power-ups (no alteration type) and mixed modifiers (no single
##     color) give nothing. Rows the sheet hasn't filled in yet exist here
##     with "implemented": false - they show in the menu but do nothing.
##
## An alteration only changes what ITS ability makes ("only what that
## ability makes"): e.g. Hardy Honey on Gooey Grounding makes the sticky from
## Gooey Grounding's walls last longer, nobody else's. So everything that
## creates a status / residue / honeycomb / stinger mode / laser passes
## the id of the power-up that made it (data {"source": id}, residue
## .source_id, honeycomb "source", PlayerHealth.grant_intangible(.., source),
## BloomFlower.source_id) and the effect asks value(source, alteration id).
## Each box's alteration only applies to its own ability - two boxes with
## the same alteration don't stack.
extends RefCounted

const GameOptions := preload("res://game_options.gd")

# --- Alteration type of every ability (sheet: Color Powerups Sheets,
# "Alteration Type"). Mixed power-ups have none. ---
const ALTERATION_TYPES := {
	# Gray - all stat
	"gray_speed_up": "stat", "gray_damage_up": "stat", "gray_health_up": "stat",
	"gray_penetration": "stat", "gray_shot_speed": "stat", "gray_shot_range": "stat",
	"gray_fire_rate": "stat", "gray_jump_damage": "stat", "gray_jump_radius": "stat",
	"gray_bubble_charge_damage": "stat", "gray_bubble_jump_pop": "stat",
	"gray_jump_cooldown": "stat", "gray_armor": "stat", "gray_homing": "stat",
	"gray_kill_score": "stat", "gray_bubble_charges": "stat",
	# Yellow
	"yellow_pollen_shot": "pollen", "yellow_piercing_pollen": "pollen",
	"yellow_pollen_trail": "pollen", "yellow_pollen_pop": "pollen", "yellow_pollen_wake": "pollen",
	"yellow_safe_landing": "stinger_mode", "yellow_bubble_guard": "stinger_mode",
	"yellow_second_wind": "stinger_mode",
	"yellow_long_shot": "stat", "yellow_bullseye": "stat", "yellow_heavy_rounds": "stat",
	# Orange
	"hive_honey_shot": "honey", "hive_sticky_burst": "honey", "hive_gooey_landing": "honey",
	"hive_adhesive_bubble": "honey", "hive_gooey_liftoff": "honey",
	"hive_structural_burst": "comb", "hive_waxy_reconstruction": "comb", "hive_power_comb": "comb",
	"hive_fabrication": "stat", "hive_bullet_shield": "stat", "hive_split_shot": "stat",
	# White
	"white_flower_laser": "laser", "white_rebirth_budding": "laser",
	"white_jumping_bloom": "laser", "white_bubble_bloom": "laser",
	"white_spreading_roots": "seeded", "white_seed_dispersal": "seeded",
	"white_germination_blast": "seeded", "white_seed_carrier": "seeded",
	"white_bombastic_burst": "stat", "white_meticulous_mending": "stat", "white_sequential_shot": "stat",
}

const TYPE_NAMES := {
	"pollen": "Pollen", "honey": "Honey", "seeded": "Seeded", "stinger_mode": "Stinger Mode",
	"comb": "Comb", "laser": "Laser", "stat": "Stat",
}
const COLOR_NAMES := {"yellow": "Yellow", "orange": "Orange", "white": "White", "gray": "Gray"}

# --- The Power Alterations tab. type -> color ("any" for stat) -> row.
# "values" are the alteration's number at levels 1 / 2 / 3. ---
const ALTERATIONS := {
	"pollen": {
		"yellow": {"id": "residue_refuge", "name": "Residue Refuge", "implemented": true,
			"description": "Touching this ability's pollen makes you invulnerable for a moment, and you sting the first enemy you touch.",
			"details": "Stepping into pollen from this ability puts you in stinger mode for {} {second|seconds}, once per patch.",
			"detail_values": ["1", "1.5", "2"],
			"levels": ["Stinger mode for 1s", "Stinger mode for 1.5s", "Stinger mode for 2s"],
			"values": [0.5, 0.75, 1.0]},
		"white": {"id": "debilitating_dust", "name": "Debilitating Dust", "implemented": true,
			"description": "Enemies this ability pollinates take even more damage.",
			"details": "Enemies this ability pollinates take {} more damage instead of 25%, and the first hit after they're pollinated does 0.5 extra damage.",
			"detail_values": ["27.5%", "30%", "32.5%"],
			"levels": ["+27.5% damage taken", "+30% damage taken", "+32.5% damage taken"],
			"values": [0.275, 0.30, 0.325]},
		"orange": {"id": "pervasive_powder", "name": "Pervasive Powder", "implemented": true,
			"description": "Enemies this ability pollinates leave behind a bigger patch of pollen, and its pollen slows enemies.",
			"details": "Enemies this ability pollinates leave behind a patch of pollen {}x as big when they're destroyed. Enemies move {} slower in this ability's pollen.",
			"detail_values": [["1.25", "10%"], ["1.5", "20%"], ["1.75", "25%"]],
			"levels": ["Death residue x1.25 size, 10% slower in pollen", "Death residue x1.5 size, 20% slower in pollen", "Death residue x1.75 size, 25% slower in pollen"],
			"values": [1.25, 1.5, 1.75]},
		"gray": {"id": "power_pollen", "name": "Power Pollen", "implemented": true,
			"description": "Pollination from this ability lasts longer.",
			"details": "Pollination from this ability lasts {}x as long.",
			"detail_values": ["1.1", "1.2", "1.3"],
			"levels": ["Pollination lasts x1.1", "Pollination lasts x1.2", "Pollination lasts x1.3"],
			"values": [1.1, 1.2, 1.3]},
	},
	"honey": {
		"white": {"id": "extra_sticky", "name": "Extra Sticky", "implemented": true,
			"description": "Sticky from this ability slows enemies even more, along with other enemies close to them.",
			"details": "Sticky from this ability slows enemies by {} instead of 40%. Enemies close to them are slowed too.",
			"detail_values": ["50%", "60%", "70%"],
			"levels": ["Sticky slows 50%", "Sticky slows 60%", "Sticky slows 70%"],
			"values": [1.25, 1.5, 1.75]},
		"yellow": {"id": "attracting_flys", "name": "Attracting Flys", "implemented": true,
			"description": "Enemies this ability makes sticky attract flies that slowly damage them.",
			"details": "Enemies this ability makes sticky attract flies that do {} damage per second.",
			"detail_values": ["0.3", "0.375", "0.45"],
			"levels": ["Flies: 0.3 damage/s", "Flies: 0.375 damage/s", "Flies: 0.45 damage/s"],
			"values": [1.0, 1.25, 1.5]},
		"orange": {"id": "healthy_honey", "name": "Healthy Honey", "implemented": true,
			"description": "Killing enough enemies made sticky by this ability gives you a honeycomb, which blocks a hit.",
			"details": "Every {} kills of enemies made sticky by this ability give you a honeycomb that blocks the next hit you take.",
			"detail_values": ["15", "12", "10"],
			"levels": ["Honeycomb every 15 sticky kills", "Honeycomb every 12 sticky kills", "Honeycomb every 10 sticky kills"],
			"values": [15.0, 12.0, 10.0]},
		"gray": {"id": "hardy_honey", "name": "Hardy Honey", "implemented": true,
			"description": "Sticky from this ability lasts longer.",
			"details": "Sticky from this ability lasts {}x as long.",
			"detail_values": ["1.1", "1.2", "1.3"],
			"levels": ["Sticky lasts x1.1", "Sticky lasts x1.2", "Sticky lasts x1.3"],
			"values": [1.1, 1.2, 1.3]},
	},
	"seeded": {
		"yellow": {"id": "nourishing_nutrients", "name": "Nourishing Nutrients", "implemented": true,
			"description": "Flowers that bloom from this ability do more damage when no other enemies are close.",
			"details": "Flowers that bloom from this ability do {}x damage when no other enemies are close.",
			"detail_values": ["1.25", "1.5", "1.75"],
			"levels": ["Bloom damage x1.25", "Bloom damage x1.5", "Bloom damage x1.75"],
			"values": [1.25, 1.5, 1.75]},
		"orange": {"id": "pharmacutical_petals", "name": "Pharmacutical Petals", "implemented": true,
			"description": "Petals from enemies this ability seeded heal you more.",
			"details": "Petals from enemies this ability seeded heal {} health instead of 1. Every 20 you pick up in a level raise your max health by 1.",
			"detail_values": ["1.5", "2", "2.5"],
			"levels": ["Petals heal 1.5", "Petals heal 2", "Petals heal 2.5"],
			"values": [1.5, 2.0, 2.5]},
		"white": {"id": "photosynthesis", "name": "Photosynthesis", "implemented": true,
			"description": "Hitting an enemy this ability seeded with a laser makes its bloom do more damage.",
			"details": "Hitting an enemy this ability seeded with a laser makes its bloom do {}x damage.",
			"detail_values": ["1.5", "2", "2.5"],
			"levels": ["Laser-hit blooms x1.5", "Laser-hit blooms x2", "Laser-hit blooms x2.5"],
			"values": [1.5, 2.0, 2.5]},
		"gray": {"id": "strengthened_seeds", "name": "Strengthened Seeds", "implemented": true,
			"description": "Seeds from this ability last longer and bloom for more damage.",
			"details": "Seeds from this ability last {}x as long and bloom for {}x damage.",
			"detail_values": [["1.1", "1.1"], ["1.2", "1.2"], ["1.3", "1.3"]],
			"levels": ["Seeded lasts x1.1", "Seeded lasts x1.2", "Seeded lasts x1.3"],
			"values": [1.1, 1.2, 1.3]},
	},
	"stinger_mode": {
		"gray": {"id": "severe_stinger", "name": "Severe Stinger", "implemented": true,
			"description": "This ability's stinger does more damage.",
			"details": "This ability's stinger does {}x damage.",
			"detail_values": ["1.5", "2", "2.5"],
			"levels": ["Stinger damage x1.5", "Stinger damage x2", "Stinger damage x2.5"],
			"values": [1.5, 2.0, 2.5]},
		"yellow": {"id": "silt_shelter", "name": "Silt Shelter", "implemented": true,
			"description": "Stinging an enemy with this ability leaves pollen behind.",
			"details": "Stinging an enemy with this ability leaves behind a patch of pollen that lasts {} seconds.",
			"detail_values": ["2.5", "3.1", "3.75"],
			"levels": ["Residue lasts 2.5s", "Residue lasts ~3.1s", "Residue lasts 3.75s"],
			"values": [1.0, 1.25, 1.5]},
		"orange": {"id": "supplementary_stinging", "name": "Supplementary Stinging", "implemented": true,
			"description": "Stinging an enemy with this ability fires extra stingers forward.",
			"details": "Stinging an enemy with this ability fires {} extra {stinger|stingers} forward. Each one does half damage.",
			"detail_values": ["1", "2", "3"],
			"levels": ["+1 extra sting", "+2 extra stings", "+3 extra stings"],
			"values": [1.0, 2.0, 3.0]},
		"white": {"id": "salvation_sting", "name": "Salvation Sting", "implemented": true,
			"description": "Stinging an enemy with this ability heals you.",
			"details": "Stinging an enemy with this ability heals you for {} of the damage it does.",
			"detail_values": ["20%", "30%", "40%"],
			"levels": ["Heal 20% of stinger damage", "Heal 30% of stinger damage", "Heal 40% of stinger damage"],
			"values": [0.2, 0.3, 0.4]},
	},
	"comb": {
		"gray": {"id": "architectural_integrity", "name": "Architectural Integrity", "implemented": true,
			"description": "Honeycombs from this ability last longer, and you can hold more of them.",
			"details": "Honeycombs from this ability last {}x as long, and you can hold 1 more.",
			"detail_values": ["1.25", "1.5", "1.75"],
			"levels": ["Its honeycombs last x1.25", "Its honeycombs last x1.5", "Its honeycombs last x1.75"],
			"values": [1.25, 1.5, 1.75]},
		"orange": {"id": "syrup_stockpile", "name": "Syrup Stockpile", "implemented": true,
			"description": "Killing sticky enemies while you hold a honeycomb from this ability raises your max health.",
			"details": "While you hold a honeycomb from this ability, every 5 sticky enemies you kill raise your max health by {} for the rest of the run.",
			"detail_values": ["1", "1.5", "2"],
			"levels": ["+1 max health per 5 kills", "+1.5 max health per 5 kills", "+2 max health per 5 kills"],
			"values": [1.0, 1.5, 2.0]},
		"white": {"id": "healing_hive", "name": "Healing Hive", "implemented": true,
			"description": "Getting a honeycomb from this ability heals you.",
			"details": "Getting a honeycomb from this ability heals you for {} health.",
			"detail_values": ["1", "1.5", "2"],
			"levels": ["Heal 1 per honeycomb", "Heal 1.5 per honeycomb", "Heal 2 per honeycomb"],
			"values": [1.0, 1.5, 2.0]},
		"yellow": {"id": "cloaking_comb", "name": "Cloaking Comb", "implemented": true,
			"description": "You take less damage while you hold honeycombs from this ability.",
			"details": "You take {} less damage for each honeycomb from this ability you're holding.",
			"detail_values": ["5%", "7.5%", "10%"],
			"levels": ["-5% damage per honeycomb", "-7.5% damage per honeycomb", "-10% damage per honeycomb"],
			"values": [0.05, 0.075, 0.1]},
	},
	"laser": {
		"orange": {"id": "speedy_synthesis", "name": "Speedy Synthesis", "implemented": true,
			"description": "Lasers from this ability charge faster and sweep from side to side.",
			"details": "Lasers from this ability charge in {} of the normal time, and sweep in a 30 degree arc as they fire.",
			"detail_values": ["80%", "70%", "60%"],
			"levels": ["Laser charge 80%", "Laser charge 70%", "Laser charge 60%"],
			"values": [0.8, 0.7, 0.6]},
		"gray": {"id": "long_lasting_laser", "name": "Long Lasting Laser", "implemented": true,
			"description": "Lasers from this ability last longer.",
			"details": "Lasers from this ability last {}x as long.",
			"detail_values": ["1.1", "1.2", "1.3"],
			"levels": ["Lasers last x1.1", "Lasers last x1.2", "Lasers last x1.3"],
			"values": [1.1, 1.2, 1.3]},
		"white": {"id": "beneficial_beam", "name": "Beneficial Beam", "implemented": true,
			"description": "Lasers from this ability sometimes seed the enemies they hit.",
			"details": "Lasers from this ability have a {} chance to seed each enemy they hit.",
			"detail_values": ["10%", "15%", "20%"],
			"levels": ["10% chance to seed", "15% chance to seed", "20% chance to seed"],
			"values": [0.1, 0.15, 0.2]},
		"yellow": {"id": "booming_beam", "name": "Booming Beam", "implemented": true,
			"description": "Lasers from this ability do more damage to enemies that are far away.",
			"details": "Lasers from this ability do {}x damage to enemies more than 30% of the screen away.",
			"detail_values": ["1.1", "1.2", "1.3"],
			"levels": ["Laser damage x1.1", "Laser damage x1.2", "Laser damage x1.3"],
			"values": [1.1, 1.2, 1.3]},
	},
	"stat": {
		"any": {"id": "additional_power", "name": "Additional Power", "implemented": true,
			"description": "Makes this ability even stronger.",
			"details": "This ability acts as if it was level {}, even though its highest level is 3.",
			"detail_values": ["4", "5", "6"],
			"levels": ["Ability acts as level 4", "Ability acts as level 5", "Ability acts as level 6"],
			"values": [4.0, 5.0, 6.0]},
	},
}


static func alteration_type(ability_id: String) -> String:
	return String(ALTERATION_TYPES.get(ability_id, ""))


static func color_of(powerup_id: String) -> String:
	"""A power-up's color for alterations: yellow / orange / white / gray, or
	"" for a mixed one (or an unknown id)."""
	if powerup_id.begins_with("gray_"):
		return "gray"
	match PlayerPowerUps.get_enemy_type_for_powerup_id(powerup_id):
		"yellow": return "yellow"
		"hive": return "orange"
		"flower": return "white"
	return ""


static func lookup(ability_id: String, modifier_id: String) -> Dictionary:
	"""The alteration a modifier gives this ability (the ALTERATIONS row, plus
	"type" and "color"), or {} if that combination has no row (yet)."""
	var t := alteration_type(ability_id)
	var c := color_of(modifier_id)
	if t == "" or c == "":
		return {}
	var rows: Dictionary = ALTERATIONS.get(t, {})
	var row: Dictionary = rows.get("any", rows.get(c, {}))
	if row.is_empty():
		return {}
	var out := row.duplicate()
	out["type"] = t
	out["color"] = c
	return out


static func modifier_for(ability_id: String) -> String:
	"""The power-up in the modifier box under this ability's box ("" if none,
	or the ability isn't in a box / switched on)."""
	if ability_id == "" or not GameOptions.modifiers_on():
		return ""
	if not Stats.is_powerup_active(ability_id):
		return ""
	return Stats.get_modifier_for(ability_id)


static func active(ability_id: String) -> Dictionary:
	"""The alteration working on this ability right now: the ALTERATIONS row
	plus "level" (1-3, the modifier's level) - {} if none or not implemented."""
	var mod := modifier_for(ability_id)
	if mod == "":
		return {}
	var row := lookup(ability_id, mod)
	if row.is_empty() or not row.get("implemented", false):
		return {}
	row["level"] = clampi(Stats.get_owned_level(mod), 1, 3)
	return row


static func level(ability_id: String, alteration_id: String) -> int:
	"""Level (1-3) of `alteration_id` on this ability, 0 if it doesn't have it."""
	var a := active(ability_id)
	if a.is_empty() or a.get("id", "") != alteration_id:
		return 0
	return int(a["level"])


static func value(ability_id: String, alteration_id: String, default_value: float) -> float:
	"""The alteration's number at its level (the sheet's Value at Lv1-3) if
	this ability has it, else `default_value`."""
	var lv := level(ability_id, alteration_id)
	if lv <= 0:
		return default_value
	return float(_rows_by_id()[alteration_id]["values"][lv - 1])


static var _by_id: Dictionary = {}

static func _rows_by_id() -> Dictionary:
	if _by_id.is_empty():
		for t in ALTERATIONS:
			for c in ALTERATIONS[t]:
				var row: Dictionary = ALTERATIONS[t][c]
				_by_id[row["id"]] = row
	return _by_id


static func any_ability_has(alteration_id: String) -> float:
	"""Highest value of this alteration across every ability box (0 if none) -
	for the few effects that aren't tied to one thing an ability made
	(Architectural Integrity's extra honeycomb slot)."""
	var best := 0.0
	for id in Stats.active_slots:
		if id == null or String(id) == "":
			continue
		var lv := level(String(id), alteration_id)
		if lv > 0:
			best = maxf(best, float(_rows_by_id()[alteration_id]["values"][lv - 1]))
	return best


static func describe(ability_id: String, modifier_id: String, detailed := false) -> String:
	"""What this modifier does to this ability, without its name: the short
	description, or the detailed one with its numbers (which are between
	*asterisks* - see PlayerPowerUps.get_details())."""
	var t := alteration_type(ability_id)
	var c := color_of(modifier_id)
	if ability_id == "":
		return "Put an ability in the box next to it first."
	if t == "":
		return "%s has no alteration type, so modifiers don't change it." % \
			String(PlayerPowerUps.get_powerup_by_id(ability_id).get("name", ability_id))
	if c == "":
		return "Mixed power-ups don't do anything as modifiers - use a yellow, orange, white or gray one."
	var row := lookup(ability_id, modifier_id)
	if row.is_empty():
		return "%s + %s: no alteration yet (does nothing for now)." % [TYPE_NAMES.get(t, t), COLOR_NAMES.get(c, c)]
	if not detailed:
		return row["description"]
	var lv := clampi(Stats.get_owned_level(modifier_id), 1, 3)
	var text := PlayerPowerUps.fill_details(row["details"], row["detail_values"], lv)
	if row["id"] == "additional_power":
		var p := PlayerPowerUps.get_powerup_by_id(ability_id)
		if PlayerPowerUps.is_leveled(p) and PlayerPowerUps.get_max_level(p) >= 2:
			text += " " + PlayerPowerUps.get_details(p, PlayerPowerUps.get_max_level(p) + lv)
	return text


static func level_text(ability_id: String, modifier_id: String) -> String:
	"""Short line with the modifier's numbers ("Sticky lasts x1.1"), "" if it does nothing."""
	var row := lookup(ability_id, modifier_id)
	return "" if row.is_empty() else String(row["levels"][clampi(Stats.get_owned_level(modifier_id), 1, 3) - 1])
