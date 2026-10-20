"""Pure grid occupancy and Godot CharacterVision integer ray traversal."""
import math

MOVES = {'up': (0, -1), 'down': (0, 1), 'left': (-1, 0), 'right': (1, 0)}


def add(a, b):
    return a[0] + b[0], a[1] + b[1]


def contains(size, cell):
    return 0 <= cell[0] < size[0] and 0 <= cell[1] < size[1]


def bits(props):
    return props['collision_layer'] if props['independent_occupy'] else 0


def sorted_cells(cells):
    return sorted(cells, key=lambda c: (c[1], c[0]))


def line_visible(origin, target, blocked):
    dx, dy = abs(target[0] - origin[0]), abs(target[1] - origin[1])
    sx = (target[0] > origin[0]) - (target[0] < origin[0])
    sy = (target[1] > origin[1]) - (target[1] < origin[1])
    x, y = origin
    cx = cy = 0
    while (x, y) != target:
        nx, ny = (2 * cx + 1) * dy, (2 * cy + 1) * dx
        if dy == 0 or (dx != 0 and nx < ny):
            x += sx
            cx += 1
        elif dx == 0 or ny < nx:
            y += sy
            cy += 1
        else:
            if (x + sx, y) in blocked and (x, y + sy) in blocked:
                return False
            x += sx
            y += sy
            cx += 1
            cy += 1
        if (x, y) != target and (x, y) in blocked:
            return False
    return True


def vision(size, origin, facing, distance, angle, awareness, blocked):
    direction = MOVES[facing]
    cosine = math.cos((angle * 0.5 + 1e-9) * (math.pi / 180.0))
    extent = max(distance, awareness)
    result = set()
    for y in range(max(0, origin[1] - extent), min(size[1], origin[1] + extent + 1)):
        for x in range(max(0, origin[0] - extent), min(size[0], origin[0] + extent + 1)):
            dx, dy = x - origin[0], y - origin[1]
            squared = dx * dx + dy * dy
            if max(abs(dx), abs(dy)) > awareness:
                if squared > distance * distance:
                    continue
                dot = dx * direction[0] + dy * direction[1]
                if angle != 360 and dot < math.sqrt(squared) * cosine:
                    continue
            if line_visible(origin, (x, y), blocked):
                result.add((x, y))
    return frozenset(result)
