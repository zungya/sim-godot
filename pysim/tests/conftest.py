"""Real Godot fixtures are optional only outside tools/verify.sh."""
from pathlib import Path
import json
import os
import shutil
import subprocess
import tempfile
from collections import Counter
import pytest
from pysim import logic
from pysim.scene import SCHEMA

ROOT = Path(__file__).resolve().parents[2]
PARITY_COUNT = int(os.environ.get('PYSIM_PARITY_CASES', '120'))
if PARITY_COUNT < 120:
    raise ValueError('PYSIM_PARITY_CASES must be at least 120')
LOGIC_FIXED = ('logic_pick', 'logic_destroy', 'logic_detection', 'logic_close', 'logic_fps', 'logic_capture', 'logic_every', 'logic_nochange', 'signal_fields')
PHASE_TWO_FIXED = ('runner_into_catchers', 'fps_detection_order', 'mutual_fps', 'capture_many', 'runner_into_catcher', 'drop_pick', 'drop_destroy', 'auto_fraction', 'locked_hidden', 'attack_missing', 'jump_capture', 'equal_target', 'first_fatal', 'capture_priority', 'capture_blocked', 'behavior_memory', 'behavior_patrol')
REDBLUE_FAMILIES = ('intrusion', 'pursuit', 'assault')
REDBLUE_FIXED = tuple(f'redblue_{family}_{tier}' for family in REDBLUE_FAMILIES for tier in ('easy', 'medium', 'hard'))
REDBLUE_FIXED += tuple(f'redblue_{family}_easy_{variant}' for family in REDBLUE_FAMILIES for variant in ('loop', 'wander'))
PANEL_RANDOM_CASES = 20


def assert_logic_coverage(result):
    for category, field in [('when', 'logic_causes'), ('conditions', 'logic_conditions'), ('actions', 'logic_actions')]:
        expected = {row['type'] for row in SCHEMA['logic'][category]}
        actual = set(result[field])
        assert actual == expected, f'logic {category} runtime coverage: missing={sorted(expected - actual)}, unknown={sorted(actual - expected)}'


def signal_coverage(messages):
    channels = {node['id']: node['properties'] for node in messages[0]['scene']['nodes'] if node['type'] == 'signalFormatOut'}
    signals = [event for message in messages for event in message.get('world', {}).get('events', []) if event['kind'] == 'signal']
    for event in signals:
        channel = channels[event['source']]
        assert event['name'] == channel['name']
        assert [field['key'] for field in event['fields']] == [field['key'] for field in channel['fields']]
    keys = ''.join(field['key'] for event in signals for field in event['fields'])
    values = ''.join(field['value'] for event in signals for field in event['fields'])
    features = set()
    if any(not event['fields'] for event in signals): features.add('empty_fields')
    if any(len(event['fields']) > 1 for event in signals): features.add('multiple_fields')
    if len({event['source'] for event in signals}) > 1: features.add('multiple_channels')
    if any(len({event['source'] for event in signals if event['rule'] == rule}) > 1 for rule in {event['rule'] for event in signals}): features.add('multi_target_rule')
    for label, text in [('keys', keys), ('values', values)]:
        if any(0x4e00 <= ord(char) <= 0x9fff for char in text): features.add('chinese_' + label)
        if any(ord(char) > 0xffff for char in text): features.add('emoji_' + label)
        if any(ord(char) < 32 for char in text): features.add('control_' + label)
    return {'signal_features': sorted(features), 'signal_field_counts': sorted({len(event['fields']) for event in signals})}


@pytest.fixture
def logic_coverage(monkeypatch):
    """Observe completed hook calls, including short-circuiting and no-op actions."""
    seen = {'logic_conditions': set(), 'logic_actions': set()}
    accepts, execute = logic.accepts, logic.execute

    def observed_accepts(sim, row, actor):
        result = accepts(sim, row, actor)
        seen['logic_conditions'].add(row['type'])
        return result

    def observed_execute(sim, row, actor, rule_id):
        execute(sim, row, actor, rule_id)
        seen['logic_actions'].add(row['type'])

    monkeypatch.setattr(logic, 'accepts', observed_accepts)
    monkeypatch.setattr(logic, 'execute', observed_execute)
    return lambda: {field: sorted(kinds) for field, kinds in seen.items()}


@pytest.fixture(scope='session')
def godot():
    candidate = os.environ.get('SIM_FRONT_GODOT') or shutil.which('godot')
    if not candidate and Path('/Applications/Godot.app/Contents/MacOS/Godot').is_file():
        candidate = '/Applications/Godot.app/Contents/MacOS/Godot'
    if not candidate or not os.access(candidate, os.X_OK):
        if os.environ.get('PYSIM_REQUIRE_GODOT') == '1':
            pytest.fail('Godot is required by tools/verify.sh; set SIM_FRONT_GODOT')
        pytest.skip('Godot unavailable; set SIM_FRONT_GODOT to run parity')
    artifacts = ROOT / '.godot/pysim-parity'
    artifacts.mkdir(parents=True, exist_ok=True)
    try:
        result = subprocess.run([candidate, '--headless', '--editor', '--import', '--quit', '--path', str(ROOT)], capture_output=True, text=True, timeout=120)
    except (OSError, subprocess.TimeoutExpired) as issue:
        pytest.fail(f'Godot resource import failed: {issue}')
    output = result.stdout + result.stderr
    (artifacts / 'import.log').write_text(output)
    if result.returncode != 0 or 'SCRIPT ERROR:' in output or 'ERROR:' in output:
        pytest.fail(f'Godot resource import failed (exit {result.returncode}):\n{output}')
    return candidate


def faction_coverage(scene, messages):
    receivers = {node['id']: node['properties']['controller'] for node in scene['nodes']
                 if node['type'] == 'character' and node['properties'].get('faction_sharing')}
    observed, remote_enemies, observations = set(), 0, 0
    for message in messages:
        for agent in message.get('agents', []):
            id, observation = agent['character'], agent['observation']
            assert ('faction' in observation) == (id in receivers)
            if id not in receivers:
                continue
            observed.add(id)
            observations += 1
            seen = {row['id'] for row in observation['seen']['characters']}
            remote_enemies += sum(row['id'] not in seen and row['faction'] != observation['self']['faction']
                                  for row in observation['faction']['characters'])
    assert observed == receivers.keys()
    return {'faction_controllers': sorted({receivers[id] for id in observed}),
            'faction_observations': observations, 'faction_remote_enemies': remote_enemies}


def summarize_faction(rows, cases):
    summary = {
        'faction_sessions': sum(row.get('faction_observations', 0) > 0 for row in rows),
        'faction_controllers': sorted({kind for row in rows for kind in row.get('faction_controllers', [])}),
        'faction_observations': sum(row.get('faction_observations', 0) for row in rows),
        'faction_remote_enemies': sum(row.get('faction_remote_enemies', 0) for row in rows),
    }
    if cases is not None:
        expected = sum(case['scenario'] == 'random' and case['seed'] % 4 == 2 for case in cases)
        assert summary['faction_sessions'] == expected
        assert summary['faction_controllers'] == ['behaviorTree', 'formatInput']
        assert summary['faction_remote_enemies'] > 0
    return summary


@pytest.fixture(scope='session')
def generated(godot):
    artifacts = ROOT / '.godot/pysim-parity'
    artifacts.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix='generated-', dir=artifacts) as directory:
        result = subprocess.run([godot, '--headless', '--no-header', '--path', str(ROOT), '-s', 'res://tests/pysim_parity/generate.gd', '--', directory, str(PARITY_COUNT)], capture_output=True, text=True, timeout=120)
        assert result.returncode == 0, result.stdout + result.stderr
        assert 'SCRIPT ERROR' not in result.stderr and 'ERROR:' not in result.stderr, result.stderr
        folder = Path(directory)
        cases = json.loads((folder / 'cases.json').read_text())
        assert len(cases) == PARITY_COUNT + 9 + len(PHASE_TWO_FIXED) + len(LOGIC_FIXED) + len(REDBLUE_FIXED)
        assert {c['scenario'] for c in cases if c['phase'] == 4} == set(REDBLUE_FIXED)
        assert {c['scenario'] for c in cases if c['phase'] == 2 and c['scenario'] != 'random'} == set(PHASE_TWO_FIXED)
        from protocol_contract import COVERAGE
        key_door = json.loads((folder / 'key-door-case.json').read_text())
        COVERAGE.expect_cases(cases, key_door, PANEL_RANDOM_CASES)
        yield folder, cases
        result_folder = artifacts / 'results' / folder.name
        rows = [json.loads(p.read_text()) for p in result_folder.glob('case-*.json')]
        ordinary = [case for case in cases if case['phase'] != 4]
        if rows:
            result = {'random_sessions': sum(row['scenario'] == 'random' for row in rows), 'fixed_sessions': sum(row['scenario'] != 'random' for row in rows), 'server_messages': sum(row['messages'] for row in rows), 'episodes': sum(row['episodes'] for row in rows), 'matched': all(row['matched'] for row in rows)}
            for key in ('errors', 'event_kinds', 'actions', 'action_failures', 'levels', 'quotas', 'controllers'):
                result[key] = sorted({item for row in rows for item in row[key]})
            for key in ('logic_causes', 'logic_conditions', 'logic_actions', 'signal_features', 'signal_field_counts'):
                result[key] = sorted({item for row in rows for item in row[key]})
            result['close_outcomes'] = sorted({item for row in rows for item in row.get('close_outcomes', [])})
            result['fractional_sessions'] = sum(row['fractional_time'] for row in rows)
            random_rows = [row for row in rows if row['scenario'] == 'random']
            result['random_rules'] = dict(sorted(Counter(row['rule'] for row in random_rows).items()))
            result['random_behavior_sessions'] = sum(row['behavior_actors'] > 0 for row in random_rows)
            result['random_behavior_actors'] = sum(row['behavior_actors'] for row in random_rows)
            result['wander_sessions'] = sum(row.get('wander_actors', 0) > 0 for row in rows)
            result['wander_moves'] = sum(row.get('wander_moves', 0) for row in rows)
            result['seeded_controls'] = sorted({item for row in rows for item in row.get('seeded_controls', [])})
            result['seed_errors'] = sum(row.get('seed_errors', 0) for row in rows)
            result['behavior_attacks'] = sum(row.get('behavior_attacks', 0) for row in rows)
            for key in ('behavior_levels', 'route_modes', 'templates', 'tree_kinds'):
                result[key] = sorted({item for row in rows for item in row.get(key, [])})
            result['random_geometry_counts'] = {kind: sorted({row['geometry'][kind] for row in random_rows}) for kind in ('character', 'camera', 'object', 'terrain', 'jump')}
            result['distinct_random_actor_layouts'] = len({json.dumps(row['actor_positions']) for row in random_rows})
            result['complete'] = {row['seed'] for row in rows} == {case['seed'] for case in ordinary}
            result.update(summarize_faction(rows, ordinary if result['complete'] else None))
            (result_folder / 'summary.json').write_text(json.dumps(result, ensure_ascii=False, indent=2) + '\n')
            if result['complete']:
                assert_logic_coverage(result)
                assert result['signal_features'] == ['chinese_keys', 'chinese_values', 'control_keys', 'control_values', 'emoji_keys', 'emoji_values', 'empty_fields', 'multi_target_rule', 'multiple_channels', 'multiple_fields']
                assert {0, 2, 3} <= set(result['signal_field_counts'])
                assert result['close_outcomes'] == ['blocked', 'success', 'unchanged']
                assert min(result['random_rules'].values()) >= PARITY_COUNT // 3
                assert set(result['random_rules']) == {'none', 'capture', 'fps'}
                assert result['random_behavior_sessions'] == PARITY_COUNT
                assert result['behavior_attacks'] > 0
                assert result['behavior_levels'] == ['global', 'local', 'map']
                assert result['route_modes'] == ['loop', 'pingpong']
                assert len(result['templates']) == 6 and len(result['tree_kinds']) == 18
                assert result['wander_sessions'] == sum(case['seed'] % 4 == 1 for case in cases if case['scenario'] == 'random')
                assert result['wander_moves'] > 0 and result['seeded_controls'] == ['reset', 'start']
                assert result['seed_errors'] == 2 * result['wander_sessions']
                assert all(len(counts) > 1 for counts in result['random_geometry_counts'].values())
                assert result['distinct_random_actor_layouts'] == PARITY_COUNT
                (artifacts / 'summary.json').write_text(json.dumps({**result, 'results': str(result_folder)}, ensure_ascii=False, indent=2) + '\n')


@pytest.fixture(scope='session', autouse=True)
def protocol_schema_coverage(request):
    from protocol_contract import COVERAGE
    required = os.environ.get('PYSIM_REQUIRE_GODOT') == '1'
    if required:
        request.getfixturevalue('generated')
    yield
    COVERAGE.assert_complete(required)
