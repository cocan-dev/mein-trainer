"""Traces each route along the OpenStreetMap roads, adds the heights and writes it as GPX.

    python -I build_routes.py <roads folder> <height tiles folder> ../../assets/routes [route ...]
"""
import heapq
import json
import math
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from heights import height  # noqa: E402
from routes import ROUTES  # noqa: E402

STEP = 20  # no two points of a route are further apart than this, in metres
SPUR = 600  # a shorter run up a side road and back to reach a place is cut off, in metres

# Small roads are taken only when they are clearly shorter.
COSTS = {'residential': 1.2, 'unclassified': 1.05, 'service': 1.3, 'track': 1.3, 'path': 1.3}
COBBLES = {'sett', 'cobblestone', 'unhewn_cobblestone'}


def metres(a, b):
    lat = math.radians((a[0] + b[0]) / 2)
    return math.hypot((b[1] - a[1]) * 111320 * math.cos(lat), (b[0] - a[0]) * 110540)


def length_of(nodes):
    return sum(metres(a, b) for a, b in zip(nodes, nodes[1:]))


def graph(ways, marks):
    """The roads as a graph, and the places that lie on a marked road."""
    edges, marked = {}, set()
    for way in ways:
        tags = way.get('tags', {})
        words = f"{tags.get('name', '')};{tags.get('ref', '')};{tags.get('alt_name', '')}".replace(' ', '')
        ours = any(m.replace(' ', '') in words for m in marks)
        under = tags.get('tunnel', 'no') != 'no' or tags.get('bridge', 'no') != 'no'
        liking = COSTS.get(tags.get('highway'), 1)
        if tags.get('surface') in COBBLES:
            liking = 0.6  # the cobbled sectors are the point of the routes that have them
        if marks and not ours:
            liking *= 3  # other roads only where the marked one has a gap
        points = [(p['lat'], p['lon']) for p in way['geometry']]
        for a, b in zip(points, points[1:]):
            cost = metres(a, b) * liking
            edges.setdefault(a, []).append((b, cost, under))
            edges.setdefault(b, []).append((a, cost, under))
            if ours:
                marked.update((a, b))
    return edges, marked


def connected(edges):
    """The largest set of places that can all reach each other, so that no place is matched to an island of road."""
    left, best = set(edges), set()
    while len(left) > len(best):
        stack = [left.pop()]
        part = {stack[0]}
        while stack:
            for other, _, _ in edges[stack.pop()]:
                if other in left:
                    left.remove(other)
                    part.add(other)
                    stack.append(other)
        if len(part) > len(best):
            best = part
    return best


def ends_of(nodes):
    """The two places furthest apart along the length of an island."""
    nodes = list(nodes)
    flat = np.array([(lon * math.cos(math.radians(lat)), lat) for lat, lon in nodes])
    flat -= flat.mean(axis=0)
    axis = np.linalg.eigh(flat.T @ flat)[1][:, -1]
    along = flat @ axis
    a, b = nodes[int(along.argmin())], nodes[int(along.argmax())]
    return [a, b] if a[0] > b[0] else [b, a]  # from the north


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
    nodes, unders = [end], []
    while nodes[-1] != start:
        before, under = came[nodes[-1]]
        nodes.append(before)
        unders.append(under)
    return nodes[::-1], unders[::-1]


def trace(cid, edges, places):
    """The road through [places], in order."""
    usable = connected(edges)
    stops = []
    for place in places:
        stop = min(usable, key=lambda n: metres(n, place))
        if metres(stop, place) > 400:
            print(f'{cid}: {place} is {metres(stop, place):.0f} m from a road')
        stops.append(stop)
    nodes, unders = [stops[0]], []
    for start, end in zip(stops, stops[1:]):
        if start == end:
            continue
        leg, under = path(edges, start, end)
        straight = metres(start, end)
        if length_of(leg) > max(2.2 * straight, straight + 3000):
            print(f'{cid}: long way round, {length_of(leg) / 1000:.1f} km for {straight / 1000:.1f} km, '
                  f'from {start} to {end}')
        back = 0
        while back + 1 < min(len(nodes), len(leg)) and nodes[-2 - back] == leg[back + 1]:
            back += 1
        if back and length_of(leg[:back + 1]) < SPUR:
            del nodes[-back:], unders[-back:]
            leg, under = leg[back:], under[back:]
        nodes += leg[1:]
        unders += under
    return nodes, unders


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


def smoothed(along, values, reach):
    """Takes out what is shorter than [reach]: first spikes such as a roof or a tree, then the roughness."""
    grid = np.arange(0, along[-1] + STEP, STEP)
    heights = np.interp(grid, along, values)
    half = max(1, round(reach / STEP))
    for middle in (np.median, np.mean):
        windows = np.lib.stride_tricks.sliding_window_view(np.pad(heights, half, mode='edge'), 2 * half + 1)
        heights = middle(windows, axis=1)
    return np.interp(along, grid, heights)


def heights_along(folder, points, under_at, reach):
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
    if reach:
        values = smoothed(along, values, reach)
    return values, along[-1]


def main(roads, tiles, out, *wanted):
    for route in ROUTES:
        cid, name = route['id'], route['name']
        if wanted and cid not in wanted:
            continue
        try:
            ways = json.load(open(f'{roads}/{cid}.json', encoding='utf-8'))['elements']
        except FileNotFoundError:
            print(f'{cid}: roads not downloaded yet')
            continue
        edges, _ = graph(ways, route.get('marks', []))
        places = route['places'] or ends_of(connected(edges))
        nodes, unders = trace(cid, edges, places)
        points, under_at = fill(nodes, unders)
        values, length = heights_along(tiles, points, under_at, route.get('level', 0))
        rise = sum(max(0, b - a) for a, b in zip(values, values[1:]))
        print(f'{cid}: {length / 1000:.1f} km (meant {route["km"]}), {rise:.0f} m up, '
              f'{min(values):.0f} to {max(values):.0f} m')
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
    main(*sys.argv[1:])
