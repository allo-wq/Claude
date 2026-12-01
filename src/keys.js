// Key storage: keeps keys in memory and saves them to data/keys.json.
const fs = require("fs");
const path = require("path");
const crypto = require("crypto");
const config = require("../config");

const DATA_DIR = process.env.DATA_DIR || path.join(__dirname, "..", "data");
const FILE = path.join(DATA_DIR, "keys.json");

// No 0/O/1/I so keys are easy to read. 32 symbols -> 5 random bits each.
const ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";

/** @type {Record<string, {key:string,type:string,note:string,sid:string|null,hwid:string|null,createdAt:number,expiresAt:number|null,lastUsedAt:number|null}>} */
let keys = {};

function load() {
  try {
    keys = JSON.parse(fs.readFileSync(FILE, "utf8"));
  } catch {
    keys = {};
  }
}

let saveTimer = null;
function saveNow() {
  clearTimeout(saveTimer);
  saveTimer = null;
  fs.mkdirSync(DATA_DIR, { recursive: true });
  const tmp = FILE + ".tmp";
  fs.writeFileSync(tmp, JSON.stringify(keys, null, 2));
  fs.renameSync(tmp, FILE);
}
function save() {
  if (!saveTimer) saveTimer = setTimeout(saveNow, 300);
}

function randomKey() {
  const bytes = crypto.randomBytes(16);
  let s = "";
  for (const b of bytes) s += ALPHABET[b & 31];
  return `${config.keyPrefix}-${s.slice(0, 4)}-${s.slice(4, 8)}-${s.slice(8, 12)}-${s.slice(12, 16)}`;
}

function isExpired(rec) {
  return rec.expiresAt !== null && rec.expiresAt <= Date.now();
}

/** hours = 0 means the key never expires. */
function create({ hours = config.keyDurationHours, type = "free", note = "", sid = null } = {}) {
  let key;
  do key = randomKey();
  while (keys[key]);
  const now = Date.now();
  const rec = {
    key,
    type,
    note: String(note).slice(0, 100),
    sid,
    hwid: null,
    createdAt: now,
    expiresAt: hours > 0 ? now + hours * 3600_000 : null,
    lastUsedAt: null,
  };
  keys[key] = rec;
  save();
  return rec;
}

function get(key) {
  const rec = keys[normalize(key)];
  if (!rec) return null;
  if (isExpired(rec)) {
    delete keys[rec.key];
    save();
    return null;
  }
  return rec;
}

function normalize(key) {
  return String(key || "").trim().toUpperCase();
}

function findBySid(sid) {
  if (!sid) return null;
  for (const rec of Object.values(keys)) {
    if (rec.sid === sid && !isExpired(rec)) return rec;
  }
  return null;
}

/** Checks a key for a device. Binds the key to the device on first use. */
function verify(key, hwid) {
  hwid = String(hwid || "").trim().slice(0, 128);
  if (!key) return { valid: false, message: "No key entered." };
  if (!hwid) return { valid: false, message: "Missing device ID. Use the official loader." };
  const rec = get(key);
  if (!rec) return { valid: false, message: "Invalid or expired key. Get a new one." };
  if (rec.hwid && rec.hwid !== hwid) {
    return { valid: false, message: "This key is locked to another device. Get your own key." };
  }
  if (!rec.hwid) rec.hwid = hwid;
  rec.lastUsedAt = Date.now();
  save();
  return { valid: true, message: "Key is valid.", type: rec.type, expiresAt: rec.expiresAt, key: rec.key };
}

function remove(key) {
  const k = normalize(key);
  if (!keys[k]) return false;
  delete keys[k];
  save();
  return true;
}

function resetHwid(key) {
  const rec = keys[normalize(key)];
  if (!rec) return false;
  rec.hwid = null;
  save();
  return true;
}

function list() {
  cleanup();
  return Object.values(keys).sort((a, b) => b.createdAt - a.createdAt);
}

function cleanup() {
  let changed = false;
  for (const rec of Object.values(keys)) {
    if (isExpired(rec)) {
      delete keys[rec.key];
      changed = true;
    }
  }
  if (changed) save();
}

load();
setInterval(cleanup, 10 * 60_000).unref();

module.exports = { create, get, verify, findBySid, remove, resetHwid, list, flush: () => saveTimer && saveNow() };
