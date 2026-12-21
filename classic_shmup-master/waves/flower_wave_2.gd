# flower_wave_2.gd
#
# A reusable flower enemy 2 wave, built in levels/a_test.gd (2026-12-20) and
# saved here so any level can drop it in. One wave (one run() call, ~36s if
# nothing's killed):
#   - A flower enemy 2 (enemies/enemy_flower_2.gd - drifts toward the player
#     and bursts into roots) starting in the middle of a ring of small
#     astroids. The ring falls straight down at RING_SPEED; the flower falls
#     with it until BREAK_OUT (25%) of the way down, then breaks out of it and
#     goes after the player.
#   - CAGE_GAP later, two more of those: one on the left, one on the right.
#   - Once those rings are RINGS_DOWN_FRACTION (70%) of the way down the
#     screen, a flower enemy 2 squad from the top (spawn_flower_2_squad_wave()
#     - 3 in a small triangle that pile up, then scatter: one at the player,
#     two out to the sides, then each drifts toward the player).
#   - SQUAD_GAP later, another squad in from the bottom left corner; SQUAD_GAP
#     after that, one in from the right side, halfway down.
#   - From shortly after the first squad, astroids (mostly small, a few
#     medium) keep coming down from the top at random spots for ~13s.
#
# HOW TO USE IT IN A LEVEL (any level that extends SquadWaveLevel, e.g.
# TutorialLevel): write a small wave function that AWAITS it - it waits
# between its spawns, and the wave only counts as running until run()
# returns - and put it in the level's waves list.
#
#     func _wave_flower_2() -> void:
#         await FlowerWave2.run(self)
#
#     waves = [..., _wave_flower_2, ...]
#
# The spawn calls are the same as they were in the level, just with "level."
# in front - they still go through the level's own spawn functions.
class_name FlowerWave2
extends RefCounted

# Shortcuts to the level's names, so the spawn calls read the same as in a level.
const Side := SquadWaveLevel.Side
const LANE_CENTER := SquadWaveLevel.LANE_CENTER
const FLOWER_2 := SquadWaveLevel.FLOWER_2
const ASTROID_SMALL := SquadWaveLevel.ASTROID_SMALL
const ASTROID_MEDIUM := SquadWaveLevel.ASTROID_MEDIUM
const FORMATION_ENTRY_MARGIN := SquadWaveLevel.FORMATION_ENTRY_MARGIN

const RING_RADIUS := 28.0    # px - size of the astroid ring around each flower
const RING_SPACING := 18.0   # px between the astroids in the ring (10 astroids at this size)
const RING_SPEED := 35.0     # px/s the ring falls
const CAGE_GAP := 3.0        # seconds from the middle one to the left and right ones
const BREAK_OUT := 0.25      # how far down the screen the flower falls with its ring before breaking out
const RINGS_DOWN_FRACTION := 0.7   # the first flower 2 squad comes once the side rings are this far down the screen
const SQUAD_GAP := 4.0             # seconds between the flower 2 squads


static func run(level: SquadWaveLevel) -> void:
	var width := level.get_viewport_rect().size.x
	# The flower starts at the ring's center (the ring is laid out with its
	# center RING_RADIUS + FORMATION_ENTRY_MARGIN above the top of the screen).
	# "start_phase": 0.0 = the middle of a flower's swing - a random one could
	# put it up to its sway width off to the side.
	var center_y := -RING_RADIUS - FORMATION_ENTRY_MARGIN
	# It falls with its ring (entry_speed = RING_SPEED) until BREAK_OUT of the
	# way down the screen, then breaks out and goes after the player.
	var break_out_y := level.get_viewport_rect().size.y * BREAK_OUT

	# Middle
	level.spawn_astroid_ring({"enemy": ASTROID_SMALL, "radius": RING_RADIUS, "spacing": RING_SPACING, "speed": RING_SPEED, "center_percent": 0.5})
	level.spawn_flower({"scene": FLOWER_2, "start": Vector2(width * 0.5, center_y), "entry_speed": RING_SPEED, "seek_start_y": break_out_y, "start_phase": 0.0})

	# Left and right
	await level.wait(CAGE_GAP)
	level.spawn_astroid_ring({"enemy": ASTROID_SMALL, "radius": RING_RADIUS, "spacing": RING_SPACING, "speed": RING_SPEED, "center_percent": 0.2})
	level.spawn_flower({"scene": FLOWER_2, "start": Vector2(width * 0.2, center_y), "entry_speed": RING_SPEED, "seek_start_y": break_out_y, "start_phase": 0.0})
	level.spawn_astroid_ring({"enemy": ASTROID_SMALL, "radius": RING_RADIUS, "spacing": RING_SPACING, "speed": RING_SPEED, "center_percent": 0.8})
	level.spawn_flower({"scene": FLOWER_2, "start": Vector2(width * 0.8, center_y), "entry_speed": RING_SPEED, "seek_start_y": break_out_y, "start_phase": 0.0})

	# Once the side rings are RINGS_DOWN_FRACTION of the way down the screen
	# (their centers): a flower enemy 2 squad down the middle. A ring's center
	# starts at center_y and falls at RING_SPEED.
	var ring_travel := level.get_viewport_rect().size.y * RINGS_DOWN_FRACTION - center_y
	await level.wait(ring_travel / RING_SPEED)
	level.spawn_flower_2_squad_wave({"enemy": FLOWER_2, "start_percent": LANE_CENTER, "squad_size": 3})

	# Astroids coming down from the top the whole time the squads are out - a
	# random spot every run, starting shortly after this first squad.
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": randf_range(0.1, 0.9), "speed": 45, "start_delay": 1.0})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": randf_range(0.1, 0.9), "speed": 45, "start_delay": 1.6})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": randf_range(0.1, 0.9), "speed": 45, "start_delay": 2.3})
	level.spawn_drift_wave({"enemy": ASTROID_MEDIUM, "start_percent": randf_range(0.2, 0.8), "speed": 30, "start_delay": 3.0})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": randf_range(0.1, 0.9), "speed": 45, "start_delay": 4.0})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": randf_range(0.1, 0.9), "speed": 45, "start_delay": 5.0})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": randf_range(0.1, 0.9), "speed": 45, "start_delay": 6.0})
	level.spawn_drift_wave({"enemy": ASTROID_MEDIUM, "start_percent": randf_range(0.2, 0.8), "speed": 30, "start_delay": 7.0})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": randf_range(0.1, 0.9), "speed": 45, "start_delay": 8.0})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": randf_range(0.1, 0.9), "speed": 45, "start_delay": 9.0})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": randf_range(0.1, 0.9), "speed": 45, "start_delay": 10.0})
	level.spawn_drift_wave({"enemy": ASTROID_MEDIUM, "start_percent": randf_range(0.2, 0.8), "speed": 30, "start_delay": 11.0})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": randf_range(0.1, 0.9), "speed": 45, "start_delay": 12.0})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": randf_range(0.1, 0.9), "speed": 45, "start_delay": 13.0})

	# Second squad: in from the bottom left corner, angled up toward the middle
	await level.wait(SQUAD_GAP)
	level.spawn_flower_2_squad_wave({"enemy": FLOWER_2, "start_side": Side.LEFT, "start_percent": 0.85, "entry_dir": Vector2(1.0, -0.5), "squad_size": 3})

	# Third squad: in from the right side, halfway down
	await level.wait(SQUAD_GAP)
	level.spawn_flower_2_squad_wave({"enemy": FLOWER_2, "start_side": Side.RIGHT, "start_percent": 0.5, "squad_size": 3})
