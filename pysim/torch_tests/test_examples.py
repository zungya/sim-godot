import json
import subprocess
import sys
from conftest import ROOT


def test_training_cli_updates_weights_and_writes_metrics(tmp_path, device):
    target = tmp_path / 'training.json'
    result = subprocess.run([sys.executable, str(ROOT / 'pysim/examples/train_fps.py'), '--updates', '2', '--envs', '4', '--rollout', '3',
                             '--evaluation-episodes', '5', '--device', device, '--output', str(target)], capture_output=True, text=True, timeout=60)
    assert result.returncode == 0, result.stdout + result.stderr
    metrics = json.loads(target.read_text())
    assert metrics['device'] == device and len(metrics['curve']) == 2
    assert metrics['parameter_delta_l1'] > 0 and metrics['decisions'] == 24 and metrics['decisions_per_second'] > 0
    for key in ('random_policy', 'trained_greedy_policy'):
        assert metrics[key]['episodes'] == metrics[key]['natural_ends'] + metrics[key]['time_limits'] == 5
    assert target.with_suffix('.csv').is_file() and target.with_suffix('.pt').is_file()
