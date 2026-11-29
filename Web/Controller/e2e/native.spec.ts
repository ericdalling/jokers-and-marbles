import type { Action, Reply } from "../src/wire";
import { expect, test } from "@playwright/test";

test("native host deals a hand, accepts a move and resumes the browser seat", async ({ page }) => {
  const url = process.env.JOKERS_NATIVE_FIXTURE;
  test.skip(!url, "Requires the native iOS simulator fixture");
  test.setTimeout(60_000);
  const commands: { id: string; action: Action }[] = [];
  const replies: Reply[] = [];
  page.on("websocket", socket => {
    socket.on("framesent", ({ payload }) => {
      try { commands.push(JSON.parse(String(payload))); } catch { /* Control frame */ }
    });
    socket.on("framereceived", ({ payload }) => {
      try { replies.push(JSON.parse(String(payload))); } catch { /* Control frame */ }
    });
  });
  await page.goto(url!);
  await page.getByLabel("Your name").fill("Browser test");
  await page.getByRole("button", { name: "Join game" }).click();
  await page.getByRole("button", { name: "Toggle ready" }).click();
  await expect(page.getByRole("heading", { name: "Your hand" })).toBeVisible();

  const card = page.locator("button[aria-pressed=false]:enabled").first();
  await card.click();
  await page.getByText(/^Move options/).click();
  await page.locator(".move-list li button").first().click();
  await page.getByRole("button", { name: /^(Play selected move|Discard and pass)$/ }).first().click();
  await expect.poll(() => commands.find(command => "play" in command.action)?.id,
    { message: "The browser sent the selected move" }).toBeDefined();
  const moveID = commands.find(command => "play" in command.action)!.id.toLowerCase();
  await expect.poll(() => replies.find(reply => reply.requestID?.toLowerCase() === moveID),
    { timeout: 15_000, message: "The Swift host accepted the selected move" })
    .toMatchObject({ snapshot: { room: { lastMove: { steps: expect.any(Array) } } } });
  await expect(page.getByText(/^Last play:/)).toBeVisible({ timeout: 15_000 });
  await page.reload();
  await expect(page.getByRole("heading", { name: "Your hand" })).toBeVisible();
  await expect(page.getByRole("button", { name: "Join game" })).toHaveCount(0);
});
