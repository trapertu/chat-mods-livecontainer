from pathlib import Path
import json
import struct
import unittest


root = Path(__file__).resolve().parents[1]
branding = root / "branding"


class LauncherTests(unittest.TestCase):
    def assert_icon(self, path, side):
        with path.open("rb") as file:
            header = file.read(26)
        self.assertEqual(header[:8], b"\x89PNG\r\n\x1a\n", path)
        self.assertEqual(struct.unpack(">II", header[16:24]), (side, side), path)
        self.assertEqual(header[25], 2, f"{path} must be RGB, without alpha")

    def test_primary(self):
        self.assert_icon(branding / "ExteraPreview.png", 256)
        folder = branding / "Extera.xcassets/ExteraApp.appiconset"
        assets = json.loads((folder / "Contents.json").read_text())["images"]
        self.assertEqual(len(assets), 18)
        for slot in assets:
            side = float(slot["size"].split("x")[0]) * int(slot["scale"][0])
            self.assert_icon(folder / slot["filename"], int(side))

    def test_alternates(self):
        catalog = json.loads((branding / "ExteraIcons.json").read_text(encoding="utf-8"))
        self.assertEqual(catalog[0]["name"], "ExteraPreview")
        self.assertEqual(len({item["name"] for item in catalog}), 32)
        build = root / "Telegram-iOS/Telegram/BUILD"
        text = (build if build.exists() else root / "telegram-ios.patch").read_text(encoding="utf-8")
        self.assertIn('app_icons = [":ExteraPrimary"]', text)
        for item in catalog[1:]:
            name = item["name"]
            self.assertTrue(item["author"] and item["title"])
            self.assertIn(f'"{name}",', text)
            for suffix, side in [("@2x", 120), ("@3x", 180), ("Ipad", 76), ("Ipad@2x", 152), ("LargeIpad@2x", 167)]:
                self.assert_icon(branding / (name + ".alticon") / (name + suffix + ".png"), side)
