# Neo 2T trainer app: requirements

Dated 2026-12-12.

## Goal and users

An app for Android and iPhone/iPad that controls a Tacx Neo 2T trainer.
Used by the owner and a few friends. No public store release. The source code is public from the start.

## Platforms and open tech

- Android and iPhone/iPad, from one code base where possible.
- Only open source libraries and open data. No closed map or weather services.
- Maps come from OpenStreetMap.

## Trainer and sensors

- Talks to the Neo 2T over Bluetooth using FTMS.
- Shows live power, cadence, speed, distance and time.
- Connects to a Bluetooth heart rate strap and a separate Bluetooth power meter.

## Riding modes

- **Slope ride:** you set the slope, and the trainer feels like that hill.
- **Fixed power workouts:** the trainer holds the watts the workout asks for. Ready-made library only; no builder, no file import.
- **Fitness test:** a library test that finds FTP.

## Routes and maps

The trainer slope follows the hills of the chosen route. Route sources: GPX import, drawing on OpenStreetMap,
picking a famous climb or road by name, or replaying a recorded outdoor ride.
Maps and routes are saved on the phone ahead of time, so a ride needs no internet.

## Weather

Live weather for the real place of the route: wind changes resistance, temperature lowers power goals in heat,
rain and sun are visual only. Weather is the only part that needs internet; without it the ride goes on unchanged.

## Body measurements and effort

The rider enters weight, FTP, and age or maximum heart rate. Weight makes hills feel real, workout watts are a
percent of FTP, heart rate zones come from age or maximum, and when heart rate runs too high the app lowers the
target power in small steps and says why.

## Data, privacy and offline

All data stays on the phone. No account, no server. Each ride is saved as a FIT file, moved by hand.
Everything works without internet except live weather.

## Version 1 and later

| Step | What works |
| --- | --- |
| Version 1 | Connect Neo 2T, live numbers, slope ride |
| Later, order not decided | Fixed power workouts and fitness test |
| Later, order not decided | Saving a FIT file |
| Later, order not decided | Routes with weather and body adjustments |
| Later, order not decided | Heart rate strap and power meter |

## Open questions

- What does the separate power meter do: replace the trainer's power reading, or only get recorded next to it?
- What is the order of work after version 1? (Decided: see [roadmap.md](roadmap.md).)
- iPhone apps for friends need a paid Apple developer account. Who pays, or does Android come first?
  (Decided: Android first.)
- Which open services give weather, elevation data and road finding?
- Which open source license? (Decided: Apache-2.0.)
- What is the app called?

## Decisions

- 2026-12-12: Flutter, Android first.
- 2026-12-12: the Neo 2T showed no FTMS service in the app, so Tacx FE-C over Bluetooth was added. FTMS stays for trainers that offer it.
- 2026-12-12: license is Apache-2.0.
