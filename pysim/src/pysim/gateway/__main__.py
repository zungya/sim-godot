"""本地信号中间件与只读监控面板。"""
import argparse
import asyncio
from dataclasses import asdict
from pathlib import Path
import signal
from .. import SceneError
from .server import Gateway, GatewayError, Source
from .recording import json_line


def port(value):
    try:
        number = int(value)
        if 1 <= number <= 65535: return number
    except ValueError:
        pass
    raise argparse.ArgumentTypeError('端口必须为 1–65535 的整数。')


async def run(args):
    source = Source(kind='python', scene=str(Path(args.scene).expanduser().resolve())) if args.scene else Source(port=args.godot or 5577)
    gateway = Gateway(source, Path(args.record).expanduser().resolve() if args.record else None)
    stop = asyncio.Event()
    loop = asyncio.get_running_loop()
    for name in (signal.SIGINT, signal.SIGTERM): loop.add_signal_handler(name, stop.set)
    try:
        await gateway.start(args.listen, args.panel)
        print(json_line({'type': 'ready', 'host': '127.0.0.1', 'port': gateway.port, 'panel': gateway.status()['panel'], 'source': asdict(source)}), end='', flush=True)
        await stop.wait()
    finally:
        if gateway.journal: await gateway.close()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    source = parser.add_mutually_exclusive_group()
    source.add_argument('--godot', type=port, help='Godot 监听端口，默认 5577')
    source.add_argument('--scene', help='Python 来源的 sim-scene 导出文件')
    parser.add_argument('--listen', type=port, default=5578, help='外部客户端端口，默认 5578')
    parser.add_argument('--panel', type=port, default=8765, help='监控面板端口，默认 8765')
    parser.add_argument('--record', help='持续追加 JSONL 原始记录')
    args = parser.parse_args()
    if args.scene is not None and not args.scene.strip(): parser.error('--scene 不能为空。')
    if args.record is not None and not args.record.strip(): parser.error('--record 不能为空。')
    try:
        asyncio.run(run(args))
    except (SceneError, GatewayError, OSError) as issue:
        parser.exit(1, f'{issue}\n')


if __name__ == '__main__':
    main()
