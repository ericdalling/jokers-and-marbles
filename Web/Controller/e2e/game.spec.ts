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
    { id: "three", name: "Three", color: 2, ready: true, isBot: true },
    { id: "four", name: "Four", color: 3, ready: true, isBot: true },
    { id: "five", name: "Five", color: 4, ready: true, isBot: true },
    { id: "six", name: "Six", color: 5, ready: true, isBot: true },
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
  const fillerCards: Card[] = [
    { standard: { rank: 7, suit: "hearts" } }, { standard: { rank: 9, suit: "diamonds" } },
    { standard: { rank: 11, suit: "clubs" } }, { standard: { rank: 13, suit: "spades" } },
  ];
  const parked: Marble[] = members.flatMap((_, seat) => Array.from({ length: 5 }, (_, number) =>
    ({ seat, number, position: { start: {} } })).filter(piece => seat > 1 || piece.number > 0));
  let revision = 7;
  let activeSeat = 0;
  let seatCount = 4;
  const sockets = new Map<number, (payload: string) => void>();

  function snapshot(seat: number): Snapshot {
    return {
      room: { ruleset: "classic", revision, individual: true, members: members.slice(0, seatCount), invitations: [],
        seats: members.slice(0, seatCount).map(member => member.id), activeSeat, presentingMove: false,
        marbles: [...(activeSeat === 0 ? before : after), ...parked.filter(piece => piece.seat < seatCount)],
        lastMove: activeSeat === 0 ? undefined : { seat: 0, steps: move.steps, before, routes: [[before[0].position, after[0].position]], segments: before.map((piece, marble) => ({ marble, displacement: marble === 1, route: [piece.position, after[marble].position], startMS: 120 + marble * 95, durationMS: marble === 1 ? 180 : 95 })) } },
      player: members[seat].id,
      personal: { seat, hand: [hands[seat], ...fillerCards], legalPlays: activeSeat === seat && seat === 0 ? [move] : [] },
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
        } else if ("preview" in action) {
          expect(action.preview).toEqual({ revision, index: 0 });
          socket.send(JSON.stringify({ version: 1, requestID: request.id,
            routes: [[{ track: { _0: 7 } }, { track: { _0: 8 } }]] }));
        } else if ("play" in action) {
          expect(action.play).toEqual({ revision, move });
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
  const card = a.getByRole("button", { name: "Ace of clubs", exact: true });
  for (const [name,width,height] of [["phone-portrait",390,844],["phone-landscape",844,390],["tablet-portrait",820,1180],["tablet-landscape",1180,820]] as const) {
    await a.setViewportSize({width,height});
    await expect(card).toHaveAttribute("aria-pressed", "false");
    const before = await card.boundingBox();
    expect(before!.height).toBeGreaterThanOrEqual(44);
    await expect.poll(async () => card.locator(".card-face").evaluate(face =>
      new DOMMatrix(getComputedStyle(face).transform).b)).toBeLessThan(-0.1);
    await card.click();
    await expect(card).toHaveAttribute("aria-pressed","true");
    await expect.poll(async () => card.locator(".card-face").evaluate(face => {
      const transform = new DOMMatrix(getComputedStyle(face).transform);
      return Math.abs(transform.b) < 0.001 && transform.f <= -7.9;
    })).toBe(true);
    const after = await card.boundingBox();
    expect(after?.height).toBe(before?.height);
    expect(after!.y + after!.height).toBeLessThanOrEqual(height);
    if (process.env.JOKERS_SCREENSHOTS) await a.screenshot({path: `${process.env.JOKERS_SCREENSHOTS}/selected-${name}.png`});
    await card.click();
  }
  await card.click();
  await expect(a.getByRole("button", { name: "Preview legal destination" })).toHaveCount(1);
  await card.click();
  await a.getByRole("button", { name: "Marble 1 · track hole 8", exact: true }).click();
  await expect(card).toBeEnabled();
  await a.getByRole("button", { name: "Preview legal destination" }).click();
  await expect(a.locator(".move-route")).toHaveCount(1);
  if (process.env.JOKERS_VERIFY_MESH) {
    await expect(a.locator(".board-mesh")).toHaveAttribute("data-visible", "true", { timeout: 15_000 });
  }
  for (const count of [4, 5, 6]) {
    revision++;
    seatCount = count;
    sockets.get(0)?.(JSON.stringify({ version: 1, snapshot: snapshot(0) }));
    await expect(a.locator(".board-piece")).toHaveCount(count);
    await expect(a.locator(".seat-badge")).toHaveCount(count);
    for (const [name, width, height] of [
      ["iphone-portrait", 390, 844], ["iphone-landscape", 844, 390],
      ["ipad-portrait", 820, 1180], ["ipad-landscape", 1180, 820], ["desktop", 1440, 900],
    ] as const) {
      await a.setViewportSize({ width, height });
      const board = await a.getByTestId("interactive-board").boundingBox();
      const hand = await card.boundingBox();
      expect(board?.height).toBeGreaterThan(100);
      expect(hand!.y + hand!.height).toBeLessThanOrEqual(height);
      await expect(a.locator('.seat-badge[aria-current="true"]')).toHaveText("One");
      await expect.poll(() => a.locator(".board-region").evaluate(region => {
        const board = region.querySelector(".board-viewport")!.getBoundingClientRect();
        const labels = Array.from(region.querySelectorAll(".seat-badge"), label => label.getBoundingClientRect());
        const overlaps = (a: DOMRect, b: DOMRect) =>
          a.left < b.right && b.left < a.right && a.top < b.bottom && b.top < a.bottom;
        const bounds = region.getBoundingClientRect();
        return labels.every((label, i) => !overlaps(label, board) &&
          labels.slice(i + 1).every(other => !overlaps(label, other)) &&
          label.left >= bounds.left && label.right <= bounds.right &&
          label.top >= bounds.top && label.bottom <= bounds.bottom);
      })).toBe(true);
      if (process.env.JOKERS_SCREENSHOTS) {
        if (process.env.JOKERS_VERIFY_MESH) {
          await expect(a.locator(".board-mesh")).toHaveAttribute("data-visible", "true", { timeout: 15_000 });
        }
        await a.screenshot({ path: `${process.env.JOKERS_SCREENSHOTS}/${name}-${count}-seats.png` });
      }
    }
  }
  await a.setViewportSize({ width: 390, height: 844 });
  revision++;
  const longNames = snapshot(0);
  longNames.room.members = longNames.room.members.map(member => ({
    ...member, name: member.name + " With A Very Long Player Name",
  }));
  sockets.get(0)?.(JSON.stringify({ version: 1, snapshot: longNames }));
  await expect(a.locator('.seat-badge[aria-current="true"]')).toHaveText(longNames.room.members[0].name);
  await expect(a.locator('.seat-badge[aria-current="true"]')).toHaveAttribute("title", longNames.room.members[0].name);
  expect(await a.locator(".seat-name").evaluateAll(labels => labels.some(label => label.scrollWidth > label.clientWidth))).toBe(true);
  if (process.env.JOKERS_SCREENSHOTS) {
    await a.screenshot({ path: `${process.env.JOKERS_SCREENSHOTS}/long-names-active.png` });
  }
  revision++;
  sockets.get(0)?.(JSON.stringify({ version: 1, snapshot: snapshot(0) }));
  await card.click();
  await a.getByRole("button", { name: "Preview legal destination" }).click();
  await a.getByRole("button", { name: "Play selected move" }).click();
  await expect(b.getByText("Your turn")).toBeVisible();
  await expect(b.getByText("Marble captured")).toBeVisible();
  if (process.env.JOKERS_SCREENSHOTS) {
    await b.setViewportSize({ width: 390, height: 844 });
    await b.screenshot({ path: `${process.env.JOKERS_SCREENSHOTS}/iphone-capture.png` });
  }
  await b.close();
  const recovered = await second.newPage();
  await recovered.goto("/" + room);
  await expect(recovered.getByRole("button", { name: "Joker" })).toBeVisible();
  await expect(recovered.getByText("Your turn")).toBeVisible();
});
