import Foundation

enum SampleContent {
    static let featured = Title(
        id: "light-falling",
        name: "ضوء آيل للسقوط",
        year: "2026",
        genre: "دراما",
        duration: "1س 52د",
        synopsis: "مصوّر يعود إلى مدينة تخلّى عنها، فيجد أن كل ما صوّره قد تغيّر إلا الضوء. رحلة هادئة في الذاكرة، والاعتراف المتأخّر، والفقد الذي لا يُصوَّر إلا بالانتظار.",
        palette: .sunset
    )

    static let shelves: [Shelf] = [
        Shelf(
            id: "curated",
            title: "مختارات RAIF",
            subtitle: "تختارها الغرفة التحريرية كل خميس",
            titles: [
                Title(id: "horizon", name: "خط الأفق", year: "2025", genre: "غموض", duration: "1س 44د",
                      synopsis: "مهندسة صوت تسمع في تسجيل قديم ما لا ينبغي أن يكون هناك. كلما اقتربت من الحقيقة، ابتعد الصوت أكثر.",
                      palette: .fog),
                Title(id: "dry-city", name: "مدينة بلا مطر", year: "2026", genre: "دراما", duration: "2س 08د",
                      synopsis: "ثلاث عائلات تتقاسم بئرًا واحدًا في مدينة لا تعرف المطر. حكاية عن الماء، والكلمة، ومن يملك ذاكرة المكان.",
                      palette: .dune),
                Title(id: "harbor", name: "ليلة في مرسى", year: "2024", genre: "جريمة", duration: "1س 36د",
                      synopsis: "حارس مرفأ يسجّل كل ما يحدث. في الليلة الأخيرة، يقرر ألا يسجّل شيئًا.",
                      palette: .night),
                Title(id: "sand-ink", name: "الرمل والحبر", year: "2025", genre: "وثائقي", duration: "1س 18د",
                      synopsis: "خطّاطون في ثلاث مدن يكتبون ما لا يستطيعون قوله. وثائقي عن اليد التي تتذكّر قبل القلب.",
                      palette: .field),
                Title(id: "far-voice", name: "صوت بعيد", year: "2026", genre: "رومانسي", duration: "1س 47د",
                      synopsis: "رسائل صوتية لم تُرسل، تجد طريقها بعد عشر سنوات إلى من كتبها.",
                      palette: .dusk),
                Title(id: "white-room", name: "الغرفة البيضاء", year: "2023", genre: "خيال علمي", duration: "1س 29د",
                      synopsis: "مريض يخضع لتجربة ذاكرة. كل جلسة تنجح أكثر من اللازم.",
                      palette: .night)
            ]
        ),
        Shelf(
            id: "now",
            title: "يُعرض الآن",
            subtitle: "جديد هذا الأسبوع",
            titles: [
                Title(id: "day-edge", name: "حافة النهار", year: "2026", genre: "دراما", duration: "1س 55د",
                      synopsis: "عامل بناء يعود إلى قريته بعد عشرين عامًا ليجد أن البيت الذي بناه لم يُسكن قط.",
                      palette: .dune),
                Title(id: "summer", name: "ما تبقّى من الصيف", year: "2025", genre: "رومانسي", duration: "1س 41د",
                      synopsis: "صديقان يقرران إنهاء كل شيء في يوم واحد، ثم يغيّران رأيهما كل ساعة.",
                      palette: .sunset),
                Title(id: "tower", name: "برج المراقبة", year: "2026", genre: "إثارة", duration: "2س 02د",
                      synopsis: "مراقب جوي يفقد الاتصال بطائرة واحدة، ويقرر ألا يخبر أحدًا حتى يتأكد.",
                      palette: .fog),
                Title(id: "window", name: "نافذة على الحائط", year: "2024", genre: "دراما", duration: "1س 33د",
                      synopsis: "امرأة تراقب جيرانها من نافذة لا تطل على شيء.",
                      palette: .dusk),
                Title(id: "salt-road", name: "طريق الملح", year: "2025", genre: "مغامرة", duration: "1س 58د",
                      synopsis: "قافلة تعبر سبخة جافة بلا خريطة، وبلا سبب.",
                      palette: .field)
            ]
        ),
        Shelf(
            id: "shorts",
            title: "أفلام قصيرة",
            subtitle: "أقل من ثلاثين دقيقة",
            titles: [
                Title(id: "silence", name: "ثلاث دقائق صمت", year: "2026", genre: "قصة قصيرة", duration: "22د",
                      synopsis: "محطة راديو تُبثّ ليلًا لمستمع واحد فقط.",
                      palette: .fog),
                Title(id: "room-7", name: "غرفة ٧", year: "2025", genre: "غموض", duration: "14د",
                      synopsis: "مفتاح واحد، ثلاثة أبواب، ولا أحد يعترف بالغرفة.",
                      palette: .night),
                Title(id: "still-water", name: "ماء ثابت", year: "2026", genre: "تجريبي", duration: "9د",
                      synopsis: "لقطة واحدة، وقارورة، وظلّ لا يتحرك.",
                      palette: .sunset),
                Title(id: "last-call", name: "آخر مكالمة", year: "2024", genre: "دراما", duration: "17د",
                      synopsis: "مكالمة واحدة تُغيّر خطة العودة.",
                      palette: .dune)
            ]
        )
    ]

    /// Playback sources, in failover order. Public test streams keep the player
    /// functional without bundling media; the add-on registry in `config/` is the
    /// next integration step once provider URLs are wired.
    static let streams: [StreamSource] = [
        StreamSource(
            id: "apple-sample",
            name: "Apple Sample",
            quality: "1080p HLS",
            ping: "320 ms",
            url: URL(checked: "https://devstreaming-cdn.apple.com/videos/streaming/examples/bipbop_16x9/bipbop_16x9_variant.m3u8"),
            healthy: true
        ),
        StreamSource(
            id: "mux-sample",
            name: "Mux Test",
            quality: "720p HLS",
            ping: "640 ms",
            url: URL(checked: "https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8"),
            healthy: true
        ),
        StreamSource(
            id: "tears",
            name: "Unified Streaming",
            quality: "1080p HLS",
            ping: "980 ms",
            url: URL(checked: "https://demo.unified-streaming.com/k8s/features/stable/video/tears-of-steel/tears-of-steel.ism/.m3u8"),
            healthy: true
        )
    ]
}
