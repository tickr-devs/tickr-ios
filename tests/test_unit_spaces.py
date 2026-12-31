"""A number and its unit in app text are joined by a no-break space, so a narrow column never
wraps "35 s" into "35" and "s"; so are a price and the mark that says whether it is confirmed
("stop 28.17 ✓"), and an age and its word ("2 s ago", "hace 2 s"). Checks every English and Spanish catalog value, every Swift
`defaultValue` and the reason sentences the kit's generator writes."""

from __future__ import annotations

import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
APPS = ROOT / "apps"

# A value placeholder: a Swift interpolation, a catalog format, or a reason sentence's {name}.
PLACEHOLDER = r"(?:\\\([^()]*(?:\([^()]*\))?[^()]*\)|\{[a-z_]+\}|%(?:\d+\$)?(?:lld|ld|d|@|\.\d+f|f))"
# The units app text writes after a number.
UNIT = r"(?:s|min|h|m|d|ms)(?![\wáéíóúñ])"
PLAIN = re.compile(PLACEHOLDER + " " + UNIT)
# A number and its mark, whichever stands first; a "?" only as a mark of its own, not a question's.
MARKED = re.compile(f"{PLACEHOLDER} [✓?](?![^\\s\"])|✓ {PLACEHOLDER}")

# An age and its word; a reason sentence ({name}) is long enough to wrap anywhere.
AGE = r"(?:\\\([^()]*\)|%(?:lld|@))(?:(?:[ \u00a0]|\\u\{00A0\})(?:s|min|h))?"
AGED = re.compile(f"{AGE} ago(?![a-z])|[Hh]ace {AGE}")


def catalog_values(path):
    for key, entry in json.loads(path.read_text()).get("strings", {}).items():
        for language, local in entry.get("localizations", {}).items():
            value = local.get("stringUnit", {}).get("value")
            if value is not None:
                yield f"{path.relative_to(ROOT)} {key} [{language}]", value


def sources():
    for path in sorted(APPS.rglob("*.xcstrings")):
        yield from catalog_values(path)
    for path in sorted(APPS.rglob("L10n*.swift")):
        yield str(path.relative_to(ROOT)), path.read_text()
    reasons = APPS / "scripts" / "kit_reason_strings.py"
    yield str(reasons.relative_to(ROOT)), reasons.read_text()


def test_every_number_keeps_its_unit():
    found = [f"{where}: {m.group(0)!r}" for where, text in sources() for m in PLAIN.finditer(text)]
    assert not found, "\n".join(found)


def test_every_number_keeps_its_mark():
    found = [f"{where}: {m.group(0)!r}" for where, text in sources() for m in MARKED.finditer(text)]
    assert not found, "\n".join(found)


def test_every_age_keeps_its_word():
    found = [f"{where}: {m.group(0)!r}" for where, text in sources() for m in AGED.finditer(text)]
    assert not found, "\n".join(found)


def test_the_check_sees_a_plain_space():
    assert PLAIN.search(r"\(value) s ago")
    assert PLAIN.search("Quote {age} s old")
    assert PLAIN.search("%lld min")
    assert not PLAIN.search("%lld min")
    assert not PLAIN.search("{count} symbols")
    assert AGED.search(r"updated \(age) ago")
    assert AGED.search("%lld\u00a0s ago")
    assert AGED.search("hace %@")
    assert not AGED.search("hace\u00a0%@")
    assert MARKED.search(r'"stop \(price) ✓"')
    assert MARKED.search("stop %@ ?")
    assert MARKED.search("stop ✓ %@")
    assert not MARKED.search(r"stop \(price)\u{00A0}✓")
