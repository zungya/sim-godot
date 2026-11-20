## SplitMix64 with signed int storage and explicit unsigned right shifts.
class_name SplitMix64 extends RefCounted

var _state: int

static func actor_state(seed: int, action_priority: int) -> int:
	return (seed << 32) | action_priority

func _init(seed: int) -> void:
	_state = seed

func next_word() -> int:
	_state += -7046029254386353131
	var word := _state
	word = (word ^ (word >> 30 & 0x3ffffffff)) * -4658895280553007687
	word = (word ^ (word >> 27 & 0x1fffffffff)) * -7723592293110705685
	return word ^ (word >> 31 & 0x1ffffffff)

func index(count: int) -> int:
	return (next_word() >> 32 & 0xffffffff) % count
