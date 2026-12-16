import AVFoundation
import SwiftUI

struct PlayerOptions: View {
    enum Tab: String, CaseIterable, Identifiable {
        case sources, audio, subtitles, speed

        var id: String { rawValue }

        var label: String {
            switch self {
            case .sources: return "المصادر"
            case .audio: return "الصوت"
            case .subtitles: return "الترجمة"
            case .speed: return "السرعة"
            }
        }
    }

    let model: PlayerModel
    let title: Title

    @State private var tab: Tab
    @Environment(AddonStore.self) private var addons
    @Environment(\.dismiss) private var dismiss
    @AppStorage("raif.subtitleLanguage") private var language = "off"
    @AppStorage("raif.subtitleSize") private var subtitleSize = 1.0
    @AppStorage("raif.subtitleColor") private var subtitleColor = "أبيض"

    init(model: PlayerModel, title: Title, initialTab: Tab = .sources) {
        self.model = model
        self.title = title
        _tab = State(initialValue: initialTab)
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            tabs
            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    switch tab {
                    case .sources: sourcesList
                    case .audio: audioList
                    case .subtitles: subtitlesList
                    case .speed: speedList
                    }
                }
                .padding(.horizontal, Theme.screenPad)
                .padding(.bottom, 28)
            }
        }
        .background(Theme.surface)
    }

    private var header: some View {
        HStack {
            Text("خيارات المشغّل")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Theme.text)
            Spacer()
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.dim)
                    .frame(width: 30, height: 30)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("إغلاق")
        }
        .padding(.horizontal, Theme.screenPad)
        .padding(.top, 8)
        .padding(.bottom, 10)
    }

    private var tabs: some View {
        HStack(spacing: 6) {
            ForEach(Tab.allCases) { item in
                Button {
                    tab = item
                } label: {
                    Text(item.label)
                        .font(.system(size: 12.5))
                        .foregroundStyle(tab == item ? Theme.text : Theme.dim)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(
                            Capsule()
                                .fill(tab == item ? Color.white.opacity(0.1) : Color.clear)
                        )
                        .overlay(
                            Capsule()
                                .stroke(tab == item ? Theme.lineStrong : Theme.line, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Theme.screenPad)
        .padding(.bottom, 12)
    }

    // MARK: - Sources

    private var sourcesList: some View {
        VStack(spacing: 0) {
            note("المصادر مرتّبة حسب النجاح الأخير وزمن أول إطار. عند فشل مصدر ينتقل المشغّل تلقائيًا إلى التالي مع الحفاظ على موضع المشاهدة.")

            ForEach(Array(model.sources.enumerated()), id: \.element.id) { index, source in
                row(
                    title: source.name,
                    hint: "\(source.quality) · \(source.ping)",
                    selected: index == model.sourceIndex,
                    badge: source.healthy ? nil : "غير مستقر"
                ) {
                    model.selectSource(index)
                    dismiss()
                }
            }
        }
    }

    // MARK: - Audio

    private var audioList: some View {
        VStack(spacing: 0) {
            if model.audioOptions.isEmpty {
                note("هذا المصدر يبثّ مسارًا صوتيًا واحدًا. تُعرض المسارات المتعددة تلقائيًا عندما يوفّرها المصدر.")
                row(title: "المسار الافتراضي", hint: "مضمّن", selected: true) {}
            } else {
                ForEach(Array(model.audioOptions.enumerated()), id: \.offset) { _, option in
                    row(
                        title: option.displayName.localizedTitle,
                        hint: option.locale?.identifier ?? "مضمّن",
                        selected: model.selectedAudio == option.displayName
                    ) {
                        model.selectAudio(option)
                    }
                }
            }
        }
    }

    // MARK: - Subtitles

    private var subtitlesList: some View {
        VStack(spacing: 0) {
            note("تُجلب الترجمة من مستودعات الترجمة المفعّلة (OpenSubtitles وغيرها) وتُعرض داخل المشغّل. التعديلات تُحفظ لكل الأفلام.")

            row(
                title: "العربية",
                hint: "من مستودع الترجمة",
                selected: language == "ar"
            ) {
                language = "ar"
                reloadSubtitles()
            }

            row(
                title: "الإنجليزية",
                hint: "من مستودع الترجمة",
                selected: language == "en"
            ) {
                language = "en"
                reloadSubtitles()
            }

            row(
                title: "إيقاف",
                hint: "بدون ترجمة",
                selected: language == "off"
            ) {
                language = "off"
                model.cues = []
                model.subtitleStatus = nil
            }

            if let status = model.subtitleStatus {
                Text(status)
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.dim2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 8)
            }

            if !model.cues.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("توقيت الترجمة")
                            .font(.system(size: 12.5))
                            .foregroundStyle(Theme.text)
                        Spacer()
                        Text(String(format: "%+.1f ث", model.subtitleOffset))
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(Theme.dim)
                    }

                    HStack(spacing: 8) {
                        Button("− 0.5") { model.shiftSubtitles(by: -0.5) }
                        Button("+ 0.5") { model.shiftSubtitles(by: 0.5) }
                        Spacer()
                        Button("تصفير") { model.subtitleOffset = 0 }
                    }
                    .font(.system(size: 12, weight: .medium))
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.accent)
                }
                .padding(.top, 12)
            }

            VStack(alignment: .leading, spacing: 10) {
                Text("حجم الترجمة")
                    .font(.system(size: 12.5))
                    .foregroundStyle(Theme.text)
                Slider(value: $subtitleSize, in: 0.8...1.8, step: 0.1)
                    .tint(Theme.accent)
            }
            .padding(.top, 14)

            row(
                title: "لون الترجمة",
                hint: subtitleColor,
                selected: true
            ) {
                subtitleColor = subtitleColor == "أبيض" ? "أصفر" : "أبيض"
            }
        }
    }

    private func reloadSubtitles() {
        guard language != "off" else { return }
        Task {
            await model.loadSubtitles(title: title, addons: addons.addons, language: language)
        }
    }

    // MARK: - Speed

    private var speedList: some View {
        VStack(spacing: 0) {
            ForEach([0.75, 1.0, 1.25, 1.5], id: \.self) { value in
                row(
                    title: speedLabel(value),
                    hint: "سرعة التشغيل",
                    selected: abs(Double(model.playbackRate) - value) < 0.01
                ) {
                    model.setRate(Float(value))
                }
            }
        }
    }

    private func speedLabel(_ value: Double) -> String {
        value == 1.0 ? "1×" : "\(value.formatted(.number.precision(.fractionLength(0...2))))×"
    }

    // MARK: - Pieces

    private func row(
        title: String,
        hint: String,
        selected: Bool,
        badge: String? = nil,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.system(size: 13.5))
                        .foregroundStyle(Theme.text)
                    Text(hint)
                        .font(.system(size: 11.5))
                        .foregroundStyle(Theme.dim2)
                }

                Spacer(minLength: 0)

                if let badge {
                    Text(badge)
                        .font(.system(size: 10.5))
                        .foregroundStyle(Theme.warn)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Theme.warn.opacity(0.12)))
                }

                Image(systemName: "checkmark")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                    .opacity(selected ? 1 : 0)
            }
            .padding(.vertical, 13)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color.white.opacity(0.05)).frame(height: 1)
        }
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11.5))
            .lineSpacing(4)
            .foregroundStyle(Theme.dim)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(13)
            .background(RoundedRectangle(cornerRadius: 12).fill(Theme.accent.opacity(0.06)))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.line, lineWidth: 1))
            .padding(.vertical, 6)
    }
}

private extension String {
    /// AVFoundation exposes `displayName` in the device language; empty means "use the codec/locale".
    var localizedTitle: String { isEmpty ? "مسار مضمّن" : self }
}
