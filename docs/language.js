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
  for (const link of languageLinks) {
    link.setAttribute("aria-current", String(link.dataset.lang === language));
  }
  document.dispatchEvent(new Event("site-language-change"));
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
