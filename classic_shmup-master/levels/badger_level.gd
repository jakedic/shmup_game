# badger_level.gd
#
# A middle level of the overworld map (2026-12-20): WavePool.WAVE_COUNT (6)
# random waves from the waves/ folder (waves/wave_pool.gd - no repeats, a new
# pick every time), then the badger boss - the same boss fight as
# levels/dylan_level.gd, which is left exactly as it was.
#
# Scene: levels/badger_level.tscn (a copy of dylan_level.tscn pointing at
# this script). Used for the map's middle dylan-row nodes (game_progress.gd
# NODE_SCENES).
extends SquadWaveLevel

var _pool_picks: Array = []


func _ready() -> void:
	enemy_scenes = [ENEMY_BEE, ASTROID_MEDIUM, ASTROID_SMALL]
	level_paths = {
		"next_level": "res://levels/level_1.tscn"
	}
	_pool_picks = WavePool.pick(WavePool.WAVE_COUNT)
	print("badger_level waves this run: ", _pool_picks)
	waves = []
	for i in _pool_picks.size():
		waves.append(_pool_wave)
	waves.append(_wave_boss)
	fallback_enemy = ENEMY_BEE
	super._ready()


## Each slot before the boss plays this slot's random wave.
func _pool_wave() -> void:
	await WavePool.play(self, _pool_picks[current_wave])


## The badger boss (same as dylan_level.gd).
func _wave_boss() -> void:
	var boss = BOSS_BADGER.instantiate()
	add_child(boss)
	boss.start()
