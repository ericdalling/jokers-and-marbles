import { execFile, spawn } from "node:child_process";
import { copyFile, mkdir, mkdtemp, open, readFile, rm, stat, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { once } from "node:events";
import { promisify } from "node:util";
import { expect, test } from "@playwright/test";
import type { MovementSegment, Reply } from "../src/wire";
import { movementClockErrors, type Frame } from "./movement-timing";

const run = promisify(execFile);
declare global { interface Window { movementSamples: Record<number, Frame[]> } }

// Keep the action/DOM trace and the two browser videos, but don't simultaneously
// screencast both pages again for the trace while the simulator is recording.
test.use({ trace: { mode: "retain-on-failure", screenshots: false } });

test("native board and two browser layouts sample the same live movement", async ({ browser }) => {
  const dir = process.env.JOKERS_CAPTURE_DIR;
  test.skip(!dir, "Requires a live simulator capture");
  test.setTimeout(240_000);
  await mkdir(dir!, { recursive: true });
  const pages = await Promise.all([{ width: 390, height: 844 }, { width: 1180, height: 820 }]
    .map(viewport => browser.newPage({ viewport, reducedMotion: "no-preference",
      recordVideo: { dir: dir!, size: { width: Math.round(viewport.width / 2), height: Math.round(viewport.height / 2) } } })));
  const latest: Reply[] = [];
  let queueTVFrames: ((room: NonNullable<Reply["snapshot"]>["room"]) => void) | undefined;
  const deliveries: Map<number, { frameWallMS: number; observerWallMS: number; hostElapsedMS: number }>[] =
    pages.map(() => new Map());
  for (const [i, page] of pages.entries()) {
    // CDP supplies the browser's network timestamp, independent of React's
    // render loop and of delays delivering the event to the test process.
    const cdp = await page.context().newCDPSession(page);
    let wallOffsetMS: number | undefined;
    const gameSockets = new Set<string>();
    cdp.on("Network.webSocketCreated", ({ requestId, url }) => {
      if (new URL(url).pathname === "/game") gameSockets.add(requestId);
    });
    cdp.on("Network.webSocketClosed", ({ requestId }) => gameSockets.delete(requestId));
    cdp.on("Network.requestWillBeSent", ({ timestamp, wallTime }) => {
      wallOffsetMS = (wallTime - timestamp) * 1000;
    });
    cdp.on("Network.webSocketFrameReceived", ({ requestId, timestamp, response }) => {
      if (!gameSockets.has(requestId) || response.opcode !== 1 || wallOffsetMS === undefined) return;
      const room = (JSON.parse(response.payloadData) as Reply).snapshot?.room;
      const revision = room?.lastMove?.revision;
      if (!room?.presentingMove || revision === undefined || deliveries[i].has(revision)) return;
      queueTVFrames?.(room);
      deliveries[i].set(revision, {
        frameWallMS: timestamp * 1000 + wallOffsetMS,
        observerWallMS: Date.now(),
        hostElapsedMS: room.elapsedMoveMS ?? 0,
      });
    });
    await cdp.send("Network.enable");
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
  // Let both actual game boards mount before testing motion. The mesh draws after the
  // lobby transitions, so don't measure the initial renderer startup as motion.
  await Promise.all(pages.map(page => expect(page.getByTestId("interactive-board")).toBeVisible()));
  const device = process.env.JOKERS_CAPTURE_DEVICE!;
  const isTV = process.env.DEVICE === "tv";
  const baseline = dir + "/host-before.png";
  await run("xcrun", ["simctl", "io", device, "screenshot", baseline], { timeout: 45_000 });
  if (isTV) await run(process.env.JOKERS_VERIFY_TV_BOARD!, [baseline]);
  // Start the simulator recording before issuing the first play command.
  // Wall-clock brackets accompany the videos so screenshots can be correlated
  // without treating the three independent media time origins as identical.
  const recordingStart = Date.now();
  const hostVideo = dir + "/host.mp4";
  const videoSize = () => stat(hostVideo).then(info => info.size, () => 0);
  const recorder = isTV ? undefined : spawn("xcrun", ["simctl", "io", device, "recordVideo",
    "--codec", "h264", hostVideo], { stdio: ["ignore", "pipe", "pipe"] });
  const finished = recorder && once(recorder, "exit");
  let recorderLog = "";
  if (recorder) {
    for (const stream of [recorder.stdout, recorder.stderr]) {
      stream.on("data", chunk => { recorderLog += chunk; });
    }
  }
  // tvOS can deliver real framebuffer screenshots while its video encoder stays silent.
  // Keep the acquisition brackets and preserve the observed spacing in the encoded movie.
  const framesDir = await mkdtemp(join(tmpdir(), "movement-frames-"));
  type TVFrame = { file: string; begin: number; end: number; revision?: number };
  const tvFrames: TVFrame[] = [];
  const frameProbes = new Map<number, Promise<PromiseSettledResult<void>[]>>();
  let frameIndex = 0;
  async function captureTVFrame(revision?: number) {
    const file = "frame-" + frameIndex++ + ".jpg";
    const begin = Date.now();
    await run("xcrun", ["simctl", "io", device, "screenshot", "--type=jpeg", join(framesDir, file)], { timeout: 15000 });
    tvFrames.push({ file, begin, end: Date.now(), revision });
  }
  async function playHumanTurn() {
    const activeClient = () => latest.findIndex(({ snapshot }) => snapshot && !snapshot.room.presentingMove &&
      snapshot.room.activeSeat === snapshot.personal.seat && snapshot.personal.legalPlays.length > 0);
    await expect.poll(activeClient, { timeout: 15000 }).toBeGreaterThanOrEqual(0);
    const actor = activeClient();
    const page = pages[actor];
    const { room, personal } = latest[actor].snapshot!;
    const plays = personal.legalPlays;
    // Seeded setup includes one-hole releases. Prefer an ordinary multi-hole travel
    // from an established board instead of measuring during startup.
    const score = (move: (typeof plays)[number]) => {
      const card = personal.hand[move.cardIndex];
      const rank = "standard" in card ? card.standard.rank : 0;
      return move.steps.reduce((total, { marble, destination }) => {
        const from = room.marbles[marble].position;
        return total + ("track" in from && ("track" in destination || "home" in destination)
          ? (rank === 1 ? 1 : rank <= 10 ? rank : 10) : 1);
      }, 0);
    };
    const play = [...plays].sort((a, b) => score(b) - score(a))[0];
    await page.locator(".playing-card").nth(play.cardIndex).click();
    await page.getByText(/^Move options/).click();
    const choices = plays.filter(move => move.cardIndex === play.cardIndex);
    await page.locator(".move-list li button").nth(choices.indexOf(play)).click();
    const confirm = page.getByRole("button", { name: /^(Play selected move|Discard and pass)$/ }).first();
    const previous = latest[actor].snapshot!.room.revision;
    await confirm.click();
    await expect.poll(() => latest[actor].snapshot!.room.revision).toBeGreaterThan(previous);
    const move = latest[actor].snapshot!.room.lastMove;
    return { move, room, personal };
  }
  let captured = false;
  try {
    // A stationary tvOS framebuffer can leave the simulator recorder waiting for
    // its first frame. Drive a real opening turn before requiring recorder readiness.
    // This warm-up is excluded; the measured move still starts only after readiness.
    if (isTV) {
      await playHumanTurn();
      await captureTVFrame();
      await captureTVFrame();
      // The simctl process can outlive the entire move. Sample three phases of
      // an actual travel segment and verify completion timestamps and pixels below.
      queueTVFrames = room => {
        const move = room.lastMove;
        const revision = move?.revision;
        if (revision === undefined || frameProbes.has(revision) || frameProbes.size >= 3 ||
          !latest.some(reply => reply.snapshot?.personal.seat === move?.seat)) return;
        const segment = move?.segments?.filter(step => !step.displacement && step.route.length >= 4)
          .reduce<MovementSegment | undefined>(
            (longest, step) => !longest || step.durationMS > longest.durationMS ? step : longest, undefined);
        if (!segment) return;
        const elapsed = room.elapsedMoveMS ?? 0;
        const offsets = [0, 0.35, 0.7].map(fraction =>
          Math.max(35, segment.startMS + fraction * segment.durationMS - elapsed - 90));
        frameProbes.set(revision, Promise.allSettled(offsets.map(async delay => {
          await new Promise<void>(resolve => setTimeout(resolve, delay));
          await captureTVFrame(revision);
        })));
      };
    }
    await expect.poll(async () => {
      if (recorder && (recorder.exitCode !== null || recorder.signalCode !== null)) {
        throw new Error("Simulator recorder exited before capture: " + recorderLog);
      }
      if (isTV) return tvFrames.length >= 2;
      return recorderLog.toLowerCase().includes("recording started") || await videoSize() > 0;
    }, { message: "Simulator recorder never signaled readiness or wrote video", timeout: 45000 }).toBe(true);
    const recordingReady = Date.now();
    const tvCaptureAttempts: { revision: number; first: number; last: number;
      captures: TVFrame[]; inWindow: number; distinct: boolean; failedProbes: number }[] = [];
    for (let turn = 0; turn < 24; turn++) {
      const { move, room, personal } = await playHumanTurn();
      if (!move || move.seat !== personal.seat || move.revision === room.lastMove?.revision ||
        !move.segments?.some(step => step.route.length >= 4)) continue;
      const revision = move.revision!;
      if (isTV && !frameProbes.has(revision)) continue;
      const capture = async (name: string, action: () => Promise<unknown>) => {
        const begin = Date.now();
        await action();
        return { name, begin, end: Date.now() };
      };
      const file = process.env.JOKERS_CAPTURE_CACHE + "/move-" + revision + ".json";
      await expect.poll(() => readFile(file, "utf8").catch(() => "")).not.toBe("");
      const host: Frame[] = JSON.parse(await readFile(file, "utf8"));
      const clients = await Promise.all(pages.map(p => p.evaluate(r => window.movementSamples[r] ?? [], revision)));
      const toleranceMS = 95; // One canonical travel hole.
      // Compare the presentation clocks at the same wall time. Actual
      // framebuffer motion is verified separately below, never interpolated.
      const maxHostSampleGapMS = toleranceMS * 3;
      const errors = clients.map(frames => movementClockErrors(host, frames, maxHostSampleGapMS));
      const timing = {
        move, toleranceMS, maxHostSampleGapMS, recordingStart, recordingReady, host, clients, errors,
        browserDeliveries: deliveries.map(delivery => delivery.get(revision) ?? null),
      };
      await writeFile(dir + "/timing.json", JSON.stringify(timing, null, 2));
      for (const [i, error] of errors.entries()) {
        expect(error.length, `Client ${i}: ${clients[i].length} browser samples, ${host.length} host samples`).toBeGreaterThan(1);
        expect(Math.max(...error)).toBeLessThanOrEqual(toleranceMS);
      }
      if (isTV) {
        const first = host[0][0], last = host[host.length - 1][0];
        const results = await frameProbes.get(revision)!;
        const captures = tvFrames.filter(frame => frame.revision === revision);
        // An invocation merely overlapping the move doesn't prove when the
        // framebuffer was read. Require the entire acquisition to be in-window.
        const duringMove = captures.filter(frame => frame.begin >= first && frame.end <= last);
        const images = await Promise.all(duringMove.map(frame => readFile(join(framesDir, frame.file))));
        const distinct = images.some(image => !image.equals(images[0]));
        tvCaptureAttempts.push({ revision, first, last, captures, inWindow: duringMove.length, distinct,
          failedProbes: results.filter(result => result.status === "rejected").length });
        await writeFile(dir + "/tv-capture-attempts.json", JSON.stringify(tvCaptureAttempts, null, 2));
        // Retain samples even when they fail so slow/stale screenshots are diagnosable.
        for (const frame of captures) {
          await copyFile(join(framesDir, frame.file), join(dir!, "move-" + revision + "-" + frame.file));
        }
        if (duringMove.length < 2 || !distinct) {
          if (tvCaptureAttempts.length < 3) continue;
          throw new Error("Apple TV did not deliver two different in-window framebuffer captures on any of three timed turns");
        }
      }
      // Videos cover the timed move. Take supporting stills afterward so screenshot processing
      // doesn't compete with rendering during the measurement window.
      const exposures = await Promise.all([
        capture("host", () => run("xcrun", ["simctl", "io", device, "screenshot", dir + "/host.png"])),
        ...pages.map((p, i) => capture(i ? "tablet" : "phone", () => p.screenshot({ path: dir + (i ? "/tablet.png" : "/phone.png") }))),
      ]);
      if (isTV) await run(process.env.JOKERS_VERIFY_TV_BOARD!, [dir + "/host.png"]);
      await writeFile(dir + "/timing.json", JSON.stringify({ ...timing, exposures }, null, 2));
      captured = true;
      break;
    }
    if (!captured) throw new Error("No multi-hole human movement with complete capture evidence in 24 turns");
    if (recorder && (recorder.exitCode !== null || recorder.signalCode !== null)) {
      throw new Error("Simulator recorder exited during capture: " + recorderLog);
    }
  } finally {
    queueTVFrames = undefined;
    recorder?.kill("SIGINT");
    await finished;
    if (isTV) {
      await Promise.all(frameProbes.values());
      tvFrames.sort((a, b) => a.end - b.end);
      await writeFile(dir + "/host-frames.json", JSON.stringify(tvFrames));
      if (tvFrames.length >= 2) {
        const list = tvFrames.flatMap((frame, i) => {
          const next = tvFrames[i + 1];
          return next ? ["file " + frame.file, "duration " + (next.end - frame.end) / 1000] : ["file " + frame.file];
        });
        await writeFile(join(framesDir, "frames.txt"), list.join("\n") + "\n");
        await run("ffmpeg", ["-v", "error", "-f", "concat", "-safe", "1", "-i", join(framesDir, "frames.txt"),
          "-fps_mode", "vfr", "-c:v", "libx264", "-pix_fmt", "yuv420p", "-movflags", "+faststart", hostVideo]);
        await run("ffmpeg", ["-v", "error", "-xerror", "-i", hostVideo, "-f", "null", "-"]);
      }
    }
    await rm(framesDir, { recursive: true, force: true });
    await writeFile(dir + "/host-recorder.log", recorderLog);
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
