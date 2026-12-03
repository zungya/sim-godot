"""Panel language is presentation state; wire lines, recordings and user data stay unchanged."""
import ast
import asyncio
import json
import os
import re
import shutil
import subprocess
import pytest
from pysim.gateway import settings
from pysim.gateway.i18n import CATALOG, explain, render
from pysim.gateway.recording import replay
from test_gateway import Host, RawSim, REQUEST, free_port, _cli, _stop_cli, hosts
from conftest import ROOT


def test_language_precedence_save_and_port_settings_are_independent(tmp_path):
    config = tmp_path / 'gateway.json'
    config.write_text(json.dumps({'external_port': free_port(), 'language': 'zh_CN', 'custom': 7}))
    host = Host(config=config)
    try:
        assert host.gateway.status()['language'] == 'zh_CN'
        assert host.http('/api/language', {'language': 'en'})[1]['language'] == 'en'
        values = json.loads(config.read_text())
        assert values['language'] == 'en' and values['custom'] == 7
        assert 'unregistered setting "custom"' in host.gateway.status()['port_settings']['warnings'][0]
        assert host.http('/api/port', {'port': free_port()})[0] == 200
        assert json.loads(config.read_text())['language'] == 'en'
    finally:
        host.close()
    before = config.read_bytes()
    host = Host(config=config, language='zh_CN')
    try:
        assert host.gateway.status()['language'] == 'zh_CN' and config.read_bytes() == before
    finally:
        host.close()


@pytest.mark.parametrize('value', ['fr', True, None, [], {}])
def test_bad_language_rejected_without_changing_state_or_config(tmp_path, value):
    config = tmp_path / 'gateway.json'
    host = Host(config=config)
    try:
        code, body = host.http('/api/language', {'language': value})
        assert code == 400 and body['code'] == 'LANGUAGE_INVALID'
        assert body['message'] == 'Language must be en or zh_CN.'
        assert render(body['text'], 'zh_CN') == '语言必须为 en 或 zh_CN。'
        assert host.gateway.status()['language'] == 'en' and not config.exists()
        assert host.http('/api/language', {'language': 'en', 'extra': 1})[1]['code'] == 'INPUT_INVALID'
    finally:
        host.close()


def test_language_save_failure_preserves_previous_language_and_file(tmp_path, monkeypatch):
    config = tmp_path / 'gateway.json'
    config.write_text('{"external_port":5578,"language":"en"}')
    host = Host(config=config)
    original = config.read_bytes()
    def fail(*args):
        raise OSError('disk is read-only')
    monkeypatch.setattr(settings, 'save_language', fail)
    try:
        code, body = host.http('/api/language', {'language': 'zh_CN'})
        assert code == 409 and body['code'] == 'LANGUAGE_SAVE'
        assert host.gateway.status()['language'] == 'en' and config.read_bytes() == original
    finally:
        host.close()


def test_language_setting_registered_and_unknown_keys_still_reported(tmp_path):
    path = tmp_path / 'settings.json'
    for language in ['en', 'zh_CN']:
        path.write_text(json.dumps({'language': language, 'other': True}))
        values, warnings = settings.load(path)
        assert values['language'] == language
        assert warnings == ['Ignoring unregistered setting "other".']
    for language in ['fr', True, None, {}, []]:
        path.write_text(json.dumps({'language': language}))
        values, warnings = settings.load(path)
        assert values['language'] == 'en' and warnings == ['language must be en or zh_CN; using English.']


def test_concurrent_language_and_port_changes_preserve_both_settings(tmp_path):
    config = tmp_path / 'gateway.json'
    host = Host(config=config)
    port = free_port()
    async def change():
        await asyncio.gather(host.gateway.set_language('zh_CN'), host.gateway.set_external_port(port))
    try:
        host.call(change())
        assert json.loads(config.read_text()) == {'language': 'zh_CN', 'external_port': port}
        assert host.gateway.status()['language'] == 'zh_CN' and host.gateway.port == port
    finally:
        host.close()


def test_language_changes_never_modify_wire_data_or_recordings(tmp_path):
    host = Host('external', config=tmp_path / 'settings.json')
    sim = RawSim(host)
    try:
        host.wait(lambda state: state['sim'] is not None)
        with host.external() as (sock, stream):
            assert stream.readline() == sim.hello
            host.wait(lambda state: any(row['kind'] == 'hello_sent' for row in host.records()))
            for language in ['zh_CN', 'en']:
                before = host.gateway.journal.export()
                assert host.http('/api/language', {'language': language})[0] == 200
                host.gateway.journal.flush()
                assert host.gateway.journal.export() == before
                raw = b'{"type":"error","code":"EXAMPLE","message":"Language saved."}\n'
                sim.sock.sendall(raw)
                assert stream.readline() == raw
                host.wait(lambda state: True)
            original = host.gateway.journal.export()
            context = replay(original)
            errors = [row for row in context['records'] if row['view']['type'] == 'error']
            assert len(errors) == 2
            for row in errors:
                assert row['view']['summary'] == 'EXAMPLE · Language saved.'
                assert 'text' not in row['view']
            assert host.http('/api/replay', original, 'application/x-ndjson')[1]['replay'] == context
    finally:
        sim.close()
        host.close()


def test_cli_default_saved_language_and_explicit_override(tmp_path):
    config = tmp_path / 'settings.json'
    for saved, argument, expected in [(None, [], 'en'), ('zh_CN', [], 'zh_CN'), ('zh_CN', ['--language', 'en'], 'en')]:
        if saved: config.write_text(json.dumps({'language': saved}))
        process, ready = _cli(config, '--sim-port', str(free_port()), '--listen', str(free_port()), '--panel', str(free_port()), *argument, ready=True)
        try:
            from urllib.request import urlopen
            with urlopen(ready['panel'] + 'api/state') as response:
                assert json.load(response)['status']['language'] == expected
        finally:
            assert not _stop_cli(process)
    code, out, err = _cli(config, '--language', 'fr')
    assert code and not out and 'invalid choice' in err


def test_web_catalog_templates_and_python_javascript_rendering_agree():
    assert all(re.search('[\u4e00-\u9fff]', id) is None for id in CATALOG)
    assert all(re.search(r'\{[A-Za-z_][^{}]*\}', id) is None for id in CATALOG)
    assert all(id.count('%s') == zh.count('%s') for id, zh in CATALOG.items())
    assert 'Append raw JSONL records continuously' not in CATALOG
    assert 'Startup mode: manual input (default) or external program' not in CATALOG
    node = os.environ.get('SIM_FRONT_NODE') or shutil.which('node')
    if not node:
        if os.environ.get('PYSIM_REQUIRE_NODE') == '1': pytest.fail('Node.js is required')
        pytest.skip('Node.js is unavailable')
    from pysim.gateway.i18n import text, joined
    values = [text('Waiting to start'), text('Attached · %s', 'Start'), text('Actions · %s', 'Language → left'),
              joined(['world_state=true', text('Waiting for replies: %s', '"Start", "中文"')]),
              explain('Port 1234 is active but was not saved: disk full'),
              'Language saved.', text('Manual transfer %s · source #%s · %s · %s · target %s', 'request', 7, text('Expired'), text('Confirmed'), 'source')]
    cases = [[locale, value, render(value, locale)] for locale in ['en', 'zh_CN'] for value in values]
    script = """
const fs = require('fs'), vm = require('vm'), assert = require('assert');
const context = vm.createContext({});
vm.runInContext(fs.readFileSync(process.argv[1], 'utf8'), context);
vm.runInContext(fs.readFileSync(process.argv[3], 'utf8'), context);
context.catalog = JSON.parse(fs.readFileSync(process.argv[2], 'utf8'));
for (const [locale, value, expected] of JSON.parse(fs.readFileSync(0, 'utf8'))) {
  context.locale = locale; context.value = value;
  vm.runInContext('I18n.init(locale, catalog)', context);
  assert.strictEqual(vm.runInContext('I18n.render(value)', context), expected);
}
context.assert = assert;
vm.runInContext(`
const row = {session: 'Start', view: {summary: 'Waiting to start', text: {id: 'Waiting to start', args: []}, json: '{}', type: 'request', origin: 'Simulation → panel', status: ''}};
const project = row => ({...row.view, summary: I18n.render(row.view.text)});
I18n.use('en'); project.language = 'en';
assert.strictEqual(JsonView.matches(row, '等待', project), false);
I18n.use('zh_CN'); project.language = 'zh_CN';
assert.strictEqual(JsonView.matches(row, '等待', project), true);
assert.strictEqual(JsonView.matches(row, '等待'), false);
`, context);
"""
    static = ROOT / 'pysim/src/pysim/gateway/static'
    result = subprocess.run([node, '-e', script, str(static / 'i18n.js'), str(static / 'zh_CN.json'), str(static / 'json_view.js')], input=json.dumps(cases), capture_output=True, text=True, timeout=15)
    assert result.returncode == 0, result.stderr


def test_web_static_source_catalog_and_language_selector():
    from html.parser import HTMLParser
    static = ROOT / 'pysim/src/pysim/gateway/static'
    ids = []
    class Labels(HTMLParser):
        def handle_starttag(self, tag, attrs):
            for key, value in attrs:
                if key.startswith('data-i18n'): ids.append(value)
    page = (static / 'index.html').read_text()
    Labels().feed(page)
    assert ids and set(ids) <= CATALOG.keys()
    assert '<html lang="en">' in page and '<select id="language"' in page
    assert '简体中文' in page and re.search('[\u4e00-\u9fff]', page.replace('简体中文', '')) is None
    js = (static / 'panel.js').read_text()
    assert re.search('[\u4e00-\u9fff\u3000-\u303f\uff00-\uffef]', js) is None
    ids += re.findall(r"\bt\('([^']+)'", js)
    for path in (ROOT / 'pysim/src/pysim/gateway').glob('*.py'):
        for node in ast.walk(ast.parse(path.read_text())):
            if isinstance(node, ast.Call) and isinstance(node.func, ast.Name) and node.func.id == 'text' and node.args and isinstance(node.args[0], ast.Constant):
                ids.append(node.args[0].value)
    assert set(ids) <= CATALOG.keys()


def test_script_owned_text_is_not_rewritten_by_static_translation():
    from html.parser import HTMLParser
    static = ROOT / 'pysim/src/pysim/gateway/static'
    js = (static / 'panel.js').read_text()
    writes_text = r'\.(?:textContent\s*=|replaceChildren\s*\()'
    owned = set(re.findall(r"\$\('([^']+)'\)" + writes_text, js))
    # Containers rebuilt through local aliases also own the text of their children.
    for alias, id in re.findall(r"\b(\w+)\s*=\s*\$\('([^']+)'\)(?=\s*[,;])", js):
        if re.search(r'\b' + re.escape(alias) + writes_text, js): owned.add(id)
    assert 'detail-hint' in owned
    conflicts, parents = [], []
    class Ownership(HTMLParser):
        def handle_starttag(self, tag, attrs):
            attrs = dict(attrs)
            ancestry = parents + [attrs.get('id', '')]
            if 'data-i18n' in attrs and owned.intersection(ancestry):
                conflicts.append((ancestry, attrs['data-i18n']))
            if tag not in {'area', 'base', 'br', 'col', 'embed', 'hr', 'img', 'input', 'link', 'meta', 'param', 'source', 'track', 'wbr'}:
                parents.append(attrs.get('id', ''))
        def handle_endtag(self, tag):
            parents.pop()
    Ownership().feed((static / 'index.html').read_text())
    assert not conflicts, f'Script-owned text must not use data-i18n: {conflicts}'


def test_uploaded_scene_diagnostic_is_localized_only_in_presentation(hosts):
    host = hosts(language='zh_CN')
    code, body = host.http('/api/pysim?name=Start.json', b'{bad', 'application/octet-stream')
    assert code == 400 and body['code'] == 'JSON_SYNTAX'
    assert 'Object keys' in body['message'] and 'line 1' in body['message']
    rendered = render(body['text'], 'zh_CN')
    assert '双引号' in rendered and '第 1 行' in rendered
    state = host.gateway.status()['pysim']
    assert 'Start.json' in render(state['text'], 'zh_CN') and '双引号' in render(state['text'], 'zh_CN')
    assert 'Object keys' in state['message']
