// Scrambles Lua before it's sent, so opening the URL or dumping the
// response shows an unreadable blob instead of your real script.
//
// Honest limits: this stops casual theft (reading the URL, copy-paste,
// GitHub). It does NOT stop a skilled person who runs your script with a
// dumper, because anything an executor runs, it can capture. No key system
// fully prevents that. The watermark is how you catch and ban whoever leaks.
const crypto = require("crypto");

// Reversible per-byte shift keyed by random bytes. Pure arithmetic so it
// runs on every executor (no bit32/bit library needed).
function obfuscate(source, { watermark } = {}) {
  let text = String(source);
  if (watermark) text = `--[[ ${String(watermark).replace(/\]\]/g, "] ]")} ]]\n` + text;

  const src = Buffer.from(text, "utf8");
  const key = crypto.randomBytes(16);
  const enc = Buffer.alloc(src.length);
  for (let i = 0; i < src.length; i++) enc[i] = (src[i] + key[i % key.length]) % 256;

  let encoded = "";
  for (const b of enc) encoded += "\\" + b;

  const n = () => "_" + crypto.randomBytes(5).toString("hex");
  const [S, K, O, I, B, F, G] = [n(), n(), n(), n(), n(), n(), n()];

  return [
    `local ${K}={${[...key].join(",")}}`,
    `local ${S}="${encoded}"`,
    `local ${O}={}`,
    `for ${I}=1,#${S} do local ${B}=${S}:byte(${I});${O}[${I}]=string.char((${B}-${K}[(${I}-1)%#${K}+1])%256) end`,
    `local ${F}=loadstring or load`,
    `local ${G}=${F}(table.concat(${O}))`,
    `if ${G} then return ${G}() end`,
  ].join("\n");
}

module.exports = { obfuscate };
