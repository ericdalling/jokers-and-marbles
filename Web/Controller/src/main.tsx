import { useState } from "react";
import Gameplay from "./Gameplay";
import { createRoot } from "react-dom/client";

function Controller() {
  const token = new URLSearchParams(location.hash.slice(1)).get("probe");
  const [status, setStatus] = useState("");
  const [busy, setBusy] = useState(false);

  function runProbe(credential: string) {
    setBusy(true);
    setStatus("Connecting to the host…");
    const socket = new WebSocket(new URL("/probe", location.href.replace(/^http/, "ws")));
    const timeout = window.setTimeout(() => socket.close(), 5000);
    let confirmed = false;
    socket.onopen = () => socket.send(credential);
    socket.onmessage = ({ data }) => {
      try {
        const result = JSON.parse(data);
        if (Number.isInteger(result.revision) && Number.isInteger(result.nextSeat) &&
            Array.isArray(result.steps) && result.steps.length > 0) {
          confirmed = true;
          setStatus(`Host confirmed a legal move at revision ${result.revision}.`);
        }
      } catch {
        confirmed = false;
      } finally {
        socket.close();
      }
    };
    socket.onclose = () => {
      window.clearTimeout(timeout);
      setBusy(false);
      if (!confirmed) setStatus("The host did not confirm the test. Check the network and rescan the QR code.");
    };
  }

  return (
    <main>
      <h1>Jokers &amp; Marbles</h1>
      {token ? (
        <>
          <button type="button" disabled={busy} onClick={() => runProbe(token)}>Test host connection</button>
          <p role="status">{status}</p>
        </>
      ) : <p role="status">Browser gameplay requires a compatible host.</p>}
    </main>
  );
}

const root = document.getElementById("root");
if (!root) throw new Error("Missing controller root");

const room = new URLSearchParams(location.search).get("room") ?? "";
const ticket = new URLSearchParams(location.hash.slice(1)).get("ticket") ?? "";
createRoot(root).render(location.port === "8766" || room ? <Gameplay code={room} ticket={ticket} /> : <Controller />);
