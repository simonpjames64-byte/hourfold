// Offline integration fixtures. Route all requests locally, including Gmail and WhatsApp.
const { chromium } = require("playwright-core");
const assert = require("node:assert/strict");
const path = require("node:path");
const extension = path.resolve(__dirname, "../extension");
(async () => {
  const context = await chromium.launchPersistentContext("", {
    executablePath: process.env.CHROME_PATH,
    channel: "chromium",
    headless: true,
    timezoneId: "America/Chicago",
    args: [
      "--disable-extensions-except=" + extension,
      "--load-extension=" + extension,
    ],
  });
  try {
    context.setDefaultTimeout(6000);
    const worker =
      context.serviceWorkers()[0] ||
      (await context.waitForEvent("serviceworker"));
    const settings = await context.newPage();
    const errors = [];
    context.on("page", (p) => p.on("pageerror", (e) => errors.push(e.message)));
    settings.on("pageerror", (e) => errors.push(e.message));
    await settings.setViewportSize({ width: 1220, height: 940 });
    await settings.goto(worker.url().replace("worker.js", "settings.html"));
    await settings.waitForSelector("#result mark");
    assert.match(
      await settings.innerText("#result"),
      /7pm my time \(8pm your time\)/,
    );
    if (process.env.PREVIEW)
      await settings.screenshot({ path: process.env.PREVIEW, fullPage: true });
    await settings.click("#read");
    assert.match(await settings.innerText("#result"), /6pm your time/);
    await settings.fill("#id", "alex@example.com");
    await settings.fill("#zone", "New York");
    await settings.click(".save");
    await settings.waitForSelector(".person");
    await settings.reload();
    await settings.waitForSelector(".person");
    const gmail =
      '<div class="M9"><span data-hovercard-id="alex@example.com"></span><div role="textbox" aria-label="Message Body" contenteditable="true"><b>Call tomorrow at 7pm?</b><blockquote>Meet at 3pm.</blockquote></div><div role="button" aria-label="Send">Send</div></div><div class="adn"><span class="gD" email="alex@example.com"></span><span class="g3" title="Dec 14, 2026, 1:00 PM"></span><div class="a3s">Tomorrow at 4pm</div></div>';
    const whats =
      '<div id="main"><header><span title="+1 (212) 555-0100">+1 (212) 555-0100</span></header><div class="message-in"><div class="copyable-text"><span class="selectable-text">Call at 4pm</span></div></div><footer><div role="textbox" contenteditable="true">Call tomorrow at 7pm?</div><button aria-label="Send">Send</button></footer></div>';
    await context.route("**/*", (r) =>
      r.fulfill({
        contentType: "text/html",
        body: r.request().url().includes("mail.google.com") ? gmail : whats,
      }),
    );
    for (const site of ["mail.google.com", "web.whatsapp.com"]) {
      const p = await context.newPage();
      await p.goto("https://" + site + "/");
      await p.waitForSelector("[data-hourfold]");
      assert.match(await p.locator("body").ariaSnapshot(), /3pm your time/);
      const draft = p.locator('[role="textbox"]');
      await p.evaluate(() =>
        document.addEventListener(
          "click",
          () =>
            (window.observed =
              document.querySelector('[role="textbox"]').textContent),
        ),
      );
      await p.click('[aria-label="Send"]');
      assert.match(
        await p.evaluate(() => window.observed),
        /7pm my time \(8pm your time\)/,
      );
      if (site === "mail.google.com") {
        assert.equal(await p.innerText("blockquote"), "Meet at 3pm.");
        assert.equal(await p.innerText(".a3s"), "Tomorrow at 4pm");
        assert.match(await p.innerText("b"), /8pm your time/);
        await p.evaluate(() =>
          document
            .querySelector(".M9")
            .insertAdjacentHTML(
              "afterbegin",
              '<span data-hovercard-id="other@example.com"></span>',
            ),
        );
        await draft.fill("Call at 4pm?");
        await p.click('[aria-label="Send"]');
        assert.equal(await draft.innerText(), "Call at 4pm?");
        await p.evaluate(() => document.querySelector(".M9 span").remove());
      }
      await draft.fill("Call at 7 tonight?");
      await p.evaluate(() =>
        document.addEventListener("keydown", (e) => {
          window.observed =
            document.querySelector('[role="textbox"]').textContent;
          e.preventDefault();
        }),
      );
      await draft.press(site === "mail.google.com" ? "Control+Enter" : "Enter");
      assert.match(await p.evaluate(() => window.observed), /8pm your time/);
      // Simulate a paired Mac changing zones and a stale connection.
      for (const [age, hour] of [
        [0, "10pm"],
        [600000, "8pm"],
      ]) {
        await settings.evaluate(
          (age) =>
            chrome.storage.local.set({
              macEnabled: true,
              macZone: "America/Los_Angeles",
              macAt: Date.now() - age,
            }),
          age,
        );
        await draft.fill("Call at 7pm?");
        await p.click('[aria-label="Send"]');
        assert.ok((await draft.innerText()).includes(hour + " your time"));
      }
      await settings.evaluate(() =>
        chrome.storage.local.remove(["macEnabled", "macZone", "macAt"]),
      );
      await settings.click("#enabled");
      await p.waitForSelector("[data-hourfold]", { state: "detached" });
      await draft.fill("Call at 7pm?");
      await p.click('[aria-label="Send"]');
      assert.equal(await draft.innerText(), "Call at 7pm?");
      await settings.click("#enabled");
      await p.close();
    }
    assert.deepEqual(
      await settings.evaluate(() => chrome.storage.local.get(null)),
      {
        contacts: { "alex@example.com": { zone: "America/New_York" } },
        enabled: true,
      },
    );
    assert.deepEqual(errors, []);
    console.log(
      "PASS: extension, settings, storage, incoming, keyboard, click, formatting, quoted text, group skip, pause",
    );
  } finally {
    await context.close();
  }
})().catch((e) => {
  console.error(e);
  process.exitCode = 1;
});
