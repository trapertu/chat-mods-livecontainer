import Foundation

typealias Motion = ChatModsWindowMotion
let suite = "check.transitions.\(UUID().uuidString)"
let settings = UserDefaults(suiteName: suite)!
defer { settings.removePersistentDomain(forName: suite) }

for value in [-1, 0, 1, 2, 3] {
    settings.set(value, forKey: Motion.key)
    for mask in 0..<16 {
        let choice = Motion.selected(defaults: settings, reduceMotion: mask & 1 != 0, interactive: mask & 2 != 0, expansion: mask & 4 != 0, flat: mask & 8 != 0)
        precondition(choice == (mask == 0 ? Motion(rawValue: value) ?? .standard : .standard))
    }
}
precondition(abs(Motion.emphasized(0.166666) - 0.4) < 0.00001)
precondition(Motion.emphasized(-1) == 0 && Motion.emphasized(1.1) == 1)
precondition(Motion.pose(open: true, progress: 50 / 450, width: 402).alpha == 0)
precondition(Motion.pose(open: true, progress: 133 / 450, width: 402).alpha == 1)
precondition(Motion.pose(open: false, progress: 35 / 450, width: 402).alpha == 1)
precondition(abs(Motion.pose(open: false, progress: 118 / 450, width: 402).alpha) < 0.0001)
for width: CGFloat in [0, 50, 320, 402, 744, 1024] {
    var last: CGFloat = -1
    var opacity: CGFloat = 0
    var reverse: CGFloat = 1
    for frame in 0...1800 {
        let t = CGFloat(frame) / 1800
        let enter = Motion.pose(open: true, progress: t, width: width)
        let exit = Motion.pose(open: false, progress: t, width: width)
        precondition(enter.fraction >= last && enter.alpha >= opacity && exit.alpha <= reverse)
        precondition((0...1).contains(enter.alpha) && (0...1).contains(exit.alpha))
        precondition(enter.x >= 0 && exit.x >= 0 && abs(enter.x + exit.x - min(width, 96)) < 0.0001)
        precondition(abs(enter.fraction + exit.fraction - 1) < 0.0001)
        last = enter.fraction
        opacity = enter.alpha
        reverse = exit.alpha
    }
    precondition(last == 1 && opacity == 1 && reverse == 0)
}
print("Window motion preferences, 80 eligibility cases and 10,806 sampled enter/exit pairs passed")
