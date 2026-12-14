from pathlib import Path
import re
import unittest


class SettingsLayoutTests(unittest.TestCase):
    def test_widget_preview_attached_before_width_constraint(self):
        # CI runs after applying the port. The standalone checkout also contains
        # this entire added Swift file in the patch.
        root = Path(__file__).resolve().parents[1]
        path = Path("submodules/SettingsUI/Sources/ChatModsSettingsController.swift")
        source = root / "Telegram-iOS" / path
        if source.is_file():
            text = source.read_text(encoding="utf-8")
        else:
            patch = (root / "telegram-ios.patch").read_text(encoding="utf-8")
            section = patch.split("+++ b/" + path.as_posix() + "\n", 1)[1].split("\ndiff --git ", 1)[0]
            text = "\n".join(line[1:] for line in section.splitlines() if line.startswith("+"))
        editor = text.split("private func widgetSettings()", 1)[1].split("\n    }", 1)[0]
        attach = editor.index("sample.addArrangedSubview(preview)")
        constraint = re.search(r"preview\.widthAnchor\.constraint\([^\n]*sample\.", editor)
        self.assertIsNotNone(constraint)
        self.assertLess(attach, constraint.start(), "Attach the preview before activating its width constraint")
