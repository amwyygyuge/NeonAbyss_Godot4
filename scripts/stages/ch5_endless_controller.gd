class_name EndlessController
extends RefCounted

## 无尽深渊轮回曲线（纯策略、无状态）。
##
## 波次节奏由 `RunDirector` 持有：它只记录当前轮回序号与轮内波次，
## 本类回答"第 N 轮回该用哪张场地 / 哪些倍率 / 累计第几波"。无状态是有意的，
## 这样死亡结算与轮回推进读到的曲线永远一致。

const LOOP_LENGTH: int = 5
const HP_MULT_PER_LOOP: float = 1.28
const DAMAGE_MULT_PER_LOOP: float = 1.12
const LOOP_REWARD_HEAL_RATIO: float = 0.5


static func enemy_hp_mult(loop_index: int) -> float:
	return pow(HP_MULT_PER_LOOP, float(maxi(loop_index, 1) - 1))


static func enemy_damage_mult(loop_index: int) -> float:
	return pow(DAMAGE_MULT_PER_LOOP, float(maxi(loop_index, 1) - 1))


## 只在已建成的战场之间轮换：未建成的章节没有可加载的场地。
static func blueprint_id_for_loop(loop_index: int) -> String:
	var built: Array[String] = RoomLibrary.list_stage_ids()
	return built[posmod(maxi(loop_index, 1) - 1, built.size())]


static func boss_id_for_loop(loop_index: int) -> String:
	return RoomLibrary.get_stage(blueprint_id_for_loop(loop_index)).boss_id


static func cumulative_wave(loop_index: int, wave_number: int) -> int:
	return (maxi(loop_index, 1) - 1) * LOOP_LENGTH + wave_number
