import SwiftUI

struct SettingsView: View {
    @Environment(AddonStore.self) private var addons
    @Environment(CatalogStore.self) private var catalogs
    @Environment(LibraryStore.self) private var library
    @Environment(\.dismiss) private var dismiss

    @State private var newURL = ""
    @State private var installError: String?
    @State private var isInstalling = false
    @State private var health: [String: AddonHealth] = [:]
    @State private var isCheckingAll = false
    @AppStorage("raif.autoplay") private var autoplay = true
    @AppStorage("raif.preferHDR") private var preferHDR = true
    @AppStorage("raif.autoFailover") private var autoFailover = true
    @AppStorage("raif.hideControls") private var hideControls = true
    @AppStorage("raif.engine") private var engine = "av"
    @AppStorage("raif.aspect") private var aspect = "fit"
    @AppStorage("raif.torrentEnabled") private var torrentEnabled = true
    @AppStorage("raif.prebufferSeconds") private var prebufferSeconds = 8.0
    @AppStorage("raif.subtitleSize") private var subtitleSize = 1.0
    @AppStorage("raif.subtitleLanguage") private var subtitleLanguage = "off"
    @AppStorage("raif.subtitleColor") private var subtitleColor = "أبيض"

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.ink.ignoresSafeArea()
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 22) {
                        installedSection
                        addSection
                        playbackSection
                        subtitleSection
                        dataSection
                        aboutSection
                    }
                    .padding(.horizontal, Theme.screenPad)
                    .padding(.vertical, 18)
                }
            }
            .navigationTitle("الإعدادات")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("إغلاق") { dismiss() }
                        .foregroundStyle(Theme.accent)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Task { await refreshAll() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .disabled(catalogs.isReloading || isCheckingAll)
                    .foregroundStyle(Theme.dim)
                }
            }
            .toolbarBackground(Theme.ink, for: .navigationBar)
            .preferredColorScheme(.dark)
        }
        .environment(\.layoutDirection, .rightToLeft)
        .task { await addons.seedIfNeeded() }
    }

    // MARK: Installed repositories

    private var installedSection: some View {
        section("المستودعات المثبّتة", trailing: "\(addons.addons.count)") {
            healthBar

            if addons.addons.isEmpty {
                emptyState
            } else {
                ForEach(addons.addons) { addon in
                    addonRow(addon: addon, isEnabled: addon.isEnabled)
                }
            }
        }
    }

    private var healthBar: some View {
        HStack(spacing: 10) {
            Button {
                Task { await checkAll() }
            } label: {
                HStack(spacing: 6) {
                    if isCheckingAll {
                        ProgressView().tint(Theme.ink).scaleEffect(0.7)
                    } else {
                        Image(systemName: "waveform.path.ecg")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    Text(isCheckingAll ? "جارٍ الفحص…" : "فحص الكل")
                        .font(.system(size: 12, weight: .semibold))
                }
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(Capsule().fill(Theme.text))
            }
            .buttonStyle(.plain)
            .disabled(isCheckingAll || addons.addons.isEmpty)

            if let summary = healthSummary {
                Text(summary)
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.dim)
            }

            Spacer(minLength: 0)
        }
    }

    private var healthSummary: String? {
        let values = addons.addons.compactMap { health[$0.id] }
        guard !values.isEmpty else { return nil }
        let ok = values.filter { $0.state == .ok }.count
        let failed = values.filter { $0.state == .failed }.count
        return "\(ok) سليم · \(failed) فاشل"
    }

    private func addonRow(addon: InstalledAddon, isEnabled: Bool) -> some View {
        let enabledBinding = Binding(
            get: { addon.isEnabled },
            set: { value in
                addons.setEnabled(addon.id, value)
                Task { await catalogs.reload(using: addons) }
            }
        )

        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(addon.name)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.text)
                    Text(addon.badge)
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.dim2)
                    Text(detectedLine(for: addon))
                        .font(.system(size: 10.5))
                        .foregroundStyle(Theme.dim2.opacity(0.9))
                    if let summary = addon.summary {
                        Text(summary)
                            .font(.system(size: 11.5))
                            .lineSpacing(3)
                            .foregroundStyle(Theme.dim)
                            .lineLimit(2)
                    }
                }

                Spacer(minLength: 8)

                Toggle("", isOn: enabledBinding)
                    .labelsHidden()
                    .tint(Theme.accent)
            }

            HStack(spacing: 8) {
                Text(addon.manifestURL)
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.dim2)
                    .lineLimit(1)
                    .truncationMode(.middle)

                Spacer(minLength: 0)

                if let state = health[addon.id] {
                    Text(state.label)
                        .font(.system(size: 10))
                        .foregroundStyle(state.state == .failed ? Theme.err : Theme.ok)
                        .lineLimit(1)
                }

                Button {
                    Task { await check(addon.id) }
                } label: {
                    Image(systemName: "waveform.path.ecg")
                        .font(.system(size: 12))
                        .foregroundStyle(health[addon.id]?.state == .failed ? Theme.err : Theme.dim)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("فحص المستودع")

                Button {
                    Task { await addons.reload(addon.id) }
                } label: {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.dim)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("تحديث المستودع")

                Button(role: .destructive) {
                    addons.remove(addon.id)
                    Task { await catalogs.reload(using: addons) }
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.err)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("حذف المستودع")
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 14).fill(Theme.surface))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.line, lineWidth: 1))
    }

    /// What the manifest declared, so the user can see detection results.
    private func detectedLine(for addon: InstalledAddon) -> String {
        var parts: [String] = []
        if !addon.catalogs.isEmpty { parts.append("\(addon.catalogs.count) كتالوج") }
        if !addon.types.isEmpty { parts.append(addon.types.prefix(3).joined(separator: "/")) }
        if let version = addon.version { parts.append("v\(version)") }
        return parts.isEmpty ? "لم يُكتشف أي مورد" : parts.joined(separator: " · ")
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Text("لا يوجد مستودع مثبّت بعد")
                .font(.system(size: 13))
                .foregroundStyle(Theme.text)
            Text("الصق رابط manifest لمستودع Stremio بالأسفل، أو استخدم الرابط الافتراضي.")
                .font(.system(size: 11.5))
                .foregroundStyle(Theme.dim2)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(18)
        .background(RoundedRectangle(cornerRadius: 14).fill(Theme.surface))
    }

    // MARK: Add

    private var addSection: some View {
        section("إضافة مستودع") {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    TextField("https://…/manifest.json", text: $newURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        .font(.system(size: 13, design: .monospaced))
                        .foregroundStyle(Theme.text)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 11)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Theme.surface2))
                        .environment(\.layoutDirection, .leftToRight)

                    Button {
                        Task { await install() }
                    } label: {
                        Group {
                            if isInstalling {
                                ProgressView().tint(Theme.ink)
                            } else {
                                Text("إضافة")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(Theme.ink)
                            }
                        }
                        .frame(width: 66, height: 42)
                        .background(Capsule().fill(Theme.text))
                    }
                    .buttonStyle(.plain)
                    .disabled(isInstalling || newURL.trimmingCharacters(in: .whitespaces).isEmpty)
                }

                if let installError {
                    Text(installError)
                        .font(.system(size: 11.5))
                        .foregroundStyle(Theme.err)
                } else if let lastError = addons.lastError, addons.addons.isEmpty {
                    Text(lastError)
                        .font(.system(size: 11.5))
                        .foregroundStyle(Theme.warn)
                }

                Text("يُقرأ manifest المستودع ويُحفظ محليًا. المستودعات المعطّلة لا تُستعلم ولا تظهر في الرئيسية.")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.dim2)
                    .lineSpacing(3)
            }
        }
    }

    private func install() async {
        isInstalling = true
        installError = nil
        do {
            try await addons.install(url: newURL)
            newURL = ""
            await catalogs.reload(using: addons)
        } catch {
            installError = error.localizedDescription
        }
        isInstalling = false
    }

    // MARK: Playback

    private var playbackSection: some View {
        section("التشغيل") {
            VStack(spacing: 0) {
                toggleRow("التشغيل التلقائي", subtitle: "يبدأ الفيديو فور فتح المشغّل", isOn: $autoplay)
                divider
                toggleRow("تفضيل HDR", subtitle: "عند توفّر مصدر بدقة 4K", isOn: $preferHDR)
                divider
                toggleRow("التبديل التلقائي للمصدر", subtitle: "ينتقل للمصدر التالي عند الفشل", isOn: $autoFailover)
                divider
                toggleRow("إخفاء أدوات المشغّل", subtitle: "تختفي بعد 2.8 ثانية", isOn: $hideControls)
                divider
                pickerRow("المحرك", selection: $engine, options: [("AVPlayer", "av"), ("تلقائي", "auto")])
                divider
                pickerRow("امتلاء الشاشة", selection: $aspect, options: [("ملاءمة", "fit"), ("تعبئة", "fill"), ("تمدّد", "stretch")])
                divider
                toggleRow("تشغيل التورنت", subtitle: "P2P مباشر عبر الأقران — قد يستغرق أول ثانية أطول", isOn: $torrentEnabled)
                divider
                VStack(alignment: .leading, spacing: 6) {
                    Text("حد التنزيل المسبق")
                        .font(.system(size: 13.5))
                        .foregroundStyle(Theme.text)
                    Text("عدد الثواني التي يجمعها المحرك قبل بدء التشغيل")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.dim2)
                    Slider(value: $prebufferSeconds, in: 2...30, step: 1)
                        .tint(Theme.accent)
                    Text("\(Int(prebufferSeconds)) ثانية")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Theme.dim)
                }
                .padding(.vertical, 12)
            }
            .padding(.horizontal, 14)
            .background(RoundedRectangle(cornerRadius: 14).fill(Theme.surface))
        }
    }

    private func pickerRow(_ label: String, selection: Binding<String>, options: [(String, String)]) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 13.5))
                .foregroundStyle(Theme.text)
            Spacer()
            HStack(spacing: 6) {
                ForEach(options, id: \.1) { title, value in
                    Button {
                        selection.wrappedValue = value
                    } label: {
                        Text(title)
                            .font(.system(size: 11.5, weight: selection.wrappedValue == value ? .semibold : .regular))
                            .foregroundStyle(selection.wrappedValue == value ? Theme.ink : Theme.text)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(
                                Capsule().fill(selection.wrappedValue == value ? Theme.text : Color.white.opacity(0.07))
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.vertical, 12)
    }

    private func toggleRow(_ title: String, subtitle: String, isOn: Binding<Bool>) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 13.5)).foregroundStyle(Theme.text)
                Text(subtitle).font(.system(size: 11)).foregroundStyle(Theme.dim2)
            }
            Spacer()
            Toggle("", isOn: isOn).labelsHidden().tint(Theme.accent)
        }
        .padding(.vertical, 12)
    }

    private var divider: some View {
        Rectangle().fill(Color.white.opacity(0.05)).frame(height: 1)
    }

    // MARK: Subtitles

    private var subtitleSection: some View {
        section("الترجمة") {
            VStack(spacing: 0) {
                HStack {
                    Text("اللغة")
                        .font(.system(size: 13.5))
                        .foregroundStyle(Theme.text)
                    Spacer()
                    Picker("", selection: $subtitleLanguage) {
                        Text("إيقاف").tag("off")
                        Text("العربية").tag("ar")
                        Text("الإنجليزية").tag("en")
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 190)
                }
                .padding(.vertical, 12)

                divider

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("حجم الترجمة")
                            .font(.system(size: 13.5))
                            .foregroundStyle(Theme.text)
                        Spacer()
                        Text(String(format: "%.1f×", subtitleSize))
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(Theme.dim)
                    }
                    Slider(value: $subtitleSize, in: 0.8...1.8, step: 0.1)
                        .tint(Theme.accent)
                }
                .padding(.vertical, 12)

                divider

                HStack {
                    Text("اللون")
                        .font(.system(size: 13.5))
                        .foregroundStyle(Theme.text)
                    Spacer()
                    Picker("", selection: $subtitleColor) {
                        Text("أبيض").tag("أبيض")
                        Text("أصفر").tag("أصفر")
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 150)
                }
                .padding(.vertical, 12)

                divider

                VStack(alignment: .leading, spacing: 4) {
                    Text("مستودعات الترجمة المفعّلة")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.dim)
                    Text(addons.addons.filter { $0.resources.contains("subtitles") }.map(\.name).joined(separator: "، "))
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.text)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 12)
            }
            .padding(.horizontal, 14)
            .background(RoundedRectangle(cornerRadius: 14).fill(Theme.surface))
        }
    }

    // MARK: About

    private var dataSection: some View {
        section("البيانات") {
            VStack(spacing: 0) {
                infoRow("قائمتي", "\(library.watchlist.count) عنوان")
                divider
                infoRow("سجل المشاهدة", "\(library.history.count) عنوان")
                divider
                Button(role: .destructive) {
                    library.clearAll()
                } label: {
                    HStack {
                        Text("مسح قائمتي وسجل المشاهدة")
                            .font(.system(size: 13))
                        Spacer()
                        Image(systemName: "trash")
                            .font(.system(size: 12))
                    }
                    .foregroundStyle(Theme.err)
                    .padding(.vertical, 13)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 14)
            .background(RoundedRectangle(cornerRadius: 14).fill(Theme.surface))
        }
    }

    private func infoRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).font(.system(size: 13)).foregroundStyle(Theme.text)
            Spacer()
            Text(value).font(.system(size: 12)).foregroundStyle(Theme.dim)
        }
        .padding(.vertical, 13)
    }

    private var aboutSection: some View {
        section("حول") {
            VStack(alignment: .leading, spacing: 10) {
                infoLine("الإصدار", Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—")
                infoLine("المعرّف", Bundle.main.bundleIdentifier ?? "—")
                infoLine("المستودعات المفعّلة", "\(addons.enabled.count)")
                Text("RAIF PLUS — مشغّل سينمائي. المحتوى والمصادر تأتي من المستودعات التي تضيفها أنت.")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.dim2)
                    .lineSpacing(3)
                    .padding(.top, 2)
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 14).fill(Theme.surface))
        }
    }

    private func infoLine(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).font(.system(size: 12)).foregroundStyle(Theme.dim)
            Spacer()
            Text(value)
                .font(.system(size: 12))
                .foregroundStyle(Theme.text)
                .lineLimit(1)
                .truncationMode(.middle)
        }
    }

    // MARK: Pieces

    private func section<Content: View>(
        _ title: String,
        trailing: String? = nil,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .kerning(0.4)
                    .foregroundStyle(Theme.dim)
                Spacer()
                if let trailing {
                    Text(trailing)
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.dim2)
                }
            }
            content()
        }
    }

    private func refreshAll() async {
        await addons.seedIfNeeded()
        for addon in addons.addons {
            await addons.reload(addon.id)
        }
        await catalogs.reload(using: addons)
        await checkAll()
    }

    private func check(_ id: String) async {
        health[id] = AddonHealth(state: .checking, latency: nil, detail: "")
        health[id] = await addons.diagnose(id)
    }

    private func checkAll() async {
        isCheckingAll = true
        for addon in addons.addons {
            health[addon.id] = AddonHealth(state: .checking, latency: nil, detail: "")
        }
        for addon in addons.addons {
            health[addon.id] = await addons.diagnose(addon.id)
        }
        isCheckingAll = false
    }
}
