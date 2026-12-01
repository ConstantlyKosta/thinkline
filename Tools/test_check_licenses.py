import json
import tempfile
import unittest
from pathlib import Path

import check_licenses

ROOT = Path(__file__).resolve().parents[1]


def pin(identity: str, version: str = "1.0.0") -> dict:
    return {
        "identity": identity,
        "kind": "remoteSourceControl",
        "location": f"https://example.com/{identity}",
        "state": {"version": version},
    }


def make_repo(root: Path, pins: list[dict], licenses: dict, notices: str | None = None) -> None:
    tools = root / "Tools"
    tools.mkdir(parents=True, exist_ok=True)
    (tools / "dependency-licenses.json").write_text(
        json.dumps({"licenses": licenses}),
        encoding="utf-8",
    )
    (root / "Package.resolved").write_text(
        json.dumps({"pins": pins, "version": 3}),
        encoding="utf-8",
    )
    if notices is not None:
        (root / "THIRD_PARTY_NOTICES.md").write_text(notices, encoding="utf-8")


class LicenseCheckTests(unittest.TestCase):
    def test_repository_has_no_third_party_packages(self) -> None:
        self.assertEqual(check_licenses.problems(ROOT), [])

    def test_gpl_and_agpl_are_rejected(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            make_repo(
                root,
                [pin("some-gpl-lib")],
                {"some-gpl-lib": {"license": "GPL-3.0-only", "url": "https://example.com/gpl"}},
            )
            problems = check_licenses.problems(root)
            self.assertTrue(any("not allowed" in problem for problem in problems))

            make_repo(
                root,
                [pin("some-agpl-lib")],
                {"some-agpl-lib": {"license": "AGPL-3.0-or-later", "url": "https://example.com/agpl"}},
            )
            problems = check_licenses.problems(root)
            self.assertTrue(any("AGPL-3.0-or-later" in problem for problem in problems))

    def test_a_dual_licence_that_includes_gpl_is_rejected(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            make_repo(
                root,
                [pin("dual")],
                {"dual": {"license": "MIT OR GPL-3.0-only", "url": "https://example.com/dual"}},
            )
            problems = check_licenses.problems(root)
            self.assertTrue(any("not allowed" in problem for problem in problems))

    def test_lgpl_is_not_called_gpl_but_is_still_not_allowed(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            make_repo(
                root,
                [pin("lgpl-lib")],
                {"lgpl-lib": {"license": "LGPL-2.1-only", "url": "https://example.com/lgpl"}},
            )
            problems = check_licenses.problems(root)
            self.assertTrue(any("not on the allow list" in problem for problem in problems))
            self.assertFalse(any("GPL and AGPL" in problem for problem in problems))

    def test_mit_package_passes_when_the_notice_matches(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            licenses = {"grdb.swift": {"license": "MIT", "url": "https://github.com/groue/GRDB.swift"}}
            make_repo(root, [pin("GRDB.swift", "7.0.0")], licenses)
            entries, found = check_licenses.collect(root)
            self.assertEqual(found, [])
            (root / "THIRD_PARTY_NOTICES.md").write_text(
                check_licenses.render_notices(entries),
                encoding="utf-8",
            )
            self.assertEqual(check_licenses.problems(root), [])

    def test_stale_notice_file_fails(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            make_repo(root, [], {}, notices="out of date\n")
            problems = check_licenses.problems(root)
            self.assertTrue(any("out of date" in problem for problem in problems))

    def test_a_resolved_package_with_no_licence_entry_fails(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            make_repo(root, [pin("mystery")], {})
            problems = check_licenses.problems(root)
            self.assertTrue(any("no licence" in problem for problem in problems))


if __name__ == "__main__":
    unittest.main()
