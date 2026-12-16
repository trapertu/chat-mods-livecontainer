import Foundation

typealias Tint = ChatModsProfileTint
let suite = "exteraGram.profile.check.\(UUID().uuidString)"
let defaults = UserDefaults(suiteName: suite)!
defer { defaults.removePersistentDomain(forName: suite) }
precondition(Tint.extent(defaults: defaults) == .header)
defaults.set(true, forKey: Tint.key)
precondition(Tint.extent(defaults: defaults) == .page)
precondition(Tint.resolve(.standard, extent: .page) == .standard)
precondition(Tint.card(.standard) == nil)
let black = ProfileRGB(r: 0, g: 0, b: 0)
let dark = profileColorLook(main: ProfileRGB(rgb24: 0x304660), secondary: ProfileRGB(rgb24: 0x422260))
precondition(Tint.resolve(dark, extent: .page) == dark)
let whiteGift = ProfileLook.colorful(ProfileBackdropColors(center: .white, edge: .white, text: black))
precondition(Tint.resolve(whiteGift, extent: .header) == whiteGift)
precondition(profilePageLook(whiteGift, extent: .header) == .standard)
precondition(profileShownLook(dark, tabsPinned: true, onChatTab: true) == .standard)
precondition(profileShownLook(dark, tabsPinned: true, onChatTab: false) == dark)
precondition(!profilePageIsPlain(look: dark, tabsPinned: true))
precondition(profilePageIsPlain(look: .standard, tabsPinned: true))
precondition(profilePinSwitchesLook(look: dark, onChatTab: true))
precondition(!profilePinSwitchesLook(look: dark, onChatTab: false))
precondition(profileTabChangeSwitchesLook(look: dark, tabsPinned: true, fromChatTab: false, toChatTab: true))
var checked = 0
for r in 0...10 {
    for g in 0...10 {
        for b in 0...10 {
            let outer = ProfileRGB(r: CGFloat(r) / 10, g: CGFloat(g) / 10, b: CGFloat(b) / 10)
            let inner = ProfileRGB(r: CGFloat(10 - b) / 10, g: CGFloat(10 - r) / 10, b: CGFloat(10 - g) / 10)
            let gift = ProfileLook.colorful(ProfileBackdropColors(center: inner, edge: outer, text: black))
            let base = profileColorLook(main: outer, secondary: inner)
            for original in [gift, base] {
                precondition(Tint.resolve(original, extent: .header) == original)
                let full = Tint.resolve(original, extent: .page)
                precondition(Tint.resolve(full, extent: .page) == full)
                precondition(profilePageLook(full, extent: .page) == full)
                guard case let .colorful(colors) = full, let style = Tint.card(full) else { fatalError("Missing card") }
                let gradient = ProfileGradient(colors)
                for y: CGFloat in [0, 100, 160, 306, 437, 560, 874] {
                    let background = gradient.color(atY: y)
                    precondition(background.contrast(with: .white) >= 4.5)
                    let card = style.cardColor(over: background)
                    precondition(style.label.contrast(with: card) >= 4.5)
                    precondition(style.value.contrast(with: card) >= 4.5)
                    checked += 1
                }
            }
        }
    }
}
print("Profile tint, gift priority inputs, tab pinning, fallback and \(checked) gradient/card samples passed")
