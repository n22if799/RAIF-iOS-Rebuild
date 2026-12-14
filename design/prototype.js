/* RAIF PLUS — interactive prototype.
   Demonstrates navigation, the quiet full-screen player, source failover,
   audio/subtitle menus and PiP. No network access, no build step. */

const $ = (sel, root = document) => root.querySelector(sel);
const $$ = (sel, root = document) => [...root.querySelectorAll(sel)];

const SOURCES = [
  { id: "cinemeta", name: "Cinemeta · مباشر", quality: "4K HDR", ping: "320 ms", state: "ok" },
  { id: "torrentio", name: "Torrentio · P2P", quality: "1080p", ping: "1.2 ث", state: "warn" },
  { id: "web", name: "Stremio Web", quality: "720p", ping: "640 ms", state: "ok" },
  { id: "iptv", name: "IPTV Nexus · مباشر", quality: "1080i", ping: "980 ms", state: "ok" },
];

const SUBTITLES = [
  "لم يكن هناك شيء اسمه الصدفة.",
  "كل ضوء يترك ظله في مكان ما.",
  "سنعود قبل أن يبرد الرمل.",
  "أغلق الباب… ولا تنتظرني.",
];

const state = {
  title: "",
  art: "art-1",
  playing: false,
  source: 0,
  time: 0,
  duration: 6720,
  seekable: true,
  pip: false,
  sub: 0,
  tick: null,
  subTimer: null,
  idleTimer: null,
  failTimer: null,
  countdown: null,
  rate: 4,
};

/* ── home ───────────────────────────────────────────────────────────── */

$("#playHero").addEventListener("click", () => openPlayer($("#heroCard").dataset));
$("#infoHero").addEventListener("click", () => openDetail($("#heroCard").dataset));

$$(".card").forEach((card) => {
  card.addEventListener("click", () => openDetail(card.dataset));
});

$("#closeDetail").addEventListener("click", closeDetail);
$("#detailPlay").addEventListener("click", () => {
  const data = $("#detail").dataset;
  closeDetail();
  openPlayer(data);
});

/* ── detail ─────────────────────────────────────────────────────────── */

function openDetail(data) {
  const detail = $("#detail");
  detail.dataset.title = data.title || "";
  detail.dataset.art = data.art || "art-1";
  detail.dataset.year = data.year || "";
  detail.dataset.desc = data.desc || "";
  detail.dataset.genre = data.genre || "";

  $("#detailArt").className = `detail__art ${detail.dataset.art}`;
  $("#detailTitle").textContent = detail.dataset.title;
  $("#detailDesc").textContent = detail.dataset.desc;
  $("#detailMeta").innerHTML = [
    detail.dataset.year,
    detail.dataset.genre,
    "4K HDR",
    "1س 52د",
  ]
    .filter(Boolean)
    .map((v) => `<span>${v}</span>`)
    .join('<span class="dot"></span>');

  detail.classList.add("is-open");
  document.body.classList.add("is-locked");
}

function closeDetail() {
  $("#detail").classList.remove("is-open");
  if ($("#player").hidden) document.body.classList.remove("is-locked");
}

/* ── player ─────────────────────────────────────────────────────────── */

const player = $("#player");
const sheet = $("#sheet");

function openPlayer(data) {
  state.title = data.title || "بلا عنوان";
  state.art = data.art || "art-1";
  state.source = 0;
  state.time = 0;
  state.duration = 6720;
  state.pip = false;

  $("#stageArt").className = `player__art ${state.art}`;
  $("#playerTitle").textContent = state.title;
  $("#pipArt").className = `pip__art ${state.art}`;

  player.hidden = false;
  document.body.classList.add("is-locked");
  closeSheet();
  hideOverlays();
  startPlayback();
  revealControls();
  showToast("الاتصال بالمصدر: Cinemeta · 4K HDR", "bolt");
}

function startPlayback() {
  state.playing = true;
  renderPlayer();
  clearInterval(state.tick);
  state.tick = setInterval(() => {
    if (!state.playing) return;
    state.time = Math.min(state.duration, state.time + state.rate);
    renderPlayer();
    if (state.time >= state.duration) pausePlayback();
  }, 250);
  startSubtitles();
}

function pausePlayback() {
  state.playing = false;
  renderPlayer();
  clearInterval(state.subTimer);
  $("#playerSubs").classList.remove("is-on");
}

function togglePlay() {
  state.playing ? pausePlayback() : startPlayback();
}

function startSubtitles() {
  clearInterval(state.subTimer);
  const line = $("#playerSubs");
  const paint = () => {
    line.textContent = SUBTITLES[state.sub % SUBTITLES.length];
    state.sub += 1;
    line.classList.add("is-on");
    setTimeout(() => line.classList.remove("is-on"), 3300);
  };
  setTimeout(paint, 900);
  state.subTimer = setInterval(paint, 5200);
}

function renderPlayer() {
  const ratio = state.time / state.duration;
  $("#tlFill").style.width = `${ratio * 100}%`;
  $("#tlThumb").style.left = `${ratio * 100}%`;
  $("#hairFill").style.width = `${ratio * 100}%`;
  $("#pipBar").style.width = `${ratio * 100}%`;
  $("#tlNow").textContent = fmt(state.time);
  $("#tlEnd").textContent = fmt(state.duration);
  $("#playIcon").innerHTML = state.playing
    ? '<use href="#i-pause"/>'
    : '<use href="#i-play"/>';
  const src = SOURCES[state.source];
  $("#sourceLine").innerHTML = `<b>${src.name}</b> · ${src.quality} · ${src.ping}`;
}

function fmt(seconds) {
  const s = Math.max(0, Math.floor(seconds));
  const h = Math.floor(s / 3600);
  const m = Math.floor((s % 3600) / 60);
  const sec = String(s % 60).padStart(2, "0");
  return h > 0 ? `${h}:${String(m).padStart(2, "0")}:${sec}` : `${m}:${sec}`;
}

$("#playToggle").addEventListener("click", togglePlay);
$("#skipBack").addEventListener("click", () => seek(state.time - 10));
$("#skipFwd").addEventListener("click", () => seek(state.time + 10));
$("#closePlayer").addEventListener("click", closePlayer);

function seek(t) {
  state.time = Math.min(state.duration, Math.max(0, t));
  renderPlayer();
}

$("#timeline").addEventListener("click", (event) => {
  const rect = event.currentTarget.getBoundingClientRect();
  const ratio = (event.clientX - rect.left) / rect.width;
  seek(ratio * state.duration);
});

/* quiet controls: appear on touch, fade after 2.8s */

function revealControls() {
  player.classList.remove("is-idle");
  clearTimeout(state.idleTimer);
  state.idleTimer = setTimeout(() => {
    if (state.playing && !sheet.classList.contains("is-open") && player.hidden === false) {
      player.classList.add("is-idle");
    }
  }, 2800);
}

player.addEventListener("pointermove", revealControls);
player.addEventListener("pointerdown", revealControls);

/* ── options sheet ───────────────────────────────────────────────────── */

$("#openSheet").addEventListener("click", openSheet);
$("#closeSheet").addEventListener("click", closeSheet);

function openSheet() {
  sheet.classList.add("is-open");
  player.classList.remove("is-idle");
  clearTimeout(state.idleTimer);
  paintTab("sources");
}

function closeSheet() {
  sheet.classList.remove("is-open");
  revealControls();
}

$$(".tab").forEach((tab) => {
  tab.addEventListener("click", () => {
    $$(".tab").forEach((t) => t.classList.remove("is-active"));
    tab.classList.add("is-active");
    paintTab(tab.dataset.tab);
  });
});

const TABS = {
  sources: () => {
    const rows = SOURCES.map((src, i) => {
      const selected = i === state.source;
      const badge =
        src.state === "warn"
          ? '<span class="pill pill--warn">غير مستقر</span>'
          : `<span class="pill pill--ok">${src.ping}</span>`;
      return `<button class="opt ${selected ? "is-selected" : ""}" data-source="${i}">
        <span class="opt__main">
          <span class="opt__title">${src.name}</span>
          <span class="opt__hint">${src.quality} · ${src.state === "warn" ? "قد ينتهي وقت الاتصال" : "متاح"}</span>
        </span>
        ${badge}
        <svg class="ic ic--check"><use href="#i-check"/></svg>
      </button>`;
    }).join("");

    return `<div class="sheet__note">
        المصادر مرتّبة حسب النجاح الأخير وزمن أول إطار. عند فشل مصدر ينتقل المشغّل تلقائيًا إلى التالي مع الحفاظ على موضع المشاهدة.
      </div>${rows}
      <button class="btn btn--quiet" id="simulateFail" style="width:100%;margin-top:14px;justify-content:center">
        محاكاة فشل المصدر الحالي
      </button>`;
  },
  audio: () => {
    const tracks = [
      ["العربية · 5.1 AAC", "المسار الافتراضي", true],
      ["الإنجليزية · Stereo", "2.0 · 128 kbps", false],
      ["العربية · وصف صوتي", "للمحتوى المرئي", false],
    ];
    return tracks
      .map(
        ([name, hint, on]) => `<button class="opt ${on ? "is-selected" : ""}" data-audio>
          <span class="opt__main"><span class="opt__title">${name}</span>
          <span class="opt__hint">${hint}</span></span>
          <svg class="ic ic--check"><use href="#i-check"/></svg>
        </button>`
      )
      .join("");
  },
  subs: () => {
    const tracks = [
      ["العربية · كاملة", "مضمّنة · 148 سطرًا", true],
      ["العربية · SDH", "مضمّنة", false],
      ["الإنجليزية", "OpenSubtitles v3", false],
      ["إيقاف", "بدون ترجمة", false],
    ];
    return (
      tracks
        .map(
          ([name, hint, on]) => `<button class="opt ${on ? "is-selected" : ""}" data-subs>
            <span class="opt__main"><span class="opt__title">${name}</span>
            <span class="opt__hint">${hint}</span></span>
            <svg class="ic ic--check"><use href="#i-check"/></svg>
          </button>`
        )
        .join("") +
      `<div class="sheet__note">الحجم والموضع والخط تُضبط من إعدادات الترجمة، وتُطبَّق على كل المشغّل دون مغادرة الفيلم.</div>`
    );
  },
  speed: () => {
    const rates = [
      ["0.75×", 3],
      ["1×", 4],
      ["1.25×", 5],
      ["1.5×", 6],
    ];
    return rates
      .map(
        ([label, rate], i) => `<button class="opt ${i === 1 ? "is-selected" : ""}" data-rate="${rate}">
          <span class="opt__main"><span class="opt__title">${label}</span>
          <span class="opt__hint">سرعة التشغيل</span></span>
          <svg class="ic ic--check"><use href="#i-check"/></svg>
        </button>`
      )
      .join("");
  },
};

function paintTab(name) {
  const body = $("#sheetBody");
  body.innerHTML = (TABS[name] || TABS.sources)();

  $$(".opt", body).forEach((opt) => {
    opt.addEventListener("click", () => {
      if (opt.dataset.source !== undefined) {
        selectSource(Number(opt.dataset.source));
        return;
      }
      $$(".opt", body).forEach((o) => o.classList.remove("is-selected"));
      opt.classList.add("is-selected");
      if (opt.dataset.rate) state.rate = Number(opt.dataset.rate) || 4;
    });
  });

  const fail = $("#simulateFail", body);
  if (fail) fail.addEventListener("click", () => failCurrentSource("انتهت مهلة الاتصال بعد 8 ثوانٍ"));
}

function selectSource(index) {
  state.source = index;
  closeSheet();
  const src = SOURCES[index];
  showBuffering(`جارٍ الاتصال بـ ${src.name}`, "تجهيز المسار وقراءة الترويسة الأولى…");
  renderPlayer();

  clearTimeout(state.failTimer);
  state.failTimer = setTimeout(() => {
    if (src.state === "warn") {
      failCurrentSource("تعذّر تجهيز التورنت: لا يوجد نظراء متاحون");
      return;
    }
    hideOverlays();
    startPlayback();
    showToast(`يعمل الآن على ${src.name} · ${src.quality}`, "check");
  }, 1100);
}

/* ── failure and automatic fallback ──────────────────────────────────── */

function failCurrentSource(reason) {
  closeSheet();
  pausePlayback();
  clearTimeout(state.failTimer);
  clearInterval(state.countdown);
  hideOverlays();

  const nextIndex = nextHealthySource();
  const next = SOURCES[nextIndex];

  const overlay = $("#failOverlay");
  $("#failReason").textContent = reason;
  $("#failNext").innerHTML = `المصدر التالي: <b>${next.name} · ${next.quality}</b>`;
  overlay.hidden = false;

  let remaining = 3;
  $("#failText").textContent = `جارٍ الانتقال تلقائيًا خلال ${remaining}…`;

  state.countdown = setInterval(() => {
    remaining -= 1;
    if (overlay.hidden) return clearInterval(state.countdown);
    $("#failText").textContent = remaining > 0
      ? `جارٍ الانتقال تلقائيًا خلال ${remaining}…`
      : "جارٍ التبديل…";
    if (remaining <= 0) {
      clearInterval(state.countdown);
      switchTo(nextIndex);
    }
  }, 1000);
}

function nextHealthySource() {
  for (let step = 1; step <= SOURCES.length; step += 1) {
    const i = (state.source + step) % SOURCES.length;
    if (SOURCES[i].state !== "warn") return i;
  }
  return 0;
}

function switchTo(index) {
  hideOverlays();
  state.source = index;
  const src = SOURCES[index];
  renderPlayer();
  showBuffering(`جارٍ الاتصال بـ ${src.name}`, "استئناف من موضع المشاهدة نفسه…");
  setTimeout(() => {
    hideOverlays();
    startPlayback();
    showToast(`تم الانتقال إلى ${src.name} · ${src.quality}`, "check");
  }, 1200);
}

$("#failNow").addEventListener("click", () => {
  clearInterval(state.countdown);
  switchTo(nextHealthySource());
});
$("#failPick").addEventListener("click", () => {
  clearInterval(state.countdown);
  hideOverlays();
  openSheet();
});

function hideOverlays() {
  $("#failOverlay").hidden = true;
  $("#bufferOverlay").hidden = true;
}

function showBuffering(title, hint) {
  hideOverlays();
  $("#bufferTitle").textContent = title;
  $("#bufferHint").textContent = hint;
  $("#bufferOverlay").hidden = false;
}

/* ── PiP ─────────────────────────────────────────────────────────────── */

$("#pipBtn").addEventListener("click", (event) => {
  event.stopPropagation();
  state.pip = true;
  player.hidden = true;
  document.body.classList.remove("is-locked");
  $("#pip").hidden = false;
  $("#pipTag").textContent = SOURCES[state.source].quality;
  showToast("وضع الصورة داخل الصورة", "pip");
});

$("#pip").addEventListener("click", () => {
  $("#pip").hidden = true;
  state.pip = false;
  if (player.hidden) {
    closePlayer();
    return;
  }
  player.hidden = false;
  document.body.classList.add("is-locked");
  revealControls();
});

/* ── chrome ─────────────────────────────────────────────────────────── */

function closePlayer() {
  pausePlayback();
  clearInterval(state.tick);
  clearInterval(state.countdown);
  clearTimeout(state.failTimer);
  hideOverlays();
  closeSheet();
  player.hidden = true;
  $("#pip").hidden = true;
  state.pip = false;
  document.body.classList.remove("is-locked");
  showToast("أُضيف موضع المشاهدة إلى «متابعة»", "clock");
}

let toastTimer = null;
function showToast(message, icon = "check") {
  const toast = $("#toast");
  $("#toastText").textContent = message;
  $("#toastIcon").innerHTML = `<use href="#i-${icon}"/>`;
  toast.classList.add("is-on");
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => toast.classList.remove("is-on"), 2600);
}

document.addEventListener("keydown", (event) => {
  if (event.key === "Escape") {
    if (sheet.classList.contains("is-open")) closeSheet();
    else if ($("#detail").classList.contains("is-open")) closeDetail();
    else if (!player.hidden) closePlayer();
  }
  if (event.code === "Space" && !player.hidden) {
    event.preventDefault();
    togglePlay();
  }
  if (event.key === "ArrowRight" && !player.hidden) seek(state.time + 10);
  if (event.key === "ArrowLeft" && !player.hidden) seek(state.time - 10);
});

renderPlayer();
