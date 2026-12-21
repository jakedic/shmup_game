# bee_wave_1.gd
#
# A reusable bee wave, built in levels/a_test.gd (2026-12-20) and saved here
# so any level can drop it in. It's three parts, each its own wave (each part
# starts once the one before it is done):
#   1. squads()         - Two 3-bee squads down the left and right lanes and a
#                         fast medium asteroid down the middle. As the squads
#                         form their circles (~1.4s in), three bees fly single
#                         file from the top-right corner to the bottom-left;
#                         a second later, three more from top-left to
#                         bottom-right.
#   2. asteroid_walls() - Five horizontal lines of small asteroids (12 slots
#                         across, 3 left out for a ~65px gap), 1.56s apart,
#                         falling at 70.2 px/s. Each gap is further from the
#                         one before (1, 3, 5, then 7 slots away). Once a line
#                         is 40% down, a fast bee (185 px/s, no wobble, no
#                         loop) comes straight down its gap's lane. The next
#                         part starts 1.5s after the last bee, asteroids or not.
#   3. bee_rows()       - Rows of three bees side by side, 0.8s apart, no
#                         wobble (they still loop half way down and fire):
#                         left, right, middle, then two diagonal rows; then
#                         five bees left to right near the top and five right
#                         to left near the bottom, 0.15s apart.
#
# HOW TO USE IT IN A LEVEL (any level that extends SquadWaveLevel, e.g.
# TutorialLevel): write one small wave function per part and put them in the
# level's waves list.
#
#     func _wave_bee_1_squads() -> void:
#         BeeWave1.squads(self)
#
#     func _wave_bee_1_walls() -> void:
#         BeeWave1.asteroid_walls(self)
#
#     func _wave_bee_1_rows() -> void:
#         BeeWave1.bee_rows(self)
#
#     waves = [..., _wave_bee_1_squads, _wave_bee_1_walls, _wave_bee_1_rows, ...]
#
# Want it as ONE wave instead? run(level) plays all three parts in a row
# (await it): the squads, SQUADS_TIME later the asteroid walls, then the rows
# WALLS_TIME after that (1.5s after the last wall bee, like the original).
#
# The spawn calls are the same as in the level, just with "level." in front -
# they still go through the level's own spawn functions, so a level that
# changes those (level_0 drops stop_percent) changes these too.
class_name BeeWave1
extends RefCounted

# Shortcuts to the level's names, so the spawn calls read the same as in a level.
const Side := SquadWaveLevel.Side
const LANE_LEFT := SquadWaveLevel.LANE_LEFT
const LANE_CENTER := SquadWaveLevel.LANE_CENTER
const LANE_RIGHT := SquadWaveLevel.LANE_RIGHT
const ENEMY_BEE := SquadWaveLevel.ENEMY_BEE
const ASTROID_MEDIUM := SquadWaveLevel.ASTROID_MEDIUM
const ASTROID_SMALL := SquadWaveLevel.ASTROID_SMALL

const WALL_SPEED := 70.2       # px/s the asteroid lines drift down (54 x 1.3)
const MEDIUM_ASTEROID_SPEED := 85.0   # px/s - medium fast (small asteroids in the tutorial drift at 54)
const WALL_BEE_SPEED := 185.0  # px/s for the asteroid-gap bees (normal bees fly 140 - too slow to catch a line this fast before it leaves the screen)


const SQUADS_TIME := 9.0    # run(): seconds from the squads to the asteroid walls
const WALLS_TIME := 10.25   # run(): seconds from the walls to the bee rows (the last wall bee is at 8.75s)


## All three parts as one wave - await it.
static func run(level: SquadWaveLevel) -> void:
	squads(level)
	await level.wait(SQUADS_TIME)
	asteroid_walls(level)
	await level.wait(WALLS_TIME)
	bee_rows(level)


## Part 1: two bee squads + a medium asteroid, then two diagonal lines of bees.
static func squads(level: SquadWaveLevel) -> void:
	level.spawn_drift_wave({"enemy": ASTROID_MEDIUM, "start_percent": LANE_CENTER, "speed": MEDIUM_ASTEROID_SPEED, "start_delay": 0.0})
	level.spawn_squad_wave({"enemy": ENEMY_BEE, "start_percent": LANE_LEFT, "squad_size": 3})
	level.spawn_squad_wave({"enemy": ENEMY_BEE, "start_percent": LANE_RIGHT, "squad_size": 3})
	# Squads reach their circles about 1.4s in - then a line of three bees,
	# top-right corner to bottom-left corner, 0.25s apart...
	level.spawn_solo_wave({"enemy": ENEMY_BEE, "start_side": Side.RIGHT, "start_percent": 0.0, "end_side": Side.LEFT, "end_percent": 1.0, "start_delay": 1.4})
	level.spawn_solo_wave({"enemy": ENEMY_BEE, "start_side": Side.RIGHT, "start_percent": 0.0, "end_side": Side.LEFT, "end_percent": 1.0, "start_delay": 1.65})
	level.spawn_solo_wave({"enemy": ENEMY_BEE, "start_side": Side.RIGHT, "start_percent": 0.0, "end_side": Side.LEFT, "end_percent": 1.0, "start_delay": 1.9})
	# ...and a second later the same from the top-left to the bottom-right.
	level.spawn_solo_wave({"enemy": ENEMY_BEE, "start_side": Side.LEFT, "start_percent": 0.0, "end_side": Side.RIGHT, "end_percent": 1.0, "start_delay": 2.4})
	level.spawn_solo_wave({"enemy": ENEMY_BEE, "start_side": Side.LEFT, "start_percent": 0.0, "end_side": Side.RIGHT, "end_percent": 1.0, "start_delay": 2.65})
	level.spawn_solo_wave({"enemy": ENEMY_BEE, "start_side": Side.LEFT, "start_percent": 0.0, "end_side": Side.RIGHT, "end_percent": 1.0, "start_delay": 2.9})

## Part 2: five asteroid walls with a gap, a fast bee down each gap.
static func asteroid_walls(level: SquadWaveLevel) -> void:
	# A line reaches 40% down (128px + 48px off-screen start at 70.2 px/s) 2.51s
	# after it spawns, so each bee's start_delay is its line's + 2.51. Lines are
	# 1.56s apart (~110px), so the next line is already on screen when a bee
	# comes in: the bee flies over that line (about 60px down - enemies don't
	# hit each other) on its way to its own line's gap, about 235px down.

	# Line 1: asteroids at 0.0s, gap around 54% across; its bee at 2.51s
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": 0.042, "speed": WALL_SPEED, "start_delay": 0.0})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": 0.125, "speed": WALL_SPEED, "start_delay": 0.0})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": 0.208, "speed": WALL_SPEED, "start_delay": 0.0})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": 0.292, "speed": WALL_SPEED, "start_delay": 0.0})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": 0.375, "speed": WALL_SPEED, "start_delay": 0.0})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": 0.708, "speed": WALL_SPEED, "start_delay": 0.0})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": 0.792, "speed": WALL_SPEED, "start_delay": 0.0})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": 0.875, "speed": WALL_SPEED, "start_delay": 0.0})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": 0.958, "speed": WALL_SPEED, "start_delay": 0.0})
	var bee_1 := level.spawn_solo_wave({"enemy": ENEMY_BEE, "start_side": Side.TOP, "start_percent": 0.542, "end_side": Side.BOTTOM, "end_percent": 0.542, "start_delay": 2.51})
	bee_1.wave_amplitude = 0.0   # no wobble, no loop - straight down the gap
	bee_1.loops = false
	bee_1.path_speed = WALL_BEE_SPEED

	# Line 2: asteroids at 1.56s, gap around 46% across, 1 slot from the last gap; its bee at 4.07s
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": 0.042, "speed": WALL_SPEED, "start_delay": 1.56})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": 0.125, "speed": WALL_SPEED, "start_delay": 1.56})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": 0.208, "speed": WALL_SPEED, "start_delay": 1.56})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": 0.292, "speed": WALL_SPEED, "start_delay": 1.56})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": 0.625, "speed": WALL_SPEED, "start_delay": 1.56})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": 0.708, "speed": WALL_SPEED, "start_delay": 1.56})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": 0.792, "speed": WALL_SPEED, "start_delay": 1.56})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": 0.875, "speed": WALL_SPEED, "start_delay": 1.56})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": 0.958, "speed": WALL_SPEED, "start_delay": 1.56})
	var bee_2 := level.spawn_solo_wave({"enemy": ENEMY_BEE, "start_side": Side.TOP, "start_percent": 0.458, "end_side": Side.BOTTOM, "end_percent": 0.458, "start_delay": 4.07})
	bee_2.wave_amplitude = 0.0   # no wobble, no loop - straight down the gap
	bee_2.loops = false
	bee_2.path_speed = WALL_BEE_SPEED

	# Line 3: asteroids at 3.12s, gap around 71% across, 3 slots from the last gap; its bee at 5.63s
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": 0.042, "speed": WALL_SPEED, "start_delay": 3.12})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": 0.125, "speed": WALL_SPEED, "start_delay": 3.12})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": 0.208, "speed": WALL_SPEED, "start_delay": 3.12})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": 0.292, "speed": WALL_SPEED, "start_delay": 3.12})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": 0.375, "speed": WALL_SPEED, "start_delay": 3.12})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": 0.458, "speed": WALL_SPEED, "start_delay": 3.12})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": 0.542, "speed": WALL_SPEED, "start_delay": 3.12})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": 0.875, "speed": WALL_SPEED, "start_delay": 3.12})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": 0.958, "speed": WALL_SPEED, "start_delay": 3.12})
	var bee_3 := level.spawn_solo_wave({"enemy": ENEMY_BEE, "start_side": Side.TOP, "start_percent": 0.708, "end_side": Side.BOTTOM, "end_percent": 0.708, "start_delay": 5.63})
	bee_3.wave_amplitude = 0.0   # no wobble, no loop - straight down the gap
	bee_3.loops = false
	bee_3.path_speed = WALL_BEE_SPEED

	# Line 4: asteroids at 4.68s, gap around 29% across, 5 slots from the last gap; its bee at 7.19s
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": 0.042, "speed": WALL_SPEED, "start_delay": 4.68})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": 0.125, "speed": WALL_SPEED, "start_delay": 4.68})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": 0.458, "speed": WALL_SPEED, "start_delay": 4.68})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": 0.542, "speed": WALL_SPEED, "start_delay": 4.68})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": 0.625, "speed": WALL_SPEED, "start_delay": 4.68})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": 0.708, "speed": WALL_SPEED, "start_delay": 4.68})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": 0.792, "speed": WALL_SPEED, "start_delay": 4.68})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": 0.875, "speed": WALL_SPEED, "start_delay": 4.68})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": 0.958, "speed": WALL_SPEED, "start_delay": 4.68})
	var bee_4 := level.spawn_solo_wave({"enemy": ENEMY_BEE, "start_side": Side.TOP, "start_percent": 0.292, "end_side": Side.BOTTOM, "end_percent": 0.292, "start_delay": 7.19})
	bee_4.wave_amplitude = 0.0   # no wobble, no loop - straight down the gap
	bee_4.loops = false
	bee_4.path_speed = WALL_BEE_SPEED

	# Line 5: asteroids at 6.24s, gap around 88% across, 7 slots from the last gap; its bee at 8.75s
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": 0.042, "speed": WALL_SPEED, "start_delay": 6.24})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": 0.125, "speed": WALL_SPEED, "start_delay": 6.24})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": 0.208, "speed": WALL_SPEED, "start_delay": 6.24})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": 0.292, "speed": WALL_SPEED, "start_delay": 6.24})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": 0.375, "speed": WALL_SPEED, "start_delay": 6.24})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": 0.458, "speed": WALL_SPEED, "start_delay": 6.24})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": 0.542, "speed": WALL_SPEED, "start_delay": 6.24})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": 0.625, "speed": WALL_SPEED, "start_delay": 6.24})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": 0.708, "speed": WALL_SPEED, "start_delay": 6.24})
	var bee_5 := level.spawn_solo_wave({"enemy": ENEMY_BEE, "start_side": Side.TOP, "start_percent": 0.875, "end_side": Side.BOTTOM, "end_percent": 0.875, "start_delay": 8.75})
	bee_5.wave_amplitude = 0.0   # no wobble, no loop - straight down the gap
	bee_5.loops = false
	bee_5.path_speed = WALL_BEE_SPEED

	# The next wave starts 1.5s after the last bee comes in (10.25s), even with
	# asteroids still on screen.
	level.next_wave_after_last_spawn(1.5)

## Part 3: rows of bees from the top, then two side-to-side lines.
static func bee_rows(level: SquadWaveLevel) -> void:
	# Left row
	var left_1 := level.spawn_solo_wave({"enemy": ENEMY_BEE, "start_side": Side.TOP, "start_percent": 0.1, "end_side": Side.BOTTOM, "end_percent": 0.1, "start_delay": 0.0})
	var left_2 := level.spawn_solo_wave({"enemy": ENEMY_BEE, "start_side": Side.TOP, "start_percent": 0.2, "end_side": Side.BOTTOM, "end_percent": 0.2, "start_delay": 0.0})
	var left_3 := level.spawn_solo_wave({"enemy": ENEMY_BEE, "start_side": Side.TOP, "start_percent": 0.3, "end_side": Side.BOTTOM, "end_percent": 0.3, "start_delay": 0.0})
	# Right row
	var right_1 := level.spawn_solo_wave({"enemy": ENEMY_BEE, "start_side": Side.TOP, "start_percent": 0.7, "end_side": Side.BOTTOM, "end_percent": 0.7, "start_delay": 0.8})
	var right_2 := level.spawn_solo_wave({"enemy": ENEMY_BEE, "start_side": Side.TOP, "start_percent": 0.8, "end_side": Side.BOTTOM, "end_percent": 0.8, "start_delay": 0.8})
	var right_3 := level.spawn_solo_wave({"enemy": ENEMY_BEE, "start_side": Side.TOP, "start_percent": 0.9, "end_side": Side.BOTTOM, "end_percent": 0.9, "start_delay": 0.8})
	# Middle row
	var middle_1 := level.spawn_solo_wave({"enemy": ENEMY_BEE, "start_side": Side.TOP, "start_percent": 0.4, "end_side": Side.BOTTOM, "end_percent": 0.4, "start_delay": 1.6})
	var middle_2 := level.spawn_solo_wave({"enemy": ENEMY_BEE, "start_side": Side.TOP, "start_percent": 0.5, "end_side": Side.BOTTOM, "end_percent": 0.5, "start_delay": 1.6})
	var middle_3 := level.spawn_solo_wave({"enemy": ENEMY_BEE, "start_side": Side.TOP, "start_percent": 0.6, "end_side": Side.BOTTOM, "end_percent": 0.6, "start_delay": 1.6})
	# Diagonal row: top-left to bottom-right
	var diag_1a := level.spawn_solo_wave({"enemy": ENEMY_BEE, "start_side": Side.TOP, "start_percent": 0.0, "end_side": Side.BOTTOM, "end_percent": 0.8, "start_delay": 2.4})
	var diag_1b := level.spawn_solo_wave({"enemy": ENEMY_BEE, "start_side": Side.TOP, "start_percent": 0.1, "end_side": Side.BOTTOM, "end_percent": 0.9, "start_delay": 2.4})
	var diag_1c := level.spawn_solo_wave({"enemy": ENEMY_BEE, "start_side": Side.TOP, "start_percent": 0.2, "end_side": Side.BOTTOM, "end_percent": 1.0, "start_delay": 2.4})
	# Diagonal row: top-right to bottom-left
	var diag_2a := level.spawn_solo_wave({"enemy": ENEMY_BEE, "start_side": Side.TOP, "start_percent": 1.0, "end_side": Side.BOTTOM, "end_percent": 0.2, "start_delay": 3.2})
	var diag_2b := level.spawn_solo_wave({"enemy": ENEMY_BEE, "start_side": Side.TOP, "start_percent": 0.9, "end_side": Side.BOTTOM, "end_percent": 0.1, "start_delay": 3.2})
	var diag_2c := level.spawn_solo_wave({"enemy": ENEMY_BEE, "start_side": Side.TOP, "start_percent": 0.8, "end_side": Side.BOTTOM, "end_percent": 0.0, "start_delay": 3.2})
	# Five bees flying left to right near the top (3-27% down), each 0.15s after
	# the one above it - a diagonal line (top bee leading)
	var top_1 := level.spawn_solo_wave({"enemy": ENEMY_BEE, "start_side": Side.LEFT, "start_percent": 0.03, "end_side": Side.RIGHT, "end_percent": 0.03, "start_delay": 4.00})
	var top_2 := level.spawn_solo_wave({"enemy": ENEMY_BEE, "start_side": Side.LEFT, "start_percent": 0.09, "end_side": Side.RIGHT, "end_percent": 0.09, "start_delay": 4.15})
	var top_3 := level.spawn_solo_wave({"enemy": ENEMY_BEE, "start_side": Side.LEFT, "start_percent": 0.15, "end_side": Side.RIGHT, "end_percent": 0.15, "start_delay": 4.30})
	var top_4 := level.spawn_solo_wave({"enemy": ENEMY_BEE, "start_side": Side.LEFT, "start_percent": 0.21, "end_side": Side.RIGHT, "end_percent": 0.21, "start_delay": 4.45})
	var top_5 := level.spawn_solo_wave({"enemy": ENEMY_BEE, "start_side": Side.LEFT, "start_percent": 0.27, "end_side": Side.RIGHT, "end_percent": 0.27, "start_delay": 4.60})
	# Five bees flying right to left near the bottom (63-87% down), each 0.15s
	# after the one below it - a diagonal line (bottom bee leading)
	var bottom_1 := level.spawn_solo_wave({"enemy": ENEMY_BEE, "start_side": Side.RIGHT, "start_percent": 0.63, "end_side": Side.LEFT, "end_percent": 0.63, "start_delay": 6.10})
	var bottom_2 := level.spawn_solo_wave({"enemy": ENEMY_BEE, "start_side": Side.RIGHT, "start_percent": 0.69, "end_side": Side.LEFT, "end_percent": 0.69, "start_delay": 5.95})
	var bottom_3 := level.spawn_solo_wave({"enemy": ENEMY_BEE, "start_side": Side.RIGHT, "start_percent": 0.75, "end_side": Side.LEFT, "end_percent": 0.75, "start_delay": 5.80})
	var bottom_4 := level.spawn_solo_wave({"enemy": ENEMY_BEE, "start_side": Side.RIGHT, "start_percent": 0.81, "end_side": Side.LEFT, "end_percent": 0.81, "start_delay": 5.65})
	var bottom_5 := level.spawn_solo_wave({"enemy": ENEMY_BEE, "start_side": Side.RIGHT, "start_percent": 0.87, "end_side": Side.LEFT, "end_percent": 0.87, "start_delay": 5.50})
	# No side-to-side wobble
	left_1.wave_amplitude = 0.0
	left_2.wave_amplitude = 0.0
	left_3.wave_amplitude = 0.0
	right_1.wave_amplitude = 0.0
	right_2.wave_amplitude = 0.0
	right_3.wave_amplitude = 0.0
	middle_1.wave_amplitude = 0.0
	middle_2.wave_amplitude = 0.0
	middle_3.wave_amplitude = 0.0
	diag_1a.wave_amplitude = 0.0
	diag_1b.wave_amplitude = 0.0
	diag_1c.wave_amplitude = 0.0
	diag_2a.wave_amplitude = 0.0
	diag_2b.wave_amplitude = 0.0
	diag_2c.wave_amplitude = 0.0
	top_1.wave_amplitude = 0.0
	top_2.wave_amplitude = 0.0
	top_3.wave_amplitude = 0.0
	top_4.wave_amplitude = 0.0
	top_5.wave_amplitude = 0.0
	bottom_1.wave_amplitude = 0.0
	bottom_2.wave_amplitude = 0.0
	bottom_3.wave_amplitude = 0.0
	bottom_4.wave_amplitude = 0.0
	bottom_5.wave_amplitude = 0.0
