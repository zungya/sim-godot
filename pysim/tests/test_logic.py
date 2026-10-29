"""Rule boundaries, ordering oracles and real protocol-v5 CLI parity."""
from copy import deepcopy
import json
import pytest
from conftest import LOGIC_FIXED, ROOT, assert_logic_coverage, signal_coverage
from test_scene import node, reject
from test_parity import Peer
from pysim import Scene, Session
from pysim.logic import IMPLEMENTED_TYPES
from pysim.scene import SCHEMA
from test_scene import scene


def test_implemented_logic_categories_match_schema():
    assert IMPLEMENTED_TYPES.keys() == SCHEMA['logic'].keys(), 'pysim 需要更新：规则类别与 schema 不一致'


@pytest.mark.parametrize('category', SCHEMA['logic'])
def test_implemented_logic_types_match_schema(category):
    expected = {row['type'] for row in SCHEMA['logic'][category]}
    implemented = IMPLEMENTED_TYPES[category]
    assert implemented == expected, f'pysim 需要更新：logic.{category} missing={sorted(expected - implemented)}, unknown={sorted(implemented - expected)}'


@pytest.mark.parametrize('category', SCHEMA['logic'])
def test_schema_only_logic_type_is_rejected(scene, monkeypatch, category):
    future = {'type': 'future_rule_type', 'label': '未来类型', 'parameters': []}
    monkeypatch.setitem(SCHEMA['logic'], category, [*SCHEMA['logic'][category], future])
    scene['nodes'].append(node('rule', 'rule_1', **{category: [{'type': future['type']}]}))
    reject(scene, 'UPDATE_REQUIRED', f'nodes[1].properties.{category}[0].type')


@pytest.mark.parametrize('category', SCHEMA['logic'])
def test_runtime_coverage_requirements_follow_schema(monkeypatch, category):
    result = {field: [row['type'] for row in SCHEMA['logic'][kind]] for kind, field in
              [('when', 'logic_causes'), ('conditions', 'logic_conditions'), ('actions', 'logic_actions')]}
    assert_logic_coverage(result)
    monkeypatch.setitem(SCHEMA['logic'], category, [*SCHEMA['logic'][category], {'type': 'future_rule_type'}])
    with pytest.raises(AssertionError, match=rf'{category}.*missing=.*future_rule_type'):
        assert_logic_coverage(result)


def test_coverage_records_execution_instead_of_rule_presence(scene, logic_coverage):
    scene['nodes'] += [node('object', position=[1, 0]), node('terrain', 'gate', kind='wall_preset'), node('signalFormatOut')]
    idle = node('rule', 'idle', name='idle', conditions=[{'type': 'actor_faction', 'faction': 'red'}],
                actions=[{'type': 'open', 'terrain': 'gate'}])
    blocked = node('rule', 'blocked', name='blocked', when=[{'type': 'every', 'ticks': 1}],
                   conditions=[{'type': 'actor_is', 'character': 'character'}, {'type': 'actor_carries', 'object': 'object'}],
                   actions=[{'type': 'close', 'terrain': 'gate'}])
    running = node('rule', 'running', name='running', when=[{'type': 'every', 'ticks': 1}],
                   actions=[{'type': 'signal', 'target': 'signalFormatOut', 'payload': {'fields': []}}])
    scene['nodes'] += [idle, blocked, running]
    session = Session(Scene(scene))
    session.start(True)
    session.actions({'character': 'wait'})
    assert logic_coverage() == {'logic_conditions': ['actor_is'], 'logic_actions': ['signal']}


@pytest.mark.parametrize('category,row,code,tail', [
    ('when', {'type': 'future'}, 'UPDATE_REQUIRED', 'type'),
    ('when', {'type': 'open', 'terrain': 'gate'}, 'UPDATE_REQUIRED', 'type'),
    ('when', {'type': 'picked_up', 'object': ''}, 'REQUIRED_REFERENCE', 'object'),
    ('when', {'type': 'destroyed', 'target': 'character'}, 'NODE_REFERENCE', 'target'),
    ('when', {'type': 'enemy_enter', 'detector': 'character'}, 'NODE_REFERENCE', 'detector'),
    ('when', {'type': 'every', 'ticks': 0}, 'PROPERTY_RANGE', 'ticks'),
    ('when', {'type': 'every', 'ticks': 2147483648}, 'PROPERTY_RANGE', 'ticks'),
    ('when', {'type': 'every', 'ticks': 1.0}, 'PROPERTY_TYPE', 'ticks'),
    ('when', {'type': 'every', 'ticks': True}, 'PROPERTY_TYPE', 'ticks'),
    ('when', {'type': 'every', 'ticks': 1, 'future': 0}, 'UPDATE_REQUIRED', 'future'),
    ('conditions', {'type': 'actor_faction', 'faction': 'unknown'}, 'PROPERTY_RANGE', 'faction'),
    ('conditions', {'type': 'actor_is', 'character': ''}, 'REQUIRED_REFERENCE', 'character'),
    ('conditions', {'type': 'actor_carries', 'object': 'character'}, 'NODE_REFERENCE', 'object'),
    ('actions', {'type': 'open', 'terrain': 'character'}, 'NODE_REFERENCE', 'terrain'),
    ('actions', {'type': 'signal', 'target': '', 'payload': {}}, 'REQUIRED_REFERENCE', 'target'),
    ('actions', {'type': 'signal', 'target': 'character', 'payload': {}}, 'NODE_REFERENCE', 'target'),
])
def test_rule_boundaries(scene, category, row, code, tail):
    scene['nodes'].append(node('rule', 'rule_1', **{category: [row]}))
    reject(scene, code, f'nodes[1].properties.{category}[0].{tail}')


@pytest.mark.parametrize('payload,code,tail', [
    ({'fields': [{'key': 'x', 'value': 1}]}, 'PROPERTY_TYPE', 'fields[0].value'),
    ({'fields': [{'key': 'x', 'value': ''}, {'key': 'x', 'value': ''}]}, 'PROPERTY_RANGE', 'fields[1].key'),
    ({'fields': [{'key': ' x', 'value': ''}]}, 'PROPERTY_RANGE', 'fields[0].key'),
    ({'fields': [], 'future': 1}, 'UPDATE_REQUIRED', 'future'),
    ({}, 'MISSING_PROPERTY', 'fields'),
])
def test_custom_signal_payload(scene, payload, code, tail):
    scene['nodes'] += [node('signalFormatOut'), node('rule', 'rule_1', actions=[{'type': 'signal', 'target': 'signalFormatOut', 'payload': payload}])]
    reject(scene, code, f'nodes[2].properties.actions[0].payload.{tail}')


def test_optional_elimination_and_loaded_reference(scene):
    scene['nodes'] += [node('rule', 'rule_1', when=[{'type': 'eliminated', 'character': ''}], max_runs=2147483647)]
    assert Scene(scene)
    scene['nodes'].append(node('terrain', 'gate'))
    scene['nodes'][1]['properties']['actions'] = [{'type': 'close', 'terrain': 'gate'}]
    reject(scene, 'NODE_REFERENCE', 'nodes[1].properties.actions[0].terrain')


def _assert_trace(scenario, messages):
    events = [e for m in messages for e in m.get('world', {}).get('events', [])]
    of = lambda kind: [e for e in events if e['kind'] == kind]
    for event in events:
        if event['kind'] == 'rule': assert list(event) == ['time', 'kind', 'actor', 'source', 'cause']
        elif event['kind'] == 'signal': assert list(event) == ['time', 'kind', 'actor', 'source', 'rule', 'name', 'fields']
        elif event['kind'] == 'open': assert list(event) == ['time', 'kind', 'actor', 'source', 'rule']
        elif event['kind'] == 'close': assert list(event) == ['time', 'kind', 'actor', 'source', 'rule', 'success', *([] if event['success'] else ['by'])]
        elif event['kind'].startswith('area_'): assert list(event) == ['time', 'kind', 'actor', 'source']
    if scenario == 'logic_pick':
        assert [e['kind'] for e in events[:7]] == ['action', 'rule', 'signal', 'open', 'signal', 'rule', 'signal']
        assert [e['fields'][0]['value'] for e in of('signal') if e['fields'][0]['key'] == 'text'] == ['第一条', '第二条']
        assert len(of('rule')) == 2 and of('signal')[1]['name'] == '任务😀\x01'
        assert of('signal')[1]['fields'] == [{'key': '阵营😀\x01', 'value': '红方😀\x0b'}, {'key': 'empty', 'value': ''}]
    elif scenario == 'signal_fields':
        signals = of('signal')
        assert len(signals) == 6 and len({e['source'] for e in signals}) == 3
        assert [len(e['fields']) for e in signals] == [2, 0, 3, 2, 0, 3]
        assert all(e['rule'] == 'rule_1' for e in signals)
        assert signals[0]['name'] == '任务😀\x01'
        assert signals[0]['fields'] == [{'key': '阵营😀\x01', 'value': '红方😀\x0b'}, {'key': 'empty', 'value': ''}]
        assert signals[1]['name'] == '无字段😀' and signals[1]['fields'] == []
        assert signals[2]['name'] == '得分😀' and signals[2]['fields'] == [{'key': 'team', 'value': 'blue'}, {'key': 'points', 'value': '10'}, {'key': 'note', 'value': '中文😀\x07'}]
    elif scenario == 'logic_destroy':
        assert len(of('rule')) == len(of('signal')) == 4
        assert [e['target'] for e in of('action') if e['action'] == 'destroy'] == ['camera', 'object', 'terrain', 'terrain']
    elif scenario == 'logic_detection':
        assert (events[0]['kind'], events[0]['actor'], events[0]['source']) == ('enter', 'character_3', 'camera')
        assert len(of('area_enter')) == len(of('area_exit')) == 3
        assert [e['actor'] for e in of('area_enter')] == ['character_3', 'character_2', 'character']
        assert all(events[i+1]['kind'] == 'rule' and events[i+2]['kind'] == 'signal' for i, e in enumerate(events) if e['kind'] in ('enter', 'exit', 'area_enter', 'area_exit'))
    elif scenario == 'logic_close':
        assert of('close') == [{'time': 120, 'kind': 'close', 'actor': '', 'source': 'terrain', 'rule': 'rule_2', 'success': False, 'by': 'character'},
                               {'time': 240, 'kind': 'close', 'actor': '', 'source': 'terrain', 'rule': 'rule_2', 'success': True}]
        assert [bool(m['world']['state']['terrain']['open']) for m in messages] == [False, True, True, True, False, False, False]
    elif scenario in ('logic_fps', 'logic_capture'):
        for i, e in enumerate(events):
            if e['kind'] == 'eliminated':
                assert [x['kind'] for x in events[i:i+6]] == ['eliminated', 'rule', 'signal', 'rule', 'signal', 'drop']
                assert all(x['actor'] == e['actor'] for x in events[i:i+6])
        assert len(of('eliminated')) == len(of('area_exit')) == (2 if scenario == 'logic_fps' else 1)
        last_drop = max(i for i, e in enumerate(events) if e['kind'] == 'drop')
        assert all(i > last_drop for i, e in enumerate(events) if e['kind'] == 'area_exit')
    elif scenario == 'logic_every':
        assert [(e['time'], e['source']) for e in of('rule')] == [(120, 'rule_1'), (120, 'rule_2'), (180, 'rule_1'), (240, 'rule_1'), (240, 'rule_2'), (360, 'rule_2'), (480, 'rule_2')]
        assert all(e['actor'] == '' for e in of('rule'))
    elif scenario == 'logic_nochange':
        assert not of('open') and not of('close') and len(of('rule')) == 8
    for message in messages:
        for agent in message.get('agents', []):
            assert all(e['kind'] in ('action', 'enter', 'exit') for e in agent['observation']['events'])
    return events


@pytest.mark.parametrize('scenario', LOGIC_FIXED)
def test_logic_cli_parity(godot, generated, scenario, logic_coverage):
    folder, cases = generated
    case = next(c for c in cases if c['scenario'] == scenario)
    peer = Peer(godot, case)
    all_messages = []
    try:
        initial = peer.send({'type': 'start', 'world_state': True})[0]
        for episode in range(2):
            request, messages = initial, [initial]
            for forced in case['trace']:
                choices = {a['character']: forced.get(a['character'], 'wait') for a in request['agents']}
                request = peer.send({'type': 'actions', 'actions': choices})[0]
                messages.append(request)
            _assert_trace(scenario, messages)
            all_messages.extend(messages)
            if episode == 0:
                reset = peer.send({'type': 'reset'})[0]
                assert {**reset, 'episode': 1} == initial
                initial = reset
        peer.send({'type': 'close'})
        events = [e for m in all_messages for e in m['world']['events']]
        metrics = {'seed': case['seed'], 'scenario': scenario, 'messages': sum('server_godot' in row for row in peer.records),
                   'episodes': 2, 'matched': True, 'errors': [], 'event_kinds': sorted({e['kind'] for e in events}),
                   'actions': sorted({e['action'] for e in events if e['kind'] == 'action'}), 'action_failures': [],
                   'levels': ['global'], 'quotas': [1], 'controllers': ['formatInput'], 'fractional_time': False,
                   'logic_causes': sorted({e['cause'] for e in events if e['kind'] == 'rule'}),
                   'close_outcomes': ['unchanged'] if scenario == 'logic_nochange' else sorted({'success' if e['success'] else 'blocked' for e in events if e['kind'] == 'close'})}
        target = ROOT / '.godot/pysim-parity/results' / folder.name
        target.mkdir(parents=True, exist_ok=True)
        metrics.update(logic_coverage())
        transcript = [json.loads(row['server_godot']) for row in peer.records if 'server_godot' in row]
        metrics.update(signal_coverage(transcript))
        (target / f"case-{case['seed']}.json").write_text(json.dumps(metrics))
        assert not peer.stderr_path.read_text()
    finally:
        peer.close()
