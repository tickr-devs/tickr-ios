"""A percent sign in a catalog text that also holds a value is written twice: Foundation reads a
single one as the start of another value, so "10% at" printed a number in hexadecimal."""

import json
import re
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parents[1]
CATALOGS = sorted((ROOT / "apps").rglob("*.xcstrings"))
VALUE = re.compile(r"%(\d+\$)?(@|lld|lf|d|#@\w+@|arg)")


def texts(node):
    if isinstance(node, dict):
        for name, inner in node.items():
            if name == "stringUnit":
                yield inner["value"]
            else:
                yield from texts(inner)


def bare(text):
    left = VALUE.sub("", text.replace("%%", ""))
    return bool(VALUE.search(text.replace("%%", ""))) and "%" in left


def test_what_counts_as_a_bare_percent_sign():
    assert bare("%@ rose 10% at noon") and bare("%1$@ of %2$@, 5%")
    assert not bare("%@ rose 10%% at noon") and not bare("Change %") and not bare("%#@a1@ · %arg")


@pytest.mark.parametrize("path", CATALOGS, ids=lambda p: str(p.relative_to(ROOT)))
def test_percent_signs_beside_a_value_are_doubled(path):
    strings = json.loads(path.read_text(encoding="utf-8"))["strings"]
    assert [key for key, entry in strings.items() for text in texts(entry) if bare(text)] == []
