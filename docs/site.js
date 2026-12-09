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
let compatibleFilm;
let mirrorTimer;
let probeTimer;
let probeVideo;
let probeDeadline;
let nextAlternative;
let resumeAt = 0;
let resumePlaying = true;

function loadFilm(source, from = 0, play = true) {
  stopProbe();
  resumeAt = from;
  resumePlaying = play;
  sourceSelect.value = source;
  const sources = {origin: siteFilm, mirror: video.dataset.mirror, lite: video.dataset.lite};
  video.src = sources[source];
  watchMirror();
  if (play) video.play().catch(() => { /* The native play control stays available. */ });
}

function stopProbe() {
  clearTimeout(probeDeadline);
  clearTimeout(probeTimer);
  probeTimer = null;
  if (!probeVideo) return;
  probeVideo.oncanplay = probeVideo.onerror = probeVideo.onloadedmetadata = null;
  probeVideo.removeAttribute("src");
  probeVideo.load();
  probeVideo = null;
}

function probeAlternative() {
  probeTimer = null;
  const source = nextAlternative;
  if (!source || !resumePlaying || sourceSelect.value !== "origin" || !viewer.open) return;
  // Keep the site request running while checking for actual decodable media.
  // A fast HTTP error, redirect or HTML challenge must never win this choice.
  probeVideo = document.createElement("video");
  probeVideo.preload = "auto";
  probeVideo.playsInline = true;
  probeVideo.muted = true;
  function tryNextSource() {
    stopProbe();
    nextAlternative = source === "mirror" && video.dataset.lite ? "lite" : null;
    scheduleProbe();
  }
  probeVideo.onerror = tryNextSource;
  probeDeadline = setTimeout(tryNextSource, source === "mirror" ? 3500 : 8000);
  probeVideo.onloadedmetadata = () => {
    if (video.currentTime) probeVideo.currentTime = video.currentTime;
  };
  probeVideo.oncanplay = () => {
    if ((video.error || video.readyState < HTMLMediaElement.HAVE_FUTURE_DATA) && resumePlaying) {
      loadFilm(source, video.currentTime || resumeAt);
    } else {
      stopProbe();
    }
  };
  probeVideo.src = video.dataset[source];
}

function scheduleProbe() {
  if (nextAlternative && sourceSelect.value === "origin" && !probeVideo && !probeTimer && resumePlaying) {
    probeTimer = setTimeout(probeAlternative, nextAlternative === "mirror" ? 500 : 1200);
  }
}

function watchMirror() {
  clearTimeout(mirrorTimer);
  if (sourceSelect.value === "mirror") mirrorTimer = setTimeout(useSiteFilm, 8000);
}

function useSiteFilm() {
  if (viewer.open && !video.hidden && sourceSelect.value === "mirror") {
    if (nextAlternative) nextAlternative = video.dataset.lite ? "lite" : null;
    loadFilm("origin", video.currentTime || resumeAt, resumePlaying);
    scheduleProbe();
  }
}

sourceSelect.addEventListener("change", () => {
  nextAlternative = null;
  loadFilm(sourceSelect.value, video.currentTime || resumeAt, !video.paused || Boolean(video.error));
});
video.addEventListener("error", () => {
  if (sourceSelect.value === "mirror") useSiteFilm();
  else if (sourceSelect.value === "lite" && viewer.open && !video.hidden) {
    nextAlternative = null;
    loadFilm("origin", video.currentTime || resumeAt, resumePlaying);
  } else if (sourceSelect.value === "origin" && viewer.open && !video.hidden && siteFilm !== compatibleFilm) {
    siteFilm = compatibleFilm;
    loadFilm("origin", video.currentTime || resumeAt, resumePlaying);
    scheduleProbe();
  } else scheduleProbe();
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
      compatibleFilm = link.href;
      siteFilm = video.dataset.compact && video.canPlayType('video/mp4; codecs="av01.0.08M.08, mp4a.40.2"')
        ? video.dataset.compact : compatibleFilm;
      video.setAttribute("aria-label", viewerTitle.textContent);
    } else {
      showPhoto(photos.indexOf(link));
    }
    viewer.showModal();
    if (isFilm) {
      const connection = navigator.connection;
      const lowBandwidth = connection?.saveData || ["slow-2g", "2g"].includes(connection?.effectiveType);
      nextAlternative = lowBandwidth ? null : "mirror";
      loadFilm(lowBandwidth && video.dataset.lite ? "lite" : "origin");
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
  nextAlternative = null;
  stopProbe();
  clearTimeout(mirrorTimer);
  if (!video.hasAttribute("src")) return;
  video.pause();
  video.removeAttribute("src");
  video.load();
});
