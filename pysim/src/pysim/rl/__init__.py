"""Optional tensor adaptation; importing pysim itself never imports torch."""
try:
    import torch
except ModuleNotFoundError as issue:
    if issue.name != 'torch':
        raise
    raise ImportError('pysim.rl requires the optional PyTorch dependency; run uv sync --project pysim --extra torch, or install pysim[torch].') from None

from .encoding import ACTIONS, ACTION_INDEX, CHANNELS, FEATURES, EncodedObservation, ObservationEncoder
from .environment import BatchEnv, ObservationBatch, RewardContext, StepResult

__all__ = ['ACTIONS', 'ACTION_INDEX', 'CHANNELS', 'FEATURES', 'EncodedObservation',
           'ObservationEncoder', 'BatchEnv', 'ObservationBatch', 'RewardContext', 'StepResult']
