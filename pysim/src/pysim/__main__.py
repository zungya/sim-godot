"""Validate an exported scene, play a seeded random episode, or attach a simulation to the panel."""
import argparse
from fractions import Fraction
import random
from . import Session, SceneError, UNITS_PER_TICK, load_scene
from .link import attach


def port(value):
    try:
        number = int(value)
        if 1 <= number <= 65535: return number
    except ValueError:
        pass
    raise argparse.ArgumentTypeError('Port must be an integer from 1 to 65535.')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest='command', required=True)
    check = sub.add_parser('check', help='Strictly validate a sim-scene export')
    check.add_argument('scene')
    run = sub.add_parser('run', help='Run an episode using random available actions')
    run.add_argument('scene')
    run.add_argument('--steps', type=int, default=10)
    run.add_argument('--seed', type=int, default=0)
    connect = sub.add_parser('connect', help='Attach a simulation to the panel\'s simulation port')
    connect.add_argument('scene')
    connect.add_argument('--port', type=port, default=5577, help='Panel simulation port (default: 5577)')
    args = parser.parse_args()
    if args.command == 'connect':
        return attach(args.scene, args.port)
    if args.command == 'run' and args.steps < 1:
        parser.error('--steps must be positive')
    try:
        scene = load_scene(args.scene)
        export = scene.export()
        if args.command == 'check':
            print(f"sim-scene {export['version']} · {export['name']} · {export['uid']} · {export['grid']['columns']}×{export['grid']['rows']} · {len(export['nodes'])} nodes · rule={export['rule']['type']}")
            return 0
        session, rng = Session(scene), random.Random(args.seed)
        request = session.start(world_state=True)[0]
        decisions = 0
        while decisions < args.steps and request['type'] == 'request':
            choices = {}
            for agent in request['agents']:
                enabled = [row['name'] for row in agent['observation']['actions'] if row['enabled']]
                choices[agent['character']] = rng.choice(enabled)
            request = session.actions(choices)[0]
            decisions += 1
        ended = session.end()[0] if request['type'] == 'request' else request
        print(f"episode {ended['episode']}: {decisions} decisions, tick {Fraction(ended['time'], UNITS_PER_TICK)}, reason={ended['reason']}")
        session.close()
        return 0
    except SceneError as issue:
        parser.exit(1, f'{args.scene}: {issue}\n')


if __name__ == '__main__':
    raise SystemExit(main())
