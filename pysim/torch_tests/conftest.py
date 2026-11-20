from copy import deepcopy
from pathlib import Path
import pytest
import torch
from pysim import Scene, load_scene
from pysim.scene import SCHEMA

ROOT = Path(__file__).resolve().parents[2]
DEVICES = ['cpu'] + (['mps'] if torch.backends.mps.is_available() else []) + (['cuda'] if torch.cuda.is_available() else [])


def node(type_name, id, **overrides):
    specs = SCHEMA['types'][type_name]
    props = {p['name']: deepcopy(p['default']) for p in specs['properties'] if p['sim']}
    props.update(overrides)
    props = {p['name']: props[p['name']] for p in specs['properties'] if p['sim'] and ('requires' not in p or props[p['requires']] != '')
             and (not p.get('omit_default') or props[p['name']] != p['default'])}
    return {'id': id, 'type': type_name, 'parent': specs['parent'], 'properties': props}


@pytest.fixture(params=DEVICES)
def device(request):
    return request.param


@pytest.fixture
def example_scene():
    return load_scene(ROOT / 'pysim/examples/fps.simscene.json')


def mixed_scene(rule='none'):
    original = load_scene(ROOT / 'pysim/examples/fps.simscene.json').export()
    original['rule'] = {'type': 'none'} if rule == 'none' else {'type': 'fps', 'health': 1, 'attack_quota': 1, 'attack_damage': 1}
    original['nodes'] = [node('character', f'c{i}', name=f'c{i}', position=[i, 1], faction='red' if i % 2 == 0 else 'blue',
                              controller='formatInput', action_priority=i + 1, quota=[1, 4, 5][i], independent_occupy=False,
                              observation_level=['local', 'map', 'global'][i], vision_angle=360) for i in range(3)]
    return Scene(original)
