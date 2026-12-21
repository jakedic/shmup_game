# stats.gd
# Autoload this as "Stats" (Project Settings -> Autoload).
#
# Layered stat system:
#   default_stats          -> immutable baseline, never written to at runtime
#   progression_overrides  -> permanent deltas earned across levels/sessions
#   run_modifiers          -> named, stackable changes that persist across
#                              every level for the rest of the current
#                              overworld run (the power-ups the player
#                              specifically CHOSE to keep at the end of a
#                              level - see choose_run_powerup() /
#                              powerup_choice_popup.gd). Cleared with
#                              clear_run_modifiers() whenever a run starts or
#                              resets (see GameProgress.start_new_run() /
#                              reset_run()) - i.e. they go away on a loss.
#   leveled power-ups       -> power-ups with LEVELS (see "POWER-UP LEVELS"
#                              in player/player_powerups.gd). Not stacked
#                              copies: each id has a level, and only that
#                              level's stats apply. Level = run levels +
#                              this level's pickups, capped at the max. See
#                              get_powerup_level() / add_leveled_powerup().
#   level_modifiers         -> named, stackable changes that persist for the
#                              current level only (every power-up earned this
#                              level, whether or not it's later chosen to
#                              carry forward). Cleared with
#                              clear_level_modifiers() whenever a level starts
#                              (see BaseLevel.new_game()).
#   active_modifiers        -> named, stackable, TEMPORARY changes (absorb/transform)
#   current_stats           -> resolved cache that gameplay code actually reads
#
# current = default, then progression, then run modifiers, then leveled
# power-ups, then level modifiers, then each active modifier, applied in the order each was added.
# Removing a modifier just erases its entry and recomputes — no manual "undo
# the math" step required anywhere.
extends Node

signal stats_changed(category: String)
signal powerup_collected(powerup_id: String)
signal currency_changed(new_amount: int)
# Fired whenever any leveled power-up's level changes (gained, or cleared at
# the start of a level/run). The side-panel power-up list listens to this.
signal powerup_levels_changed
# Options "Keep last 3 per level" (GameOptions.LAST_3_PER_LEVEL): a new
# pickup pushed this power-up out of the last 3 and it was taken away.
signal level_powerup_dropped(powerup_id: String)
# Options "Limit active abilities" (GameOptions.ACTIVE_LIMIT): a power-up just
# kept for the run made it more than GameOptions.max_active() switched on - the
# Abilities menu should open so the player benches some (BaseLevel / shop).
signal active_limit_exceeded

const GameOptions := preload("res://game_options.gd")
const PowerAlterations := preload("res://player/power_alterations.gd")   # modifier-box alterations   # Options screen switches (saved)

const CATEGORIES = ["player", "bullet", "bubble", "pollen", "pollen_puff", "honey", "seed"]

# ===== TIER 1: DEFAULT =====
# Never mutate this dictionary at runtime. If you want to tweak a base value,
# change it here — everything downstream recomputes automatically.
var default_stats: Dictionary = {
	"player": {
		"speed": 150.0,
		"acceleration": 10.0,
		"deceleration": 10.0,
		"max_shield": 20,
		"shield_regen_rate": 0.0,
		"shield_regen_delay": 3.0,
		"shoot_cooldown": 0.25,
		"absorb_cooldown": 0.2,
		# Dash is a "jump" (ship scales up then down - see
		# PlayerMovement._start_jump()). While airborne the ship passes
		# over enemy bullets and enemy ships (see start_dash() /
		# PlayerHealth.is_invincible()). Distance travelled is roughly
		# dash_speed x dash_duration (100 x 0.8 = ~80px, on a 240x320
		# screen) - lower dash_speed for a shorter hop.
		"dash_speed": 100.0,
		"dash_duration": 0.8,
		# Seconds after landing before the player can jump again (the side
		# panel's Jump meter shows this refilling).
		"dash_cooldown": 1.5,
		# Seconds the ship stays frozen in place right after landing a jump
		# (see PlayerMovement._begin_landing_pause()). 0 = no pause.
		"landing_pause_duration": 0.25,
		"can_multi_shoot": false,
		"shot_count": 1,
		"shot_spread": 30.0,
		# dash "curve" knobs used by the transform forms
		"spin_speed": 0.0,
		"circle_radius": 0.0,
		"circle_speed": 0.0,
		"steering_influence": 5.0,
		"dash_damage_amount": 1,
		# yellow form's charge shot
		"charge_shot_duration": 1.0,     # seconds held to fully charge
		"charge_flash_interval": 0.15,   # blink speed while charging (pre-full-charge)
		# categorical / boolean examples
		"dash_invincible": false,
		"dash_damages_enemies": false,
		# How long (seconds) the player keeps dash_invincible's damage
		# immunity to BOTH enemy bullets and enemy ships after the dash
		# itself ends - see PlayerMovement.on_dash_end() /
		# PlayerHealth.is_invincible(). 0 = no lingering grace period, the
		# default (immunity ends the instant the dash does). Only meaningful
		# alongside dash_invincible = true.
		"post_dash_invincibility_duration": 0.0,
		# Invulnerability power-ups (yellow pool, see player_powerups.gd).
		# All use PlayerHealth.grant_intangible() (blue blink, no damage):
		#   landing_invincibility       - Safe Landing: seconds after a jump lands
		#   bubble_bounce_invincibility - Bubble Guard: seconds after a bubble
		#                                 paddle-bounces off the ship
		# 0 = power-up not owned.
		"landing_invincibility": 0.0,
		"bubble_bounce_invincibility": 0.0,
		# Seconds of blinking invulnerability after taking a hit
		# (PlayerHealth.start_hit_invincibility()). Raised by Second Wind.
		"hit_invincibility_duration": 1.0,
		# Stinger (player/player_stinger.gd) - ON BY DEFAULT since 2026-12-10:
		# sting enemies you touch while invulnerable, jump cooldown pauses
		# meanwhile, and every invulnerability lasts invincibility_mult x as
		# long (2 by default; the Stinger power-up's levels set 2 / 2.5 / 3).
		"has_stinger": true,
		"invincibility_mult": 2.0,
		# Stinger power-up: sting damage is multiplied by this (1.5 / 2 / 2.5).
		"stinger_damage_mult": 1.0,
		# Pollen Haven (player/player_pollen_haven.gd): invulnerable while
		# standing in pollen residue, plus haven_linger seconds after leaving.
		"has_pollen_haven": false,
		# Hawkeyed (yellow, player/player_aimer.gd): show the aimer on the
		# enemy the main shot would hit.
		"has_aimer": false,
		"haven_linger": 0.0,
		# yellow power-up: secondary "pollen shot" fire (see
		# player/player_powerups.gd + player/player_pollen_shot.gd) - off
		# unless granted by a power bubble this level.
		"has_pollen_shot": false,
		# Damage the dash-jump landing shockwave deals to each enemy it
		# touches (player/landing_shockwave.gd), and how far it reaches in
		# play-area px. Raised by the gray Power Landing / Wide Impact
		# power-ups.
		"jump_damage": 3.0,
		"jump_shockwave_radius": 30.0,
		# Flat damage taken off every hit the player takes (gray Plating
		# power-up). A hit always does at least PlayerHealth.ARMOR_MIN_DAMAGE.
		"armor": 0,
		# Multiplier on the score each kill is worth (on top of the score
		# multiplier). Raised by the gray Bounty Hunter power-up.
		"kill_score_mult": 1.0,
		# Split Shot (orange, hive_split_shot): the main shot also fires two
		# copies 45 degrees left and right (PlayerShooting.shoot_single()).
		"split_shot": false,
		# Sequential Shot (white, white_sequential_shot): this many extra main
		# shots follow right behind each normal shot.
		"sequential_shots": 0,
		# Mixed power-ups (PlayerPowerUps.CROSS_POWERUPS): when an enemy gets
		# one of the two statuses, it also gets the other (BaseEnemy.
		# apply_status_effect()).
		"link_pollen_sticky": false,
		"link_pollen_seed": false,
		"link_sticky_seed": false,
	},
	"bullet": {
		"speed": 250.0,
		"damage": 1,
		"pierce_count": 0,
		"can_pierce": false,
		# gray_penetration power-up: how many enemies the main shot passes
		# through even when they survive the hit (see bullets/bullet.gd).
		"penetration_count": 0,
		"max_distance": 125.0,
		# Long Shot (yellow): +this x 100% damage per LONG_SHOT_DISTANCE_UNIT
		# px the bullet has travelled (bullets/bullet.gd _hit_damage()).
		"distance_damage_bonus": 0.0,
		"homing_enabled": false,
		"homing_strength": 1.2,   # max turn rate, radians/second (see bullets/bullet.gd update_homing())
		# Status-effect infliction for the player's PRIMARY shot (see
		# bullets/bullet.gd - same generic status_effect_name/status_effect_chance
		# plumbing the pollen shot uses). Empty/0 by default - normal bullets
		# don't inflict anything unless a power-up sets these.
		"status_effect_name": "",
		"status_effect_chance": 0.0,
		# If true, a bullet won't try to inflict its status effect on the
		# very first enemy it hits - only on enemies hit afterward via
		# piercing.
		"status_effect_skip_first_hit": false,
		# Cross-Pollination power-up (see yellow_piercing_pollen in
		# player/player_powerups.gd): once this bullet hits its first enemy
		# this level, release a cone-shaped burst of pollen that continues on
		# past that enemy. Every other enemy caught in the cone becomes
		# pollinated and leaves pollen residue lasting its base 2.5s x
		# pollen_cone_residue_mult (1 / 1.25 / 1.5 by level - see
		# bullets/bullet.gd _release_pollen_cone()). Off by default - only
		# pollen_cone_enabled turns this on.
		"pollen_cone_enabled": false,
		"pollen_cone_residue_mult": 1.0,
		"pollen_cone_range": 60.0,
		"pollen_cone_angle_degrees": 70.0,
		# Bullet Shield (orange, hive_bullet_shield): how many enemy bullets
		# each main shot cancels before it's used up (bullets/bullet.gd
		# handle_enemy_bullet_collision()). 0 = shots pass through enemy
		# bullets as normal.
		"enemy_bullet_blocks": 0,
	},
	"bubble": {
		"speed": 70.0,   # was 100 (-30%)
		"damage": 1,
		"travel_distance": 50.0,
		"lifetime": 3600.0,  # 1 hour - effectively never times out; bubbles only pop when shot
		"hit_points": 3,
		# If true, popping a power bubble (player bullet hits it) no longer
		# damages enemies caught in the pop explosion - it guarantees the
		# "pollinated" status on all of them instead. See bullets/bubble.gd
		# create_pop_damage() and the yellow_bubble_pollen_pop power-up.
		"pop_applies_pollination": false,
		# If true, the bubble shot launches from behind the player instead of
		# in front of them - see the gray_bubble_behind power-up and
		# player_absorption.gd's launch_bubble().
		"launch_behind": false,
		# Damage a charged bubble (blue outline - landing-shockwave or shot
		# charged) deals to each enemy it passes through. Was the constant
		# SHOCKWAVE_CHARGE_DAMAGE in bubble.gd; raised by gray Energized Bubble.
		"charged_damage": 1.0,
		# Multiplier on the explosion when you jump on a bubble and pop it
		# (bubble.gd JUMP_POP_DAMAGE_MULT x bubble damage = 5 normally).
		# Raised by gray Power Pop.
		"jump_pop_damage_mult": 1.0,
		# Most shot charges a bubble can hold (each bullet that hits it adds
		# one - see bubble.gd on_shockwave_hit()). Raised by the gray
		# Bubble Charger power-up. Was the constant SHOT_CHARGE_MAX.
		"shot_charge_max": 3,
		# Extra bounces before a bubble pops on its own (Test menu's "Pops
		# after 10 bounces" - bubble.gd BOUNCE_POP_LIMIT + this). Bubble
		# Charger adds 5 at every level.
		"bounce_pop_bonus": 0,
	},
	# Weak, slow, wiggling secondary-fire bullets fired in pairs from the
	# left/right of the ship while "has_pollen_shot" is active (see
	# player/player_pollen_shot.gd). Completely independent of the "bullet"
	# category used for the player's normal shot.
	"pollen": {
		"speed": 90.0,
		"damage": 0.1,            # per ball, averaged (1 ball in 10 does 1) - see PlayerPollenShot._spawn_one()
		"cooldown": 0.5,          # seconds between pairs (was 0.35 - lowered fire rate 2026-11-11)
		"max_distance": 220.0,
		"wiggle_amplitude": 10.0,   # how far side-to-side it drifts, in px
		"wiggle_frequency": 6.0,    # how fast it wiggles, in radians/sec
		# Every hit pollinates (no roll since 2026-12-11), for this many
		# seconds - Secondary Shot: Pollen levels 1 / 2 / 3 = 4 / 6 / 7s
		# (see status_effects/pollinated_status.gd).
		"pollination_duration": 4.0,
		# Unused since the 2026-11-11 pollination rework (pollinated
		# enemies no longer explode on death, and the Blast Radius power-up
		# that raised this was removed).
		"chain_explosion_radius": 40.0,
		# Pollen residue power-ups (see status_effects/pollen_residue.gd).
		# 0 = power-up not owned; otherwise a multiplier on how long the
		# residue lasts (1 / 1.25 / 1.5 at levels 1 / 2 / 3).
		#   trail_duration_mult    - Pollen Trail (player/player_pollen_trail.gd)
		#   jump_pop_residue_mult  - Spore Burst (bubble.gd create_pop_damage())
		#   bubble_trail_duration_mult - Pollinated Orb (bubble.gd - trail behind a
		#                            fully charged bubble until its charges run out)
		"trail_duration_mult": 0.0,
		"jump_pop_residue_mult": 0.0,
		"bubble_trail_duration_mult": 0.0,
		# Pollination (status_effects/pollinated_status.gd):
		#   pollinated_damage_bonus - extra damage pollinated enemies take (+25%)
		#                             (0.5 = +50%). Weakening Dust raises it
		#                             to 0.55 / 0.6 / 0.65.
		#   death_residue_mult      - size of the pollen patch a pollinated
		#                             enemy leaves when it dies. Widespread
		#                             Powder: 1.25 / 1.5 / 1.75.
		"pollinated_damage_bonus": 0.25,
		"death_residue_mult": 1.0,
	},
	# Larger, slow "pollen puff" fired straight from the ship when the
	# player releases the yellow form's charge shot BEFORE it's fully
	# charged (see player/player_charge_shot.gd - _fire_pollen_puff()).
	# Completely independent of "bullet" (the fully-charged shot) and
	# "pollen" (the wiggling secondary-fire power-up balls) - a
	# consolation prize for an early release, not a weaker version of
	# either of those.
	"pollen_puff": {
		"speed": 60.75,         # 45 x 1.35 - launches at 2x this (see bullet_pollen_puff.gd) and slows to a stop
		"damage": 1,            # per direct hit (plus it always pollinates)
		"burst_damage": 1,      # the burst explosion only (not the residue it leaves)
		"max_distance": 136.0,  # a bit under half the 320 px play area
		"pulse_amplitude": 0.25,  # how much it swells/shrinks, as a fraction of base size
		"pulse_frequency": 3.0,   # how fast it pulses, in radians/sec
		# 100% chance to inflict "pollinated" (see
		# status_effects/pollinated_status.gd) - unlike the 20% chance on
		# the wiggling secondary-fire pollen balls, this always lands.
		"status_effect_chance": 1.0,
	},
	# Orange (hive) power-ups - see "ORANGE POWER-UPS" in
	# player/player_powerups.gd and player/player_honey_powers.gd. Anything
	# that's 0 here = that power-up isn't owned.
	"honey": {
		# Secondary Shot: Honey (player/player_honey_shot.gd) - two honey
		# globs 45 degrees left/right while shoot is held. shot_sticky_mult
		# = how long the sticky they inflict lasts vs. normal (1 / 1.5 / 1.75).
		"shot_sticky_mult": 0.0,
		"shot_cooldown": 0.5,      # seconds between pairs
		"shot_speed": 150.0,
		"shot_range": 150.0,       # px
		"shot_damage": 0.25,       # per glob, averaged (1 glob in 4 does 1)
		# Sticky Burst - chance a kill sprays 8 sticky honey globs.
		"burst_chance": 0.0,
		# Gooey Landing / Gooey Liftoff - 3 honey walls when a jump lands /
		# starts; the value is the sticky duration multiplier.
		"landing_sticky_mult": 0.0,
		"liftoff_sticky_mult": 0.0,
		# Adhesive Bubble - a bubble touching an enemy makes it sticky; the
		# value is the sticky duration multiplier.
		"bubble_sticky_mult": 0.0,
		# Extra Sticky - multiplies how much sticky slows enemies (normally
		# 40%, bosses 20%): x1.25 / x1.5 / x1.75.
		"sticky_slow_mult": 1.0,
		# Attracting Flys - flies on sticky enemies do 0.15 x this damage
		# every 0.5s. 0 = no flies.
		"fly_damage_mult": 0.0,
		# Honey Stockpile - max health gained each time 5 sticky kills fill
		# the honeycomb.
		"stockpile_health": 0.0,
		# Honeycombs (player/player_honeycombs.gd). Each source's value is how
		# long its honeycombs last vs. the normal 20s (0 = not owned):
		#   burst_comb_mult - Structural Burst (jumping on a bubble)
		#   waxy_comb_mult  - Waxy Reconstruction (after taking damage)
		#   power_comb_mult - Power Comb (combining two bubbles into a power)
		"burst_comb_mult": 0.0,
		"waxy_comb_mult": 0.0,
		"power_comb_mult": 0.0,
		# Architectural Integrity - every honeycomb lasts this much longer,
		# and you can hold comb_extra_capacity more than the normal 3.
		"comb_duration_mult": 1.0,
		"comb_extra_capacity": 0,
		# Exceptional Fabrication - max health +this per power-up owned when
		# it was picked up (0.01 = +1% each). Applied as a max-health
		# multiplier - see PlayerPowerUps.get_level_stats().
		"fabrication_pct": 0.0,
	},
	"seed": {
		# WHITE (flower) power-ups - see "WHITE POWER-UPS" in
		# player/player_powerups.gd and the seeded status
		# (status_effects/seeded_status.gd). 0 = that power-up isn't owned.
		# Secondary Shot: Flower Laser (player/player_seed_powers.gd) - how
		# long its laser lasts vs. normal (1 / 1.5 / 2).
		"secondary_laser_mult": 0.0,
		# Spreading Roots / Seed Dispersal - seeding radius vs. the normal
		# 30px (the base jump shockwave size, but not tied to it).
		"roots_radius_mult": 0.0,
		"dispersal_radius_mult": 0.0,
		# Germination Blast - jumping on a bubble seeds every enemy within
		# the pop radius x this, before the blast damage lands.
		"germination_radius_mult": 0.0,
		# Seed Carrier - a charged bubble seeds enemies within its own
		# radius x this (1 = only ones it touches).
		"carrier_radius_mult": 0.0,
		# Bloom: a seeded enemy takes bloom_damage_pct of the damage it took
		# while seeded when its flower blooms. Growing Nutrients multiplies
		# all of it (bloom_damage_mult), Photosynthesis multiplies just the
		# laser part (laser_bloom_mult).
		"bloom_damage_pct": 0.5,
		"bloom_damage_mult": 1.0,
		"laser_bloom_mult": 1.0,
		# Health a bloom petal heals (Healing Petals raises it).
		"petal_heal": 1.0,
		# Rebirth Budding / Jumping Bloom / Bubble Bloom - how many laser
		# flowers appear (0 = not owned).
		"rebirth_flowers": 0,
		"jump_flowers": 0,
		"bubble_flowers": 0,
		# Speedy Synthesis - every player laser's charge time x this.
		"laser_charge_mult": 1.0,
		# Meticulous Mending - heal this fraction of max health when a level
		# is cleared.
		"level_heal_pct": 0.0,
	},
}

# ===== TIER 2: PROGRESSION =====
# Only ever contains keys that DIFFER from default. Small, diff-friendly,
# easy to save/load (see save/load helpers at bottom).
var progression_overrides: Dictionary = {
	"player": {},
	"bullet": {},
	"bubble": {},
	"pollen": {},
	"pollen_puff": {},
	"honey": {},
	"seed": {},
}

# ===== TIER 3: RUN MODIFIERS (persist across every level for the rest of the run, stackable, named) =====
# Same shape as level_modifiers below, but these survive scene changes
# between levels - they're the power-ups the player specifically chose to
# keep (see choose_run_powerup()). Cleared via clear_run_modifiers() when
# GameProgress starts or resets a run (fresh Start press, or a loss).
# mod_name -> { category -> { stat_key -> {"op": "set"|"add"|"mult", "value": x} } }
var run_modifiers: Dictionary = {}

# IDs of every power-up the player has chosen to carry forward this run, in
# the order chosen. Handy for UI/debugging; choose_run_powerup() keeps this
# in sync with run_modifiers.
var chosen_run_powerups: Array = []

# ===== CURRENCY (same lifetime as run_modifiers - persists across every =====
# ===== level for the rest of the run, wiped on a loss/fresh run)        =====
# Earned from level score (see BaseLevel.change_levels() -> Stats.add_currency())
# and spent at the overworld shop (see levels/shop.gd) at a flat cost per
# ability. Cleared via clear_currency() alongside clear_run_modifiers()
# whenever GameProgress starts or resets a run.
var currency: int = 0

func add_currency(amount: int) -> void:
	if amount <= 0:
		return
	currency += amount
	currency_changed.emit(currency)

func spend_currency(amount: int) -> bool:
	"""Attempts to spend `amount` currency. Returns false (and spends
	nothing) if the player can't afford it."""
	if amount <= 0 or currency < amount:
		return false
	currency -= amount
	currency_changed.emit(currency)
	return true

func clear_currency() -> void:
	currency = 0
	currency_changed.emit(currency)

# ===== LEVELED POWER-UPS (see player/player_powerups.gd "POWER-UP LEVELS") =====
# power-up id -> how many levels the player keeps for the RUN (end-of-level
# choice, shop, Test menu). Wiped by clear_run_modifiers().
var leveled_run_levels: Dictionary = {}
# power-up id -> how many levels the player picked up THIS LEVEL (power
# bubbles, the test pause menu). Wiped by clear_level_modifiers().
var leveled_level_levels: Dictionary = {}


func get_run_powerup_level(powerup_id: String) -> int:
	"""Levels of this power-up kept for the run (ignores this level's
	pickups), capped at its max level."""
	return mini(int(leveled_run_levels.get(powerup_id, 0)), PlayerPowerUps.get_max_level_for_id(powerup_id))


func get_powerup_level(powerup_id: String) -> int:
	"""The level of this power-up that's active right now: run levels plus
	this level's pickups, capped at its max level. 0 = don't have it, or it's
	benched (Options "Limit active abilities" - see is_powerup_active()). This is
	what gameplay uses; get_owned_level() ignores benching."""
	if not is_powerup_active(powerup_id):
		return 0
	return get_owned_level(powerup_id)


func get_owned_level(powerup_id: String) -> int:
	"""The level the player OWNS (run + this level, capped), switched on or
	not. Use for "do they have it / is it maxed / what level to show"."""
	var total := int(leveled_run_levels.get(powerup_id, 0)) + int(leveled_level_levels.get(powerup_id, 0))
	return mini(total, PlayerPowerUps.get_max_level_for_id(powerup_id))


func add_leveled_powerup(powerup_id: String, for_run: bool, amount: int = 1) -> void:
	"""Raise a leveled power-up by `amount` levels (normally 1; 2 for a Lucky
	Fusion upgrade roll) - for the rest of the run (for_run = true) or just
	this level. Still only one pickup (one info screen, one count toward
	missions) however many levels it gives. Use PlayerPowerUps.grant_for_run()
	/ grant_for_level() rather than calling this directly.

	A this-level pickup also logs the id in collected_powerups (so it's
	offered at the end of the level) and emits powerup_collected (which pops
	up the info screen) - even when already at max level, so the player
	still sees "MAX"."""
	var max_level := PlayerPowerUps.get_max_level_for_id(powerup_id)
	var new_to_run := false
	if for_run:
		new_to_run = get_run_powerup_level(powerup_id) == 0
		leveled_run_levels[powerup_id] = mini(int(leveled_run_levels.get(powerup_id, 0)) + amount, max_level)
		chosen_run_powerups.append(powerup_id)
	else:
		# Brand new = not owned at all yet (a level-up of something already
		# owned, this level or for the run, isn't new - see _track_new_level_pickup()).
		var is_new := get_owned_level(powerup_id) == 0
		var room := max_level - get_owned_level(powerup_id)
		if room > 0:
			leveled_level_levels[powerup_id] = int(leveled_level_levels.get(powerup_id, 0)) + mini(amount, room)
			collected_powerups.append(powerup_id)
			if is_new:
				_track_new_level_pickup(powerup_id)
	recompute_all()
	powerup_levels_changed.emit()
	if not for_run:
		powerup_collected.emit(powerup_id)
	if new_to_run:
		_on_new_run_powerup()


func keep_level_powerup_for_run(powerup_id: String) -> void:
	"""End-of-level choice (PlayerPowerUps.keep_for_run_from_level()): keep
	this power-up for the run at the level the player actually built up -
	every level picked up THIS level counts, not just one. E.g. collected
	twice this level -> kept at level 2. A card the player didn't collect
	this level (the bonus gray card) still gives one level."""
	var max_level := PlayerPowerUps.get_max_level_for_id(powerup_id)
	var new_to_run := get_run_powerup_level(powerup_id) == 0
	var gained := maxi(int(leveled_level_levels.get(powerup_id, 0)), 1)
	leveled_run_levels[powerup_id] = mini(int(leveled_run_levels.get(powerup_id, 0)) + gained, max_level)
	leveled_level_levels.erase(powerup_id)   # now part of the run level - don't count it twice
	chosen_run_powerups.append(powerup_id)
	recompute_all()
	powerup_levels_changed.emit()
	if new_to_run:
		_on_new_run_powerup()


func carry_owned_level_ups() -> Array:
	"""End of a level in a run (BaseLevel._offer_run_powerup_choice()): any
	power-up the player ALREADY kept for the run that they also picked up
	this level keeps those level-ups automatically - no need to choose it.
	E.g. start the level with Thruster Boost LV1, collect it again -> it's
	kept at LV2 for the rest of the run. Returns the ids carried over (the
	end-of-level choice leaves them out of its cards)."""
	var carried: Array = []
	for powerup_id in leveled_level_levels.keys():
		var run_level := int(leveled_run_levels.get(powerup_id, 0))
		var gained := int(leveled_level_levels[powerup_id])
		if run_level >= 1 and gained > 0:
			var max_level := PlayerPowerUps.get_max_level_for_id(powerup_id)
			leveled_run_levels[powerup_id] = mini(run_level + gained, max_level)
			leveled_level_levels.erase(powerup_id)
			carried.append(powerup_id)
	if not carried.is_empty():
		recompute_all()
		powerup_levels_changed.emit()
	return carried


func set_leveled_powerup_level(powerup_id: String, level: int) -> void:
	"""TEST TOOL (the pause menu's Test: Power-ups picker): put a leveled
	power-up at exactly `level` (1..max) right now, up or down, instead of
	+1. It's KEPT FOR THE RUN at that level (since 2026-12-20 - before, it
	was only for this level), so it shows up in the Abilities menu and can
	be put in a box. Pops up the info screen like a normal pickup. Use
	PlayerPowerUps.set_level_for_test()."""
	var max_level := PlayerPowerUps.get_max_level_for_id(powerup_id)
	level = clampi(level, 1, max_level)
	var new_to_run := get_run_powerup_level(powerup_id) == 0
	leveled_run_levels[powerup_id] = level
	leveled_level_levels.erase(powerup_id)   # the run level is the whole level now
	if not chosen_run_powerups.has(powerup_id):
		chosen_run_powerups.append(powerup_id)
	recompute_all()
	powerup_levels_changed.emit()
	powerup_collected.emit(powerup_id)
	if new_to_run:
		_on_new_run_powerup()   # into the first free ability box, if there is one


func remove_powerup_completely(powerup_id: String) -> void:
	"""TEST TOOL (Test: Power-ups picker, SET = NONE / REMOVE): take a
	power-up away entirely - its level (run and this level) for leveled
	power-ups, every stacked copy (run and this level) for plain ones. Use
	PlayerPowerUps.remove_for_test()."""
	leveled_run_levels.erase(powerup_id)
	leveled_level_levels.erase(powerup_id)
	inactive_run_powerups.erase(powerup_id)
	level_new_pickups.erase(powerup_id)
	for mod_name in level_modifiers.keys():
		if String(mod_name).begins_with("powerup_%s_" % powerup_id):
			level_modifiers.erase(mod_name)
	for mod_name in run_modifiers.keys():
		if String(mod_name).begins_with("run_powerup_%s_" % powerup_id):
			run_modifiers.erase(mod_name)
	while collected_powerups.has(powerup_id):
		collected_powerups.erase(powerup_id)
	while chosen_run_powerups.has(powerup_id):
		chosen_run_powerups.erase(powerup_id)
	recompute_all()
	powerup_levels_changed.emit()


func lower_run_powerup_level(powerup_id: String) -> void:
	"""The shop's Recycler: drop a power-up kept for the run by one level.
	At level 1 (or a plain, non-leveled power-up) it's lost entirely."""
	var lv := int(leveled_run_levels.get(powerup_id, 0))
	if lv <= 1:
		remove_powerup_completely(powerup_id)
		return
	leveled_run_levels[powerup_id] = lv - 1
	recompute_all()
	powerup_levels_changed.emit()


func count_powerup_copies(powerup_id: String) -> int:
	"""How many stacked copies of a plain (non-leveled) power-up the player
	has right now, run + this level. Used by the test picker's HAVE column."""
	var n := 0
	for mod_name in level_modifiers:
		if String(mod_name).begins_with("powerup_%s_" % powerup_id):
			n += 1
	for mod_name in run_modifiers:
		if String(mod_name).begins_with("run_powerup_%s_" % powerup_id):
			n += 1
	return n


# ===== Options: KEEP LAST 3 PER LEVEL (GameOptions.LAST_3_PER_LEVEL) =====
# New power-ups picked up this level, oldest first. Only ones the player
# didn't own at all count - a level-up of something they already have (this
# level or for the run) doesn't add an entry or move one. When a new pickup
# makes it more than GameOptions.LEVEL_KEEP_COUNT, the oldest is taken away
# (its levels from this level, and it's no longer offered at the end of the
# level). Cleared with clear_level_modifiers().
var level_new_pickups: Array = []
# Pharmacutical Petals (status_effects/seeded_status.gd BloomPetal): its petals
# picked up this level - every 20 is +1 max health. Reset each level.
var level_petals_collected: int = 0


func _track_new_level_pickup(powerup_id: String) -> void:
	# Always tracked (the side panel's THIS LEVEL boxes - powerup_hud.gd);
	# only trimmed with the option on.
	level_new_pickups.append(powerup_id)
	if not GameOptions.is_on(GameOptions.LAST_3_PER_LEVEL):
		return
	while level_new_pickups.size() > GameOptions.LEVEL_KEEP_COUNT:
		_drop_level_powerup(String(level_new_pickups.pop_front()))


func _drop_level_powerup(powerup_id: String) -> void:
	"""Take away everything picked up of this power-up THIS level (run
	levels are untouched - a new pickup can't be one you kept). The caller
	recomputes."""
	leveled_level_levels.erase(powerup_id)
	while collected_powerups.has(powerup_id):
		collected_powerups.erase(powerup_id)
	level_powerup_dropped.emit(powerup_id)


# ===== Options: LIMIT ACTIVE ABILITIES (GameOptions.ACTIVE_LIMIT) =====
# Power-ups kept for the run that the player has benched: still owned (and
# still level up), but they do nothing - get_powerup_level() reports 0, so
# no stats and no effects. At most GameOptions.max_active() kept power-ups
# are switched on (set on the Options screen, "Ability boxes"). Pickups made
# during a level aren't part of this (they're always on) unless they're a
# level-up of a benched one - then it stays off.
# With the option off, nothing counts as benched (the set is just ignored).
# Cleared with clear_run_modifiers().
var inactive_run_powerups: Dictionary = {}   # id -> true
# Which ability sits in which box of the Abilities menu (one entry per box,
# GameOptions.max_active() boxes, "" = empty box). The boxes are just the
# layout - whether a power-up is on is still "not in inactive_run_powerups".
# sync_active_slots() keeps the two in step. Cleared with clear_run_modifiers().
var active_slots: Array = []
# Options "Ability modifier boxes" (GameOptions.ABILITY_MODIFIERS): the
# smaller box under each ability box (same index). A power-up in one is
# benched as an ability of its own - it's meant to change the ability in the
# box above it instead. THE EFFECTS AREN'T DESIGNED YET: nothing reads this
# except the menu; when they are, use get_modifier_for(). Never holds
# something that's also in active_slots.
var modifier_slots: Array = []


func is_powerup_active(powerup_id: String) -> bool:
	if not GameOptions.is_on(GameOptions.ACTIVE_LIMIT):
		return true
	return not inactive_run_powerups.has(powerup_id)


func run_powerup_ids() -> Array:
	"""Every power-up kept for the run (any level), in the order first kept."""
	var out: Array = []
	for id in chosen_run_powerups:
		if not out.has(id) and get_run_powerup_level(id) > 0:
			out.append(id)
	for id in leveled_run_levels:
		if not out.has(id) and get_run_powerup_level(id) > 0:
			out.append(id)
	return out


func active_run_count() -> int:
	var n := 0
	for id in run_powerup_ids():
		if not inactive_run_powerups.has(id):
			n += 1
	return n


func is_over_active_limit() -> bool:
	"""More kept power-ups switched on than there are ability boxes for -
	too many in all, or (Options "Box types") one that's on but isn't in a
	box and has no free box of its type. The Abilities menu then has to be
	opened so the player can choose (BaseLevel / shop check this)."""
	if not GameOptions.is_on(GameOptions.ACTIVE_LIMIT):
		return false
	if active_run_count() > GameOptions.max_active():
		return true
	_fit_slots(active_slots)
	for id in run_powerup_ids():
		if not inactive_run_powerups.has(id) and not active_slots.has(id) and first_free_box_for(id) < 0:
			return true
	return false


func set_powerup_active(powerup_id: String, on: bool) -> void:
	"""Switch a kept power-up on or off (bench it). The Abilities menu uses
	the box functions below instead."""
	if on:
		inactive_run_powerups.erase(powerup_id)
	else:
		inactive_run_powerups[powerup_id] = true
	recompute_all()
	powerup_levels_changed.emit()


func enforce_active_limit() -> void:
	"""Bench the newest kept power-ups that don't have an ability box.
	For places with no chance to ask (the Test menu's LAUNCH) - otherwise the
	Abilities menu lets the player choose."""
	if not GameOptions.is_on(GameOptions.ACTIVE_LIMIT):
		return
	# Fills the boxes in the order the power-ups were kept and benches
	# whatever has no box left (of its type, with "Box types" on).
	sync_active_slots()


func _on_new_run_powerup() -> void:
	"""A power-up was just kept for the run for the first time (it starts
	switched on). Too many on now -> ask for the Abilities menu (which
	benches it and lets the player swap it into a box). Otherwise it just
	goes into the first empty box."""
	if is_over_active_limit():
		active_limit_exceeded.emit()
	elif GameOptions.is_on(GameOptions.ACTIVE_LIMIT):
		sync_active_slots()


func _fit_slots(slots: Array) -> void:
	"""One entry per box (max_active()), "" for empty, no null entries."""
	slots.resize(GameOptions.max_active())
	for i in slots.size():
		if slots[i] == null:
			slots[i] = ""


func sync_active_slots() -> Array:
	"""Make the Abilities menu's boxes match what's switched on:
	  - ability boxes holding something benched or no longer owned are emptied
	  - modifier boxes holding something no longer owned are emptied (all of
		them, if the modifier option is off - those power-ups stay benched)
	  - anything switched on but not in a box goes into the first empty box
	  - if there's no empty box left, it's benched instead
	Returns the ids that had to be benched (the menu points them out)."""
	var owned := run_powerup_ids()
	_fit_slots(active_slots)
	_fit_slots(modifier_slots)
	var types := GameOptions.slot_types()
	for i in active_slots.size():
		var id := String(active_slots[i])
		if id != "" and (not owned.has(id) or inactive_run_powerups.has(id) or active_slots.find(id) != i \
				or not PlayerPowerUps.fits_box(id, types[i])):
			active_slots[i] = ""   # (a box that changed type sends its power-up to another box below)
	var mods_on := GameOptions.modifiers_on()
	for i in modifier_slots.size():
		var id := String(modifier_slots[i])
		if id == "":
			continue
		if not mods_on or not owned.has(id) or active_slots.has(id) or modifier_slots.find(id) != i:
			modifier_slots[i] = ""
		else:
			inactive_run_powerups[id] = true   # a modifier is never on as an ability
	var benched: Array = []
	for id in owned:
		if inactive_run_powerups.has(id) or active_slots.has(id):
			continue
		var empty := first_free_box_for(id)
		if empty >= 0:
			active_slots[empty] = id
		else:
			inactive_run_powerups[id] = true
			benched.append(id)
	if not benched.is_empty():
		recompute_all()
		powerup_levels_changed.emit()
	return benched


func first_free_box_for(powerup_id: String) -> int:
	"""First empty ability box this power-up fits (Options "Box types"), or -1."""
	var types := GameOptions.slot_types()
	for i in mini(active_slots.size(), types.size()):
		if String(active_slots[i]) == "" and PlayerPowerUps.fits_box(powerup_id, types[i]):
			return i
	return -1


func slot_type(slot: int) -> String:
	"""The category ability box `slot` takes ("" = anything)."""
	var types := GameOptions.slot_types()
	return String(types[slot]) if slot >= 0 and slot < types.size() else ""


func place_in_slot(slot: int, powerup_id: String) -> void:
	"""Abilities menu: put a kept power-up into ability box `slot` and switch
	it on. Whatever was in that box is benched - unless the power-up came
	from another box (ability or modifier), then the two swap boxes."""
	sync_active_slots()
	if slot < 0 or slot >= active_slots.size():
		return
	var old := String(active_slots[slot])
	if old == powerup_id or not PlayerPowerUps.fits_box(powerup_id, slot_type(slot)):
		return
	var from_main := active_slots.find(powerup_id)
	var from_mod := modifier_slots.find(powerup_id)
	active_slots[slot] = powerup_id
	inactive_run_powerups.erase(powerup_id)
	if from_main >= 0:
		if old == "" or PlayerPowerUps.fits_box(old, slot_type(from_main)):
			active_slots[from_main] = old   # swap ("" if the box was empty)
		else:
			active_slots[from_main] = ""    # the old one doesn't fit that box - benched
			inactive_run_powerups[old] = true
	elif from_mod >= 0:
		modifier_slots[from_mod] = old  # old one becomes that box's modifier
		if old != "":
			inactive_run_powerups[old] = true
	elif old != "":
		inactive_run_powerups[old] = true
	recompute_all()
	powerup_levels_changed.emit()


func place_in_modifier(slot: int, powerup_id: String) -> void:
	"""Abilities menu: put a kept power-up into the modifier box under
	ability box `slot`. It's benched as an ability of its own. If it came
	from another box, the two swap (an ability swapped into a box above
	gets switched on)."""
	sync_active_slots()
	if slot < 0 or slot >= modifier_slots.size():
		return
	var old := String(modifier_slots[slot])
	if old == powerup_id:
		return
	var from_main := active_slots.find(powerup_id)
	var from_mod := modifier_slots.find(powerup_id)
	modifier_slots[slot] = powerup_id
	inactive_run_powerups[powerup_id] = true
	if from_mod >= 0:
		modifier_slots[from_mod] = old
	elif from_main >= 0:
		if old != "" and PlayerPowerUps.fits_box(old, slot_type(from_main)):
			active_slots[from_main] = old   # the old modifier moves up and switches on
			inactive_run_powerups.erase(old)
		else:
			active_slots[from_main] = ""    # (an old modifier that doesn't fit stays benched)
	recompute_all()
	powerup_levels_changed.emit()


func clear_slot(slot: int) -> void:
	"""Abilities menu: empty ability box `slot`, benching what was in it."""
	if slot < 0 or slot >= active_slots.size():
		return
	var old := String(active_slots[slot])
	active_slots[slot] = ""
	if old != "":
		inactive_run_powerups[old] = true
		recompute_all()
		powerup_levels_changed.emit()


func clear_modifier(slot: int) -> void:
	"""Abilities menu: empty the modifier box under ability box `slot` (what
	was in it just stays benched)."""
	if slot >= 0 and slot < modifier_slots.size():
		modifier_slots[slot] = ""
		recompute_all()   # its alteration (e.g. Additional Power) is gone
		powerup_levels_changed.emit()


func get_modifier_for(powerup_id: String) -> String:
	"""The power-up in the modifier box under this ability's box, or "".
	Its color and level pick the ability's power alteration
	(player/power_alterations.gd)."""
	if not GameOptions.modifiers_on():
		return ""
	var i := active_slots.find(powerup_id)
	if i < 0 or i >= modifier_slots.size() or modifier_slots[i] == null:
		return ""
	return String(modifier_slots[i])


func _apply_leveled_powerups(category: String, result: Dictionary) -> void:
	var ids := {}
	for id in leveled_run_levels:
		ids[id] = true
	for id in leveled_level_levels:
		ids[id] = true
	for id in ids:
		var lv := get_powerup_level(id)
		# Additional Power (power alteration on a "stat" ability): acts as
		# level 4 / 5 / 6 - see player/power_alterations.gd.
		if lv > 0:
			var extra := PowerAlterations.level(String(id), "additional_power")
			if extra > 0:
				lv = PlayerPowerUps.get_max_level_for_id(String(id)) + extra
		var level_stats: Dictionary = PlayerPowerUps.get_level_stats(id, lv)
		var mods: Dictionary = level_stats.get(category, {})
		for key in mods:
			_apply_mod(result, key, mods[key])


# ===== TIER 4: LEVEL MODIFIERS (persist for the current level, stackable, named) =====
# Same shape as active_modifiers below, but these are NOT tied to a
# transformation's lifetime - they stick around (e.g. power-bubble power-ups)
# until clear_level_modifiers() is called at the start of a new level/run.
# mod_name -> { category -> { stat_key -> {"op": "set"|"add"|"mult", "value": x} } }
var level_modifiers: Dictionary = {}

# IDs of power-ups collected so far this level, in collection order. Handy
# for UI or debugging; add_powerup() keeps this in sync with level_modifiers.
var collected_powerups: Array = []

# ===== TIER 5: MODIFIERS (temporary, stackable, named) =====
# mod_name -> { category -> { stat_key -> {"op": "set"|"add"|"mult", "value": x} } }
var active_modifiers: Dictionary = {}

# ===== TIER 6: CURRENT (resolved cache) =====
var current_stats: Dictionary = {}

# category -> { stat_key -> product of every "mult" op applied to it in the
# last recompute (a "set" op resets it to 1). Lets code tell a multiplied
# change from a flat one - e.g. the player keeps the same health % when max
# health is multiplied (Reinforced Hull, hive form) but gets flat +max
# health added straight on (see player.gd _sync_player_stats()).
var current_mult_factors: Dictionary = {}

# Exceptional Fabrication (orange): how many OTHER power-ups the player had
# the moment they got it (-1 = not owned). Counted once, then kept - see
# PlayerPowerUps.get_level_stats() / count_owned_powerups().
var fabrication_powerup_count: int = -1
var _recompute_factors: Dictionary = {}


func _ready():
	recompute_all()


# ---------- Recompute ----------

func recompute_all():
	for category in CATEGORIES:
		recompute(category)


func recompute(category: String):
	var result: Dictionary = default_stats[category].duplicate()
	_recompute_factors = {}
	# get_owned_level: benching Fabrication (Options "Limit active abilities")
	# shouldn't make it re-count when it's switched back on.
	if fabrication_powerup_count >= 0 and get_owned_level("hive_fabrication") <= 0:
		fabrication_powerup_count = -1

	for key in progression_overrides[category]:
		result[key] = progression_overrides[category][key]

	# Run modifiers (power-ups chosen at the end of a previous level, kept
	# for the rest of this run) apply next, so they act as this run's
	# baseline before anything from the current level layers on top.
	for mod_name in run_modifiers:
		var run_mods: Dictionary = run_modifiers[mod_name].get(category, {})
		for key in run_mods:
			_apply_mod(result, key, run_mods[key])

	# Leveled power-ups (one entry per id at its current level) next.
	_apply_leveled_powerups(category, result)

	# Level modifiers (power-ups picked up this level) apply next, in
	# insertion order, then active modifiers (transformations etc.) on top -
	# so a transformation can still temporarily override a power-up's effect
	# without losing it once the transformation ends.
	for mod_name in level_modifiers:
		var level_mods: Dictionary = level_modifiers[mod_name].get(category, {})
		for key in level_mods:
			_apply_mod(result, key, level_mods[key])

	# Modifiers apply in insertion order, so if you ever stack two at once
	# (e.g. transform + a temporary powerup) the order they were added matters.
	for mod_name in active_modifiers:
		var mods: Dictionary = active_modifiers[mod_name].get(category, {})
		for key in mods:
			_apply_mod(result, key, mods[key])

	current_stats[category] = result
	current_mult_factors[category] = _recompute_factors
	stats_changed.emit(category)


func _apply_mod(result: Dictionary, key: String, op: Dictionary) -> void:
	"""Apply one modifier op to result[key], tracking the total multiplier."""
	result[key] = _apply_op(result.get(key), op)
	match op.get("op", "set"):
		"mult":
			_recompute_factors[key] = float(_recompute_factors.get(key, 1.0)) * float(op.value)
		"add":
			pass
		_:
			_recompute_factors[key] = 1.0


func _apply_op(base_value, op: Dictionary):
	match op.get("op", "set"):
		"add":
			return base_value + op.value
		"mult":
			return base_value * op.value
		_: # "set"
			return op.value


# ---------- Public read API ----------

func get_stat(category: String, key: String):
	return current_stats.get(category, {}).get(key)

func get_category(category: String) -> Dictionary:
	return current_stats.get(category, {})

func get_mult_factor(category: String, key: String) -> float:
	"""Product of every multiplier currently applied to this stat (1.0 = none)."""
	return float(current_mult_factors.get(category, {}).get(key, 1.0))


# ---------- Progression (permanent, persists across levels) ----------

func set_progression_stat(category: String, key: String, value):
	progression_overrides[category][key] = value
	recompute(category)

func clear_progression():
	for category in CATEGORIES:
		progression_overrides[category] = {}
	recompute_all()


# ---------- Run modifiers (persist across levels for the rest of the run, e.g. a chosen power-up) ----------

func add_run_modifier(mod_name: String, modifiers: Dictionary):
	run_modifiers[mod_name] = modifiers
	for category in modifiers:
		recompute(category)

func remove_run_modifier(mod_name: String):
	if not run_modifiers.has(mod_name):
		return
	var affected_categories = run_modifiers[mod_name].keys()
	run_modifiers.erase(mod_name)
	for category in affected_categories:
		recompute(category)

func has_run_modifier(mod_name: String) -> bool:
	return run_modifiers.has(mod_name)

func clear_run_modifiers():
	"""Call whenever a run starts or resets (see GameProgress.start_new_run()
	/ reset_run()) so power-ups chosen in a previous run don't carry over -
	losing a run should wipe these out, unlike level_modifiers which reset
	on every single level regardless of win/loss."""
	var affected_categories = {}
	for mod_name in run_modifiers:
		for category in run_modifiers[mod_name]:
			affected_categories[category] = true
	run_modifiers.clear()
	chosen_run_powerups.clear()
	inactive_run_powerups.clear()
	active_slots.clear()
	modifier_slots.clear()
	var had_leveled := not leveled_run_levels.is_empty()
	leveled_run_levels.clear()
	if had_leveled:
		recompute_all()
		powerup_levels_changed.emit()
	else:
		for category in affected_categories:
			recompute(category)

func choose_run_powerup(powerup_id: String, modifiers: Dictionary):
	"""Called when the player picks a power-up (from PowerupChoicePopup, at
	the end of a level) to carry forward for the rest of the run. Adds it as
	a run modifier - separate from level_modifiers, which resets every
	single level regardless of what's chosen."""
	var unique_mod_name = "run_powerup_%s_%d" % [powerup_id, chosen_run_powerups.size()]
	chosen_run_powerups.append(powerup_id)
	add_run_modifier(unique_mod_name, modifiers)


# ---------- Level modifiers (persist for the current level, e.g. power-bubble power-ups) ----------

func add_level_modifier(mod_name: String, modifiers: Dictionary):
	level_modifiers[mod_name] = modifiers
	for category in modifiers:
		recompute(category)

func remove_level_modifier(mod_name: String):
	if not level_modifiers.has(mod_name):
		return
	var affected_categories = level_modifiers[mod_name].keys()
	level_modifiers.erase(mod_name)
	for category in affected_categories:
		recompute(category)

func has_level_modifier(mod_name: String) -> bool:
	return level_modifiers.has(mod_name)

func clear_level_modifiers():
	"""Call at the start of every new level/run (see BaseLevel.new_game())
	so power-ups collected in a previous level don't carry over."""
	var affected_categories = {}
	for mod_name in level_modifiers:
		for category in level_modifiers[mod_name]:
			affected_categories[category] = true
	level_modifiers.clear()
	collected_powerups.clear()
	level_new_pickups.clear()
	level_petals_collected = 0
	var had_leveled := not leveled_level_levels.is_empty()
	leveled_level_levels.clear()
	if had_leveled:
		recompute_all()
		powerup_levels_changed.emit()
	else:
		for category in affected_categories:
			recompute(category)

func add_powerup(powerup_id: String, modifiers: Dictionary):
	"""Convenience wrapper around add_level_modifier() for power-ups granted
	by power bubbles. Each call gets its own unique internal modifier name
	(so collecting the same power-up twice stacks rather than overwriting),
	while collected_powerups keeps the plain ids for UI/debugging."""
	var unique_mod_name = "powerup_%s_%d" % [powerup_id, collected_powerups.size()]
	collected_powerups.append(powerup_id)
	add_level_modifier(unique_mod_name, modifiers)
	powerup_collected.emit(powerup_id)


# ---------- Modifiers (temporary, e.g. absorb transformations) ----------

func add_modifier(mod_name: String, modifiers: Dictionary):
	active_modifiers[mod_name] = modifiers
	for category in modifiers:
		recompute(category)

func remove_modifier(mod_name: String):
	if not active_modifiers.has(mod_name):
		return
	var affected_categories = active_modifiers[mod_name].keys()
	active_modifiers.erase(mod_name)
	for category in affected_categories:
		recompute(category)

func has_modifier(mod_name: String) -> bool:
	return active_modifiers.has(mod_name)

# ---------- Form (transformation) modifiers ----------
# The ship's stats are always rebuilt from scratch (default_stats ->
# upgrades -> run power-ups -> this level's power-ups -> form), so the only
# way a form's boost can outlive the form is if its modifier is left in
# active_modifiers. Every form modifier is named "transform_<form>", the ship
# can only be in ONE form, and these helpers make sure of both.
const FORM_MODIFIER_PREFIX := "transform_"

func set_form_modifier(mod_name: String, modifiers: Dictionary) -> void:
	"""Use instead of add_modifier() for a transformation: drops any other
	form's modifier first (absorbing a new enemy while already transformed
	used to leave the old form's boost on for good), then adds this one."""
	for existing in active_modifiers.keys():
		if String(existing).begins_with(FORM_MODIFIER_PREFIX) and existing != mod_name:
			active_modifiers.erase(existing)
	add_modifier(mod_name, modifiers)
	recompute_all()

func clear_form_modifiers() -> void:
	"""Remove every form's modifier - back to the ship's normal stats plus
	the power-ups it actually has. Called whenever the ship goes back to its
	default form, spawns, or leaves the scene (level won/lost/quit)."""
	var any := false
	for existing in active_modifiers.keys():
		if String(existing).begins_with(FORM_MODIFIER_PREFIX):
			active_modifiers.erase(existing)
			any = true
	if any:
		recompute_all()

func clear_all_modifiers():
	var all_categories = {}
	for mod_name in active_modifiers:
		for category in active_modifiers[mod_name]:
			all_categories[category] = true
	active_modifiers.clear()
	recompute_all()


# ---------- Save / load progression between sessions (optional) ----------

func save_progression(path: String = "user://progression.save"):
	var file = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(progression_overrides))
	file.close()

func load_progression(path: String = "user://progression.save"):
	if not FileAccess.file_exists(path):
		return
	var file = FileAccess.open(path, FileAccess.READ)
	var data = JSON.parse_string(file.get_as_text())
	file.close()
	if typeof(data) == TYPE_DICTIONARY:
		progression_overrides = data
		# Saves from before a category existed (e.g. "honey") lack it.
		for category in CATEGORIES:
			if not progression_overrides.has(category):
				progression_overrides[category] = {}
		recompute_all()
