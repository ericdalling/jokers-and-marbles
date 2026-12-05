import { expect, test, type Page } from "@playwright/test";
import type { Action, Move, Reply, Snapshot } from "../src/wire";

declare global {
  interface Window {
    fixtureSocket: WebSocket;
    fixtureSnapshot?: Snapshot;
  }
}

async function connect(page: Page, link: string) {
  await page.route("**/assets/*.js", route => route.abort());
  await page.goto(link);
  await page.evaluate(async () => {
    const url = new URL("/game", location.href);
    url.protocol = "ws:";
    const socket = new WebSocket(url);
    window.fixtureSocket = socket;
    socket.addEventListener("message", event => {
      const reply: Reply = JSON.parse(event.data);
      if (reply.snapshot) window.fixtureSnapshot = reply.snapshot;
    });
    await new Promise<void>((resolve, reject) => {
      socket.addEventListener("open", () => resolve(), { once: true });
      socket.addEventListener("error", () => reject(new Error("Host socket failed")), { once: true });
    });
  });
}

const current = (page: Page) => page.evaluate(() => window.fixtureSnapshot);

async function send(page: Page, action: Action) {
  const reply = await page.evaluate(async command => {
    const id = crypto.randomUUID();
    const socket = window.fixtureSocket;
    if (socket.readyState !== WebSocket.OPEN) throw new Error("Host socket is not open");
    return new Promise<Reply>((resolve, reject) => {
      const cleanup = () => {
        socket.removeEventListener("message", onMessage);
        socket.removeEventListener("close", onClose);
        clearTimeout(timeout);
      };
      const onClose = (event: CloseEvent) => {
        cleanup();
        reject(new Error("Host closed the socket (" + event.code + ")"));
      };
      const onMessage = (event: MessageEvent) => {
        const result: Reply = JSON.parse(event.data);
        if (result.requestID?.toLowerCase() !== id) return;
        cleanup();
        resolve(result);
      };
      const timeout = setTimeout(() => {
        cleanup();
        reject(new Error("Host command timed out: " + Object.keys(command)[0]));
      }, 5000);
      socket.addEventListener("message", onMessage);
      socket.addEventListener("close", onClose);
      socket.send(JSON.stringify({ version: 1, id, action: command }));
    });
  }, action);
  expect(reply.error).toBeUndefined();
  return reply;
}

function score(move: Move, snapshot: Snapshot) {
  return move.steps.reduce((total, step) => {
    if ("home" in step.destination) return total + 100 + step.destination.home._0;
    if ("start" in step.destination) return total;
    return total + ("start" in snapshot.room.marbles[step.marble].position ? 20 : 1);
  }, 0);
}

// The six headless clients exchange commands only. Keep the trace without six simultaneous screencasts.
test.use({ trace: { mode: "retain-on-failure", screenshots: false } });

test("six browser contexts play an authoritative game to victory", async ({ browser }) => {
  const link = process.env.JOKERS_NATIVE_FIXTURE;
  const rules = process.env.JOKERS_FIXTURE_RULES;
  test.skip(!link || !rules, "Requires a six-seat native simulator fixture");
  // The six-seat Voorhees trace reached turn 230 with commands still succeeding at three minutes.
  // Bound the whole match separately from its five-second command and snapshot deadlines.
  test.setTimeout(360_000);

  const url = new URL(link!);
  const code = url.searchParams.get("room")!;
  const ticket = new URLSearchParams(url.hash.slice(1)).get("ticket")!;
  const contexts = await Promise.all(Array.from({ length: 6 }, () => browser.newContext()));
  try {
    const pages = await Promise.all(contexts.map(context => context.newPage()));
    const tokens: string[] = [];
    for (const [color, page] of pages.entries()) {
      await connect(page, link!);
      const joined = await send(page, { join: { code, ticket, name: `Player ${color + 1}`, color } });
      tokens.push(joined.token!);
      expect(joined.snapshot?.room.ruleset).toBe(rules);
      const revision = joined.snapshot!.room.revision;
      await send(page, { ready: { revision, value: true } });
    }

    await expect.poll(async () => (await current(pages[0]))?.room.activeSeat).toBe(0);
    const original = (await current(pages[0]))!;
    await pages[0].close();
    pages[0] = await contexts[0].newPage();
    await connect(pages[0], link!);
    const resumed = await send(pages[0], { resume: { token: tokens[0] } });
    expect(resumed.snapshot?.player).toBe(original.player);
    expect(resumed.snapshot?.personal.hand).toEqual(original.personal.hand);

    let state = resumed.snapshot!;
    for (let turn = 0; turn < 3000 && state.room.winner === undefined; turn++) {
      if (turn % 50 === 0) console.log(rules, "turn", turn, "revision", state.room.revision);
      const actingSeat = state.room.activeSeat!;
      const version = state.room.revision;
      const active = pages[actingSeat];
      let privateState = await current(active);
      if (privateState?.room.revision !== version) {
        await expect.poll(async () => (await current(active))?.room.revision).toBe(version);
        privateState = await current(active);
      }
      expect(privateState!.personal.seat).toBe(actingSeat);
      const moves = privateState!.personal.legalPlays;
      expect(moves.length).toBeGreaterThan(0);
      const move = moves.reduce((best, option) =>
        score(option, privateState!) > score(best, privateState!) ? option : best);
      state = (await send(active, { play: { revision: version, move } })).snapshot!;
      // Stay below the production per-connection rate limit on fast CI runners.
      await new Promise(resolve => setTimeout(resolve, 8));
    }
    expect(state.room.winner).toBeDefined();
    const winningMarbles = state.room.marbles.filter(marble => marble.seat === state.room.winner);
    expect(winningMarbles).toHaveLength(5);
    expect(winningMarbles.every(marble => "home" in marble.position)).toBe(true);
  } finally {
    await Promise.all(contexts.map(context => context.close()));
  }
});
