"""Downloads the roads near each route from OpenStreetMap, once: a route already fetched is kept."""
import json
import os
import sys
import time

import requests

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from routes import ROADS, ROUTES  # noqa: E402


def query(route):
    kinds = f'["highway"~"^({route.get("kinds", ROADS)})$"]["bicycle"!="no"]'
    if island := route.get('island'):
        return (f'[out:json][timeout:120];nwr["name"="{island}"]["place"~"^(island|islet)$"];'
                f'map_to_area->.a;way(area.a){kinds};out tags geom;')
    line = ','.join(f'{lat:.4f},{lon:.4f}' for lat, lon in route['places'])
    return f'[out:json][timeout:120];way{kinds}(around:{route["reach"]},{line});out tags geom;'


def main(out, wanted):
    for route in ROUTES:
        cid = route['id']
        if os.path.exists(f'{out}/{cid}.json') or (wanted and cid not in wanted):
            continue
        for attempt in range(1, 9):
            try:
                r = requests.post('https://overpass-api.de/api/interpreter', data={'data': query(route)},
                                  headers={'User-Agent': 'route-builder/1.0'}, timeout=180)
                status = r.status_code
                ways = len(r.json()['elements']) if status == 200 else 0
            except (requests.RequestException, ValueError) as error:
                status, ways = type(error).__name__, 0
            if status == 200:
                break
            print(cid, 'answered', status, '- waiting', flush=True)
            time.sleep(min(180, 45 * attempt))
        if status != 200:
            print(cid, 'GAVE UP', flush=True)
            continue
        open(f'{out}/{cid}.json', 'wb').write(r.content)
        print(cid, len(r.content) // 1024, 'KB', ways, 'ways', flush=True)
        time.sleep(12)


if __name__ == '__main__':
    main(sys.argv[1], sys.argv[2:])
