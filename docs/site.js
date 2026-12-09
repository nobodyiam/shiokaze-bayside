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
let probeTimer;
let mirrorProbe;
let autoMirror = false;
let resumeAt = 0;
let resumePlaying = true;

function loadFilm(source, from = 0, play = true) {
  stopProbe();
  resumeAt = from;
  resumePlaying = play;
  sourceSelect.value = source;
  video.src = source === "mirror" ? video.dataset.mirror : siteFilm;
  watchMirror();
  if (play) video.play().catch(() => { /* The native play control stays available. */ });
}

function stopProbe() {
  clearTimeout(probeTimer);
  probeTimer = null;
  if (!mirrorProbe) return;
  mirrorProbe.oncanplay = mirrorProbe.onerror = mirrorProbe.onloadedmetadata = null;
  mirrorProbe.removeAttribute("src");
  mirrorProbe.load();
  mirrorProbe = null;
}

function probeMirror() {
  probeTimer = null;
  if (!autoMirror || !resumePlaying || sourceSelect.value !== "origin" || !viewer.open) return;
  // Keep the site request running while checking for actual decodable media.
  // A fast HTTP error, redirect or HTML challenge must never win this choice.
  mirrorProbe = document.createElement("video");
  mirrorProbe.preload = "auto";
  mirrorProbe.playsInline = true;
  mirrorProbe.muted = true;
  mirrorProbe.onerror = () => {
    autoMirror = false;
    stopProbe();
  };
  mirrorProbe.onloadedmetadata = () => {
    if (video.currentTime) mirrorProbe.currentTime = video.currentTime;
  };
  mirrorProbe.oncanplay = () => {
    if ((video.error || video.readyState < HTMLMediaElement.HAVE_FUTURE_DATA) && resumePlaying) {
      loadFilm("mirror", video.currentTime || resumeAt);
    } else {
      stopProbe();
    }
  };
  mirrorProbe.src = video.dataset.mirror;
}

function scheduleProbe() {
  if (autoMirror && sourceSelect.value === "origin" && !mirrorProbe && !probeTimer && resumePlaying) {
    probeTimer = setTimeout(probeMirror, 500);
  }
}

function watchMirror() {
  clearTimeout(mirrorTimer);
  if (sourceSelect.value === "mirror") mirrorTimer = setTimeout(useSiteFilm, 8000);
}

function useSiteFilm() {
  if (viewer.open && !video.hidden && sourceSelect.value === "mirror") {
    autoMirror = false;
    loadFilm("origin", video.currentTime || resumeAt, resumePlaying);
  }
}

sourceSelect.addEventListener("change", () => {
  autoMirror = false;
  loadFilm(sourceSelect.value, video.currentTime || resumeAt, !video.paused || Boolean(video.error));
});
video.addEventListener("error", () => {
  if (sourceSelect.value === "mirror") useSiteFilm();
  else scheduleProbe();
});
video.addEventListener("waiting", () => {
  watchMirror();
  scheduleProbe();
});
video.addEventListener("seeking", watchMirror);
video.addEventListener("canplay", () => {
  clearTimeout(mirrorTimer);
  stopProbe();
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
    if (isFilm) {
      autoMirror = !navigator.connection?.saveData;
      loadFilm("origin");
      scheduleProbe();
    }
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
  autoMirror = false;
  stopProbe();
  clearTimeout(mirrorTimer);
  if (!video.hasAttribute("src")) return;
  video.pause();
  video.removeAttribute("src");
  video.load();
});
