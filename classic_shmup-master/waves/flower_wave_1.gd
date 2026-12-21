# flower_wave_1.gd
#
# A reusable flower wave, built in levels/a_test.gd (2026-12-20) and saved
# here so any level can drop it in. One wave (one run() call, ~40-45s if
# nothing's killed). Flowers
# (spawn_flower_wave() - they float down like falling leaves and stop now
# and then to fire a laser straight down), in pairs FLOWER_GAP apart. Both
# flowers in a pair start at the same point in their swing (start_phase), so
# they come in, swing and fire together:
#   1. two side by side in the middle,
#   2. two out toward the left and right sides,
#   3. two in the middle left and middle right,
#   4. DIAGONAL_DELAY later, a diagonal line of 5 flowers (low on the left,
#      rising to the right) that swing in step and all fire at the same
#      time (fire_group), then SECOND_LINE_DELAY later a second line the
#      other way (low on the right) with its own fire group,
#   5. while the lines come in: 5 small astroids at random spots, then 2
#      medium ones,
#   6. once the second line or one of those 2 medium astroids is
#      SQUAD_TRIGGER (70%) of the way down - or they're all gone - a flower
#      squad down the middle,
#   7. SIDE_ASTROID_DELAY after that, 3 medium astroids crossing sideways:
#      near the top and bottom right to left, through the middle left to right.
#
# HOW TO USE IT IN A LEVEL (any level that extends SquadWaveLevel, e.g.
# TutorialLevel): write a small wave function that AWAITS it - it waits
# between its spawns, and the wave only counts as running until run()
# returns - and put it in the level's waves list.
#
#     func _wave_flower_1() -> void:
#         await FlowerWave1.run(self)
#
#     waves = [..., _wave_flower_1, ...]
#
# The spawn calls are the same as they were in the level, just with "level."
# in front - they still go through the level's own spawn functions.
class_name FlowerWave1
extends RefCounted

# Shortcuts to the level's names, so the spawn calls read the same as in a level.
const Side := SquadWaveLevel.Side
const LANE_CENTER := SquadWaveLevel.LANE_CENTER
const FLOWER := SquadWaveLevel.FLOWER
const FLOWER_ENTRY_Y := SquadWaveLevel.FLOWER_ENTRY_Y
const ASTROID_SMALL := SquadWaveLevel.ASTROID_SMALL
const ASTROID_MEDIUM := SquadWaveLevel.ASTROID_MEDIUM

const FLOWER_GAP := 2.5   # seconds between each pair of flowers
const DIAGONAL_DELAY := 4.0      # seconds from the last pair to the first diagonal line
const SECOND_LINE_DELAY := 5.0   # seconds from the first diagonal line to the second
const SQUAD_DELAY := 1.0         # seconds after the second line before the squad starts watching (both medium astroids are in by then)
const SQUAD_TRIGGER := 0.7       # the squad comes once the second line or one of the first two medium astroids is this far down the screen
const SIDE_ASTROID_DELAY := 1.5  # seconds from the flower squad to the 3 sideways medium astroids
const DIAGONAL_STEP := 20.0   # px each flower in the diagonal line starts higher than the one to its left


static func run(level: SquadWaveLevel) -> void:
	# Middle - side by side
	level.spawn_flower_wave({"enemy": FLOWER, "start_percent": 0.42, "start_phase": 0.0})
	level.spawn_flower_wave({"enemy": FLOWER, "start_percent": 0.58, "start_phase": 0.0})

	# Left and right sides
	await level.wait(FLOWER_GAP)
	level.spawn_flower_wave({"enemy": FLOWER, "start_percent": 0.12, "start_phase": 0.0})
	level.spawn_flower_wave({"enemy": FLOWER, "start_percent": 0.88, "start_phase": 0.0})

	# Middle left and middle right
	await level.wait(FLOWER_GAP)
	level.spawn_flower_wave({"enemy": FLOWER, "start_percent": 0.27, "start_phase": 0.0})
	level.spawn_flower_wave({"enemy": FLOWER, "start_percent": 0.73, "start_phase": 0.0})

	# Diagonal line of 5 flowers, low on the left rising to the
	# right. They come in together, swing in step and fire together
	# ("fire_group": they wait until the whole line is in the firing band).
	await level.wait(DIAGONAL_DELAY)
	var width := level.get_viewport_rect().size.x

	# Astroids while the diagonal lines come in: 5 small at random spots,
	# then 2 medium (a new spot every run).
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": randf_range(0.1, 0.9), "speed": 45, "start_delay": 0.5})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": randf_range(0.1, 0.9), "speed": 45, "start_delay": 1.2})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": randf_range(0.1, 0.9), "speed": 45, "start_delay": 1.9})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": randf_range(0.1, 0.9), "speed": 45, "start_delay": 2.6})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": randf_range(0.1, 0.9), "speed": 45, "start_delay": 3.3})
	level.spawn_drift_wave({"enemy": ASTROID_MEDIUM, "start_percent": randf_range(0.2, 0.8), "speed": 30, "start_delay": 4.5, "group": "first_mediums"})
	level.spawn_drift_wave({"enemy": ASTROID_MEDIUM, "start_percent": randf_range(0.2, 0.8), "speed": 30, "start_delay": 5.5, "group": "first_mediums"})

	level.spawn_flower({"scene": FLOWER, "start": Vector2(width * 0.15, FLOWER_ENTRY_Y), "start_phase": 0.0, "fire_group": "diagonal"})
	level.spawn_flower({"scene": FLOWER, "start": Vector2(width * 0.325, FLOWER_ENTRY_Y - DIAGONAL_STEP), "start_phase": 0.0, "fire_group": "diagonal"})
	level.spawn_flower({"scene": FLOWER, "start": Vector2(width * 0.5, FLOWER_ENTRY_Y - DIAGONAL_STEP * 2), "start_phase": 0.0, "fire_group": "diagonal"})
	level.spawn_flower({"scene": FLOWER, "start": Vector2(width * 0.675, FLOWER_ENTRY_Y - DIAGONAL_STEP * 3), "start_phase": 0.0, "fire_group": "diagonal"})
	level.spawn_flower({"scene": FLOWER, "start": Vector2(width * 0.85, FLOWER_ENTRY_Y - DIAGONAL_STEP * 4), "start_phase": 0.0, "fire_group": "diagonal"})

	# Second diagonal line, the other way: low on the right, rising to the left.
	# Its own fire group, so it fires on its own beat.
	await level.wait(SECOND_LINE_DELAY)
	level.spawn_flower({"scene": FLOWER, "start": Vector2(width * 0.85, FLOWER_ENTRY_Y), "start_phase": 0.0, "fire_group": "diagonal_2"})
	level.spawn_flower({"scene": FLOWER, "start": Vector2(width * 0.675, FLOWER_ENTRY_Y - DIAGONAL_STEP), "start_phase": 0.0, "fire_group": "diagonal_2"})
	level.spawn_flower({"scene": FLOWER, "start": Vector2(width * 0.5, FLOWER_ENTRY_Y - DIAGONAL_STEP * 2), "start_phase": 0.0, "fire_group": "diagonal_2"})
	level.spawn_flower({"scene": FLOWER, "start": Vector2(width * 0.325, FLOWER_ENTRY_Y - DIAGONAL_STEP * 3), "start_phase": 0.0, "fire_group": "diagonal_2"})
	level.spawn_flower({"scene": FLOWER, "start": Vector2(width * 0.15, FLOWER_ENTRY_Y - DIAGONAL_STEP * 4), "start_phase": 0.0, "fire_group": "diagonal_2"})

	# Flower squad down the middle - once the second line or one of the two
	# medium astroids above is SQUAD_TRIGGER of the way down the screen (or
	# they're all gone). SQUAD_DELAY first, so both medium astroids are in.
	await level.wait(SQUAD_DELAY)
	var squad_trigger_y := level.get_viewport_rect().size.y * SQUAD_TRIGGER
	while true:
		var watched := level.get_tree().get_nodes_in_group("flower_fire_group_diagonal_2") + level.get_tree().get_nodes_in_group("first_mediums")
		var furthest := -INF
		for n in watched:
			if is_instance_valid(n) and n.is_alive:
				furthest = maxf(furthest, n.global_position.y)
		if furthest == -INF or furthest >= squad_trigger_y:
			break
		await level.wait(0.1)
	level.spawn_flower_squad_wave({"enemy": FLOWER, "start_percent": LANE_CENTER})

	# Three medium astroids crossing sideways: near the top and bottom going
	# right to left, through the middle going left to right.
	await level.wait(SIDE_ASTROID_DELAY)
	level.spawn_drift_wave({"enemy": ASTROID_MEDIUM, "start_side": Side.RIGHT, "start_percent": 0.2, "end_side": Side.LEFT, "end_percent": 0.2, "speed": 30})
	level.spawn_drift_wave({"enemy": ASTROID_MEDIUM, "start_side": Side.RIGHT, "start_percent": 0.8, "end_side": Side.LEFT, "end_percent": 0.8, "speed": 30})
	level.spawn_drift_wave({"enemy": ASTROID_MEDIUM, "start_side": Side.LEFT, "start_percent": 0.5, "end_side": Side.RIGHT, "end_percent": 0.5, "speed": 30})
