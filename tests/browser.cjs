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
    const settingsUrl = worker.url().replace("worker.js", "settings.html");
    const settings =
      context.pages().find((p) => p.url() === settingsUrl) ??
      (await context
        .waitForEvent("page", { timeout: 2500 })
        .catch(() => context.newPage()));
    const errors = [];
    context.on("page", (p) => p.on("pageerror", (e) => errors.push(e.message)));
    settings.on("pageerror", (e) => errors.push(e.message));
    await settings.setViewportSize({ width: 1220, height: 940 });
    if (settings.url() !== settingsUrl) {
      await settings
        .waitForURL(settingsUrl, { timeout: 1800 })
        .catch(() => settings.goto(settingsUrl));
    }
    await settings.waitForSelector("#result mark");
    assert.match(
      await settings.innerText("#result"),
      /7pm my time \(8pm your time\)/,
    );
    await settings.selectOption("#target", "");
    assert.match(await settings.innerText("#result"), /7pm Central time/);
    await settings.selectOption("#target", "America/New_York");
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
        assert.equal(await draft.innerText(), "Call at 4pm Central time?");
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
    const cases = [
      [
        "mail.google.com",
        '<div class="M9"><span data-hovercard-id="new@example.com"></span><div aria-label="Message Body" role="textbox" contenteditable="true"></div><div role="button" aria-label="Send">Send</div></div>',
        "Control+Enter",
      ],
      [
        "outlook.office.com",
        '<section data-app-section="MailCompose"><span data-email="new@example.com"></span><div role="textbox" contenteditable="true" aria-label="Message body"></div><button aria-label="Send">Send</button></section>',
        "Control+Enter",
      ],
      [
        "outlook.live.com",
        '<main><input aria-label="Subject"><div role="textbox" contenteditable="true" aria-label="Email body"></div><button aria-label="Send">Send</button></main>',
        "Control+Enter",
      ],
      [
        "teams.microsoft.com",
        '<div data-tid="compose-box"><div role="textbox" contenteditable="true" aria-label="Type a message"></div><button aria-label="Send">Send</button></div>',
        "Enter",
      ],
      [
        "teams.cloud.microsoft",
        '<div data-tid="compose-box"><div data-tid="ckeditor" role="textbox" contenteditable="true"></div><button aria-label="Send">Send</button></div>',
        "Enter",
      ],
      [
        "web.whatsapp.com",
        '<div id="main"><header><span title="New Friend"></span></header><footer><div role="textbox" contenteditable="true"></div><button aria-label="Send">Send</button></footer></div>',
        "Enter",
      ],
    ];
    for (const [host, html, shortcut] of cases) {
      const p = await context.newPage();
      await p.route("**/*", (route) =>
        route.fulfill({
          contentType: "text/html",
          body:
            html +
            '<div role="searchbox" contenteditable="true">Search at 7pm</div>',
        }),
      );
      await p.goto("https://" + host + "/");
      const draft = p.locator('[role="textbox"]');
      await p.evaluate(() =>
        document.addEventListener("keydown", (e) => {
          if (e.key === "Enter") e.preventDefault();
        }),
      );
      await draft.fill("Call at 7pm?");
      await p.click('[aria-label="Send"]');
      assert.equal(
        await draft.innerText(),
        "Call at 7pm Central time?",
        host + " click",
      );
      await draft.fill("Call at 7 tomorrow?");
      await draft.press(shortcut);
      assert.equal(
        await draft.innerText(),
        "Call at 7 Central time tomorrow?",
        host + " shortcut",
      );
      await draft.press(shortcut);
      assert.equal(
        await draft.innerText(),
        "Call at 7 Central time tomorrow?",
        host + " duplicate",
      );
      await draft.fill("Does 7:30 work tomorrow?");
      await draft.press(shortcut);
      assert.equal(
        await draft.innerText(),
        "Does 7:30 Central time work tomorrow?",
        host + " short time question",
      );
      assert.equal(await p.innerText('[role="searchbox"]'), "Search at 7pm");
      if (host === "outlook.office.com" || host === "teams.microsoft.com") {
        await p.evaluate(() => {
          const header = document.createElement("span");
          header.dataset.tid = "chat-header";
          header.dataset.email = "alex@example.com";
          const chip = document.querySelector("[data-email]");
          if (chip) chip.dataset.email = "alex@example.com";
          else document.body.prepend(header);
          const article = document.createElement("article");
          article.dataset.tid = "chat-pane-message";
          article.innerHTML =
            '<span data-email="alex@example.com"></span><div aria-label="Message body" data-tid="message-body">Meet at 4pm?</div>';
          document.body.append(article);
        });
        await draft.fill("Meet at 7pm?");
        await draft.press(shortcut);
        assert.match(
          await draft.innerText(),
          /8pm your time/,
          host + " known contact",
        );
        await p.waitForSelector("[data-hourfold]");
        assert.match(await p.locator("body").ariaSnapshot(), /3pm your time/);
      }
      await p.close();
    }
    console.log(
      "PASS: Gmail, Outlook web, Teams web, WhatsApp unknown recipient, groups, keyboard, click, duplicate guards, incoming notes",
    );
    assert.deepEqual(
      await settings.evaluate(() => chrome.storage.local.get(null)),
      {
        contacts: { "alex@example.com": { zone: "America/New_York" } },
        enabled: true,
      },
    );
    assert.deepEqual(errors, []);
    console.log(
      "PASS: extension, settings, storage, incoming, keyboard, click, formatting, quoted text, group fallback, pause",
    );
  } finally {
    await context.close();
  }
})().catch((e) => {
  console.error(e);
  process.exitCode = 1;
});
