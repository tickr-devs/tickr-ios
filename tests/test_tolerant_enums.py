"""Every string enum TickrKit decodes from the bot can meet a value newer than the app: it conforms to
`FallbackDecodable` (reads as its safe value) or `KnownDecodable` (only its carrier is left out),
or it decodes itself. One strict enum would fail the whole document that carries the new value."""

from __future__ import annotations

import re
from pathlib import Path

KIT = Path(__file__).resolve().parents[1] / "apps" / "shared" / "Sources" / "TickrKit"

ENUM = re.compile(r"\benum (\w+): String\b([^{]*)\{")
EXTENSION = re.compile(r"\bextension ([\w.]+): [^{]*\b(?:Fallback|Known)Decodable\b")
TYPE = re.compile(r"\b(?:struct|class|actor|enum|extension|protocol) ([A-Z][\w.]*)[^{}\n]*\{")
TOLERANT = re.compile(r"\b(?:Fallback|Known)Decodable\b")
OWN_DECODER = "init(from decoder: Decoder)"
DECODES = re.compile(r"\b(?:Codable|Decodable)\b")

# Values the app chooses itself: the bot only takes them or answers with the one it was asked.
STRICT = {"Timeframe", "ChartRange", "LiveMethod", "PushTokenKind", "PushPlatform"}


def body(text, start):
    """The declaration's text from just after its opening brace to the matching closing one."""
    depth = 1
    for i in range(start, len(text)):
        depth += {"{": 1, "}": -1}.get(text[i], 0)
        if not depth:
            return text[start:i]
    return text[start:]


def qualified(text, match):
    """The enum's name as an extension writes it: the types it is declared in, then its own."""
    enclosing = [
        outer.group(1)
        for outer in TYPE.finditer(text, 0, match.start())
        if outer.end() + len(body(text, outer.end())) > match.start()
    ]
    return ".".join([*enclosing, match.group(1)])


def strict_enums(sources):
    tolerant = {name for text in sources for name in EXTENSION.findall(text)}
    for text in sources:
        for match in ENUM.finditer(text):
            conformances = match.group(2)
            name = qualified(text, match)
            # An enum with its own `init(from:)` says there how it reads a newer value.
            if OWN_DECODER in body(text, match.end()):
                continue
            if DECODES.search(conformances) and not TOLERANT.search(conformances) and name not in tolerant:
                yield name


def test_every_bot_enum_reads_a_newer_value():
    found = sorted(set(strict_enums([p.read_text() for p in sorted(KIT.rglob("*.swift"))])) - STRICT)
    assert not found, f"strict enums: {', '.join(found)}"


def test_the_check_sees_a_strict_enum():
    assert list(strict_enums(["public enum A: String, Codable { case b }"])) == ["A"]
    assert not list(strict_enums(["public enum A: String, FallbackDecodable, Codable { case b }"]))
    assert not list(strict_enums(["enum A: String, Codable { case b }", "extension A: KnownDecodable {}"]))
    assert not list(strict_enums(["enum A: String { case b }"]))
    own = "enum A: String, Codable { case b\n init(from decoder: Decoder) throws { self = .b } }"
    assert not list(strict_enums([own]))
    # Two nested enums of one name: the extension of one says nothing about the other.
    nested = "public struct {}: Codable {{\n enum Kind: String, Codable {{ case b }}\n}}"
    kinds = [nested.format("A"), nested.format("B"), "extension A.Kind: KnownDecodable {}"]
    assert list(strict_enums(kinds)) == ["B.Kind"]
    assert list(strict_enums([own + " enum C: String, Codable { case d }"])) == ["C"]
