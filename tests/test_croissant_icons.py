"""Checks on the croissant icon theme: index, directories, colours, key names."""

import configparser
from pathlib import Path
import re
import unittest
import xml.etree.ElementTree as ET


ROOT = Path(__file__).resolve().parents[1]
THEME = ROOT / "home/common/.local/share/icons/croissant"

# Grey family only; the accent stays with the folders.
ALLOWED = {"#8A99A6", "#AAB7C2", "#111A23", "#FFD400", "#D9B400", "#0B1118"}
MIMETYPE_ALLOWED = {"#8A99A6", "#AAB7C2", "#111A23"}

KEY_NAMES = (
    "text-x-generic", "text-x-script", "text-x-python", "text-x-csrc",
    "text-x-markdown", "text-html", "application-json", "application-x-tar",
    "application-x-compressed-tar", "application-zip", "application-gzip",
    "application-x-7z-compressed", "application-x-rar", "application-pdf",
    "image-x-generic", "image-png", "image-jpeg", "image-svg+xml",
    "audio-x-generic", "audio-mpeg", "video-x-generic", "video-mp4",
    "application-x-executable", "application-x-sharedlib",
    "application-x-shellscript", "text-x-makefile", "application-x-yaml",
    "text-css", "text-x-sql", "font-x-generic",
    "application-vnd.openxmlformats-officedocument.wordprocessingml.document",
    "application-x-iso9660-image", "application-octet-stream", "unknown",
)

HEX = re.compile(r"#[0-9A-Fa-f]{3,8}\b")


def parse_index():
    parser = configparser.ConfigParser(interpolation=None, strict=True)
    parser.optionxform = str
    with open(THEME / "index.theme", encoding="utf-8") as fh:
        parser.read_file(fh)
    return parser


class IndexTheme(unittest.TestCase):
    def test_parses_and_inherits_papirus(self):
        index = parse_index()
        self.assertIn("Papirus-Dark", index["Icon Theme"]["Inherits"])

    def test_every_declared_directory_exists_and_is_described(self):
        index = parse_index()
        dirs = index["Icon Theme"]["Directories"].split(",")
        self.assertEqual(len(dirs), len(set(dirs)))
        for name in dirs:
            with self.subTest(directory=name):
                self.assertTrue((THEME / name).is_dir())
                self.assertIn(name, index)
                section = index[name]
                self.assertIn(section["Type"], {"Fixed", "Scalable", "Threshold"})
                self.assertIn("Context", section)
                if section["Type"] == "Scalable":
                    self.assertLessEqual(int(section["MinSize"]), int(section["Size"]))
                    self.assertLessEqual(int(section["Size"]), int(section["MaxSize"]))

    def test_mimetypes_are_registered(self):
        index = parse_index()
        dirs = index["Icon Theme"]["Directories"].split(",")
        self.assertIn("mimetypes/scalable", dirs)
        self.assertEqual(index["mimetypes/scalable"]["Context"], "MimeTypes")
        self.assertEqual(index["mimetypes/scalable"]["Type"], "Scalable")

    def test_no_orphan_directories(self):
        declared = set(parse_index()["Icon Theme"]["Directories"].split(","))
        for svg in THEME.rglob("*.svg"):
            self.assertIn(str(svg.parent.relative_to(THEME)), declared, svg)


class Svgs(unittest.TestCase):
    def test_all_svgs_are_well_formed(self):
        files = sorted(THEME.rglob("*.svg"))
        self.assertTrue(files)
        for svg in files:
            with self.subTest(svg=str(svg.relative_to(THEME))):
                ET.parse(svg)

    def test_mimetypes_use_only_the_grey_family(self):
        files = sorted((THEME / "mimetypes").rglob("*.svg"))
        self.assertTrue(files)
        for svg in files:
            with self.subTest(svg=str(svg.relative_to(THEME))):
                text = svg.read_text()
                self.assertTrue({c.upper() for c in HEX.findall(text)} <= MIMETYPE_ALLOWED)
                self.assertNotIn("gradient", text.lower())
                self.assertNotIn("<text", text)

    def test_all_svgs_use_known_colours(self):
        for svg in sorted(THEME.rglob("*.svg")):
            with self.subTest(svg=str(svg.relative_to(THEME))):
                found = {c.upper() for c in HEX.findall(svg.read_text())}
                self.assertTrue(found <= ALLOWED, found - ALLOWED)

    def test_mimetype_viewboxes(self):
        for sub, box in (("scalable", "0 0 48 48"), ("16", "0 0 16 16")):
            for svg in sorted((THEME / "mimetypes" / sub).glob("*.svg")):
                with self.subTest(svg=str(svg.relative_to(THEME))):
                    self.assertEqual(ET.parse(svg).getroot().get("viewBox"), box)


class KeyNames(unittest.TestCase):
    def test_key_mimetypes_exist_at_every_size(self):
        self.assertGreaterEqual(len(KEY_NAMES), 20)
        for sub in ("scalable", "16"):
            for name in KEY_NAMES:
                with self.subTest(size=sub, name=name):
                    self.assertTrue((THEME / "mimetypes" / sub / f"{name}.svg").is_file())

    def test_both_sizes_cover_the_same_names(self):
        big = {p.name for p in (THEME / "mimetypes/scalable").glob("*.svg")}
        small = {p.name for p in (THEME / "mimetypes/16").glob("*.svg")}
        self.assertEqual(big, small)

    def test_generator_output_is_current(self):
        import subprocess
        import sys
        script = ROOT / "home/common/.config/theme/mimetype-icons.py"
        result = subprocess.run([sys.executable, "-I", str(script), "--check"],
                                capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stdout)


if __name__ == "__main__":
    unittest.main()
