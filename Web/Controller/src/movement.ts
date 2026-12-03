import type { MovementSegment, Snapshot } from "./wire";

export function acceptSnapshot<T extends Snapshot>(current: T | undefined, next: T) {
  if (current?.player === next.player && current.room.revision >= next.room.revision) return current;
  return next;
}

// Positions remain in canonical board coordinates until the renderer projects them.
export function sampleMovement(segments: MovementSegment[], marble: number, elapsed: number) {
  const own = segments.filter(segment => segment.marble === marble);
  const segment = own.filter(step => step.startMS <= elapsed).pop() ?? own[0];
  if (!segment || segment.route.length < 2) return;
  const progress = Math.max(0, Math.min(1, (elapsed - segment.startMS) / segment.durationMS));
  const distance = progress * (segment.route.length - 1);
  const index = Math.min(segment.route.length - 2, Math.floor(distance));
  return { segment, index, fraction: distance - index };
}
