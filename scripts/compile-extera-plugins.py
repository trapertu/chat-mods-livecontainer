"""Translate a supported exteraGram menu callback into a declarative iOS action."""

import ast
import base64
import json
from pathlib import Path
import re
import sys


class UnsupportedPlugin(ValueError):
    pass


def require(condition, message):
    if not condition:
        raise UnsupportedPlugin(message)


def literal(node, expected):
    require(isinstance(node, ast.Constant) and type(node.value) is expected, "Expected a literal " + expected.__name__)
    return node.value


def expression_is(node, source):
    return ast.dump(node) == ast.dump(ast.parse(source, mode="eval").body)


def member_name(node, owner):
    if isinstance(node, ast.Attribute) and isinstance(node.value, ast.Name) and node.value.id == owner:
        return node.attr
    return None


def only_parameter_names(method):
    args = method.args
    require(not (args.posonlyargs or args.vararg or args.kwonlyargs or args.kwarg or args.defaults), "Unsupported callback parameters")
    return [arg.arg for arg in args.args]


def parse_menu(loader):
    require(only_parameter_names(loader) == ["self"] and len(loader.body) == 1, "Expected one menu registration in on_plugin_load")
    statement = loader.body[0]
    if isinstance(statement, ast.Assign):
        require(len(statement.targets) == 1 and member_name(statement.targets[0], "self") is not None, "Unsupported menu registration assignment")
    else:
        require(isinstance(statement, ast.Expr), "Unsupported menu registration")
    registration = statement.value
    require(isinstance(registration, ast.Call) and member_name(registration.func, "self") == "add_menu_item", "Expected self.add_menu_item")
    require(len(registration.args) == 1 and not registration.keywords, "Expected one MenuItemData argument")
    menu = registration.args[0]
    require(isinstance(menu, ast.Call) and isinstance(menu.func, ast.Name) and menu.func.id == "MenuItemData" and not menu.args, "Expected keyword arguments to MenuItemData")
    fields = {keyword.arg: keyword.value for keyword in menu.keywords}
    require(len(fields) == len(menu.keywords) and fields.keys() >= {"menu_type", "text", "on_click"}, "Incomplete menu item")
    require(expression_is(fields["menu_type"], "MenuItemType.MESSAGE_CONTEXT_MENU"), "Only message context menus are supported")
    for field in fields.keys() - {"menu_type", "text", "on_click"}:
        require(field in {"icon", "subtext", "item_id", "priority"}, "Unsupported menu field")
        literal(fields[field], int if field == "priority" else str)
    title = literal(fields["text"], str).strip()
    callback = member_name(fields["on_click"], "self")
    require(0 < len(title) <= 80 and callback is not None, "Expected a short menu title and a plugin callback")
    return title, callback


def parse_callback(method, imports):
    parameters = only_parameter_names(method)
    require(len(parameters) == 2 and parameters[0] == "self", "Expected callback with one context argument")
    require(len(method.body) == 2 and isinstance(method.body[0], ast.Assign), "Expected message lookup and one guarded action")
    binding, guard = method.body
    require(len(binding.targets) == 1 and isinstance(binding.targets[0], ast.Name), "Expected a local message variable")
    message = binding.targets[0].id
    require(expression_is(binding.value, f"{parameters[1]}.get('message')"), "Only the selected message is available")
    require(isinstance(guard, ast.If) and expression_is(guard.test, message) and len(guard.body) == 1 and not guard.orelse, "Expected an action guarded by a selected message")
    require(isinstance(guard.body[0], ast.Expr) and isinstance(guard.body[0].value, ast.Call), "Expected one supported action")
    call = guard.body[0].value
    require(len(call.args) == 1 and not call.keywords, "Expected one literal message field")
    argument = call.args[0]
    if isinstance(call.func, ast.Name) and call.func.id == "copy_to_clipboard" and ("android_utils", "copy_to_clipboard") in imports:
        require(expression_is(argument, f"str({message}.getId())"), "Only copying the selected message ID is supported")
        return "copyMessageID", ""
    if member_name(call.func, "self") == "log" and isinstance(argument, ast.JoinedStr):
        require(len(argument.values) == 2, "Expected a literal prefix followed by the message ID")
        prefix, value = argument.values
        prefix = literal(prefix, str)
        require(len(prefix) <= 80 and isinstance(value, ast.FormattedValue) and value.conversion == -1 and value.format_spec is None and expression_is(value.value, f"{message}.getId()"), "Only displaying the selected message ID is supported")
        return "showMessageID", prefix
    raise UnsupportedPlugin("Unsupported message action")


def compile_plugin(path):
    require(path.stat().st_size <= 64 * 1024, "Plugin source exceeds 64 KiB")
    module = ast.parse(path.read_text(encoding="utf-8-sig"), filename=str(path))
    metadata = {}
    imports = set()
    plugin_class = None
    for statement in module.body:
        if isinstance(statement, ast.ImportFrom):
            allowed = {
                "android_utils": {"copy_to_clipboard"},
                "base_plugin": {"BasePlugin", "MenuItemData", "MenuItemType"},
                "typing": {"Any", "Dict"},
            }
            require(statement.level == 0 and statement.module in allowed, "Unsupported import")
            for name in statement.names:
                require(name.asname is None and name.name in allowed[statement.module], "Unsupported import")
                imports.add((statement.module, name.name))
        elif isinstance(statement, ast.Assign) and len(statement.targets) == 1 and isinstance(statement.targets[0], ast.Name):
            key = statement.targets[0].id
            require(key in {"__id__", "__name__", "__description__", "__author__", "__version__", "__icon__", "__min_version__"} and key not in metadata, "Unsupported or repeated metadata")
            metadata[key] = literal(statement.value, str)
        elif isinstance(statement, ast.ClassDef) and plugin_class is None:
            plugin_class = statement
        else:
            raise UnsupportedPlugin("Expected only imports, literal metadata, and one BasePlugin class")

    plugin_id = metadata.get("__id__", "")
    name = metadata.get("__name__", "").strip()
    require(re.fullmatch(r"[a-z][a-z0-9_]{2,63}", plugin_id) and 0 < len(name) <= 80, "Expected a valid plugin ID and name")
    require({("base_plugin", name) for name in ("BasePlugin", "MenuItemData", "MenuItemType")} <= imports, "Expected imports from base_plugin")
    require(plugin_class is not None and len(plugin_class.bases) == 1 and expression_is(plugin_class.bases[0], "BasePlugin") and not (plugin_class.keywords or plugin_class.decorator_list), "Expected one undecorated BasePlugin class")
    for method in plugin_class.body:
        require(isinstance(method, ast.FunctionDef) and not method.decorator_list, "Only undecorated plugin methods are supported")
    methods = {method.name: method for method in plugin_class.body}
    require(len(methods) == len(plugin_class.body) == 2 and "on_plugin_load" in methods, "Expected one menu loader and one callback")
    title, callback = parse_menu(methods.pop("on_plugin_load"))
    require(callback in methods, "Menu callback is missing")
    operation, prefix = parse_callback(methods[callback], imports)
    return {"id": plugin_id, "name": name, "menuTitle": title, "operation": operation, "prefix": prefix}


def clear_urls_rules(path):
    require(path.stat().st_size <= 64 * 1024, "ClearURLs source exceeds 64 KiB")
    module = ast.parse(path.read_text(encoding="utf-8-sig"), filename=str(path))
    rules = [
        statement.value
        for statement in module.body
        if isinstance(statement, ast.Assign)
        and len(statement.targets) == 1
        and isinstance(statement.targets[0], ast.Name)
        and statement.targets[0].id == "DEFAULT_RULES"
    ]
    require(len(rules) == 1 and isinstance(rules[0], ast.List), "Expected ClearURLs DEFAULT_RULES")
    values = [literal(element, str) for element in rules[0].elts]
    require(0 < len(values) <= 512, "Unexpected number of ClearURLs rules")
    require(all(re.fullmatch(r"[a-zA-Z0-9_*-]+(?:@[a-zA-Z0-9.*-]+)?", value) and len(value) <= 96 for value in values), "Invalid ClearURLs rule")
    return values


def encode(value):
    return base64.b64encode(json.dumps(value, ensure_ascii=False).encode("utf-8")).decode("ascii")


def main(argv):
    if len(argv) != 3:
        sys.exit("Usage: compile-extera-plugins.py PLUGIN_DIRECTORY OUTPUT_SWIFT")
    directory, output = map(Path, argv[1:])
    entries = []
    ids = set()
    for source in sorted(directory.iterdir()):
        if source.suffix not in {".py", ".plugin"} or not source.is_file():
            continue
        try:
            plugin = compile_plugin(source)
            require(plugin["id"] not in ids, "Repeated plugin ID")
        except (UnsupportedPlugin, OSError, UnicodeError, SyntaxError, RecursionError) as error:
            sys.exit(f"{source.name}: {error}")
        ids.add(plugin["id"])
        entries.append(plugin)
    original = directory / "ports" / "clearURLs.plugin"
    try:
        rules = clear_urls_rules(original) if original.is_file() else []
    except (UnsupportedPlugin, OSError, UnicodeError, SyntaxError, RecursionError) as error:
        sys.exit(f"{original.name}: {error}")
    output.write_text(
        '// Generated by compile-extera-plugins.py.\n'
        'enum ChatModsPythonPluginCatalog {\n'
        f'    static let encoded = "{encode(entries)}"\n'
        f'    static let clearURLsRulesEncoded = "{encode(rules)}"\n'
        '}\n',
        encoding="utf-8",
    )
    print(f"Compiled {len(entries)} exteraGram menu plugins")


if __name__ == "__main__":
    main(sys.argv)
