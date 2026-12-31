"""Wrong container kinds are refused by name; vector objects become lists."""

from godot_ai.tools._meta_tool import _vector_items


def test_vector_objects_become_lists_only_for_number_lists() -> None:
    assert _vector_items({"y": 2, "x": 1}, list[float] | None) == [1, 2]
    assert _vector_items({"r": 1, "g": 0, "b": 0}, list[float]) == [1, 0, 0]
    assert _vector_items({"x": 1, "y": 2}, list[str]) is None
    assert _vector_items({"zz": 1}, list[float]) is None
