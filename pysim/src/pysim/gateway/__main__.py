"""Local monitoring panel: the shared connection point for simulations and external programs."""
import argparse
import asyncio
from contextlib import contextmanager
from pathlib import Path
import signal
from .hub import MODES
from .recording import json_line
from .server import Gateway, GatewayError
from .settings import valid_port


def port(value):
    try:
        number = int(value)
        if valid_port(number): return number
    except ValueError:
        pass
    raise argparse.ArgumentTypeError('Port must be an integer from 1 to 65535.')


@contextmanager
def shutdown_signals(loop, stop):
    """Proactor loops lack add_signal_handler; signal.signal still supports interrupts."""
    installed = []
    previous = {}
    try:
        for name in (signal.SIGINT, signal.SIGTERM):
            try:
                loop.add_signal_handler(name, stop.set)
                installed.append(name)
            except NotImplementedError:
                previous[name] = signal.getsignal(name)
                signal.signal(name, lambda _signum, _frame: loop.call_soon_threadsafe(stop.set))
        yield
    finally:
        for name in installed: loop.remove_signal_handler(name)
        for name, handler in previous.items(): signal.signal(name, handler)


async def run(args):
    gateway = Gateway(args.mode, Path(args.record).expanduser().resolve() if args.record else None, config=args.config, language=args.language)
    stop = asyncio.Event()
    loop = asyncio.get_running_loop()
    with shutdown_signals(loop, stop):
        try:
            await gateway.start(args.sim_port, args.listen, args.panel)
            print(json_line({'type': 'ready', 'host': '127.0.0.1', 'sim_port': gateway.sim_port, 'port': gateway.port, 'panel': gateway.panel_url(), 'mode': gateway.hub.mode}), end='', flush=True)
            await stop.wait()
        finally:
            if gateway.journal: await gateway.close()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--sim-port', type=port, default=5577, help='Simulation attachment port (default: 5577)')
    parser.add_argument('--listen', type=port, help='Override the external program port for this run only')
    parser.add_argument('--config', default='~/.config/sim-front/gateway.json', help='Panel settings file (default: %(default)s)')
    parser.add_argument('--panel', type=port, default=8765, help='Panel web port (default: 8765)')
    parser.add_argument('--language', choices=('en', 'zh_CN'), help='Interface language; overrides the saved choice (default: English)')
    parser.add_argument('--mode', choices=MODES, default='manual', help='Startup mode: manual input (default) or external program')
    parser.add_argument('--record', help='Append raw JSONL records continuously')
    args = parser.parse_args()
    if not args.config.strip(): parser.error('--config must not be empty.')
    if args.record is not None and not args.record.strip(): parser.error('--record must not be empty.')
    try:
        asyncio.run(run(args))
    except (GatewayError, OSError) as issue:
        parser.exit(1, f'{issue}\n')


if __name__ == '__main__':
    main()
