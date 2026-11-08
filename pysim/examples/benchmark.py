"""Warm, repeated JSON-line/TCP comparison and tensor batch throughput."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import platform
import select
import shutil
import socket
import statistics
import subprocess
import tempfile
import time
import torch
from pysim import Session, load_scene
from pysim.gateway.hub import LINK_ACCEPTED
from pysim.protocol import encode
from pysim.rl import ACTION_INDEX, BatchEnv
from train_fps import synchronize

ROOT = Path(__file__).resolve().parents[2]
START = encode({'type': 'start', 'world_state': True}).encode()
WAIT = encode({'type': 'actions', 'actions': {'character': 'wait'}}).encode()
RESET = encode({'type': 'reset'}).encode()


class PythonPeer:
    def __init__(self, scene):
        self.session = Session(scene)
        self.hello = self.session.hello_line().encode()
        self.first = self.exchange(START)

    def exchange(self, line):
        result = ''.join(self.session.exchange_line(line)).encode()
        self.message = json.loads(result)
        return result

    def one(self):
        reset = self.exchange(RESET) if self.message['type'] == 'ended' else b''
        return reset + self.exchange(WAIT)

    def close(self): self.session.close()


class GodotPeer(PythonPeer):
    """Plays the panel: run_sim.gd dials in with --connect, speaks hello first and waits for the link result."""
    def __init__(self, godot, project, uid, stderr_path):
        self.stderr = stderr_path.open('a')
        self.listener = socket.socket()
        self.listener.bind(('127.0.0.1', 0))
        self.listener.listen()
        self.listener.settimeout(20)
        number = self.listener.getsockname()[1]
        self.process = subprocess.Popen([godot, '--headless', '--no-header', '--path', str(ROOT), '-s', 'res://tools/run_sim.gd', '--', project, uid, '--connect', str(number)], stdout=subprocess.PIPE, stderr=self.stderr)
        self.socket = self.stream = None
        try:
            self.socket, _ = self.listener.accept()
            self.socket.settimeout(10)
            self.socket.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
            self.stream = self.socket.makefile('rb')
            self.hello = self.stream.readline()
            self.socket.sendall(LINK_ACCEPTED)
            if not select.select([self.process.stdout], [], [], 15)[0]: raise RuntimeError('Godot runner did not become ready')
            ready = json.loads(self.process.stdout.readline())
            if ready != {'type': 'ready', 'host': '127.0.0.1', 'port': number, 'scene': uid}: raise RuntimeError(f'Unexpected runner response: {ready}')
            self.first = self.exchange(START)
        except BaseException:
            self.release()
            raise

    def exchange(self, line):
        self.socket.sendall(line)
        result = self.stream.readline()
        self.message = json.loads(result)
        return result

    def close(self):
        try:
            self.socket.sendall(encode({'type': 'close'}).encode())
            if self.message['type'] == 'request':
                reply = json.loads(self.stream.readline())
                if reply['reason'] != 'client': raise RuntimeError(f'Unexpected close response: {reply}')
            trailing = self.stream.readline()
            status = self.process.wait(timeout=10)
            if trailing or status != 0: raise RuntimeError(f'Runner close failed: exit={status}, trailing={trailing!r}')
        finally: self.release()

    def release(self):
        for handle in (self.stream, self.socket, self.listener):
            if handle is not None: handle.close()
        if self.process.poll() is None:
            self.process.kill()
            self.process.wait()
        self.process.stdout.close()
        self.stderr.close()


def measure(peer, warmup, steps):
    try:
        for _ in range(warmup): peer.one()
        started = time.perf_counter()
        for _ in range(steps): peer.one()
        return steps / (time.perf_counter() - started)
    finally: peer.close()


def benchmark(godot, output, *, steps=300, repeats=3, warmup=20, devices=('cpu', 'mps')):
    torch.set_num_threads(1)
    output.parent.mkdir(parents=True, exist_ok=True)
    imported = subprocess.run([godot, '--headless', '--editor', '--import', '--quit', '--path', str(ROOT)], capture_output=True, text=True, timeout=120)
    (output.parent / 'benchmark-import.log').write_text(imported.stdout + imported.stderr)
    if imported.returncode != 0 or 'ERROR:' in imported.stdout + imported.stderr:
        raise RuntimeError('Godot resource import failed; see benchmark-import.log')
    with tempfile.TemporaryDirectory(prefix='benchmark-', dir=output.parent) as folder:
        generated = subprocess.run([godot, '--headless', '--no-header', '--path', str(ROOT), '-s', 'res://tests/pysim_parity/rl_example.gd', '--', str(Path(folder).resolve())], capture_output=True, text=True, timeout=30)
        if generated.returncode != 0 or 'ERROR:' in generated.stdout + generated.stderr:
            raise RuntimeError(generated.stdout + generated.stderr)
        case = json.loads(generated.stdout)
        if Path(case['export']).read_bytes() != Path(__file__).with_name('fps.simscene.json').read_bytes():
            raise RuntimeError('Committed example differs from Godot export')
        scene = load_scene(case['export'])
        stderr = output.parent / 'benchmark-godot.stderr'
        stderr.write_text('')
        reference, native = PythonPeer(scene), GodotPeer(godot, case['project'], case['uid'], stderr)
        digest = hashlib.sha256()
        try:
            if reference.hello != native.hello or reference.first != native.first:
                raise RuntimeError('Godot/Python benchmark handshake differs')
            digest.update(native.hello + native.first)
            for _ in range(100):
                expected, actual = reference.one(), native.one()
                if expected != actual: raise RuntimeError('Godot/Python benchmark messages differ')
                digest.update(actual)
        finally:
            reference.close()
            native.close()
        python_rates, godot_rates = [], []
        for _ in range(repeats):
            python_rates.append(measure(PythonPeer(scene), warmup, steps))
            godot_rates.append(measure(GodotPeer(godot, case['project'], case['uid'], stderr), warmup, steps))
        batches = []
        for device in devices:
            for count in (1, 16, 64):
                rates = []
                for _ in range(repeats):
                    env = BatchEnv(scene, count, device=device, max_time=300)
                    actions = torch.full((count, 1), ACTION_INDEX['wait'], dtype=torch.int64, device=device)
                    for _ in range(warmup): env.step(actions)
                    synchronize(device)
                    started = time.perf_counter()
                    for _ in range(steps): env.step(actions)
                    synchronize(device)
                    rates.append(count * steps / (time.perf_counter() - started))
                    env.close()
                batches.append({'device': device, 'num_envs': count, 'env_decisions_per_second': statistics.median(rates), 'samples': rates})
        errors = stderr.read_text()
        if 'SCRIPT ERROR:' in errors or 'ERROR:' in errors: raise RuntimeError(errors)
        result = {'platform': platform.platform(), 'torch': torch.__version__,
                  'godot': subprocess.check_output([godot, '--version'], text=True).strip(),
                  'steps': steps, 'repeats': repeats, 'warmup': warmup, 'scene': 'fps 5x5, one formatInput + one behaviorTree',
                  'world_state': True, 'trace_sha256': digest.hexdigest(), 'trace_decisions': 100,
                  'python_json_lines_decisions_per_second': statistics.median(python_rates),
                  'godot_tcp_decisions_per_second': statistics.median(godot_rates),
                  'python_samples': python_rates, 'godot_samples': godot_rates, 'batches': batches}
    output.write_text(json.dumps(result, ensure_ascii=False, indent=2) + '\n')
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--godot', default=os.environ.get('SIM_FRONT_GODOT') or shutil.which('godot') or '/Applications/Godot.app/Contents/MacOS/Godot')
    parser.add_argument('--steps', type=int, default=300)
    parser.add_argument('--repeats', type=int, default=3)
    parser.add_argument('--warmup', type=int, default=20)
    parser.add_argument('--devices', nargs='+', choices=['cpu', 'mps', 'cuda'], default=['cpu', 'mps'])
    parser.add_argument('--output', type=Path, default=Path('.godot/pysim-rl/benchmark.json'))
    args = parser.parse_args()
    if min(args.steps, args.repeats, args.warmup) < 1: parser.error('counts must be positive')
    print(json.dumps(benchmark(args.godot, args.output, steps=args.steps, repeats=args.repeats, warmup=args.warmup, devices=args.devices), ensure_ascii=False))


if __name__ == '__main__': main()
