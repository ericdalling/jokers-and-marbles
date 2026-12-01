import assemblies from "../../../Sources/GameCore/Resources/board-assemblies.json";
import master from "../../../docs/design/modular-board-v1.svg?raw";
import type { Marble, Position } from "./wire";

export type Point = { x: number; y: number };

export const outline = master.match(/<path d="([^"]+)"/)?.[1] ?? "";
const holes = Array.from(master.matchAll(/<circle cx="([^"]+)" cy="([^"]+)"/g),
  ([, x, y]) => ({ x: Number(x), y: Number(y) }));
if (!outline || holes.length !== 27) throw new Error("Invalid approved board drawing");
export const track = holes.slice(0, 17);
export const home = holes.slice(17, 22);
export const start = holes.slice(22);

export function boardLayout(seats: number, localSeat = 0) {
  const legacyExtent = 970 / (2 * Math.sin(Math.PI / 3)) + 225;
  const assembly = assemblies[String(seats) as keyof typeof assemblies] ?? {
    centerX: 634, centerY: 485 / Math.tan(Math.PI / 3) + 193,
    halfWidth: legacyExtent, halfHeight: legacyExtent,
  };
  const { centerX, centerY } = assembly;
  const angle = (seat: number) => Math.PI + (seat - localSeat) * 2 * Math.PI / seats;

  function point(piece: number, hole: Point): Point {
    const x = hole.x - centerX;
    const y = hole.y - centerY;
    const radians = angle(piece);
    return {
      x: x * Math.cos(radians) - y * Math.sin(radians),
      y: x * Math.sin(radians) + y * Math.cos(radians),
    };
  }

  function marblePosition(marble: Marble, position: Position = marble.position) {
    if ("start" in position) return point(marble.seat, start[marble.number]);
    if ("home" in position) return point(marble.seat, home[position.home._0]);
    const shifted = position.track._0 + 7;
    return point(Math.floor(shifted / 17) % seats, track[shifted % 17]);
  }

  return { ...assembly, angle, marblePosition, point };
}

export function movementFrames(layout: ReturnType<typeof boardLayout>, marble: Marble, index: number,
  steps: { marble: number }[], routes: Position[][]) {
  if (!steps.some(step => step.marble === index)) return undefined;
  let point = layout.marblePosition(marble);
  const frames = [point];
  steps.forEach((step, stepIndex) => {
    const route = routes[stepIndex] ?? [];
    const distance = Math.max(1, route.length - 1);
    for (let offset = 1; offset <= distance; offset++) {
      if (step.marble === index && route[offset]) point = layout.marblePosition(marble, route[offset]);
      frames.push(point);
    }
  });
  return frames;
}
