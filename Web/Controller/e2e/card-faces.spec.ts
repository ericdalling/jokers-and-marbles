import { expect, test } from "@playwright/test";
import type { Card, Snapshot } from "../src/wire";

test("every card face loads in the production controller at phone size", async ({ page }) => {
  test.skip(!!process.env.JOKERS_NATIVE_FIXTURE, "Uses a simulated socket host");
  await page.setViewportSize({ width: 390, height: 844 });
  const suits = ["hearts", "diamonds", "clubs", "spades"] as const;
  const deck: Card[] = suits.flatMap(suit => Array.from({ length: 13 }, (_, i) => ({
    standard: { suit, rank: i + 1 },
  })));
  deck.push({ joker: {} });
  const members = Array.from({ length: 4 }, (_, color) => ({
    id: String(color), name: `Player ${color + 1}`, color, ready: true, isBot: color !== 0,
  }));
  const snapshot: Snapshot = {
    room: {
      ruleset: "classic", revision: 1, individual: true, members, invitations: [],
      seats: members.map(member => member.id), activeSeat: 0, presentingMove: false, marbles: [],
    },
    player: members[0].id,
    personal: { seat: 0, hand: deck.slice(0, 5), legalPlays: [{ cardIndex: 0, steps: [] }] },
  };
  let sendSnapshot: (() => void) | undefined;
  await page.routeWebSocket("**/game", socket => {
    sendSnapshot = () => socket.send(JSON.stringify({ version: 1, snapshot }));
    socket.onMessage(message => {
      const { id } = JSON.parse(String(message));
      socket.send(JSON.stringify({ version: 1, requestID: id, token: "card-review", snapshot }));
    });
  });
  await page.goto("/?room=123456");
  await page.getByLabel("Your name").fill("Player 1");
  await page.getByRole("button", { name: "Join game" }).click();

  const cards = page.locator(".playing-card");
  const images = cards.locator("img.card-face");
  const sources: { id: string; url: string }[] = [];
  for (let offset = 0; offset < deck.length; offset += 5) {
    const hand = deck.slice(offset, offset + 5);
    snapshot.room.revision++;
    snapshot.personal.hand = hand;
    sendSnapshot!();
    const ids = hand.map(card => "joker" in card ? "joker" : `${card.standard.suit}-${card.standard.rank}`);
    await expect.poll(() => images.evaluateAll(nodes => nodes.map(node => node.getAttribute("data-card-face")))).toEqual(ids);
    await expect.poll(() => images.evaluateAll(nodes => nodes.every(node =>
      node instanceof HTMLImageElement && node.complete && node.naturalWidth > 0))).toBe(true);
    if (offset === 0) {
      await expect(cards.first()).toBeEnabled();
      await expect(cards.nth(1)).toBeDisabled();
      await cards.first().click();
      await expect(cards.first()).toHaveAttribute("aria-pressed", "true");
    }
    sources.push(...await images.evaluateAll(nodes => nodes.map(node => ({
      id: (node as HTMLImageElement).dataset.cardFace!, url: (node as HTMLImageElement).currentSrc,
    }))));
  }
  expect(new Set(sources.map(face => face.url)).size).toBe(53);

  if (process.env.JOKERS_SCREENSHOTS) {
    // Collect the exact hydrated card URLs used by the app and display all faces at a legible size.
    await page.setViewportSize({ width: 1110, height: 675 });
    await page.evaluate(async faces => {
      const sheet = document.createElement("main");
      sheet.setAttribute("aria-label", "All card faces");
      sheet.style.cssText = "display:grid;grid-template-columns:repeat(13, 1fr);gap:10px;padding:16px;background:#261915";
      for (const face of faces) {
        const image = new Image();
        image.src = face.url;
        image.alt = face.id;
        image.style.width = "100%";
        sheet.append(image);
      }
      document.body.replaceChildren(sheet);
      await Promise.all([...sheet.querySelectorAll("img")].map(image => image.decode()));
    }, sources);
    await page.screenshot({ path: `${process.env.JOKERS_SCREENSHOTS}/card-faces-contact-sheet.png`, fullPage: true });
  }
});
