const languageLinks = document.querySelectorAll("[data-lang]");
const supported = ["zh", "en"];
const preferenceKey = "shiokaze.site.language";

function preferredLanguage() {
  const requested = new URL(location.href).searchParams.get("lang");
  if (supported.includes(requested)) return requested;
  try {
    const saved = localStorage.getItem(preferenceKey);
    if (supported.includes(saved)) return saved;
  } catch { /* A private browsing context can disable storage. */ }
  for (const locale of navigator.languages || [navigator.language]) {
    const language = locale.toLowerCase().split("-")[0];
    if (supported.includes(language)) return language;
  }
  return "en";
}

// English lives in the HTML, including the no-script links to full media files.
const translated = [
  ["data-zh", "textContent"],
  ["data-zh-label", "aria-label"],
  ["data-zh-href", "href"],
  ["data-zh-alt", "alt"],
  ["data-zh-src", "src"],
  ["data-zh-content", "content"],
].flatMap(([attribute, property]) =>
  Array.from(document.querySelectorAll(`[${attribute}]`), element => ({
    element, property, zh: element.getAttribute(attribute),
    en: property === "textContent" ? element.textContent : element.getAttribute(property),
  }))
);

function applyLanguage(language) {
  document.documentElement.lang = language === "zh" ? "zh-CN" : "en";
  for (const entry of translated) {
    if (entry.property === "textContent") entry.element.textContent = entry[language];
    else entry.element.setAttribute(entry.property, entry[language]);
  }
  document.title = language === "zh" ? "潮风湾岸 · 公开试玩" : "Shiokaze Bayside Run · Public playtest";
  for (const link of languageLinks) {
    link.setAttribute("aria-current", String(link.dataset.lang === language));
  }
}

function updateLanguageLinks() {
  for (const link of languageLinks) {
    const target = new URL(location.href);
    target.searchParams.set("lang", link.dataset.lang);
    link.href = target.href;
  }
}

for (const link of languageLinks) {
  link.addEventListener("click", event => {
    if (event.ctrlKey || event.metaKey || event.shiftKey || event.altKey) return;
    event.preventDefault();
    const language = link.dataset.lang;
    applyLanguage(language);
    try { localStorage.setItem(preferenceKey, language); } catch { /* Optional preference. */ }
    const target = new URL(location.href);
    target.searchParams.set("lang", language);
    history.replaceState(null, "", target);
    updateLanguageLinks();
  });
}
applyLanguage(preferredLanguage());
updateLanguageLinks();
window.addEventListener("hashchange", updateLanguageLinks);

const viewer = document.querySelector("#viewer");
const viewerTitle = document.querySelector("#viewer-title");
const video = viewer.querySelector("video");
const filmRoute = viewer.querySelector(".film-route");
const sourceSelect = filmRoute.querySelector("select");
const fullPhoto = viewer.querySelector(".full-photo");
const photoControls = viewer.querySelector(".viewer-controls");
const photos = Array.from(document.querySelectorAll("[data-photo]"));
let activePhoto = 0;
let originalFilm;
let startupTimer;
let resumeAt = 0;
let resumePlaying = true;

function loadFilm(source, from = 0, play = true) {
  clearTimeout(startupTimer);
  resumeAt = from;
  resumePlaying = play;
  sourceSelect.value = source;
  video.src = source === "mirror" ? video.dataset.mirror : originalFilm;
  if (source === "mirror") {
    // Some networks leave a blocked connection pending without a media error.
    startupTimer = setTimeout(useOriginalFilm, 8000);
  }
  if (play) video.play().catch(() => { /* The native play control stays available. */ });
}

function useOriginalFilm() {
  if (viewer.open && !video.hidden && sourceSelect.value === "mirror") {
    loadFilm("origin", video.currentTime || resumeAt, resumePlaying);
  }
}

sourceSelect.addEventListener("change", () => {
  loadFilm(sourceSelect.value, video.currentTime || resumeAt, !video.paused || Boolean(video.error));
});
video.addEventListener("error", useOriginalFilm);
video.addEventListener("canplay", () => clearTimeout(startupTimer));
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
    video.hidden = filmRoute.hidden = !isFilm;
    fullPhoto.hidden = photoControls.hidden = isFilm;
    if (isFilm) {
      viewerTitle.textContent = document.querySelector("#film-title").textContent;
      video.poster = document.querySelector(".film-poster img").src;
      originalFilm = link.href;
      video.setAttribute("aria-label", viewerTitle.textContent);
    } else {
      showPhoto(photos.indexOf(link));
    }
    viewer.showModal();
    if (isFilm) loadFilm("mirror");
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
  clearTimeout(startupTimer);
  if (!video.hasAttribute("src")) return;
  video.pause();
  video.removeAttribute("src");
  video.load();
});
