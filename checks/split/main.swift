import Foundation

typealias Split = ChatModsSplitLayout
let auto = Split(mode: .automatic, percent: nil)
let forced = Split(mode: .on, percent: nil)
let off = Split(mode: .off, percent: 55)
precondition(auto.customMasterWidth(width: 1366, left: 0, right: 0) == nil)
precondition(forced.customMasterWidth(width: 1024, left: 0, right: 0) == 358)
precondition(forced.customMasterWidth(width: 692, left: 0, right: 0) == 320)
precondition(forced.customMasterWidth(width: 691, left: 0, right: 0) == nil)
precondition(forced.usesTwoColumns(regular: false, width: 844, left: 47, right: 47, hasHinge: false))
precondition(!forced.usesTwoColumns(regular: false, width: 756, left: 47, right: 47, hasHinge: false))
precondition(!auto.usesTwoColumns(regular: false, width: 1024, left: 0, right: 0, hasHinge: false))
precondition(auto.usesTwoColumns(regular: true, width: 600, left: 0, right: 0, hasHinge: false))
precondition(!off.usesTwoColumns(regular: true, width: 1366, left: 0, right: 0, hasHinge: false))
precondition(off.usesTwoColumns(regular: true, width: 900, left: 0, right: 0, hasHinge: true))
precondition(Split.draggedPercent(position: 358, width: 1000, left: 0, right: 0) == 35)
precondition(Split.draggedPercent(position: 9999, width: 1366, left: 0, right: 0) == 60)
precondition(Split.draggedPercent(position: 100, width: 360, left: 0, right: 0) == nil)
precondition(Split.draggedPercent(position: .nan, width: 900, left: 0, right: 0) == nil)
for width: CGFloat in [692, 744, 820, 852, 956, 1024, 1194, 1280, 1366, 1600, 2560] {
    for left: CGFloat in [0, 21, 59] {
        for right: CGFloat in [0, 24, 59] {
            for percent in Split.range {
                let plan = Split(mode: .on, percent: percent)
                if width - left - right >= 692 {
                    let actual = plan.customMasterWidth(width: width, left: left, right: right)!
                    precondition(actual - left >= 320)
                    precondition(width - right - actual >= 372)
                    precondition(actual - left <= (width - left - right) * 0.6)
                } else {
                    precondition(plan.customMasterWidth(width: width, left: left, right: right) == nil)
                }
            }
        }
    }
}
let suite = "exteraGram.split." + UUID().uuidString
let storage = UserDefaults(suiteName: suite)!
defer { storage.removePersistentDomain(forName: suite) }
Split.setPercent(90, defaults: storage)
precondition(Split.read(defaults: storage).percent == 60)
Split.setPercent(nil, defaults: storage)
precondition(Split.read(defaults: storage) == auto)
print("Two-column sizing, safe areas, hinge, drag snap and stored width checks passed")
