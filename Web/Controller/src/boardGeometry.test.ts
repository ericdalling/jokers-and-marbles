import { describe, expect, it } from "vitest";
import { boardLayout, home, movementFrames, start, track } from "./boardGeometry";

describe("approved modular board", () => {
  it.each([3, 4, 5, 6])("keeps all holes distinct with clearance for %i pieces", seats => {
    const layout = boardLayout(seats);
    const points = Array.from({ length: seats }, (_, seat) =>
      [...track, ...home, ...start].map(hole => layout.point(seat, hole))).flat();
    expect(points).toHaveLength(seats * 27);
    for (const [index, point] of points.entries()) {
      expect(Math.max(Math.abs(point.x), Math.abs(point.y))).toBeLessThan(layout.extent);
      for (const other of points.slice(index + 1)) {
        expect(Math.hypot(point.x - other.x, point.y - other.y)).toBeGreaterThan(40);
      }
    }
    const marble = { seat: 0, number: 0, position: { track: { _0: 0 } } };
    expect(layout.marblePosition(marble)).toEqual(layout.point(0, track[7]));
    expect(layout.marblePosition(marble, { home: { _0: 0 } })).toEqual(layout.point(0, home[0]));
  });
});

it("retains every HOME hole and delays the second marble in a split move", () => {
  const layout = boardLayout(6);
  const marble = { seat: 0, number: 0, position: { track: { _0: 96 } } };
  const frames = movementFrames(layout, marble, 1, [{ marble: 0 }, { marble: 1 }], [
    [{ track: { _0: 2 } }, { track: { _0: 3 } }],
    [marble.position, { track: { _0: 97 } }, { home: { _0: 0 } }, { home: { _0: 1 } }],
  ]);
  expect(frames).toEqual([
    layout.marblePosition(marble),
    layout.marblePosition(marble),
    layout.marblePosition(marble, { track: { _0: 97 } }),
    layout.point(0, home[0]),
    layout.point(0, home[1]),
  ]);
});
