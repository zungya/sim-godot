"""Instance-declared signal fields: structural rejection and exact runtime output."""
from copy import deepcopy
import pytest
from pysim import Scene, Session, EXPORT_VERSION, PROTOCOL_VERSION
from pysim.scene import SCHEMA
from test_scene import node, reject, scene


@pytest.fixture
def signals(scene):
    scene['nodes'] += [
        node('signalFormatOut', name='目标😀', fields=[{'key': 'team', 'value': 'red'}, {'key': 'points', 'value': '0'}]),
        node('rule', 'rule_1', when=[{'type': 'every', 'ticks': 1}], actions=[{'type': 'signal', 'target': 'signalFormatOut', 'payload': {'fields': [{'key': 'team', 'value': 'blue'}, {'key': 'points', 'value': '10'}]}}]),
    ]
    return scene


@pytest.mark.parametrize('payload,code,tail', [
    ({}, 'MISSING_PROPERTY', 'fields'),
    ({'fields': [], 'extra': 1}, 'UPDATE_REQUIRED', 'extra'),
    ({'fields': {}}, 'PROPERTY_TYPE', 'fields'),
    ({'fields': []}, 'SIGNAL_FIELDS', 'fields[0].key'),
    ({'fields': [{'key': 'team', 'value': ''}]}, 'SIGNAL_FIELDS', 'fields[1].key'),
    ({'fields': [{'key': 'team', 'value': ''}, {'key': 'points', 'value': ''}, {'key': 'extra', 'value': ''}]}, 'SIGNAL_FIELDS', 'fields[2].key'),
    ({'fields': [{'key': 'points', 'value': ''}, {'key': 'team', 'value': ''}]}, 'SIGNAL_FIELDS', 'fields[0].key'),
    ({'fields': [{'key': 'wrong', 'value': ''}, {'key': 'points', 'value': ''}]}, 'SIGNAL_FIELDS', 'fields[0].key'),
    ({'fields': [{'key': 'team', 'value': 'a\nb'}, {'key': 'points', 'value': ''}]}, 'PROPERTY_RANGE', 'fields[0].value'),
    ({'fields': [{'key': 'team', 'value': 1}, {'key': 'points', 'value': ''}]}, 'PROPERTY_TYPE', 'fields[0].value'),
    ({'fields': [{'key': 'team', 'value': ''}, {'key': 'team', 'value': ''}]}, 'PROPERTY_RANGE', 'fields[1].key'),
])
def test_instance_field_mismatches(signals, payload, code, tail):
    signals['nodes'][2]['properties']['actions'][0]['payload'] = payload
    reject(signals, code, 'nodes[2].properties.actions[0].payload.' + tail)


def test_changed_channel_rejects_unchanged_actions(signals):
    signals['nodes'][1]['properties']['fields'][1]['key'] = 'score'
    reject(signals, 'SIGNAL_FIELDS', 'nodes[2].properties.actions[0].payload.fields[1].key')


@pytest.mark.parametrize('fields,code,tail', [
    ([{'key': 'duplicate', 'value': ''}, {'key': 'duplicate', 'value': ''}], 'PROPERTY_RANGE', '[1].key'),
    ([{'key': 'a\nb', 'value': ''}], 'PROPERTY_RANGE', '[0].key'),
    ([{'key': ' a', 'value': ''}], 'PROPERTY_RANGE', '[0].key'),
    ([{'key': '😀' * 65, 'value': ''}], 'PROPERTY_RANGE', '[0].key'),
    ([{'key': 'a', 'value': '😀' * 257}], 'PROPERTY_RANGE', '[0].value'),
    ([{'key': 'a', 'value': True}], 'PROPERTY_TYPE', '[0].value'),
    ([{'key': f'f{i}', 'value': ''} for i in range(101)], 'PROPERTY_RANGE', ''),
])
def test_channel_declaration_boundaries(scene, fields, code, tail):
    scene['nodes'].append(node('signalFormatOut', fields=fields))
    reject(scene, code, 'nodes[1].properties.fields' + tail)


def test_schema_declares_instance_keys_and_allows_multiple_channels(scene):
    assert (SCHEMA['node_version'], EXPORT_VERSION, PROTOCOL_VERSION) == (9, 8, 5)
    channel = SCHEMA['types']['signalFormatOut']
    assert channel['signal_payload'][0]['keys_from'] == 'fields'
    assert [s['name'] for s in channel['properties']] == ['name', 'fields']
    assert all(s['sim'] for s in channel['properties'])
    assert channel['properties'][1]['default'] == [] and 'max_count' not in channel
    scene['nodes'] += [node('signalFormatOut', 'a'), node('signalFormatOut', 'b', name='other')]
    assert Scene(scene)


def test_empty_and_unicode_fields_emit_declared_name_and_exact_order(scene):
    keys = ['字段😀\x01', 'ordered', 'empty']
    values = ['中文😀\x07', 'text\x0bvalue', '']
    declarations = [{'key': k, 'value': 'default'} for k in keys]
    fields = [{'key': k, 'value': v} for k, v in zip(keys, values)]
    scene['nodes'] += [node('signalFormatOut', name='通道😀\x01', fields=declarations), node('signalFormatOut', 'empty', name='空通道'), node('rule', 'rule_1', when=[{'type': 'every', 'ticks': 1}], actions=[{'type': 'signal', 'target': 'signalFormatOut', 'payload': {'fields': fields}}, {'type': 'signal', 'target': 'empty', 'payload': {'fields': []}}])]
    baseline = deepcopy(scene)
    loaded = Scene(scene)
    scene['nodes'][1]['properties']['fields'][0]['value'] = 'outside mutation'
    assert loaded.export() == baseline
    peer = Session(loaded)
    peer.start(True)
    result = peer.actions({'character': 'wait'})[0]
    signals = [e for e in result['world']['events'] if e['kind'] == 'signal']
    assert [(e['name'], e['fields']) for e in signals] == [('通道😀\x01', fields), ('空通道', [])]
    assert all(list(e) == ['time', 'kind', 'actor', 'source', 'rule', 'name', 'fields'] for e in signals)
    assert all(e['kind'] in ('action', 'enter', 'exit') for e in result['agents'][0]['observation']['events'])
