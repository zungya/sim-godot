"""Repeated transport benchmark; direct listeners only impersonate the panel for measurement.

No torch dependency. Run on an idle machine, separately from verification and training.
"""
import argparse
from concurrent.futures import ThreadPoolExecutor
from contextlib import ExitStack
import hashlib
import json
import os
from pathlib import Path
import platform
import random
import select
import shutil
import socket
import statistics
import subprocess
import sys
import tempfile
import threading
import time

ROOT = Path(__file__).resolve().parents[2]
EXAMPLES = Path(__file__).resolve().parent
ACCEPTED = b'{"type":"link","status":"accepted"}\n'


def free_ports(count):
    with ExitStack() as resources:
        sockets = [resources.enter_context(socket.socket()) for _ in range(count)]
        for sock in sockets: sock.bind(('127.0.0.1', 0))
        return [sock.getsockname()[1] for sock in sockets]


def runtime_environment(root):
    environment = os.environ.copy()
    environment['PYTHONPATH'] = os.pathsep.join(filter(None, [str(root / 'pysim/src'), environment.get('PYTHONPATH')]))
    return environment


class Peer:
    def __init__(self, simulator, panel, scene, project, godot, directory, seed=0, runner_root=ROOT):
        self.simulator, self.panel = simulator, panel
        self.scene, self.project, self.godot = scene, project, godot
        self.directory, self.rng = Path(directory), random.Random(seed)
        self.processes, self.logs = [], []
        self.socket = self.stream = self.listener = None
        self.simulation = None
        self.trace = hashlib.sha256()
        self.bytes = 0
        self.message = None
        self.runner_root = runner_root
        self.hello_seconds = self.hello_bytes = 0
        self.hello_sha256 = ''

    def launch(self, command, label):
        errors = (self.directory / f'{label}.stderr.log').open('w')
        self.logs.append(errors)
        # Inherit HOME and all other original environment variables.
        process = subprocess.Popen(command, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=errors,
                                   env=runtime_environment(self.runner_root))
        self.processes.append(process)
        return process

    @staticmethod
    def ready(process):
        if not select.select([process.stdout], [], [], 30)[0]:
            raise TimeoutError('Process did not report ready')
        line = process.stdout.readline()
        if not line:
            raise RuntimeError(f'Process exited before ready: {process.poll()}')
        value = json.loads(line)
        if value.get('type') != 'ready': raise RuntimeError(f'Unexpected ready line: {value}')
        return value

    def __enter__(self):
        self.directory.mkdir(parents=True, exist_ok=True)
        try:
            if self.panel:
                sim_port, external_port, web_port = free_ports(3)
                gateway = self.launch([sys.executable, '-m', 'pysim.gateway', '--mode', 'external',
                                       '--sim-port', str(sim_port), '--listen', str(external_port),
                                       '--panel', str(web_port), '--config', str(self.directory / 'gateway.json')], 'gateway')
                self.ready(gateway)
            else:
                self.listener = socket.socket()
                self.listener.bind(('127.0.0.1', 0))
                self.listener.listen()
                self.listener.settimeout(30)
                sim_port = self.listener.getsockname()[1]
            if self.simulator == 'pysim':
                command = [sys.executable, '-m', 'pysim', 'connect', str(self.scene), '--port', str(sim_port)]
            else:
                command = [self.godot, '--headless', '--no-header', '--path', str(self.runner_root), '-s', 'res://tools/run_sim.gd',
                           '--', self.project['project'], self.project['uid'], '--connect', str(sim_port)]
            self.simulation = self.launch(command, self.simulator)
            if self.panel:
                self.ready(self.simulation)
                self.socket = socket.create_connection(('127.0.0.1', external_port), timeout=30)
            else:
                self.socket, _ = self.listener.accept()
            hello_started = time.perf_counter()
            self.socket.settimeout(30)
            self.socket.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
            self.stream = self.socket.makefile('rwb')
            raw = self.stream.readline()
            self.hello_seconds = time.perf_counter() - hello_started
            self.hello_bytes = len(raw)
            self.hello_sha256 = hashlib.sha256(raw).hexdigest()
            hello = self.decode(raw)
            if hello['type'] != 'hello': raise RuntimeError(f'Expected hello: {hello}')
            if not self.panel:
                self.stream.write(ACCEPTED)
                self.stream.flush()
                self.ready(self.simulation)
            self.message = self.ask({'type': 'start', 'world_state': True})
            return self
        except BaseException:
            self.close(check=False)
            raise

    def receive(self):
        raw = self.stream.readline()
        return self.decode(raw)

    def decode(self, raw):
        if not raw.endswith(b'\n'): raise ConnectionError(f'Incomplete simulation reply: {raw!r}')
        self.trace.update(raw)
        self.bytes += len(raw)
        value = json.loads(raw)
        if value['type'] == 'error': raise RuntimeError(f'Protocol error: {value}')
        return value

    def ask(self, message):
        self.stream.write((json.dumps(message, ensure_ascii=False, separators=(',', ':')) + '\n').encode('utf-8'))
        self.stream.flush()
        return self.receive()

    def one(self):
        choices = {agent['character']: self.rng.choice([row['name'] for row in agent['observation']['actions'] if row['enabled']])
                   for agent in self.message['agents']}
        self.message = self.ask({'type': 'actions', 'actions': choices})
        if self.message['type'] == 'ended':
            self.message = self.ask({'type': 'reset'})
        elif self.message['time'] >= 3600:
            ended = self.ask({'type': 'end'})
            if ended['type'] != 'ended': raise RuntimeError(f'Expected ended: {ended}')
            self.message = self.ask({'type': 'reset'})

    def close(self, check=True):
        try:
            if self.stream is not None and check:
                ended = self.ask({'type': 'close'})
                if ended['type'] != 'ended': raise RuntimeError(f'Unexpected close response: {ended}')
                if self.stream.read() != b'': raise RuntimeError('Expected EOF after close')
                if self.simulation.wait(timeout=10) != 0: raise RuntimeError('Simulation exited nonzero')
        finally:
            for handle in (self.stream, self.socket, self.listener):
                if handle is not None: handle.close()
            self.stream = self.socket = self.listener = None
            for process in reversed(self.processes):
                if process.poll() is None: process.terminate()
                try: process.wait(timeout=5)
                except subprocess.TimeoutExpired:
                    process.kill()
                    process.wait(timeout=5)
                process.stdout.close()
            self.processes.clear()
            for handle in self.logs: handle.close()
            self.logs.clear()
        if check:
            for log in self.directory.glob('*.stderr.log'):
                text = log.read_text()
                if 'ERROR:' in text or 'Traceback' in text: raise RuntimeError(f'{log}: {text}')

    def __exit__(self, kind, *_args):
        self.close(check=kind is None)


def think(milliseconds):
    # A fixed amount of client computation, independent of OS sleep coalescing.
    deadline = time.perf_counter() + milliseconds / 1000
    while time.perf_counter() < deadline:
        pass


def trial(simulator, panel, count, scene, project, godot, directory, *, steps, warmup, seed, slow_ms=0, runner_root=ROOT):
    with ExitStack() as resources:
        peers = [resources.enter_context(Peer(simulator, panel, scene, project, godot, directory / str(index), seed, runner_root))
                 for index in range(count)]
        barrier, start = threading.Barrier(count + 1), threading.Event()
        def worker(peer):
            for _ in range(warmup): peer.one()
            barrier.wait(timeout=60)
            start.wait(timeout=60)
            for _ in range(steps):
                if slow_ms: think(slow_ms)
                peer.one()
            return {'trace_sha256': peer.trace.hexdigest(), 'server_bytes': peer.bytes}
        with ThreadPoolExecutor(max_workers=count) as pool:
            futures = [pool.submit(worker, peer) for peer in peers]
            barrier.wait(timeout=60)
            cpu_before = [cpu_seconds(peer.simulation.pid) for peer in peers] if slow_ms else []
            started = time.perf_counter()
            start.set()
            samples = [future.result() for future in futures]
            elapsed = time.perf_counter() - started
            cpu = sum(cpu_seconds(peer.simulation.pid) - before for peer, before in zip(peers, cpu_before)) if slow_ms else None
        if len({sample['trace_sha256'] for sample in samples}) != 1:
            raise RuntimeError('Parallel deterministic traces differ')
        return {'seconds': elapsed, 'decisions': steps * count, 'decisions_per_second': steps * count / elapsed,
                'process_cpu_seconds': cpu, 'one_core_percent': 100 * cpu / elapsed if cpu is not None else None, **samples[0]}


def cpu_seconds(pid):
    value = subprocess.check_output(['ps', '-p', str(pid), '-o', 'time='], text=True).strip()
    parts = value.split(':')
    return sum(float(part) * 60 ** index for index, part in enumerate(reversed(parts)))


def idle_cpu(scene, project, godot, directory, seconds, runner_root=ROOT):
    with Peer('godot', False, scene, project, godot, directory, runner_root=runner_root) as peer:
        # Start-up CPU is excluded; a request is outstanding and no actions are sent.
        time.sleep(1)
        started, before = time.perf_counter(), cpu_seconds(peer.simulation.pid)
        samples = []
        for _ in range(seconds):
            time.sleep(1)
            samples.append(subprocess.check_output(['ps', '-p', str(peer.simulation.pid), '-o', '%cpu='], text=True).strip())
        elapsed, consumed = time.perf_counter() - started, cpu_seconds(peer.simulation.pid) - before
        return {'seconds': elapsed, 'process_cpu_seconds': consumed, 'one_core_percent': 100 * consumed / elapsed,
                'ps_lifetime_percent_samples': samples}


def generate(godot, output):
    cases = {}
    for name, script in [('key-door', 'key_door_example'), ('fps', 'rl_example')]:
        folder = output / name
        folder.mkdir(parents=True, exist_ok=True)
        process = subprocess.run([godot, '--headless', '--no-header', '--path', str(ROOT), '-s',
                                  f'res://tests/pysim_parity/{script}.gd', '--', str(folder)], capture_output=True, text=True, timeout=60)
        (folder / 'generate.log').write_text(process.stdout + process.stderr)
        if process.returncode or 'ERROR:' in process.stderr: raise RuntimeError(process.stdout + process.stderr)
        cases[name] = json.loads(process.stdout)
        committed = EXAMPLES / ('key_door.simscene.json' if name == 'key-door' else 'fps.simscene.json')
        if Path(cases[name]['export']).read_bytes() != committed.read_bytes(): raise RuntimeError('Generated example differs from committed export')
    return cases


def benchmark(output, godot, *, steps=3000, warmup=200, repeats=3, seed=0, idle_seconds=10,
              slow_ms=(), large_hello=False, godot_only=False, runner_root=ROOT):
    output = output.resolve()
    output.parent.mkdir(parents=True, exist_ok=True)
    imported = subprocess.run([godot, '--headless', '--editor', '--import', '--quit', '--path', str(runner_root)], capture_output=True, text=True, timeout=120)
    (output.parent / 'transport-import.log').write_text(imported.stdout + imported.stderr)
    if imported.returncode or 'ERROR:' in imported.stdout + imported.stderr: raise RuntimeError('Godot import failed')
    result = {'platform': platform.platform(), 'processor': platform.processor(), 'logical_cpus': os.cpu_count(),
              'python': sys.version, 'godot': subprocess.check_output([godot, '--version'], text=True).strip(),
              'runner_root': str(runner_root),
              'git_commit': subprocess.check_output(['git', '-C', str(runner_root), 'rev-parse', 'HEAD'], text=True).strip(),
              'git_dirty': bool(subprocess.check_output(['git', '-C', str(runner_root), 'status', '--porcelain'], text=True)),
              'steps_per_stack': steps, 'warmup_per_stack': warmup, 'repeats': repeats, 'seed': seed, 'world_state': True,
              'client_decoder': 'stdlib json', 'slow_client': 'fixed perf_counter computation before each decision (ms)',
              'machine_idle_required': True, 'paths': [], 'slow_paths': []}
    with tempfile.TemporaryDirectory(prefix='transport-', dir=output.parent) as folder:
        folder = Path(folder)
        cases = generate(godot, folder / 'projects')
        for name, project in cases.items():
            digest = None
            for simulator, panel, count in [('pysim', False, 1), ('pysim', True, 1), ('godot', False, 1),
                                             ('godot', True, 1), ('pysim', True, 4), ('pysim', True, 8)]:
                if godot_only and simulator != 'godot': continue
                label = f'{name}-{simulator}-{"panel" if panel else "direct"}-{count}'
                samples = [trial(simulator, panel, count, Path(project['export']), project, godot, folder / label / str(index),
                                 steps=steps, warmup=warmup, seed=seed, runner_root=runner_root) for index in range(repeats)]
                traces = {sample['trace_sha256'] for sample in samples}
                if len(traces) != 1 or (digest is not None and digest not in traces): raise RuntimeError(f'{label}: transport traces differ')
                digest = samples[0]['trace_sha256']
                row = {'scene': name, 'simulator': simulator, 'route': 'panel' if panel else 'direct', 'stacks': count,
                       'median_decisions_per_second': statistics.median(sample['decisions_per_second'] for sample in samples), 'samples': samples}
                result['paths'].append(row)
                output.write_text(json.dumps(result, ensure_ascii=False, indent=2) + '\n')
                print(json.dumps(row, ensure_ascii=False), file=sys.stderr, flush=True)
        project = cases['key-door']
        for delay in slow_ms:
            samples = [trial('godot', False, 1, Path(project['export']), project, godot, folder / f'slow-{delay}-{index}',
                             steps=steps, warmup=warmup, seed=seed, slow_ms=delay, runner_root=runner_root) for index in range(repeats)]
            result['slow_paths'].append({'delay_ms': delay, 'samples': samples,
                                        'median_decisions_per_second': statistics.median(row['decisions_per_second'] for row in samples),
                                        'median_one_core_percent': statistics.median(row['one_core_percent'] for row in samples)})
        result['godot_idle'] = idle_cpu(Path(project['export']), project, godot, folder / 'idle', idle_seconds, runner_root)
        if large_hello:
            project = generate_large(godot, folder / 'large-project')
            samples = []
            for index in range(repeats):
                with Peer('godot', False, Path(project['export']), project, godot, folder / f'large-{index}', runner_root=runner_root) as peer:
                    if peer.hello_bytes < 1_000_000: raise RuntimeError('Large hello must contain at least 1 MB')
                    samples.append({'seconds': peer.hello_seconds, 'bytes': peer.hello_bytes, 'sha256': peer.hello_sha256})
            result['large_hello'] = {'median_seconds': statistics.median(row['seconds'] for row in samples), 'samples': samples}
    output.write_text(json.dumps(result, ensure_ascii=False, indent=2) + '\n')
    return result


def generate_large(godot, folder):
    folder.mkdir(parents=True, exist_ok=True)
    process = subprocess.run([godot, '--headless', '--no-header', '--path', str(ROOT), '-s',
                              'res://tests/pysim_parity/transport_large_example.gd', '--', str(folder)],
                             capture_output=True, text=True, timeout=120)
    (folder / 'generate.log').write_text(process.stdout + process.stderr)
    if process.returncode or 'ERROR:' in process.stdout + process.stderr: raise RuntimeError(process.stdout + process.stderr)
    return json.loads(process.stdout)


def positive(value):
    result = int(value)
    if result < 1: raise argparse.ArgumentTypeError('counts must be positive')
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--godot', default=os.environ.get('SIM_FRONT_GODOT') or shutil.which('godot') or '/Applications/Godot.app/Contents/MacOS/Godot')
    parser.add_argument('--steps', type=positive, default=3000)
    parser.add_argument('--warmup', type=positive, default=200)
    parser.add_argument('--repeats', type=positive, default=3)
    parser.add_argument('--seed', type=int, default=0)
    parser.add_argument('--idle-seconds', type=positive, default=10)
    parser.add_argument('--slow-ms', type=positive, nargs='+', default=[], help='optional fixed client computation in ms, e.g. 1 5')
    parser.add_argument('--large-hello', action='store_true', help='measure a transaction-validated hello of at least 1 MB')
    parser.add_argument('--godot-only', action='store_true', help='measure only the Godot direct/panel paths')
    parser.add_argument('--runner-root', type=Path, default=ROOT, help='Godot/pysim/gateway checkout (for alternating baseline trials)')
    parser.add_argument('--output', type=Path, default=Path('.godot/transport-perf/benchmark.json'))
    args = parser.parse_args()
    result = benchmark(args.output, args.godot, steps=args.steps, warmup=args.warmup, repeats=args.repeats, seed=args.seed, idle_seconds=args.idle_seconds,
                       slow_ms=args.slow_ms, large_hello=args.large_hello, godot_only=args.godot_only, runner_root=args.runner_root.resolve())
    print(json.dumps(result, ensure_ascii=False))


if __name__ == '__main__': main()
