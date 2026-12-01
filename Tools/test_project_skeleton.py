import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]

BUNDLE_IDS = [
    "app.thinkline.core",
    "app.thinkline.line",
    "app.thinkline.focus",
    "app.thinkline.map",
    "app.thinkline.people",
]

APPS = ["Core", "Line", "Focus", "Map", "People"]

# Library targets only. Test targets may depend on the module they exercise.
ALLOWED_DEPENDENCIES = {
    "TLModel": set(),
    "TLStore": {"TLModel"},
    "TLIPC": {"TLModel"},
    "TLCapture": {"TLModel"},
    "TLSpeech": {"TLModel"},
    "TLEmbed": {"TLModel"},
    "TLAI": {"TLModel"},
    "TLExtract": {"TLModel", "TLAI"},
    "TLLinking": {"TLModel", "TLEmbed"},
    "TLCorrelation": set(),
    "TLFocus": {"TLModel"},
    "TLPeople": {"TLModel"},
    "TLExport": {"TLModel"},
    "TLTestSupport": {"TLAI"},
    "TLDesign": {"TLModel"},
}


def library_dependencies(package_swift: str) -> dict[str, set[str]]:
    found: dict[str, set[str]] = {}
    pattern = re.compile(r"\.target\(name: \"([^\"]+)\", dependencies: \[([^\]]*)\]\)")
    for name, deps in pattern.findall(package_swift):
        # External packages are not Thinkline modules. Drop `.product(...)`.
        without_products = re.sub(r"\.product\([^)]*\)", "", deps)
        parts = re.findall(r"\"([^\"]+)\"", without_products)
        found[name] = set(parts)
    return found


class ProjectSkeletonTests(unittest.TestCase):
    def test_xcodegen_spec_lists_the_five_apps(self) -> None:
        spec = (ROOT / "project.yml").read_text(encoding="utf-8")
        for bundle_id in BUNDLE_IDS:
            self.assertIn(bundle_id, spec)
        self.assertEqual(spec.count("LSUIElement: true"), 1)
        self.assertIn('macOS: "26.0"', spec)
        self.assertIn("thinkline", spec)
        for name in ["ThinklineCore", "Line", "Focus", "Map", "People"]:
            self.assertIn(name, spec)

    def test_each_app_has_english_russian_and_hebrew(self) -> None:
        for app in APPS:
            catalog = json.loads((ROOT / "Apps" / app / "Localizable.xcstrings").read_text(encoding="utf-8"))
            info = json.loads((ROOT / "Apps" / app / "InfoPlist.xcstrings").read_text(encoding="utf-8"))
            for document in (catalog, info):
                self.assertEqual(document["sourceLanguage"], "en")
                for key, entry in document["strings"].items():
                    languages = set(entry["localizations"])
                    self.assertEqual(languages, {"en", "ru", "he"}, key)

    def test_modules_depend_downward_and_ui_is_mac_only(self) -> None:
        source = (ROOT / "Packages" / "ThinklineKit" / "Package.swift").read_text(encoding="utf-8")
        self.assertIn("#if os(macOS)", source)
        dependencies = library_dependencies(source)
        self.assertEqual(set(dependencies), set(ALLOWED_DEPENDENCIES))
        self.assertEqual(dependencies, ALLOWED_DEPENDENCIES)
        design = source.split("#if os(macOS)", 1)[1]
        self.assertIn('name: "TLDesign"', design)


if __name__ == "__main__":
    unittest.main()
