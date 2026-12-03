import { sampleMovement } from "./movement";
import { useEffect, useLayoutEffect, useId, useRef, useState } from "react";
import { boardLayout, home, outline, start, track } from "./boardGeometry";
import type { Move, Position, Snapshot } from "./wire";

const marbleColors = ["#d83243", "#327edc", "#259351", "#dbac22", "#9756c9", "#ef7c29"];
export type Choice = { index: number; move: Move };

type Props = {
  snapshot: Snapshot;
  receivedAt: number;
  selectable: number[];
  selected?: number;
  choices: Choice[];
  preview?: number;
  previewRoutes?: Position[][];
  onMarble: (index: number) => void;
  onPreview: (index: number) => void;
  locked: boolean;
  zoom: boolean;
};

export default function GameBoard({ snapshot, receivedAt, selectable, selected, choices, preview, previewRoutes, onMarble, onPreview, locked, zoom }: Props) {
  const { room, personal } = snapshot;
  const prefix = useId();
  const region = useRef<HTMLElement>(null);
  const canvas = useRef<HTMLCanvasElement>(null);
  const [meshVisible, setMeshVisible] = useState(false);
  const board = useRef<SVGSVGElement>(null);
  const layout = boardLayout(room.seats.length, personal.seat);
  const fit = zoom ? 1 : 1.10;
  const halfWidth = layout.halfWidth * fit;
  const halfHeight = layout.halfHeight * fit;
  const [table, setTable] = useState<{ sides: boolean; width: number; height: number }>();
  const sideRails = table?.sides ?? false;
  useEffect(() => {
    const element = region.current;
    if (!element) return;
    const observer = new ResizeObserver(([{ contentRect: { width, height } }]) => {
      const font = parseFloat(getComputedStyle(document.documentElement).fontSize);
      const sidePadding = 13.5 * font;
      const rowPadding = 4.75 * font;
      const sideScale = Math.min((width - sidePadding) / (2 * halfWidth), height / (2 * halfHeight));
      const rowScale = Math.min(width / (2 * halfWidth), (height - rowPadding) / (2 * halfHeight));
      const sides = sideScale > rowScale;
      const scale = Math.max(0, sides ? sideScale : rowScale);
      const boardWidth = 2 * halfWidth * scale;
      setTable({
        sides,
        width: sides ? boardWidth + sidePadding : Math.max(boardWidth, Math.min(width, 18 * font)),
        height: 2 * halfHeight * scale + (sides ? 0 : rowPadding),
      });
    });
    observer.observe(element);
    return () => observer.disconnect();
  }, [halfWidth, halfHeight]);
  const seats = room.seats.length;
  const localSeat = personal.seat ?? 0;
  useEffect(() => {
    const controller = new AbortController();
    const element = canvas.current;
    setMeshVisible(false);
    if (element) {
      import("./boardMesh").then(({ drawBoardMesh }) => {
        if (!controller.signal.aborted) return drawBoardMesh(element, seats, localSeat, fit, controller.signal, setMeshVisible);
      }).catch(() => setMeshVisible(false));
    }
    return () => controller.abort();
  }, [seats, localSeat, fit]);
  const palette = room.seats.map(id => marbleColors[room.members.find(member => member.id === id)?.color ?? 0]);
  // Split by the seat's projected outward direction, then order each rail along
  // the board edge. Round the vectors so seats on an axis have stable ties.
  const anchors = room.seats.map((id, seat) => ({
    seat, member: room.members.find(member => member.id === id),
    x: Math.round(Math.sin(layout.angle(seat)) * 1000),
    y: -Math.round(Math.cos(layout.angle(seat)) * 1000),
  }));
  const across = sideRails ? "x" : "y";
  const along = sideRails ? "y" : "x";
  anchors.sort((a, b) => a[across] - b[across] || a[along] - b[along]);
  const split = Math.floor(anchors.length / 2);
  const rails = [anchors.slice(0, split), anchors.slice(split)];
  const activeSeat = room.presentingMove ? room.lastMove?.seat ?? room.activeSeat : room.activeSeat;
  function seatRail(index: number) {
    return <div className={`seat-rail seat-rail-${index}`}>
      {rails[index].sort((a, b) => a[along] - b[along]).map(({ seat, member }) => member && (
        <div key={member.id} className={`seat-badge color-${member.color}`}
          aria-current={seat === activeSeat ? "true" : undefined} title={member.name}>
          <span className="player-color" aria-hidden="true" />
          <span className="seat-name">{member.name}</span>
        </div>
      ))}
    </div>;
  }
  const marker = choices.find(choice => choice.index === preview);
  const last = room.lastMove;

  useLayoutEffect(() => {
    const svg = board.current;
    if (!svg || !room.presentingMove || !last?.durationMS || !last.segments) return;
    const start = receivedAt - (room.elapsedMoveMS ?? 0);
    const duration = last.durationMS;
    const motion = matchMedia("(prefers-reduced-motion: reduce)");
    const segments = last.segments;
    const routes = new Map(segments.map(segment => [segment, segment.route.map(position =>
      layout.marblePosition(room.marbles[segment.marble], position))]));
    const targets = [...new Set(segments.map(segment => segment.marble))].map(index => {
      const group = svg.querySelector<SVGGElement>(`[data-marble="${index}"]`)!;
      return { index, sphere: group.querySelector<SVGCircleElement>(".marble-sphere")!,
        origin: group.querySelector<SVGCircleElement>(".move-origin")!,
        end: group.querySelector<SVGCircleElement>(".capture-ring")!,
        trail: group.querySelector<SVGPolylineElement>(".move-route")! };
    });
    function place(node: SVGCircleElement, x: number, y: number) {
      node.setAttribute("cx", String(x));
      node.setAttribute("cy", String(y));
    }
    function paint(ms: number) {
      for (const target of targets) {
        const sample = sampleMovement(segments, target.index, ms);
        if (!sample) continue;
        const path = routes.get(sample.segment)!;
        const a = path[sample.index], b = path[sample.index + 1];
        const x = a.x + (b.x - a.x) * sample.fraction;
        const y = a.y + (b.y - a.y) * sample.fraction;
        place(target.sphere, x, y);
        place(target.origin, path[0].x, path[0].y);
        place(target.end, path[path.length - 1].x, path[path.length - 1].y);
        target.trail.setAttribute("points", [...path.slice(0, sample.index + 1), { x, y }]
          .map(point => `${point.x},${point.y}`).join(" "));
      }
    }
    let handle = 0;
    function tick() {
      const ms = motion.matches ? duration : Math.min(duration, performance.now() - start);
      paint(ms);
      svg!.dataset.moveMs = String(Math.round(ms));
      if (ms < duration) handle = requestAnimationFrame(tick);
    }
    tick();
    return () => {
      cancelAnimationFrame(handle);
      paint(duration);
      delete svg.dataset.moveMs;
    };
  }, [last?.revision, room.presentingMove]);

  const destinations = new Map<string, { x: number; y: number; index: number }>();
  for (const choice of choices) {
    const step = choice.move.steps[0];
    const piece = step && room.marbles[step.marble];
    if (!piece) continue;
    const point = layout.marblePosition(piece, step.destination);
    const key = `${point.x},${point.y}`;
    if (!destinations.has(key)) destinations.set(key, { ...point, index: choice.index });
  }

  return (
    <section ref={region} className="board-region" aria-label="Game board">
      <div className="board-table" data-side-rails={sideRails}
        style={table && { width: table.width, height: table.height }}>
        {seatRail(0)}
        <div className="board-viewport">
          <canvas ref={canvas} className="board-mesh" aria-hidden="true" data-visible={meshVisible} />
          <svg ref={board} data-move-revision={last?.revision} data-testid="interactive-board" className="game-board" viewBox={`${-halfWidth} ${-halfHeight} ${halfWidth * 2} ${halfHeight * 2}`}>
            <title>Marble board</title>
            <defs>
              <pattern id={`${prefix}-maple`} width="620" height="270" patternUnits="userSpaceOnUse">
                <image href={new URL("../assets/maple.jpg", import.meta.url).href} width="620" height="270" preserveAspectRatio="xMidYMid slice" />
              </pattern>
              <radialGradient id={`${prefix}-hole`} cx="50%" cy="68%" r="72%">
                <stop offset="0" stopColor="#6c4828" /><stop offset="1" stopColor="#1c100a" />
              </radialGradient>
              {marbleColors.map((color, index) => (
                <radialGradient id={`${prefix}-marble-${index}`} key={color} cx="32%" cy="25%" r="72%">
                  <stop offset="0" stopColor="#fff" /><stop offset=".28" stopColor={color} />
                  <stop offset=".72" stopColor={color} /><stop offset="1" stopColor="#15101a" />
                </radialGradient>
              ))}
            </defs>
            {room.seats.map((id, seat) => (
              <g key={id} className="board-piece" transform={`rotate(${layout.angle(seat) * 180 / Math.PI}) translate(${-layout.centerX} ${-layout.centerY})`}>
                {!meshVisible && <path className="piece-edge" d={outline} transform="translate(0 11)" />}
                {(!meshVisible || seat === activeSeat) && (
                  <path d={outline} fill={meshVisible ? "none" : `url(#${prefix}-maple)`}
                    stroke={seat === activeSeat ? "#ffdb85" : "#a87440"} strokeWidth={seat === activeSeat ? 7 : 4} />
                )}
                {[...track, ...home, ...start].map(({ x, y }, index) => (
                  <circle key={index} cx={x} cy={y} r="18" fill={meshVisible ? "none" : `url(#${prefix}-hole)`} stroke={index < track.length ? "#775631" : palette[seat]} strokeWidth={index < track.length ? 2 : 5} />
                ))}
              </g>
            ))}
            <text className="board-wordmark" textAnchor="middle" x="0" y="14">Jokers &amp; Marbles</text>
            {marker && previewRoutes?.map((route, index) => {
              const piece = room.marbles[marker.move.steps[index].marble];
              const points = route.map(position => layout.marblePosition(piece, position));
              return <polyline className="move-route" key={index} points={points.map(point => `${point.x},${point.y}`).join(" ")} />;
            })}
            {room.marbles.map((marble, index) => {
              const current = layout.marblePosition(marble);
              const color = room.members.find(member => member.id === room.seats[marble.seat])?.color ?? 0;
              const canSelect = !locked && selectable.includes(index);
              const sample = sampleMovement(last?.segments ?? [], index, Infinity);
              const points = sample?.segment.route.map(position => layout.marblePosition(marble, position));
              const label = `Marble ${index + 1} · ${"start" in marble.position ? "start" : "home" in marble.position ? "safe base" : `track hole ${marble.position.track._0 + 1}`}`;
              return (
                <g key={index} data-marble={index} className={canSelect ? "marble-target" : undefined} role={canSelect ? "button" : undefined}
                  aria-label={canSelect ? label : undefined} aria-pressed={canSelect ? selected === index : undefined}
                  tabIndex={canSelect ? 0 : undefined}
                  onClick={canSelect ? () => onMarble(index) : undefined}
                  onKeyDown={canSelect ? event => {
                    if (event.key === "Enter" || event.key === " ") { event.preventDefault(); onMarble(index); }
                  } : undefined}>
                  <circle cx={current.x} cy={current.y} r="26" fill="transparent" />
                  {canSelect && <circle className={selected === index ? "selected-ring" : "marble-ring"} cx={current.x} cy={current.y} r="24" />}
                  {points && <>
                    <polyline className="move-route" points={points.map(p => `${p.x},${p.y}`).join(" ")} />
                    <circle className="marble-ring move-origin" cx={points[0].x} cy={points[0].y} r="24" />
                    <circle className="capture-ring" cx={points[points.length - 1].x} cy={points[points.length - 1].y} r="24" />
                  </>}
                  <circle className="marble-sphere" cx={current.x} cy={current.y} r="20" fill={`url(#${prefix}-marble-${color})`} stroke="#21130b" strokeWidth="2" />
                </g>
              );
            })}
            {[...destinations.values()].map(({ x, y, index }) => (
              <circle role="button" tabIndex={0} aria-label="Preview legal destination" className="move-destination"
                key={`${x},${y}`} cx={x} cy={y} r="25"
                onClick={() => onPreview(index)} onKeyDown={event => {
                  if (event.key === "Enter" || event.key === " ") { event.preventDefault(); onPreview(index); }
                }} />
            ))}
          </svg>
        </div>
        {seatRail(1)}
      </div>
    </section>
  );
}
