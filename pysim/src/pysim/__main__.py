"""Validate an exported scene or play a seeded random protocol episode."""
import argparse
from fractions import Fraction
import random
from . import Session, SceneError, UNITS_PER_TICK, load_scene


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest='command', required=True)
    check = sub.add_parser('check', help='严格校验 sim-scene 导出')
    check.add_argument('scene')
    run = sub.add_parser('run', help='使用随机可用动作运行一个回合')
    run.add_argument('scene')
    run.add_argument('--steps', type=int, default=10)
    run.add_argument('--seed', type=int, default=0)
    args = parser.parse_args()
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
