"""Test-only v5 contract checks shared by real transport parity and documentation tests."""
from collections import Counter, defaultdict
from functools import lru_cache
import json
import os
from pathlib import Path
from jsonschema import Draft202012Validator
from pysim.protocol import decode_client_line, encode

ROOT = Path(__file__).resolve().parents[2]


def schema_path():
    return Path(os.environ.get('PYSIM_PROTOCOL_SCHEMA', ROOT / 'docs/sim_protocol.schema.json')).resolve()


@lru_cache
def schema_at(path):
    schema = json.loads(path.read_text())
    Draft202012Validator.check_schema(schema)
    return schema


def schema():
    return schema_at(schema_path())


@lru_cache
def validator_for(path, definition):
    document = schema_at(path)
    return Draft202012Validator({'$ref': '#/$defs/' + definition, '$defs': document['$defs']})


def validate(value, definition):
    validator_for(schema_path(), definition).validate(value)


class Coverage:
    def __init__(self):
        self.enums = defaultdict(set)
        self.messages = Counter()
        self.cases = defaultdict(set)

    def add(self, name, value):
        self.enums[name].add(value)

    def assert_complete(self, random_count):
        complete = (len(self.cases['internal']) >= random_count + 36
                    and all(len(self.cases['panel-' + source]) >= 55 for source in ('godot', 'python')))
        report = {'complete': complete, 'messages': dict(self.messages),
                  'cases': {route: len(ids) for route, ids in self.cases.items()},
                  'enums': {key: sorted(values) for key, values in self.enums.items()}}
        output = ROOT / '.godot/protocol-schema'
        output.mkdir(parents=True, exist_ok=True)
        (output / 'coverage.json').write_text(json.dumps(report, ensure_ascii=False, indent=2) + '\n')
        if complete:
            for name in ('serverType', 'clientType', 'worldEventKind', 'ownEventKind', 'errorCode',
                         'actionName', 'actionFailure', 'availabilityReason', 'rejectionReason',
                         'endedReason', 'logicCause', 'eliminationCause', 'observationLevel', 'faction', 'facing'):
                assert self.enums[name] == set(schema()['$defs'][name]['enum']), (name, self.enums[name])


COVERAGE = Coverage()


class Trace:
    def __init__(self, scene, route, case=None):
        self.scene, self.route = scene, route
        self.actors = {node['id']: node['properties'] for node in scene['nodes'] if node['type'] == 'character'}
        if case is not None: COVERAGE.cases[route].add(case)

    def server(self, raw):
        if isinstance(raw, str): raw = raw.encode('utf-8')
        assert raw.endswith(b'\n') and not raw.startswith(b'\xef\xbb\xbf')
        message = json.loads(raw.decode('utf-8'))
        # Canonical re-encoding also checks finite numbers, int64 and duplicate keys/extra whitespace.
        assert encode(message).encode('utf-8') == raw
        validate(message, 'serverMessage')
        COVERAGE.messages[self.route + ':server'] += 1
        COVERAGE.add('serverType', message['type'])
        if message['type'] == 'error':
            COVERAGE.add('errorCode', message['code'])
            if 'reason' in message: COVERAGE.add('rejectionReason', message['reason'])
        if message['type'] == 'ended': COVERAGE.add('endedReason', message['reason'])
        for event in message.get('world', {}).get('events', []):
            COVERAGE.add('worldEventKind', event['kind'])
            if event['kind'] == 'action': self.action(event)
            if event['kind'] == 'rule': COVERAGE.add('logicCause', event['cause'])
            if event['kind'] == 'eliminated': COVERAGE.add('eliminationCause', event['cause'])
        fps = self.scene['rule']['type'] == 'fps'
        for actor in message.get('world', {}).get('state', {}).get('characters', []):
            assert ('health' in actor) == fps
        for agent in message.get('agents', []):
            own = agent['observation']
            level = self.actors[agent['character']]['observation_level']
            COVERAGE.add('observationLevel', level)
            assert ('global' in own) == (level == 'global')
            assert ('health' in own['self']) == fps
            COVERAGE.add('faction', own['self']['faction'])
            COVERAGE.add('facing', own['self']['facing'])
            for action in own['actions']:
                COVERAGE.add('actionName', action['name'])
                if 'reason' in action: COVERAGE.add('availabilityReason', action['reason'])
            if own['self']['last_action']: self.action(own['self']['last_action'])
            for event in own['events']:
                COVERAGE.add('ownEventKind', event['kind'])
                if event['kind'] == 'action': self.action(event)
            for actor in own['seen']['characters'] + own.get('global', {}).get('characters', []):
                assert ('health' in actor) == fps
        return message

    @staticmethod
    def action(value):
        COVERAGE.add('actionName', value['action'])
        if not value['success']: COVERAGE.add('actionFailure', value['reason'])

    def client(self, raw, replies, was_closed=False):
        if was_closed or any(json.loads(line)['type'] == 'error' for line in replies): return
        message, issue = decode_client_line(raw)
        assert issue is None
        validate(message, 'clientMessage')
        COVERAGE.messages[self.route + ':accepted_client'] += 1
        COVERAGE.add('clientType', message['type'])
