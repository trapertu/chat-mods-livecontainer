"""Extract only the production Swift files under test, with no rewritten imports."""
from pathlib import Path
import subprocess
import sys

FILES = (
    "TelegramCore/Sources/SyncCore/ChatModsWebPushRPC.swift",
    "SettingsUI/Sources/ChatModsWebPushPairing.swift",
    "SettingsUI/Sources/ChatModsWebPushController.swift",
    "SettingsUI/Sources/ChatModsSimplePushController.swift",
    "SettingsUI/Sources/ChatModsSimplePushRelay.swift",
    "SettingsUI/Sources/ChatModsSettingRows.swift",
    "SettingsUI/Sources/ChatModsSettingsLinkUI.swift",
    "TelegramUIPreferences/Sources/ChatModsSettingsLinks.swift",
    "TelegramUIPreferences/Sources/ChatModsCalculation.swift",
    "TelegramUIPreferences/Sources/ChatModsPills.swift",
    "TelegramUIPreferences/Sources/ChatModsPillGlyph.swift",
    "TelegramUIPreferences/Sources/ChatModsPillStackView.swift",
    "TelegramUI/Components/ChatListHeaderComponent/Sources/ChatModsSnowView.swift",
    "TelegramUIPreferences/Sources/ChatModsRegistrationDate.swift",
    "SettingsUI/Sources/ChatModsLanguagePicker.swift",
    "SettingsUI/Sources/ChatModsProxyEditor.swift",
    "TelegramCore/Sources/SyncCore/ChatModsProxyBookmarks.swift",
    "TelegramCore/Sources/SyncCore/ChatModsProxyRules.swift",
    "BrowserUI/Sources/ChatModsBrowserFilter.swift",
    "Display/Source/ChatModsInterfaceIcons.swift",
    "Display/Source/Navigation/ChatModsSplitLayout.swift",
    "Display/Source/Navigation/ChatModsWindowMotion.swift",
    "TelegramUIPreferences/Sources/ChatModsAppearance.swift",
    "TelegramUIPreferences/Sources/ChatModsLyrics.swift",
    "TelegramUIPreferences/Sources/ChatModsTTML.swift",
    "MediaPlayer/Sources/ChatModsMusicSpeed.swift",
    "TelegramUI/Components/PeerInfo/ProfileModel/Sources/ChatModsProfileTint.swift",
    "PhotoResources/Sources/ChatModsCoverPalette.swift",
    "TelegramUI/Sources/ChatModsPlayerDeck.swift",
    "TelegramUI/Sources/ChatModsEmbeddedLyrics.swift",
    "TelegramUI/Sources/ChatModsLyricsSheet.swift",
    "SettingsUI/Sources/ChatModsTabEditor.swift",
    "SettingsUI/Sources/ChatModsDrawerEditor.swift",
    "TabBarUI/Sources/ChatModsDrawer.swift",
    "SettingsUI/Sources/ChatModsIconEditor.swift",
    "SettingsUI/Sources/ChatModsIconArchive.swift",
    "GalleryUI/Sources/Items/ChatModsImageSearch.swift",
    "GalleryUI/Sources/Items/ChatModsImageSearchProvider.swift",
    "GalleryUI/Sources/Items/ChatModsImageSearchUpload.swift",
)


def extract(destination):
    root = Path(__file__).resolve().parents[2]
    base = destination.resolve()
    base.mkdir(parents=True, exist_ok=True)
    subprocess.run(["git", "init", "--quiet"], cwd=base, check=True)
    subprocess.run(
        ["git", "-c", "core.autocrlf=false", "apply",
         *("--include=submodules/" + name for name in FILES),
         str(root / "telegram-ios.patch")],
        cwd=base, check=True,
    )
    for name in FILES:
        source = base / "submodules" / name
        if not source.is_file() or source.stat().st_size == 0:
            raise RuntimeError(f"Missing production source: {name}")
    return base


if __name__ == "__main__":
    extract(Path(sys.argv[1]))
