const viewer = document.querySelector("#viewer");
const viewerTitle = document.querySelector("#viewer-title");
const video = viewer.querySelector("video");
const filmRoute = viewer.querySelector(".film-route");
const sourceSelect = filmRoute.querySelector("select");
const fullPhoto = viewer.querySelector(".full-photo");
const photoControls = viewer.querySelector(".viewer-controls");
const photos = Array.from(document.querySelectorAll("[data-photo]"));
let activePhoto = 0;
const embed = viewer.querySelector(".film-embed");
const watchLink = viewer.querySelector(".film-watch");
let originalFilm;
let siteFilm;
let resumeAt = 0;
let resumePlaying = true;
let filmRequest = 0;
let chosenSource;
const biliPlayerURL = "https://player.bilibili.com/player.html?bvid=BV1KeCLz7EDp&autoplay=1&danmaku=0";

async function isMainlandVisitor() {
  const controller = new AbortController();
  const timeout = setTimeout(() => controller.abort(), 3000);
  try {
    const response = await fetch("https://api.country.is/", {
      credentials: "omit", referrerPolicy: "no-referrer", signal: controller.signal,
    });
    if (response.ok) {
      const {country} = await response.json();
      if (/^[A-Z]{2}$/.test(country)) return country === "CN";
    }
  } catch { /* The film can still open if the country service is unreachable. */ }
  finally { clearTimeout(timeout); }
  const zone = Intl.DateTimeFormat().resolvedOptions().timeZone;
  return ["Asia/Shanghai", "Asia/Urumqi", "Asia/Chongqing", "Asia/Harbin", "Asia/Kashgar"].includes(zone);
}

// Prepare real links before a click so the browser can open the player as a user gesture.
const mainlandReady = isMainlandVisitor().then(mainland => {
  if (mainland) {
    for (const link of document.querySelectorAll("[data-film]")) {
      link.href = biliPlayerURL;
      link.target = "_blank";
      link.rel = "noopener";
    }
  }
  return mainland;
});

function stopFilm() {
  embed.hidden = watchLink.hidden = video.hidden = true;
  if (embed.hasAttribute("src")) embed.removeAttribute("src");
  if (video.hasAttribute("src")) {
    video.pause();
    video.removeAttribute("src");
    video.load();
  }
}

function loadFilm(source, from = 0, play = true) {
  stopFilm();
  sourceSelect.value = source;
  const id = sourceSelect.selectedOptions[0].dataset.videoId;
  if (id) {
    const url = new URL("https://www.youtube-nocookie.com/embed/" + id);
    url.searchParams.set("playsinline", "1");
    url.searchParams.set("autoplay", play ? "1" : "0");
    if (from) url.searchParams.set("start", String(Math.floor(from)));
    watchLink.href = "https://www.youtube.com/watch?v=" + id;
    embed.title = viewerTitle.textContent;
    embed.hidden = watchLink.hidden = false;
    embed.src = url.href;
    return;
  }
  resumeAt = from;
  resumePlaying = play;
  video.hidden = false;
  video.src = source === "lite" ? video.dataset.lite : siteFilm;
  if (play) video.play().catch(() => { /* Keep the native play button available. */ });
}

sourceSelect.addEventListener("change", () => {
  chosenSource = sourceSelect.value;
  const playing = !video.hasAttribute("src") || !video.paused || Boolean(video.error);
  loadFilm(chosenSource, video.hidden ? 0 : video.currentTime, playing);
});
video.addEventListener("error", () => {
  if (!viewer.open || video.hidden) return;
  if (sourceSelect.value === "lite") loadFilm("origin", video.currentTime || resumeAt, resumePlaying);
  else if (siteFilm !== originalFilm) {
    siteFilm = originalFilm;
    loadFilm("origin", video.currentTime || resumeAt, resumePlaying);
  }
});
video.addEventListener("play", () => { resumePlaying = true; });
video.addEventListener("pause", () => { if (!video.error && video.paused) resumePlaying = false; });
video.addEventListener("loadedmetadata", () => {
  if (resumeAt) video.currentTime = resumeAt;
  resumeAt = 0;
});

function showPhoto(index) {
  activePhoto = (index + photos.length) % photos.length;
  const link = photos[activePhoto];
  fullPhoto.src = link.href;
  fullPhoto.alt = link.querySelector("img").alt;
  viewerTitle.textContent = link.querySelector("h3").textContent;
  viewer.querySelector(".counter").textContent = `${activePhoto + 1} / ${photos.length}`;
}

for (const link of document.querySelectorAll("[data-film], [data-site-film], [data-photo]")) {
  link.addEventListener("click", async event => {
    const current = ++filmRequest;
    if (link.target === "_blank" || event.ctrlKey || event.metaKey || event.shiftKey || event.altKey) return;
    if (!viewer.showModal) return;
    event.preventDefault();
    if (link.hasAttribute("data-film")) {
      const mainland = await mainlandReady;
      if (current !== filmRequest) return;
      if (mainland) {
        // A very early click can precede the lookup. Some browsers then deny a new tab.
        const tab = window.open("about:blank", "_blank");
        if (tab) {
          tab.opener = null;
          tab.location.replace(biliPlayerURL);
        } else {
          window.location.assign(biliPlayerURL);
        }
        return;
      }
    }
    const isFilm = !link.hasAttribute("data-photo");
    filmRoute.hidden = !isFilm;
    fullPhoto.hidden = photoControls.hidden = isFilm;
    if (isFilm) {
      viewerTitle.textContent = document.querySelector("#film-title").textContent;
      video.poster = document.querySelector(".film-poster img").src;
      originalFilm = video.dataset.hd;
      siteFilm = video.dataset.compact && video.canPlayType('video/mp4; codecs="av01.0.08M.08, mp4a.40.2"')
        ? video.dataset.compact : originalFilm;
      video.setAttribute("aria-label", viewerTitle.textContent);
    } else {
      showPhoto(photos.indexOf(link));
    }
    viewer.showModal();
    if (isFilm) loadFilm(link.hasAttribute("data-site-film") ? "lite" : chosenSource || "youtube");
  });
}
for (const button of photoControls.querySelectorAll("[data-step]")) {
  button.addEventListener("click", () => showPhoto(activePhoto + Number(button.dataset.step)));
}
viewer.addEventListener("keydown", event => {
  if (photoControls.hidden || !["ArrowLeft", "ArrowRight"].includes(event.key)) return;
  event.preventDefault();
  showPhoto(activePhoto + (event.key === "ArrowRight" ? 1 : -1));
});
viewer.querySelector(".close").addEventListener("click", () => viewer.close());
viewer.addEventListener("click", event => { if (event.target === viewer) viewer.close(); });
viewer.addEventListener("close", () => {
  ++filmRequest;
  stopFilm();
});
