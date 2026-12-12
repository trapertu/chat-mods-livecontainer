import base64
import importlib.util
import json
from pathlib import Path
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("plugin_compiler", ROOT / "scripts" / "compile-extera-plugins.py")
compiler = importlib.util.module_from_spec(spec)
spec.loader.exec_module(compiler)
EXAMPLE = (ROOT / "plugins" / "copy_message_id.py").read_text(encoding="utf-8")


class CompileExteraPluginsTests(unittest.TestCase):
    def compile_source(self, source, suffix=".py"):
        with tempfile.TemporaryDirectory() as temporary:
            path = Path(temporary) / ("sample" + suffix)
            path.write_text(source, encoding="utf-8")
            return compiler.compile_plugin(path)

    def test_bundled_python_example_compiles(self):
        plugin = self.compile_source(EXAMPLE)
        self.assertEqual(plugin["id"], "chatmods_copy_message_id")
        self.assertEqual(plugin["menuTitle"], "Copy Message ID")
        self.assertEqual(plugin["operation"], "copyMessageID")

    def test_plugin_suffix_and_documented_log_callback(self):
        source = EXAMPLE.replace('copy_to_clipboard(str(message.getId()))', 'self.log(f"ID: {message.getId()}")')
        plugin = self.compile_source(source, ".plugin")
        self.assertEqual(plugin["operation"], "showMessageID")
        self.assertEqual(plugin["prefix"], "ID: ")

    def test_other_menus_and_actions_are_rejected(self):
        substitutions = (
            ("MenuItemType.MESSAGE_CONTEXT_MENU", "MenuItemType.MAIN_MENU"),
            ("copy_to_clipboard(str(message.getId()))", "self.upload(message)"),
            ("message.getId()", "message.getOtherData()"),
        )
        for before, after in substitutions:
            with self.subTest(after=after), self.assertRaises(compiler.UnsupportedPlugin):
                self.compile_source(EXAMPLE.replace(before, after))

    def test_top_level_actions_and_dynamic_metadata_are_rejected(self):
        with self.assertRaises(compiler.UnsupportedPlugin):
            self.compile_source(EXAMPLE + '\nprint("unexpected")\n')
        with self.assertRaises(compiler.UnsupportedPlugin):
            self.compile_source(EXAMPLE.replace('"Copy Message ID"', 'get_title()', 1))

    def test_generated_catalog_contains_data_only(self):
        with tempfile.TemporaryDirectory() as temporary:
            path = Path(temporary) / "Catalog.swift"
            compiler.main(["compile", str(ROOT / "plugins"), str(path)])
            swift = path.read_text(encoding="utf-8")
            encoded = swift.split('"')[1]
            plugins = json.loads(base64.b64decode(encoded, validate=True))
            demo = next(plugin for plugin in plugins if plugin["id"] == "chatmods_copy_message_id")
            self.assertEqual(demo["operation"], "copyMessageID")
            rules = json.loads(base64.b64decode(swift.split('"')[3], validate=True))
            self.assertIn("utm_source", rules)
            self.assertIn("si@*.youtube.com", rules)

    def test_extract_real_clear_urls_rules_without_execution(self):
        source = ROOT / "plugins" / "ports" / "clearURLs.plugin"
        original_rules = compiler.clear_urls_rules(source)
        with tempfile.TemporaryDirectory() as temporary:
            path = Path(temporary) / "clearURLs.plugin"
            path.write_text(source.read_text(encoding="utf-8") + '\nraise RuntimeError("must never be executed")\n', encoding="utf-8")
            self.assertEqual(compiler.clear_urls_rules(path), original_rules)
            path.write_text("DEFAULT_RULES = get_rules()", encoding="utf-8")
            with self.assertRaises(compiler.UnsupportedPlugin):
                compiler.clear_urls_rules(path)


if __name__ == "__main__":
    unittest.main()
