import json
import math
import pytest
from pysim.json_text import JsonError, loads, dumps


@pytest.mark.parametrize('source', ['null', 'true', 'false', '0', '-0', '42', '-42', '1.25', '2e3', '-1E-2', '[]', '{}', '[1,true,null]', '"中文😀"', '"\\uD83D\\uDE00"', '"\\\"\\\\\\/\\b\\f\\n\\r\\t"'])
def test_standard_json(source):
    assert loads(source) == json.loads(source)


@pytest.mark.parametrize('source', ['', '// comment\n1', '/* comment */1', '[1,]', '{"a":1,}', '{"a":1,"a":2}', '{"a":1,"\\u0061":2}', 'NaN', 'Infinity', '-Infinity', '01', '-01', '+1', '1.', '.1', '1e', '1e+', '1e999', "'text'", '"raw\nline"', '"\x01"', '"\\x20"', '"\\uXYZ0"', '"\\uD800"', '"\\uDC00"', '"\\uD800\\u0041"', '[', '{', '"unfinished', 'true false', '{} trailing', '9223372036854775808', '-9223372036854775809', b'"\xff"', b'"\xc0\xaf"', b'"\xed\xa0\x80"', b'"\xf4\x90\x80\x80"', '\ufeff{}'])
def test_reject_every_strict_rule(source):
    with pytest.raises(JsonError) as issue:
        loads(source)
    assert issue.value.code == 'JSON_SYNTAX'
    assert issue.value.message and issue.value.line >= 1


def test_depth_and_lexical_number_types():
    assert loads('[' * 64 + '0' + ']' * 64)
    with pytest.raises(JsonError, match='64'):
        loads('[' * 65 + '0' + ']' * 65)
    assert type(loads('1.0')) is float
    assert type(loads('1e0')) is float
    assert type(loads('1')) is int
    assert loads('9223372036854775807') == (1 << 63) - 1
    assert loads('-9223372036854775808') == -(1 << 63)
    with pytest.raises(JsonError) as issue:
        loads('{\n"a": [1,\n{"b":1,"b":2}]}')
    assert issue.value.path == 'a[1].b' and issue.value.line == 3


def test_controls_escaping_unicode_and_order():
    value = '中😀' + ''.join(map(chr, range(32))) + r'\v\\v\u0001"/'
    text = dumps({'z': value, 'a': [False, 1, 1.0]})
    assert text == json.dumps({'z': value, 'a': [False, 1, 1.0]}, ensure_ascii=False, separators=(',', ':'))
    assert json.loads(text) == {'z': value, 'a': [False, 1, 1.0]}
    assert loads(text) == {'z': value.replace('\x00', '\ufffd'), 'a': [False, 1, 1.0]}
    assert '\\v' in text and '\\u000b' in text and '\\u0000' in text


@pytest.mark.parametrize('value,expected', [(0.0, '0.0'), (-0.0, '0.0'), (1e15, '1e+15'), (1e-5, '1e-05'), (0.0001, '0.0001'), (1e14, '100000000000000.0'), (1e15 - .25, '999999999999999.7'), (34835025949727.938, '34835025949727.937')])
def test_godot_float_regressions(value, expected):
    assert dumps(value) == expected


@pytest.mark.parametrize('value', [math.nan, math.inf, -math.inf, '\ud800', {'non-json': object()}, {1: 'bad key'}, 1 << 63])
def test_encoder_rejects_non_json_values(value):
    with pytest.raises((ValueError, TypeError)):
        dumps(value)
