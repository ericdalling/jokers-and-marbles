import { expect, test } from "@playwright/test";
import type { Action, Card, Marble, Move, Snapshot } from "../src/wire";

test("join, play a host-supplied capture, and resume the same private hand", async ({ browser }) => {
  test.skip(!!process.env.JOKERS_NATIVE_FIXTURE, "Uses a simulated socket host");
  const first = await browser.newContext();
  const second = await browser.newContext();
  const room = "?room=123456#ticket=00000000-0000-4000-8000-000000000000";
  const move: Move = { cardIndex: 0, steps: [{ marble: 0, destination: { track: { _0: 8 } } }] };
  const members = [
    { id: "one", name: "One", color: 0, ready: true, isBot: false },
    { id: "two", name: "Two", color: 1, ready: true, isBot: false },
  ];
  const before: Marble[] = [
    { seat: 0, number: 0, position: { track: { _0: 7 } } },
    { seat: 1, number: 0, position: { track: { _0: 8 } } },
  ];
  const after: Marble[] = [
    { seat: 0, number: 0, position: { track: { _0: 8 } } },
    { seat: 1, number: 0, position: { start: {} } },
  ];
  const hands: Card[] = [{ standard: { rank: 1, suit: "clubs" } }, { joker: {} }];
  let revision = 7;
  let activeSeat = 0;
  const sockets = new Map<number, (payload: string) => void>();

  function snapshot(seat: number): Snapshot {
    return {
      room: { ruleset: "classic", revision, individual: true, members, invitations: [],
        seats: ["one", "two"], activeSeat, presentingMove: false,
        marbles: activeSeat === 0 ? before : after,
        lastMove: activeSeat === 0 ? undefined : { seat: 0, steps: move.steps, before, routes: [[{ track: { _0: 7 } }, { track: { _0: 8 } }]] } },
      player: members[seat].id,
      personal: { seat, hand: [hands[seat]], legalPlays: activeSeat === seat && seat === 0 ? [move] : [] },
    };
  }

  for (const [seat, context] of [first, second].entries()) {
    await context.routeWebSocket("**/game", socket => {
      socket.onMessage(message => {
        const request = JSON.parse(String(message)) as { id: string; action: Action; version: number };
        expect(request.version).toBe(1);
        const action = request.action;
        if ("join" in action || "resume" in action) {
          if ("join" in action) expect(action.join.code).toBe("123456");
          if ("resume" in action) expect(action.resume.token).toBe(`token-${seat}`);
          sockets.set(seat, payload => socket.send(payload));
          socket.send(JSON.stringify({ version: 1, requestID: request.id, token: `token-${seat}`, snapshot: snapshot(seat) }));
        } else if ("play" in action) {
          expect(action.play).toEqual({ revision: 7, move });
          revision += 1;
          activeSeat = 1;
          for (const [recipient, send] of sockets) {
            send(JSON.stringify({ version: 1, requestID: recipient === seat ? request.id : undefined,
              snapshot: snapshot(recipient) }));
          }
        }
      });
    });
  }

  const a = await first.newPage();
  const b = await second.newPage();
  for (const [index, page] of [a, b].entries()) {
    await page.goto("/" + room);
    await page.getByLabel("Your name").fill(members[index].name);
    await page.getByLabel("Color").selectOption(String(index));
    await page.getByRole("button", { name: "Join game" }).click();
    await expect(page.getByRole("heading", { name: "Your hand" })).toBeVisible();
  }
  await expect(a.getByRole("button", { name: "Joker" })).toHaveCount(0);
  await expect(b.getByRole("button", { name: "Ace of clubs" })).toHaveCount(0);
  await a.getByRole("button", { name: "Marble 1 · track hole 8", exact: true }).click();
  await a.getByRole("button", { name: "Ace of clubs · Marble 1 to track hole 9" }).click();
  await expect(b.getByText("Your turn")).toBeVisible();
  await expect(b.getByText("Marble 2 was sent to start.")).toBeVisible();
  await b.getByText("Last move route", { exact: true }).click();
  await expect(b.getByText("track hole 8 → track hole 9", { exact: true })).toBeVisible();
  await b.getByText("Marble positions", { exact: true }).click();
  await expect(b.getByText("Marble 2 · start", { exact: true })).toBeVisible();
  await b.close();
  const recovered = await second.newPage();
  await recovered.goto("/" + room);
  await expect(recovered.getByRole("button", { name: "Joker" })).toBeVisible();
  await expect(recovered.getByText("Your turn")).toBeVisible();
});
