"""Test-only v5 contract checks shared by real transport parity and documentation tests."""
from collections import Counter, defaultdict
from functools import lru_cache
import json
import os
import re
from pathlib import Path
from time import perf_counter
from jsonschema import Draft202012Validator
import jsonschema_rs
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


def documented_values():
    """Read every marked JSON/JSONC value and complete inline v5 message once."""
    for path in [ROOT / 'docs/sim_protocol.md', *[
        ROOT / f'docs/instruction/formatinput-interface.{lang}.md' for lang in ('zh', 'en')
    ]]:
        text = path.read_text()
        for block in re.finditer(r'```(jsonc?)\n(.*?)```', text, re.S):
            marker = re.search(
                r'<!-- protocol-schema: ([A-Za-z]+) -->\s*(?:<!-- protocol-example -->\s*)?$',
                text[:block.start()],
            )
            assert marker is not None, (path, text.count('\n', 0, block.start()) + 1)
            definition = None if marker[1] == 'message' else marker[1]
            body = block[2]
            if block[1] == 'jsonc':
                body = re.sub(r'"(?:\\.|[^"\\])*"|//[^\n]*',
                              lambda match: '' if match[0].startswith('//') else match[0], body)
            while body.strip():
                value, end = json.JSONDecoder().raw_decode(body.lstrip())
                yield definition, value
                body = body.lstrip()[end:]
        for literal in re.findall(r'(?<!`)`([^`\n]+)`(?!`)', text):
            if not literal.startswith('{'):
                continue
            value = json.loads(literal)
            if (isinstance(value, dict) and value.get('type')
                    in schema()['$defs']['clientType']['enum'] + schema()['$defs']['serverType']['enum']):
                yield None, value


@lru_cache
def validator_for(path, definition):
    document = schema_at(path)
    return Draft202012Validator(definition_schema(document, definition))


def definition_schema(document, definition):
    if definition is None:
        return document
    return {'$schema': document['$schema'], '$ref': '#/$defs/' + definition, '$defs': document['$defs']}


@lru_cache
def fast_validator_for(path, definition):
    return jsonschema_rs.Draft202012Validator(definition_schema(schema_at(path), definition))


def validate(value, definition):
    validator_for(schema_path(), definition).validate(value)


def validate_stream(value, definition):
    started = perf_counter()
    validator = fast_validator_for(schema_path(), definition)
    if os.environ.get('PYSIM_SCHEMA_DIFFERENTIAL') == '1':
        reference = validator_for(schema_path(), definition).is_valid(value)
        assert validator.is_valid(value) == reference, (definition, value)
        COVERAGE.differential[definition] += 1
    validator.validate(value)
    COVERAGE.validation_seconds += perf_counter() - started


def panel_cases(cases, random_count):
    return ([case for case in cases if case['scenario'] == 'random'][:random_count]
            + [case for case in cases if case['scenario'] != 'random'])


class Coverage:
    def __init__(self):
        self.enums = defaultdict(set)
        self.messages = Counter()
        self.cases = defaultdict(set)
        self.expected = {}
        self.differential = Counter()
        self.validation_seconds = 0.0

    def add(self, name, value):
        self.enums[name].add(value)

    def expect_cases(self, cases, key_door, panel_random_count):
        self.expected = {'internal': {case['seed'] for case in [*cases, key_door]}}
        for source in ('godot', 'python'):
            self.expected['panel-' + source] = {case['seed'] for case in panel_cases(cases, panel_random_count)}

    def assert_complete(self, required, output=None):
        missing = {route: sorted(ids - self.cases[route]) for route, ids in self.expected.items()}
        unexpected = {route: sorted(self.cases[route] - ids) for route, ids in self.expected.items()}
        complete = bool(self.expected) and not any(missing.values()) and not any(unexpected.values())
        report = {'complete': complete, 'messages': dict(self.messages),
                  'cases': {route: len(ids) for route, ids in self.cases.items()},
                  'expected_cases': {route: len(ids) for route, ids in self.expected.items()},
                  'missing_cases': missing, 'unexpected_cases': unexpected,
                  'differential_messages': dict(self.differential),
                  'stream_validation_seconds': self.validation_seconds,
                  'enums': {key: sorted(values) for key, values in self.enums.items()}}
        if output is None:
            output = ROOT / '.godot/protocol-schema/coverage.json'
        output.parent.mkdir(parents=True, exist_ok=True)
        output.write_text(json.dumps(report, ensure_ascii=False, indent=2) + '\n')
        if required:
            assert complete, f'Protocol schema coverage incomplete: missing={missing}, unexpected={unexpected}, manifest_loaded={bool(self.expected)}'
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
        validate_stream(message, 'serverMessage')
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
        validate_stream(message, 'clientMessage')
        COVERAGE.messages[self.route + ':accepted_client'] += 1
        COVERAGE.add('clientType', message['type'])
