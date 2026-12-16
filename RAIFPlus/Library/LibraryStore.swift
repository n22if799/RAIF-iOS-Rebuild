import Foundation
import Observation

struct WatchEntry: Codable, Identifiable, Hashable {
    var id: String
    var title: Title
    var position: Double
    var duration: Double
    var updatedAt: Date

    var progress: Double {
        guard duration > 1 else { return 0 }
        return min(1, max(0, position / duration))
    }

    var remainingLabel: String {
        guard duration > 1 else { return "غير معروف" }
        let left = max(0, duration - position)
        return "بقي \(left.raifTimecode)"
    }
}

/// Watchlist and resume positions, persisted together.
@Observable
final class LibraryStore {
    private(set) var watchlist: [Title] = []
    private(set) var history: [WatchEntry] = []

    private let listKey = "raif.plus.watchlist.v1"
    private let historyKey = "raif.plus.history.v1"

    init() {
        if let data = UserDefaults.standard.data(forKey: listKey),
           let decoded = try? JSONDecoder().decode([Title].self, from: data) {
            watchlist = decoded
        }
        if let data = UserDefaults.standard.data(forKey: historyKey),
           let decoded = try? JSONDecoder().decode([WatchEntry].self, from: data) {
            history = decoded.sorted { $0.updatedAt > $1.updatedAt }
        }
    }

    // MARK: Watchlist

    func contains(_ title: Title) -> Bool {
        watchlist.contains { $0.id == title.id }
    }

    func toggle(_ title: Title) {
        if let index = watchlist.firstIndex(where: { $0.id == title.id }) {
            watchlist.remove(at: index)
        } else {
            watchlist.insert(title, at: 0)
        }
        persistList()
    }

    func removeFromList(_ title: Title) {
        watchlist.removeAll { $0.id == title.id }
        persistList()
    }

    // MARK: Resume

    func entry(for title: Title) -> WatchEntry? {
        history.first { $0.id == title.id }
    }

    /// Where playback should start: the saved position if it is worth resuming.
    func resumePosition(for title: Title) -> Double {
        guard let entry = entry(for: title), entry.position > 30 else { return 0 }
        if entry.duration > 1, entry.position > entry.duration - 30 { return 0 }
        return entry.position
    }

    func record(title: Title, position: Double, duration: Double) {
        guard position > 5 else { return }
        let entry = WatchEntry(
            id: title.id,
            title: title,
            position: position,
            duration: duration,
            updatedAt: Date()
        )
        if let index = history.firstIndex(where: { $0.id == title.id }) {
            history[index] = entry
        } else {
            history.insert(entry, at: 0)
        }
        history.sort { $0.updatedAt > $1.updatedAt }
        if history.count > 40 { history = Array(history.prefix(40)) }
        persistHistory()
    }

    func removeHistory(_ title: Title) {
        history.removeAll { $0.id == title.id }
        persistHistory()
    }

    var continueWatching: [Title] {
        history
            .filter { $0.progress > 0.01 && $0.progress < 0.97 }
            .map(\.title)
    }

    func clearHistory() {
        history = []
        persistHistory()
    }

    func clearAll() {
        watchlist = []
        history = []
        persistList()
        persistHistory()
    }

    // MARK: Storage

    private func persistList() {
        guard let data = try? JSONEncoder().encode(watchlist) else { return }
        UserDefaults.standard.set(data, forKey: listKey)
    }

    private func persistHistory() {
        guard let data = try? JSONEncoder().encode(history) else { return }
        UserDefaults.standard.set(data, forKey: historyKey)
    }
}
