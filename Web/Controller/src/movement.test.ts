import { expect, it } from "vitest";
import { acceptSnapshot, sampleMovement } from "./movement";
import type { MovementSegment, Snapshot } from "./wire";

const track = (n: number) => ({ track: { _0: n } });
const segments: MovementSegment[] = [
  { marble: 0, startMS: 120, durationMS: 190, displacement: false, route: [track(66), track(67), track(0)] },
  { marble: 7, startMS: 310, durationMS: 180, displacement: true, route: [track(0), { start: {} }] },
  { marble: 1, startMS: 490, durationMS: 190, displacement: false, route: [track(63), { home: { _0: 0 } }, { home: { _0: 1 } }] },
];

it("samples a split and capture in host order, including mid-event catch-up", () => {
  expect(sampleMovement(segments, 0, 215)).toMatchObject({ index: 1, fraction: 0 });
  expect(sampleMovement(segments, 7, 400)?.fraction).toBe(.5);
  expect(sampleMovement(segments, 1, 400)?.fraction).toBe(0);
  expect(sampleMovement(segments, 1, 585)?.index).toBe(1);
  expect(sampleMovement(segments, 1, Infinity)?.fraction).toBe(1);
});

it("retains the current playhead on duplicate and older snapshots and catches up over a gap", () => {
  const snapshot = (revision: number) => ({ player: "one", room: { revision } } as Snapshot);
  const current = snapshot(10);
  expect(acceptSnapshot(current, snapshot(10))).toBe(current);
  expect(acceptSnapshot(current, snapshot(9))).toBe(current);
  const reconnect = snapshot(15);
  expect(acceptSnapshot(current, reconnect)).toBe(reconnect);
});
