import SwiftUI

struct DetailSheet: View {
    let title: Title
    let onPlay: (Title, [StreamSource], Int) -> Void
    var onPlayEpisode: ((Title, VideoItem, [StreamSource], Int) -> Void)? = nil

    @Environment(AddonStore.self) private var addons
    @Environment(LibraryStore.self) private var library
    @State private var loader = StreamLoader()
    @State private var detail: MetaDetail?
    @State private var isLoadingDetail = false
    @State private var selectedEpisode: VideoItem?
    @State private var episodeSources: [StreamSource] = []
    @State private var isLoadingEpisode = false

    private var isRemote: Bool { title.remote != nil }
    private var seasons: [SeasonGroup] { detail?.seasons ?? [] }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                header
                VStack(alignment: .leading, spacing: 16) {
                    Text(title.name)
                        .font(Theme.display(30))
                        .foregroundStyle(Theme.text)

                    metaRow

                    Text(detail?.description ?? title.synopsis)
                        .font(.system(size: 14))
                        .lineSpacing(7)
                        .foregroundStyle(Theme.text.opacity(0.75))

                    if let cast = detail?.cast, !cast.isEmpty {
                        Text("بطولة: \(cast.prefix(4).joined(separator: "، "))")
                            .font(.system(size: 12))
                            .foregroundStyle(Theme.dim)
                    }

                    actionRow

                    if !seasons.isEmpty {
                        episodesSection
                    }

                    sourcesSection
                }
                .padding(.horizontal, Theme.screenPad)
                .padding(.bottom, 40)
                .padding(.top, 4)
            }
        }
        .background(Theme.surface)
        .task {
            guard let remote = title.remote else { return }
            isLoadingDetail = true
            if let addon = addons.addon(forRemote: remote.addonID) {
                detail = try? await AddonClient().meta(addon: addon, type: remote.type, id: remote.metaID)
            }
            isLoadingDetail = false
            if seasons.isEmpty {
                await loader.load(title: title, store: addons)
            }
        }
    }

    // MARK: Episodes

    private var episodesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("الحلقات")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.text)
                Spacer()
                if isLoadingEpisode {
                    ProgressView().tint(Theme.dim).scaleEffect(0.75)
                } else if !episodeSources.isEmpty {
                    Text("\(episodeSources.count) مصدر")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.dim2)
                }
            }

            EpisodePicker(title: title, seasons: seasons) { episode in
                resolveEpisode(episode)
            }

            if let selectedEpisode, !episodeSources.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("مصادر \(selectedEpisode.label)")
                        .font(.system(size: 11.5))
                        .foregroundStyle(Theme.dim)

                    ForEach(episodeSources) { source in
                        Button {
                            guard source.healthy else { return }
                            let playable = episodeSources.filter(\.healthy)
                            let start = playable.firstIndex(where: { $0.id == source.id }) ?? 0
                            if let onPlayEpisode {
                                onPlayEpisode(title, selectedEpisode, playable, start)
                            } else {
                                onPlay(title, playable, start)
                            }
                        } label: {
                            sourceRow(
                                title: "\(source.name) · \(source.quality)",
                                subtitle: source.note ?? source.ping,
                                playable: source.healthy
                            )
                        }
                        .buttonStyle(.plain)
                        .disabled(!source.healthy)
                    }
                }
                .padding(.top, 6)
            }
        }
    }

    private func resolveEpisode(_ episode: VideoItem) {
        guard let remote = title.remote else { return }
        selectedEpisode = episode
        episodeSources = []
        isLoadingEpisode = true
        let videoID = remote.videoID(season: episode.season, episode: episode.episode)

        Task {
            await loader.load(title: title, store: addons, videoID: videoID)
            episodeSources = loader.sections.flatMap(\.sources)
            isLoadingEpisode = false
        }
    }

    // MARK: Header

    private var header: some View {
        ZStack(alignment: .bottom) {
            Group {
                if isRemote {
                    PosterImage(title: title)
                } else {
                    ArtworkView(palette: title.palette)
                }
            }
            .frame(height: 250)
            .clipped()

            LinearGradient(
                colors: [Theme.surface.opacity(0), Theme.surface],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 120)
        }
    }

    private var metaRow: some View {
        HStack(spacing: 8) {
            if let info = detail?.releaseInfo ?? (title.year.isEmpty ? nil : title.year) {
                Text(info)
            }
            if let runtime = detail?.runtime, !runtime.isEmpty {
                Circle().fill(Theme.dim2).frame(width: 3, height: 3)
                Text(runtime)
            }
            if let rating = detail?.imdbRating, !rating.isEmpty {
                Circle().fill(Theme.dim2).frame(width: 3, height: 3)
                Text("★ \(rating)")
            }
            if let genre = detail?.allGenres.first ?? (title.genre.isEmpty ? nil : title.genre) {
                Circle().fill(Theme.dim2).frame(width: 3, height: 3)
                Text(genre)
            }
        }
        .font(.system(size: 13))
        .foregroundStyle(Theme.dim)
    }

    // MARK: Actions

    private var actionRow: some View {
        HStack(spacing: 10) {
            Button {
                playBest()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "play.fill").font(.system(size: 14, weight: .semibold))
                    Text(library.entry(for: title).map { _ in "متابعة" } ?? "تشغيل الآن")
                        .font(.system(size: 15, weight: .semibold))
                }
                .foregroundStyle(Theme.ink)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 15)
                .background(Capsule().fill(Theme.text))
            }
            .buttonStyle(.plain)

            Button {
                library.toggle(title)
            } label: {
                Image(systemName: library.contains(title) ? "checkmark" : "plus")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Theme.text)
                    .frame(width: 52, height: 50)
                    .background(Circle().fill(Color.white.opacity(0.08)))
                    .overlay(Circle().stroke(Theme.lineStrong, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(library.contains(title) ? "إزالة من قائمتي" : "أضف إلى قائمتي")
        }
        .padding(.top, 4)
    }

    /// Plays the first healthy source; the sample titles use the local list.
    private func playBest() {
        if !isRemote {
            onPlay(title, SampleContent.streams, 0)
            return
        }
        let playable = loader.sections.flatMap { $0.sources.filter(\.healthy) }
        guard !playable.isEmpty else { return }
        onPlay(title, playable, 0)
    }

    // MARK: Sources

    private var sourcesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("المصادر")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.text)
                Spacer()
                if loader.isLoading {
                    ProgressView().tint(Theme.dim).scaleEffect(0.8)
                } else {
                    Text("\(loader.sections.flatMap(\.sources).count) نتيجة")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.dim2)
                }
            }

            if !isRemote {
                localSources
            } else if loader.sections.isEmpty && !loader.isLoading {
                Text("لا يوجد مستودع بث مفعّل لهذا العنوان. فعّل Torrentio أو IPTV Nexus من الإعدادات.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.dim2)
                    .lineSpacing(3)
            } else {
                ForEach(loader.sections) { section in
                    if let error = section.error {
                        Text("\(section.addonName): \(error)")
                            .font(.system(size: 11))
                            .foregroundStyle(Theme.warn)
                    } else {
                        ForEach(section.sources) { source in
                            streamRow(source: source, section: section)
                        }
                    }
                }
            }
        }
        .padding(.top, 6)
    }

    private var localSources: some View {
        VStack(spacing: 8) {
            ForEach(Array(SampleContent.streams.enumerated()), id: \.element.id) { index, source in
                Button {
                    onPlay(title, SampleContent.streams, index)
                } label: {
                    sourceRow(title: source.name, subtitle: "\(source.quality) · \(source.ping)", playable: true)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func streamRow(source: StreamSource, section: StreamSection) -> some View {
        Button {
            guard source.healthy else { return }
            let playable = section.sources.filter(\.healthy)
            let start = playable.firstIndex(where: { $0.id == source.id }) ?? 0
            onPlay(title, playable, start)
        } label: {
            sourceRow(
                title: "\(section.addonName) · \(source.quality)",
                subtitle: source.note ?? source.ping,
                playable: source.healthy
            )
        }
        .buttonStyle(.plain)
        .disabled(!source.healthy)
    }

    private func sourceRow(title: String, subtitle: String, playable: Bool) -> some View {
        HStack(spacing: 12) {
            Image(systemName: playable ? "play.circle.fill" : "exclamationmark.triangle")
                .font(.system(size: 18))
                .foregroundStyle(playable ? Theme.accent : Theme.warn)

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(playable ? Theme.text : Theme.dim)
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.dim2)
                    .lineLimit(2)
            }

            Spacer(minLength: 0)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12).fill(Theme.surface2))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.line, lineWidth: 1))
    }
}
