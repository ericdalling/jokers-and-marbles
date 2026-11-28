import { useEffect, useRef, useState, type FormEvent } from "react";
import { decodeReply, makeRequest, type Action, type Card, type Move, type Position, type Snapshot, type Step } from "./wire";

const storageKey = "jokers-seat";
const roomKey = "jokers-room";

const colors = ["Red", "Blue", "Green", "Yellow", "Purple", "Orange"];
const ranks = ["", "Ace", "2", "3", "4", "5", "6", "7", "8", "9", "10", "Jack", "Queen", "King"];

function cardName(card: Card) {
  return "joker" in card ? "Joker" : `${ranks[card.standard.rank]} of ${card.standard.suit}`;
}

function holeName(position: Position) {
  return "home" in position ? `safe base ${position.home._0 + 1}` :
    "track" in position ? `track hole ${position.track._0 + 1}` : "start";
}

function stepName({ marble, destination }: Step) {
  return `Marble ${marble + 1} to ${holeName(destination)}`;
}

const moveName = (move: Move) => move.steps.map(stepName).join(", then ") || "Discard and pass";

export default function Gameplay({ code, ticket }: { code: string; ticket: string }) {
  const [roomCode, setRoomCode] = useState(() => code || localStorage.getItem(roomKey) || "");
  const [snapshot, setSnapshot] = useState<Snapshot>();
  const [online, setOnline] = useState(false);
  const [pending, setPending] = useState(false);
  const [message, setMessage] = useState("");
  const [card, setCard] = useState<number>();
  const [marble, setMarble] = useState<number>();
  const [color, setColor] = useState(0);
  const socket = useRef<WebSocket>(null);
  const pendingID = useRef<string | undefined>(undefined);

  function send(action: Action) {
    if (socket.current?.readyState !== WebSocket.OPEN || pendingID.current) return;
    const request = makeRequest(action);
    pendingID.current = request.id;
    setPending(true);
    setMessage("");
    socket.current.send(JSON.stringify(request));
  }

  useEffect(() => {
    let stopped = false;
    let timer: number;
    let retries = 0;
    let token = window.localStorage.getItem(storageKey);
    function connect() {
      const url = new URL("/game", location.origin);
      url.protocol = url.protocol === "https:" ? "wss:" : "ws:";
      const connection = new WebSocket(url);
      socket.current = connection;
      connection.onopen = () => {
        if (stopped) return;
        if (token) send({ resume: { token } });
        else setOnline(true);
      };
      connection.onmessage = (event) => {
        if (stopped) return;
        try {
          const reply = decodeReply(event.data);
          if (reply.requestID?.toLowerCase() === pendingID.current && pendingID.current) {
            pendingID.current = undefined;
            setPending(false);
          }
          if (reply.token) {
            token = reply.token;
            window.localStorage.setItem(storageKey, token);
          }
          if (reply.snapshot) {
            retries = 0;
            setSnapshot(reply.snapshot);
            setOnline(true);
          }
          if (reply.error) {
            if (reply.error === "unauthorized" && token) {
              token = null;
              window.localStorage.removeItem(storageKey);
              setSnapshot(undefined);
              setOnline(true);
            }
            setMessage(reply.error === "staleRevision" ? "The board changed. Choose your move again." :
              reply.error === "versionMismatch" ? "This host uses a different controller version." :
              "The host declined that action. Check the room code, QR code, or selected color.");
          }
        } catch {
          setMessage("The host returned an incompatible response.");
          connection.close(1000);
        }
      };
      connection.onerror = () => connection.close();
      connection.onclose = (event) => {
        if (stopped) return;
        pendingID.current = undefined;
        setPending(false);
        setOnline(false);
        if (event.code === 4001) {
          setMessage("This seat was opened in another tab.");
          return;
        }
        timer = window.setTimeout(connect, Math.min(500 * 2 ** retries++, 8000));
      };
    }
    connect();
    return () => {
      stopped = true;
      window.clearTimeout(timer);
      socket.current?.close();
    };
  }, [storageKey]);

  useEffect(() => {
    setCard(undefined);
    setMarble(undefined);
  }, [snapshot?.room.revision]);

  const locked = !online || pending;
  const revision = snapshot?.room.revision ?? 0;
  const plays = snapshot?.personal.legalPlays ?? [];
  const lastMove = snapshot?.room.lastMove;
  const moved = new Set(lastMove?.steps.map(step => step.marble));
  const bumped = lastMove?.before.flatMap((previous, index) => {
    const current = snapshot?.room.marbles[index];
    return current && "track" in previous.position && !moved.has(index) &&
      JSON.stringify(previous.position) !== JSON.stringify(current.position)
      ? [`Marble ${index + 1} was sent to ${holeName(current.position)}.`] : [];
  }) ?? [];
  const marbles = [...new Set(plays.flatMap(move => move.steps.map(step => step.marble)))];
  const choices = plays.filter(move => (card === undefined || move.cardIndex === card) &&
    (marble === undefined || move.steps.some(step => step.marble === marble)));

  function join(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const fields = new FormData(event.currentTarget);
    const entered = String(fields.get("code"));
    setRoomCode(entered);
    window.localStorage.setItem(roomKey, entered);
    send({ join: { code: entered, ticket: ticket || undefined, name: String(fields.get("name")), color } });
  }

  return (
    <main>
      <h1>Jokers &amp; Marbles</h1>
      <p role="status">{message || (!online ? "Connecting to the host…" : pending ? "Waiting for the host…" : "")}</p>
      {!snapshot ? (
        <form onSubmit={join}>
          <fieldset disabled={locked}>
            <legend>Join room</legend>
            <label>Room code <input name="code" defaultValue={code} inputMode="numeric" pattern="[0-9]{6}" required /></label>
            <label> Your name <input name="name" maxLength={40} required /></label>
            <label> Color <select value={color} onChange={event => setColor(Number(event.target.value))}>
              {colors.map((name, index) => <option key={name} value={index}>{name}</option>)}
            </select></label>
            <button>Join game</button>
          </fieldset>
        </form>
      ) : (
        <fieldset disabled={locked}>
          <legend>Room {roomCode}</legend>
          <h2>{snapshot.room.ruleset === "voorhees" ? "Voorhees" : "Classic"}</h2>
          {snapshot.room.activeSeat === undefined ? (
            <>
              <ul>{snapshot.room.members.map(member => <li key={member.id}>
                {member.name} · {colors[member.color]} · {member.ready ? "Ready" : "Waiting"}
                {!snapshot.room.individual && member.id !== snapshot.player && !member.partner &&
                  <button onClick={() => send({ invite: { revision, recipient: member.id } })}>Invite to team</button>}
              </li>)}</ul>
              {snapshot.room.invitations.filter(invite => invite.recipient === snapshot.player).map(({ sender }) => (
                <div key={sender}>
                  {snapshot.room.members.find(member => member.id === sender)?.name} invited you to their team.
                  <button onClick={() => send({ respond: { revision, sender, accept: true } })}>Accept</button>
                  <button onClick={() => send({ respond: { revision, sender, accept: false } })}>Decline</button>
                </div>
              ))}
              {snapshot.room.members.find(member => member.id === snapshot.player)?.partner &&
                <button onClick={() => send({ unpair: { revision } })}>Leave team</button>}
              <button onClick={() => send({ ready: {
                revision, value: !snapshot.room.members.find(member => member.id === snapshot.player)?.ready
              } })}>Toggle ready</button>
            </>
          ) : (
            <>
              <p>{snapshot.room.winner !== undefined ? snapshot.room.individual ?
                `Winner: ${snapshot.room.members.find(
                  member => member.id === snapshot.room.seats[snapshot.room.winner!]
                )?.name ?? `player ${snapshot.room.winner + 1}`}` :
                `Winning team: ${snapshot.room.winner + 1}` :
                snapshot.room.presentingMove ? "Marbles moving on the host board" :
                snapshot.room.activeSeat === snapshot.personal.seat ? "Your turn" :
                `${snapshot.room.members.find(member => member.id === snapshot.room.seats[snapshot.room.activeSeat!])?.name ?? "Another player"}’s turn`
              }</p>
              {lastMove && <p>Last play: {lastMove.steps.map(stepName).join(", then ") || "Discard and pass"}</p>}
              {lastMove?.routes.some(route => route.length > 1) && (
                <details>
                  <summary>Last move route</summary>
                  <ol>
                    {lastMove.routes.map((route, index) => (
                      <li key={index}>{route.map(holeName).join(" → ")}</li>
                    ))}
                  </ol>
                </details>
              )}
              {bumped.length > 0 && <p aria-live="polite">{bumped.join(" ")}</p>}
              <h3>Your hand</h3>
              {snapshot.personal.hand.map((playingCard, index) => (
                <button key={index} aria-pressed={card === index}
                  disabled={!plays.some(move => move.cardIndex === index)}
                  onClick={() => setCard(card === index ? undefined : index)}>{cardName(playingCard)}</button>
              ))}
              <details open={marbles.length > 0 ? true : undefined}>
                <summary>Marble positions</summary>
                <ul>
                  {snapshot.room.seats.map((id, seat) => {
                    const name = snapshot.room.members.find(member => member.id === id)?.name ?? `Seat ${seat + 1}`;
                    return (
                      <li key={id}>
                        <h3>{name}</h3>
                        <ul>
                          {snapshot.room.marbles.flatMap((piece, index) => {
                            if (piece.seat !== seat) return [];
                            const label = `Marble ${index + 1} · ${holeName(piece.position)}`;
                            return [<li key={index}>{marbles.includes(index) ? (
                              <button type="button" aria-pressed={marble === index}
                                onClick={() => setMarble(marble === index ? undefined : index)}>{label}</button>
                            ) : label}</li>];
                          })}
                        </ul>
                      </li>
                    );
                  })}
                </ul>
              </details>
              {(card !== undefined || marble !== undefined) && <ul>{choices.map(move => (
                <li key={JSON.stringify(move)}>
                  <button onClick={() => send({ play: { revision, move } })}>
                    {cardName(snapshot.personal.hand[move.cardIndex])} · {moveName(move)}
                  </button>
                </li>
              ))}</ul>}
            </>
          )}
        </fieldset>
      )}
    </main>
  );
}
