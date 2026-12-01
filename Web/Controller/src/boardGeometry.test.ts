import { describe, expect, it } from "vitest";
import { boardLayout, home, movementFrames, start, track } from "./boardGeometry";

describe("approved modular board", () => {
  it.each([3, 4, 5, 6])("keeps all holes distinct with clearance for %i pieces", seats => {
    const layout = boardLayout(seats);
    const points = Array.from({ length: seats }, (_, seat) =>
      [...track, ...home, ...start].map(hole => layout.point(seat, hole))).flat();
    expect(points).toHaveLength(seats * 27);
    for (const [index, point] of points.entries()) {
      expect(Math.abs(point.x)).toBeLessThan(layout.halfWidth);
      expect(Math.abs(point.y)).toBeLessThan(layout.halfHeight);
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

it.each([4, 5, 6])("keeps every route and marble on the canonical holes for %i seats", seats => {
  const layout = boardLayout(seats);
  const trackLength = seats * track.length;
  for (let seat = 0; seat < seats; seat++) {
    const marble = { seat, number: 0, position: { start: {} } };
    for (let i = 0; i < 5; i++) {
      expect(layout.marblePosition({ ...marble, number: i })).toEqual(layout.point(seat, start[i]));
      expect(layout.marblePosition(marble, { home: { _0: i } })).toEqual(layout.point(seat, home[i]));
    }
    expect(layout.marblePosition(marble, { track: { _0: seat * track.length } })).toEqual(layout.point(seat, track[7]));
  }
  const marble = { seat: 0, number: 0, position: { start: {} } };
  for (let i = 0; i < trackLength; i++) {
    const a = layout.marblePosition(marble, { track: { _0: i } });
    const b = layout.marblePosition(marble, { track: { _0: (i + 1) % trackLength } });
    const distance = Math.hypot(a.x - b.x, a.y - b.y);
    expect(distance).toBeGreaterThan(40);
    expect(distance).toBeLessThan(95);
  }
});
