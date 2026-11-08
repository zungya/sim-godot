"""本地监控面板：仿真进程与外部程序唯一的交汇点。"""
import argparse
import asyncio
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
    raise argparse.ArgumentTypeError('端口必须为 1–65535 的整数。')


async def run(args):
    gateway = Gateway(args.mode, Path(args.record).expanduser().resolve() if args.record else None, config=args.config)
    stop = asyncio.Event()
    loop = asyncio.get_running_loop()
    for name in (signal.SIGINT, signal.SIGTERM): loop.add_signal_handler(name, stop.set)
    try:
        await gateway.start(args.sim_port, args.listen, args.panel)
        print(json_line({'type': 'ready', 'host': '127.0.0.1', 'sim_port': gateway.sim_port, 'port': gateway.port, 'panel': gateway.panel_url(), 'mode': gateway.hub.mode}), end='', flush=True)
        await stop.wait()
    finally:
        if gateway.journal: await gateway.close()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--sim-port', type=port, default=5577, help='仿真进程接入的端口，默认 5577')
    parser.add_argument('--listen', type=port, help='只覆盖本次运行的外部程序端口')
    parser.add_argument('--config', default='~/.config/sim-front/gateway.json', help='面板设置文件（默认 %(default)s）')
    parser.add_argument('--panel', type=port, default=8765, help='面板网页端口，默认 8765')
    parser.add_argument('--mode', choices=MODES, default='manual', help='启动时的模式：manual（人工输入，默认）或 external（外部程序）')
    parser.add_argument('--record', help='持续追加 JSONL 原始记录')
    args = parser.parse_args()
    if not args.config.strip(): parser.error('--config 不能为空。')
    if args.record is not None and not args.record.strip(): parser.error('--record 不能为空。')
    try:
        asyncio.run(run(args))
    except (GatewayError, OSError) as issue:
        parser.exit(1, f'{issue}\n')


if __name__ == '__main__':
    main()
