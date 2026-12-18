#!/usr/bin/env python3
"""Turn the Rojo source tree into Luau "builder" chunks for Rustudio's run_luau tool.

Each chunk creates any missing folders/scripts under the right service and sets
their Source, so the place matches the files on disk.

Usage:
  python3 tools/push.py                 # write build/push/chunk_XX.luau for all files
  python3 tools/push.py src/server/Foo.luau src/shared   # only these files/folders
  python3 tools/push.py --max-bytes 90000
  python3 tools/push.py --remote <git-ref>   # small chunks that HttpGet each file from the
                                             # public GitHub repo at that ref (needs the place's
                                             # "Allow HTTP Requests" on while loading)

Mapping follows default.project.json:
  src/shared -> ReplicatedStorage.Riftbound
  src/server -> ServerScriptService.RiftboundServer
  src/client -> StarterPlayer.StarterPlayerScripts.RiftboundClient
  src/first  -> ReplicatedFirst.RiftboundFirst
File naming (Rojo rules):
  Foo.server.luau -> Script, Foo.client.luau -> LocalScript, Foo.luau -> ModuleScript
  init.luau / init.server.luau / init.client.luau -> the folder itself becomes that script
"""
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

MOUNTS = [
    ("src/shared", ["ReplicatedStorage"], "Riftbound"),
    ("src/server", ["ServerScriptService"], "RiftboundServer"),
    ("src/client", ["StarterPlayer", "StarterPlayerScripts"], "RiftboundClient"),
    ("src/first", ["ReplicatedFirst"], "RiftboundFirst"),
]


def classify(fname):
    for suffix, cls in ((".server.luau", "Script"), (".client.luau", "LocalScript"),
                        (".server.lua", "Script"), (".client.lua", "LocalScript"),
                        (".luau", "ModuleScript"), (".lua", "ModuleScript")):
        if fname.endswith(suffix):
            return fname[: -len(suffix)], cls
    return None, None


def collect(targets):
    entries = []  # (service_path, [names...], class, source, relpath)
    targets = [os.path.normpath(t) for t in targets] if targets else None
    for rel_mount, service, mount_name in MOUNTS:
        base = os.path.join(ROOT, rel_mount)
        if not os.path.isdir(base):
            continue
        for dirpath, _dirs, files in os.walk(base):
            for f in sorted(files):
                name, cls = classify(f)
                if not cls:
                    continue
                full = os.path.join(dirpath, f)
                rel = os.path.relpath(full, ROOT)
                if targets and not any(rel == t or rel.startswith(t.rstrip("/") + "/") for t in targets):
                    continue
                parts = os.path.relpath(dirpath, base).split(os.sep)
                parts = [p for p in parts if p not in (".", "")]
                chain = [mount_name] + parts
                if name == "init":
                    names = chain  # folder itself becomes the script
                else:
                    names = chain + [name]
                with open(full, encoding="utf-8") as fh:
                    src = fh.read()
                entries.append((service, names, cls, src, rel))
    return entries


def long_string(s):
    level = 0
    while ("]" + "=" * level + "]") in s:
        level += 1
    eq = "=" * level
    # A leading newline right after the opening bracket is dropped by Lua, so add one.
    return "[" + eq + "[\n" + s + "]" + eq + "]"


PRELUDE = r'''
local function ensure(parent, name, cls)
	local found = parent:FindFirstChild(name)
	if found and not found:IsA(cls) then
		-- keep children (other scripts) when a folder must become a script or vice versa
		local replacement = Instance.new(cls)
		replacement.Name = name
		for _, child in ipairs(found:GetChildren()) do child.Parent = replacement end
		found:Destroy()
		replacement.Parent = parent
		return replacement
	end
	if not found then
		found = Instance.new(cls)
		found.Name = name
		found.Parent = parent
	end
	return found
end
local function put(servicePath, names, cls, source)
	local node = game:GetService(servicePath[1])
	for i = 2, #servicePath do node = node:WaitForChild(servicePath[i]) end
	for i = 1, #names - 1 do
		local existing = node:FindFirstChild(names[i])
		node = existing or ensure(node, names[i], "Folder")
	end
	local script = ensure(node, names[#names], cls)
	script.Source = source
	return script:GetFullName()
end
local done = {}
'''


def build_chunks(entries, max_bytes):
    chunks, cur, size = [], [], 0
    for e in entries:
        stmt = "table.insert(done, put(%s, %s, %s, %s))\n" % (
            "{" + ", ".join(json.dumps(s) for s in e[0]) + "}",
            "{" + ", ".join(json.dumps(n) for n in e[1]) + "}",
            json.dumps(e[2]),
            long_string(e[3]),
        )
        if cur and size + len(stmt) > max_bytes:
            chunks.append(cur)
            cur, size = [], 0
        cur.append(stmt)
        size += len(stmt)
    if cur:
        chunks.append(cur)
    return [PRELUDE + "".join(c) + "return done\n" for c in chunks]


REPO_RAW = "https://raw.githubusercontent.com/allo-wq/claude/%s/riftbound/%s"

REMOTE_PRELUDE = PRELUDE + r'''
local Http = game:GetService("HttpService")
local failed = {}
local function fetch(url)
	for attempt = 1, 3 do
		local ok, body = pcall(Http.GetAsync, Http, url, true)
		if ok then return body end
		task.wait(0.5 * attempt)
	end
	return nil
end
local jobs = {}
local function want(servicePath, names, cls, url)
	table.insert(jobs, { servicePath, names, cls, url })
end
'''

REMOTE_RUN = r'''
local bodies, pending = {}, #jobs
for i, j in ipairs(jobs) do
	task.spawn(function()
		bodies[i] = fetch(j[4])
		pending -= 1
	end)
end
local t0 = os.clock()
while pending > 0 and os.clock() - t0 < 45 do task.wait(0.1) end
for i, j in ipairs(jobs) do
	if bodies[i] then
		table.insert(done, put(j[1], j[2], j[3], bodies[i]))
	else
		table.insert(failed, j[4])
	end
end
return { loaded = #done, failed = failed }
'''


def build_remote_chunks(entries, ref, per_chunk=40):
    chunks = []
    for start in range(0, len(entries), per_chunk):
        body = "".join(
            "want(%s, %s, %s, %s)\n" % (
                "{" + ", ".join(json.dumps(x) for x in e[0]) + "}",
                "{" + ", ".join(json.dumps(n) for n in e[1]) + "}",
                json.dumps(e[2]),
                json.dumps(REPO_RAW % (ref, e[4])),
            )
            for e in entries[start:start + per_chunk]
        )
        chunks.append(REMOTE_PRELUDE + body + REMOTE_RUN)
    return chunks


def main():
    args = sys.argv[1:]
    max_bytes = 90000
    if "--max-bytes" in args:
        i = args.index("--max-bytes")
        max_bytes = int(args[i + 1])
        del args[i:i + 2]
    ref = None
    if "--remote" in args:
        i = args.index("--remote")
        ref = args[i + 1]
        del args[i:i + 2]
    entries = collect(args)
    # Folders-as-scripts (init files) must be created before their children.
    entries.sort(key=lambda e: (e[0], len(e[1])))
    chunks = build_remote_chunks(entries, ref) if ref else build_chunks(entries, max_bytes)
    out = os.path.join(ROOT, "build", "push")
    os.makedirs(out, exist_ok=True)
    for f in os.listdir(out):
        os.remove(os.path.join(out, f))
    for i, c in enumerate(chunks):
        with open(os.path.join(out, "chunk_%02d.luau" % i), "w", encoding="utf-8") as fh:
            fh.write(c)
    print(json.dumps({"files": len(entries), "chunks": len(chunks),
                      "dir": out, "sizes": [len(c) for c in chunks]}))


if __name__ == "__main__":
    main()
