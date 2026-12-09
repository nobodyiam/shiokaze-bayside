const viewer = document.querySelector("#viewer");
const viewerTitle = document.querySelector("#viewer-title");
const video = viewer.querySelector("video");
const filmRoute = viewer.querySelector(".film-route");
const sourceSelect = filmRoute.querySelector("select");
const fullPhoto = viewer.querySelector(".full-photo");
const photoControls = viewer.querySelector(".viewer-controls");
const photos = Array.from(document.querySelectorAll("[data-photo]"));
let activePhoto = 0;
let siteFilm;
let mirrorTimer;
let resumeAt = 0;
let resumePlaying = true;

function loadFilm(source, from = 0, play = true) {
  resumeAt = from;
  resumePlaying = play;
  sourceSelect.value = source;
  video.src = source === "mirror" ? video.dataset.mirror : siteFilm;
  watchMirror();
  if (play) video.play().catch(() => { /* The native play control stays available. */ });
}

function watchMirror() {
  clearTimeout(mirrorTimer);
  if (sourceSelect.value === "mirror") mirrorTimer = setTimeout(useSiteFilm, 8000);
}

function useSiteFilm() {
  if (viewer.open && !video.hidden && sourceSelect.value === "mirror") {
    loadFilm("origin", video.currentTime || resumeAt, resumePlaying);
  }
}

sourceSelect.addEventListener("change", () => {
  loadFilm(sourceSelect.value, video.currentTime || resumeAt, !video.paused || Boolean(video.error));
});
video.addEventListener("error", useSiteFilm);
video.addEventListener("waiting", watchMirror);
video.addEventListener("seeking", watchMirror);
video.addEventListener("canplay", () => clearTimeout(mirrorTimer));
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
    video.hidden = filmRoute.hidden = !isFilm;
    fullPhoto.hidden = photoControls.hidden = isFilm;
    if (isFilm) {
      viewerTitle.textContent = document.querySelector("#film-title").textContent;
      video.poster = document.querySelector(".film-poster img").src;
      siteFilm = link.href;
      video.setAttribute("aria-label", viewerTitle.textContent);
    } else {
      showPhoto(photos.indexOf(link));
    }
    viewer.showModal();
    if (isFilm) loadFilm("origin");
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
  clearTimeout(mirrorTimer);
  if (!video.hasAttribute("src")) return;
  video.pause();
  video.removeAttribute("src");
  video.load();
});
