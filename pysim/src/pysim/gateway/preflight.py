"""Conservative inference over the two ordered v5 streams."""
from ..protocol import error


class Preflight:
    def __init__(self):
        self.episode = self.request_episode = 0
        self.ended = self.closed = self.keeps_ended_link = False
        self.possible_close = None
        self._reset_counts()

    def _reset_counts(self):
        self.actions = self.advances = self.action_errors = self.action_only_errors = 0
        self.other_inputs = self.replies = 0
        self.had_agents = False

    @property
    def waiting(self):
        return (self.request_episode == self.episode and self.had_agents
                and self.actions == self.advances + self.action_errors
                and not (self.ended or self.closed or self.possible_close is not None))

    def sent(self, kind):
        """kind is None for a line that fails the protocol's text or field checks."""
        if self.closed:
            return
        if kind == 'close':
            self.closed = True
        elif (kind == 'start' and not self.episode) or (kind == 'reset' and self.episode):
            self.episode += 1
            self.ended = False
            self._reset_counts()
        elif kind == 'end' and self.episode and not self.ended:
            self._ended(self.episode)
        elif kind == 'actions' and self.episode and not self.ended:
            self.actions += 1
        else:
            self.other_inputs += 1

    def _ended(self, episode):
        if episode == self.episode:
            self.ended = True
        # The editor closes after end/elimination; a CLI host keeps processing.
        if not self.keeps_ended_link and self.possible_close is None:
            self.possible_close = episode

    def received(self, message):
        kind = message.get('type')
        episode = message.get('episode')
        if kind == 'request' and type(episode) is int and isinstance(message.get('agents'), list):
            if self.possible_close is not None and episode > self.possible_close:
                self.keeps_ended_link, self.possible_close = True, None
            if episode < self.episode:
                return
            self.episode = episode
            if self.request_episode == episode and self.had_agents:
                # Another request in this episode requires a prior successful answer.
                self.advances += 1
            self.request_episode = episode
            self.had_agents = bool(message['agents'])
        elif kind == 'ended':
            if message.get('reason') == 'editor':
                self.closed = True
            elif type(episode) is int:
                self._ended(episode)
        elif kind in ('error', 'observation'):
            if kind == 'error' and message.get('code') == 'episode_ended':
                self.keeps_ended_link, self.possible_close = True, None
            if self.request_episode == self.episode and not self.ended:
                self.replies += 1
                if kind == 'error' and message.get('code') in ('missing_actions', 'invalid_action'):
                    self.action_only_errors += 1
                # Each non-action input accounts for at most one reply. Any excess
                # replies must be rejected actions. A later send cannot explain an
                # earlier reply, so this lower bound can only increase.
                self.action_errors = max(self.action_errors, self.action_only_errors, self.replies - self.other_inputs)

    def check(self, message, issue, pending, actors):
        if self.closed or self.possible_close is not None:
            return None
        if issue:
            return issue
        kind = message['type']
        if kind not in ('actions', 'observe'):
            return None
        if not self.episode:
            return error('not_started', 'Send start first.')
        if self.ended:
            return error('episode_ended', 'The episode has ended; only reset or close is accepted.')
        if kind != 'actions' or not self.waiting:
            return None
        actions = message['actions']
        for actor in actions:
            if actor not in actors:
                return error('unknown_character', 'Unknown character: ' + actor)
        agents = {agent['character']: agent['observation']['actions'] for agent in pending['agents']}
        if actions.keys() != agents.keys():
            return error('missing_actions', 'actions must cover exactly all characters in the current request.')
        for actor, available in agents.items():
            choice = actions[actor]
            row = next((row for row in available if row['name'] == choice), None)
            if row is None:
                return error('invalid_action', f'Action {choice} is not listed in the Action list for {actor}.')
            if not row['enabled']:
                return error('invalid_action', f'Action {choice} is currently unavailable for {actor}.')
        return None
