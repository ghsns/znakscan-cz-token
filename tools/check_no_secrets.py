"""Pre-flight check before publishing anything to GitHub.

Scans a directory for secrets and real marking codes. Exit code 1 when something
suspicious is found; the full report is printed.
"""

from __future__ import annotations

import pathlib
import re
import sys

RULES = [
    ("JWT", re.compile(rb"eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}")),
    ("CZJ token", re.compile(rb"CZJ[12]:[A-Za-z0-9_-]{16,}")),
    ("Bearer token", re.compile(rb"Bearer\s+[A-Za-z0-9_.-]{16,}")),
    ("Real marking code", re.compile(rb"01\d{14}21[A-Za-z0-9!\"%&'()*+,\-./:;<=>?_]{6,}")),
    ("Private key", re.compile(rb"-----BEGIN [A-Z ]*PRIVATE KEY-----")),
]

FORBIDDEN_NAMES = {
    ".env", "keystore.properties", "telegraph_token", "id_rsa", "id_ed25519",
}
FORBIDDEN_SUFFIXES = {".jks", ".p12", ".pfx", ".keystore", ".pem"}


def scan(root: pathlib.Path) -> list[str]:
    problems: list[str] = []
    for path in root.rglob("*"):
        if not path.is_file():
            continue
        rel = path.relative_to(root)
        name = path.name
        if name in FORBIDDEN_NAMES or path.suffix.lower() in FORBIDDEN_SUFFIXES:
            problems.append(f"forbidden file: {rel}")
            continue
        if path.stat().st_size > 2_000_000:
            continue
        try:
            data = path.read_bytes()
        except OSError:
            continue
        for label, pattern in RULES:
            if pattern.search(data):
                problems.append(f"{label}: {rel}")
    return problems


def main() -> int:
    target = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else ".")
    if not target.exists():
        print(f"no such path: {target}")
        return 2
    problems = scan(target)
    if problems:
        print("STOP: found sensitive-looking content:")
        for item in sorted(set(problems)):
            print(" -", item)
        return 1
    print(f"OK: no secrets found in {target}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
