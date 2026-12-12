function createTrailerPlayer(video, quality) {
  const base = video.dataset.hd || video.src;
  const language = () => document.documentElement.lang === "zh-CN" ? "zh" : "en";
  let activeLanguage;
  function source(variant) {
    return new URL(`harbor-chase-${activeLanguage}-${variant}.mp4`, base).href;
  }
  let resumeAt = 0;
  let resumePlaying = false;

  function setSource(url) {
    // Load enough to seek even if the viewer switched cuts while paused.
    video.preload = resumeAt ? "metadata" : "none";
    video.src = url;
    if (resumePlaying) video.play().catch(() => { /* Keep the native controls available. */ });
  }

  function load(from = 0, play = true) {
    activeLanguage = language();
    resumeAt = from;
    resumePlaying = play;
    const supportsAV1 = video.canPlayType('video/mp4; codecs="av01.0.08M.08, mp4a.40.2"');
    setSource(source(quality.value === "lite" ? "lite" : supportsAV1 ? "compact" : "1080p"));
  }

  video.addEventListener("error", () => {
    if (!video.error || video.src !== source("compact")) return;
    resumeAt = video.currentTime || resumeAt;
    setSource(source("1080p"));
  });
  video.addEventListener("loadedmetadata", () => {
    if (resumeAt) video.currentTime = resumeAt;
    resumeAt = 0;
  });
  video.addEventListener("play", () => { resumePlaying = true; });
  video.addEventListener("pause", () => {
    if (!video.error && video.paused && video.readyState >= HTMLMediaElement.HAVE_CURRENT_DATA) resumePlaying = false;
  });
  function reload() {
    load(video.ended ? 0 : video.currentTime || resumeAt, !video.paused || Boolean(video.error));
  }
  quality.addEventListener("change", reload);
  document.addEventListener("site-language-change", () => {
    if (video.hasAttribute("src") && activeLanguage !== language()) reload();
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
