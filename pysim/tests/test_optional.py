"""The core and its default verification must not require PyTorch."""
import subprocess
import sys
from conftest import ROOT


def test_missing_torch_has_install_hint_and_core_still_runs():
    script = '''
import importlib.abc
import sys
sys.path.insert(0, sys.argv[1])
class NoTorch(importlib.abc.MetaPathFinder):
    def find_spec(self, fullname, path=None, target=None):
        if fullname == 'torch':
            raise ModuleNotFoundError("No module named 'torch'", name='torch')
sys.meta_path.insert(0, NoTorch())
from pysim import Session, load_scene
assert 'torch' not in sys.modules
try:
    import pysim.rl
except ImportError as error:
    assert 'uv sync --project pysim --extra torch' in str(error)
else:
    raise AssertionError('Expected optional dependency hint')
s = Session(load_scene(sys.argv[2]))
assert s.start()[0]['type'] == 'request'
assert s.actions({id: 'wait' for id in s.controlled})[0]['time'] > 0
'''
    result = subprocess.run([sys.executable, '-I', '-c', script, str(ROOT / 'pysim/src'), str(ROOT / 'pysim/examples/fps.simscene.json')], capture_output=True, text=True, timeout=15)
    assert result.returncode == 0, result.stdout + result.stderr
