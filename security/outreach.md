# Messages for offering security help

## 1. First message (cold)

> Hi! I help small Roblox games tighten up their server security — mostly
> stopping dupe and money exploits by properly validating RemoteEvents on the
> server. I'm not after anything, I just like your game and I'd be happy to look
> over your remote handling and suggest fixes, free. If you're interested I can
> explain what I'd check. No worries if not!

## 2. When they reply "what would you check?"

> Thanks for getting back to me! The main thing is that exploiters can fire any
> RemoteEvent with any arguments, so anything the server *trusts* from the client
> is a way in. I'd go through your remotes and check four things on each one:
>
> 1. **Does the server decide, or the client?** e.g. for buying, the server
>    should check the price and subtract the coins itself — never "client says I
>    bought it." Same for giving items, xp, wins.
> 2. **Rate limits.** Can someone fire the same remote hundreds of times a second
>    to dupe or spam? Each one should have a sensible cap.
> 3. **Argument checks.** Is each argument the right type and within range — a
>    real Player, a real item id, a positive number — before it's used?
> 4. **Permission + distance.** Is this player actually allowed to do this right
>    now, and are they close enough for it to be legit?
>
> You don't have to give me access or your source. If you paste a couple of your
> server remote handlers I'll point out exactly what I'd change. I've got a
> reusable server module that wraps remotes with the rate-limit and validation
> so the fixes are quick to drop in.

## 3. If they ask who you are / are you trustworthy

Be honest. Something like:

> Totally fair to be cautious! I'm learning game security and I like doing this
> on smaller games. You don't need to trust me with anything — I only need to
> *see* a remote handler to advise on it, and you make every actual change
> yourself. If it helps, I can suggest a fix for one remote first so you can see
> whether it's any good before going further.

## Notes to self
- Never say or imply "your game is hackable, pay me / give me access." That reads
  as a threat and gets you blocked.
- Don't ask for Team Create access. Let them offer it, only after they trust you.
- If a dev says no or stops replying, move on. Don't poke at their game.
- Offering a fix for ONE remote first is the fastest way to earn trust.
