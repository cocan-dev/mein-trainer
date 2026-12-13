import 'package:mein_trainer/routes/route_store.dart';

class MemoryRouteStore implements RouteStore {
  final routes = <String, StoredRoute>{};

  @override
  Future<List<StoredRoute>> list() async =>
      [...routes.values]..sort((a, b) => b.id.compareTo(a.id));

  @override
  Future<void> add(StoredRoute route) async => routes[route.id] = route;

  @override
  Future<void> delete(String id) async => routes.remove(id);
}
