// Cloudflare Worker that serves the simulator from a workers.dev address.
// Some Egyptian internet providers block Render's addresses (*.onrender.com), so students
// reach this Worker instead and it fetches every page and API call from Render for them.
// Live at https://app.qarar-pm-sim.workers.dev (Cloudflare account of the owner, Worker "app").
// Deploy: Cloudflare dashboard > Workers & Pages > Create > Hello World > Edit code,
// paste this file, Deploy. Then set PUBLIC_URL on Render to the Worker's address so
// email links use it too.
const ORIGIN = 'https://exam-simulator-k925.onrender.com';

export default {
  async fetch(request) {
    const url = new URL(request.url);
    const target = ORIGIN + url.pathname + url.search;
    const headers = new Headers(request.headers);
    headers.set('X-Forwarded-Host', url.host);
    const init = { method: request.method, headers, redirect: 'manual' };
    if (request.method !== 'GET' && request.method !== 'HEAD') init.body = request.body;
    const response = await fetch(target, init);
    const out = new Response(response.body, response);
    // Keep redirects on this address rather than sending students to the blocked one.
    const location = out.headers.get('Location');
    if (location && location.startsWith(ORIGIN)) {
      out.headers.set('Location', location.replace(ORIGIN, url.origin));
    }
    return out;
  },
};
