"""Trusted interaction rules; scheduling, removal and detection stay in the kernel."""
from .cells import MOVES, contains


class NoneRule:
    def setup(self, kernel): pass
    def actions(self, kernel, actor): return []
    def after_action(self, kernel, actor, action, destination): pass
    def after_time(self, kernel): pass
    def character_fields(self, actor, scope): return {}


class CaptureRule(NoneRule):
    def __init__(self, settings):
        self.catcher = settings['catcher']

    def after_action(self, kernel, actor, action, destination):
        if action not in (*MOVES, 'jump') or not contains(kernel.size, destination):
            return
        moving = kernel.properties(actor)
        for node in kernel.nodes.values():
            p = node['properties']
            if node['type'] != 'character' or not kernel.exists(node['id']) or p['faction'] == moving['faction'] or p['position'] != destination:
                continue
            if moving['faction'] == self.catcher:
                kernel.eliminate(node['id'], actor, 'capture', f"\"{moving['name']}\" captured \"{p['name']}\"; the target is eliminated")
            else:
                kernel.eliminate(actor, node['id'], 'capture', f"\"{moving['name']}\" was captured by \"{p['name']}\" and is eliminated")
                return


class FpsRule(NoneRule):
    ACTION = 'attack'

    def __init__(self, settings):
        self.settings = settings.copy()
        self.health, self.by = {}, {}

    def setup(self, kernel):
        self.health = {actor: self.settings['health'] for actor in kernel.actors}

    def actions(self, kernel, actor):
        p, visible = kernel.properties(actor), kernel.vision_cells(actor)
        target, distance = '', 2147483647
        for node in kernel.nodes.values():
            other = node['properties']
            if node['type'] != 'character' or not kernel.exists(node['id']) or other['faction'] == p['faction'] or other['position'] not in visible:
                continue
            candidate = abs(other['position'][0] - p['position'][0]) + abs(other['position'][1] - p['position'][1])
            if candidate < distance:
                target, distance = node['id'], candidate
        return [{'name': self.ACTION, 'cost': self.settings['attack_quota'], 'enabled': bool(target), 'reason_code': '' if target else 'no_target', 'target': {'id': target} if target else {}}]

    def complete_action(self, kernel, actor, action, target):
        if not kernel.exists(target['id']):
            return {'success': False, 'reason': 'target_missing'}
        previous = self.health[target['id']]
        self.health[target['id']] = max(0, previous - self.settings['attack_damage'])
        if previous > 0 and self.health[target['id']] == 0:
            self.by[target['id']] = actor
        return {'success': True}

    def after_time(self, kernel):
        for actor in kernel.actors:
            if kernel.exists(actor) and self.health[actor] == 0:
                by = self.by[actor]
                kernel.eliminate(actor, by, 'health', f"\"{kernel.properties(actor)['name']}\" was defeated by \"{kernel.properties(by)['name']}\" and is eliminated", detect=False)

    def character_fields(self, actor, scope):
        return {'health': self.health[actor]}


def create_rule(settings):
    return {'none': lambda _: NoneRule(), 'capture': CaptureRule, 'fps': FpsRule}[settings['type']](settings)
