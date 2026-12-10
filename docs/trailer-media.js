function createTrailerPlayer(video, quality) {
  const hd = video.dataset.hd || video.src;
  const compact = new URL("harbor-chase-compact.mp4", hd).href;
  const lite = new URL("harbor-chase-lite.mp4", hd).href;
  let resumeAt = 0;
  let resumePlaying = false;

  function setSource(url) {
    video.src = url;
    if (resumePlaying) video.play().catch(() => { /* Keep the native controls available. */ });
  }

  function load(from = 0, play = true) {
    resumeAt = from;
    resumePlaying = play;
    const supportsAV1 = video.canPlayType('video/mp4; codecs="av01.0.08M.08, mp4a.40.2"');
    setSource(quality.value === "lite" ? lite : supportsAV1 ? compact : hd);
  }

  video.addEventListener("error", () => {
    if (!video.error || video.src !== compact) return;
    resumeAt = video.currentTime || resumeAt;
    setSource(hd);
  });
  video.addEventListener("loadedmetadata", () => {
    if (resumeAt) video.currentTime = resumeAt;
    resumeAt = 0;
  });
  video.addEventListener("play", () => { resumePlaying = true; });
  video.addEventListener("pause", () => {
    if (!video.error && video.paused && video.readyState >= HTMLMediaElement.HAVE_CURRENT_DATA) resumePlaying = false;
  });
  quality.addEventListener("change", () => {
    load(video.currentTime || resumeAt, !video.paused || Boolean(video.error));
  });

  function stop() {
    resumeAt = 0;
    resumePlaying = false;
    if (!video.hasAttribute("src")) return;
    video.pause();
    video.removeAttribute("src");
    video.load();
  }

  return {load, stop};
}

const trailerQuality = document.querySelector("#trailer-quality");
if (trailerQuality) {
  const video = document.querySelector(".guest-trailer video");
  createTrailerPlayer(video, trailerQuality).load(0, false);
  trailerQuality.closest("label").hidden = false;
}
