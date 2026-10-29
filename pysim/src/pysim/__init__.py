"""sim-front's native Python simulation (sim-scene 8 / sim-protocol 5)."""
EXPORT_VERSION = 8
PROTOCOL_VERSION = 5
UNITS_PER_TICK = 60

from .scene import Scene, SceneError, load_scene, parse_scene
from .protocol import Session

__all__ = ['Scene', 'SceneError', 'load_scene', 'parse_scene', 'Session',
           'EXPORT_VERSION', 'PROTOCOL_VERSION', 'UNITS_PER_TICK']
