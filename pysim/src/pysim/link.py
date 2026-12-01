"""TCP transport that attaches one Session to the panel's simulation port; Session itself is unchanged."""
import json
import socket
import sys
from .protocol import Session, encode
from .scene import SceneError, load_scene

ACCEPTED = {'type': 'link', 'status': 'accepted'}


def attach(scene_path, port, stdout=None, stderr=None):
    """Exit status: 0 once the accepted link closes, 1 for file, connection or busy failures."""
    stdout, stderr = stdout or sys.stdout, stderr or sys.stderr
    try:
        scene = load_scene(scene_path)
        session = Session(scene)
    except SceneError as issue:
        print(f'{scene_path}: {issue}', file=stderr, flush=True)
        return 1
    try:
        sock = socket.create_connection(('127.0.0.1', port), timeout=10)
    except OSError as issue:
        print(f'Cannot connect to panel 127.0.0.1:{port} (simulation port): {issue}', file=stderr, flush=True)
        return 1
    accepted = False
    with sock:
        sock.settimeout(None)
        sock.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
        try:
            sock.sendall(session.hello_line().encode('utf-8'))
            pending = b''
            # Nothing but the link result is read before the panel accepts this simulation.
            while b'\n' not in pending:
                chunk = sock.recv(65536)
                if not chunk:
                    print(f'Panel 127.0.0.1:{port} closed the connection before attachment.', file=stderr, flush=True)
                    return 1
                pending += chunk
            line, pending = pending.split(b'\n', 1)
            outcome = _link(line)
            if outcome:
                print(outcome, file=stderr, flush=True)
                return 1
            accepted = True
            print(json.dumps({'type': 'ready', 'host': '127.0.0.1', 'port': port, 'scene': scene.export()['uid']}, separators=(',', ':')), file=stdout, flush=True)
            while True:
                outgoing = []
                # One read is one receive turn: every complete line, then a single advance.
                while b'\n' in pending and not session.closed:
                    line, pending = pending.split(b'\n', 1)
                    outgoing.extend(session.receive_line(line))
                outgoing.extend(encode(message) for message in session.advance())
                if outgoing:
                    sock.sendall(''.join(outgoing).encode('utf-8'))
                if session.closed:
                    return 0
                chunk = sock.recv(1 << 20)
                if not chunk:
                    return 0
                pending += chunk
        except ConnectionError as issue:
            if accepted:
                return 0
            print(f'Panel 127.0.0.1:{port} disconnected before attachment: {issue}', file=stderr, flush=True)
            return 1


def _link(line):
    """The panel's first line; returns a reason when this simulation was not accepted."""
    try:
        message = json.loads(line.decode('utf-8'))
    except (UnicodeError, ValueError):
        message = None
    if message == ACCEPTED:
        return ''
    if isinstance(message, dict) and message.get('type') == 'link' and message.get('status') == 'busy':
        return str(message.get('message', 'A simulation is already attached to the panel.'))
    return 'The panel returned an unrecognized attachment result: ' + line.decode('utf-8', errors='replace')
