import json, os, sys, time, requests
from climbs import CLIMBS, MARGINS
out = sys.argv[1]
for cid, name, _, a, b, _, _ in CLIMBS:
    up, across = MARGINS.get(cid, (.012, .016))
    s, n = min(a[0], b[0]) - up, max(a[0], b[0]) + up
    w, e = min(a[1], b[1]) - across, max(a[1], b[1]) + across
    query = ('[out:json][timeout:90];way["highway"~"^(primary|secondary|tertiary|unclassified|residential)$"]'
             f'({s:.4f},{w:.4f},{n:.4f},{e:.4f});out tags geom;')
    if os.path.exists(f'{out}/{cid}.json'):
        continue
    for attempt in range(1, 9):
        try:
            r = requests.post('https://overpass-api.de/api/interpreter', data={'data': query},
                              headers={'User-Agent': 'route-builder/1.0'}, timeout=150)
            status = r.status_code
        except requests.RequestException as error:
            status = type(error).__name__
        if status == 200:
            break
        print(cid, 'answered', status, '- waiting', flush=True)
        time.sleep(min(180, 45 * attempt))
    if status != 200:
        print(cid, 'GAVE UP', flush=True)
        continue
    open(f'{out}/{cid}.json', 'wb').write(r.content)
    print(cid, len(r.content) // 1024, 'KB', len(r.json()['elements']), 'ways', flush=True)
    time.sleep(12)
