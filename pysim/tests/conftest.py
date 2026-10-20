"""Real Godot fixtures are optional only outside tools/verify.sh."""
from pathlib import Path
import json
import os
import shutil
import subprocess
import tempfile
import pytest

ROOT = Path(__file__).resolve().parents[2]
PARITY_COUNT = int(os.environ.get('PYSIM_PARITY_CASES', '60'))
if PARITY_COUNT < 60:
    raise ValueError('PYSIM_PARITY_CASES must be at least 60')


@pytest.fixture(scope='session')
def godot():
    candidate = os.environ.get('SIM_FRONT_GODOT') or shutil.which('godot')
    if not candidate and Path('/Applications/Godot.app/Contents/MacOS/Godot').is_file():
        candidate = '/Applications/Godot.app/Contents/MacOS/Godot'
    if not candidate or not os.access(candidate, os.X_OK):
        if os.environ.get('PYSIM_REQUIRE_GODOT') == '1':
            pytest.fail('Godot is required by tools/verify.sh; set SIM_FRONT_GODOT')
        pytest.skip('Godot unavailable; set SIM_FRONT_GODOT to run parity')
    return candidate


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
        assert len(cases) == PARITY_COUNT + 7
        yield folder, cases
        result_folder = artifacts / 'results' / folder.name
        rows = [json.loads(p.read_text()) for p in result_folder.glob('case-*.json')]
        if rows:
            result = {'random_sessions': sum(row['scenario'] == 'random' for row in rows), 'fixed_sessions': sum(row['scenario'] != 'random' for row in rows), 'server_messages': sum(row['messages'] for row in rows), 'episodes': sum(row['episodes'] for row in rows), 'matched': all(row['matched'] for row in rows)}
            for key in ('errors', 'event_kinds', 'actions', 'action_failures', 'levels', 'quotas', 'controllers'):
                result[key] = sorted({item for row in rows for item in row[key]})
            result['fractional_sessions'] = sum(row['fractional_time'] for row in rows)
            result['complete'] = len(rows) == PARITY_COUNT + 7
            (result_folder / 'summary.json').write_text(json.dumps(result, ensure_ascii=False, indent=2) + '\n')
            if result['complete']:
                (artifacts / 'summary.json').write_text(json.dumps({**result, 'results': str(result_folder)}, ensure_ascii=False, indent=2) + '\n')
