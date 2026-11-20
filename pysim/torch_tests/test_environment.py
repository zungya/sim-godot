from copy import deepcopy
import random
import pytest
import torch
from pysim import Scene, Session
from pysim import observation as projection
from pysim.rl import ACTIONS, ACTION_INDEX, BatchEnv, ObservationEncoder
from conftest import mixed_scene


def test_behavior_opponent_and_auto_reset_match_independent_sessions(example_scene, device):
    env = BatchEnv(example_scene, 4, device=device, max_time=300, auto_reset=True)
    peers = [Session(example_scene) for _ in range(4)]
    requests = [s.start(True)[0] for s in peers]
    rng = random.Random(819)
    for step in range(30):
        choices = [{a['character']: rng.choice([r['name'] for r in a['observation']['actions'] if r['enabled']]) for a in request['agents']} for request in requests]
        result = env.step(torch.tensor([[ACTION_INDEX[c['character']]] for c in choices], dtype=torch.int64, device=device))
        for i, (peer, chosen) in enumerate(zip(peers, choices)):
            message = peer.actions(chosen)[0]
            world = message['world']
            natural = message['type'] == 'ended'
            cut = not natural and message['time'] == 300
            if cut: message = peer.end()[0]
            assert result.infos[i]['message'] == message
            assert result.infos[i]['world'] == world
            assert result.terminated[i].item() == natural and result.truncated[i].item() == cut
            if natural or cut:
                requests[i] = peer.reset()[0]
                assert result.infos[i]['reset_message'] == requests[i]
            else: requests[i] = message
    assert (env.observe().episode > 1).all()


def test_capture_removes_only_caught_slot_and_matches_sessions(device):
    raw = mixed_scene().export()
    raw['rule'] = {'type': 'capture', 'catcher': 'red'}
    for node in raw['nodes']: node['properties']['quota'] = 1
    scene = Scene(raw)
    env = BatchEnv(scene, 2, device=device, auto_reset=False)
    peers = [Session(scene), Session(scene)]
    for peer in peers: peer.start(True)
    choices = [{'c0': 'right', 'c1': 'wait', 'c2': 'wait'}, {'c0': 'wait', 'c1': 'left', 'c2': 'wait'}]
    result = env.step(torch.tensor([[ACTION_INDEX[c[id]] for id in env.controlled] for c in choices], dtype=torch.int64, device=device))
    assert [i['message'] for i in result.infos] == [p.actions(c)[0] for p, c in zip(peers, choices)]
    assert result.observation.present.cpu().tolist() == [[True, False, True]] * 2
    assert result.observation.needs_action.cpu().tolist() == [[True, False, True]] * 2


def test_mixed_quotas_match_independent_sessions_and_slot_masks(device):
    scene = mixed_scene()
    env = BatchEnv(scene, 3, device=device, auto_reset=False)
    peers = [Session(scene) for _ in range(3)]
    requests = [s.start(True)[0] for s in peers]
    assert env.controlled == ('c0', 'c1', 'c2')
    rng = random.Random(307)
    for step in range(24):
        before = env.observe()
        actions = torch.full((3, 3), -1, dtype=torch.int64, device=device)
        selected = []
        for i, request in enumerate(requests):
            choices = {}
            for agent in request['agents']:
                id, observation = agent['character'], agent['observation']
                slot = env.controlled.index(id)
                assert before.needs_action[i, slot]
                encoded = ObservationEncoder(scene, id).encode(observation, elapsed=agent['elapsed'])
                assert torch.equal(before.grid[i, slot].cpu(), encoded.grid)
                assert torch.equal(before.features[i, slot].cpu(), encoded.features)
                assert torch.equal(before.action_mask[i, slot].cpu(), encoded.action_mask)
                choices[id] = rng.choice([a['name'] for a in observation['actions'] if a['enabled']])
                actions[i, slot] = ACTION_INDEX[choices[id]]
            assert before.needs_action[i].sum() == len(choices)
            selected.append(choices)
        result = env.step(actions)
        requests = [s.actions(choices)[0] for s, choices in zip(peers, selected)]
        assert [i['message'] for i in result.infos] == requests
        assert [i['world'] for i in result.infos] == [r['world'] for r in requests]
        assert result.observation.present.all() and not result.terminated.any() and not result.truncated.any()
        assert result.rewards.sum() == 0
    # Resetting one copy cannot change another copy's world or episode.
    prior = env.info()
    env.reset([1])
    assert env.info()[0] == prior[0] and env.info()[2] == prior[2]
    assert env.observe().episode.cpu().tolist() == [1, 2, 1]


def test_rejected_masked_batch_is_atomic_and_inactive_slots_need_sentinel(device):
    env = BatchEnv(mixed_scene(), 2, device=device, auto_reset=False)
    baseline = env.info()
    invalid = torch.full((2, 3), ACTION_INDEX['wait'], dtype=torch.int64, device=device)
    invalid[1, 2] = ACTION_INDEX['attack']
    with pytest.raises(ValueError, match='masked action'): env.step(invalid)
    assert env.info() == baseline
    invalid[1, 2] = 9
    with pytest.raises(ValueError, match='outside'): env.step(invalid)
    with pytest.raises(ValueError, match='int64'): env.step(invalid.float())
    with pytest.raises(ValueError, match='shape'): env.step(invalid[:, :2])
    env.step(torch.full((2, 3), ACTION_INDEX['wait'], dtype=torch.int64, device=device))
    # The quota-5 actor is due at 12; the other two remain present but busy.
    assert env.observe().needs_action.cpu().tolist() == [[False, False, True]] * 2
    old = env.info()
    with pytest.raises(ValueError, match='must be -1'): env.step(invalid)
    assert env.info() == old
    with pytest.raises(ValueError, match='indices'): env.reset([0, 0])
    assert env.info() == old


def test_exact_time_limit_between_decisions_keeps_final_events_and_observation(device):
    scene = mixed_scene()
    env = BatchEnv(scene, 2, device=device, max_time=7, auto_reset=True)
    peers = [Session(scene) for _ in range(2)]
    for s in peers: s.start(True)
    result = env.step(torch.full((2, 3), ACTION_INDEX['wait'], dtype=torch.int64, device=device))
    for i, s in enumerate(peers):
        s.receive({'type': 'actions', 'actions': {id: 'wait' for id in s.controlled}})
        s.kernel.advance_to(7)
        ended = s.end()[0]
        assert result.infos[i]['message'] == ended
        assert result.infos[i]['world'] == {'events': projection.world_events(s.kernel, 0), 'state': projection.world_state(s.kernel)}
        final = result.infos[i]['final_observation']
        assert final.time.item() == 7 and final.present.all() and not final.needs_action.any()
        assert final.features[0, 0, 0].item() == pytest.approx(7 / 60)
    assert result.truncated.all() and not result.terminated.any()
    assert result.observation.time.cpu().tolist() == [0, 0] and result.observation.episode.cpu().tolist() == [2, 2]


def test_time_limit_preserves_automatic_actions_before_external_request(example_scene, device):
    raw = example_scene.export()
    next(n['properties'] for n in raw['nodes'] if n['id'] == 'character_2')['quota'] = 5
    scene = Scene(raw)
    env = BatchEnv(scene, 1, device=device, max_time=25, auto_reset=False)
    peer = Session(scene)
    peer.start(True)
    result = env.step(torch.tensor([[ACTION_INDEX['wait']]], dtype=torch.int64, device=device))
    peer.receive({'type': 'actions', 'actions': {'character': 'wait'}})
    peer.kernel.advance_to(25)
    assert result.infos[0]['message'] == peer.end()[0]
    assert result.infos[0]['world'] == {'events': projection.world_events(peer.kernel, 0), 'state': projection.world_state(peer.kernel)}
    assert [e['time'] for e in result.infos[0]['world']['events']] == [12, 24]
    assert result.truncated.item() and not result.terminated.item()
    assert result.observation.features[0, 0, 5].item() == pytest.approx(2 / 3)


def test_partial_elimination_stable_slots_reward_and_reset(device):
    raw = mixed_scene('fps').export()
    for n in raw['nodes']: n['properties']['quota'] = 1
    scene = Scene(raw)
    contexts = []
    def reward(context):
        contexts.append(context)
        reward = [sum(e['kind'] == 'eliminated' and e['by'] == id for e in context.world['events']) for id in context.controlled]
        context.world['events'].clear()  # Cannot mutate the returned world or live frame.
        return torch.tensor(reward, device=device, dtype=torch.float32)
    env = BatchEnv(scene, 2, device=device, reward=reward, auto_reset=False)
    result = env.step(torch.tensor([[8, 4, 4], [4, 8, 4]], dtype=torch.int64, device=device))
    assert result.observation.present.cpu().tolist() == [[True, False, True], [False, True, True]]
    assert result.observation.needs_action.cpu().tolist() == [[True, False, True], [False, True, True]]
    assert result.rewards.cpu().tolist() == [[1, 0, 0], [0, 1, 0]]
    assert result.infos[0]['world']['events']
    assert not result.observation.action_mask[0, 1].any() and result.observation.grid[0, 1].sum() == 0
    env.reset()
    assert env.observe().present.all() and env.observe().episode.cpu().tolist() == [2, 2]


@pytest.mark.parametrize('auto_reset', [False, True])
def test_natural_end_takes_priority_over_limit_and_preserves_terminal_state(example_scene, device, auto_reset):
    raw = example_scene.export()
    raw['rule']['health'] = 1
    raw['nodes'] = [n for n in raw['nodes'] if n['type'] == 'character']
    for n in raw['nodes']: n['properties'].update(controller='formatInput', behavior='')
    scene = Scene(raw)
    env = BatchEnv(scene, 2, device=device, auto_reset=auto_reset, max_time=60)
    peers = [Session(scene) for _ in range(2)]
    for s in peers: s.start(True)
    result = env.step(torch.full((2, 2), ACTION_INDEX['attack'], dtype=torch.int64, device=device))
    assert [i['message'] for i in result.infos] == [s.actions({id: 'attack' for id in s.controlled})[0] for s in peers]
    assert result.terminated.all() and not result.truncated.any()
    if auto_reset:
        assert result.observation.present.all() and result.observation.episode.cpu().tolist() == [2, 2]
        for info in result.infos:
            assert not info['final_observation'].present.any()
            assert info['reset_message']['time'] == 0
    else:
        assert not result.observation.present.any()
        repeated = env.step(torch.full((2, 2), -1, dtype=torch.int64, device=device))
        assert repeated.rewards.sum() == 0 and repeated.terminated.all()
        assert all(i['message'] is None and i['world']['events'] == [] and not i['advanced'] for i in repeated.infos)
    env.close()
    with pytest.raises(RuntimeError, match='closed'): env.step(torch.full((2, 2), -1, dtype=torch.int64))


def test_per_slot_seeded_wander_and_atomic_reset(device):
    from conftest import node

    raw = mixed_scene().export()
    raw['nodes'][2]['properties'].update(controller='behaviorTree', behavior='behaviorTree',
                                          wander_area='area', wander_inertia=65, quota=1)
    raw['nodes'].extend([
        node('behaviorTree', 'behaviorTree', root={'type': 'wander'}),
        node('area', 'area', cells=[[x, y] for y in range(1, 5) for x in range(1, 5)]),
    ])
    scene = Scene(raw)
    env = BatchEnv(scene, 2, device=device, auto_reset=False, seed=[0, 2147483647])
    peers = [Session(scene), Session(scene)]
    for peer, seed in zip(peers, [0, 2147483647]):
        peer.start(True, seed=seed)

    def check_steps():
        for _ in range(12):
            choices = [{a: 'wait' for a in peer.pending} for peer in peers]
            actions = [[ACTION_INDEX['wait'] if a in row else -1 for a in env.controlled] for row in choices]
            result = env.step(torch.tensor(actions, device=device))
            assert [row['message'] for row in result.infos] == [p.actions(c)[0] for p, c in zip(peers, choices)]

    try:
        check_steps()
        before = env.info()
        with pytest.raises(ValueError, match=r'seed\[1\]'):
            env.reset(seed=[3, True])
        assert env.info() == before
        with pytest.raises(ValueError, match='one entry'):
            env.reset([1], seed=[0, 1])
        env.reset([1, 0], seed=[123, 321])
        peers[1].reset(seed=123)
        peers[0].reset(seed=321)
        check_steps()
    finally:
        env.close()
