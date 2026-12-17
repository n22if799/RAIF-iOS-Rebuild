import Foundation

/// The manifest URLs shipped with the app. Duplicates were removed by URL and,
/// at install time, by manifest id, so two links to the same add-on collapse.
///
/// Links the user pasted as `…/configure` pages, plugin libraries
/// (`eclipsia`, `nuvio-plugin-library`, the Euthopiar plugin repos) and the
/// stremio-addons.net listing are not manifests: they cannot be installed as
/// add-ons, so they are not here.
enum AddonCatalog {
    /// Bumped when the bundled list changes, so existing installs pick up new
    /// entries without losing anything the user added themselves.
    static let seedVersion = 2

    static let seedManifestURLs: [String] = [
        // Metadata and subtitles
        "https://v3-cinemeta.strem.io/manifest.json",
        "https://catalog.nuvio.tv/manifest.json",
        "https://opensubtitles-v3.strem.io/manifest.json",
        "https://popcorn-notes.lsoares.workers.dev/langs=hin,eng,spa,ben&skip=characters,recap&soundtrack=on&ads=on&similar=on/manifest.json",

        // Stream providers
        "https://torrentio.strem.fun/sort=seeders",
        "https://torrentsdb.com/manifest.json",
        "https://torrentclaw.com/api/stremio/manifest.json",
        "https://aiostreams.elfhosted.com/stremio/manifest.json",
        "https://stremy.eu/manifest.json",
        "https://st.111477.xyz/manifest.json",
        "https://muvibox.znzcloud.my.id/manifest.json",
        "https://addon.notorrent2.workers.dev/manifest.json",
        "https://muft-stremio-addon.vercel.app/manifest.json",
        "https://archive-addon.onrender.com/manifest.json",
        "https://uss.ezerche.com/manifest.json",

        // Configured provider links
        "https://hdhub.thevolecitor.qzz.io/eyJ0b3Jib3giOiJ1bnNldCIsInF1YWxpdGllcyI6IjIxNjBwLDEwODBwLDcyMHAiLCJzb3J0IjoiZGVzYyJ9/manifest.json",
        "https://hdhub.thevolecitor.qzz.io/eyJ0b3Jib3giOiJ1bnNldCIsInF1YWxpdGllcyI6IjIxNjBwLDEwODBwIiwic29ydCI6ImRlc2MiLCJjYXRhbG9ncyI6ImZlYXR1cmVkLHBvcHVsYXIifQ/manifest.json",
        "https://pengu.uk/%7B%22auth_token%22%3A%22ptMdZ7Ixrw_bnTH4Qlu2FLO0Hm-n-DiMW2RiGq7tHRY%22%7D/manifest.json",
        "https://pengu.uk/%7B%22auth_token%22%3A%22x3up3eO7El_E79gDO2fNvBN1LIz-jrKCwnrEhW2coJg%22%7D/manifest.json",
        "https://cncverse.dpdns.org/u/p_qb9urbx0tan6/manifest.json",
        "https://cncverse.dpdns.org/u/p_0w1h8kl2m1r1eu/manifest.json",
        "https://cncverse.dpdns.org/u/p_tgpy1mqawrepzi/manifest.json",
        "https://hd.plavio.site/manifest.json",
        "https://hd.plavio.site/u/AYd1_iajMqX2xyPbesU1XA/manifest.json",
        "https://mc.masoko.net/%7B%22multi%22%3A%22on%22%2C%22en%22%3A%22on%22%2C%22hi%22%3A%22on%22%2C%22mediaFlowProxyUrl%22%3A%22%22%2C%22mediaFlowProxyPassword%22%3A%22%22%7D/manifest.json",
        "https://yastream.tamthai.de/eyJjYXRhbG9ncyI6WyJraXNza2gubW92aWUuS29yZWFuIiwia2lzc2toLnNlcmllcy5Lb3JlYW4iLCJraXNza2gubW92aWUuVVMiLCJraXNza2guc2VyaWVzLlVTIiwia2lzc2toLm1vdmllLkphcGFuZXNlIiwib25ldG91Y2h0di5zZXJpZXMuS29yZWFuIiwia2lzc2toLnNlcmllcy5TZWFyY2giLCJraXNza2gubW92aWUuU2VhcmNoIiwib25ldG91Y2h0di5zZXJpZXMuU2VhcmNoIiwiaWRyYW1hLnNlcmllcy5pRHJhbWEiLCJpZHJhbWEuc2VyaWVzLlNlYXJjaCJdLCJjYXRhbG9nIjpbImtpc3NraCIsIm9uZXRvdWNodHYiXSwic3RyZWFtIjpbImtpc3NraCIsIm9uZXRvdWNodHYiLCJta3ZkcmFtYSJdLCJuc2Z3IjpmYWxzZSwiaW5mbyI6ZmFsc2UsInBvc3RlciI6InJwZGIiLCJtZnBVcmwiOiIiLCJ0YktleSI6IiIsIm1mcFBhc3MiOiIifQ==/manifest.json",
        "https://meteorfortheweebs.midnightignite.me/eyJjYWNoZWRPbmx5IjpmYWxzZSwic2tpcFJlbGVhc2VGaWx0ZXIiOnRydWUsInJlbW92ZVRyYXNoIjpmYWxzZSwicmVtb3ZlU2FtcGxlcyI6ZmFsc2UsImFsbG93QWR1bHQiOnRydWUsImV4Y2x1ZGUzRCI6ZmFsc2UsImVuYWJsZVNlYURleCI6ZmFsc2UsInNob3dZb3VyTWVkaWEiOmZhbHNlLCJ5b3VyTWVkaWFMZWdhY3lNb2RlIjpmYWxzZSwibWluU2VlZGVycyI6MCwibWF4UmVzdWx0cyI6MCwibWF4UGVyUmVzb2x1dGlvbiI6MCwicmVzb2x1dGlvbnMiOlsiNGsiLCIxMDgwcCJdLCJleGNsdWRlZFJlc29sdXRpb25zIjpbIjQ4MHAiLCI3MjBwIl0sInByZWZlcnJlZExhbmdzIjpbImVuIiwibXVsdGkiXSwibGFuZ3VhZ2VzIjpbXSwiZXhjbHVkZWRMYW5ncyI6W10sInJlc3VsdEZvcm1hdCI6WyJ0aXRsZSIsInF1YWxpdHkiLCJzaXplIiwiYXVkaW8iLCJzdWJsYW5nIiwic2VlZGVycyIsImF1ZGlvbGFuZyIsInJlbGVhc2UiXSwibGFuZ3VhZ2VGb3JtYXQiOiJjb2RlcyIsInNvcnRPcmRlciI6WyJzZWVkZXJzIiwicXVhbGl0eSIsInJlc29sdXRpb24iLCJzY29yZSIsImhkciIsInNpemUiLCJsYW5ndWFnZSIsImNhY2hlZCIsInlvdXJtZWRpYSIsInNlYWRleCIsInBhY2siLCJjb2RlYyJdLCJhbGxvd1AyUCI6dHJ1ZSwiZXhjbHVkZWRTb3VyY2VzIjpbXX0/manifest.json",

        // Live TV and sport
        "https://dearbulut.github.io/iptv/stremio/manifest.json",
        "https://nuviosports.xyz/eyJ0ZWFtcyI6IkxpdmVycG9vbCwgTWFuY2hlc3RlciBDaXR5LCBBcnNlbmFsLCBDaGVsc2VhLCBNYW5jaGVzdGVyIFVuaXRlZCIsInRpbWV6b25lIjoiQWZyaWNhL1R1bmlzIiwibGFuZ3VhZ2VzIjoiRW5nbGlzaCwgQXJhYmljLCBGcmVuY2gsIFNwYW5pc2gsIEdlcm1hbiIsInNwb3J0cyI6ImZvb3RiYWxsLGJhc2tldGJhbGwsbW90b3JzcG9ydCxnb2xmLHRlbm5pcyxkYXJ0cyxvdGhlciJ9/manifest.json",
        "https://hyper.stravo.site/local/manifest.json",
        "https://fayatv.stravo.site/d/manifest.json",
        "https://hoofoot.stravo.site/d/manifest.json"
    ]
}
