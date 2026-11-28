import { expect, test } from "@playwright/test";

test("native host deals a hand, accepts a move and resumes the browser seat", async ({ page }) => {
  const url = process.env.JOKERS_NATIVE_FIXTURE;
  test.skip(!url, "Requires the native iOS simulator fixture");
  await page.goto(url!);
  await page.getByLabel("Your name").fill("Browser test");
  await page.getByRole("button", { name: "Join game" }).click();
  await page.getByRole("button", { name: "Toggle ready" }).click();
  await expect(page.getByRole("heading", { name: "Your hand" })).toBeVisible();

  const card = page.locator("button[aria-pressed=false]:enabled").first();
  await card.click();
  const move = page.getByRole("listitem").getByRole("button").first();
  await move.click();
  await expect(page.getByText(/^Last play:/)).toBeVisible();
  await page.reload();
  await expect(page.getByRole("heading", { name: "Your hand" })).toBeVisible();
  await expect(page.getByRole("button", { name: "Join game" })).toHaveCount(0);
});
