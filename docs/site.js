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
let regionLookup;

async function regionalPlatform() {
  // GitHub Pages is static. Look up only the country when someone opens the film.
  const controller = new AbortController();
  const timeout = setTimeout(() => controller.abort(), 3000);
  try {
    const response = await fetch("https://api.country.is/", {
      credentials: "omit", referrerPolicy: "no-referrer", signal: controller.signal,
    });
    if (response.ok) {
      const {country} = await response.json();
      if (/^[A-Z]{2}$/.test(country)) return country === "CN" ? "bilibili" : "youtube";
    }
  } catch { /* The film can still open if the country service is unreachable. */ }
  finally { clearTimeout(timeout); }
  const zone = Intl.DateTimeFormat().resolvedOptions().timeZone;
  return ["Asia/Shanghai", "Asia/Urumqi", "Asia/Chongqing", "Asia/Harbin", "Asia/Kashgar"].includes(zone)
    ? "bilibili" : "youtube";
}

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
    const isBili = source === "bilibili";
    const url = new URL(isBili ? "https://player.bilibili.com/player.html" : "https://www.youtube-nocookie.com/embed/" + id);
    if (isBili) {
      url.searchParams.set("bvid", id);
      url.searchParams.set("danmaku", "0");
    } else {
      url.searchParams.set("playsinline", "1");
    }
    url.searchParams.set("autoplay", play ? "1" : "0");
    if (from) url.searchParams.set(isBili ? "t" : "start", String(Math.floor(from)));
    watchLink.href = isBili ? "https://www.bilibili.com/video/" + id + "/" : "https://www.youtube.com/watch?v=" + id;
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

async function openFilm() {
  const current = ++filmRequest;
  if (chosenSource) return loadFilm(chosenSource);
  sourceSelect.value = "";
  video.hidden = false;
  regionLookup ??= regionalPlatform();
  const preferred = await regionLookup;
  if (current === filmRequest && viewer.open && !filmRoute.hidden) loadFilm(preferred);
}

sourceSelect.addEventListener("change", () => {
  ++filmRequest;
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

for (const link of document.querySelectorAll("[data-film], [data-photo]")) {
  link.addEventListener("click", event => {
    if (!viewer.showModal || event.ctrlKey || event.metaKey || event.shiftKey || event.altKey) return;
    event.preventDefault();
    const isFilm = link.hasAttribute("data-film");
    filmRoute.hidden = !isFilm;
    fullPhoto.hidden = photoControls.hidden = isFilm;
    if (isFilm) {
      viewerTitle.textContent = document.querySelector("#film-title").textContent;
      video.poster = document.querySelector(".film-poster img").src;
      originalFilm = link.href;
      siteFilm = video.dataset.compact && video.canPlayType('video/mp4; codecs="av01.0.08M.08, mp4a.40.2"')
        ? video.dataset.compact : originalFilm;
      video.setAttribute("aria-label", viewerTitle.textContent);
    } else {
      showPhoto(photos.indexOf(link));
    }
    viewer.showModal();
    if (isFilm) openFilm();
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
