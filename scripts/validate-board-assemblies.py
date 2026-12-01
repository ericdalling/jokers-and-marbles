#!/usr/bin/env python3
"""Check the actual approved SVG and GLB footprints against the shared transforms."""
from itertools import combinations
from math import ceil, dist
import json
from pathlib import Path
import struct
import xml.etree.ElementTree as ET

from shapely.affinity import rotate, translate
from shapely.geometry import Point, Polygon
from shapely.ops import unary_union
from svgpathtools import parse_path

ROOT = Path(__file__).resolve().parents[1]


def read_mesh():
    data = (ROOT / "Assets/Approved/Models/master-piece.glb").read_bytes()
    length = struct.unpack_from("<I", data, 12)[0]
    asset = json.loads(data[20:20 + length])
    binary = data[28 + length:]

    def accessor(index, row):
        descriptor = asset["accessors"][index]
        view = asset["bufferViews"][descriptor["bufferView"]]
        start = view.get("byteOffset", 0) + descriptor.get("byteOffset", 0)
        end = start + descriptor["count"] * struct.calcsize(row)
        return struct.iter_unpack(row, binary[start:end])

    def primitive(node):
        return asset["meshes"][node["mesh"]]["primitives"][0]

    def vertices(node):
        return [(634 + x * 1000, 176 - y * 1000)
                for x, y, _ in accessor(primitive(node)["attributes"]["POSITION"], "<fff")]

    nodes = {node["name"]: node for node in asset["nodes"] if "mesh" in node}
    wood = nodes["maple body"]
    points = vertices(wood)
    indices = list(accessor(primitive(wood)["indices"], "<I"))
    facets = (Polygon([points[vertex] for (vertex,) in indices[i:i + 3]])
              for i in range(0, len(indices), 3))
    footprint = unary_union([face for face in facets if face.area > 1e-9])
    recesses = [Polygon(vertices(nodes[f"recess {i:02d}"])).bounds for i in range(27)]
    return footprint, [((x0 + x1) / 2, (y0 + y1) / 2) for x0, y0, x1, y1 in recesses]


def read_svg():
    svg = ET.parse(ROOT / "docs/design/modular-board-v1.svg")
    outline = parse_path(svg.find(".//{*}path").attrib["d"])
    samples = (segment.point(i / 1000) for segment in outline for i in range(1000))
    footprint = Polygon([(p.real, p.imag) for p in samples])
    holes = [(float(hole.attrib["cx"]), float(hole.attrib["cy"])) for hole in svg.findall(".//{*}circle")]
    return footprint, holes


def validate():
    svg, holes = read_svg()
    mesh, recesses = read_mesh()
    assert len(holes) == 27
    assert all(dist(a, b) < 0.001 for a, b in zip(holes, recesses, strict=True))
    assert all(svg.covers(Point(*hole).buffer(18)) for hole in holes)
    assemblies = json.loads((ROOT / "Sources/GameCore/Resources/board-assemblies.json").read_text())
    assert set(assemblies) == {"4", "5", "6"}
    for count, assembly in assemblies.items():
        seats = int(count)
        center_x, center_y = assembly["centerX"], assembly["centerY"]

        def project(shape, seat):
            return rotate(translate(shape, -center_x, -center_y), 180 + 360 * seat / seats, origin=(0, 0))

        half_width, half_height = assembly["halfWidth"], assembly["halfHeight"]
        if seats == 4:
            assert half_width == half_height

        for footprint in [svg, mesh]:
            pieces = [project(footprint, seat) for seat in range(seats)]
            for piece in pieces:
                left, top, right, bottom = piece.bounds
                # Fit the outline as well as the outline stroke and fallback edge shading.
                assert ceil(max(abs(left), abs(right))) + 18 <= half_width
                assert ceil(max(abs(top), abs(bottom))) + 18 <= half_height
            for a, b in combinations(pieces, 2):
                assert a.intersection(b).area < 1e-8, f"{seats}: wood overlap"
            for seat, piece in enumerate(pieces):
                neighbor = (seat + 1) % seats
                # Sub-unit tolerance for the two different tessellations of the same curves.
                assert piece.distance(pieces[neighbor]) < 0.1, f"{seats}: seam gap at {seat}"
                exit_hole = project(Point(*holes[16]), seat)
                entry_hole = project(Point(*holes[0]), neighbor)
                assert 40 < exit_hole.distance(entry_hole) < 95, f"{seats}: discontinuous track at {seat}"
        print(f"{seats} seats: GLB/SVG alignment, outline fit, seams and route crossings pass")


if __name__ == "__main__":
    validate()
