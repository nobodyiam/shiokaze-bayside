// Cloudflare Pages advanced-mode worker. TRAILERS is the production R2 binding.
// Keep previously shared links to the original cut working.
const trailerPath = /^\/harbor-chase(?:-zh|-en)?-(?:compact|1080p|lite)\.mp4$/;

function byteRange(header, size) {
  const match = /^bytes=(\d*)-(\d*)$/.exec(header || "");
  if (!match || (!match[1] && !match[2])) return null;
  const start = match[1] ? Number(match[1]) : Math.max(0, size - Number(match[2]));
  const end = match[1] && match[2] ? Math.min(Number(match[2]), size - 1) : size - 1;
  return {start, end};
}

export default {
  async fetch(request, env, ctx) {
    const url = new URL(request.url);
    if (!trailerPath.test(url.pathname)) return new Response(null, {status: 404});
    if (!["GET", "HEAD"].includes(request.method)) {
      return new Response(null, {status: 405, headers: {Allow: "GET, HEAD"}});
    }

    url.search = "";
    const cache = caches.default;
    const head = request.method === "HEAD";
    const ifRange = request.headers.get("If-Range");
    if (!ifRange) {
      const cached = await cache.match(new Request(url, {headers: request.headers}));
      if (cached) return head ? new Response(null, cached) : cached;
    }

    const key = url.pathname.slice(1);
    const info = await env.TRAILERS.head(key);
    if (!info) return new Response(null, {status: 404});
    const headers = new Headers({
      "Accept-Ranges": "bytes",
      "Cache-Control": "public, max-age=3600",
      "Content-Type": "video/mp4",
      "Content-Length": String(info.size),
      ETag: info.httpEtag,
      "Last-Modified": info.uploaded.toUTCString(),
    });
    if (request.headers.get("If-None-Match") === info.httpEtag) {
      headers.delete("Content-Length");
      return new Response(null, {headers, status: 304});
    }
    if (head) return new Response(null, {headers});

    const range = !ifRange || ifRange === info.httpEtag || ifRange === headers.get("Last-Modified")
      ? byteRange(request.headers.get("Range"), info.size) : null;
    if (range && range.start > range.end) {
      return new Response(null, {status: 416, headers: {"Content-Range": `bytes */${info.size}`}});
    }
    const whole = !range || (range.start === 0 && range.end === info.size - 1);
    const options = whole ? {} : {range: {offset: range.start, length: range.end - range.start + 1}};
    const object = await env.TRAILERS.get(key, options);
    if (!object) return new Response(null, {status: 404});
    const response = new Response(object.body, {headers});
    if (whole) ctx.waitUntil(cache.put(url.href, response.clone()));
    if (!range) return response;

    headers.set("Content-Range", `bytes ${range.start}-${range.end}/${info.size}`);
    headers.set("Content-Length", String(range.end - range.start + 1));
    return new Response(response.body, {status: 206, headers});
  },
};
