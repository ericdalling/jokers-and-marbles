import { useEffect, useId, useRef, useState } from "react";
import { boardLayout, home, movementFrames, outline, start, track } from "./boardGeometry";
import type { Move, Position, Snapshot } from "./wire";

const marbleColors = ["#d83243", "#327edc", "#259351", "#dbac22", "#9756c9", "#ef7c29"];
export type Choice = { index: number; move: Move };

type Props = {
  snapshot: Snapshot;
  selectable: number[];
  selected?: number;
  choices: Choice[];
  preview?: number;
  previewRoutes?: Position[][];
  onMarble: (index: number) => void;
  onPreview: (index: number) => void;
  locked: boolean;
};

export default function GameBoard({ snapshot, selectable, selected, choices, preview, previewRoutes, onMarble, onPreview, locked }: Props) {
  const { room, personal } = snapshot;
  const prefix = useId();
  const canvas = useRef<HTMLCanvasElement>(null);
  const [meshVisible, setMeshVisible] = useState(false);
  const [zoom, setZoom] = useState(false);
  const [animated, setAnimated] = useState<number>();
  const [seen, setSeen] = useState(room.lastMove?.revision);
  const layout = boardLayout(room.seats.length, personal.seat);
  const extent = layout.extent * (zoom ? 0.82 : 0.95);
  const seats = room.seats.length;
  const localSeat = personal.seat ?? 0;
  useEffect(() => {
    const controller = new AbortController();
    const element = canvas.current;
    setMeshVisible(false);
    if (element) {
      import("./boardMesh").then(({ drawBoardMesh }) => {
        if (!controller.signal.aborted) return drawBoardMesh(element, seats, localSeat, extent, controller.signal, setMeshVisible);
      }).catch(() => setMeshVisible(false));
    }
    return () => controller.abort();
  }, [seats, localSeat, extent]);
  const palette = room.seats.map(id => marbleColors[room.members.find(member => member.id === id)?.color ?? 0]);
  const marker = choices.find(choice => choice.index === preview);
  const last = room.lastMove;

  useEffect(() => {
    if (last?.revision === undefined || last.revision === seen) return;
    setSeen(last.revision);
    if (!room.presentingMove || matchMedia("(prefers-reduced-motion: reduce)").matches) return;
    setAnimated(last.revision);
  }, [last?.revision, room.presentingMove, seen]);

  const showingMove = room.presentingMove && animated === last?.revision;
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
    <section className="board-region" aria-label="Game board">
      <canvas ref={canvas} className="board-mesh" aria-hidden="true" data-visible={meshVisible} />
      <svg data-testid="interactive-board" className="game-board" viewBox={`${-extent} ${-extent} ${extent * 2} ${extent * 2}`}>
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
          <g key={id} className="board-piece" transform={`rotate(${layout.angle(seat) * 180 / Math.PI}) translate(-634 ${-layout.centerY})`}>
            {!meshVisible && <path className="piece-edge" d={outline} transform="translate(0 11)" />}
            {(!meshVisible || seat === room.activeSeat) && (
              <path d={outline} fill={meshVisible ? "none" : `url(#${prefix}-maple)`}
                stroke={seat === room.activeSeat ? "#ffdb85" : "#a87440"} strokeWidth={seat === room.activeSeat ? 7 : 4} />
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
          const original = last?.before[index];
          const points = showingMove && last && original
            ? movementFrames(layout, original, index, last.steps, last.routes) : undefined;
          const captured = showingMove && !points && last?.before[index] &&
            JSON.stringify(last.before[index].position) !== JSON.stringify(marble.position);
          const label = `Marble ${index + 1} · ${"start" in marble.position ? "start" : "home" in marble.position ? "safe base" : `track hole ${marble.position.track._0 + 1}`}`;
          return (
            <g key={index} className={canSelect ? "marble-target" : undefined} role={canSelect ? "button" : undefined}
              aria-label={canSelect ? label : undefined} aria-pressed={canSelect ? selected === index : undefined}
              tabIndex={canSelect ? 0 : undefined}
              onClick={canSelect ? () => onMarble(index) : undefined}
              onKeyDown={canSelect ? event => {
                if (event.key === "Enter" || event.key === " ") { event.preventDefault(); onMarble(index); }
              } : undefined}>
              <circle cx={current.x} cy={current.y} r="26" fill="transparent" />
              {canSelect && <circle className={selected === index ? "selected-ring" : "marble-ring"} cx={current.x} cy={current.y} r="24" />}
              {captured && <circle className="capture-ring" cx={current.x} cy={current.y} r="27" />}
              {points && points.length > 1 ? (
                <circle key={last?.revision} r="20" fill={`url(#${prefix}-marble-${color})`}>
                  <animateTransform attributeName="transform" type="translate"
                    dur={`${Math.max(0.24, (points.length - 1) * 0.065)}s`}
                    fill="freeze" values={points.map(point => `${point.x} ${point.y}`).join(";")} />
                </circle>
              ) : <circle cx={current.x} cy={current.y} r="20" fill={`url(#${prefix}-marble-${color})`} stroke="#21130b" strokeWidth="2" />}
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
      <button className="board-zoom" type="button" aria-pressed={zoom} onClick={() => setZoom(!zoom)}>{zoom ? "Fit board" : "Zoom board"}</button>
    </section>
  );
}
