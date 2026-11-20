"""The same unsigned 64-bit stream used by the Godot kernel."""
MASK = (1 << 64) - 1


class SplitMix64:
    @staticmethod
    def actor_state(seed, action_priority):
        return (seed << 32) | action_priority

    def __init__(self, seed):
        self._state = seed & MASK

    def next_word(self):
        self._state = (self._state + 0x9E3779B97F4A7C15) & MASK
        word = self._state
        word = ((word ^ (word >> 30)) * 0xBF58476D1CE4E5B9) & MASK
        word = ((word ^ (word >> 27)) * 0x94D049BB133111EB) & MASK
        return word ^ (word >> 31)

    def index(self, count):
        return (self.next_word() >> 32) % count
