# bee_wave_2.gd
#
# A reusable bee 2 wave, built in levels/a_test.gd (2026-12-20) and saved
# here so any level can drop it in. It's one wave (one run() call, ~45-50s if
# nothing's killed):
#   - A big astroid copy of bee 2's aiming reticle (enemies/bee2_reticle.gd)
#     slides down the screen in one piece: a ring RETICLE_RADIUS across, four
#     ticks that cross the ring (from 3/4 of the radius in to 1.5x out - the
#     side ticks reach the screen edges), and one astroid in the center as
#     the dot.
#   - FIRST_BEE_2_DELAY in, a bee 2 comes in from the top on the left;
#     BEE_2_PAIR_GAP later a second one on the right.
#   - Once the reticle is RETICLE_OFF_FRACTION (70%) of the way off the bottom
#     of the screen, pairs of bee 2s from the sides, one from the left and
#     then one from the right BEE_2_PAIR_GAP later, each pair working its own
#     band of the screen: top, then middle, then bottom (BEE_2_GROUP_GAP apart).
#   - BEE_2_SQUAD_GAP later, a bee 2 squad of 3 from the top (see SQUADS in
#     enemies/enemy_bee_2.gd), with astroids (10 small, 2 medium) drifting
#     down at random spots over the next 13.5s.
#
# HOW TO USE IT IN A LEVEL (any level that extends SquadWaveLevel, e.g.
# TutorialLevel): write a small wave function that AWAITS it - it waits
# between its spawns, and the wave only counts as running until run()
# returns - and put it in the level's waves list.
#
#     func _wave_bee_2() -> void:
#         await BeeWave2.run(self)
#
#     waves = [..., _wave_bee_2, ...]
#
# The spawn calls are the same as they were in the level, just with "level."
# in front - they still go through the level's own spawn functions.
class_name BeeWave2
extends RefCounted

# Shortcuts to the level's names, so the spawn calls read the same as in a level.
const Side := SquadWaveLevel.Side
const LANE_LEFT := SquadWaveLevel.LANE_LEFT
const LANE_CENTER := SquadWaveLevel.LANE_CENTER
const LANE_RIGHT := SquadWaveLevel.LANE_RIGHT
const ASTROID_SMALL := SquadWaveLevel.ASTROID_SMALL
const ASTROID_MEDIUM := SquadWaveLevel.ASTROID_MEDIUM
const FORMATION_ENTRY_MARGIN := SquadWaveLevel.FORMATION_ENTRY_MARGIN

const RETICLE_RADIUS := 80.0    # px - ring is 160 across; with the ticks the reticle is 240 wide (the whole play area)
const RETICLE_SPEED := 30.0     # px/s the whole reticle slides down
const RETICLE_SPACING := 18.0   # px between astroids (same as the other formations)
const RETICLE_REACH := 116.0    # px from the reticle's center to its outermost tick astroid (top/bottom)
const RETICLE_OFF_FRACTION := 0.7   # the side pairs wait until this much of the reticle is off the bottom

const FIRST_BEE_2_DELAY := 2.0  # seconds into the wave before the first bee 2

const BEE_2_PAIR_GAP := 0.75    # seconds between the two bees in a pair
const BEE_2_GROUP_GAP := 4.0    # seconds from one pair to the next
const BEE_2_SQUAD_GAP := 5.0    # seconds from the bottom pair to the squad
# Bands the bee 2 pairs move around in (fractions of the screen, top to
# bottom). The top band is bee 2's normal back zone.
const BAND_TOP_TOP := 0.08
const BAND_TOP_BOTTOM := 0.32
const BAND_MIDDLE_TOP := 0.38
const BAND_MIDDLE_BOTTOM := 0.62
const BAND_BOTTOM_TOP := 0.66
const BAND_BOTTOM_BOTTOM := 0.9


static func run(level: SquadWaveLevel) -> void:
	# The ring
	level.spawn_astroid_ring({"enemy": ASTROID_SMALL, "radius": RETICLE_RADIUS, "speed": RETICLE_SPEED, "spacing": RETICLE_SPACING})

	# The ticks and center dot - laid out around the same center as the ring
	# and moving with it, so the whole reticle keeps its shape. Same shape as
	# bee 2's reticle: each tick runs from 3/4 of the radius (60px) to 1.5x
	# the radius (120px). The ring already has an astroid where each tick
	# crosses it (80px), so each tick only adds the three below.
	var center := Vector2(level.get_viewport_rect().size.x * 0.5, -RETICLE_RADIUS - FORMATION_ENTRY_MARGIN)
	var velocity := Vector2.DOWN * RETICLE_SPEED
	# Top tick
	level._spawn_astroid_on_path(ASTROID_SMALL, center + Vector2(0, -116), velocity, 0.0)
	level._spawn_astroid_on_path(ASTROID_SMALL, center + Vector2(0, -98), velocity, 0.0)
	level._spawn_astroid_on_path(ASTROID_SMALL, center + Vector2(0, -60), velocity, 0.0)
	# Bottom tick
	level._spawn_astroid_on_path(ASTROID_SMALL, center + Vector2(0, 60), velocity, 0.0)
	level._spawn_astroid_on_path(ASTROID_SMALL, center + Vector2(0, 98), velocity, 0.0)
	level._spawn_astroid_on_path(ASTROID_SMALL, center + Vector2(0, 116), velocity, 0.0)
	# Left tick
	level._spawn_astroid_on_path(ASTROID_SMALL, center + Vector2(-116, 0), velocity, 0.0)
	level._spawn_astroid_on_path(ASTROID_SMALL, center + Vector2(-98, 0), velocity, 0.0)
	level._spawn_astroid_on_path(ASTROID_SMALL, center + Vector2(-60, 0), velocity, 0.0)
	# Right tick
	level._spawn_astroid_on_path(ASTROID_SMALL, center + Vector2(60, 0), velocity, 0.0)
	level._spawn_astroid_on_path(ASTROID_SMALL, center + Vector2(98, 0), velocity, 0.0)
	level._spawn_astroid_on_path(ASTROID_SMALL, center + Vector2(116, 0), velocity, 0.0)
	# Center dot
	level._spawn_astroid_on_path(ASTROID_SMALL, center, velocity, 0.0)

	# Two bee 2s: the left one FIRST_BEE_2_DELAY in, the right one BEE_2_PAIR_GAP after it
	await level.wait(FIRST_BEE_2_DELAY)
	level.spawn_bee_2_wave({"start_percent": LANE_LEFT})
	await level.wait(BEE_2_PAIR_GAP)
	level.spawn_bee_2_wave({"start_percent": LANE_RIGHT})

	# Wait until the reticle is RETICLE_OFF_FRACTION of the way off the screen.
	# Its center starts RETICLE_RADIUS + FORMATION_ENTRY_MARGIN above the top
	# and it's 2 x RETICLE_REACH tall, so that's when its bottom edge is
	# RETICLE_OFF_FRACTION of its height past the bottom of the screen.
	var reticle_height := RETICLE_REACH * 2.0
	var reticle_travel := level.get_viewport_rect().size.y + reticle_height * RETICLE_OFF_FRACTION - RETICLE_REACH \
		+ RETICLE_RADIUS + FORMATION_ENTRY_MARGIN
	await level.wait(reticle_travel / RETICLE_SPEED - FIRST_BEE_2_DELAY - BEE_2_PAIR_GAP)

	# Top pair - in from the sides, 20% down
	level.spawn_bee_2_wave({"start_side": Side.LEFT, "start_percent": 0.2, "zone_top": BAND_TOP_TOP, "zone_bottom": BAND_TOP_BOTTOM})
	await level.wait(BEE_2_PAIR_GAP)
	level.spawn_bee_2_wave({"start_side": Side.RIGHT, "start_percent": 0.2, "zone_top": BAND_TOP_TOP, "zone_bottom": BAND_TOP_BOTTOM})

	# Middle pair - in from the sides, halfway down
	await level.wait(BEE_2_GROUP_GAP)
	level.spawn_bee_2_wave({"start_side": Side.LEFT, "start_percent": 0.5, "zone_top": BAND_MIDDLE_TOP, "zone_bottom": BAND_MIDDLE_BOTTOM})
	await level.wait(BEE_2_PAIR_GAP)
	level.spawn_bee_2_wave({"start_side": Side.RIGHT, "start_percent": 0.5, "zone_top": BAND_MIDDLE_TOP, "zone_bottom": BAND_MIDDLE_BOTTOM})

	# Bottom pair - in from the sides, 78% down
	await level.wait(BEE_2_GROUP_GAP)
	level.spawn_bee_2_wave({"start_side": Side.LEFT, "start_percent": 0.78, "zone_top": BAND_BOTTOM_TOP, "zone_bottom": BAND_BOTTOM_BOTTOM})
	await level.wait(BEE_2_PAIR_GAP)
	level.spawn_bee_2_wave({"start_side": Side.RIGHT, "start_percent": 0.78, "zone_top": BAND_BOTTOM_TOP, "zone_bottom": BAND_BOTTOM_BOTTOM})

	# Bee 2 squad - three in a line from the top
	await level.wait(BEE_2_SQUAD_GAP)
	level.spawn_bee_2_squad_wave({"start_percent": LANE_CENTER, "squad_size": 3})

	# Astroids drifting down at random spots while the squad is out, to fill
	# the screen a little (a new spot every run): 10 small, 2 medium.
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": randf_range(0.1, 0.9), "speed": 45, "start_delay": 1.0})
	level.spawn_drift_wave({"enemy": ASTROID_MEDIUM, "start_percent": randf_range(0.2, 0.8), "speed": 30, "start_delay": 2.0})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": randf_range(0.1, 0.9), "speed": 45, "start_delay": 2.25})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": randf_range(0.1, 0.9), "speed": 45, "start_delay": 3.5})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": randf_range(0.1, 0.9), "speed": 45, "start_delay": 4.75})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": randf_range(0.1, 0.9), "speed": 45, "start_delay": 6.0})
	level.spawn_drift_wave({"enemy": ASTROID_MEDIUM, "start_percent": randf_range(0.2, 0.8), "speed": 30, "start_delay": 7.5})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": randf_range(0.1, 0.9), "speed": 45, "start_delay": 8.25})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": randf_range(0.1, 0.9), "speed": 45, "start_delay": 9.0})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": randf_range(0.1, 0.9), "speed": 45, "start_delay": 10.5})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": randf_range(0.1, 0.9), "speed": 45, "start_delay": 12.0})
	level.spawn_drift_wave({"enemy": ASTROID_SMALL, "start_percent": randf_range(0.1, 0.9), "speed": 45, "start_delay": 13.5})
