// Download destinations live in the markup. Query parameters only select a listed link.
const selection = new URLSearchParams(location.search);
const downloads = [...document.querySelectorAll(".install-downloads [data-build]")];
const selected = downloads.find(link => link.dataset.build === selection.get("build")
  && link.dataset.source === selection.get("source"));
for (const link of downloads) {
  link.hidden = selected ? link !== selected : link.dataset.source !== "github";
}
if (selected) {
  document.querySelector(".choose-build").hidden = true;
  document.querySelector(".app-file").textContent = selected.dataset.build === "metal"
    ? "Shiokaze-Bayside-Metal.app" : "Shiokaze-Bayside.app";
  document.querySelector(".finder-name").hidden = false;
}
