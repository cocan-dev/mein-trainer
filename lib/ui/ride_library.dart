import 'package:flutter/foundation.dart';

import '../rides/ride.dart';
import '../rides/ride_store.dart';
import '../settings/rider_profile.dart';
import '../settings/settings_store.dart';

/// The rides on this phone and what the rider has said about themselves, read
/// once and shared by both tabs.
class RideLibrary extends ChangeNotifier {
  RideLibrary(this.store, this._settings);

  final RideStore store;
  final SettingsStore _settings;

  /// Newest first; null until read for the first time.
  List<Ride>? rides;

  /// Colors the power graphs; null when never entered.
  int? ftp;
  RiderProfile profile = const RiderProfile();

  bool failed = false;
  bool _disposed = false;

  Ride? get lastSaved => rides?.where((ride) => ride.saved).firstOrNull;

  Future<void> refresh() async {
    try {
      final found = await store.list();
      final watts = await _settings.readFtp();
      final rider = await _settings.readProfile();
      rides = found;
      ftp = watts;
      profile = rider;
      failed = false;
    } catch (error) {
      debugPrint('Reading the rides failed: $error');
      failed = true;
    }
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
