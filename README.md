# Mein Trainer

Controls a Tacx Neo 2T smart trainer from Android (and later iPhone/iPad) over
Bluetooth (FTMS, or Tacx FE-C for trainers without it). Requirements: [docs/requirements.md](docs/requirements.md). Plan: [docs/roadmap.md](docs/roadmap.md).

Version 1: connect the trainer, see power, cadence, speed, distance and moving
time, and ride with a slope you set.

Every ride is recorded on the phone as you pedal. At the end you choose whether
to save it; a saved ride can be shared as a FIT file, which Strava and Garmin
Connect accept.

## Run

With an Android phone connected over USB (USB debugging on):

```
flutter run --release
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

Add `?at=5000` to the address to begin a route ride 5 km up, on the steep part.

## License

Apache License 2.0, see [LICENSE](LICENSE). The route data in `assets/routes` is not code and has its own licences,
see [assets/routes/README.md](assets/routes/README.md).
