import Foundation
import Combine

/// Sources the viewer favorited, kept in the order they were added.
@MainActor public final class SourceFavorites: ObservableObject {
    @Published private var keys: [String]
    @Published public private(set) var revision = 0
    public var onChange: (@MainActor () -> Void)?
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        keys = defaults.stringArray(forKey: "sourceFavorites.v1") ?? []
    }

    public nonisolated static func key(_ site: Site, origin: URL) -> String {
        EpisodeSkipSettings.scope(origin: site.origin(or: origin), source: site.sourceKey, video: "")
    }

    public func contains(_ site: Site, origin: URL) -> Bool {
        keys.contains(Self.key(site, origin: origin))
    }

    public func toggle(_ site: Site, origin: URL) {
        let key = Self.key(site, origin: origin)
        if keys.contains(key) { keys.removeAll { $0 == key } } else { keys.append(key) }
        save()
        revision += 1
        onChange?()
    }

    public var savedKeys: [String] { keys }

    public func adopt(_ keys: [String]) {
        guard keys != self.keys else { return }
        self.keys = keys
        save()
        revision += 1
    }

    public func moveOrigin(from old: URL, to new: URL) {
        let next = EpisodeSkipSettings.rescope(keys, from: old, to: new)
        guard next != keys else { return }
        keys = next
        save()
        revision += 1
        onChange?()
    }

    public func arrange(_ sites: [Site], origin: URL) -> [Site] {
        guard !keys.isEmpty else { return [] }
        let rank = Dictionary(keys.enumerated().map { ($1, $0) }, uniquingKeysWith: min)
        let ranks = sites.map { rank[Self.key($0, origin: origin)] ?? Int.max }
        return sites.indices
            .filter { ranks[$0] != Int.max }
            .sorted { ranks[$0] < ranks[$1] }
            .map { sites[$0] }
    }

    private func save() {
        defaults.set(keys, forKey: "sourceFavorites.v1")
    }
}
