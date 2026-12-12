from base_plugin import BasePlugin, HookResult, HookStrategy
from ui.settings import Input

__id__ = "chatmods_greeting_command"
__name__ = "Greeting Command"
__description__ = "Type .greet followed by a name to use your greeting template."
__version__ = "1.0"
__category__ = ["chats", "tools"]

DEFAULT_TEMPLATE = "Good to see you, {name}!"


class GreetingCommand(BasePlugin):
    def on_plugin_load(self):
        self.add_on_send_message_hook()

    def create_settings(self):
        return [
            Input(
                key="greeting",
                text="Greeting Template",
                default=DEFAULT_TEMPLATE,
            ),
        ]

    def on_send_message_hook(self, account, params):
        if not isinstance(getattr(params, "message", None), str):
            return HookResult()

        draft = params.message.strip()
        if not draft.startswith(".greet"):
            return HookResult()

        parts = draft.split(" ", 1)
        name = parts[1].strip() if len(parts) > 1 else ""

        if not name:
            params.message = ".greet <name>"
            return HookResult(strategy=HookStrategy.MODIFY, params=params)

        greeting = self.get_setting("greeting", DEFAULT_TEMPLATE)
        try:
            params.message = greeting.format(name=name)
        except Exception:
            params.message = "Add {name} to the greeting template."

        return HookResult(strategy=HookStrategy.MODIFY, params=params)
