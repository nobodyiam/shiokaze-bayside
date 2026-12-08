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
const fullPhoto = viewer.querySelector(".full-photo");
const photoControls = viewer.querySelector(".viewer-controls");
const photos = Array.from(document.querySelectorAll("[data-photo]"));
let activePhoto = 0;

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
    video.hidden = !isFilm;
    fullPhoto.hidden = photoControls.hidden = isFilm;
    if (isFilm) {
      viewerTitle.textContent = document.querySelector("#film-title").textContent;
      video.poster = "media/trailer.webp";
      video.src = link.href;
      video.setAttribute("aria-label", viewerTitle.textContent);
    } else {
      showPhoto(photos.indexOf(link));
    }
    viewer.showModal();
    if (isFilm) video.play().catch(() => { /* The native play control stays available. */ });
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
  if (!video.hasAttribute("src")) return;
  video.pause();
  video.removeAttribute("src");
  video.load();
});
