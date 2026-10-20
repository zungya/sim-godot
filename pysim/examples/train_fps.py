"""Small masked actor-critic example; the simulation itself has no reward."""
from collections import deque
import argparse
import csv
import json
from pathlib import Path
import time
import torch
from torch import nn
from pysim import load_scene
from pysim.rl import ACTIONS, BatchEnv


def fps_reward(context):
    """Example only: damage +1, enemy elimination +3, own hit -.2/death -2."""
    rewards = [-0.01 * (context.message['time'] - context.previous['time']) / 60 for _ in context.controlled]
    for event in context.world['events']:
        if event['kind'] == 'action':
            if event['actor'] in context.controlled and not event['success']:
                rewards[context.controlled.index(event['actor'])] -= 0.05
            if event['action'] == 'attack' and event['success']:
                if event['actor'] in context.controlled: rewards[context.controlled.index(event['actor'])] += 1
                if event['target'] in context.controlled: rewards[context.controlled.index(event['target'])] -= 0.2
        elif event['kind'] == 'eliminated':
            if event['actor'] in context.controlled: rewards[context.controlled.index(event['actor'])] -= 2
            if event['by'] in context.controlled: rewards[context.controlled.index(event['by'])] += 3
    return rewards


class Policy(nn.Module):
    def __init__(self, observation):
        super().__init__()
        size = observation.grid[0, 0].numel() + observation.features.shape[-1]
        self.body = nn.Sequential(nn.Linear(size, 64), nn.Tanh(), nn.Linear(64, 64), nn.Tanh())
        self.actor, self.critic = nn.Linear(64, len(ACTIONS)), nn.Linear(64, 1)

    def forward(self, observation):
        x = torch.cat((observation.grid.flatten(2), observation.features), dim=-1)
        x = self.body(x)
        return self.actor(x), self.critic(x).squeeze(-1)


def select(model, observation, *, greedy=False):
    logits, values = model(observation)
    active = observation.needs_action
    distribution = torch.distributions.Categorical(logits=logits[active].masked_fill(~observation.action_mask[active], -1e9))
    chosen = distribution.logits.argmax(-1) if greedy else distribution.sample()
    actions = torch.full(active.shape, -1, dtype=torch.int64, device=values.device)
    log_probs, entropy = torch.zeros_like(values), torch.zeros_like(values)
    actions[active] = chosen
    log_probs[active], entropy[active] = distribution.log_prob(chosen), distribution.entropy()
    return actions, log_probs, entropy, values


def synchronize(device):
    if torch.device(device).type == 'mps': torch.mps.synchronize()
    elif torch.device(device).type == 'cuda': torch.cuda.synchronize(device)


@torch.no_grad()
def evaluate(scene, device, *, model=None, episodes=128, max_time=300, seed=19):
    torch.manual_seed(seed)
    env = BatchEnv(scene, min(32, episodes), device=device, max_time=max_time, reward=fps_reward)
    observation = env.observe()
    totals = torch.zeros((env.num_envs, env.num_agents), device=device)
    returns, natural, truncated = [], 0, 0
    while len(returns) < episodes:
        if model is None:
            actions = torch.full(observation.needs_action.shape, -1, dtype=torch.int64, device=device)
            actions[observation.needs_action] = torch.multinomial(observation.action_mask[observation.needs_action].float(), 1).squeeze(-1)
        else: actions = select(model, observation, greedy=True)[0]
        result = env.step(actions)
        totals += result.rewards
        done = result.terminated | result.truncated
        finished = done.nonzero().flatten().cpu().tolist()[:episodes - len(returns)]
        returns.extend(totals[finished].sum(-1).cpu().tolist())
        natural += int(result.terminated[finished].sum().item())
        truncated += int(result.truncated[finished].sum().item())
        totals[done] = 0
        observation = result.observation
    env.close()
    scores = torch.tensor(returns[:episodes])
    return {'episodes': episodes, 'mean_return': scores.mean().item(), 'std_return': scores.std(unbiased=False).item(),
            'natural_ends': natural, 'time_limits': truncated}


def train(scene, *, device='cpu', updates=150, num_envs=16, rollout=8, seed=7, max_time=300, evaluation_episodes=128):
    torch.set_num_threads(1)
    torch.manual_seed(seed)
    baseline = evaluate(scene, device, episodes=evaluation_episodes, max_time=max_time, seed=seed + 1)
    torch.manual_seed(seed)
    env = BatchEnv(scene, num_envs, device=device, max_time=max_time, reward=fps_reward)
    observation = env.observe()
    model = Policy(observation).to(device)
    initial = [p.detach().clone() for p in model.parameters()]
    optimizer = torch.optim.Adam(model.parameters(), lr=0.001)
    totals = torch.zeros((num_envs, env.num_agents), device=device)
    recent, curve, episodes, decisions = deque(maxlen=100), [], 0, 0
    synchronize(device)
    started = time.perf_counter()
    for update in range(updates):
        samples = []
        for _ in range(rollout):
            actions, log_probs, entropy, values = select(model, observation)
            result = env.step(actions)
            done = result.terminated | result.truncated
            samples.append((log_probs, entropy, values, result.rewards, done, observation.needs_action))
            decisions += int(observation.needs_action.sum().item())
            totals += result.rewards
            recent.extend(totals[done].sum(-1).detach().cpu().tolist())
            episodes += int(done.sum().item())
            totals[done] = 0
            observation = result.observation
        returns = model(observation)[1].detach()
        losses = []
        for log_probs, entropy, values, reward, done, active in reversed(samples):
            returns = reward + 0.97 * (~done).unsqueeze(-1) * returns
            advantage = returns - values
            loss = -log_probs * advantage.detach() + 0.5 * advantage.square() - 0.01 * entropy
            losses.append(loss[active].mean())
        loss = torch.stack(losses).mean()
        optimizer.zero_grad()
        loss.backward()
        torch.nn.utils.clip_grad_norm_(model.parameters(), 1)
        optimizer.step()
        curve.append({'update': update + 1, 'episodes': episodes, 'mean_return_100': sum(recent) / len(recent) if recent else None, 'loss': loss.item()})
    synchronize(device)
    elapsed = time.perf_counter() - started
    delta = sum((a - b).abs().sum().item() for a, b in zip(initial, model.parameters()))
    env.close()
    trained = evaluate(scene, device, model=model, episodes=evaluation_episodes, max_time=max_time, seed=seed + 1)
    return model, {'torch': torch.__version__, 'device': device, 'seed': seed, 'updates': updates, 'num_envs': num_envs,
                   'rollout': rollout, 'max_time': max_time, 'decisions': decisions, 'seconds': elapsed,
                   'decisions_per_second': decisions / elapsed, 'parameter_delta_l1': delta,
                   'random_policy': baseline, 'trained_greedy_policy': trained, 'curve': curve}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--scene', type=Path, default=Path(__file__).with_name('fps.simscene.json'))
    parser.add_argument('--device', choices=['cpu', 'mps', 'cuda'], default='cpu')
    parser.add_argument('--updates', type=int, default=150)
    parser.add_argument('--envs', type=int, default=16)
    parser.add_argument('--rollout', type=int, default=8)
    parser.add_argument('--seed', type=int, default=7)
    parser.add_argument('--max-ticks', type=int, default=5)
    parser.add_argument('--evaluation-episodes', type=int, default=128)
    parser.add_argument('--output', type=Path, default=Path('.godot/pysim-rl/training.json'))
    args = parser.parse_args()
    if min(args.updates, args.envs, args.rollout, args.max_ticks, args.evaluation_episodes) < 1: parser.error('counts and max-ticks must be positive')
    model, result = train(load_scene(args.scene), device=args.device, updates=args.updates, num_envs=args.envs,
                          rollout=args.rollout, seed=args.seed, max_time=args.max_ticks * 60, evaluation_episodes=args.evaluation_episodes)
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(result, ensure_ascii=False, indent=2) + '\n')
    with args.output.with_suffix('.csv').open('w', newline='') as file:
        writer = csv.DictWriter(file, fieldnames=['update', 'episodes', 'mean_return_100', 'loss'])
        writer.writeheader()
        writer.writerows(result['curve'])
    torch.save(model.state_dict(), args.output.with_suffix('.pt'))
    print(json.dumps({k: v for k, v in result.items() if k != 'curve'}, ensure_ascii=False))


if __name__ == '__main__': main()
