# Roadmap

The order of the chapters was agreed on 2026-12-12. Weather moved before maps on 2026-12-13. The list breaks the [requirements](requirements.md) into chapters. Each chapter ends with
something that works on the bike. *(new)* marks an idea that is not in the original requirements.

## 1. Slope ride (done)

Connect the Neo 2T, see live numbers, ride with a slope.

## 2. Save rides (done)

- Every ride records itself from the first pedal stroke; you can pause, and choose at the end whether to save. *(new)*
- A History tab lists rides by month, each with a graph of its power. *(new)*
- Record the ride once per second: time, power, cadence, speed, distance, slope.
- After stopping, choose Save or Discard. Only saved rides are kept. *(new)*
- Keep recording through a dropout, and keep the data if the app or phone stops unexpectedly. *(new)*
- Pause and resume. *(new)*
- Summary at the end: time, distance, average and highest power and cadence. *(new)*
- List of past rides on the phone, with delete. *(new)*
- Save each ride as a FIT file and hand it to another app, to move it to Strava or Garmin by hand.

**Done when:** a real ride uploads to Strava with correct time, distance and power.

## 3. Heart rate and remembered devices (done)

- Connect a Bluetooth heart rate strap.
- Show heart rate on the ride screen and save it with the ride.
- Remember the trainer and strap, and connect to them when the app opens. The trainer is connected by itself once
  per launch. *(new)*
- Connecting does not start a ride: a free ride starts with one tap, a picked workout or route by itself. Changed on
  2026-12-13. *(new)*

**Done when:** opening the app and pedaling connects both, and one tap starts riding.

## 4. Rider profile

- The FTP can already be entered on the ride screen, where it colors the power by effort. *(done early)*
- Enter weight, FTP, and age or maximum heart rate.
- Show the heart rate zone while riding.
- A heavier rider feels a climb as harder.

**Done when:** the same slope feels right at your weight.

## 5. Workouts and fitness test

- Fixed power mode: the trainer holds the target watts.
- A ready-made library of workouts, with targets as a percent of FTP. No builder, no file import.
- Workout screen: current and next step, time left, target and actual power.
- Skip a step, or make the whole workout a bit easier or harder. *(new)*
- When heart rate runs too high, lower the target in small steps and say why.
- A fitness test that finds your FTP and offers to save it.

**Needs:** chapters 3 and 4. **Done when:** a full workout and a test work on the Neo 2T.

## 6. GPX routes

So far the route ride works, on your own GPX files and on famous routes built from open data: the road from
behind your rider, a map, the height profile, four women and four men to choose from, crowds, riders to chase and your
best ride. The famous list has three lengths each of easy, medium and hard.

- Import a GPX file and keep it on the phone.
- The trainer slope follows the route as you ride it.
- Smooth noisy elevation data, so the resistance does not jump. *(new)*
- Show the height profile and your position on it.

**Done when:** a route you know from outdoors feels like itself, with no internet.

## 7. Weather

- Live weather for the route's real location.
- Headwind is harder, tailwind is easier.
- Heat lowers power goals.
- Rain and sun are shown only.
- Without internet, the ride goes on unchanged.
- Weather comes from Open-Meteo: free without a key while the app has no ads or subscriptions, data under CC BY 4.0,
  named next to where it is shown. The route's location is sent rounded to about 10 km. *(new)*
- Built from design A in `docs/mockups/weather.html`, with rain, snow and hail falling and a sky that matches: sun,
  moon, clouds, fog, lightning. A tap on the card switches the weather off for the ride. *(new)*
- On a route ride there is no power goal for heat to lower, so the temperature is only shown.

**Needs:** chapter 6.

## 8. Maps

- OpenStreetMap maps, saved on the phone ahead of time.
- Draw a route by tapping points; the app finds the roads and hills. *(done)*
- Pick a famous climb or road by name.
- Record an outdoor ride and replay it on the trainer.

**Needs:** chapter 6. This is the largest chapter and may be split.

Part 1 is drawing a route. Screen designs to pick from are in `docs/mockups/draw-route.html`. Services checked on
2026-12-13:

- Map: OpenFreeMap. Free without a key; lets users save areas for offline use, up to 3,000 tiles or 50 MB a time.
- Roads: the OpenStreetMap routing server run by FOSSGIS (routing.openstreetmap.de), bicycle profile. One request a
  second, no heavy use. Its full terms page could not be read; read it before the app is given to others.
- Heights and town search: Open-Meteo, on the same terms as the weather. Heights are on a 90 m grid.
- Not used: the public BRouter server publishes no permission for apps, and tile.openstreetmap.org forbids offline use.
- Drawing sends the tapped points to the routing server, which keeps them in its logs.

To check on the phone: tapping, dragging points and the line, moving and zooming the map, and searching for a town.
The map is shown by another engine there than in the browser preview.

## 9. iPhone and iPad

- The same app on iOS.

**Needs:** a Mac or a hosted Mac build service, and a decision on the paid Apple developer account.

## Tests on the bike, at the end

Left until the whole app is built.

- Chapter 7: a headwind feels harder and a tailwind easier on the Neo 2T, and the weather on screen matches the
  weather at the route.
- Chapter 6: the drawn rider moves as you do: seated on a climb, out of the saddle when you stand, sprinting
  when you sprint, tucked when you coast.
- Chapter 6: on Mont Ventoux the resistance follows the slope shown, through a bend and on a steep stretch.
- Chapter 6: on a famous route the slopes feel like the real road's, with no sudden jumps.
- Chapter 6: a GPX file can be picked from the phone's files and is still there after restarting the app.
- Chapter 5: a full workout and the fitness test work on the Neo 2T: it holds the asked watts, and the test ends
  when you stop.
- Chapter 4: a climb feels right at your weight, and clearly easier with a much lower one saved.
- Chapter 2: a ride with a 30 second pause, to see whether Strava leaves it out of the moving time.
- Without the power supply: stop pedaling until the trainer switches off, start again, and the app connects again by
  itself with the ride intact.
- With the power supply: stop pedaling at the top of a descent. The Neo keeps its power, the speed climbs by itself, and
  the drawn rider rolls and tucks in. If it does not, the app has to work out the coasting speed itself.
- Waiting: stopped on the bike, the rider puts a foot down and does one thing after another (stands, looks around, has
  a drink), on the phone and on the TV. Pedal again and the foot comes up at once.
- The coach: start a ride and do not pedal. After about 5 seconds a few words come, in one of three looks (the goat,
  a line at the top, a big shout), then every 12 seconds or so. Stop in the middle of a ride, and on a long climb,
  and check the words fit and nothing covers a figure, on the phone and on the TV.

- Sound, on the phone alone: wind that rises with your speed and is loudest when tucked, a quiet road hum, birds at a
  slow pace, rain in the rain, a crowd in the last 7% of a route, cowbells on a steep climb (7% and more). Check that
  none of it is too loud over the noise of the trainer, and that music or a podcast playing on the phone goes on.
- Sound, with the TV: the TV plays and the phone is silent. Switch the TV off in the middle of a ride and the phone
  takes over within a second or two. Check that the TV's own volume is enough, and that the sound does not stutter
  when the picture is busy.
- Sound, riders: pass someone in a race and hear the cheer; get passed and hear the whoosh. Riders side by side must
  not set it off again and again.
- TV: with the TV off, tap "Show on TV" on the phone and ride a route. The TV comes on by itself and follows
  the ride, a pause shows on it, and ending the ride brings back its waiting screen.
- TV: switch the TV off in the middle of a ride. The ride goes on as if nothing happened.
- A race: whether the air gets noticeably lighter inside a draft zone, whether 25 seconds feels fair, and whether
  soft pedaling in the penalty box keeps the Neo awake.
- The new look, from the saddle: the numbers, Flatter and Steeper, and the word Paused can be read and pressed
  while riding.
- Hills: on a route with a real climb and a real descent, the picture changes as the legs say it should, and the
  valley on the way down stays smooth on the phone and on the TV.
- TV pairing: the real TV shows the code, the phone takes it, and the code is not asked for again on the next ride.
  A wrong code says how many tries are left, three wrong ones bring a new code, and Cancel on the TV with the
  remote works. Forget this TV on the phone, and the next ride asks for a code again.
- TV, locked: the ride, the pause and the end still arrive on the TV, with no stutter from the locking, on the
  real TV box.
- Backup key: the key screen blocks screenshots, the copy of the key is hidden from the clipboard preview and from
  other apps (Android 13 and later), and a saved backup opens on the phone and, with its key, on another phone.
- Backup key: choose a backup, paste a wrong key, then the right one from the password manager.
- Setup on a phone that was set up before: the weather and TV questions come up once.
- Report a problem: "Write the email" opens the email app on the phone with the message filled in.
- The ride screen in the look of the TV: whether the numbers can be read from the saddle over snow and a bright
  sky, and whether the round pause button is easy to hit mid-effort.

## Riding with a TV

- Route rides, free rides and workouts on an Android TV, told by the phone over wifi: with the weather,
  the riders to catch, and what the ride came to at the end. *(new, 2026-12-16)*
- A home screen on the TV: the road going by, the steps to get riding, and the ways to ride once the trainer
  is connected. *(new, 2026-12-16)*

## Sound

- Sound for every ride, from nothing but our own made sounds: the wind, the road, birds, rain, a crowd at the finish,
  cowbells on climbs, a cheer for a rider passed and a whoosh for one who passes you. The sound comes from the device
  that shows the ride: the TV while it is connected, else the phone. *(new, 2026-12-17)*
- The first beta goes out without sound. The ffmpeg placeholders and the audio player were removed on 2026-12-17.
  The real sounds come from the plan in `docs/sound-design.md`, are kept out of git, and arrive in the second beta.
- Still to do: the goat's voice for the coach's words and for riders passed; the line lists are in
  `lib/sound/goat_lines.dart` and `docs/goat-lines.md`, and the clips go in `assets/soundpack/voice`, named by the
  line's id.
- Still to do: a sound screen (on or off, volume, where it plays, the background, the crowd and the voice each
  on their own). The choices are already kept; there is only no screen for them yet.
- Still to do on iPhone: the audio session, so that the sound mixes with music there too.

## Racing

- Race a route against 23 riders, with the drafting rule of triathlon: a 12 m zone painted on the road, 25 seconds to
  pass, blue cards served in a penalty box. *(new, 2026-12-16)*
- Before the app goes to other people: check the penalty times against the official rulebooks. The World Triathlon
  ones match its own announcement; the half and full distance ones have only been read in a guide.
- The TV shows a race as the phone does: the zone, the clock, cards, the
  penalty box and the result. To check on the TV itself: that a race with all
  24 riders still draws at an even pace.

## Polish, at the end

- A design pass through the whole phone app: home screen in the look of the ride, labelled slope buttons, a clear
  pause, a route shown before it starts, named rides with a picture of the effort. *(done, 2026-12-16)*
- Connection errors in plain words: short, say what to do, with the technical text tucked away. *(done)*
- Try again by itself before showing an error. Android sometimes gives up on the first attempt
  (error 147, "connection timed out"); a second attempt works. *(done)*
- Idea, parked: a paper "field map" look, sketched in `docs/mockups/whole-app.html`. The current look stays. *(new)*

## Giving it to other people

Agreed on 2026-12-16: free and open source, nothing to pay for but the Apple and Google store accounts, no server of
our own.

- First-time setup, a pairing question on the TV and reporting a problem by email. *(done, 2026-12-16)*
- Route drawing is left out of the public version: build it with `--dart-define=PUBLIC=true`.
- Still to do: an address for reports, given to the build with `--dart-define=REPORT_EMAIL=...`.
- Still to do: a download page with install steps for the phone and the TV.
- Then: a beta with 10 to 20 cyclists on different trainers, and after it Google Play and the App Store.
- Before a company owns the app: ask Open-Meteo whether the free weather is still allowed.

## Dropped

- A separate power meter: not needed, the trainer measures power itself. Dropped on 2026-12-13.

## For every chapter

- Only open source libraries and open data.
- All data stays on the phone. No account, no server.
- Automated tests, then a check on the real trainer.
- Smooth and lightweight on the phone.

## Open questions

1. Heat lowers power goals, but a workout has no route and so no weather. Should weather apply to workouts,
   for example using where you are now, or only to route rides?
2. Too high heart rate lowers the target power. A slope or route ride has no target. Show only a warning there?
3. Should a workout be able to run on top of a route, or are they separate ways to ride?
4. What is the app called? (Decided on 2026-12-16: Col du Sofa.)
