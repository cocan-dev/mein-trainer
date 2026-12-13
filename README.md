# Mein Trainer

Controls a Tacx Neo 2T smart trainer from Android (and later iPhone/iPad) over
Bluetooth (FTMS, or Tacx FE-C for trainers without it). Requirements: [docs/requirements.md](docs/requirements.md). Plan: [docs/roadmap.md](docs/roadmap.md).

Version 1: connect the trainer, see power, cadence, speed, distance and moving
time, and ride with a slope you set.

Every ride is recorded on the phone as you pedal. At the end you choose whether
to save it; a saved ride can be shared as a FIT file, which Strava and Garmin
Connect accept.

A route ride shows the weather where the route starts: the sky, rain or snow, and
the wind, which the trainer feels too. It comes from
[Open-Meteo](https://open-meteo.com) ([CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)), free while the app
has no ads or subscriptions. The app sends only the place, rounded to about 10 km,
and nothing more. Without internet the ride goes on without weather.

Routes can be drawn on a map: tap points and the app finds the road between them and its hills. The map is from
[OpenFreeMap](https://openfreemap.org) (© OpenMapTiles, data from OpenStreetMap), roads are found by the
[FOSSGIS routing server](https://routing.openstreetmap.de/about.html), and heights and town search come from
Open-Meteo. Drawing needs internet and sends the tapped points to the routing server; riding a saved route does not.

## Run

With an Android phone connected over USB (USB debugging on):

```
flutter run --release
```

## Build the app

Once, make the key that signs it (it asks you for a password):

```
.\tool\make_signing_key.ps1
```

Keep a copy of the key file and the password away from the computer: an update only installs over an app signed with
the same key. Then:

```
flutter build apk --release --target-platform android-arm64
```

## Test

```
flutter analyze
flutter test
```

The tests use a simulated trainer (`test/fake_trainer.dart`); no hardware needed.

## Preview without a bike

The app in a browser, with a pretend trainer:

```
flutter build web -t tool/preview.dart --no-web-resources-cdn
python -m http.server 8765 --bind 127.0.0.1 --directory build/web
```

Add `?test` to the address for a screen with every rider movement, kind of weather
and way of riding one tap away. Add `?at=5000` to the address to begin a route ride 5 km up, on the steep part.

## License

Apache License 2.0, see [LICENSE](LICENSE). The route data in `assets/routes` is not code and has its own licences,
see [assets/routes/README.md](assets/routes/README.md).
