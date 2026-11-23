import json
from pathlib import Path
import subprocess
import pytest
from conftest import ROOT, REDBLUE_FIXED
from redblue_parity import exercise
from test_parity import Peer
from test_gateway_parity import Attached, Through
from test_gateway import hosts


@pytest.fixture(scope='session')
def redblue_results(generated):
    folder = ROOT / '.godot/redblue-scenarios/parity' / generated[0].name
    folder.mkdir(parents=True, exist_ok=True)
    yield folder
    rows = [json.loads(path.read_text()) for path in folder.glob('*.json')]
    expected = {case['scenario'] for case in generated[1] if case['phase'] == 4}
    summary = {}
    for transport in ('internal', 'panel-godot', 'panel-python'):
        selected = [row for row in rows if row['transport'] == transport]
        actual = {row['scenario'] for row in selected}
        features = {feature for row in selected for feature in row['features']}
        complete = actual == expected
        summary[transport] = {'complete': complete, 'scenarios': sorted(actual), 'features': sorted(features), 'messages': sum(row['messages'] for row in selected)}
        if complete:
            assert {'capture', 'attack', 'camera_alarm', 'detection_alarm', 'pick', 'evacuation', 'loop_move', 'wander_move'} <= features
    (folder / 'summary.json').write_text(json.dumps(summary, indent=2) + '\n')
    (ROOT / '.godot/redblue-scenarios/parity-summary.json').write_text(json.dumps(summary, indent=2) + '\n')


@pytest.mark.parametrize('scenario', REDBLUE_FIXED)
def test_redblue_examples_and_internal_parity(godot, generated, redblue_results, scenario):
    case = next(row for row in generated[1] if row['scenario'] == scenario)
    canonical = ROOT / 'pysim/examples/redblue' / (scenario.removeprefix('redblue_') + '.simscene.json')
    assert canonical.read_bytes() == Path(case['export']).read_bytes()
    peer = Peer(godot, case)
    try:
        result = exercise(peer, case)
        assert 'ERROR:' not in peer.stderr_text() and 'Traceback' not in peer.stderr_text()
        (redblue_results / f'internal-{scenario}.json').write_text(json.dumps({**result, 'transport': 'internal'}))
    finally:
        peer.close()


@pytest.mark.parametrize('kind', ['godot', 'python'])
@pytest.mark.parametrize('scenario', REDBLUE_FIXED)
def test_redblue_through_panel(godot, generated, hosts, redblue_results, kind, scenario):
    case = next(row for row in generated[1] if row['scenario'] == scenario)
    host = hosts('external')
    simulation = Attached(godot, case, kind, host.gateway.sim_port, 'redblue')
    peer = None
    try:
        simulation.ready()
        peer = Through(host, case, kind)
        result = exercise(peer, case)
        assert simulation.process.wait(timeout=10) == 0
        host.wait(lambda status: status['sim'] is None and status['external'] is None)
        peer.check_preflight(host)
        assert 'ERROR:' not in simulation.stderr_path.read_text() and 'Traceback' not in simulation.stderr_path.read_text()
        transport = 'panel-' + kind
        (redblue_results / f'{transport}-{scenario}.json').write_text(json.dumps({**result, 'transport': transport}))
    finally:
        if peer:
            peer.close()
        simulation.close()


@pytest.mark.parametrize('arguments,reason', [
    ([], '缺少参数'),
    (['--unknown'], '未知参数'),
    (['--family', 'intrusion', '--family', 'pursuit'], '重复参数'),
    (['--family', 'intrusion', '--tier', 'easy', '--split', 'other', '--output', '/unused'], 'split'),
    (['--family', 'wrong', '--tier', 'easy', '--split', 'train', '--output', '/unused'], 'family'),
    (['--family', 'intrusion', '--tier', 'wrong', '--split', 'train', '--output', '/unused'], 'tier'),
    (['--family', 'intrusion', '--tier', 'easy', '--split', 'train', '--output', '/unused', '--variant', 'unknown'], 'variant'),
    (['--family', 'intrusion', '--tier', 'easy', '--split', 'train', '--output', '/unused', '--seed-start', '1.5'], '整数'),
    (['--family', 'intrusion', '--tier', 'easy', '--split', 'train', '--output', '/unused', '--count', '0'], 'count'),
    (['--family', 'intrusion', '--tier', 'easy', '--split', 'test', '--output', '/unused', '--seed-start', '0'], '种子'),
    (['--family', 'intrusion', '--tier', 'easy', '--split', 'validation', '--output', '/unused', '--seed-start', '1999999'], 'validation 种子必须在 2000000–2999999'),
    (['--family', 'intrusion', '--tier', 'easy', '--split', 'validation', '--output', '/unused', '--seed-start', '3000000'], 'validation 种子必须在 2000000–2999999'),
    (['--family', 'intrusion', '--tier', 'easy', '--split', 'validation', '--output', '/unused', '--seed-start', '2999999', '--count', '2'], 'validation 种子必须在 2000000–2999999'),
    (['--family', 'intrusion', '--tier', 'easy', '--split', 'train', '--output', '/unused', '--seed-end', '3', '--count', '2'], '不能同时'),
])
def test_generator_cli_invalid_inputs(godot, arguments, reason):
    result = subprocess.run([godot, '--headless', '--no-header', '--path', str(ROOT), '-s', 'res://tools/redblue/generate.gd', '--', *arguments],
                            capture_output=True, text=True, timeout=10)
    assert result.returncode != 0 and reason in result.stderr and not result.stdout
    assert 'SCRIPT ERROR' not in result.stderr


@pytest.mark.parametrize('seed_arguments,seeds', [
    ([], range(2000000, 2000100)),
    (['--seed-start', '2999999', '--seed-end', '3000000'], range(2999999, 3000000)),
])
def test_generator_cli_validation_split(godot, tmp_path, seed_arguments, seeds):
    output = tmp_path / 'validation'
    result = subprocess.run([godot, '--headless', '--no-header', '--path', str(ROOT), '-s',
                             'res://tools/redblue/generate.gd', '--', '--family', 'pursuit', '--tier', 'hard',
                             '--split', 'validation', '--output', str(output), *seed_arguments],
                            capture_output=True, text=True, timeout=30)
    assert result.returncode == 0, result.stdout + result.stderr
    assert not result.stderr
    assert json.loads(result.stdout)['count'] == len(seeds)
    manifest = json.loads((output / 'manifest.json').read_text())
    assert (manifest['version'], manifest['generator_version'], manifest['split']) == (1, 3, 'validation')
    assert (manifest['seed_start'], manifest['count']) == (seeds.start, len(seeds))
    assert [row['seed'] for row in manifest['maps']] == list(seeds)
    assert all(row['generator_version'] == 3 and row['split'] == 'validation' for row in manifest['maps'])
