import pytest
from pysim.cells import line_visible, vision


@pytest.mark.parametrize('origin,target,blocked,expected', [
    ((0, 0), (3, 3), {(1, 0), (0, 1)}, False),
    ((0, 0), (3, 3), {(1, 0)}, True),
    ((0, 0), (3, 3), {(1, 1)}, False),
    ((0, 0), (3, 3), {(3, 3)}, True),
    ((0, 0), (3, 0), {(2, 0)}, False),
    ((0, 0), (0, 3), {(0, 2)}, False),
    ((0, 0), (0, 0), {(0, 0)}, True),
])
def test_integer_rays_are_symmetric_and_preserve_blocked_endpoint(origin, target, blocked, expected):
    assert line_visible(origin, target, blocked) is expected
    assert line_visible(target, origin, blocked) is expected


def test_angle_distance_awareness_grid_edges_and_occlusion():
    visible = vision((10, 10), (3, 3), 'right', 3, 90, 1, {(4, 3)})
    assert (4, 3) in visible and (5, 3) not in visible
    assert (2, 2) in visible  # Awareness square bypasses the facing cone.
    assert (3, 1) not in visible and (6, 6) not in visible
    assert vision((2, 2), (0, 0), 'up', 30, 360, 0, set()) == {(0, 0), (1, 0), (0, 1), (1, 1)}
