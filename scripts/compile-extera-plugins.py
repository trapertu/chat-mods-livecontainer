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


def valid_title(text):
    return 0 < len(text) <= 80 and len(text.splitlines()) == 1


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


def without_docstring(statements):
    if statements and isinstance(statements[0], ast.Expr):
        first = statements[0].value
        if isinstance(first, ast.Constant) and isinstance(first.value, str):
            return statements[1:]
    return statements


def parse_menu(statement):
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
    require(valid_title(title) and callback is not None, "Expected a short menu title and a plugin callback")
    return title, callback


def parse_message_value(argument, message):
    if isinstance(argument, ast.JoinedStr):
        values = argument.values
        formatted = [index for index, value in enumerate(values) if isinstance(value, ast.FormattedValue)]
        require(len(formatted) == 1, "Expected one message field in the formatted string")
        field_index = formatted[0]
        value = values[field_index]
        require(value.conversion in {-1, ord("s")} and value.format_spec is None, "Unsupported message formatting")
        prefix = "".join(literal(node, str) for node in values[:field_index])
        suffix = "".join(literal(node, str) for node in values[field_index + 1:])
        argument = value.value
    else:
        prefix = suffix = ""
    require(len(prefix) <= 80 and len(suffix) <= 80, "Message labels exceed 80 characters")

    transforms = {"strip": "trim", "upper": "uppercase", "lower": "lowercase"}
    steps = []
    while isinstance(argument, ast.Call) and not argument.keywords:
        if isinstance(argument.func, ast.Name) and argument.func.id == "str" and len(argument.args) == 1:
            argument = argument.args[0]
        elif isinstance(argument.func, ast.Attribute) and argument.func.attr in transforms and not argument.args:
            steps.append(transforms[argument.func.attr])
            argument = argument.func.value
        else:
            break
    require(len(steps) <= 3, "At most three text transforms are supported")
    if expression_is(argument, f"{message}.getId()"):
        field = "messageID"
    elif any(expression_is(argument, value) for value in (f"{message}.messageText", f"{message}.messageOwner.message")):
        field = "messageText"
    else:
        raise UnsupportedPlugin("Only the selected message ID and text are available")
    return {"field": field, "prefix": prefix, "suffix": suffix, "transforms": list(reversed(steps))}


def parse_callback(method, imports):
    parameters = only_parameter_names(method)
    require(len(parameters) == 2 and parameters[0] == "self", "Expected callback with one context argument")
    statements = without_docstring(method.body)
    require(len(statements) in {2, 3} and isinstance(statements[0], ast.Assign), "Expected message lookup and one guarded action")
    binding, guard, *rest = statements
    require(len(binding.targets) == 1 and isinstance(binding.targets[0], ast.Name), "Expected a local message variable")
    message = binding.targets[0].id
    require(expression_is(binding.value, f"{parameters[1]}.get('message')"), "Only the selected message is available")
    require(isinstance(guard, ast.If) and len(guard.body) == 1 and not guard.orelse, "Expected an action guarded by a selected message")
    if rest:
        require(
            (expression_is(guard.test, f"not {message}") or expression_is(guard.test, f"{message} is None"))
            and isinstance(guard.body[0], ast.Return) and guard.body[0].value is None,
            "Expected an early return when the selected message is missing",
        )
        action = rest[0]
    else:
        require(expression_is(guard.test, message) or expression_is(guard.test, f"{message} is not None"), "Expected a selected message")
        action = guard.body[0]
    require(isinstance(action, ast.Expr) and isinstance(action.value, ast.Call), "Expected one supported action")
    call = action.value
    require(len(call.args) == 1 and not call.keywords, "Expected one message value")
    if isinstance(call.func, ast.Name) and call.func.id == "copy_to_clipboard" and ("android_utils", "copy_to_clipboard") in imports:
        operation = "copy"
    elif member_name(call.func, "self") == "log" or expression_is(call.func, "self.logger.info"):
        operation = "show"
    else:
        raise UnsupportedPlugin("Unsupported message action")
    return {"operation": operation, **parse_message_value(call.args[0], message)}


def compile_plugin(path):
    require(path.stat().st_size <= 64 * 1024, "Plugin source exceeds 64 KiB")
    module = ast.parse(path.read_text(encoding="utf-8-sig"), filename=str(path))
    metadata = {}
    imports = set()
    plugin_class = None
    for statement in without_docstring(module.body):
        if isinstance(statement, ast.ImportFrom):
            allowed = {
                "android_utils": {"copy_to_clipboard"},
                "base_plugin": {"BasePlugin", "MenuItemData", "MenuItemType"},
                "typing": {"Any", "Dict", "List", "Mapping", "Optional"},
            }
            require(statement.level == 0 and statement.module in allowed, "Unsupported import")
            for name in statement.names:
                require(name.asname is None and name.name in allowed[statement.module], "Unsupported import")
                imports.add((statement.module, name.name))
        elif isinstance(statement, ast.Assign) and len(statement.targets) == 1 and isinstance(statement.targets[0], ast.Name):
            key = statement.targets[0].id
            allowed = {"__id__", "__name__", "__description__", "__author__", "__version__", "__icon__", "__min_version__", "__app_version__", "__sdk_version__", "__category__", "__requirements__"}
            require(key in allowed and key not in metadata, "Unsupported or repeated metadata")
            if key == "__requirements__":
                require(isinstance(statement.value, (ast.List, ast.Tuple)) and not statement.value.elts, "External Python dependencies are unavailable")
                metadata[key] = []
            elif key == "__category__" and isinstance(statement.value, (ast.List, ast.Tuple)):
                metadata[key] = [literal(element, str) for element in statement.value.elts]
            else:
                metadata[key] = literal(statement.value, str)
        elif isinstance(statement, ast.ClassDef) and plugin_class is None:
            plugin_class = statement
        else:
            raise UnsupportedPlugin("Expected only imports, literal metadata, and one BasePlugin class")

    plugin_id = metadata.get("__id__", "")
    name = metadata.get("__name__", "").strip()
    require(re.fullmatch(r"[A-Za-z][A-Za-z0-9_-]{1,63}", plugin_id) and valid_title(name), "Expected a valid plugin ID and name")
    require({("base_plugin", name) for name in ("BasePlugin", "MenuItemData", "MenuItemType")} <= imports, "Expected imports from base_plugin")
    require(plugin_class is not None and len(plugin_class.bases) == 1 and expression_is(plugin_class.bases[0], "BasePlugin") and not (plugin_class.keywords or plugin_class.decorator_list), "Expected one undecorated BasePlugin class")
    body = without_docstring(plugin_class.body)
    for method in body:
        require(isinstance(method, ast.FunctionDef) and not method.decorator_list, "Only undecorated plugin methods are supported")
    methods = {method.name: method for method in body}
    require(len(methods) == len(body) and "on_plugin_load" in methods, "Expected one menu loader")
    loader = methods.pop("on_plugin_load")
    registrations = without_docstring(loader.body)
    require(only_parameter_names(loader) == ["self"] and 1 <= len(registrations) <= 8, "Expected one to eight menu registrations")
    menus = [parse_menu(statement) for statement in registrations]
    require(len({title for title, _ in menus}) == len(menus), "Each menu item needs a different title")
    require({callback for _, callback in menus} == methods.keys(), "Only registered menu callbacks are supported")
    callbacks = {name: parse_callback(method, imports) for name, method in methods.items()}
    author = metadata.get("__author__", "").strip()
    description = metadata.get("__description__", "").strip()
    require(len(author) <= 80 and len(description) <= 800, "Plugin author or description is too long")
    return {
        "id": plugin_id,
        "name": name,
        "author": author,
        "description": description,
        "menuItems": [{"title": title, **callbacks[callback]} for title, callback in menus],
    }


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
    if len(argv) == 4 and argv[1] == "--package":
        source, output = map(Path, argv[2:])
        try:
            require(source.suffix.lower() in {".py", ".plugin"}, "Select a .py or .plugin source file")
            require(output.suffix.lower() == ".chatmods-plugin", "Use the .chatmods-plugin extension for the package")
            plugin = compile_plugin(source)
            output.write_text(json.dumps({"version": 1, "plugin": plugin}, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        except (UnsupportedPlugin, OSError, UnicodeError, SyntaxError, RecursionError) as error:
            sys.exit(f"{source.name}: {error}")
        return
    if len(argv) != 3:
        sys.exit(
            "Usage: compile-extera-plugins.py PLUGIN_DIRECTORY OUTPUT_SWIFT\n"
            "       compile-extera-plugins.py --package SOURCE OUTPUT.chatmods-plugin"
        )
    directory, output = map(Path, argv[1:])
    entries = []
    ids = set()
    for source in sorted(directory.iterdir()):
        if source.suffix not in {".py", ".plugin"} or not source.is_file():
            continue
        try:
            plugin = compile_plugin(source)
            require(plugin["id"].lower() not in ids, "Repeated plugin ID")
        except (UnsupportedPlugin, OSError, UnicodeError, SyntaxError, RecursionError) as error:
            sys.exit(f"{source.name}: {error}")
        ids.add(plugin["id"].lower())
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
