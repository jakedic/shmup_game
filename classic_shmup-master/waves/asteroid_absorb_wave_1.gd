# asteroid_absorb_wave_1.gd
#
# Absorb wave - mixed drops (moved here from the tutorial's wave 3,
# levels/tutorial.gd _wave_3() / _spawn_mixed_drop(), on 2026-12-20). One
# thing falls every DROP_INTERVAL seconds, straight down a random lane (never
# right on top of the last one): a small astroid (DROP_SMALL_CHANCE), a gray
# bee to absorb (DROP_BEE_CHANCE) or else a golden astroid.
#
#   run(level, seconds) - drops for that many seconds (level_0 uses 21).
#   drop(level, ...)    - one drop. The tutorial calls this from its own
#                         loop, which stops once the player absorbs a ship
#                         (waves 3, 5a and 5c all use it, with their own
#                         chances).
#
# Used by: the tutorial's waves 3, 5a and 5c and level_0 (all through
# tutorial.gd's _spawn_mixed_drop()).
#
# HOW TO USE IT IN A LEVEL (any level that extends SquadWaveLevel, e.g.
# TutorialLevel): write a small wave function and put it in the level's waves
# list.
#
#     func _wave_asteroid_absorb_1() -> void:
#         await AsteroidAbsorbWave1.run(self, 21.0)
#
#     waves = [..., _wave_asteroid_absorb_1, ...]
#
# The spawn calls are the same as they were in the tutorial, just with
# "level." in front - they still go through the level's own spawn functions,
# so a level that changes those (level_0 drops stop_percent) changes these too.
class_name AsteroidAbsorbWave1
extends RefCounted

# Shortcuts to the level's names, so the spawn calls read the same as in a level.
const Side := SquadWaveLevel.Side
const ASTROID_SMALL := SquadWaveLevel.ASTROID_SMALL
const GRAY_BEE := SquadWaveLevel.GRAY_BEE
const ASTROID_GOLDEN := SquadWaveLevel.ASTROID_GOLDEN

const DROP_INTERVAL := 0.7        # seconds between drops - several things on screen at once
const DROP_SMALL_CHANCE := 0.65   # small astroid
const DROP_BEE_CHANCE := 0.30     # gray bee - whatever's left (5%) is a golden astroid
const DROP_MIN_LANE_GAP := 0.15   # a drop never lands right on top of the one before it


## Drops for `seconds` seconds, one every DROP_INTERVAL.
static func run(level: SquadWaveLevel, seconds: float) -> void:
	var elapsed := 0.0
	var last_lane := -1.0
	while elapsed < seconds and level.is_inside_tree():
		last_lane = drop(level, DROP_SMALL_CHANCE, DROP_BEE_CHANCE, last_lane)
		await level.wait(DROP_INTERVAL)
		elapsed += DROP_INTERVAL


## One drop: a small astroid (`small_chance`), a gray bee (`bee_chance`) or
## else a golden astroid, straight down a random lane that isn't right on
## top of `last_lane`. Returns the lane it used.
static func drop(level: SquadWaveLevel, small_chance: float, bee_chance: float, last_lane: float = -1.0) -> float:
	var lane := randf_range(0.1, 0.9)
	while last_lane >= 0.0 and absf(lane - last_lane) < DROP_MIN_LANE_GAP:
		lane = randf_range(0.1, 0.9)
	var roll := randf()
	if roll < small_chance:
		level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_side": Side.TOP, "start_percent": lane, "end_side": Side.BOTTOM, "end_percent": lane, "speed": 45})
	elif roll < small_chance + bee_chance:
		level.spawn_drift_wave({"enemy": GRAY_BEE, "start_percent": lane, "speed": 30})
	else:
		level.spawn_drift_wave({"enemy": ASTROID_GOLDEN, "start_percent": lane, "speed": 35})
	return lane
