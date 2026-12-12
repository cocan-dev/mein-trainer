# Mein Trainer

Controls a Tacx Neo 2T smart trainer from Android (and later iPhone/iPad) over
Bluetooth (FTMS, or Tacx FE-C for trainers without it). Requirements: [docs/requirements.md](docs/requirements.md). Plan: [docs/roadmap.md](docs/roadmap.md).

Version 1: connect the trainer, see power, cadence, speed, distance and moving
time, and ride with a slope you set.

Rides are recorded on the phone. At the end you see a summary and can save or
share the ride as a FIT file, which Strava and Garmin Connect accept.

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

## License

Apache License 2.0, see [LICENSE](LICENSE).
