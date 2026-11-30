// Linkvertise anti-bypass check.
//
// When "Anti Bypassing" is on in your Linkvertise account, Linkvertise adds
// ?hash=... to your target link, but only when someone really finished the ad.
// We send that hash back to Linkvertise to confirm it. Each hash works once
// and expires after about 10 seconds, so bypass sites can't fake or reuse one.

const API_URL = process.env.LINKVERTISE_API_URL || "https://publisher.linkvertise.com/api/v1/anti_bypassing";
const TOKEN = (process.env.LINKVERTISE_TOKEN || "").trim();

const enabled = () => TOKEN.length > 0;

function isTrue(body) {
  try {
    const j = JSON.parse(body);
    if (j === true) return true;
    if (typeof j === "string") return j.trim().toUpperCase() === "TRUE";
    if (j && typeof j === "object") return j.status === true || j.data === true || j.success === true;
    return false;
  } catch {
    return body.trim().toUpperCase() === "TRUE";
  }
}

/**
 * @returns {Promise<"ok" | "invalid" | "error">}
 *   ok      - Linkvertise confirmed the user finished the ad
 *   invalid - no hash, fake hash, or an already-used hash (bypass attempt)
 *   error   - couldn't reach Linkvertise, or your token is wrong
 */
async function verifyHash(hash) {
  hash = String(hash || "").trim();
  if (!/^[A-Za-z0-9_-]{16,128}$/.test(hash)) return "invalid";
  const url = `${API_URL}?token=${encodeURIComponent(TOKEN)}&hash=${encodeURIComponent(hash)}`;
  try {
    const res = await fetch(url, { method: "POST", signal: AbortSignal.timeout(8000) });
    const body = (await res.text()).slice(0, 300);
    if (res.ok && isTrue(body)) return "ok";
    if (/token/i.test(body)) {
      console.error(`[linkvertise] Token rejected. Check LINKVERTISE_TOKEN. Reply: ${body}`);
      return "error";
    }
    if (!res.ok) {
      console.error(`[linkvertise] HTTP ${res.status}. Reply: ${body}`);
      return "error";
    }
    return "invalid";
  } catch (err) {
    console.error(`[linkvertise] Request failed: ${err.message}`);
    return "error";
  }
}

module.exports = { enabled, verifyHash };
