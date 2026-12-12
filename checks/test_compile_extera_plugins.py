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
COMMAND = (ROOT / "plugins" / "greeting_command.py").read_text(encoding="utf-8")


class CompileExteraPluginsTests(unittest.TestCase):
    def compile_source(self, source, suffix=".py"):
        with tempfile.TemporaryDirectory() as temporary:
            path = Path(temporary) / ("sample" + suffix)
            path.write_text(source, encoding="utf-8")
            return compiler.compile_plugin(path)

    def test_bundled_python_example_compiles(self):
        plugin = self.compile_source(EXAMPLE)
        self.assertEqual(plugin["id"], "chatmods_copy_message_id")
        self.assertEqual(plugin["menuItems"], [{
            "title": "Copy Message ID", "operation": "copy", "field": "messageID",
            "prefix": "", "suffix": "", "transforms": [],
        }])

    def test_plugin_suffix_and_documented_log_callback(self):
        source = EXAMPLE.replace('copy_to_clipboard(str(message.getId()))', 'self.log(f"ID: {message.getId()}")')
        plugin = self.compile_source(source, ".plugin")
        self.assertEqual(plugin["menuItems"][0]["operation"], "show")
        self.assertEqual(plugin["menuItems"][0]["prefix"], "ID: ")

    def test_ui_thread_bulletin_matches_one_selected_message_field(self):
        source = EXAMPLE.replace('from android_utils import copy_to_clipboard', 'from android_utils import run_on_ui_thread\nfrom ui.bulletin import BulletinHelper')
        source = source.replace('copy_to_clipboard(str(message.getId()))', 'run_on_ui_thread(lambda: BulletinHelper.show_info(f"ID: {message.getId()}"))')
        plugin = self.compile_source(source, ".plugin")
        self.assertEqual(plugin["menuItems"][0]["operation"], "bulletin")
        self.assertEqual(plugin["menuItems"][0]["prefix"], "ID: ")
        with self.assertRaises(compiler.UnsupportedPlugin):
            self.compile_source(source.replace("lambda:", "lambda hidden=upload():"))

    def test_on_unload_can_remove_a_recorded_menu_item_only(self):
        source = EXAMPLE.replace("self.add_menu_item(", "self.entry_id = self.add_menu_item(")
        source += "\n    def on_plugin_unload(self):\n        if self.entry_id:\n            self.remove_menu_item(self.entry_id)\n"
        self.assertEqual(self.compile_source(source), self.compile_source(EXAMPLE))
        with self.assertRaises(compiler.UnsupportedPlugin):
            self.compile_source(source.replace("remove_menu_item(self.entry_id)", "remove_menu_item(self.other_id)"))

    def test_multiple_menu_actions_and_modern_sdk_metadata(self):
        source = EXAMPLE.replace('    def copy_id(self, context):', '''
        self.second = self.add_menu_item(MenuItemData(
            menu_type=MenuItemType.MESSAGE_CONTEXT_MENU,
            text="Show formatted text",
            on_click=self.display_text,
            priority=3,
        ))

    def display_text(self, context):
        """A callback with an early return."""
        message = context.get("message")
        if message is None:
            return
        self.logger.info(f"Text: {str(message.messageOwner.message).strip().upper()!s}.")

    def copy_id(self, context):''').replace(
            '__version__ = "1.0"',
            '__version__ = "1.0"\n__sdk_version__ = ">=1.4.4.3"\n__category__ = ["chats", "tools"]\n__requirements__ = []',
        )
        plugin = self.compile_source(source, ".plugin")
        self.assertEqual(len(plugin["menuItems"]), 2)
        self.assertEqual(plugin["menuItems"][1], {
            "title": "Show formatted text", "operation": "show", "field": "messageText",
            "prefix": "Text: ", "suffix": ".", "transforms": ["trim", "uppercase"],
        })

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
        with self.assertRaises(compiler.UnsupportedPlugin):
            self.compile_source(EXAMPLE + '\n__requirements__ = ["external-module"]\n')

    def test_generated_catalog_contains_data_only(self):
        with tempfile.TemporaryDirectory() as temporary:
            path = Path(temporary) / "Catalog.swift"
            compiler.main(["compile", str(ROOT / "plugins"), str(path)])
            swift = path.read_text(encoding="utf-8")
            encoded = swift.split('"')[1]
            plugins = json.loads(base64.b64decode(encoded, validate=True))
            demo = next(plugin for plugin in plugins if plugin["id"] == "chatmods_copy_message_id")
            self.assertEqual(demo["menuItems"][0]["operation"], "copy")
            rules = json.loads(base64.b64decode(swift.split('"')[3], validate=True))
            self.assertIn("utm_source", rules)
            self.assertIn("si@*.youtube.com", rules)

    def test_create_installable_package_from_original_source(self):
        with tempfile.TemporaryDirectory() as temporary:
            path = Path(temporary) / "copy-id.chatmods-plugin"
            original = ROOT / "plugins" / "copy_message_id.py"
            compiler.main(["compile", "--package", str(original), str(path)])
            package = json.loads(path.read_text(encoding="utf-8"))
            self.assertEqual(package["version"], 1)
            self.assertEqual(package["plugin"], compiler.compile_plugin(original))

    def test_command_extracts_template_without_executing_the_hook(self):
        plugin = self.compile_source(COMMAND, ".plugin")
        self.assertEqual(plugin["menuItems"], [])
        self.assertEqual(plugin["command"], {
            "trigger": ".greet",
            "template": "Good to see you, {name}!",
            "usage": ".greet <name>",
            "settingTitle": "Greeting Template",
        })

    def test_command_rejects_an_unsupported_side_effect_or_format_field(self):
        for before, after in (
            ('"Good to see you, {name}!"', '"Hello, {name.__class__}!"'),
            ('greeting.format(name=name)', 'self.upload(name)'),
        ):
            with self.subTest(after=after), self.assertRaises(compiler.UnsupportedPlugin):
                self.compile_source(COMMAND.replace(before, after))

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
