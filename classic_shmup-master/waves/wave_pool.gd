# wave_pool.gd
#
# Every saved wave in the waves/ folder, for levels that build their run
# from random waves (2026-12-20): the levels between the top and bottom of
# the overworld map (level_0 on a middle node - GameProgress.uses_wave_pool() -
# and levels/badger_level.gd) play WAVE_COUNT of these, picked at random with
# no repeats, then their own boss.
#
# HOW A LEVEL USES IT:
#     var _pool_picks: Array = WavePool.pick(WavePool.WAVE_COUNT)
#     waves = [_pool_wave, _pool_wave, ..., _wave_boss]
#
#     func _pool_wave() -> void:
#         await WavePool.play(self, _pool_picks[current_wave])
#
# play() also starts the next wave WAVE_END_GAP seconds after the wave's
# last spawn if the screen hasn't been cleared by then (some waves would
# otherwise wait for every last astroid to leave).
#
# ADDING A NEW WAVE: save it in waves/ (a static run(level) like the others),
# add an id to WAVE_IDS and a line to play()'s match.
class_name WavePool
extends RefCounted

const WAVE_COUNT := 6       # random waves before the boss
const WAVE_END_GAP := 6.0   # seconds after a wave's last spawn before the next one starts anyway

const WAVE_IDS := [
	"bee_1", "bee_2",
	"hive_1", "hive_2",
	"flower_1", "flower_2",
	"asteroid_dodge", "asteroid_jump", "asteroid_shoot", "asteroid_absorb",
	"asteroid_final_exam_1", "asteroid_final_exam_2",
]

const ABSORB_DROP_SECONDS := 21.0   # how long asteroid_absorb's drops run (same as level_0)


## `count` different wave ids, in a random order.
static func pick(count: int) -> Array:
	var ids := WAVE_IDS.duplicate()
	ids.shuffle()
	return ids.slice(0, mini(count, ids.size()))


## Play one wave by id (await it).
static func play(level: SquadWaveLevel, id: String) -> void:
	match id:
		"bee_1": await BeeWave1.run(level)
		"bee_2": await BeeWave2.run(level)
		"hive_1": await HiveWave1.run(level)
		"hive_2": await HiveWave2.run(level)
		"flower_1": await FlowerWave1.run(level)
		"flower_2": await FlowerWave2.run(level)
		"asteroid_dodge": AsteroidDodgeWave1.run(level)
		"asteroid_jump": AsteroidJumpWave1.run(level)
		"asteroid_shoot": AsteroidShootWave1.run(level)
		"asteroid_absorb": await AsteroidAbsorbWave1.run(level, ABSORB_DROP_SECONDS)
		"asteroid_final_exam_1": await AsteroidFinalExamWave1.run(level)
		"asteroid_final_exam_2": AsteroidFinalExamWave2.run(level)
		_: push_warning("WavePool: unknown wave id '%s'" % id)
	level.next_wave_after_last_spawn(WAVE_END_GAP)
