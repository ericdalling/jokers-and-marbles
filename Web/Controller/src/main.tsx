import { createRoot } from "react-dom/client";

function Controller() {
  return (
    <main>
      <h1>Jokers &amp; Marbles</h1>
      <p role="status">Browser gameplay requires a compatible host.</p>
    </main>
  );
}

const root = document.getElementById("root");
if (!root) throw new Error("Missing controller root");

createRoot(root).render(<Controller />);
