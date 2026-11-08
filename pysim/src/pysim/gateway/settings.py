"""The panel's local settings file, separate from the editor's settings."""
import json
from pathlib import Path
import tempfile

DEFAULT_EXTERNAL_PORT = 5578


def valid_port(value):
    return type(value) is int and 1 <= value <= 65535


def _invalid_constant(value):
    raise ValueError(f'无效 JSON 常量：{value}')


def _read(path):
    try:
        return json.loads(path.read_text(encoding='utf-8'), parse_constant=_invalid_constant)
    except FileNotFoundError:
        return {}


def load(path):
    if path is None:
        return DEFAULT_EXTERNAL_PORT, []
    try:
        value = _read(path)
    except (OSError, ValueError, RecursionError) as issue:
        return DEFAULT_EXTERNAL_PORT, [f'无法读取设置，使用默认端口：{issue}']
    if type(value) is not dict:
        return DEFAULT_EXTERNAL_PORT, ['设置顶层必须是 JSON 对象，使用默认端口。']
    messages = []
    port = value.get('external_port', DEFAULT_EXTERNAL_PORT)
    if not valid_port(port):
        messages.append('external_port 必须是 1–65535 的整数，使用默认端口。')
        port = DEFAULT_EXTERNAL_PORT
    return port, messages + _unknown_keys(value)


def _unknown_keys(value):
    return [f'忽略未登记设置 {json.dumps(key, ensure_ascii=True)}。' for key in sorted(value.keys() - {'external_port'})]


def save(path, port):
    try:
        value = _read(path)
    except (OSError, ValueError, RecursionError) as issue:
        raise ValueError(f'无法读取原设置，请先修复或删除设置文件：{issue}') from issue
    if type(value) is not dict:
        value = {}
    value['external_port'] = port
    path.parent.mkdir(parents=True, exist_ok=True)
    temporary = None
    try:
        with tempfile.NamedTemporaryFile(mode='w', encoding='utf-8', dir=path.parent, delete=False) as stream:
            temporary = Path(stream.name)
            json.dump(value, stream, indent=2, allow_nan=False)
            stream.write('\n')
        temporary.replace(path)
    finally:
        if temporary is not None:
            temporary.unlink(missing_ok=True)
    return _unknown_keys(value)
