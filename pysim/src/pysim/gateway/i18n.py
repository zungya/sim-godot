"""Language-independent UI messages. Protocol lines, records and CLI output never use them."""
from importlib.resources import files
import json
import re

LANGUAGES = ('en', 'zh_CN')
CATALOG = json.loads(files(__package__).joinpath('static/zh_CN.json').read_text(encoding='utf-8'))


def text(id, *args):
    return {'id': id, 'args': list(args)}


def joined(parts, separator=' · '):
    return {'join': parts, 'separator': separator}


def render(value, language='en'):
    """Reference renderer used by Python tests and to keep the English UI fields readable."""
    if not isinstance(value, dict): return str(value)
    if 'join' in value: return value['separator'].join(render(part, language) for part in value['join'])
    template = CATALOG.get(value['id'], value['id']) if language == 'zh_CN' else value['id']
    return template % tuple(render(arg, language) if isinstance(arg, dict) else arg for arg in value['args']) if value['args'] else template


# Only the explicit UI error boundary uses this matcher, never names, JSON or protocol summaries.
_PATTERNS = []
for _id in CATALOG:
    if '%s' in _id:
        _PATTERNS.append((_id, re.compile('^' + '(.*?)'.join(re.escape(part) for part in _id.split('%s')) + '$', re.S)))
_PATTERNS.sort(key=lambda item: len(item[0].replace('%s', '')), reverse=True)
_PREFIXES = sorted((id for id in CATALOG if id.endswith(': ')), key=len, reverse=True)


def explain(english):
    if english == '': return ''
    if english in CATALOG: return text(english)
    for id, pattern in _PATTERNS:
        match = pattern.fullmatch(english)
        if match:
            args = list(match.groups())
            if id == '%s (line %s)': args[0] = explain(args[0])
            if id in ('Line %s: %s', 'Port %s is active but was not saved: %s', 'Cannot save language: %s'):
                args[-1] = explain(args[-1])
            return text(id, *args)
    for id in _PREFIXES:
        if english.startswith(id): return joined([text(id), english[len(id):]], '')
    return english
