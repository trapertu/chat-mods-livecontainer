typealias Kind = ChatModsSearchKind
typealias Source = ChatModsSearchSource

precondition(Kind.allCases.count == 12)
precondition(Set(Kind.allCases.map { $0.rawValue }).count == 12)
precondition(Source.preferred(typeCount: 18, authorCount: 110) == .byType)
precondition(Source.preferred(typeCount: 250, authorCount: 11) == .byAuthor)
precondition(Source.preferred(typeCount: 0, authorCount: 110) == .byType)
precondition(Source.preferred(typeCount: 200, authorCount: 0) == .byAuthor)
precondition(Source.preferred(typeCount: 33, authorCount: 33) == .byType)
precondition(Source.needsAnotherPage(newMatches: 0, pages: 8, completed: false, advanced: true))
precondition(Source.needsAnotherPage(newMatches: 9, pages: 4, completed: false, advanced: true))
precondition(!Source.needsAnotherPage(newMatches: 1, pages: 5, completed: false, advanced: true))
precondition(!Source.needsAnotherPage(newMatches: 10, pages: 1, completed: false, advanced: true))
precondition(!Source.needsAnotherPage(newMatches: 0, pages: 1, completed: true, advanced: true))
precondition(!Source.needsAnotherPage(newMatches: 0, pages: 1, completed: false, advanced: false))

func kind(sticker: Bool = false, round: Bool = false, voice: Bool = false, music: Bool = false, animated: Bool = false, video: Bool = false) -> Kind? {
    return Kind.fileKind(sticker: sticker, roundVideo: round, voice: voice, music: music, animated: animated, video: video)
}
precondition(kind() == .document)
precondition(kind(sticker: true, animated: true, video: true) == nil)
precondition(kind(sticker: true) == nil)
precondition(kind(round: true, video: true) == .roundVideo)
precondition(kind(voice: true, music: true) == .voice)
precondition(kind(music: true) == .music)
precondition(kind(animated: true, video: true) == .gif)
precondition(kind(video: true) == .video)
print("Search filters, file types and sparse pagination passed.")
