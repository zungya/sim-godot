"""Kernel-only throughput: same frozen AC4.13 scene and advancement as the Godot tool."""
import argparse
import hashlib
import json
from pathlib import Path
import resource
import subprocess
import sys
from time import perf_counter_ns


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--root', type=Path, required=True)
    parser.add_argument('--scene', type=Path, required=True)
    parser.add_argument('--output', type=Path, required=True)
    parser.add_argument('--ticks', type=int, default=300)
    args = parser.parse_args()
    root = args.root.resolve()
    sys.path.insert(0, str(root / 'pysim/src'))
    from pysim import load_scene
    from pysim.kernel import Kernel
    scene = load_scene(args.scene)
    started = perf_counter_ns()
    kernel = Kernel(scene.export())
    initialized = (perf_counter_ns() - started) / 1000
    assert not kernel.waiting
    kernel.advance_to(10 * 60)
    started = perf_counter_ns()
    kernel.advance_to((10 + args.ticks) * 60)
    elapsed = (perf_counter_ns() - started) / 1000
    memory = resource.getrusage(resource.RUSAGE_SELF).ru_maxrss
    if sys.platform != 'darwin':
        memory *= 1024
    data = (json.dumps(kernel.world_events, ensure_ascii=False, separators=(',', ':'), sort_keys=True) + '\n').encode()
    args.output.write_bytes(data)
    print(json.dumps({'revision': subprocess.check_output(['git', 'rev-parse', 'HEAD'], cwd=root, text=True).strip(),
                      'ticks': args.ticks, 'warmup_ticks': 10, 'init_usec': initialized,
                      'elapsed_usec': elapsed, 'usec_per_tick': elapsed / args.ticks,
                      'memory_peak_bytes': memory, 'events': len(kernel.world_events),
                      'events_sha256': hashlib.sha256(data).hexdigest()}))


if __name__ == '__main__':
    main()
