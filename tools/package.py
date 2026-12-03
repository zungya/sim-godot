#!/usr/bin/env python3
"""Build release bundles on macOS; keep the standard-library Python panel beside the app."""
import argparse
from pathlib import Path
import os
import platform
import shutil
import subprocess
import tempfile


ROOT = Path(__file__).resolve().parent.parent
TARGETS = {'windows': ('Windows Desktop', 'sim-front.exe'), 'macos': ('macOS', 'sim-front.app')}


def package(target, godot):
    build = ROOT / 'build'
    build.mkdir(exist_ok=True)
    (build / '.gdignore').touch()
    preset, executable = TARGETS[target]
    # A failed export leaves the previous bundle usable; publish only a complete directory.
    with tempfile.TemporaryDirectory(prefix=f'.{target}-', dir=build) as staging:
        stage = Path(staging)
        subprocess.run([godot, '--headless', '--path', str(ROOT), '--export-release', preset, str(stage / executable)], check=True)
        pysim = stage / 'pysim'
        pysim.mkdir()
        for name in ('pyproject.toml', 'uv.lock'):
            shutil.copy2(ROOT / 'pysim' / name, pysim / name)
        shutil.copytree(ROOT / 'pysim' / 'src', pysim / 'src', ignore=shutil.ignore_patterns('__pycache__', '*.pyc', '*.pyo'))
        shutil.copy2(ROOT / 'tools' / 'package-readme.txt', stage / 'README.txt')
        output = build / target
        if output.exists(): shutil.rmtree(output)
        stage.rename(output)
    print(f'Built {output}')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('target', choices=(*TARGETS, 'all'), nargs='?', default='all')
    args = parser.parse_args()
    if platform.system() != 'Darwin': parser.error('Run this packaging script on macOS; see docs/packaging.md for Windows export instructions.')
    godot = os.environ.get('SIM_FRONT_GODOT') or shutil.which('godot') or '/Applications/Godot.app/Contents/MacOS/Godot'
    if not Path(godot).is_file() or not os.access(godot, os.X_OK):
        parser.error('Godot executable not found. Set SIM_FRONT_GODOT to its full path.')
    for target in TARGETS if args.target == 'all' else (args.target,): package(target, godot)


if __name__ == '__main__':
    main()
