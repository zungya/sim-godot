"""Transport optimizations preserve canonical bytes and the panel's old presentation/search."""
import json
import os
import shutil
import subprocess
import pytest
from pysim import Session, load_scene
from pysim.json_text import dumps
from pysim.protocol import encode
from pysim.gateway.recording import Journal, parse_message, replay
from conftest import ROOT


@pytest.mark.parametrize('value,expected', [
    (None, 'null'), ([], '[]'), ({}, '{}'), ((True, False, None), '[true,false,null]'),
    ([-(1 << 63), (1 << 63) - 1], '[-9223372036854775808,9223372036854775807]'),
    ([1.0, -0.0, 1e-5, 1e15, 34835025949727.938], '[1.0,0.0,1e-05,1e+15,34835025949727.937]'),
    ({'1e-05': '34835025949727.938 -0.0 1e15', 'v': 1e-5}, '{"1e-05":"34835025949727.938 -0.0 1e15","v":1e-05}'),
    ({'escaped\\"[1.0]': {'中😀': '\v\x00\b\f\n\r\t'}}, '{"escaped\\\\\\"[1.0]":{"中😀":"\\u000b\\u0000\\b\\f\\n\\r\\t"}}'),
])
def test_canonical_encoder_vectors(value, expected):
    assert dumps(value) == expected


@pytest.mark.parametrize('value', [
    -(1 << 63) - 1, 1 << 63, {'nested': [1 << 63]}, {'nested': {'key': '\udfff'}},
    {'\ud800': 1}, ['\ud83d\ude00'], {True: 1}, {None: 1}, [b'bytes'],
])
def test_fast_encoder_keeps_rejections(value):
    with pytest.raises((TypeError, ValueError)):
        dumps(value)


def test_numeric_subclasses_still_rejected():
    class Integer(int): pass
    class Float(float): pass
    for value in (Integer(1), Float(1.5), {'nested': Integer(2)}):
        with pytest.raises(TypeError): dumps(value)


def test_float_and_controls_in_real_hello():
    hello = Session(load_scene(ROOT / 'pysim/examples/key_door.simscene.json')).hello()
    hello['scene']['grid']['cell_m'] = 34835025949727.938
    hello['scene']['name'] = '中😀\v / 34835025949727.938'
    standard = json.dumps(hello, ensure_ascii=False, separators=(',', ':')) + '\n'
    expected = standard.replace('"cell_m":34835025949727.938', '"cell_m":34835025949727.937')
    assert encode(hello) == expected and encode(hello).endswith('\n')


def test_projection_is_compact_without_pretty_calls_and_replay_keeps_raw(tmp_path, monkeypatch):
    from pysim.gateway import recording
    original = recording.json.dumps
    def compact_only(value, **kwargs):
        assert kwargs.get('indent') is None
        return original(value, **kwargs)
    monkeypatch.setattr(recording.json, 'dumps', compact_only)
    raw = b' {"type":"request", "episode":1,"time":0,"agents":[],"x":[1.0,9223372036854775807,{},[]]}\r\n'
    journal = Journal(tmp_path / 'record.jsonl')
    try:
        journal.line('s', 'kernel', 'unforwarded', raw, parse_message(raw))
        journal.flush()
        snapshot = journal.snapshot()
        row, = snapshot['records']
        assert row['view']['json'] == original(json.loads(raw), ensure_ascii=False, separators=(',', ':'))
        assert '\n' not in row['view']['json']
        assert 'search' not in row['view']
        from base64 import b64decode
        assert b64decode(row['raw_b64']) == raw
        exported = journal.export()
        assert replay(exported)['records'] == snapshot['records']
        assert journal.export() == exported
    finally:
        journal.close()


def test_browser_formatter_and_search_equal_previous_python_view():
    node = os.environ.get('SIM_FRONT_NODE') or shutil.which('node')
    if node is None or not os.access(node, os.X_OK):
        reason = 'Node.js is needed for browser verification; set SIM_FRONT_NODE to its full path'
        if os.environ.get('PYSIM_REQUIRE_NODE') == '1': pytest.fail(reason)
        pytest.skip(reason)
    source = ROOT / 'pysim/src/pysim/gateway/static/json_view.js'
    values = [None, 1.0, -0.0, True, '中😀\v\n', {}, [], [1, {}, [], [True, 'a\\"b']],
              {'9': 1e15, '2': 9223372036854775807, '1': {'decimal': 34835025949727.938, 'text': 'a :  b,\nΣΟΣ'}},
              {'nested': [{'key': [1, 2, 3]}, {'slash': '\\"[{}]:,'}]}]
    records = []
    for value in values:
        compact = json.dumps(value, ensure_ascii=False, separators=(',', ':'))
        pretty = json.dumps(value, ensure_ascii=False, indent=2)
        row = {'session': '会话', 'view': {'summary': '摘要', 'json': compact, 'type': 'json', 'origin': '仿真 → 面板', 'status': '已转发'}}
        records.append({'row': row, 'pretty': pretty})
    records.append({'row': {'session': 's', 'view': {'summary': '无法解析', 'json': '{ bad\nline', 'type': 'unparseable', 'origin': '仿真', 'status': ''}}, 'pretty': '{ bad\nline'})
    script = r'''
const fs = require('fs'), vm = require('vm'), assert = require('assert');
const context = vm.createContext({});
vm.runInContext(fs.readFileSync(process.argv[1], 'utf8'), context);
const records = JSON.parse(fs.readFileSync(0, 'utf8'));
for (const {row, pretty} of records) {
  context.row = row; context.pretty = pretty;
  if (row.view.type !== 'unparseable') assert.strictEqual(vm.runInContext('JsonView.format(row.view.json)', context), pretty);
  const search = [row.view.summary, pretty, row.view.origin, row.view.status, row.session].join(' ').toLocaleLowerCase();
  const queries = ['', 'missing', '9223372036854775807', '"nested": [', '1.0', '[1,2,3]', '\n  "9": 1000000000000000.0', 'ΣΟΣ', ...Array.from(search).map((_, i) => search.slice(i, i + 12))];
  for (const query of queries) {
    context.query = query.toLocaleLowerCase();
    assert.strictEqual(vm.runInContext('JsonView.matches(row, query)', context), search.includes(context.query), JSON.stringify({query, row}));
    assert.strictEqual(vm.runInContext('JsonView.matches(row, query)', context), search.includes(context.query));
  }
}
console.log('format, numeric spelling, key order, Unicode, all substring boundaries and cached search matched');
'''
    result = subprocess.run([node, '-e', script, str(source)], input=json.dumps(records), capture_output=True, text=True, timeout=15)
    assert result.returncode == 0, result.stdout + result.stderr
    assert 'all substring boundaries' in result.stdout
