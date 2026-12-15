typealias Role = ChatModsFolderRole
typealias Rule = ChatModsFolderRule
precondition(Role.any.allows(creator: false, administrator: false))
precondition(!Role.owner.allows(creator: false, administrator: true))
precondition(Role.owner.allows(creator: true, administrator: false))
precondition(Role.administrator.allows(creator: true, administrator: false))
precondition(Role.administrator.allows(creator: false, administrator: true))
precondition(!Role.administrator.allows(creator: false, administrator: false))

let first = Rule.updated([], id: 2, role: .owner)
let second = Rule.updated(first, id: 3, role: .administrator)
let changed = Rule.updated(second, id: 2, role: .administrator)
precondition(first.count == 1 && first[0].role == .owner)
precondition(changed.count == 2 && changed.allSatisfy { $0.role == .administrator })
precondition(Rule.updated(second, id: 3, role: .any) == first)
precondition(Rule.pruned(second, eligible: [2]) == first)
precondition(Rule.pruned(second, eligible: []).isEmpty)
precondition(Rule.pruned(first + first + [Rule(id: 3, value: 99)], eligible: [2, 3]) == first)
print("Folder creator, administrator, removal and eligibility checks passed.")
