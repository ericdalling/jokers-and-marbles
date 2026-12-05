import { describe, expect, it } from "vitest";
import { movementClockErrors, type Frame } from "../e2e/movement-timing";

describe("same-time movement clock comparison", () => {
  const host: Frame[] = [[1000, 100], [1264, 364], [1280, 380], [1680, 780]];
  it("does not penalize a browser frame for a host sampling gap", () => {
    expect(movementClockErrors(host, [[1133, 233], [1270, 370]], 285)).toEqual([0, 0]);
  });
  it("still detects genuine lag beyond one travel hole", () => {
    expect(movementClockErrors(host, [[1133, 101]], 285)).toEqual([132]);
  });
  it("keeps exact matches and excludes unbounded stalls and extrapolation", () => {
    expect(movementClockErrors(host, [[999, 0], [1000, 100], [1500, 600], [1680, 780], [1681, 781]], 285))
      .toEqual([0, 0]);
  });
});
