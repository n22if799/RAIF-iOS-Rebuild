import SwiftUI

/// Season and episode picker for series. Each row resolves its own streams,
/// because a series' streams are per video, not per title.
struct EpisodePicker: View {
    let title: Title
    let seasons: [SeasonGroup]
    let onPlay: (VideoItem) -> Void

    @Environment(AddonStore.self) private var addons
    @State private var selectedSeason: Int
    @State private var playingEpisode: String?
    @State private var watcher = EpisodeWatcher()

    init(title: Title, seasons: [SeasonGroup], onPlay: @escaping (VideoItem) -> Void) {
        self.title = title
        self.seasons = seasons
        self.onPlay = onPlay
        let first = seasons.first { !$0.episodes.isEmpty }?.number ?? 1
        _selectedSeason = State(initialValue: first)
    }

    private var current: SeasonGroup? {
        seasons.first { $0.number == selectedSeason } ?? seasons.first
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if seasons.count > 1 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(seasons) { season in
                            Button {
                                selectedSeason = season.number
                            } label: {
                                Text(season.label)
                                    .font(.system(size: 12.5, weight: season.number == selectedSeason ? .semibold : .regular))
                                    .foregroundStyle(season.number == selectedSeason ? Theme.ink : Theme.text)
                                    .padding(.horizontal, 13)
                                    .padding(.vertical, 8)
                                    .background(
                                        Capsule().fill(season.number == selectedSeason ? Theme.text : Color.white.opacity(0.07))
                                    )
                                    .overlay(Capsule().stroke(Theme.line, lineWidth: season.number == selectedSeason ? 0 : 1))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 1)
                }
                .environment(\.layoutDirection, .rightToLeft)
            }

            VStack(spacing: 8) {
                ForEach(current?.episodes ?? []) { episode in
                    episodeRow(episode)
                }
            }
        }
        .task(id: selectedSeason) {
            guard let group = current else { return }
            await watcher.resolve(group: group, title: title, store: addons)
        }
    }

    private func episodeRow(_ episode: VideoItem) -> some View {
        let state = watcher.state(for: episode.id)
        return Button {
            playingEpisode = episode.id
            onPlay(episode)
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 600_000_000)
                playingEpisode = nil
            }
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8).fill(Theme.surface2)
                    if let thumb = episode.thumbnail, let url = URL(string: thumb) {
                        AsyncImage(url: url) { phase in
                            if let image = phase.image {
                                image.resizable().scaledToFill()
                            }
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                    if playingEpisode == episode.id {
                        RoundedRectangle(cornerRadius: 8).fill(.black.opacity(0.55))
                        ProgressView().tint(.white).scaleEffect(0.8)
                    }
                }
                .frame(width: 88, height: 50)

                VStack(alignment: .leading, spacing: 3) {
                    Text(episode.title ?? episode.label)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(Theme.text)
                        .lineLimit(1)
                    Text(episode.episodeLine)
                        .font(.system(size: 10.5))
                        .foregroundStyle(Theme.dim2)
                        .lineLimit(1)
                }

                Spacer(minLength: 0)

                switch state {
                case .checking:
                    ProgressView().tint(Theme.dim).scaleEffect(0.7)
                case .available(let count):
                    Text("\(count)")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(Theme.ok)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Theme.ok.opacity(0.12)))
                default:
                    Text("—")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.dim2)
                }
            }
            .padding(8)
            .background(RoundedRectangle(cornerRadius: 12).fill(Theme.surface))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.line, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .disabled(isUnavailable(state) || playingEpisode != nil)
    }

    private func isUnavailable(_ state: EpisodeWatcher.State?) -> Bool {
        if case .available(let count) = state { return count == 0 }
        return false
    }
}

/// Resolves, per episode, whether the enabled stream add-ons have a source.
@Observable
final class EpisodeWatcher {
    enum State: Equatable {
        case checking
        case available(Int)
        case none
    }

    private(set) var states: [String: State] = [:]
    private let client = AddonClient()

    func state(for id: String) -> State? { states[id] }

    func resolve(group: SeasonGroup, title: Title, store: AddonStore) async {
        guard let remote = title.remote else { return }
        let targets = store.streamAddons
        guard !targets.isEmpty else { return }

        for episode in group.episodes {
            states[episode.id] = .checking
        }

        await withTaskGroup(of: (String, Int).self) { groupTask in
            for episode in group.episodes {
                let videoID = remote.videoID(season: episode.season, episode: episode.episode)
                let type = remote.type
                groupTask.addTask { [client] in
                    var count = 0
                    for addon in targets {
                        let items = (try? await client.streams(addon: addon, type: type, id: videoID)) ?? []
                        count += items.filter(\.isPlayable).count
                    }
                    return (episode.id, count)
                }
            }
            for await (id, count) in groupTask {
                states[id] = count > 0 ? .available(count) : .none
            }
        }
    }
}