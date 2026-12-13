# Building the climbs

The route files in `assets/routes` are built here. Python 3 with `numpy`, `Pillow` and `requests`.

1. Road data from OpenStreetMap's Overpass service, a few small one-off queries:

   ```
   python fetch_roads.py <roads folder>
   ```

2. Height tiles of Copernicus GLO-30 from <https://registry.opendata.aws/copernicus-dem/>, one file a degree, renamed
   to the corner they cover, such as `N45_00_E006.tif`. About 300 MB; not kept in the repository.

3. The GPX files:

   ```
   python build_routes.py <roads folder> <tiles folder> ../../assets/routes
   ```

To add a route, give it a line in `climbs.py` and one in `lib/routes/famous_routes.dart`, then run the three steps and
`flutter test test/famous_routes_test.dart`. The app lists a route without a file as not downloaded yet.
