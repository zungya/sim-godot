"""Run the unchanged real-transport parity drivers on a frozen set of projects.

Use the project's pysim test environment. Artifacts and projects belong in .godot/.
The drivers compare Godot, the Python CLI and Session on every complete server line.
"""
import argparse
import hashlib
import importlib
import json
import os
from pathlib import Path
import subprocess
import sys


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--root', type=Path, required=True)
    parser.add_argument('--fixtures', type=Path, required=True)
    parser.add_argument('--output', type=Path, required=True)
    parser.add_argument('--reference', type=Path)
    parser.add_argument('--godot', default='/Applications/Godot.app/Contents/MacOS/Godot')
    args = parser.parse_args()
    root, folder, output = args.root.resolve(), args.fixtures.resolve(), args.output.resolve()
    output.mkdir(parents=True, exist_ok=True)
    source = str(root / 'pysim/src')
    sys.path[:0] = [source, str(root / 'pysim/tests')]
    os.environ['PYTHONPATH'] = source
    if not (folder / 'cases.json').exists():
        folder.mkdir(parents=True, exist_ok=True)
        completed = subprocess.run([args.godot, '--headless', '--path', str(root), '-s',
                                    'res://tests/pysim_parity/generate.gd', '--', str(folder), '120'],
                                   capture_output=True, text=True, timeout=120)
        (output / 'generate.log').write_text(completed.stdout + completed.stderr)
        assert completed.returncode == 0 and 'SCRIPT ERROR' not in completed.stderr
    cases = json.loads((folder / 'cases.json').read_text())
    parity = importlib.import_module('test_parity')
    logic_tests = importlib.import_module('test_logic')
    logic = importlib.import_module('pysim.logic')
    implementation = importlib.import_module('pysim')
    assert Path(implementation.__file__).is_relative_to(root / 'pysim/src')
    seen = {'logic_conditions': set(), 'logic_actions': set()}
    accepts, execute = logic.accepts, logic.execute

    def accept(sim, row, actor):
        seen['logic_conditions'].add(row['type'])
        return accepts(sim, row, actor)

    def action(sim, row, actor, rule_id):
        seen['logic_actions'].add(row['type'])
        return execute(sim, row, actor, rule_id)

    logic.accepts, logic.execute = accept, action
    coverage = lambda: {key: sorted(values) for key, values in seen.items()}
    label = ''
    manifest = {}
    close = parity.Peer.close

    def recorded_close(peer):
        try:
            if not peer.records:
                return
            for engine, key in [('godot', 'server_godot'), ('pysim', 'server_pysim')]:
                data = ''.join(row[key] for row in peer.records if key in row).encode('utf-8')
                name = f'{label}.{engine}.jsonl'
                (output / name).write_bytes(data)
                manifest[name] = {'bytes': len(data), 'sha256': hashlib.sha256(data).hexdigest()}
                if args.reference:
                    assert data == (args.reference / name).read_bytes(), f'baseline byte difference: {name}'
        finally:
            close(peer)

    parity.Peer.close = recorded_close
    generated = folder, cases
    for index, case in enumerate(cases):
        label = f'case-{case["seed"]}'
        if case['phase'] == 3:
            logic_tests.test_logic_cli_parity(args.godot, generated, case['scenario'], coverage)
        else:
            parity.test_cli_parity(args.godot, generated, index, coverage)
    label = 'close-before-start'
    parity.test_close_before_start(args.godot, generated)
    label = 'key-door'
    key_door = json.loads((folder / 'key-door-case.json').read_text())
    parity.test_key_door_optimal_actions_match_both_simulation_processes(args.godot, key_door)
    (output / 'manifest.json').write_text(json.dumps(manifest, indent=2, sort_keys=True) + '\n')
    summary = {'revision': subprocess.check_output(['git', 'rev-parse', 'HEAD'], cwd=root, text=True).strip(),
               'cases': len(cases), 'streams': len(manifest), 'bytes': sum(row['bytes'] for row in manifest.values()),
               'reference': str(args.reference) if args.reference else None, 'matched': True}
    if args.reference:
        assert manifest == json.loads((args.reference / 'manifest.json').read_text())
    print(json.dumps(summary))
    (output / 'summary.json').write_text(json.dumps(summary, indent=2) + '\n')


if __name__ == '__main__':
    main()
