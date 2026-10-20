"""sim-front's native Python simulation (sim-scene 6 / sim-protocol 3)."""
EXPORT_VERSION = 6
PROTOCOL_VERSION = 3
UNITS_PER_TICK = 60

from .scene import Scene, SceneError, load_scene, parse_scene
from .protocol import Session

__all__ = ['Scene', 'SceneError', 'load_scene', 'parse_scene', 'Session',
           'EXPORT_VERSION', 'PROTOCOL_VERSION', 'UNITS_PER_TICK']
