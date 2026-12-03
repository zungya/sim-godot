"""The panel's local settings file, separate from the editor's settings."""
import json
from pathlib import Path
import tempfile

DEFAULT_EXTERNAL_PORT = 5578
LANGUAGES = ('en', 'zh_CN')
DEFAULTS = {'external_port': DEFAULT_EXTERNAL_PORT, 'language': 'en'}


def valid_port(value):
    return type(value) is int and 1 <= value <= 65535


def _invalid_constant(value):
    raise ValueError(f'Invalid JSON constant: {value}')


def _read(path):
    try:
        return json.loads(path.read_text(encoding='utf-8'), parse_constant=_invalid_constant)
    except FileNotFoundError:
        return {}


def load(path):
    if path is None:
        return DEFAULTS.copy(), []
    try:
        value = _read(path)
    except (OSError, ValueError, RecursionError) as issue:
        return DEFAULTS.copy(), [f'Cannot read settings; using the default port: {issue}']
    if type(value) is not dict:
        return DEFAULTS.copy(), ['Settings must be a JSON object; using the default port.']
    messages = []
    port = value.get('external_port', DEFAULT_EXTERNAL_PORT)
    if not valid_port(port):
        messages.append('external_port must be an integer from 1 to 65535; using the default port.')
        port = DEFAULT_EXTERNAL_PORT
    language = value.get('language', 'en')
    if language not in LANGUAGES:
        messages.append('language must be en or zh_CN; using English.')
        language = 'en'
    return {'external_port': port, 'language': language}, messages + _unknown_keys(value)


def _unknown_keys(value):
    return [f'Ignoring unregistered setting {json.dumps(key, ensure_ascii=True)}.' for key in sorted(value.keys() - DEFAULTS.keys())]


def save(path, port):
    return _save(path, {'external_port': port})


def save_language(path, language):
    return _save(path, {'language': language})


def _save(path, updates):
    try:
        value = _read(path)
    except (OSError, ValueError, RecursionError) as issue:
        raise ValueError(f'Cannot read existing settings; repair or remove the settings file first: {issue}') from issue
    if type(value) is not dict:
        value = {}
    value.update(updates)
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
