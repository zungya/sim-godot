"""`python -m pysim connect`: the panel-side link around an unchanged Session."""
import json
import select
import socket
import subprocess
import sys
import pytest
from pysim import Session, load_scene
from pysim.protocol import encode
from test_scene import example

ACCEPTED = b'{"type":"link","status":"accepted"}\n'


@pytest.fixture
def exported(tmp_path):
    path = tmp_path / 'scene.simscene.json'
    path.write_text(json.dumps(example()))
    return path


class Panel:
    """The test plays the panel: it listens, accepts the simulation and answers its hello."""
    def __init__(self, path, *args):
        self.listener = socket.socket()
        self.listener.bind(('127.0.0.1', 0))
        self.listener.listen()
        self.port = self.listener.getsockname()[1]
        self.process = subprocess.Popen([sys.executable, '-m', 'pysim', 'connect', str(path), '--port', str(self.port), *args], stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        self.listener.settimeout(15)
        self.sock, _ = self.listener.accept()
        self.sock.settimeout(10)
        self.stream = self.sock.makefile('rb')

    def hang_up(self):
        # makefile() keeps the socket open until it is closed as well.
        self.stream.close(); self.sock.close()

    def finish(self):
        code = self.process.wait(timeout=10)
        out, err = self.process.stdout.read(), self.process.stderr.read()
        self.process.stdout.close(); self.process.stderr.close()
        self.stream.close(); self.sock.close(); self.listener.close()
        return code, out.decode(), err.decode()


def test_ready_after_acceptance_then_unchanged_session_bytes(exported):
    panel = Panel(exported)
    reference = Session(load_scene(exported))
    assert panel.stream.readline() == reference.hello_line().encode()
    assert not select.select([panel.process.stdout], [], [], 0.2)[0], 'ready must wait for the link result'
    panel.sock.sendall(ACCEPTED)
    assert json.loads(panel.process.stdout.readline()) == {'type': 'ready', 'host': '127.0.0.1', 'port': panel.port, 'scene': example()['uid']}
    # A split line waits for LF; one read with several lines is one receive turn followed by one advance.
    part = '{"type":"未知😀"}\r\n'.encode()
    panel.sock.sendall(part[:12])
    assert not select.select([panel.sock], [], [], 0.1)[0]
    panel.sock.sendall(part[12:])
    assert panel.stream.readline() == reference.exchange_line(part)[0].encode()
    for batch in [b'{bad\n\xff\n', b'{"type":"start","world_state":true}\r\n',
                  b'{"type":"actions","actions":{"character":"wait"}}\n{"type":"observe","characters":[]}\n',
                  b'{"type":"end"}\n{"type":"reset"}\n', b'{"type":"close"}\n{bad\n']:
        expected = []
        for line in batch.splitlines(keepends=True): expected += reference.receive_line(line)
        expected += [encode(row) for row in reference.advance()]
        panel.sock.sendall(batch)
        assert [panel.stream.readline() for _ in expected] == [line.encode() for line in expected]
    assert panel.stream.read() == b''
    code, out, err = panel.finish()
    assert code == 0 and out == '' and err == ''


def test_panel_closing_an_accepted_link_is_a_normal_exit(exported):
    panel = Panel(exported)
    panel.stream.readline()
    panel.sock.sendall(ACCEPTED)
    panel.process.stdout.readline()
    panel.hang_up()
    code, _, err = panel.finish()
    assert code == 0 and err == ''


@pytest.mark.parametrize('line,reason', [
    (b'{"type":"link","status":"busy","message":"A simulation is already attached to the panel."}\n', 'A simulation is already attached to the panel.'),
    (b'{"type":"start","world_state":true}\n', 'unrecognized attachment result'),
    (b'', 'closed the connection before attachment'),
])
def test_refused_link_exits_nonzero_with_empty_stdout(exported, line, reason):
    panel = Panel(exported)
    panel.stream.readline()
    if line: panel.sock.sendall(line)
    panel.hang_up()
    code, out, err = panel.finish()
    assert code == 1 and out == '' and reason in err


def test_no_panel_and_invalid_files_exit_nonzero_with_empty_stdout(exported, tmp_path):
    with socket.socket() as probe:
        probe.bind(('127.0.0.1', 0))
        port = probe.getsockname()[1]
    no_controlled = example()
    no_controlled['nodes'][0]['properties']['controller'] = 'directInput'
    (tmp_path / 'direct.json').write_text(json.dumps(no_controlled))
    (tmp_path / 'bad.json').write_text('{bad')
    for path, args, reason in [(exported, ['--port', str(port)], f'Cannot connect to panel 127.0.0.1:{port} (simulation port)'), (tmp_path / 'missing.json', [], 'SCENE_IO'),
                               (tmp_path / 'bad.json', [], 'JSON_SYNTAX'), (tmp_path / 'direct.json', [], 'NO_CONTROLLED'), (exported, ['--port', '0'], 'Port')]:
        result = subprocess.run([sys.executable, '-m', 'pysim', 'connect', str(path), *args], capture_output=True, text=True, timeout=15)
        assert result.returncode != 0 and result.stdout == '' and reason in result.stderr, (path, result.stderr)
