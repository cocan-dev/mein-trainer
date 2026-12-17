# Plan to the first beta

Written 2026-12-17. The goal: **3 or 4 people ride Col du Sofa on their own bike and tell us their first
impressions.** Not a store release, not a launch. Small, soon, and honest about what is rough.

Tick the boxes as we go. `[you]` means you do it, `[me]` means I do it.

## Where we are

**Works, built and tested (in the code, 411 tests):**
- Phone app: connect the Tacx Neo 2T, free ride, 33 famous climbs and your own GPX files, weather and wind, workouts
  and the FTP test, heart rate strap, races with the drafting rule, the goat coach, the rider who waits and drinks,
  the phone on its side, history with FIT export, first-time setup, backup and privacy.
- TV app: shows the ride on an Android TV over your wifi, locked with a pairing code.
- Both apps build as signed APKs. The last build is from `8ac6484` and the TV app is on your Sony.

**Done but not yet on the main line:** nine commits on the `feat/sound` branch (sound engine with placeholder sounds,
the sound design plan, the voice guide, the sound preparation script). Not pushed.

**Not proven on a real bike yet:** most of the list "Tests on the bike" in the roadmap. This is the biggest gap
before anybody else rides it.

**Not started:** the beta kit (guide, install steps, feedback), the real sound pack, the iPhone version, the stores.

## Decisions to take first

- [x] **Sound in the first beta?** Decided 2026-12-17: **no.** Beta 1 goes out silent, so the first impressions are
  about riding, the road and the goat. The real sound pack is a second beta round, with the same people.
- [ ] **Who are the 3 or 4?** They need an **Android phone** (no iPhone yet) and a **smart trainer**. The app is only
  proven on the Tacx Neo 2T; other trainers are a bonus to learn from, so say it to them. A TV is optional.
  `[you]`

## 1. Get the main line ready `[me]`

- [x] Remove the placeholder sounds and the audio player from the build. The app is silent, and stays silent
  without a sound pack. *(done 2026-12-17)*
- [ ] Bring `feat/sound` into `main` after your click-through, so main has the plan, the script and the quiet engine.
  Push only when you say so.
- [x] A beta version number on screen: `1.2.0-beta.1`, build 3, at the bottom of Backup and privacy. *(done 2026-12-17)*
- [x] The icon (the goat in the helmet) and the name "Col du Sofa" are set on both apps. *(checked in the files;
  look at them on the phone and the TV once you install)*
- [x] Build the **public** version (`--dart-define=PUBLIC=true`): route drawing is off, because it leans on a
  volunteer-run server. Phone APK and TV APK, signed with our key. *(done 2026-12-17: `build/apk/col-du-sofa-phone.apk`
  31 MB and `col-du-sofa-tv.apk` 46 MB, version 1.2.0-beta.1, same signing key, not yet installed)*
- [ ] Check the ride works with no internet at all (weather and maps off), and that nothing crashes when the
  connection drops.

## 2. The rides that must work on your bike `[you]`

Only the checks that matter for first impressions. The full list stays in the roadmap for later.

- [ ] **Install fresh** the beta APK on your Pixel: first-time setup, the questions about weather and TV, connecting
  the Neo.
- [ ] **A free ride** of 20 minutes: connects by itself, power and cadence look right, pause, end, save.
- [ ] **A route ride** on a real climb: the slope you feel follows the screen, and the avatar pedals and stands when
  you do.
- [ ] **Coasting:** stop pedaling at the top of a descent. The Neo should keep rolling by itself. (If it does not,
  I add the coasting physics in the app.)
- [ ] **A race** against the others, once, to the end.
- [ ] **The TV:** show a ride on the TV, switch the TV off in the middle (the ride must go on), and pair again.
- [ ] **The goat and the phone on its side** for a few minutes, in the saddle: can you read the numbers, and can you
  press the pause key mid-effort?
- [ ] **One ride of 45 minutes or more**, no disconnects, the screen stays on.
- [ ] Export one ride to Strava (or Garmin) and check the time, distance and power.

Whatever fails goes onto a short fix list. I fix it before anyone else rides.

## 3. The beta kit `[me]`

- [ ] **A one-page guide for testers**, in plain words: what the app is, what is rough, which trainers work, and
  what *not* to expect (no iPhone, no sound yet).
- [ ] **Install steps with pictures:** the phone ("install unknown apps"), and the TV for those who have one.
- [ ] **A 15-minute tour** to follow: connect, a free ride, one famous climb, the TV if they have one.
- [ ] **Five questions** to answer after the first ride: what was the first thing you noticed, what was confusing,
  what did you like most, did anything break, would you ride it again.
- [ ] **A way to send the APK privately** (a link only they have). It is not put in the public repository.
- [ ] **A known-issues list** from section 2, so nobody reports the same thing twice.

## 4. Send it `[you]`

- [ ] Pick the 3 or 4 testers and ask each one if they want it.
- [ ] Send the guide and the APK. Say: it is rough, and the first impressions are what we want.
- [ ] Check in after two days. Ask the five questions in a message, or on a call.
- [ ] Collect the answers in one page. Do not fix anything until all of them are in.

## 5. After the first answers `[you + me]`

- [ ] Sort what came back: broken, confusing, missing, liked. Fix the five that matter most.
- [ ] Decide the second round: the same people, with **the real sound pack**.
- [ ] Then: more testers (10 to 20, different trainers), and after that the stores.

## Not in the beta

- iPhone, iPad and Apple TV (needs a Mac).
- The stores (Google Play, App Store).
- Real sound and the goat's voice (second round, see `docs/sound-design.md`).
- Route drawing (off in the public build).
- Anything with accounts, money or a server of our own.

## The sound, in parallel (not blocking)

Whenever you have the energy, and in your own time, the sound work goes on beside this plan. The steps are in
`docs/sound-design.md`, section 7: the listening test, the paid month, the files, and then the engine and the mix.
