extends RefCounted
class_name PlayerPowerUps

## Defines the pool of power-ups a power bubble can grant, keyed by the
## enemy type that "seeded" the bubble (see bullets/bubble.gd - the first
## enemy type absorbed into the bubble before it fused with another one),
## and applies a randomly chosen one to the player.
##
## Power-ups are applied as PERSISTENT-FOR-THE-LEVEL Stats modifiers (see
## Stats.add_powerup() / Stats.level_modifiers), not permanent progression
## and not a short transformation - they last until the level ends/restarts
## (Stats.clear_level_modifiers(), called from BaseLevel.new_game()).
##
## Called from player.gd as e.g. PlayerPowerUps.apply_random_powerup(self, "yellow").

# Each entry is one selectable power-up: an id (used to build a unique Stats
# modifier name and for the collected_powerups log), a display name, and the
# stat changes it applies. "stats" uses the exact same
# { category -> { stat_key -> {"op": ..., "value": ...} } } shape that
# Stats.add_modifier()/add_level_modifier() expect.
# Trimmed 2026-11-11 to just these two while the yellow pool is redone.
# Removed: Speed Boost, Dash Invincibility, Pollen Burst, Blast Radius,
# Piercing Rounds. (Their stat keys - e.g. "dash_invincible",
# "pop_applies_pollination" - still exist in stats.gd, unused.)
#
# Two texts each (2026-12-31):
#   "description"   - short and simple, no numbers. Shown almost everywhere.
#   "details"       - the technical version with the stats. Shown by the info icon
#                     (powerup_info.gd) and in the Abilities menu; get_details().
#   "detail_values" - what goes in each {} of "details" at level 1 / 2 / 3 (a list
#                     per level if there's more than one {}). They're bold and
#                     underlined, since they're what leveling up changes.
#   In "details", {enemy|enemies} = the first word when the value before it is 1.
const YELLOW_POWERUPS: Array[Dictionary] = [
	{
		"id": "yellow_pollen_shot",
		"name": "Secondary Shot: Pollen Pellets",
		"description": "Your ship also fires pollen from its sides, which pollinates enemies.",
		"details": "While you hold shoot, your ship also fires pollen balls from its left and right sides. They do very little damage, but every hit pollinates the enemy for {} seconds.",
		"detail_values": ["4", "6", "7"],
		"levels": [
			{"summary": "Pollination lasts 4s", "stats": {"player": {"has_pollen_shot": {"op": "set", "value": true}}, "pollen": {"pollination_duration": {"op": "set", "value": 4.0}}}},
			{"summary": "Pollination lasts 6s", "stats": {"player": {"has_pollen_shot": {"op": "set", "value": true}}, "pollen": {"pollination_duration": {"op": "set", "value": 6.0}}}},
			{"summary": "Pollination lasts 7s", "stats": {"player": {"has_pollen_shot": {"op": "set", "value": true}}, "pollen": {"pollination_duration": {"op": "set", "value": 7.0}}}},
		],
	},
	{
		"id": "yellow_piercing_pollen",
		"name": "Cross-Pollination",
		"description": "Your main shot sprays pollen behind the enemy it hits, which pollinates other enemies.",
		"details": "The first enemy your main shot hits sprays a 70 degree cone of pollen behind it. Every other enemy in the cone is pollinated and leaves a patch of pollen that lasts {} seconds.",
		"detail_values": ["2.5", "3.1", "3.75"],
		"levels": [
			{"summary": "Residue lasts 2.5s", "stats": {"bullet": {
				"status_effect_name": {"op": "set", "value": "pollinated"},
				"pollen_cone_enabled": {"op": "set", "value": true},
				"pollen_cone_residue_mult": {"op": "set", "value": 1.0},
				"pollen_cone_range": {"op": "set", "value": 60.0},
				"pollen_cone_angle_degrees": {"op": "set", "value": 70.0},
			}}},
			{"summary": "Residue lasts ~3.1s", "stats": {"bullet": {
				"status_effect_name": {"op": "set", "value": "pollinated"},
				"pollen_cone_enabled": {"op": "set", "value": true},
				"pollen_cone_residue_mult": {"op": "set", "value": 1.25},
				"pollen_cone_range": {"op": "set", "value": 60.0},
				"pollen_cone_angle_degrees": {"op": "set", "value": 70.0},
			}}},
			{"summary": "Residue lasts 3.75s", "stats": {"bullet": {
				"status_effect_name": {"op": "set", "value": "pollinated"},
				"pollen_cone_enabled": {"op": "set", "value": true},
				"pollen_cone_residue_mult": {"op": "set", "value": 1.5},
				"pollen_cone_range": {"op": "set", "value": 60.0},
				"pollen_cone_angle_degrees": {"op": "set", "value": 70.0},
			}}},
		],
	},
	{
		"id": "yellow_pollen_trail",
		"name": "Pollen Path",
		"description": "Your main shot sometimes leaves pollen around your ship, which pollinates enemies.",
		"details": "Every main shot has a 10% chance to leave a patch of pollen around your ship. It lasts {} seconds and pollinates enemies that pass through it.",
		"detail_values": ["2.5", "3.1", "3.75"],
		"levels": [
			{"summary": "Residue lasts 2.5s", "stats": {"pollen": {"trail_duration_mult": {"op": "set", "value": 1.0}}}},
			{"summary": "Residue lasts ~3.1s", "stats": {"pollen": {"trail_duration_mult": {"op": "set", "value": 1.25}}}},
			{"summary": "Residue lasts 3.75s", "stats": {"pollen": {"trail_duration_mult": {"op": "set", "value": 1.5}}}},
		],
	},
	{
		"id": "yellow_pollen_pop",
		"name": "Spore Surge",
		"description": "Popping a bubble by jumping on it leaves pollen behind, which pollinates enemies.",
		"details": "Jumping on a bubble covers the whole blast area in pollen for {} seconds. It pollinates enemies that pass through it.",
		"detail_values": ["2.5", "3.1", "3.75"],
		"levels": [
			{"summary": "Residue lasts 2.5s", "stats": {"pollen": {"jump_pop_residue_mult": {"op": "set", "value": 1.0}}}},
			{"summary": "Residue lasts ~3.1s", "stats": {"pollen": {"jump_pop_residue_mult": {"op": "set", "value": 1.25}}}},
			{"summary": "Residue lasts 3.75s", "stats": {"pollen": {"jump_pop_residue_mult": {"op": "set", "value": 1.5}}}},
		],
	},
	{
		"id": "yellow_pollen_wake",
		"name": "Pollinated Pod",
		"description": "Fully charged bubbles leave a trail of pollen, which pollinates enemies.",
		"details": "A fully charged bubble leaves a trail of pollen until it runs out of charges. The trail lasts {} seconds and pollinates enemies that pass through it.",
		"detail_values": ["2.5", "3.1", "3.75"],
		"levels": [
			{"summary": "Trail lasts 2.5s", "stats": {"pollen": {"bubble_trail_duration_mult": {"op": "set", "value": 1.0}}}},
			{"summary": "Trail lasts ~3.1s", "stats": {"pollen": {"bubble_trail_duration_mult": {"op": "set", "value": 1.25}}}},
			{"summary": "Trail lasts 3.75s", "stats": {"pollen": {"bubble_trail_duration_mult": {"op": "set", "value": 1.5}}}},
		],
	},
	{
		"id": "yellow_pollen_haven",
		"retired": true,   # off the Color Powerups sheet 2026-12-17 - coming back as an alteration (see RETIRED below)
		# Only offered once the player owns a power-up that leaves pollen
		# residue (see RESIDUE_SOURCE_POWERUP_IDS).
		"requires_residue_source": true,
		"name": "Residue Refuge",
		"description": "You're invulnerable while standing in pollen residue.",
		"levels": [
			{"summary": "Only while in pollen", "stats": {"player": {"has_pollen_haven": {"op": "set", "value": true}, "haven_linger": {"op": "set", "value": 0.0}}}},
			{"summary": "+0.5s after leaving", "stats": {"player": {"has_pollen_haven": {"op": "set", "value": true}, "haven_linger": {"op": "set", "value": 0.5}}}},
			{"summary": "+1s after leaving", "stats": {"player": {"has_pollen_haven": {"op": "set", "value": true}, "haven_linger": {"op": "set", "value": 1.0}}}},
		],
	},
	{
		"id": "yellow_wide_bloom",
		"retired": true,   # off the Color Powerups sheet 2026-12-17 - coming back as an alteration (see RETIRED below)
		# Only offered once the player owns a pollen source (see
		# POLLINATION_SOURCE_POWERUP_IDS) - it does nothing without one.
		"requires_pollination_source": true,
		"name": "Debilitating Dust",
		"description": "Pollinated enemies become even more susceptible to damage.",
		"levels": [
			{"summary": "Pollinated: +27.5% damage taken", "stats": {"pollen": {"pollinated_damage_bonus": {"op": "set", "value": 0.275}}}},
			{"summary": "Pollinated: +30% damage taken", "stats": {"pollen": {"pollinated_damage_bonus": {"op": "set", "value": 0.30}}}},
			{"summary": "Pollinated: +32.5% damage taken", "stats": {"pollen": {"pollinated_damage_bonus": {"op": "set", "value": 0.325}}}},
		],
	},
	{
		"id": "yellow_pollen_split",
		"retired": true,   # off the Color Powerups sheet 2026-12-17 - coming back as an alteration (see RETIRED below)
		# Only offered once the player owns a pollen source (see
		# POLLINATION_SOURCE_POWERUP_IDS) - it does nothing without one.
		"requires_pollination_source": true,
		"name": "Pervasive Powder",
		"description": "The residue left behind by destroyed pollinated enemies covers a greater area.",
		"levels": [
			{"summary": "Death residue x1.25 size", "stats": {"pollen": {"death_residue_mult": {"op": "set", "value": 1.25}}}},
			{"summary": "Death residue x1.5 size", "stats": {"pollen": {"death_residue_mult": {"op": "set", "value": 1.5}}}},
			{"summary": "Death residue x1.75 size", "stats": {"pollen": {"death_residue_mult": {"op": "set", "value": 1.75}}}},
		],
	},
	{
		"id": "yellow_safe_landing",
		"name": "Soaring Sting",
		"description": "While jumping you're invulnerable, and you sting the first enemy you touch.",
		"details": "You're in stinger mode for your whole jump: you're invulnerable, and the first enemy you touch takes {} damage.",
		"detail_values": ["3.6", "4.2", "4.8"],
		"levels": [
			# Leveling raises the stinger's damage (player_stinger.gd LEVEL_DAMAGE_MULT); stinger mode lasts the whole jump (player_movement.gd).
			{"summary": "Stinger damage x1.2", "stats": {"player": {"landing_invincibility": {"op": "set", "value": 0.0}}}},
			{"summary": "Stinger damage x1.4", "stats": {"player": {"landing_invincibility": {"op": "set", "value": 0.0}}}},
			{"summary": "Stinger damage x1.6", "stats": {"player": {"landing_invincibility": {"op": "set", "value": 0.0}}}},
		],
	},
	{
		"id": "yellow_bubble_guard",
		"name": "Stinging Sphere",
		"description": "When a bubble bounces off you, you're briefly invulnerable and sting the first enemy you touch.",
		"details": "When a bubble bounces off you, you're in stinger mode for 1 second: you're invulnerable, and the first enemy you touch takes {} damage. This can happen once every 1.5 seconds.",
		"detail_values": ["3.6", "4.2", "4.8"],
		"levels": [
			# Leveling raises the stinger's damage; stinger mode is 1s (0.5 x the default x2) at every level.
			{"summary": "Stinger damage x1.2", "stats": {"player": {"bubble_bounce_invincibility": {"op": "set", "value": 0.5}}}},
			{"summary": "Stinger damage x1.4", "stats": {"player": {"bubble_bounce_invincibility": {"op": "set", "value": 0.5}}}},
			{"summary": "Stinger damage x1.6", "stats": {"player": {"bubble_bounce_invincibility": {"op": "set", "value": 0.5}}}},
		],
	},
	{
		"id": "yellow_second_wind",
		"name": "Second Wind",
		"description": "After getting hit you're invulnerable for longer, and you sting the first enemy you touch.",
		"details": "After getting hit, you're in stinger mode for 3 seconds instead of just being invulnerable for 2. The first enemy you touch takes {} damage.",
		"detail_values": ["3.6", "4.2", "4.8"],
		"levels": [
			# Leveling raises the stinger's damage; stinger mode after a hit is 3s (1.5 x the default x2) at every level.
			{"summary": "Stinger damage x1.2", "stats": {"player": {"hit_invincibility_duration": {"op": "set", "value": 1.5}}}},
			{"summary": "Stinger damage x1.4", "stats": {"player": {"hit_invincibility_duration": {"op": "set", "value": 1.5}}}},
			{"summary": "Stinger damage x1.6", "stats": {"player": {"hit_invincibility_duration": {"op": "set", "value": 1.5}}}},
		],
	},
	{
		"id": "yellow_stinger",
		"retired": true,   # off the Color Powerups sheet 2026-12-17 - coming back as an alteration (see RETIRED below)
		# Only offered once the player owns an invulnerability power-up (see
		# INVULNERABILITY_SOURCE_POWERUP_IDS).
		"requires_invulnerability_source": true,
		"name": "Severe Stinger",
		"description": "While invulnerable, your stings do more damage to the enemies you touch.",
		"levels": [
			{"summary": "Sting damage x1.5", "stats": {"player": {"stinger_damage_mult": {"op": "set", "value": 1.5}}}},
			{"summary": "Sting damage x2", "stats": {"player": {"stinger_damage_mult": {"op": "set", "value": 2.0}}}},
			{"summary": "Sting damage x2.5", "stats": {"player": {"stinger_damage_mult": {"op": "set", "value": 2.5}}}},
		],
	},
	{
		"id": "yellow_long_shot",
		"name": "Long Shot",
		"description": "Your main shot travels farther, and does more damage the farther it goes.",
		"details": "Your main shot travels {}x as far, and does 50% more damage for every 125 pixels it travels.",
		"detail_values": ["1.25", "1.5", "1.75"],
		"levels": [
			{"summary": "Shot distance x1.25", "stats": {"bullet": {"distance_damage_bonus": {"op": "set", "value": 0.5}, "max_distance": {"op": "mult", "value": 1.25}}}},
			{"summary": "Shot distance x1.5", "stats": {"bullet": {"distance_damage_bonus": {"op": "set", "value": 0.5}, "max_distance": {"op": "mult", "value": 1.5}}}},
			{"summary": "Shot distance x1.75", "stats": {"bullet": {"distance_damage_bonus": {"op": "set", "value": 0.5}, "max_distance": {"op": "mult", "value": 1.75}}}},
		],
	},
	{
		"id": "yellow_bullseye",
		"name": "Sharp-eyed Shot",
		"description": "Your main shot travels faster, and an aimer marks the enemy it will hit.",
		"details": "Your main shot travels at {}x speed, and an aimer marks the enemy it will hit.",
		"detail_values": ["1.25", "1.5", "1.75"],
		"levels": [
			{"summary": "Shot speed x1.25", "stats": {"player": {"has_aimer": {"op": "set", "value": true}}, "bullet": {"speed": {"op": "mult", "value": 1.25}}}},
			{"summary": "Shot speed x1.5", "stats": {"player": {"has_aimer": {"op": "set", "value": true}}, "bullet": {"speed": {"op": "mult", "value": 1.5}}}},
			{"summary": "Shot speed x1.75", "stats": {"player": {"has_aimer": {"op": "set", "value": true}}, "bullet": {"speed": {"op": "mult", "value": 1.75}}}},
		],
	},
	{
		"id": "yellow_heavy_rounds",
		"name": "Focused Fire",
		"description": "Your main shot fires less often, but does more damage and penetrates enemies.",
		"details": "Your main shot fires half as often but does 2.5x damage and penetrates {} additional {enemy|enemies}.",
		"detail_values": ["1", "2", "3"],
		# shoot_cooldown x2 = half the fire rate (in yellow form this also
		# doubles the charge time - see PlayerChargeShot). Damage and the
		# slower fire rate stay the same at every level; each level adds one
		# more enemy the shot passes through (same penetration_count stat as
		# gray_penetration, so the two stack).
		"levels": [
			{"summary": "Passes through 1 enemy", "stats": {"player": {"shoot_cooldown": {"op": "mult", "value": 2.0}}, "bullet": {"damage": {"op": "mult", "value": 2.5}, "penetration_count": {"op": "add", "value": 1}}}},
			{"summary": "Passes through 2 enemies", "stats": {"player": {"shoot_cooldown": {"op": "mult", "value": 2.0}}, "bullet": {"damage": {"op": "mult", "value": 2.5}, "penetration_count": {"op": "add", "value": 2}}}},
			{"summary": "Passes through 3 enemies", "stats": {"player": {"shoot_cooldown": {"op": "mult", "value": 2.0}}, "bullet": {"damage": {"op": "mult", "value": 2.5}, "penetration_count": {"op": "add", "value": 3}}}},
		],
	},
]

# ids of every power-up that can, by itself, apply the "pollinated" status
# effect to an enemy. Used to gate power-ups like yellow_pollen_blast_radius
# that only make sense once the player has some way to actually pollinate
# something. Add new pollination-granting power-ups' ids here too.
# Owning any of these unlocks power-ups flagged
# "requires_invulnerability_source" (Stinger).
const INVULNERABILITY_SOURCE_POWERUP_IDS: Array[String] = [
	"yellow_safe_landing",
	"yellow_bubble_guard",
	"yellow_second_wind",
]

# Power-ups that leave pollen residue on the field. Owning any of these
# unlocks power-ups flagged "requires_residue_source" (Pollen Haven).
const RESIDUE_SOURCE_POWERUP_IDS: Array[String] = [
	"yellow_piercing_pollen",
	"yellow_pollen_trail",
	"yellow_pollen_pop",
	"yellow_pollen_wake",
]

const POLLINATION_SOURCE_POWERUP_IDS: Array[String] = [
	"yellow_pollen_shot",
	"yellow_piercing_pollen",
	"yellow_pollen_trail",
	"yellow_pollen_pop",
	"yellow_pollen_wake",
]

## ===== ORANGE POWER-UPS =====
##
## Granted by hive (orange) power bubbles - two bubbles fused where the first
## one held a beehive enemy (HiveEnemy.get_enemy_type() == "hive") - and
## offered in the shop / end-of-level choice like the yellow ones. Shown as
## "ORANGE" in the test picker. Most of what they do lives in
## player/player_honey_powers.gd (sticky walls / globs / kills), the
## honeycomb shields in player/player_honeycombs.gd, the honey secondary
## shot in player/player_honey_shot.gd, and the sticky changes (Extra
## Sticky, Attracting Flys) in status_effects/sticky_status.gd. Their stats
## are in the "honey" category of stats.gd.
const ORANGE_POWERUPS: Array[Dictionary] = [
	{
		"id": "hive_honey_shot",
		# player/player_honey_shot.gd. Sticky normally lasts 4s (sticky_status.gd DURATION).
		"name": "Secondary Shot: Syrupy Shot",
		"description": "Your ship also fires honey to the left and right, which makes enemies sticky.",
		"details": "While you hold shoot, your ship also fires two honey globs every 0.5 seconds, 45 degrees to the left and right. They make enemies sticky for {} seconds.",
		"detail_values": ["4", "6", "7"],
		"levels": [
			{"summary": "Sticky lasts 4s", "stats": {"honey": {"shot_sticky_mult": {"op": "set", "value": 1.0}}}},
			{"summary": "Sticky lasts 6s", "stats": {"honey": {"shot_sticky_mult": {"op": "set", "value": 1.5}}}},
			{"summary": "Sticky lasts 7s", "stats": {"honey": {"shot_sticky_mult": {"op": "set", "value": 1.75}}}},
		],
	},
	{
		"id": "hive_sticky_burst",
		# player/player_honey_powers.gd on_enemy_died().
		"name": "Sticky Surge",
		"description": "Enemies killed by your main shot sometimes burst into honey, which makes other enemies sticky.",
		"details": "Enemies killed by your main shot have a {} chance to burst into 8 honey globs. Each glob does 1 damage and makes enemies sticky for 4 seconds.",
		"detail_values": ["30%", "40%", "50%"],
		"levels": [
			{"summary": "30% chance per kill", "stats": {"honey": {"burst_chance": {"op": "set", "value": 0.3}}}},
			{"summary": "40% chance per kill", "stats": {"honey": {"burst_chance": {"op": "set", "value": 0.4}}}},
			{"summary": "50% chance per kill", "stats": {"honey": {"burst_chance": {"op": "set", "value": 0.5}}}},
		],
	},
	{
		"id": "hive_gooey_landing",
		# PlayerMovement.on_dash_end() -> PlayerHoneyPowers.fire_jump_walls().
		"name": "Gooey Grounding",
		"description": "Landing a jump fires walls of honey, which damage enemies and make them sticky.",
		"details": "Landing a jump fires 3 honey walls forward. They do 2 damage and make enemies sticky for {} seconds.",
		"detail_values": ["4", "6", "7"],
		"levels": [
			{"summary": "Sticky lasts 4s", "stats": {"honey": {"landing_sticky_mult": {"op": "set", "value": 1.0}}}},
			{"summary": "Sticky lasts 6s", "stats": {"honey": {"landing_sticky_mult": {"op": "set", "value": 1.5}}}},
			{"summary": "Sticky lasts 7s", "stats": {"honey": {"landing_sticky_mult": {"op": "set", "value": 1.75}}}},
		],
	},
	{
		"id": "hive_adhesive_bubble",
		# bullets/bubble.gd _on_area_entered() (enemy contact).
		"name": "Gluey Glob",
		"description": "Bubbles make the enemies they bounce off of sticky.",
		"details": "Bubbles make the enemies they bounce off of sticky for {} seconds.",
		"detail_values": ["4", "6", "7"],
		"levels": [
			{"summary": "Sticky lasts 4s", "stats": {"honey": {"bubble_sticky_mult": {"op": "set", "value": 1.0}}}},
			{"summary": "Sticky lasts 6s", "stats": {"honey": {"bubble_sticky_mult": {"op": "set", "value": 1.5}}}},
			{"summary": "Sticky lasts 7s", "stats": {"honey": {"bubble_sticky_mult": {"op": "set", "value": 1.75}}}},
		],
	},
	{
		"id": "hive_gooey_liftoff",
		# PlayerMovement.start_dash() -> PlayerHoneyPowers.fire_jump_walls().
		"name": "Gooey Getaway",
		"description": "Starting a jump fires walls of honey, which damage enemies and make them sticky.",
		"details": "Starting a jump fires 3 honey walls forward. They do 2 damage and make enemies sticky for {} seconds.",
		"detail_values": ["4", "6", "7"],
		"levels": [
			{"summary": "Sticky lasts 4s", "stats": {"honey": {"liftoff_sticky_mult": {"op": "set", "value": 1.0}}}},
			{"summary": "Sticky lasts 6s", "stats": {"honey": {"liftoff_sticky_mult": {"op": "set", "value": 1.5}}}},
			{"summary": "Sticky lasts 7s", "stats": {"honey": {"liftoff_sticky_mult": {"op": "set", "value": 1.75}}}},
		],
	},
	{
		"id": "hive_extra_sticky",
		"retired": true,   # off the Color Powerups sheet 2026-12-17 - coming back as an alteration (see RETIRED below)
		# Normally sticky slows 40% (bosses 20%); this multiplies the slow - see sticky_status.gd.
		"requires_sticky_source": true,
		"name": "Extra Sticky",
		"description": "Sticky slows enemies even more.",
		"levels": [
			{"summary": "Sticky slows 50%", "stats": {"honey": {"sticky_slow_mult": {"op": "set", "value": 1.25}}}},
			{"summary": "Sticky slows 60%", "stats": {"honey": {"sticky_slow_mult": {"op": "set", "value": 1.5}}}},
			{"summary": "Sticky slows 70%", "stats": {"honey": {"sticky_slow_mult": {"op": "set", "value": 1.75}}}},
		],
	},
	{
		"id": "hive_flies",
		"retired": true,   # off the Color Powerups sheet 2026-12-17 - coming back as an alteration (see RETIRED below)
		# 0.15 damage every 0.5s x the multiplier - sticky_status.gd FlySwarm.
		"requires_sticky_source": true,
		"name": "Attracting Flys",
		"description": "Sticky enemies attract a swarm of flies that slowly damage them.",
		"levels": [
			{"summary": "Flies: 0.3 damage/s", "stats": {"honey": {"fly_damage_mult": {"op": "set", "value": 1.0}}}},
			{"summary": "Flies: 0.375 damage/s", "stats": {"honey": {"fly_damage_mult": {"op": "set", "value": 1.25}}}},
			{"summary": "Flies: 0.45 damage/s", "stats": {"honey": {"fly_damage_mult": {"op": "set", "value": 1.5}}}},
		],
	},
	{
		"id": "hive_stockpile",
		"retired": true,   # off the Color Powerups sheet 2026-12-17 - coming back as an alteration (see RETIRED below)
		# player/player_honeycombs.gd add_stockpile_kill(). The health is a flat run modifier.
		"requires_comb_source": true,
		"name": "Syrup Stockpile",
		"description": "While you have a honeycomb, killing sticky enemies fills it with honey. Every 5 sticky kills permanently raises your max health.",
		"levels": [
			{"summary": "+1 max health per 5 kills", "stats": {"honey": {"stockpile_health": {"op": "set", "value": 1.0}}}},
			{"summary": "+1.5 max health per 5 kills", "stats": {"honey": {"stockpile_health": {"op": "set", "value": 1.5}}}},
			{"summary": "+2 max health per 5 kills", "stats": {"honey": {"stockpile_health": {"op": "set", "value": 2.0}}}},
		],
	},
	{
		"id": "hive_structural_burst",
		# bubble.gd create_pop_damage() (bubble_jump_pop) -> PlayerHoneyPowers.grant_comb().
		"name": "Rupturous Reconstruction",
		"description": "Popping a bubble by jumping on it gives you a honeycomb, which blocks a hit.",
		"details": "Jumping on a bubble gives you a honeycomb that blocks the next hit you take. It lasts {} seconds, and you can hold up to 3.",
		"detail_values": ["20", "30", "35"],
		"levels": [
			{"summary": "Honeycombs last 20s", "stats": {"honey": {"burst_comb_mult": {"op": "set", "value": 1.0}}}},
			{"summary": "Honeycombs last 30s", "stats": {"honey": {"burst_comb_mult": {"op": "set", "value": 1.5}}}},
			{"summary": "Honeycombs last 35s", "stats": {"honey": {"burst_comb_mult": {"op": "set", "value": 1.75}}}},
		],
	},
	{
		"id": "hive_waxy_reconstruction",
		# PlayerHealth.take_damage().
		"name": "Comb Conversion",
		"description": "Taking damage gives you a honeycomb, which blocks a hit.",
		"details": "Taking damage gives you a honeycomb that blocks the next hit you take. It lasts {} seconds, and you can hold up to 3.",
		"detail_values": ["20", "30", "35"],
		"levels": [
			{"summary": "Honeycombs last 20s", "stats": {"honey": {"waxy_comb_mult": {"op": "set", "value": 1.0}}}},
			{"summary": "Honeycombs last 30s", "stats": {"honey": {"waxy_comb_mult": {"op": "set", "value": 1.5}}}},
			{"summary": "Honeycombs last 35s", "stats": {"honey": {"waxy_comb_mult": {"op": "set", "value": 1.75}}}},
		],
	},
	{
		"id": "hive_power_comb",
		# player.gd apply_random_powerup().
		"name": "Waxy Windup",
		"description": "Getting a power-up from a bubble also gives you a honeycomb, which blocks a hit.",
		"details": "Getting a power-up from a bubble also gives you a honeycomb that blocks the next hit you take. It lasts {} seconds, and you can hold up to 3.",
		"detail_values": ["20", "30", "35"],
		"levels": [
			{"summary": "Honeycombs last 20s", "stats": {"honey": {"power_comb_mult": {"op": "set", "value": 1.0}}}},
			{"summary": "Honeycombs last 30s", "stats": {"honey": {"power_comb_mult": {"op": "set", "value": 1.5}}}},
			{"summary": "Honeycombs last 35s", "stats": {"honey": {"power_comb_mult": {"op": "set", "value": 1.75}}}},
		],
	},
	{
		"id": "hive_architectural_integrity",
		"retired": true,   # off the Color Powerups sheet 2026-12-17 - coming back as an alteration (see RETIRED below)
		# Max honeycombs 3 -> 4 at every level.
		"requires_comb_source": true,
		"name": "Architectural Integrity",
		"description": "You can hold one more honeycomb at a time, and every honeycomb lasts longer.",
		"levels": [
			{"summary": "Honeycombs last x1.25", "stats": {"honey": {"comb_duration_mult": {"op": "set", "value": 1.25}, "comb_extra_capacity": {"op": "set", "value": 1}}}},
			{"summary": "Honeycombs last x1.5", "stats": {"honey": {"comb_duration_mult": {"op": "set", "value": 1.5}, "comb_extra_capacity": {"op": "set", "value": 1}}}},
			{"summary": "Honeycombs last x1.75", "stats": {"honey": {"comb_duration_mult": {"op": "set", "value": 1.75}, "comb_extra_capacity": {"op": "set", "value": 1}}}},
		],
	},
	{
		"id": "hive_fabrication",
		# Power-ups are counted ONCE, when you first get it (Stats.fabrication_powerup_count); the
		# max-health multiplier itself is added in get_level_stats().
		"name": "Flawless Fabrication",
		"description": "Raises your max health for every power-up you have when you get this.",
		"details": "Raises your max health by {} for every other power-up you had when you first got this.",
		"detail_values": ["1%", "2%", "3%"],
		"levels": [
			{"summary": "+1% max health per power-up", "stats": {"honey": {"fabrication_pct": {"op": "set", "value": 0.01}}}},
			{"summary": "+2% max health per power-up", "stats": {"honey": {"fabrication_pct": {"op": "set", "value": 0.02}}}},
			{"summary": "+3% max health per power-up", "stats": {"honey": {"fabrication_pct": {"op": "set", "value": 0.03}}}},
		],
	},
	{
		"id": "hive_bullet_shield",
		# bullets/bullet.gd handle_enemy_bullet_collision(). The shot is used up after its last block.
		"name": "Bullet Barrier",
		"description": "Your main shot destroys enemy bullets.",
		"details": "Each main shot can destroy {} enemy {bullet|bullets}.",
		"detail_values": ["1", "2", "3"],
		"levels": [
			{"summary": "Cancels 1 enemy bullet per shot", "stats": {"bullet": {"enemy_bullet_blocks": {"op": "set", "value": 1}}}},
			{"summary": "Cancels 2 enemy bullets per shot", "stats": {"bullet": {"enemy_bullet_blocks": {"op": "set", "value": 2}}}},
			{"summary": "Cancels 3 enemy bullets per shot", "stats": {"bullet": {"enemy_bullet_blocks": {"op": "set", "value": 3}}}},
		],
	},
	{
		"id": "hive_split_shot",
		# PlayerShooting.shoot_single(). Fire rate x1.1 = time between shots / 1.1.
		"name": "Split Shot",
		"description": "Your main shot also fires diagonally, but doesn't travel as far.",
		"details": "Your main shot also fires two extra shots, 45 degrees to the left and right, but every shot's range is 30% shorter. It fires {}x as often.",
		"detail_values": ["1", "1.1", "1.2"],
		"levels": [
			{"summary": "Fire rate normal", "stats": {"player": {"split_shot": {"op": "set", "value": true}, "shoot_cooldown": {"op": "mult", "value": 1.0}}, "bullet": {"max_distance": {"op": "mult", "value": 0.7}}}},
			{"summary": "Fire rate x1.1", "stats": {"player": {"split_shot": {"op": "set", "value": true}, "shoot_cooldown": {"op": "mult", "value": 0.9091}}, "bullet": {"max_distance": {"op": "mult", "value": 0.7}}}},
			{"summary": "Fire rate x1.2", "stats": {"player": {"split_shot": {"op": "set", "value": true}, "shoot_cooldown": {"op": "mult", "value": 0.8333}}, "bullet": {"max_distance": {"op": "mult", "value": 0.7}}}},
		],
	},
]

# Power-ups that make enemies sticky. Owning any of these unlocks power-ups
# flagged "requires_sticky_source" (Extra Sticky, Attracting Flys). (The
# hive FORM's honey walls also make enemies sticky, but a form isn't owned.)
const STICKY_SOURCE_POWERUP_IDS: Array[String] = [
	"hive_honey_shot",
	"hive_sticky_burst",
	"hive_gooey_landing",
	"hive_adhesive_bubble",
	"hive_gooey_liftoff",
]

# Power-ups that give honeycombs. Owning any of these unlocks power-ups
# flagged "requires_comb_source" (Honey Stockpile, Architectural Integrity).
const COMB_SOURCE_POWERUP_IDS: Array[String] = [
	"hive_structural_burst",
	"hive_waxy_reconstruction",
	"hive_power_comb",
]

## ===== WHITE (flower) POWER-UPS =====
## Built around the "seeded" status (status_effects/seeded_status.gd): a
## seeded enemy gets a flower blooming on it 1 second later for 1 damage per
## second it was seeded (since 2026-12-17); an enemy that dies while seeded or from the
## bloom drops a petal that heals 1. Shared code: player/player_seed_powers.gd.
const WHITE_POWERUPS: Array[Dictionary] = [
	{
		"id": "white_flower_laser",
		# player/player_seed_powers.gd _update_secondary_laser(). Charges 0.9s, 0.5 damage every 0.15s (averaged), 0.5s rest after each laser.
		"name": "Secondary Shot: Blossoming Beam",
		"description": "Your ship also charges and fires a laser next to your main shot.",
		"details": "While you hold shoot, a laser charges for 0.9 seconds just left of your main shot, then fires straight up for {} {second|seconds}. It does 0.5 damage every 0.15 seconds and stops at the first enemy it hits.",
		"detail_values": ["0.5", "0.75", "1"],
		"levels": [
			{"summary": "Laser lasts 0.5s", "stats": {"seed": {"secondary_laser_mult": {"op": "set", "value": 1.0}}}},
			{"summary": "Laser lasts 0.75s", "stats": {"seed": {"secondary_laser_mult": {"op": "set", "value": 1.5}}}},
			{"summary": "Laser lasts 1s", "stats": {"seed": {"secondary_laser_mult": {"op": "set", "value": 2.0}}}},
		],
	},
	{
		"id": "white_spreading_roots",
		# player/player_seed_powers.gd _update_roots(). Base radius 30px = the normal jump shockwave size, but fixed; every level is 30% bigger than 1 / 1.5 / 1.75x that.
		"name": "Rampant Roots",
		"description": "Enemies that come close to your ship become seeded.",
		"details": "Enemies within {} pixels of your ship become seeded. This doesn't work while you're jumping.",
		"detail_values": ["39", "59", "68"],
		"levels": [
			{"summary": "Seeds within 39px", "stats": {"seed": {"roots_radius_mult": {"op": "set", "value": 1.3}}}},
			{"summary": "Seeds within 58.5px", "stats": {"seed": {"roots_radius_mult": {"op": "set", "value": 1.95}}}},
			{"summary": "Seeds within 68.25px", "stats": {"seed": {"roots_radius_mult": {"op": "set", "value": 2.275}}}},
		],
	},
	{
		"id": "white_seed_dispersal",
		# player/player_seed_powers.gd seed_with_landing_shockwave() (called by
		# player_movement.gd when the landing shockwave spawns).
		"name": "Dispersal Dive",
		"description": "Landing a jump seeds the enemies it hits.",
		"details": "Landing a jump seeds every enemy within {} pixels, or everything the shockwave hits if that's bigger.",
		"detail_values": ["30", "45", "52.5"],
		"levels": [
			{"summary": "Seeds within 30px", "stats": {"seed": {"dispersal_radius_mult": {"op": "set", "value": 1.0}}}},
			{"summary": "Seeds within 45px", "stats": {"seed": {"dispersal_radius_mult": {"op": "set", "value": 1.5}}}},
			{"summary": "Seeds within 52.5px", "stats": {"seed": {"dispersal_radius_mult": {"op": "set", "value": 1.75}}}},
		],
	},
	{
		"id": "white_germination_blast",
		# bullets/bubble.gd create_pop_damage(). Jump pop radius is 72px (80 x 0.9).
		"name": "Germination Gale",
		"description": "Popping a bubble by jumping on it seeds nearby enemies.",
		"details": "Jumping on a bubble seeds every enemy within {} pixels, just before the explosion hits them.",
		"detail_values": ["72", "86", "101"],
		"levels": [
			{"summary": "Seeds within 72px", "stats": {"seed": {"germination_radius_mult": {"op": "set", "value": 1.0}}}},
			{"summary": "Seeds within 86px", "stats": {"seed": {"germination_radius_mult": {"op": "set", "value": 1.2}}}},
			{"summary": "Seeds within 101px", "stats": {"seed": {"germination_radius_mult": {"op": "set", "value": 1.4}}}},
		],
	},
	{
		"id": "white_seed_carrier",
		# bullets/bubble.gd _update_seed_carrier().
		"name": "Circumferential Carrier",
		"description": "Charged bubbles seed the enemies they touch.",
		"details": "Charged (blue) bubbles seed every enemy within {}x the bubble's size.",
		"detail_values": ["1", "1.3", "1.6"],
		"levels": [
			{"summary": "Seeds enemies it touches", "stats": {"seed": {"carrier_radius_mult": {"op": "set", "value": 1.0}}}},
			{"summary": "Seeds within 1.3x its size", "stats": {"seed": {"carrier_radius_mult": {"op": "set", "value": 1.3}}}},
			{"summary": "Seeds within 1.6x its size", "stats": {"seed": {"carrier_radius_mult": {"op": "set", "value": 1.6}}}},
		],
	},
	{
		"id": "white_growing_nutrients",
		"retired": true,   # off the Color Powerups sheet 2026-12-17 - coming back as an alteration (see RETIRED below)
		# Multiplies the normal 50% bloom - status_effects/seeded_status.gd.
		"requires_seed_source": true,
		"name": "Nourishing Nutrients",
		"description": "Blooming flowers deal more damage.",
		"levels": [
			{"summary": "Bloom deals 75% of stored damage", "stats": {"seed": {"bloom_damage_mult": {"op": "set", "value": 1.5}}}},
			{"summary": "Bloom deals 100% of stored damage", "stats": {"seed": {"bloom_damage_mult": {"op": "set", "value": 2.0}}}},
			{"summary": "Bloom deals 125% of stored damage", "stats": {"seed": {"bloom_damage_mult": {"op": "set", "value": 2.5}}}},
		],
	},
	{
		"id": "white_healing_petals",
		"retired": true,   # off the Color Powerups sheet 2026-12-17 - coming back as an alteration (see RETIRED below)
		# Normal petal heals 1. Health is whole numbers, so fractions build up to a full point.
		"requires_seed_source": true,
		"name": "Pharmacutical Petals",
		"description": "Petals dropped by blooms heal you more.",
		"levels": [
			{"summary": "Petals heal 1.5", "stats": {"seed": {"petal_heal": {"op": "set", "value": 1.5}}}},
			{"summary": "Petals heal 2", "stats": {"seed": {"petal_heal": {"op": "set", "value": 2.0}}}},
			{"summary": "Petals heal 2.5", "stats": {"seed": {"petal_heal": {"op": "set", "value": 2.5}}}},
		],
	},
	{
		"id": "white_photosynthesis",
		"retired": true,   # off the Color Powerups sheet 2026-12-17 - coming back as an alteration (see RETIRED below)
		# Only the laser part of the stored damage - status_effects/seeded_status.gd.
		"requires_seed_source": true,
		"name": "Photosynthesis",
		"description": "Laser damage to a seeded enemy counts extra when its flower blooms.",
		"levels": [
			{"summary": "Laser damage x1.5 in blooms", "stats": {"seed": {"laser_bloom_mult": {"op": "set", "value": 1.5}}}},
			{"summary": "Laser damage x2 in blooms", "stats": {"seed": {"laser_bloom_mult": {"op": "set", "value": 2.0}}}},
			{"summary": "Laser damage x2.5 in blooms", "stats": {"seed": {"laser_bloom_mult": {"op": "set", "value": 2.5}}}},
		],
	},
	{
		"id": "white_rebirth_budding",
		# BaseEnemy.die() -> PlayerSeedPowers.on_enemy_died(). Flowers: bullets/bloom_flower.gd.
		"name": "Battle Buds",
		"description": "Enemies killed by your main shot sometimes leave behind a flower that fires a laser.",
		"details": "Enemies killed by your main shot have a 50% chance to leave behind {} small {flower|flowers}. Each one charges for 0.9 seconds, then fires a laser straight up for 0.6 seconds.",
		"detail_values": ["1", "2", "3"],
		"levels": [
			{"summary": "1 flower per kill", "stats": {"seed": {"rebirth_flowers": {"op": "set", "value": 1}}}},
			{"summary": "2 flowers per kill", "stats": {"seed": {"rebirth_flowers": {"op": "set", "value": 2}}}},
			{"summary": "3 flowers per kill", "stats": {"seed": {"rebirth_flowers": {"op": "set", "value": 3}}}},
		],
	},
	{
		"id": "white_jumping_bloom",
		# PlayerMovement.start_dash() -> PlayerSeedPowers.on_jump_start().
		"name": "Bouncing Bloom",
		"description": "Jumping leaves behind a flower that fires a laser.",
		"details": "Jumping leaves behind {} small {flower|flowers}. Each one charges for 0.9 seconds, then fires a laser straight up for 0.6 seconds.",
		"detail_values": ["1", "2", "3"],
		"levels": [
			{"summary": "1 flower per jump", "stats": {"seed": {"jump_flowers": {"op": "set", "value": 1}}}},
			{"summary": "2 flowers per jump", "stats": {"seed": {"jump_flowers": {"op": "set", "value": 2}}}},
			{"summary": "3 flowers per jump", "stats": {"seed": {"jump_flowers": {"op": "set", "value": 3}}}},
		],
	},
	{
		"id": "white_bubble_bloom",
		# Bubble._bounce_off_player() -> PlayerSeedPowers.on_bubble_bounce().
		"name": "Bubble Bloom",
		"description": "Bubbles that bounce off your ship leave behind a flower that fires a laser.",
		"details": "Bubbles that bounce off your ship leave behind {} small {flower|flowers}, at most once per second. Each one charges for 0.9 seconds, then fires a laser straight up for 0.6 seconds.",
		"detail_values": ["1", "2", "3"],
		"levels": [
			{"summary": "1 flower per bounce", "stats": {"seed": {"bubble_flowers": {"op": "set", "value": 1}}}},
			{"summary": "2 flowers per bounce", "stats": {"seed": {"bubble_flowers": {"op": "set", "value": 2}}}},
			{"summary": "3 flowers per bounce", "stats": {"seed": {"bubble_flowers": {"op": "set", "value": 3}}}},
		],
	},
	{
		"id": "white_speedy_synthesis",
		"retired": true,   # off the Color Powerups sheet 2026-12-17 - coming back as an alteration (see RETIRED below)
		# Flower form laser, Secondary Shot: Flower Laser and bloom flowers.
		# Only offered once the player owns a laser power-up (LASER_SOURCE_POWERUP_IDS).
		"requires_laser_source": true,
		"name": "Speedy Synthesis",
		"description": "Every laser you fire charges faster.",
		"levels": [
			{"summary": "Laser charge 80%", "stats": {"seed": {"laser_charge_mult": {"op": "set", "value": 0.8}}}},
			{"summary": "Laser charge 70%", "stats": {"seed": {"laser_charge_mult": {"op": "set", "value": 0.7}}}},
			{"summary": "Laser charge 60%", "stats": {"seed": {"laser_charge_mult": {"op": "set", "value": 0.6}}}},
		],
	},
	{
		"id": "white_bombastic_burst",
		# Jump cooldown x2 at every level.
		"name": "Bombastic Burst",
		"description": "Landing a jump does more damage to a bigger area, but your jump recharges slower.",
		"details": "The shockwave from landing a jump is {}x as big and does {}x damage, but your jump takes twice as long to recharge.",
		"detail_values": [["2", "2"], ["2.25", "2.25"], ["2.5", "2.5"]],
		"levels": [
			{"summary": "Shockwave size and damage x2", "stats": {"player": {"dash_cooldown": {"op": "mult", "value": 2.0}, "jump_damage": {"op": "mult", "value": 2.0}, "jump_shockwave_radius": {"op": "mult", "value": 2.0}}}},
			{"summary": "Shockwave size and damage x2.25", "stats": {"player": {"dash_cooldown": {"op": "mult", "value": 2.0}, "jump_damage": {"op": "mult", "value": 2.25}, "jump_shockwave_radius": {"op": "mult", "value": 2.25}}}},
			{"summary": "Shockwave size and damage x2.5", "stats": {"player": {"dash_cooldown": {"op": "mult", "value": 2.0}, "jump_damage": {"op": "mult", "value": 2.5}, "jump_shockwave_radius": {"op": "mult", "value": 2.5}}}},
		],
	},
	{
		"id": "white_meticulous_mending",
		# BaseLevel.change_levels() -> PlayerSeedPowers.heal_after_level().
		"name": "Meticulous Mending",
		"description": "Heals you a little every time you clear a level.",
		"details": "Heals {} of your max health every time you clear a level.",
		"detail_values": ["5%", "7.5%", "10%"],
		"levels": [
			{"summary": "Heal 5% after each level", "stats": {"seed": {"level_heal_pct": {"op": "set", "value": 0.05}}}},
			{"summary": "Heal 7.5% after each level", "stats": {"seed": {"level_heal_pct": {"op": "set", "value": 0.075}}}},
			{"summary": "Heal 10% after each level", "stats": {"seed": {"level_heal_pct": {"op": "set", "value": 0.1}}}},
		],
	},
	{
		"id": "white_sequential_shot",
		# PlayerShooting.shoot(). Follow-ups 0.05s apart. Damage x0.5 at every level.
		"name": "Sequential Shot",
		"description": "Extra shots follow right behind your main shot, but they all do less damage.",
		"details": "{} extra {shot follows|shots follow} right behind each main shot, but every shot does 50% less damage.",
		"detail_values": ["1", "2", "3"],
		"levels": [
			{"summary": "+1 shot behind", "stats": {"player": {"sequential_shots": {"op": "set", "value": 1}}, "bullet": {"damage": {"op": "mult", "value": 0.5}}}},
			{"summary": "+2 shots behind", "stats": {"player": {"sequential_shots": {"op": "set", "value": 2}}, "bullet": {"damage": {"op": "mult", "value": 0.5}}}},
			{"summary": "+3 shots behind", "stats": {"player": {"sequential_shots": {"op": "set", "value": 3}}, "bullet": {"damage": {"op": "mult", "value": 0.5}}}},
		],
	},
]

# Power-ups that seed enemies. Owning any of these unlocks power-ups flagged
# "requires_seed_source" (Growing Nutrients, Healing Petals, Photosynthesis).
# (The flower FORM's laser also seeds, but a form isn't owned.)
const SEED_SOURCE_POWERUP_IDS: Array[String] = [
	"white_spreading_roots",
	"white_seed_dispersal",
	"white_germination_blast",
	"white_seed_carrier",
]

# Power-ups that fire lasers. Owning any of these unlocks power-ups flagged
# "requires_laser_source" (Speedy Synthesis). (The flower FORM's laser
# doesn't count - a form isn't owned.)
const LASER_SOURCE_POWERUP_IDS: Array[String] = [
	"white_flower_laser",
	"white_rebirth_budding",
	"white_jumping_bloom",
	"white_bubble_bloom",
]

## ===== MIXED (cross-status) POWER-UPS =====
## One for each pair of the yellow / orange / white statuses: whenever an
## enemy gets either status, it gets the other one too (BaseEnemy.
## apply_status_effect() - Stats "player"/"link_*").
##
## Only offered when two bubbles of BOTH types combine (e.g. a yellow and an
## orange bubble - "pair" below), and only once the player owns a power-up
## that causes either status (see _cross_eligible()). Then it joins that
## fusion's pool and is as likely as any other power-up in it. One level only
## - can't be upgraded. Not sold in the shop.
const CROSS_POWERUPS: Array[Dictionary] = [
	{
		"id": "cross_pollen_sticky",
		"pair": ["yellow", "hive"],
		"statuses": ["pollinated", "sticky"],
		"name": "Honeyed Pollen",
		"description": "Pollinated enemies also become sticky, and the other way around.",
		"details": "Pollinated enemies also become sticky, and sticky enemies also become pollinated.",
		"levels": [
			{"summary": "Pollinated <-> sticky", "stats": {"player": {"link_pollen_sticky": {"op": "set", "value": true}}}},
		],
	},
	{
		"id": "cross_pollen_seed",
		"pair": ["yellow", "flower"],
		"statuses": ["pollinated", "seeded"],
		"name": "Seeded Pollen",
		"description": "Pollinated enemies also become seeded, and the other way around.",
		"details": "Pollinated enemies also become seeded, and seeded enemies also become pollinated.",
		"levels": [
			{"summary": "Pollinated <-> seeded", "stats": {"player": {"link_pollen_seed": {"op": "set", "value": true}}}},
		],
	},
	{
		"id": "cross_sticky_seed",
		"pair": ["hive", "flower"],
		"statuses": ["sticky", "seeded"],
		"name": "Sticky Roots",
		"description": "Sticky enemies also become seeded, and the other way around.",
		"details": "Sticky enemies also become seeded, and seeded enemies also become sticky.",
		"levels": [
			{"summary": "Sticky <-> seeded", "stats": {"player": {"link_sticky_seed": {"op": "set", "value": true}}}},
		],
	},
]
const CROSS_ACCENT_COLOR := Color(0.85, 0.75, 1.0)

# enemy_type (as returned by e.g. YellowEnemy.get_enemy_type()) -> pool of
# power-ups that type's power bubbles can grant. Add more enemy types here
# (e.g. "red") once their power-ups are designed.
const POWERUPS_BY_ENEMY_TYPE: Dictionary = {
	"yellow": YELLOW_POWERUPS,
	"hive": ORANGE_POWERUPS,
	"flower": WHITE_POWERUPS,
}

# Page / label name for an enemy type's power-ups when it isn't just the
# type in capitals (the hive's power-ups are the ORANGE ones).
const ENEMY_TYPE_TITLES: Dictionary = {
	"hive": "ORANGE",
	"flower": "WHITE",
}

# enemy_type -> accent color PowerupPopup uses for that type's border/header
# (see PowerupPopup.show_powerup()). Add an entry here alongside each new
# entry in POWERUPS_BY_ENEMY_TYPE so its popups get their own color.
const ENEMY_TYPE_ACCENT_COLORS: Dictionary = {
	"yellow": Color(1.0, 0.85882353, 0.2),
	"gray": Color(0.42, 0.44, 0.5),   # darker so it never reads as white
	"hive": Color(1.0, 0.6, 0.15),
	"flower": Color(0.95, 0.95, 0.95),
}

# Fallback accent color for a power-up whose enemy type isn't in
# ENEMY_TYPE_ACCENT_COLORS yet (also PowerupPopup's own default).
const DEFAULT_ACCENT_COLOR := Color(0.54901961, 0.85098039, 1.0)


## ===== POWER-UP LEVELS =====
##
## A power-up can have LEVELS. Instead of a single "stats" dict, a leveled
## power-up has a "levels" array - one entry per level, level 1 first:
##
##     "levels": [
##         {"summary": "Speed x1.5",  "stats": { ...level 1 stat changes... }},
##         {"summary": "Speed x1.75", "stats": { ...level 2 stat changes... }},
##         {"summary": "Speed x2",    "stats": { ...level 3 stat changes... }},
##     ],
##
## Getting the same power-up again moves it up one level (up to the last
## entry). Each level's "stats" REPLACE the previous level's (they are not
## stacked on top), so write each level as the full effect at that level -
## e.g. speed x1.75 at level 2, not "another x1.17". "summary" is the short
## line shown on popups/cards/the HUD for that level.
##
## Levels are tracked by Stats (see stats.gd - get_powerup_level()): levels
## earned this level (power bubbles) sit on top of levels kept for the run
## (end-of-level choice / shop / test menu), capped at the last level.
##
## To make any power-up leveled - including the yellow ones below - just
## swap its "stats" for a "levels" array. Power-ups that still use plain
## "stats" keep the old behavior (each pickup stacks another copy).

## ===== GRAY POWER-UPS =====
##
## A second, separate pool from POWERUPS_BY_ENEMY_TYPE - plain, dependable
## power-ups (more damage, more speed, more health, penetration). Offered as
## shop cards alongside the colored ones (since 2026-12-11 - see
## get_all_available_powerups()). Granted by gray-form power bubbles, and exactly
## one random gray power-up is added to the end-of-level choice popup
## whenever the player earned fewer than BaseLevel.MAX_POWERUP_CHOICES
## power-ups that level (including zero) - see
## BaseLevel._offer_run_powerup_choice() / get_random_gray_powerup() below.
## All four have 3 levels.
# How fast a Homing Rounds (gray_homing) shot can turn toward its target at
# level 1, in radians per second (bullets/bullet.gd update_homing()). 1.2
# (~70 deg/s) bends a shot into an enemy ~30px off its line over 100px of
# travel; levels 2/3 are x1.3 / x1.6 (~45px / ~60px). Turning is capped and
# shots let go of a target they've passed, so they never circle it.
const HOMING_BASE_STRENGTH := 1.2

const GRAY_POWERUPS: Array[Dictionary] = [
	{
		"id": "gray_speed_up",
		"name": "Better Boosters",
		"description": "Your ship moves faster.",
		"details": "Your ship moves at {}x speed.",
		"detail_values": ["1.25", "1.5", "1.75"],
		"levels": [
			{"summary": "Speed x1.25", "stats": {"player": {"speed": {"op": "mult", "value": 1.25}}}},
			{"summary": "Speed x1.5", "stats": {"player": {"speed": {"op": "mult", "value": 1.5}}}},
			{"summary": "Speed x1.75", "stats": {"player": {"speed": {"op": "mult", "value": 1.75}}}},
		],
	},
	{
		"id": "gray_damage_up",
		"name": "Striking Shot",
		"description": "Your main shot does more damage.",
		"details": "Your main shot does {}x damage.",
		"detail_values": ["1.2", "1.4", "1.6"],
		# Enemy health is whole numbers, so fractional damage is averaged out
		# over a run of shots (x1.5 = shots alternate 1 and 2 damage) - see
		# PlayerShooting.configure_bullet().
		"levels": [
			{"summary": "Damage x1.2", "stats": {"bullet": {"damage": {"op": "mult", "value": 1.2}}}},
			{"summary": "Damage x1.4", "stats": {"bullet": {"damage": {"op": "mult", "value": 1.4}}}},
			{"summary": "Damage x1.6", "stats": {"bullet": {"damage": {"op": "mult", "value": 1.6}}}},
		],
	},
	{
		"id": "gray_health_up",
		"name": "Healthy Hull",
		"description": "Raises your max health.",
		"details": "Your max health is multiplied by {}. The extra health is added right away.",
		"detail_values": ["1.25", "1.5", "1.75"],
		"levels": [
			{"summary": "Health x1.25", "stats": {"player": {"max_shield": {"op": "mult", "value": 1.25}}}},
			{"summary": "Health x1.5", "stats": {"player": {"max_shield": {"op": "mult", "value": 1.5}}}},
			{"summary": "Health x1.75", "stats": {"player": {"max_shield": {"op": "mult", "value": 1.75}}}},
		],
	},
	{
		"id": "gray_penetration",
		"name": "Relentless Rounds",
		"description": "Your main shot penetrates enemies.",
		"details": "Your main shot penetrates {} additional {enemy|enemies}.",
		"detail_values": ["1", "2", "3"],
		# Penetration count is how many enemies a shot passes THROUGH (see
		# bullets/bullet.gd) - level 1 hits 2 enemies total, level 3 hits 4.
		"levels": [
			{"summary": "Passes through 1 enemy", "stats": {"bullet": {"penetration_count": {"op": "add", "value": 1}}}},
			{"summary": "Passes through 2 enemies", "stats": {"bullet": {"penetration_count": {"op": "add", "value": 2}}}},
			{"summary": "Passes through 3 enemies", "stats": {"bullet": {"penetration_count": {"op": "add", "value": 3}}}},
		],
	},
	{
		"id": "gray_shot_speed",
		"name": "Speedy Shot",
		"description": "Your main shot travels faster.",
		"details": "Your main shot travels at {}x speed.",
		"detail_values": ["1.25", "1.5", "1.75"],
		"levels": [
			{"summary": "Shot speed x1.25", "stats": {"bullet": {"speed": {"op": "mult", "value": 1.25}}}},
			{"summary": "Shot speed x1.5", "stats": {"bullet": {"speed": {"op": "mult", "value": 1.5}}}},
			{"summary": "Shot speed x1.75", "stats": {"bullet": {"speed": {"op": "mult", "value": 1.75}}}},
		],
	},
	{
		"id": "gray_shot_range",
		"name": "Ranged Rounds",
		"description": "Your main shot travels farther.",
		"details": "Your main shot travels {}x as far.",
		"detail_values": ["1.25", "1.5", "1.75"],
		"levels": [
			{"summary": "Shot distance x1.25", "stats": {"bullet": {"max_distance": {"op": "mult", "value": 1.25}}}},
			{"summary": "Shot distance x1.5", "stats": {"bullet": {"max_distance": {"op": "mult", "value": 1.5}}}},
			{"summary": "Shot distance x1.75", "stats": {"bullet": {"max_distance": {"op": "mult", "value": 1.75}}}},
		],
	},
	{
		"id": "gray_fire_rate",
		"name": "Furious Fire",
		"description": "Your main shot fires more often.",
		"details": "Your main shot fires {}x as often.",
		"detail_values": ["1.2", "1.4", "1.6"],
		# Fire rate x1.2 = the time between shots divided by 1.2.
		"levels": [
			{"summary": "Fire rate x1.2", "stats": {"player": {"shoot_cooldown": {"op": "mult", "value": 1.0 / 1.2}}}},
			{"summary": "Fire rate x1.4", "stats": {"player": {"shoot_cooldown": {"op": "mult", "value": 1.0 / 1.4}}}},
			{"summary": "Fire rate x1.6", "stats": {"player": {"shoot_cooldown": {"op": "mult", "value": 1.0 / 1.6}}}},
		],
	},
	{
		"id": "gray_jump_damage",
		"name": "Forceful Falling",
		"description": "Landing a jump does more damage.",
		"details": "The shockwave from landing a jump does {}x damage.",
		"detail_values": ["1.5", "2", "2.5"],
		"levels": [
			{"summary": "Jump damage x1.5", "stats": {"player": {"jump_damage": {"op": "mult", "value": 1.5}}}},
			{"summary": "Jump damage x2", "stats": {"player": {"jump_damage": {"op": "mult", "value": 2.0}}}},
			{"summary": "Jump damage x2.5", "stats": {"player": {"jump_damage": {"op": "mult", "value": 2.5}}}},
		],
	},
	{
		"id": "gray_jump_radius",
		"name": "Immense Impact",
		"description": "Landing a jump hits a bigger area.",
		"details": "The shockwave from landing a jump reaches {}x as far.",
		"detail_values": ["1.25", "1.5", "1.75"],
		"levels": [
			{"summary": "Shockwave size x1.25", "stats": {"player": {"jump_shockwave_radius": {"op": "mult", "value": 1.25}}}},
			{"summary": "Shockwave size x1.5", "stats": {"player": {"jump_shockwave_radius": {"op": "mult", "value": 1.5}}}},
			{"summary": "Shockwave size x1.75", "stats": {"player": {"jump_shockwave_radius": {"op": "mult", "value": 1.75}}}},
		],
	},
	{
		"id": "gray_bubble_charge_damage",
		"name": "Bombastic Bubble",
		"description": "Charged bubbles do more damage to enemies.",
		"details": "Charged (blue) bubbles do {}x damage to the enemies they bounce off of.",
		"detail_values": ["1.25", "1.5", "1.75"],
		"levels": [
			{"summary": "Charged bubble damage x1.25", "stats": {"bubble": {"charged_damage": {"op": "mult", "value": 1.25}}}},
			{"summary": "Charged bubble damage x1.5", "stats": {"bubble": {"charged_damage": {"op": "mult", "value": 1.5}}}},
			{"summary": "Charged bubble damage x1.75", "stats": {"bubble": {"charged_damage": {"op": "mult", "value": 1.75}}}},
		],
	},
	{
		"id": "gray_bubble_jump_pop",
		"name": "Power Pop",
		"description": "Popping a bubble by jumping on it does more damage.",
		"details": "The explosion from jumping on a bubble does {}x damage.",
		"detail_values": ["1.25", "1.5", "1.75"],
		"levels": [
			{"summary": "Jump-pop damage x1.25", "stats": {"bubble": {"jump_pop_damage_mult": {"op": "mult", "value": 1.25}}}},
			{"summary": "Jump-pop damage x1.5", "stats": {"bubble": {"jump_pop_damage_mult": {"op": "mult", "value": 1.5}}}},
			{"summary": "Jump-pop damage x1.75", "stats": {"bubble": {"jump_pop_damage_mult": {"op": "mult", "value": 1.75}}}},
		],
	},
	{
		"id": "gray_jump_cooldown",
		"name": "Hasty Hop",
		"description": "Your jump recharges faster.",
		"details": "Your jump recharges in {} of the normal time.",
		"detail_values": ["90%", "80%", "70%"],
		"levels": [
			{"summary": "Jump cooldown 90%", "stats": {"player": {"dash_cooldown": {"op": "mult", "value": 0.9}}}},
			{"summary": "Jump cooldown 80%", "stats": {"player": {"dash_cooldown": {"op": "mult", "value": 0.8}}}},
			{"summary": "Jump cooldown 70%", "stats": {"player": {"dash_cooldown": {"op": "mult", "value": 0.7}}}},
		],
	},
	{
		"id": "gray_armor",
		"name": "Impenetrable Plating",
		"description": "You take less damage from hits.",
		"details": "Every hit you take does {} less damage, but always at least 1.",
		"detail_values": ["1", "1.5", "2"],
		# Flat damage reduction - see PlayerHealth.take_damage() / ARMOR_MIN_DAMAGE.
		# Armor 1.5 is averaged over hits (1, 2, 1, 2...), like fractional damage.
		"levels": [
			{"summary": "Armor 1", "stats": {"player": {"armor": {"op": "set", "value": 1.0}}}},
			{"summary": "Armor 1.5", "stats": {"player": {"armor": {"op": "set", "value": 1.5}}}},
			{"summary": "Armor 2", "stats": {"player": {"armor": {"op": "set", "value": 2.0}}}},
		],
	},
	{
		"id": "gray_homing",
		"name": "Self-Guiding Shot",
		"description": "Your main shot curves toward enemies.",
		"details": "Your main shot curves toward the nearest enemy ahead of it, with {} homing strength.",
		"detail_values": ["100%", "130%", "160%"],
		# Level 2 / 3 turn 30% / 60% harder than level 1 (HOMING_BASE_STRENGTH).
		"levels": [
			{"summary": "Homing", "stats": {"bullet": {"homing_enabled": {"op": "set", "value": true}, "homing_strength": {"op": "set", "value": HOMING_BASE_STRENGTH * 1.0}}}},
			{"summary": "Homing +30%", "stats": {"bullet": {"homing_enabled": {"op": "set", "value": true}, "homing_strength": {"op": "set", "value": HOMING_BASE_STRENGTH * 1.3}}}},
			{"summary": "Homing +60%", "stats": {"bullet": {"homing_enabled": {"op": "set", "value": true}, "homing_strength": {"op": "set", "value": HOMING_BASE_STRENGTH * 1.6}}}},
		],
	},
	{
		"id": "gray_kill_score",
		"name": "Bounty Hunter",
		"description": "Kills are worth more points.",
		"details": "Every kill is worth {}x points.",
		"detail_values": ["1.1", "1.2", "1.3"],
		"levels": [
			{"summary": "Kill points x1.1", "stats": {"player": {"kill_score_mult": {"op": "mult", "value": 1.1}}}},
			{"summary": "Kill points x1.2", "stats": {"player": {"kill_score_mult": {"op": "mult", "value": 1.2}}}},
			{"summary": "Kill points x1.3", "stats": {"player": {"kill_score_mult": {"op": "mult", "value": 1.3}}}},
		],
	},
	{
		"id": "gray_bubble_charges",
		"name": "Bumping Bubble",
		"description": "Bubbles can hold more charges.",
		"details": "Bubbles can hold {} charges instead of 3, and take 5 more bounces to pop on their own.",
		"detail_values": ["4", "5", "6"],
		"levels": [
			{"summary": "Bubble charges +1 (4), +5 bounces", "stats": {"bubble": {"shot_charge_max": {"op": "add", "value": 1}, "bounce_pop_bonus": {"op": "add", "value": 5}}}},
			{"summary": "Bubble charges +2 (5), +5 bounces", "stats": {"bubble": {"shot_charge_max": {"op": "add", "value": 2}, "bounce_pop_bonus": {"op": "add", "value": 5}}}},
			{"summary": "Bubble charges +3 (6), +5 bounces", "stats": {"bubble": {"shot_charge_max": {"op": "add", "value": 3}, "bounce_pop_bonus": {"op": "add", "value": 5}}}},
		],
	},
]

# Level override for power-bubble fusions. While set to a power-up id, EVERY
# fusion (two bubbles combining) grants exactly that power-up instead of a
# random one from the bubble's pool. Levels set it for a specific wave via
# BaseLevel.force_fusion_powerup() / clear_fusion_powerup() - e.g.
# levels/a_test.gd's bomb wave forces gray_penetration. BaseLevel._ready()
# clears it, so it never leaks into another level.
static var fusion_powerup_override_id: String = ""

# Accent color for gray power-ups (PowerupChoicePopup border/header) - kept
# separate from ENEMY_TYPE_ACCENT_COLORS since gray power-ups aren't keyed by
# an enemy type. See get_accent_color_for_powerup_id().
const GRAY_ACCENT_COLOR := Color(0.42, 0.44, 0.5)   # darker (2026-12-09) so gray never looks like white


static func get_random_gray_powerup(exclude_ids: Array = []) -> Dictionary:
	"""Pick one random power-up from GRAY_POWERUPS that ISN'T already at its
	max level for the run - the standard, always-available fallback offered
	at the end of a level whenever the player earned fewer than
	MAX_POWERUP_CHOICES power-ups that level (see
	BaseLevel._offer_run_powerup_choice()). Returns an empty dict if every
	gray power-up is maxed (or GRAY_POWERUPS is empty)."""
	var pool: Array = []
	for powerup: Dictionary in GRAY_POWERUPS:
		if powerup.get("id", "") in exclude_ids:
			continue   # already on another card
		if is_locked(powerup.get("id", "")):
			continue
		if Stats.get_run_powerup_level(powerup.get("id", "")) < get_max_level(powerup):
			pool.append(powerup)
	if pool.is_empty():
		return {}
	return pool[randi() % pool.size()]


static func get_powerups_for_enemy_type(enemy_type: String) -> Array:
	"""Return the FULL power-up pool for the given enemy type (including
	ones the player can't currently receive, e.g. gated by
	requires_pollination_source), or an empty array if that enemy type has
	no power-ups defined yet. Use get_available_powerups_for_enemy_type()
	when picking what a bubble can actually grant right now."""
	# Gray-form bubbles (from absorbing a gray enemy) grant gray power-ups.
	# Handled here rather than by adding "gray" to POWERUPS_BY_ENEMY_TYPE
	# (which other code walks for the colored types only); the shop adds the
	# gray pool itself in get_all_available_powerups().
	if enemy_type == "gray":
		return GRAY_POWERUPS
	return POWERUPS_BY_ENEMY_TYPE.get(enemy_type, [])


# ===== LOCKED BY PERMANENT UPGRADES (upgrades.gd) =====
# These power-ups never come up at random (power bubbles, shop cards and
# packs) until the permanent upgrade next to them is bought - the Bee / Hive
# / Flower Powerup Expansions and the Fusion Powers. Numbers are the "ID"
# column of the Color Powerups Sheets tab.
const UPGRADE_LOCKS := {
	# Bee Powerup Expansion 1 (22, 25-28)
	"yellow_pollen_haven": "bee_expansion_1",
	"yellow_safe_landing": "bee_expansion_1",
	"yellow_bubble_guard": "bee_expansion_1",
	"yellow_second_wind": "bee_expansion_1",
	"yellow_stinger": "bee_expansion_1",
	# Bee Powerup Expansion 2 (29-31)
	"yellow_long_shot": "bee_expansion_2",
	"yellow_bullseye": "bee_expansion_2",
	"yellow_heavy_rounds": "bee_expansion_2",
	# Hive Powerup Expansion 1 (38-42)
	"hive_flies": "hive_expansion_1",
	"hive_stockpile": "hive_expansion_1",
	"hive_structural_burst": "hive_expansion_1",
	"hive_waxy_reconstruction": "hive_expansion_1",
	"hive_power_comb": "hive_expansion_1",
	# Hive Powerup Expansion 2 (43-45)
	"hive_architectural_integrity": "hive_expansion_2",
	"hive_fabrication": "hive_expansion_2",
	"hive_bullet_shield": "hive_expansion_2",
	# Flower Powerup Expansion 1 (54-58)
	"white_photosynthesis": "flower_expansion_1",
	"white_rebirth_budding": "flower_expansion_1",
	"white_jumping_bloom": "flower_expansion_1",
	"white_bubble_bloom": "flower_expansion_1",
	"white_speedy_synthesis": "flower_expansion_1",
	# Flower Powerup Expansion 2 (59-61)
	"white_bombastic_burst": "flower_expansion_2",
	"white_meticulous_mending": "flower_expansion_2",
	"white_sequential_shot": "flower_expansion_2",
	# Fusion Powers (62-64)
	"cross_pollen_sticky": "fusion_cross_pollen_sticky",
	"cross_pollen_seed": "fusion_cross_pollen_seed",
	"cross_sticky_seed": "fusion_cross_sticky_seed",
}


# ===== SHOP PRICES =====
# What each power-up card costs in the shop. Matches the "Shop price" column
# of the Color Powerups Sheets tab - change a number there and here.
# Any power-up not listed costs DEFAULT_SHOP_PRICE. The price is also what a
# power-up scraps for (levels/shop.gd). Mixed power-ups are never shop cards
# and aren't listed (they scrap for the default).
const DEFAULT_SHOP_PRICE := 5000
const SHOP_PRICES := {
	# Gray
	"gray_speed_up": 3000,
	"gray_damage_up": 3000,
	"gray_health_up": 3000,
	"gray_penetration": 3000,
	"gray_shot_speed": 3000,
	"gray_shot_range": 3000,
	"gray_fire_rate": 3000,
	"gray_jump_damage": 3000,
	"gray_jump_radius": 3000,
	"gray_bubble_charge_damage": 3000,
	"gray_bubble_jump_pop": 3000,
	"gray_jump_cooldown": 3000,
	"gray_armor": 3000,
	"gray_homing": 3000,
	"gray_kill_score": 7000,
	"gray_bubble_charges": 3000,
	# Yellow (bee)
	"yellow_pollen_shot": 5000,
	"yellow_piercing_pollen": 5000,
	"yellow_pollen_trail": 5000,
	"yellow_pollen_pop": 5000,
	"yellow_pollen_wake": 5000,
	"yellow_pollen_haven": 5000,
	"yellow_wide_bloom": 5000,
	"yellow_pollen_split": 5000,
	"yellow_safe_landing": 5000,
	"yellow_bubble_guard": 5000,
	"yellow_second_wind": 5000,
	"yellow_stinger": 5000,
	"yellow_long_shot": 5000,
	"yellow_bullseye": 5000,
	"yellow_heavy_rounds": 5000,
	# Orange (hive)
	"hive_honey_shot": 5000,
	"hive_sticky_burst": 5000,
	"hive_gooey_landing": 5000,
	"hive_adhesive_bubble": 5000,
	"hive_gooey_liftoff": 5000,
	"hive_extra_sticky": 5000,
	"hive_flies": 5000,
	"hive_stockpile": 5000,
	"hive_structural_burst": 5000,
	"hive_waxy_reconstruction": 5000,
	"hive_power_comb": 5000,
	"hive_architectural_integrity": 5000,
	"hive_fabrication": 5000,
	"hive_bullet_shield": 5000,
	"hive_split_shot": 5000,
	# White (flower)
	"white_flower_laser": 5000,
	"white_spreading_roots": 5000,
	"white_seed_dispersal": 5000,
	"white_germination_blast": 5000,
	"white_seed_carrier": 5000,
	"white_growing_nutrients": 5000,
	"white_healing_petals": 5000,
	"white_photosynthesis": 5000,
	"white_rebirth_budding": 5000,
	"white_jumping_bloom": 5000,
	"white_bubble_bloom": 5000,
	"white_speedy_synthesis": 5000,
	"white_bombastic_burst": 5000,
	"white_meticulous_mending": 5000,
	"white_sequential_shot": 5000,
}


static func get_shop_price(powerup_id: String) -> int:
	"""Shop card price for this power-up (SHOP_PRICES, else the default)."""
	return int(SHOP_PRICES.get(powerup_id, DEFAULT_SHOP_PRICE))


# Bubble power-ups (category "bubble" below) don't come up until charging and
# popping bubbles is bought (upgrades.gd BUBBLE_POWERS), on top of any lock above.
const Upgrades := preload("res://upgrades.gd")


static func is_locked(powerup_id: String) -> bool:
	"""True if a permanent upgrade still has to be bought before this
	power-up can come up at random. Nothing is locked in Test-menu launches."""
	if get_categories(powerup_id).has(CATEGORY_BUBBLE) and not Upgrades.ability_unlocked(Upgrades.BUBBLE_POWERS):
		return true
	var upgrade_id: String = UPGRADE_LOCKS.get(powerup_id, "")
	if upgrade_id == "":
		return false
	if load("res://test_options.gd").launched_from_test_menu:
		return false
	return GameProgress.get_upgrade_level(upgrade_id) <= 0


# ===== CATEGORIES (2026-12-17) =====
# Which kinds of ability box each power-up fits (Options "Box types" - see
# GameOptions.slot_types() and the Abilities menu). Matches the "Category"
# column of the Color Powerups Sheets tab - change it there and here. A
# power-up can be in several. Anything not listed (the retired ones) fits any box.
const CATEGORY_PRIMARY := "primary"
const CATEGORY_SECONDARY := "secondary"
const CATEGORY_BUBBLE := "bubble"
const CATEGORY_JUMP := "jump"
const CATEGORY_STATS := "stats"
const POWERUP_CATEGORIES := {
	# Gray
	"gray_speed_up": ["stats"],
	"gray_damage_up": ["primary", "stats"],
	"gray_health_up": ["stats"],
	"gray_penetration": ["primary", "stats"],
	"gray_shot_speed": ["primary", "stats"],
	"gray_shot_range": ["primary", "stats"],
	"gray_fire_rate": ["primary", "stats"],
	"gray_jump_damage": ["jump", "stats"],
	"gray_jump_radius": ["jump", "stats"],
	"gray_bubble_charge_damage": ["bubble", "stats"],
	"gray_bubble_jump_pop": ["bubble", "stats"],
	"gray_jump_cooldown": ["jump", "stats"],
	"gray_armor": ["stats"],
	"gray_homing": ["primary", "stats"],
	"gray_kill_score": ["stats"],
	"gray_bubble_charges": ["bubble", "stats"],
	# Yellow
	"yellow_pollen_shot": ["secondary"],
	"yellow_piercing_pollen": ["primary"],
	"yellow_pollen_trail": ["primary"],
	"yellow_pollen_pop": ["bubble"],
	"yellow_pollen_wake": ["bubble"],
	"yellow_safe_landing": ["jump"],
	"yellow_bubble_guard": ["bubble"],
	"yellow_second_wind": ["stats"],
	"yellow_long_shot": ["primary", "stats"],
	"yellow_bullseye": ["primary", "stats"],
	"yellow_heavy_rounds": ["primary", "stats"],
	# Orange
	"hive_honey_shot": ["secondary"],
	"hive_sticky_burst": ["primary"],
	"hive_gooey_landing": ["jump"],
	"hive_adhesive_bubble": ["bubble"],
	"hive_gooey_liftoff": ["jump"],
	"hive_structural_burst": ["bubble"],
	"hive_waxy_reconstruction": ["stats"],
	"hive_power_comb": ["bubble"],
	"hive_fabrication": ["stats"],
	"hive_bullet_shield": ["primary", "stats"],
	"hive_split_shot": ["primary", "stats"],
	# White
	"white_flower_laser": ["secondary"],
	"white_spreading_roots": ["stats"],
	"white_seed_dispersal": ["jump"],
	"white_germination_blast": ["bubble"],
	"white_seed_carrier": ["bubble"],
	"white_rebirth_budding": ["primary"],
	"white_jumping_bloom": ["jump"],
	"white_bubble_bloom": ["bubble"],
	"white_bombastic_burst": ["jump", "stats"],
	"white_meticulous_mending": ["stats"],
	"white_sequential_shot": ["primary", "stats"],
	# Mixed
	"cross_pollen_sticky": ["stats"],
	"cross_pollen_seed": ["stats"],
	"cross_sticky_seed": ["stats"],
}


static func get_categories(powerup_id: String) -> Array:
	"""The box types this power-up fits (see POWERUP_CATEGORIES). Empty = any."""
	return POWERUP_CATEGORIES.get(powerup_id, [])


static func fits_box(powerup_id: String, box_type: String) -> bool:
	"""Can this power-up go in an ability box of this type? "" = an Any
	box (GameOptions.BOXES_ANY), which anything fits."""
	if box_type == "":
		return true
	var cats := get_categories(powerup_id)
	return cats.is_empty() or cats.has(box_type)


# ===== RETIRED (2026-12-17) =====
# Power-ups marked "retired": true were taken off the Color Powerups sheet and
# will come back later as ALTERATIONS (the Power Alterations tab). They're
# kept here, working, but nothing hands them out: power bubbles / combining
# bubbles, shop cards and packs all draw from
# get_available_powerups_for_enemy_type(), which skips them. The Test menu's
# power-up picker (get_every_powerup()) can still give them for testing.
static func is_retired(powerup_id: String) -> bool:
	return bool(get_powerup_by_id(powerup_id).get("retired", false))


static func get_available_powerups_for_enemy_type(enemy_type: String) -> Array:
	"""Same as get_powerups_for_enemy_type(), but filtered down to power-ups
	the player is currently eligible to receive (e.g. excludes
	yellow_pollen_blast_radius until the player already has some way to
	apply pollination, and any leveled power-up already at max level)."""
	var pool: Array = get_powerups_for_enemy_type(enemy_type)
	var available: Array = []
	for powerup: Dictionary in pool:
		if powerup.get("retired", false):
			continue   # off the sheet for now - see RETIRED
		if is_locked(powerup.get("id", "")):
			continue
		if powerup.get("requires_pollination_source", false) and not _player_has_pollination_source():
			continue
		if powerup.get("requires_invulnerability_source", false) and not _player_owns_any(INVULNERABILITY_SOURCE_POWERUP_IDS):
			continue
		if powerup.get("requires_residue_source", false) and not _player_owns_any(RESIDUE_SOURCE_POWERUP_IDS):
			continue
		if powerup.get("requires_sticky_source", false) and not _player_owns_any(STICKY_SOURCE_POWERUP_IDS):
			continue
		if powerup.get("requires_comb_source", false) and not _player_owns_any(COMB_SOURCE_POWERUP_IDS):
			continue
		if powerup.get("requires_seed_source", false) and not _player_owns_any(SEED_SOURCE_POWERUP_IDS):
			continue
		if powerup.get("requires_laser_source", false) and not _player_owns_any(LASER_SOURCE_POWERUP_IDS):
			continue
		# A leveled power-up already at its top level has nothing left to give.
		if is_maxed(powerup.get("id", "")):
			continue
		available.append(powerup)
	return available


static func get_all_available_powerups() -> Array:
	"""Every power-up, across every enemy type's pool PLUS the gray pool, the
	player is currently eligible for (see get_available_powerups_for_enemy_type())
	- the FULL pool the overworld shop offers from (see
	get_random_shop_offers() / levels/shop.gd), as opposed to a single power
	bubble which only draws from one enemy type at a time. Mixed power-ups
	are never included."""
	var all: Array = []
	for enemy_type in POWERUPS_BY_ENEMY_TYPE:
		all.append_array(get_available_powerups_for_enemy_type(enemy_type))
	all.append_array(get_available_powerups_for_enemy_type("gray"))
	return all


static func get_random_shop_offers(count: int) -> Array:
	"""Pick up to `count` DISTINCT random power-ups from the full eligible
	pool (see get_all_available_powerups()). Used by the shop screen
	(levels/shop.gd) each time the player enters it - may return fewer than
	`count` if the eligible pool itself is smaller."""
	var pool: Array = get_all_available_powerups()
	pool.shuffle()
	return pool.slice(0, min(count, pool.size()))


static func get_powerup_pages() -> Array:
	"""Every power-up grouped by type, one group per page of the test
	picker: gray first, then each enemy type in POWERUPS_BY_ENEMY_TYPE
	(yellow...). Each page is {"title", "color", "powerups"}. New enemy
	types get their own page automatically."""
	var pages: Array = [{"title": "GRAY", "color": GRAY_ACCENT_COLOR, "powerups": GRAY_POWERUPS}]
	for enemy_type in POWERUPS_BY_ENEMY_TYPE:
		pages.append({
			"title": ENEMY_TYPE_TITLES.get(enemy_type, String(enemy_type).to_upper()),
			"color": ENEMY_TYPE_ACCENT_COLORS.get(enemy_type, DEFAULT_ACCENT_COLOR),
			"powerups": POWERUPS_BY_ENEMY_TYPE[enemy_type],
		})
	pages.append({"title": "MIXED", "color": CROSS_ACCENT_COLOR, "powerups": CROSS_POWERUPS})
	return pages


static func get_every_powerup() -> Array:
	"""EVERY power-up that exists, full stop: every enemy type's pool (see
	POWERUPS_BY_ENEMY_TYPE) UNFILTERED by eligibility gates like
	requires_pollination_source, plus every entry in GRAY_POWERUPS. Unlike
	get_all_available_powerups()/get_random_shop_offers(), this ignores
	whether the player could normally get each one yet. Used by the debug
	test menu (levels/test_menu.gd) so a developer can pick literally any
	power-up to test with."""
	var all: Array = []
	for enemy_type in POWERUPS_BY_ENEMY_TYPE:
		all.append_array(POWERUPS_BY_ENEMY_TYPE[enemy_type])
	all.append_array(GRAY_POWERUPS)
	all.append_array(CROSS_POWERUPS)
	return all


static func _player_owns_any(ids: Array[String]) -> bool:
	"""True if the player has any of these power-ups (this level, carried
	forward this run, or set from the test picker)."""
	for id in ids:
		if id in Stats.collected_powerups or id in Stats.chosen_run_powerups:
			return true
		if Stats.get_powerup_level(id) > 0:
			return true
	return false


static func _player_has_pollination_source() -> bool:
	"""True if the player has already collected a power-up that can, by
	itself, apply the "pollinated" status effect (see
	POLLINATION_SOURCE_POWERUP_IDS) - either earned this level, or chosen to
	carry forward from an earlier level this run (see
	Stats.choose_run_powerup())."""
	for collected_id in Stats.collected_powerups:
		if collected_id in POLLINATION_SOURCE_POWERUP_IDS:
			return true
	for chosen_id in Stats.chosen_run_powerups:
		if chosen_id in POLLINATION_SOURCE_POWERUP_IDS:
			return true
	# Leveled power-ups (incl. ones set from the test picker).
	for source_id in POLLINATION_SOURCE_POWERUP_IDS:
		if Stats.get_powerup_level(source_id) > 0:
			return true
	return false


static func _owns_status_source(status_name: String) -> bool:
	match status_name:
		"pollinated":
			return _player_has_pollination_source()
		"sticky":
			return _player_owns_any(STICKY_SOURCE_POWERUP_IDS)
		"seeded":
			return _player_owns_any(SEED_SOURCE_POWERUP_IDS)
	return false


static func _cross_eligible(powerup: Dictionary) -> bool:
	"""A mixed power-up needs a power-up that causes either of its statuses."""
	for status_name in powerup.get("statuses", []):
		if _owns_status_source(String(status_name)):
			return true
	return false


static func get_available_cross_powerups(combined_types: Array) -> Array:
	"""Mixed power-ups a fusion of `combined_types` can give right now: both
	of the power-up's types are in the fusion, the player owns a source of
	either status, and they don't already have it."""
	var out: Array = []
	for powerup: Dictionary in CROSS_POWERUPS:
		var pair: Array = powerup.get("pair", [])
		if pair.size() != 2 or not combined_types.has(pair[0]) or not combined_types.has(pair[1]):
			continue
		if not _cross_eligible(powerup) or is_maxed(powerup.get("id", "")):
			continue
		if is_locked(powerup.get("id", "")):
			continue
		out.append(powerup)
	return out


static func apply_random_powerup(player: Player, enemy_type: String, combined_types: Array = []) -> Dictionary:
	"""Pick a random power-up from enemy_type's pool (filtered to ones the
	player is currently eligible for) and apply it to the player via
	Stats.add_powerup() (persists for the rest of the level). Returns the
	chosen power-up dict, or an empty dict if enemy_type has no eligible
	power-ups right now. A leveled power-up the player already has goes up a
	level (see grant_for_level())."""
	if fusion_powerup_override_id != "":
		var forced := get_powerup_by_id(fusion_powerup_override_id)
		if not forced.is_empty():
			grant_for_level(forced.get("id", ""), fusion_levels())
			return forced
		push_warning("fusion_powerup_override_id '%s' isn't a real power-up id - falling back to random" % fusion_powerup_override_id)

	var pool: Array = get_available_powerups_for_enemy_type(enemy_type)
	# Mixed power-ups for the combination (e.g. yellow + orange), each as
	# likely as any other entry.
	pool.append_array(get_available_cross_powerups(combined_types))
	if pool.is_empty():
		return {}

	var powerup: Dictionary = pool[randi() % pool.size()]
	grant_for_level(powerup.get("id", ""), fusion_levels())
	return powerup


static func get_powerup_by_id(powerup_id: String) -> Dictionary:
	"""Look up a power-up's full definition (name/description/stats) by its
	id, searching across every enemy type's pool AND GRAY_POWERUPS. Used by
	PowerupPopup to turn the id from Stats.powerup_collected into display
	text, and by BaseLevel to turn Stats.collected_powerups ids back into
	full dicts for the end-of-level choice popup. Returns an empty dict if
	no power-up with that id exists."""
	for enemy_type in POWERUPS_BY_ENEMY_TYPE:
		for powerup: Dictionary in POWERUPS_BY_ENEMY_TYPE[enemy_type]:
			if powerup.get("id", "") == powerup_id:
				return powerup
	for powerup: Dictionary in GRAY_POWERUPS:
		if powerup.get("id", "") == powerup_id:
			return powerup
	for powerup: Dictionary in CROSS_POWERUPS:
		if powerup.get("id", "") == powerup_id:
			return powerup
	return {}


static func get_enemy_type_for_powerup_id(powerup_id: String) -> String:
	"""Look up which enemy type's pool a power-up id belongs to (used to
	pick the popup's accent color - see get_accent_color_for_powerup_id()).
	Empty string if no power-up with that id exists."""
	for enemy_type in POWERUPS_BY_ENEMY_TYPE:
		for powerup: Dictionary in POWERUPS_BY_ENEMY_TYPE[enemy_type]:
			if powerup.get("id", "") == powerup_id:
				return enemy_type
	return ""


static func get_accent_color_for_powerup_id(powerup_id: String) -> Color:
	"""The color PowerupPopup/PowerupChoicePopup should border/highlight
	itself with for a given power-up id: GRAY_ACCENT_COLOR for one of the
	GRAY_POWERUPS, otherwise the color for the enemy type it came from (e.g.
	yellow for a yellow-enemy power-up). Falls back to DEFAULT_ACCENT_COLOR
	for an unknown id or an enemy type with no color registered yet."""
	for powerup: Dictionary in GRAY_POWERUPS:
		if powerup.get("id", "") == powerup_id:
			return GRAY_ACCENT_COLOR
	for powerup: Dictionary in CROSS_POWERUPS:
		if powerup.get("id", "") == powerup_id:
			return CROSS_ACCENT_COLOR
	var enemy_type := get_enemy_type_for_powerup_id(powerup_id)
	return ENEMY_TYPE_ACCENT_COLORS.get(enemy_type, DEFAULT_ACCENT_COLOR)


# ===== LEVELS - helpers (see "POWER-UP LEVELS" near the top) =====

static func is_leveled(powerup: Dictionary) -> bool:
	"""True if this power-up uses a "levels" array (rather than plain
	"stats")."""
	return powerup.has("levels")


static func get_max_level(powerup: Dictionary) -> int:
	"""How many levels this power-up has (1 for a plain "stats" power-up)."""
	if is_leveled(powerup):
		return maxi(powerup["levels"].size(), 1)
	return 1


static func get_max_level_for_id(powerup_id: String) -> int:
	var powerup := get_powerup_by_id(powerup_id)
	if powerup.is_empty():
		return 1
	return get_max_level(powerup)


static func get_level_entry(powerup: Dictionary, level: int) -> Dictionary:
	"""The "levels" entry for `level` (1-based, clamped into range). For a
	plain "stats" power-up, a level-1 entry wrapping its stats."""
	if not is_leveled(powerup):
		return {"summary": "", "stats": powerup.get("stats", {})}
	var levels: Array = powerup["levels"]
	if levels.is_empty():
		return {}
	return levels[clampi(level, 1, levels.size()) - 1]


static func get_level_stats(powerup_id: String, level: int) -> Dictionary:
	"""Stat changes a leveled power-up applies at `level` (used by
	Stats.recompute()). Empty for level 0 / unknown ids."""
	if level <= 0:
		return {}
	var powerup := get_powerup_by_id(powerup_id)
	if powerup.is_empty():
		return {}
	var stats: Dictionary
	if is_leveled(powerup) and level > get_max_level(powerup) and get_max_level(powerup) >= 2:
		stats = _extrapolated_stats(powerup, level)   # Additional Power alteration (Lv4-6)
	else:
		stats = get_level_entry(powerup, level).get("stats", {})
	if powerup_id == FABRICATION_ID:
		stats = _fabrication_stats(stats)
	return stats


# ===== PAST THE TOP LEVEL (Additional Power alteration) =====
# A "stat" ability with Additional Power acts as level 4 / 5 / 6
# (player/power_alterations.gd). Those levels aren't written out - they
# continue the trend from the last two real levels: every number goes up by
# the same step again (Lv3 + (Lv3 - Lv2) for level 4, and so on). Shorter-
# is-better multipliers like fire rate (1 / 1.25, 1 / 1.5, 1 / 1.75) step
# their reciprocal instead when that's the even one (-> 1 / 2, 1 / 2.25...).
# Numbers that would cross zero stop at a tenth of the level-3 value.

static func _extrapolate_number(v2: float, v3: float, steps: int) -> float:
	if v3 > 0.0 and v2 > 0.0 and v3 < 1.0 and v2 < 1.0:
		# Evenly spaced reciprocals (fire rate) -> keep stepping those.
		var r1 := 1.0 / v2
		var r2 := 1.0 / v3
		var lin := v3 + (v3 - v2) * steps
		var d_lin := absf((v3 - v2))
		var d_rec := absf(r2 - r1)
		# Pick whichever form the designer's numbers are evenly spaced in:
		# a linear step that's a "round" number (0.1 for 0.9/0.8/0.7) vs.
		# a reciprocal step that is.
		if absf(d_rec - snappedf(d_rec, 0.05)) < 0.001 and absf(d_lin - snappedf(d_lin, 0.05)) >= 0.001:
			return 1.0 / (r2 + (r2 - r1) * steps)
		return maxf(lin, v3 * 0.1)
	var out := v3 + (v3 - v2) * steps
	if v3 > 0.0 and out <= 0.0:
		out = v3 * 0.1
	return out


static func _extrapolate_dict(d2: Dictionary, d3: Dictionary, steps: int) -> Dictionary:
	var out := {}
	for k in d3:
		var v3 = d3[k]
		var v2 = d2.get(k, null)
		if v3 is Dictionary:
			out[k] = _extrapolate_dict(v2 if v2 is Dictionary else {}, v3, steps)
		elif (v3 is float or v3 is int) and not (v3 is bool) and (v2 is float or v2 is int) and not (v2 is bool):
			var n := _extrapolate_number(float(v2), float(v3), steps)
			out[k] = int(round(n)) if (v3 is int and v2 is int) else n
		else:
			out[k] = v3
	return out


static func _extrapolated_stats(powerup: Dictionary, level: int) -> Dictionary:
	var top := get_max_level(powerup)
	var s2: Dictionary = get_level_entry(powerup, top - 1).get("stats", {})
	var s3: Dictionary = get_level_entry(powerup, top).get("stats", {})
	return _extrapolate_dict(s2, s3, level - top)


static func extrapolated_summary(powerup: Dictionary, level: int) -> String:
	"""The level text for a level past the top (Lv4-6): every number in the
	level-3 text stepped on from level 2 -> 3 ("Speed x1.75" -> "Speed x2")."""
	var top := get_max_level(powerup)
	var t2: String = String(get_level_entry(powerup, top - 1).get("summary", ""))
	var t3: String = String(get_level_entry(powerup, top).get("summary", ""))
	var re := RegEx.new()
	re.compile("\\d+(\\.\\d+)?")
	var n2 := re.search_all(t2)
	var n3 := re.search_all(t3)
	if n2.size() != n3.size() or n3.is_empty():
		return t3 + " (Lv%d)" % level
	var out := ""
	var pos := 0
	for i in n3.size():
		var a := float(n2[i].get_string())
		var b := float(n3[i].get_string())
		var v := b + (b - a) * (level - top)
		out += t3.substr(pos, n3[i].get_start() - pos) + _format_number(v)
		pos = n3[i].get_end()
	return out + t3.substr(pos)


static func _format_number(v: float) -> String:
	if is_equal_approx(v, roundf(v)):
		return str(int(roundf(v)))
	var s := "%.2f" % v
	while s.ends_with("0"):
		s = s.left(s.length() - 1)
	return s


# Exceptional Fabrication (orange): +fabrication_pct max health for every
# power-up owned at the moment it was first picked up.
const FABRICATION_ID := "hive_fabrication"

static func _fabrication_stats(level_stats: Dictionary) -> Dictionary:
	"""Exceptional Fabrication's stats for one level, plus its max-health
	multiplier: 1 + (power-ups owned when it was picked up) x the level's %.
	The count is taken once (Stats.fabrication_powerup_count) and kept, so
	later power-ups don't change it. A multiplier, so current health stays
	the same % full (player.gd _sync_max_health())."""
	if Stats.fabrication_powerup_count < 0:
		Stats.fabrication_powerup_count = count_owned_powerups([FABRICATION_ID])
	var pct: float = float(level_stats.get("honey", {}).get("fabrication_pct", {}).get("value", 0.0))
	var stats := level_stats.duplicate(true)
	stats["player"] = {"max_shield": {"op": "mult", "value": 1.0 + pct * Stats.fabrication_powerup_count}}
	return stats


static func count_owned_powerups(exclude_ids: Array = []) -> int:
	"""How many different power-ups the player has right now (any level,
	run or this level; plain ones count once however many copies)."""
	var n := 0
	for powerup: Dictionary in get_every_powerup():
		var pid: String = powerup.get("id", "")
		if pid in exclude_ids:
			continue
		if is_leveled(powerup):
			if Stats.get_powerup_level(pid) > 0:
				n += 1
		elif Stats.count_powerup_copies(pid) > 0:
			n += 1
	return n


static func get_level_summary(powerup: Dictionary, level: int) -> String:
	"""Short "what this level does" line, e.g. "Speed x1.75" ("" if the
	power-up has no per-level summaries)."""
	if level <= 0:
		return ""
	return get_level_entry(powerup, level).get("summary", "")


static func get_details(powerup: Dictionary, level: int) -> String:
	"""The detailed description at `level`, with the numbers that level up
	between *asterisks* (powerup_info.gd draws those bold and underlined)."""
	if not powerup.has("details"):
		var summary := get_level_summary(powerup, level)
		return String(powerup.get("description", "")) + ("" if summary == "" else "  (" + summary + ")")
	return fill_details(powerup["details"], powerup.get("detail_values", []), level)


static func fill_details(text: String, level_values: Array, level: int) -> String:
	"""Puts one level's values into a "details" text (see YELLOW_POWERUPS).
	Levels past the last (Additional Power) step on by the same amount."""
	if level_values.is_empty():
		return text
	var top := level_values.size()
	var values: Array = _as_list(level_values[clampi(level, 1, top) - 1]).duplicate()
	if level > top and top >= 2:
		var before := _as_list(level_values[top - 2])
		for i in values.size():
			var unit := "%" if String(values[i]).ends_with("%") else ""
			var last := float(values[i])
			values[i] = _format_number(last + (last - float(before[i])) * (level - top)) + unit
	var re := RegEx.new()
	re.compile("\\{([^{}|]*)(?:\\|([^{}]*))?\\}")
	var out := ""
	var pos := 0
	var next := 0
	for m in re.search_all(text):
		out += text.substr(pos, m.get_start() - pos)
		if m.get_string() == "{}":
			out += "*" + String(values[next]) + "*"
			next += 1
		else:
			out += m.get_string(1) if next > 0 and String(values[next - 1]) == "1" else m.get_string(2)
		pos = m.get_end()
	return out + text.substr(pos)


static func _as_list(v) -> Array:
	return v if v is Array else [v]


static func is_maxed(powerup_id: String) -> bool:
	"""True if this is a leveled power-up the player already has at its top
	level (counting this level's pickups plus the run's). Plain "stats"
	power-ups are never "maxed" - they keep stacking like before."""
	var powerup := get_powerup_by_id(powerup_id)
	if powerup.is_empty() or not is_leveled(powerup):
		return false
	return Stats.get_owned_level(powerup_id) >= get_max_level(powerup)   # owned, benched or not


static func grant_for_level(powerup_id: String, levels: int = 1) -> void:
	"""Give the player this power-up for the rest of the LEVEL (power-bubble
	pickups, the test pause menu). Leveled power-ups go up one level; plain
	ones stack another copy (old behavior). Either way Stats emits
	powerup_collected, which pops up the info screen (see
	BaseLevel._on_powerup_collected())."""
	var powerup := get_powerup_by_id(powerup_id)
	if powerup.is_empty():
		push_warning("grant_for_level: unknown power-up id '%s'" % powerup_id)
		return
	if is_leveled(powerup):
		Stats.add_leveled_powerup(powerup_id, false, levels)
	else:
		Stats.add_powerup(powerup_id, powerup.get("stats", {}))


static func fusion_levels() -> int:
	"""How many levels a power-up from combining two bubbles gives: 1, or 3
	when the Elite Equipment permanent upgrade's chance comes up, or 2 when
	Rare Resources' does (upgrades.gd). Capped at the power-up's max level."""
	var upgrades = load("res://upgrades.gd")
	var triple: float = upgrades.fusion_triple_chance()
	if triple > 0.0 and randf() < triple:
		return 3
	var chance: float = upgrades.fusion_double_chance()
	return 2 if chance > 0.0 and randf() < chance else 1


static func set_level_for_test(powerup_id: String, level: int) -> void:
	"""TEST TOOL: set a power-up to an exact level for the rest of this
	level (see Stats.set_leveled_powerup_level()). Plain "stats" power-ups
	have no levels, so this just grants one like grant_for_level()."""
	var powerup := get_powerup_by_id(powerup_id)
	if powerup.is_empty():
		push_warning("set_level_for_test: unknown power-up id '%s'" % powerup_id)
		return
	if is_leveled(powerup):
		Stats.set_leveled_powerup_level(powerup_id, level)
	else:
		grant_for_level(powerup_id)


static func remove_for_test(powerup_id: String) -> void:
	"""TEST TOOL: take a power-up away completely (see
	Stats.remove_powerup_completely())."""
	Stats.remove_powerup_completely(powerup_id)


static func grant_for_run(powerup_id: String) -> void:
	"""Keep this power-up for the rest of the RUN (end-of-level choice, the
	shop, the Test menu's launch). Leveled power-ups go up one run level;
	plain ones stack another copy (old behavior). No popup."""
	var powerup := get_powerup_by_id(powerup_id)
	if powerup.is_empty():
		push_warning("grant_for_run: unknown power-up id '%s'" % powerup_id)
		return
	if is_leveled(powerup):
		Stats.add_leveled_powerup(powerup_id, true)
	else:
		Stats.choose_run_powerup(powerup_id, powerup.get("stats", {}))


static func grant_for_run_to_level(powerup_id: String, target_level: int) -> void:
	"""Shop rare / limited-edition packs: keep this power-up for the run at
	(at least) `target_level` (capped at its max level). Already at or above
	it -> still +1 level. Plain power-ups just stack another copy."""
	var powerup := get_powerup_by_id(powerup_id)
	if powerup.is_empty():
		push_warning("grant_for_run_to_level: unknown power-up id '%s'" % powerup_id)
		return
	if not is_leveled(powerup):
		Stats.choose_run_powerup(powerup_id, powerup.get("stats", {}))
		return
	var target := mini(target_level, get_max_level(powerup))
	var amount := maxi(target - Stats.get_run_powerup_level(powerup_id), 1)
	Stats.add_leveled_powerup(powerup_id, true, amount)


static func keep_for_run_from_level(powerup_id: String) -> void:
	"""The END-OF-LEVEL choice: keep this power-up for the rest of the run
	at every level the player picked up this level (two pickups -> LV2), on
	top of any run level they already had. Plain ones stack another copy.
	(The shop and the Test menu use grant_for_run(), which is always +1.)"""
	var powerup := get_powerup_by_id(powerup_id)
	if powerup.is_empty():
		push_warning("keep_for_run_from_level: unknown power-up id '%s'" % powerup_id)
		return
	if is_leveled(powerup):
		Stats.keep_level_powerup_for_run(powerup_id)
	else:
		Stats.choose_run_powerup(powerup_id, powerup.get("stats", {}))


static func level_after_keeping(powerup: Dictionary) -> int:
	"""The level the end-of-level choice card would leave this power-up at
	(see keep_for_run_from_level()), for the card's "LV x/3" badge."""
	var pid: String = powerup.get("id", "")
	var gained := maxi(int(Stats.leveled_level_levels.get(pid, 0)), 1)
	return mini(Stats.get_run_powerup_level(pid) + gained, get_max_level(powerup))


static func with_level_info(powerup: Dictionary, level: int) -> Dictionary:
	"""A copy of `powerup` with display info for one particular level added,
	for the popups/cards to show:
		"display_level"  - the level to show (0 = don't show a level)
		"max_level"      - its top level
		"level_summary"  - that level's summary line
	Plain "stats" power-ups get display_level 0 (no level badge)."""
	var copy := powerup.duplicate()
	if is_leveled(powerup) and level > 0:
		var max_level := get_max_level(powerup)
		copy["display_level"] = mini(level, max_level)
		copy["max_level"] = max_level
		copy["level_summary"] = get_level_summary(powerup, level)
	else:
		copy["display_level"] = 0
		copy["max_level"] = 1
		copy["level_summary"] = ""
	return copy


## ===== STATUS NOTES =====
## Short explanations of the status conditions, shown in a small box beside
## a power-up's description wherever it's displayed (pickup popup, end-of-
## level choice, side-panel squares, shop). status_notes() finds which ones a
## power-up involves from its name/description.
const STATUS_NOTES := [
	{"key": "pollinated", "match": "pollinat", "name": "POLLINATED", "color": Color(1.0, 0.85, 0.25),
		"text": "Takes 25% more damage and deals 25% less. Leaves a small patch of pollen when it dies."},
	{"key": "sticky", "match": "sticky", "name": "STICKY", "color": Color(1.0, 0.6, 0.15),
		"text": "Moves 40% slower for 4s (bosses 20%)."},
	{"key": "seeded", "match": "seed", "name": "SEEDED", "color": Color(0.95, 0.95, 0.95),
		"text": "After 1s a flower blooms on it for 1 damage per second it was seeded. Drops a healing petal if it dies."},
]


static func fit_font_size(text: String, max_width: float, start_size: int, min_size: int = 5) -> int:
	"""Largest font size (start_size down to min_size) at which every WORD
	of `text` fits in max_width with the default font - so wrapped text
	never has to cut a long word like "CROSS-POLLINATION" off the edge."""
	var font := ThemeDB.fallback_font
	var size := start_size
	while size > min_size:
		var fits := true
		for word in text.split(" ", false):
			if font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > max_width:
				fits = false
				break
		if fits:
			break
		size -= 1
	return size


static func status_notes(powerup: Dictionary) -> Array:
	"""The STATUS_NOTES entries a power-up involves ([] if none)."""
	var text := (String(powerup.get("name", "")) + " " + String(powerup.get("description", "")) + " " + String(powerup.get("details", ""))).to_lower()
	var out: Array = []
	for note: Dictionary in STATUS_NOTES:
		if note.key in powerup.get("statuses", []) or text.contains(String(note.match)):
			out.append(note)
	return out


static func level_badge_text(display_level: int, max_level: int) -> String:
	"""e.g. "LV 2/3", or "LV 3/3 MAX" at the top level - shared by every
	place that shows a level. "" for power-ups without levels."""
	if display_level <= 0:
		return ""
	var text := "LV %d/%d" % [display_level, max_level]
	if display_level >= max_level and max_level > 1:
		text += " MAX"
	return text


# Leftover fractions of a damage point, per damage source - see whole_damage().
static var _damage_carry: Dictionary = {}


static func whole_damage(source_key: String, amount: float) -> int:
	"""(Also used for kill score - any whole-number amount a power-up
	multiplies.) Enemy health is whole numbers, but power-up multipliers make damage
	fractional (5 x 1.75 = 8.75). Rounding would make some levels identical,
	so each hit from `source_key` does the whole part and the leftover
	fraction builds up until it adds an extra point - the average is exact
	(x1.5 on 3 damage: 4, 5, 4, 5...). Same idea as
	PlayerShooting._whole_damage_for_next_shot() for the main shot."""
	var whole := floori(amount)
	var carry: float = _damage_carry.get(source_key, 0.0) + (amount - whole)
	if carry >= 0.999:
		carry -= 1.0
		whole += 1
	_damage_carry[source_key] = carry
	return whole


# Border color for each level - level 1 blue, 2 red, 3 gold. Used for the
# power-up squares in the side panel, the pickup popup and the choice cards.
# Add more entries if a power-up ever gets more than 3 levels (anything past
# the end uses the last color).
const LEVEL_COLORS: Array[Color] = [
	Color(0.3, 0.55, 1.0),    # level 1 - blue
	Color(0.95, 0.25, 0.25),  # level 2 - red
	Color(1.0, 0.8, 0.2),     # level 3 - gold
]


static func level_color(level: int) -> Color:
	"""Border color for a power-up at `level` (see LEVEL_COLORS)."""
	if level <= 0:
		return Color(0.5, 0.52, 0.6)
	return LEVEL_COLORS[mini(level, LEVEL_COLORS.size()) - 1]


static func get_owned_leveled_powerups() -> Array:
	"""Every leveled power-up the player currently has (level >= 1), in
	definition order, each as with_level_info(powerup, current level). Used
	by the side-panel power-up list (powerup_hud.gd)."""
	var owned: Array = []
	for powerup: Dictionary in get_every_powerup():
		if not is_leveled(powerup):
			continue
		var level: int = Stats.get_powerup_level(powerup.get("id", ""))
		if level > 0:
			owned.append(with_level_info(powerup, level))
	return owned
