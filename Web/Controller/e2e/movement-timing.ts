export type Frame = [wallMS: number, moveMS: number];

// Reconstruct the sampled native presentation clock, not what was displayed
// between frames. Reject extrapolation and don't compare across long stalls.
export function movementClockErrors(host: Frame[], browser: Frame[], maxHostGapMS: number) {
  return browser.flatMap(([wall, elapsed]) => {
    const index = host.findIndex(frame => frame[0] >= wall);
    if (index < 0) return [];
    const [end, endElapsed] = host[index];
    if (end === wall) return [Math.abs(endElapsed - elapsed)];
    if (!index) return [];
    const [start, startElapsed] = host[index - 1];
    if (end - start > maxHostGapMS) return [];
    const expected = startElapsed + (endElapsed - startElapsed) * (wall - start) / (end - start);
    return [Math.abs(expected - elapsed)];
  });
}
