import Foundation
import Testing
@testable import TVCore

private func favoriteSource(_ origin: String, key: String) throws -> Site {
    let data = Data(#"{"sites":[{"key":"\#(key)","name":"\#(key)","type":1,"api":"https://api.example/\#(key)"}]}"#.utf8)
    return try Subscription.parse(data, origin: URL(string: origin)!).sites[0]
}

@Test @MainActor func sourceFavoritesPersistInAddedOrderAndCanBeRemoved() throws {
    let suite = "source-favorites." + UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let origin = URL(string: "https://one.example/list.json")!
    let first = try favoriteSource(origin.absoluteString, key: "first")
    let second = try favoriteSource(origin.absoluteString, key: "second")
    let favorites = SourceFavorites(defaults: defaults)
    var changes = 0
    favorites.onChange = { changes += 1 }
    favorites.toggle(first, origin: origin)
    favorites.toggle(second, origin: origin)
    #expect(favorites.arrange([second, first], origin: origin).map(\.sourceKey) == ["first", "second"])
    #expect(SourceFavorites(defaults: defaults).savedKeys == favorites.savedKeys)
    #expect(changes == 2)

    favorites.toggle(first, origin: origin)
    #expect(!favorites.contains(first, origin: origin))
    #expect(favorites.arrange([first, second], origin: origin).map(\.sourceKey) == ["second"])
}

@Test @MainActor func sourceFavoritesFollowChangedSubscriptionAddressAndAdoptSync() throws {
    let suite = "source-favorites." + UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let old = URL(string: "https://old.example/list.json")!
    let new = URL(string: "https://new.example/list.json")!
    let site = try favoriteSource(old.absoluteString, key: "source")
    let favorites = SourceFavorites(defaults: defaults)
    favorites.toggle(site, origin: old)
    favorites.moveOrigin(from: old, to: new)
    #expect(favorites.contains(site, origin: new))
    #expect(!favorites.contains(site, origin: old))

    var changes = 0
    favorites.onChange = { changes += 1 }
    favorites.adopt(["one", "two"])
    #expect(favorites.savedKeys == ["one", "two"])
    #expect(changes == 0)
}
