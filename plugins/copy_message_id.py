from android_utils import copy_to_clipboard
from base_plugin import BasePlugin, MenuItemData, MenuItemType

__id__ = "chatmods_copy_message_id"
__name__ = "Copy Message ID"
__description__ = "Copy the selected message ID from its context menu."
__version__ = "1.0"


class CopyMessageID(BasePlugin):
    def on_plugin_load(self):
        self.add_menu_item(MenuItemData(
            menu_type=MenuItemType.MESSAGE_CONTEXT_MENU,
            text="Copy Message ID",
            on_click=self.copy_id,
            icon="msg_copy",
        ))

    def copy_id(self, context):
        message = context.get("message")
        if message:
            copy_to_clipboard(str(message.getId()))
