import SwiftUI

struct PlayerView: View {
    let title: Title

    @State private var model: PlayerModel
    @State private var chromeVisible = true
    @State private var showOptions = false
    @State private var optionsTab: PlayerOptions.Tab = .sources
    @State private var toast: String?
    @State private var hideTask: Task<Void, Never>?
    @State private var toastTask: Task<Void, Never>?

    @Environment(AddonStore.self) private var addons
    @Environment(LibraryStore.self) private var library
    @AppStorage("raif.subtitleLanguage") private var subtitleLanguage = "off"
    @AppStorage("raif.subtitleSize") private var subtitleSize = 1.0
    @AppStorage("raif.subtitleColor") private var subtitleColor = "أبيض"
    @Environment(\.dismiss) private var dismiss

    init(title: Title, sources: [StreamSource] = SampleContent.streams, startAt index: Int = 0, resumeAt position: Double = 0) {
        self.title = title
        _model = State(initialValue: PlayerModel(sources: sources, startAt: index, resumeAt: position))
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            PlayerSurface(model: model)
                .ignoresSafeArea()

            Color.clear
                .contentShape(Rectangle())
                .ignoresSafeArea()
                .onTapGesture { toggleChrome() }

            subtitleOverlay

            chrome

            if case .loading = model.phase {
                loadingOverlay(headline: "جارٍ الاتصال بالمصدر…", detail: torrentDetail)
            }

            if case .switching(let name) = model.phase {
                loadingOverlay(headline: "جارٍ الاتصال بـ \(name)", detail: "استئناف من موضع المشاهدة نفسه…")
            }

            if case .failed(let reason) = model.phase {
                failureOverlay(reason: reason)
            }

            toastLayer
        }
        .animation(.easeInOut(duration: 0.22), value: model.phase)
        .statusBarHidden(true)
        .onAppear {
            model.start()
            reveal()
            if subtitleLanguage != "off" {
                let language = subtitleLanguage
                Task { await model.loadSubtitles(title: title, addons: addons.addons, language: language) }
            }
        }
        .onDisappear {
            hideTask?.cancel()
            toastTask?.cancel()
            library.record(title: title, position: model.time, duration: model.duration)
            model.player.pause()
        }
        .sheet(isPresented: $showOptions, onDismiss: { reveal() }) {
            PlayerOptions(model: model, title: title, initialTab: optionsTab)
                .presentationDetents([.height(470), .large])
                .presentationDragIndicator(.visible)
                .presentationCornerRadius(24)
                .presentationBackground(Theme.surface)
        }
    }

    // MARK: - Chrome

    @ViewBuilder
    private var subtitleOverlay: some View {
        if let cue = model.currentCue {
            VStack {
                Spacer()
                Text(cue)
                    .font(.system(size: 19 * subtitleSize, weight: .medium))
                    .foregroundStyle(subtitleColor == "أصفر" ? Color.yellow : Color.white)
                    .multilineTextAlignment(.center)
                    .lineSpacing(4)
                    .padding(.horizontal, 24)
                    .shadow(color: .black.opacity(0.95), radius: 10, y: 2)
                    .padding(.bottom, 120)
            }
            .allowsHitTesting(false)
            .transition(.opacity)
        }
    }

    private var chrome: some View {
        VStack(spacing: 0) {
            topBar
            Spacer(minLength: 0)
            centreControls
            Spacer(minLength: 0)
            bottomBar
        }
        .opacity(chromeVisible ? 1 : 0)
        .allowsHitTesting(chromeVisible)
        .animation(.easeInOut(duration: 0.28), value: chromeVisible)
    }

    private var topBar: some View {
        HStack(alignment: .center, spacing: 10) {
            Button {
                library.record(title: title, position: model.time, duration: model.duration)
                dismiss()
            } label: {
                Image(systemName: "chevron.right")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Theme.text)
                    .frame(width: 42, height: 42)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("رجوع")

            VStack(alignment: .leading, spacing: 3) {
                Text(title.name)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)

                HStack(spacing: 6) {
                    Circle()
                        .fill(model.currentSource.healthy ? Theme.ok : Theme.warn)
                        .frame(width: 6, height: 6)
                    Text("\(model.currentSource.name) · \(model.currentSource.quality) · \(model.currentSource.ping)")
                        .font(.system(size: 11.5))
                        .foregroundStyle(Theme.dim)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(
            LinearGradient(colors: [.black.opacity(0.78), .clear], startPoint: .top, endPoint: .bottom)
        )
    }

    private var centreControls: some View {
        HStack(spacing: 34) {
            skipButton("-10") { model.skip(-10) }
                .accessibilityLabel("عشر ثوانٍ للخلف")

            Button {
                model.togglePlayback()
                reveal()
            } label: {
                Image(systemName: model.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 76, height: 76)
                    .background(Circle().fill(.black.opacity(0.42)))
                    .overlay(Circle().stroke(Color.white.opacity(0.22), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(model.isPlaying ? "إيقاف مؤقت" : "تشغيل")

            skipButton("+10") { model.skip(10) }
                .accessibilityLabel("عشر ثوانٍ للأمام")
        }
    }

    private func skipButton(_ label: String, action: @escaping () -> Void) -> some View {
        Button {
            action()
            reveal()
        } label: {
            ZStack {
                Image(systemName: label.hasPrefix("-") ? "gobackward" : "goforward")
                    .font(.system(size: 26, weight: .regular))
                Text(label)
                    .font(.system(size: 9, weight: .bold))
                    .offset(y: 1)
            }
            .foregroundStyle(Color.white.opacity(0.85))
            .frame(width: 48, height: 48)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
    }

    private var bottomBar: some View {
        VStack(spacing: 10) {
            PlayerTimeline(
                progress: model.progress,
                time: model.time,
                duration: model.duration
            ) { seconds in
                model.seek(to: seconds)
                reveal()
            }

            HStack(spacing: 0) {
                actionButton("slider.horizontal.3", "المصادر") {
                    optionsTab = .sources
                    showOptions = true
                }
                actionButton("captions.bubble", "الترجمة") {
                    optionsTab = .subtitles
                    showOptions = true
                }
                actionButton("waveform", "الصوت") {
                    optionsTab = .audio
                    showOptions = true
                }

                Spacer(minLength: 0)

                actionButton("pip", model.isPipActive ? "إيقاف PiP" : "صورة داخل صورة") {
                    togglePip()
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 10)
        .background(
            LinearGradient(colors: [.clear, .black.opacity(0.82)], startPoint: .top, endPoint: .bottom)
        )
    }

    private func actionButton(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button {
            action()
            reveal()
        } label: {
            HStack(spacing: 7) {
                Image(systemName: symbol).font(.system(size: 15, weight: .regular))
                Text(label).font(.system(size: 12))
            }
            .foregroundStyle(Color.white.opacity(0.8))
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    // MARK: - Overlays

    private func loadingOverlay(headline: String, detail: String) -> some View {
        VStack(spacing: 12) {
            ProgressView()
                .progressViewStyle(.circular)
                .tint(.white)
                .scaleEffect(1.15)
                .padding(.bottom, 2)
            Text(headline)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.text)
            Text(detail)
                .font(.system(size: 12))
                .foregroundStyle(Theme.dim)

            if model.currentSource.isTorrent, model.torrentProgress > 0 {
                ProgressView(value: model.torrentProgress)
                    .tint(Theme.accent)
                    .frame(width: 180)
                Text("\(Int(model.torrentProgress * 100))% من الملف")
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(Theme.dim2)
            }
        }
        .padding(.horizontal, 30)
        .padding(.vertical, 26)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(.black.opacity(0.62)))
        .transition(.opacity)
    }

    private var torrentDetail: String {
        model.currentSource.isTorrent && !model.torrentStatus.isEmpty
            ? model.torrentStatus
            : model.currentSource.name
    }

    private func failureOverlay(reason: String) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: "bolt.fill").font(.system(size: 10, weight: .bold))
                Text("فشل المصدر").font(.system(size: 11, weight: .semibold))
            }
            .foregroundStyle(Theme.err)
            .padding(.horizontal, 11)
            .padding(.vertical, 5)
            .background(Capsule().fill(Theme.err.opacity(0.12)))
            .overlay(Capsule().stroke(Theme.err.opacity(0.35), lineWidth: 1))

            Text("تعذّر تشغيل هذا المصدر")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Theme.text)
                .padding(.top, 14)

            Text(reason)
                .font(.system(size: 13))
                .foregroundStyle(Theme.dim)
                .multilineTextAlignment(.center)
                .padding(.top, 6)

            Text(model.countdown > 0 ? "جارٍ الانتقال تلقائيًا خلال \(model.countdown)…" : "جارٍ التبديل…")
                .font(.system(size: 13))
                .foregroundStyle(Theme.text.opacity(0.85))
                .padding(.top, 14)

            HStack(spacing: 4) {
                Text("المصدر التالي:")
                Text(model.nextSourceLabel)
                    .fontWeight(.semibold)
                    .foregroundStyle(Theme.text)
            }
            .font(.system(size: 12))
            .foregroundStyle(Theme.dim)
            .padding(.top, 14)

            HStack(spacing: 8) {
                Button {
                    model.switchToNextSource()
                } label: {
                    Text("انتقل الآن")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 11)
                        .background(Capsule().fill(Theme.text))
                }
                .buttonStyle(.plain)

                Button {
                    optionsTab = .sources
                    showOptions = true
                    model.dismissFailure()
                } label: {
                    Text("اختر مصدرًا")
                        .font(.system(size: 14))
                        .foregroundStyle(Theme.text)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 11)
                        .background(Capsule().fill(Color.white.opacity(0.08)))
                        .overlay(Capsule().stroke(Theme.lineStrong, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
            .padding(.top, 22)
        }
        .padding(.horizontal, 26)
        .padding(.vertical, 26)
        .frame(maxWidth: 340)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(.black.opacity(0.78)))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(Theme.line, lineWidth: 1))
        .transition(.opacity)
    }

    @ViewBuilder
    private var toastLayer: some View {
        if let toast {
            VStack {
                Spacer()
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.accent)
                    Text(toast).font(.system(size: 12.5))
                }
                .foregroundStyle(Theme.text)
                .padding(.horizontal, 16)
                .padding(.vertical, 11)
                .background(Capsule().fill(Theme.surface.opacity(0.92)))
                .overlay(Capsule().stroke(Theme.lineStrong, lineWidth: 1))
                .padding(.bottom, 96)
            }
            .transition(.opacity)
            .allowsHitTesting(false)
        }
    }

    // MARK: - Behaviour

    private func toggleChrome() {
        if chromeVisible {
            hideTask?.cancel()
            withAnimation(.easeInOut(duration: 0.22)) { chromeVisible = false }
        } else {
            reveal()
        }
    }

    private func reveal() {
        withAnimation(.easeInOut(duration: 0.22)) { chromeVisible = true }
        hideTask?.cancel()
        hideTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_800_000_000)
            guard !Task.isCancelled, !showOptions, model.isPlaying else { return }
            withAnimation(.easeInOut(duration: 0.3)) { chromeVisible = false }
        }
    }

    private func togglePip() {
        guard model.isPipSupported else {
            showToast("وضع صورة داخل صورة غير مدعوم على هذا الجهاز")
            return
        }
        model.togglePip()
        showToast(model.isPipActive ? "عودة من صورة داخل صورة" : "صورة داخل صورة")
    }

    private func showToast(_ message: String) {
        toastTask?.cancel()
        withAnimation(.easeInOut(duration: 0.2)) { toast = message }
        toastTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_400_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.3)) { toast = nil }
        }
    }
}

// MARK: - Timeline

private struct PlayerTimeline: View {
    let progress: Double
    let time: Double
    let duration: Double
    let onSeek: (Double) -> Void

    var body: some View {
        HStack(spacing: 12) {
            Text(time.raifTimecode)
                .frame(width: 52, alignment: .leading)

            GeometryReader { geo in
                let width = max(geo.size.width, 1)
                let filled = width * min(max(progress, 0), 1)

                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.2))
                        .frame(height: 3)
                    Capsule()
                        .fill(Theme.text)
                        .frame(width: filled, height: 3)
                    Circle()
                        .fill(.white)
                        .frame(width: 9, height: 9)
                        .offset(x: max(0, filled - 4.5))
                }
                .frame(height: 20)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            let ratio = min(max(value.location.x / width, 0), 1)
                            onSeek(ratio * max(duration, 1))
                        }
                )
            }
            .frame(height: 20)

            Text(duration.raifTimecode)
                .frame(width: 52, alignment: .trailing)
        }
        .font(.system(size: 11.5).monospacedDigit())
        .foregroundStyle(Color.white.opacity(0.66))
        .environment(\.layoutDirection, .leftToRight)
    }
}
