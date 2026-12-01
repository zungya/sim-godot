"""Godot 4.7's Grisu2 float formatting. See THIRD_PARTY_NOTICES."""
import math
import struct
from functools import cache


def _normalize(f, e):
    shift = 64 - f.bit_length()
    return f << shift, e - shift


def _mul(x, y):
    return (x[0] * y[0] + (1 << 63)) >> 64, x[1] + y[1] + 64


@cache
def _power(k):
    n, d = (10**k, 1) if k >= 0 else (1, 10**-k)
    exponent = n.bit_length() - d.bit_length()
    below = n < (d << exponent) if exponent >= 0 else (n << -exponent) < d
    if below:
        exponent -= 1
    e = exponent - 63
    if e < 0:
        n <<= -e
    else:
        d <<= e
    f, r = divmod(n, d)
    return f + (2 * r >= d), e


def _round(digits, dist, delta, rest, ten):
    while rest < dist and delta - rest >= ten and (rest + ten < dist or dist - rest > rest + ten - dist):
        digits[-1] -= 1
        rest += ten


def float_text(value: float) -> str:
    if not math.isfinite(value):
        raise ValueError("JSON numbers must be finite")
    if value == 0:
        return "0.0"
    sign = "-" if value < 0 else ""
    bits = struct.unpack(">Q", struct.pack(">d", abs(value)))[0]
    E, F = bits >> 52, bits & ((1 << 52) - 1)
    v = (F + (1 << 52), E - 1075) if E else (F, -1074)
    plus = _normalize(2 * v[0] + 1, v[1] - 1)
    minus = (4 * v[0] - 1, v[1] - 2) if F == 0 and E > 1 else (2 * v[0] - 1, v[1] - 1)
    minus = minus[0] << (minus[1] - plus[1]), plus[1]
    v = _normalize(*v)
    f = -60 - plus[1] - 1
    k = (abs(f * 78913) // (1 << 18)) * (-1 if f < 0 else 1) + (f > 0)
    index = (300 + k + 7) // 8
    power_k = -300 + index * 8
    c = _power(power_k)
    w, lo, hi = _mul(v, c), _mul(minus, c), _mul(plus, c)
    delta, dist = hi[0] - lo[0] - 2, hi[0] - 1 - w[0]
    one = 1 << -hi[1]
    p1, p2 = divmod(hi[0] - 1, one)
    n = len(str(p1))
    pow10 = 10 ** (n - 1)
    digits = []
    exponent = -power_k
    while n:
        digit, p1 = divmod(p1, pow10)
        digits.append(digit)
        n -= 1
        rest = p1 * one + p2
        if rest <= delta:
            exponent += n
            _round(digits, dist, delta, rest, pow10 * one)
            break
        pow10 //= 10
    else:
        m = 0
        while True:
            digit, p2 = divmod(p2 * 10, one)
            digits.append(digit)
            m += 1
            delta *= 10
            dist *= 10
            if p2 <= delta:
                break
        exponent -= m
        _round(digits, dist, delta, p2, one)
    buf = ''.join(str(d) for d in digits)
    length, n = len(buf), len(buf) + exponent
    if length <= n <= 15:
        text = buf + '0' * (n - length) + '.0'
    elif 0 < n <= 15:
        text = buf[:n] + '.' + buf[n:]
    elif -4 < n <= 0:
        text = '0.' + '0' * -n + buf
    else:
        text = buf[0] + ('.' + buf[1:] if length > 1 else '') + f'e{n-1:+03d}'
    return sign + text
