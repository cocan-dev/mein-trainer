# Building the routes

The route files in `assets/routes` are built here. Python 3 with `numpy`, `Pillow` and `requests`.

1. Road data from OpenStreetMap's Overpass service, a few small one-off queries:

   ```
   python -I fetch_roads.py <roads folder> [route ...]
   ```

2. Height tiles of Copernicus GLO-30 from <https://registry.opendata.aws/copernicus-dem/>, one file a degree, renamed
   to the corner they cover, such as `N45_00_E006.tif`. About 40 MB each; not kept in the repository.

3. The GPX files:

   ```
   python -I build_routes.py <roads folder> <tiles folder> ../../assets/routes [route ...]
   ```

To add a route, give it an entry in `routes.py` and one in `lib/routes/famous_routes.dart`, then run the three steps and
`flutter test test/famous_routes_test.dart`. The app lists a route without a file as coming soon.

These are traces of our own along public roads, not the official course of any race.
