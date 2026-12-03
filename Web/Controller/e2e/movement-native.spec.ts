import { execFile, spawn } from "node:child_process";
import { mkdir, open, readFile, stat, writeFile } from "node:fs/promises";
import { once } from "node:events";
import { promisify } from "node:util";
import { expect, test } from "@playwright/test";
import type { Reply } from "../src/wire";

const run = promisify(execFile);
type Frame = [wallMS: number, moveMS: number];
declare global { interface Window { movementSamples: Record<number, Frame[]> } }

test("native board and two browser layouts sample the same live movement", async ({ browser }) => {
  const dir = process.env.JOKERS_CAPTURE_DIR;
  test.skip(!dir, "Requires a live simulator capture");
  test.setTimeout(120_000);
  await mkdir(dir!, { recursive: true });
  const pages = await Promise.all([{ width: 390, height: 844 }, { width: 1180, height: 820 }]
    .map(viewport => browser.newPage({ viewport, recordVideo: { dir: dir!, size: viewport } })));
  const latest: Reply[] = [];
  for (const [i, page] of pages.entries()) {
    await page.addInitScript(() => {
      window.movementSamples = {};
      // Record when React actually updates the board, without a second animation-frame loop.
      const observer = new MutationObserver(() => {
        const svg = document.querySelector<SVGElement>("[data-move-ms][data-move-revision]");
        if (!svg) return;
        const { moveRevision, moveMs } = svg.dataset;
        const frames = window.movementSamples[Number(moveRevision)] ??= [];
        const elapsed = Number(moveMs);
        if (frames[frames.length - 1]?.[1] !== elapsed) frames.push([Date.now(), elapsed]);
      });
      observer.observe(document, {
        subtree: true, childList: true, attributes: true,
        attributeFilter: ["data-move-ms", "data-move-revision"],
      });
    });
    page.on("websocket", socket => socket.on("framereceived", ({ payload }) => {
      const reply: Reply = JSON.parse(String(payload));
      if (reply.snapshot) latest[i] = reply;
    }));
    await page.goto(process.env.JOKERS_NATIVE_FIXTURE!);
    await page.getByLabel("Your name").fill(i ? "Tablet" : "Phone");
    await page.getByLabel("Color").selectOption(String(i));
    await page.getByRole("button", { name: "Join game" }).click();
    await page.getByLabel("Toggle ready").click();
  }
  // Start the simulator recording before issuing the first play command.
  // Wall-clock brackets accompany the videos so screenshots can be correlated
  // without treating the three independent media time origins as identical.
  const recordingStart = Date.now();
  const hostVideo = dir + "/host.mp4";
  const recorder = spawn("xcrun", ["simctl", "io", process.env.JOKERS_CAPTURE_DEVICE!, "recordVideo",
    "--codec=h264", hostVideo], { stdio: ["ignore", "pipe", "pipe"] });
  const finished = once(recorder, "exit");
  let recorderLog = "";
  for (const stream of [recorder.stdout, recorder.stderr]) {
    stream.on("data", chunk => { recorderLog += chunk; });
  }
  const videoSize = () => stat(hostVideo).then(info => info.size, () => 0);
  let captured = false;
  try {
    await expect.poll(async () => {
      if (recorder.exitCode !== null || recorder.signalCode !== null) {
        throw new Error("Simulator recorder exited before capture: " + recorderLog);
      }
      return recorderLog.toLowerCase().includes("recording started") || await videoSize() > 0;
    }, { message: "Simulator recorder never signaled readiness or wrote video", timeout: 15000 }).toBe(true);
    const recordingReady = Date.now();
    for (let turn = 0; turn < 16; turn++) {
      await expect.poll(() => latest.findIndex(reply => !!reply.snapshot?.personal.legalPlays.length)).toBeGreaterThanOrEqual(0);
      const actor = latest.findIndex(reply => !!reply.snapshot?.personal.legalPlays.length);
      const page = pages[actor];
      const plays = latest[actor].snapshot!.personal.legalPlays;
      const play = plays.find(move => move.steps.length) ?? plays[0];
      await page.locator(".playing-card").nth(play.cardIndex).click();
      await page.getByText(/^Move options/).click();
      await page.locator(".move-list li button").first().click();
      const confirm = page.getByRole("button", { name: /^(Play selected move|Discard and pass)$/ }).first();
      const previous = latest[actor].snapshot!.room.revision;
      await confirm.click();
      await expect.poll(() => latest[actor].snapshot!.room.revision).toBeGreaterThan(previous);
      const move = latest[actor].snapshot!.room.lastMove;
      if (!move?.segments?.length) continue;
      const revision = move.revision!;
      const capture = async (name: string, action: () => Promise<unknown>) => {
        const begin = Date.now();
        await action();
        return { name, begin, end: Date.now() };
      };
      const exposures = await Promise.all([
        capture("host", () => run("xcrun", ["simctl", "io", process.env.JOKERS_CAPTURE_DEVICE!, "screenshot", dir + "/host.png"])),
        ...pages.map((p, i) => capture(i ? "tablet" : "phone", () => p.screenshot({ path: dir + (i ? "/tablet.png" : "/phone.png") }))),
      ]);
      const file = process.env.JOKERS_CAPTURE_CACHE + "/move-" + revision + ".json";
      await expect.poll(() => readFile(file, "utf8").catch(() => "")).not.toBe("");
      const host: Frame[] = JSON.parse(await readFile(file, "utf8"));
      const clients = await Promise.all(pages.map(p => p.evaluate(r => window.movementSamples[r] ?? [], revision)));
      const toleranceMS = 95; // One canonical travel hole.
      const errors = clients.map(frames => frames.flatMap(([wall, ms]) => {
        if (!host.length || wall < host[0][0] || wall > host[host.length - 1][0]) return [];
        const nearest = host.reduce((a, b) => Math.abs(a[0] - wall) <= Math.abs(b[0] - wall) ? a : b);
        return [Math.abs(nearest[1] - ms)];
      }));
      await writeFile(dir + "/timing.json", JSON.stringify({ move, toleranceMS, recordingStart, recordingReady, exposures, host, clients, errors }, null, 2));
      for (const [i, error] of errors.entries()) {
        expect(error.length, `Client ${i}: ${clients[i].length} browser samples, ${host.length} host samples`).toBeGreaterThan(1);
        expect(Math.max(...error)).toBeLessThanOrEqual(toleranceMS);
      }
      captured = true;
      break;
    }
    if (!captured) throw new Error("No movement captured in sixteen human turns");
    if (recorder.exitCode !== null || recorder.signalCode !== null) {
      throw new Error("Simulator recorder exited during capture: " + recorderLog);
    }
  } finally {
    recorder.kill("SIGINT");
    await finished;
    for (const [i, page] of pages.entries()) {
      const video = page.video()!;
      await page.close();
      await video.saveAs(dir + (i ? "/tablet.webm" : "/phone.webm"));
      await video.delete();
    }
  }
  // A startup message alone does not prove the simulator produced a movie.
  expect(await videoSize()).toBeGreaterThan(1024);
  const movie = await open(hostVideo, "r");
  try {
    const header = Buffer.alloc(8);
    await movie.read(header, 0, header.length, 0);
    expect(header.toString("ascii", 4)).toBe("ftyp");
  } finally {
    await movie.close();
  }
});
