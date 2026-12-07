# DeadWire Free – cutrr loader

`loader.lua` is the script served at `https://cutrr.xyz/l/deadwire-free`, saved unchanged.

It is **not obfuscated**. It is a key-system loader. The actual DeadWire script is not in this file:
the loader downloads it from `https://cutrr.xyz/v1/payload/deadwire-free` only after the server accepts a key.

## What the loader does
1. Reads your Roblox HWID (`RbxAnalyticsService:GetClientId()`), UserId, PlaceId/GameId and executor name.
2. Looks for a saved key (`cutrr_deadwire-free.key` in the executor workspace) or `getgenv().cutrr_key`;
   otherwise shows a key window and copies the key page (`https://cutrr.xyz/k/w7wl2vf1bqie`) to your clipboard.
3. Sends key + HWID + UserId to cutrr to get the payload, then runs it with `loadstring`.
4. If something has replaced `loadstring` (a dump attempt), it reports that to cutrr and stops.
5. Exposes cloud storage helpers (`/v1/sstore/...`) and checks `/v1/broadcast` for messages from the owner.

## Safety notes
- No cookie stealing, Discord webhooks or file reads outside its own key file.
- It does send your HWID, Roblox UserId and game IDs to cutrr.xyz (normal for key systems).
- Errors from the payload are reported to the script owner.
