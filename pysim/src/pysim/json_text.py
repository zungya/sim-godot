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
                self.fail("JSON nesting must not exceed 64 levels")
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
        self.fail("Expected a JSON value")

    def object(self, depth, path):
        result = {}
        self.space()
        if self.peek() == '}':
            self.pos += 1
            return result
        while True:
            if self.peek() != '"':
                self.fail("Object keys must use double quotes")
            key = self.string()
            if key in result:
                self.fail("Duplicate object key: " + key)
            self.space()
            if self.peek() != ':':
                self.fail("Expected a colon after the object key")
            self.pos += 1
            result[key] = self.value(depth, key if not path else path + '.' + key)
            self.space()
            if self.peek() == '}':
                self.pos += 1
                return result
            if self.peek() != ',':
                self.fail("Expected a comma or closing brace")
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
                self.fail("Expected a comma or closing bracket")
            self.pos += 1

    def hex4(self):
        digits = self.source[self.pos:self.pos + 4]
        if len(digits) != 4:
            self.fail("Incomplete Unicode escape")
        if any(c not in '0123456789abcdefABCDEF' for c in digits):
            self.fail("Invalid Unicode escape")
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
                self.fail("Strings must not contain unescaped control characters")
            if 0xd800 <= ord(token) <= 0xdfff:
                self.fail("Invalid Unicode surrogate")
            self.pos += 1
            if token != '\\':
                continue
            escape = self.peek()
            self.pos += 1
            if escape == 'u':
                code = self.hex4()
                if 0xd800 <= code <= 0xdbff:
                    if self.source[self.pos:self.pos + 2] != '\\u':
                        self.fail("A Unicode high surrogate must be followed by a low surrogate")
                    self.pos += 2
                    low = self.hex4()
                    if not 0xdc00 <= low <= 0xdfff:
                        self.fail("Invalid Unicode low surrogate")
                elif 0xdc00 <= code <= 0xdfff:
                    self.fail("A Unicode low surrogate requires a preceding high surrogate")
            elif escape not in ('"', '\\', '/', 'b', 'f', 'n', 'r', 't'):
                self.fail("Invalid string escape")
        self.fail("Missing closing double quote in string")

    def digit(self):
        return bool(self.peek()) and '0' <= self.peek() <= '9'

    def number(self):
        start = self.pos
        if self.peek() == '-':
            self.pos += 1
        if not self.digit():
            self.fail("Invalid JSON number")
        if self.peek() == '0':
            self.pos += 1
        else:
            while self.digit():
                self.pos += 1
        if self.peek() == '.':
            self.pos += 1
            if not self.digit():
                self.fail("Expected a digit after the decimal point")
            while self.digit():
                self.pos += 1
        if self.peek() in ('e', 'E'):
            self.pos += 1
            if self.peek() in ('+', '-'):
                self.pos += 1
            if not self.digit():
                self.fail("Expected a digit in the exponent")
            while self.digit():
                self.pos += 1
        digits = self.source[start:self.pos]
        if '.' not in digits and 'e' not in digits.lower():
            magnitude = digits.removeprefix('-')
            limit = '9223372036854775808' if digits.startswith('-') else '9223372036854775807'
            if len(magnitude) > len(limit) or (len(magnitude) == len(limit) and magnitude > limit):
                self.fail("Integer is outside the signed 64-bit range")
            return int(digits)
        result = float(digits)
        if not math.isfinite(result):
            self.fail("JSON numbers must be finite")
        return result


def loads(source: str | bytes):
    if isinstance(source, bytes):
        try:
            source = source.decode('utf-8', errors='strict')
        except UnicodeDecodeError as error:
            raise JsonError("Message must use valid UTF-8.") from error
    if not isinstance(source, str):
        raise TypeError("JSON source must be str or bytes")
    reader = _Reader(source)
    value = reader.value()
    reader.space()
    if reader.pos != len(source):
        reader.fail("Unexpected content after the JSON value")
    return value


def _check_output(value):
    """Check the output boundary and report floats; strings are checked together as UTF-8 below."""
    kind = type(value)
    if kind is str or kind is bool or value is None:
        return False
    if kind is int:
        if not -(1 << 63) <= value < 1 << 63:
            raise ValueError("Integer is outside the signed 64-bit range")
        return False
    if kind is float:
        if not math.isfinite(value):
            raise ValueError("JSON numbers must be finite")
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
        raise ValueError("Invalid Unicode surrogate") from issue
    if floats:
        # Python's float repr round-trips the original double. Only numeric tokens need Grisu2.
        text = _FLOAT_TOKENS.sub(lambda match: float_text(float(match[1])) if match[1] else match[0], text)
    return text
