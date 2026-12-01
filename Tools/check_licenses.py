#!/usr/bin/env python3
"""Fail when a Swift package dependency is GPL or AGPL, or has no recorded licence."""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

# SPDX ids we already accept. Anything else has to be reviewed before it is added.
ALLOW = {
    "Apache-2.0",
    "BSD-2-Clause",
    "BSD-3-Clause",
    "ISC",
    "MIT",
    "Unlicense",
    "Zlib",
}


def is_forbidden(license_id: str) -> bool:
    """True for GPL and AGPL, including 'or later' forms. LGPL is not GPL."""
    scrubbed = license_id.upper().replace("LGPL", "")
    return "GPL" in scrubbed or "AGPL" in scrubbed


def resolved_files(root: Path) -> list[Path]:
    files: list[Path] = []
    direct = root / "Package.resolved"
    if direct.is_file():
        files.append(direct)
    packages = root / "Packages"
    if packages.is_dir():
        for child in sorted(path for path in packages.iterdir() if path.is_dir()):
            candidate = child / "Package.resolved"
            if candidate.is_file():
                files.append(candidate)
    return files


def load_pins(path: Path) -> list[dict]:
    data = json.loads(path.read_text(encoding="utf-8"))
    if isinstance(data.get("pins"), list):
        return data["pins"]
    return data.get("object", {}).get("pins", [])


def pin_identity(pin: dict) -> str:
    if pin.get("identity"):
        return str(pin["identity"]).lower()
    return str(pin.get("package", "")).lower()


def pin_url(pin: dict) -> str:
    return str(pin.get("location") or pin.get("repositoryURL") or "")


def pin_version(pin: dict) -> str:
    state = pin.get("state") or {}
    return str(state.get("version") or state.get("revision") or "unspecified")


def load_manifest(root: Path) -> dict[str, dict]:
    path = root / "Tools" / "dependency-licenses.json"
    if not path.is_file():
        return {}
    data = json.loads(path.read_text(encoding="utf-8"))
    raw = data.get("licenses", {})
    return {str(key).lower(): value for key, value in raw.items()}


def collect(root: Path) -> tuple[list[dict], list[str]]:
    problems: list[str] = []
    manifest = load_manifest(root)
    entries: list[dict] = []
    seen: set[str] = set()
    for path in resolved_files(root):
        relative = path.relative_to(root)
        for pin in load_pins(path):
            identity = pin_identity(pin)
            if not identity or identity in seen:
                continue
            seen.add(identity)
            info = manifest.get(identity)
            if info is None:
                problems.append(
                    f"{identity} is in {relative} but has no licence in Tools/dependency-licenses.json"
                )
                continue
            license_id = str(info.get("license", "")).strip()
            if is_forbidden(license_id):
                problems.append(
                    f"{identity} uses {license_id}, which is not allowed (GPL and AGPL are rejected)"
                )
                continue
            if license_id not in ALLOW:
                problems.append(
                    f"{identity} uses {license_id or 'an empty licence'}, which is not on the allow list"
                )
                continue
            entries.append(
                {
                    "identity": identity,
                    "version": pin_version(pin),
                    "license": license_id,
                    "url": str(info.get("url") or pin_url(pin)),
                }
            )
    for identity in sorted(set(manifest) - seen):
        problems.append(
            f"{identity} is listed in Tools/dependency-licenses.json but is not a resolved package"
        )
    entries.sort(key=lambda item: item["identity"])
    return entries, problems


def render_notices(entries: list[dict]) -> str:
    lines = [
        "# Third-party notices",
        "",
        "Thinkline is not open source. Third-party packages keep their own licences.",
        "GPL and AGPL packages are not allowed.",
        "",
    ]
    if not entries:
        lines.append("No third-party Swift packages are included yet.")
        lines.append("")
        return "\n".join(lines)
    lines.append("| Package | Version | Licence | URL |")
    lines.append("| --- | --- | --- | --- |")
    for entry in entries:
        lines.append(
            f"| {entry['identity']} | {entry['version']} | {entry['license']} | {entry['url']} |"
        )
    lines.append("")
    return "\n".join(lines)


def problems(root: Path) -> list[str]:
    entries, found = collect(root)
    if found:
        return found
    path = root / "THIRD_PARTY_NOTICES.md"
    if not path.is_file():
        return ["THIRD_PARTY_NOTICES.md is missing. Run: python3 Tools/check_licenses.py --write"]
    expected = render_notices(entries)
    actual = path.read_text(encoding="utf-8")
    if actual != expected:
        return ["THIRD_PARTY_NOTICES.md is out of date. Run: python3 Tools/check_licenses.py --write"]
    return []


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", default=".", help="Repository root")
    parser.add_argument("--write", action="store_true", help="Rewrite THIRD_PARTY_NOTICES.md")
    args = parser.parse_args(argv)
    root = Path(args.root).resolve()
    entries, found = collect(root)
    if args.write:
        if found:
            for problem in found:
                print(problem, file=sys.stderr)
            return 1
        destination = root / "THIRD_PARTY_NOTICES.md"
        destination.write_text(render_notices(entries), encoding="utf-8")
        print(f"Wrote {destination}")
        return 0
    found = problems(root)
    if found:
        for problem in found:
            print(problem, file=sys.stderr)
        return 1
    print("Licence check passed.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
