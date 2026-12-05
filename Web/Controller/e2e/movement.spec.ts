import { expect, test } from "@playwright/test";
import type { Marble, MovementSegment, Snapshot } from "../src/wire";

for (const reducedMotion of ["no-preference", "reduce"] as const) {
test(`a reconnect samples the active split with ${reducedMotion} motion and ignores duplicate or stale turns`, async ({ page }) => {
  test.skip(!!process.env.JOKERS_NATIVE_FIXTURE, "Uses a captured-shape socket fixture");
  await page.emulateMedia({ reducedMotion });
  await page.clock.install({ time: new Date("2025-01-01T00:00:00Z") });
  await page.clock.pauseAt(new Date("2025-01-01T00:00:05Z"));
  const track = (n: number) => ({ track: { _0: n } });
  const home = (n: number) => ({ home: { _0: n } });
  const before: Marble[] = [
    { seat: 1, number: 0, position: track(66) },
    { seat: 2, number: 0, position: track(0) },
    { seat: 0, number: 0, position: track(63) },
  ];
  const segments: MovementSegment[] = [
    { marble: 0, route: [track(66), track(67), track(0)], displacement: false, startMS: 120, durationMS: 190 },
    { marble: 1, route: [track(0), { start: {} }], displacement: true, startMS: 310, durationMS: 180 },
    { marble: 2, route: [track(63), home(0), home(1)], displacement: false, startMS: 490, durationMS: 190 },
  ];
  const snapshot: Snapshot = {
    room: { ruleset: "classic", revision: 12, individual: true, invitations: [], seats: ["a", "b", "c", "d"],
      members: ["a", "b", "c", "d"].map((id, color) => ({ id, name: id, color, ready: true, isBot: false })),
      presentingMove: true, activeSeat: 1, elapsedMoveMS: 400,
      marbles: before.map((marble, i) => ({ ...marble, position: segments[i].route.at(-1)! })),
      lastMove: { seat: 0, revision: 12, segments, durationMS: 920, before, card: { standard: { rank: 7, suit: "clubs" } },
        routes: [segments[0].route, segments[2].route], steps: [0, 2].map(i => ({ marble: i, destination: segments[i].route.at(-1)! })) } },
    personal: { seat: 1, hand: [{ joker: {} }], legalPlays: [] }, player: "b",
  };
  let publish!: (state: Snapshot) => void;
  await page.routeWebSocket("**/game", socket => {
    publish = state => socket.send(JSON.stringify({ version: 1, snapshot: state }));
    socket.onMessage(() => publish(snapshot));
  });
  await page.addInitScript(() => localStorage.setItem("jokers-seat", "fixture-seat"));
  await page.goto("/");
  await expect(page.getByText("Marbles moving on the host board")).toBeVisible();
  const board = page.getByTestId("interactive-board");
  await expect(board).toHaveAttribute("data-move-revision", "12");
  const playhead = Number(await board.getAttribute("data-move-ms"));
  expect(playhead).toBe(reducedMotion === "reduce" ? 920 : 400);
  await page.clock.runFor(300);
  const elapsed = Number(await board.getAttribute("data-move-ms"));
  expect(elapsed).toBeGreaterThanOrEqual(680);
  publish({ ...snapshot, room: { ...snapshot.room, elapsedMoveMS: 0 } });
  publish({ ...snapshot, room: { ...snapshot.room, revision: 11, presentingMove: false } });
  await page.clock.runFor(32);
  expect(Number(await board.getAttribute("data-move-ms"))).toBeGreaterThanOrEqual(elapsed);
  const distances = await board.locator('g > circle[r="20"]').evaluateAll(nodes =>
    nodes.map(node => {
      const ring = node.parentElement!.querySelector(".capture-ring")!;
      return Math.hypot(...["cx", "cy"].map(attr => Number(node.getAttribute(attr)) - Number(ring.getAttribute(attr))));
    }));
  expect(distances).toHaveLength(3);
  for (const distance of distances) expect(distance).toBeLessThan(.001);
  publish({ ...snapshot, room: { ...snapshot.room, revision: 13, presentingMove: false } });
  await expect(page.getByText("Your turn")).toBeVisible();
});
}
