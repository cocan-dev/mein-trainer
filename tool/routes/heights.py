"""Heights from Copernicus GLO-30 tiles, one degree of latitude and longitude each."""
import math
import numpy as np
from PIL import Image

Image.MAX_IMAGE_PIXELS = None
_tiles = {}


def _tile(folder, lat, lon):
    south, west = math.floor(lat), math.floor(lon)
    name = f"{'N' if south >= 0 else 'S'}{abs(south):02d}_00_{'E' if west >= 0 else 'W'}{abs(west):03d}"
    if name not in _tiles:
        image = Image.open(f'{folder}/{name}.tif')
        tie, scale = image.tag_v2[33922], image.tag_v2[33550]
        _tiles[name] = (np.array(image, dtype=np.float32), tie[3], tie[4], scale[0], scale[1])
    return _tiles[name]


def height(folder, lat, lon):
    data, west, north, dx, dy = _tile(folder, lat, lon)
    # The value of a pixel belongs to its middle.
    x = (lon - west) / dx - .5
    y = (north - lat) / dy - .5
    h, w = data.shape
    x = min(max(x, 0), w - 1.001)
    y = min(max(y, 0), h - 1.001)
    i, j = int(x), int(y)
    fx, fy = x - i, y - j
    top = data[j, i] * (1 - fx) + data[j, i + 1] * fx
    bottom = data[j + 1, i] * (1 - fx) + data[j + 1, i + 1] * fx
    return float(top * (1 - fy) + bottom * fy)
