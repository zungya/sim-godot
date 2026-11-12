"""Strict JSON grammar and ordered, Godot-compatible JSON output."""
import json
import math
import re
from ._numbers import float_text


class JsonError(ValueError):
    code = "JSON_SYNTAX"

    def __init__(self, message, path="", line=1):
        self.message, self.path, self.line = message, path, line
        super().__init__(f"{path or '$'} (line {line}): {message}")


class _Reader:
    def __init__(self, source):
        self.source, self.pos, self.path = source, 0, ""

    def fail(self, message):
        raise JsonError(message, self.path, self.source.count('\n', 0, self.pos) + 1)

    def peek(self):
        return self.source[self.pos:self.pos + 1]

    def space(self):
        while self.peek() in (' ', '\t', '\r', '\n'):
            self.pos += 1

    def value(self, depth=0, path=""):
        self.path = path
        self.space()
        token = self.peek()
        if token in ('{', '['):
            if depth == 64:
                self.fail("JSON 嵌套不能超过 64 层")
            self.pos += 1
            return self.object(depth + 1, path) if token == '{' else self.array(depth + 1, path)
        if token == '"':
            return self.string()
        if token == '-' or '0' <= token <= '9':
            return self.number()
        for literal, value in [('true', True), ('false', False), ('null', None)]:
            if self.source.startswith(literal, self.pos):
                self.pos += len(literal)
                return value
        self.fail("此处应为 JSON 值")

    def object(self, depth, path):
        result = {}
        self.space()
        if self.peek() == '}':
            self.pos += 1
            return result
        while True:
            if self.peek() != '"':
                self.fail("对象键必须使用双引号")
            key = self.string()
            if key in result:
                self.fail("对象键重复：" + key)
            self.space()
            if self.peek() != ':':
                self.fail("对象键后缺少冒号")
            self.pos += 1
            result[key] = self.value(depth, key if not path else path + '.' + key)
            self.space()
            if self.peek() == '}':
                self.pos += 1
                return result
            if self.peek() != ',':
                self.fail("此处应为逗号或右花括号")
            self.pos += 1
            self.space()

    def array(self, depth, path):
        result = []
        self.space()
        if self.peek() == ']':
            self.pos += 1
            return result
        while True:
            result.append(self.value(depth, f'{path}[{len(result)}]'))
            self.space()
            if self.peek() == ']':
                self.pos += 1
                return result
            if self.peek() != ',':
                self.fail("此处应为逗号或右方括号")
            self.pos += 1

    def hex4(self):
        digits = self.source[self.pos:self.pos + 4]
        if len(digits) != 4:
            self.fail("Unicode 转义不完整")
        if any(c not in '0123456789abcdefABCDEF' for c in digits):
            self.fail("Unicode 转义无效")
        self.pos += 4
        return int(digits, 16)

    def string(self):
        start = self.pos
        self.pos += 1
        while self.pos < len(self.source):
            token = self.peek()
            if token == '"':
                self.pos += 1
                # Godot String's existing NUL decoding maps it to U+FFFD.
                return json.loads(self.source[start:self.pos]).replace('\x00', '\ufffd')
            if ord(token) < 32:
                self.fail("字符串中不能包含未转义的控制字符")
            if 0xd800 <= ord(token) <= 0xdfff:
                self.fail("Unicode 代理项无效")
            self.pos += 1
            if token != '\\':
                continue
            escape = self.peek()
            self.pos += 1
            if escape == 'u':
                code = self.hex4()
                if 0xd800 <= code <= 0xdbff:
                    if self.source[self.pos:self.pos + 2] != '\\u':
                        self.fail("Unicode 高代理项后必须有低代理项")
                    self.pos += 2
                    low = self.hex4()
                    if not 0xdc00 <= low <= 0xdfff:
                        self.fail("Unicode 低代理项无效")
                elif 0xdc00 <= code <= 0xdfff:
                    self.fail("Unicode 低代理项缺少对应的高代理项")
            elif escape not in ('"', '\\', '/', 'b', 'f', 'n', 'r', 't'):
                self.fail("字符串转义无效")
        self.fail("字符串缺少结束双引号")

    def digit(self):
        return bool(self.peek()) and '0' <= self.peek() <= '9'

    def number(self):
        start = self.pos
        if self.peek() == '-':
            self.pos += 1
        if not self.digit():
            self.fail("JSON 数值格式无效")
        if self.peek() == '0':
            self.pos += 1
        else:
            while self.digit():
                self.pos += 1
        if self.peek() == '.':
            self.pos += 1
            if not self.digit():
                self.fail("小数点后必须有数字")
            while self.digit():
                self.pos += 1
        if self.peek() in ('e', 'E'):
            self.pos += 1
            if self.peek() in ('+', '-'):
                self.pos += 1
            if not self.digit():
                self.fail("指数部分必须有数字")
            while self.digit():
                self.pos += 1
        digits = self.source[start:self.pos]
        if '.' not in digits and 'e' not in digits.lower():
            magnitude = digits.removeprefix('-')
            limit = '9223372036854775808' if digits.startswith('-') else '9223372036854775807'
            if len(magnitude) > len(limit) or (len(magnitude) == len(limit) and magnitude > limit):
                self.fail("整数超出 64 位有符号整数范围")
            return int(digits)
        result = float(digits)
        if not math.isfinite(result):
            self.fail("JSON 数值必须为有限数")
        return result


def loads(source: str | bytes):
    if isinstance(source, bytes):
        try:
            source = source.decode('utf-8', errors='strict')
        except UnicodeDecodeError as error:
            raise JsonError("消息必须使用有效 UTF-8。") from error
    if not isinstance(source, str):
        raise TypeError("JSON source must be str or bytes")
    reader = _Reader(source)
    value = reader.value()
    reader.space()
    if reader.pos != len(source):
        reader.fail("JSON 值后存在多余内容")
    return value


def _check_output(value):
    """Check the output boundary and report floats; strings are checked together as UTF-8 below."""
    kind = type(value)
    if kind is str or kind is bool or value is None:
        return False
    if kind is int:
        if not -(1 << 63) <= value < 1 << 63:
            raise ValueError("整数超出 64 位有符号整数范围")
        return False
    if kind is float:
        if not math.isfinite(value):
            raise ValueError("JSON 数值必须为有限数")
        return True
    if isinstance(value, str):
        return False
    if isinstance(value, (list, tuple, dict)):
        items = value
        if isinstance(value, dict):
            if any(not isinstance(key, str) for key in value):
                raise TypeError("JSON object keys must be strings")
            items = value.values()
        floats = False
        for item in items:
            floats = _check_output(item) or floats
        return floats
    raise TypeError(f"Not a JSON value: {type(value).__name__}")


# A whole quoted string wins before a number, so float-looking string contents never change.
_FLOAT_TOKENS = re.compile(r'"(?:[^"\\]|\\.)*"|(-?(?:0|[1-9][0-9]*)(?:\.[0-9]+(?:[eE][+-]?[0-9]+)?|[eE][+-]?[0-9]+))')


def dumps(value) -> str:
    """C JSON encoding with insertion order, Unicode, standard escapes and Godot's Grisu2 floats."""
    floats = _check_output(value)
    text = json.dumps(value, ensure_ascii=False, allow_nan=False, separators=(',', ':'))
    try:
        text.encode('utf-8')
    except UnicodeEncodeError as issue:
        raise ValueError("Unicode 代理项无效") from issue
    if floats:
        # Python's float repr round-trips the original double. Only numeric tokens need Grisu2.
        text = _FLOAT_TOKENS.sub(lambda match: float_text(float(match[1])) if match[1] else match[0], text)
    return text
