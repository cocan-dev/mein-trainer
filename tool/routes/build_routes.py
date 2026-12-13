"""Traces each climb along the OpenStreetMap roads, adds the heights and writes it as GPX.

    python fetch_roads.py <roads folder>
    python build_routes.py <roads folder> <height tiles folder> ../../assets/routes
"""
import heapq
import json
import math
import sys

from climbs import CLIMBS
from heights import height

STEP = 20  # no two points of a route are further apart than this, in metres


def metres(a, b):
    lat = math.radians((a[0] + b[0]) / 2)
    return math.hypot((b[1] - a[1]) * 111320 * math.cos(lat), (b[0] - a[0]) * 110540)


def graph(ways, marks):
    edges, marked = {}, set()
    for way in ways:
        tags = way.get('tags', {})
        words = f"{tags.get('name', '')};{tags.get('ref', '')};{tags.get('alt_name', '')}".replace(' ', '')
        ours = any(m.replace(' ', '') in words for m in marks)
        under = tags.get('tunnel', 'no') != 'no' or tags.get('bridge', 'no') != 'no'
        points = [(p['lat'], p['lon']) for p in way['geometry']]
        for a, b in zip(points, points[1:]):
            length = metres(a, b)
            # Other roads are taken only where the climb's own road has a gap.
            cost = length if ours else length * 3
            edges.setdefault(a, []).append((b, cost, under))
            edges.setdefault(b, []).append((a, cost, under))
            if ours:
                marked.update((a, b))
    return edges, marked


def nearest(point, edges, marked):
    best = min(marked or edges, key=lambda n: metres(n, point))
    if metres(best, point) > 500:
        best = min(edges, key=lambda n: metres(n, point))
    return best, metres(best, point)


def path(edges, start, end):
    cost, came, queue = {start: 0}, {}, [(0, start)]
    while queue:
        so_far, node = heapq.heappop(queue)
        if node == end:
            break
        if so_far > cost[node]:
            continue
        for other, step, under in edges[node]:
            total = so_far + step
            if total < cost.get(other, math.inf):
                cost[other] = total
                came[other] = (node, under)
                heapq.heappush(queue, (total, other))
    if end not in came:
        raise SystemExit('no road between the ends')
    nodes, unders = [end], []
    while nodes[-1] != start:
        before, under = came[nodes[-1]]
        nodes.append(before)
        unders.append(under)
    return nodes[::-1], unders[::-1]


def fill(nodes, unders):
    """Adds points so that none are far apart, keeping which stretches are tunnels or bridges."""
    points, under_at = [nodes[0]], [False]
    for a, b, under in zip(nodes, nodes[1:], unders):
        pieces = max(1, math.ceil(metres(a, b) / STEP))
        for i in range(1, pieces + 1):
            t = i / pieces
            points.append((a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t))
            under_at.append(under)
    return points, under_at


def heights_along(folder, points, under_at):
    values = [height(folder, *p) for p in points]
    along = [0.0]
    for a, b in zip(points, points[1:]):
        along.append(along[-1] + metres(a, b))
    # The model gives the mountain above a tunnel and the valley under a bridge:
    # there the road runs straight from one end's height to the other's.
    i = 1
    while i < len(points):
        if under_at[i]:
            j = i
            while j + 1 < len(points) and under_at[j + 1]:
                j += 1
            a, b = i - 1, j
            for k in range(a + 1, b):
                t = (along[k] - along[a]) / max(1e-9, along[b] - along[a])
                values[k] = values[a] + (values[b] - values[a]) * t
            i = j
        i += 1
    return values, along[-1]


def main(roads, tiles, out):
    for cid, name, country, a, b, marks, expected in CLIMBS:
        try:
            ways = json.load(open(f'{roads}/{cid}.json', encoding='utf-8'))['elements']
        except FileNotFoundError:
            print(f'{cid}: roads not downloaded yet')
            continue
        edges, marked = graph(ways, marks)
        start, off_start = nearest(a, edges, marked)
        end, off_end = nearest(b, edges, marked)
        nodes, unders = path(edges, start, end)
        points, under_at = fill(nodes, unders)
        values, length = heights_along(tiles, points, under_at)
        own = sum(metres(x, y) for x, y in zip(nodes, nodes[1:]) if x in marked and y in marked)
        print(f'{cid}: {length / 1000:.1f} km (known {expected}), {values[0]:.0f} to {values[-1]:.0f} m, '
              f'{100 * own / length:.0f}% on its own road, ends moved {off_start:.0f} and {off_end:.0f} m')
        with open(f'{out}/{cid}.gpx', 'w', encoding='utf-8', newline='\n') as gpx:
            gpx.write('<?xml version="1.0" encoding="UTF-8"?>\n'
                      '<gpx version="1.1" creator="Mein Trainer" xmlns="http://www.topografix.com/GPX/1/1">\n'
                      f'<metadata><name>{name}</name>\n'
                      '<copyright author="OpenStreetMap contributors">'
                      '<license>https://opendatacommons.org/licenses/odbl/1-0/</license></copyright>\n'
                      '</metadata>\n'
                      f'<trk><name>{name}</name><trkseg>\n')
            for (lat, lon), ele in zip(points, values):
                gpx.write(f'<trkpt lat="{lat:.6f}" lon="{lon:.6f}"><ele>{ele:.1f}</ele></trkpt>\n')
            gpx.write('</trkseg></trk>\n</gpx>\n')


if __name__ == '__main__':
    main(*sys.argv[1:4])
