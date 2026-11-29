import type { FormEvent } from "react";
import type { Action, Snapshot } from "./wire";

const colors = ["Red", "Blue", "Green", "Yellow", "Purple", "Orange"];

export function JoinRoom({ code, locked, color, choose, submit }: {
  code: string; locked: boolean; color: number; choose: (color: number) => void;
  submit: (event: FormEvent<HTMLFormElement>) => void;
}) {
  return (
    <form className="join-room" onSubmit={submit}>
      <fieldset disabled={locked}>
        <legend>Join room</legend>
        <img src={new URL("../assets/game-icon.png", import.meta.url).href} alt="" className="join-icon" />
        <label>Room code
          <input name="code" defaultValue={code} inputMode="numeric" pattern="[0-9]{6}" required />
        </label>
        <label>Your name<input name="name" autoComplete="nickname" maxLength={40} required /></label>
        <label className="color-input">Color
          <span className={`player-color color-${color}`} aria-hidden="true" />
          <select value={color} onChange={event => choose(Number(event.target.value))}>
            {colors.map((name, index) => <option key={name} value={index}>{name}</option>)}
          </select>
        </label>
        <button className="primary-action">Join game</button>
      </fieldset>
    </form>
  );
}

export function Lobby({ snapshot, connected, send }: {
  snapshot: Snapshot; connected?: string[]; send: (action: Action) => void;
}) {
  const { room, player } = snapshot;
  const local = room.members.find(member => member.id === player);
  const status = (id: string, ready: boolean) =>
    connected && !connected.includes(id) ? "Disconnected" : ready ? "Ready" : "Getting ready";
  return (
    <section className="room-lobby" aria-label="Game lobby">
      <div className="lobby-heading">
        <h2>{room.ruleset === "voorhees" ? "Voorhees House Rules" : "Classic Rules"}</h2>
        <span>{room.members.length} of 6 players · {room.individual ? "Individual" : "Teams"}</span>
      </div>
      <ul className="lobby-players">
        {room.members.map(member => (
          <li key={member.id}>
            <span className={`player-color color-${member.color}`} aria-label={colors[member.color]} />
            <div><strong>{member.name}{member.id === player ? " (you)" : ""}</strong>
              <small>{status(member.id, member.ready)}</small></div>
            {!room.individual && member.id !== player && !member.partner && !local?.partner && (
              <button onClick={() => send({ invite: { revision: room.revision, recipient: member.id } })}>Invite to team</button>
            )}
          </li>
        ))}
      </ul>
      {room.invitations.filter(invite => invite.recipient === player).map(({ sender }) => (
        <div className="team-invitation" key={sender}>
          <p>{room.members.find(member => member.id === sender)?.name} invited you to their team.</p>
          <button onClick={() => send({ respond: { revision: room.revision, sender, accept: true } })}>Accept</button>
          <button onClick={() => send({ respond: { revision: room.revision, sender, accept: false } })}>Decline</button>
        </div>
      ))}
      <div className="lobby-actions">
        {local?.partner && <button onClick={() => send({ unpair: { revision: room.revision } })}>Leave team</button>}
        <button aria-label="Toggle ready" aria-pressed={local?.ready ?? false} className="primary-action"
          onClick={() => send({ ready: { revision: room.revision, value: !local?.ready } })}>
          {local?.ready ? "Ready · tap to change" : "I’m ready"}
        </button>
      </div>
    </section>
  );
}
