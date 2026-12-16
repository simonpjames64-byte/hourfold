const { test } = require("node:test");
const assert = require("node:assert/strict");
require("../extension/engine.js");
const { convert, key, resolve } = Hourfold;
const base = {
  from: "America/Chicago",
  to: "America/New_York",
  now: Date.parse("2026-01-12T18:00Z"),
};
const run = (s, opts = {}) => convert(s, { ...base, ...opts }).text;
for (const [input, output] of [
  ["Call tomorrow at 7pm?", "Call tomorrow at 7pm my time (8pm your time)?"],
  ["Dinner tomorrow at 7?", "Dinner tomorrow at 7pm my time (8pm your time)?"],
  [
    "Call at 7 tomorrow morning",
    "Call at 7am my time (8am your time) tomorrow morning",
  ],
  ["Call at 19:15.", "Call at 7:15pm my time (8:15pm your time)."],
  ["Meet at 7:30 PM?", "Meet at 7:30pm my time (8:30pm your time)?"],
  ["Call at 7 p.m. tomorrow.", "Call at 7pm my time (8pm your time) tomorrow."],
  ["By 11:45pm", "By 11:45pm my time (12:45am your time, Tue, Jan 13)"],
  [
    "Meet at 7pm and 8pm",
    "Meet at 7pm my time (8pm your time) and 8pm my time (9pm your time)",
  ],
  [
    "Need a decision by 7pm.",
    "Need a decision by 7pm my time (8pm your time).",
  ],
])
  test(input, () => {
    assert.equal(run(input), output);
    assert.equal(run(output), output);
  });
for (const input of [
  "Call tomorrow at 11",
  "Dinner for 20 guests",
  "Tickets for 15",
  "at 12 tonight",
  "Call at 7pm ET",
  "Meet at 7pm (PST)",
  "3pm your time",
  "https://example.com/3pm",
  "Call May 10 at 7pm",
  "Call at 7pm in Paris",
  "Call at 7pm to 9pm",
  "Call at 7-9pm",
  "I ran 13:02 today",
  "at 7pm UTC+4",
  "Send 7 dollars",
  "Meet next Tuesday at 7pm",
  "Call at 7 tonight or 9 tomorrow",
  "Call 212-555-0123",
  "Call at 7:99",
  "Call at 7 tomorrow morning or evening",
])
  test("skip " + input, () => assert.equal(run(input), input));
test("unknown, same zone and matching offsets", () => {
  for (const from of [null, "America/Toronto", base.to])
    assert.equal(run("7pm", { from }), "7pm");
});
test("incoming with an explicit US zone and unknown contact", () => {
  assert.equal(
    run("Call at 3pm EST?", {
      incoming: true,
      from: null,
      to: "America/Chicago",
    }),
    "Call at 3pm EST (2pm your time)?",
  );
});
test("incoming known contact", () =>
  assert.equal(
    run("Call at 3pm?", { incoming: true }),
    "Call at 3pm (4pm your time)?",
  ));
test("spring gap and autumn fold", () => {
  for (const [now, time] of [
    ["2026-03-07T17:00Z", "2:30am"],
    ["2026-10-31T17:00Z", "1:30am"],
  ]) {
    const s = "Call tomorrow at " + time;
    assert.equal(run(s, { now: Date.parse(now) }), s);
  }
});
test("different daylight saving calendars", () => {
  const to = "Europe/London";
  assert.equal(
    run("Call tomorrow at 1pm", { to, now: Date.parse("2026-03-07T18:00Z") }),
    "Call tomorrow at 1pm my time (6pm your time)",
  );
});
test("half-hour offset", () =>
  assert.equal(
    run("Meet at 8am", { to: "Asia/Kolkata" }),
    "Meet at 8am my time (7:30pm your time)",
  ));
test("previous day", () =>
  assert.equal(
    run("1am", { from: "Asia/Tokyo" }),
    "1am my time (11am your time, Mon, Jan 12)",
  ));
test("identity, location and area precedence", () => {
  const id = "+1 (212) 555-0100";
  assert.equal(key(" Alex@EXAMPLE.COM "), "alex@example.com");
  assert.equal(key("212-555-0100"), key(id));
  assert.equal(
    resolve(id, { [key(id)]: { zone: "Europe/Paris" } }, "Chicago").zone,
    "Europe/Paris",
  );
  assert.equal(resolve(id, {}, "Chicago, IL").zone, base.from);
  assert.equal(resolve(id).zone, base.to);
  assert.equal(resolve(id, {}, "", false), null);
  assert.equal(resolve("+44 20 7946 0000"), null);
});
for (const [input, expected, from] of [
  ["Call at 7pm tomorrow?", "Call at 7pm Central time tomorrow?"],
  ["Can we call at 7 tomorrow?", "Can we call at 7 Central time tomorrow?"],
  ["Call tomorrow at 7:30?", "Call tomorrow at 7:30 Central time?"],
  ["Dinner tomorrow at 7?", "Dinner tomorrow at 7pm Central time?"],
  ["Call at 7pm?", "Call at 7pm Eastern time?", "America/New_York"],
  ["Call at 7pm?", "Call at 7pm UTC+05:30?", "Asia/Kolkata"],
  ["Call at 7pm?", "Call at 7pm UTC?", "Europe/London"],
  ["Call at 7pm?", "Call at 7pm UTC-07:00?", "America/Phoenix"],
  ["Call at 7pm ET", "Call at 7pm ET"],
  ["Meet at 7pm Pacific time", "Meet at 7pm Pacific time"],
  ["Call 7 people", "Call 7 people"],
  ["Dinner for 7 guests", "Dinner for 7 guests"],
  ["Tickets for 15", "Tickets for 15"],
]) {
  test("unknown recipient: " + input + " " + (from || ""), () => {
    const options = { from: from || base.from, to: null };
    assert.equal(run(input, options), expected);
    assert.equal(run(expected, options), expected);
  });
}
test("unknown sender never gets a made-up incoming zone", () => {
  assert.equal(
    run("Call at 7pm?", { incoming: true, from: undefined }),
    "Call at 7pm?",
  );
});
test("sender offset is calculated on the scheduled date", () => {
  assert.equal(
    run("Call tomorrow at 7pm", {
      from: "Europe/London",
      now: Date.parse("2026-03-28T14:00Z"),
      to: null,
    }),
    "Call tomorrow at 7pm UTC+01:00",
  );
});

test("bare scheduling times show both clocks only when both readings agree", () => {
  assert.equal(run("Call tomorrow at 7"), "Call tomorrow at 7 my time (8 your time)");
  assert.equal(run("Can we call at 7:30 tomorrow?"), "Can we call at 7:30 my time (8:30 your time) tomorrow?");
  assert.equal(run("Call at 7?", {to:"America/Winnipeg"}), "Call at 7?");
  assert.equal(run("Call at 7?", {incoming:true}), "Call at 7?");
  assert.equal(run("Call tomorrow at 2:30?", {now:Date.parse("2026-03-07T18:00Z")}), "Call tomorrow at 2:30?");
});
test("Numbers pasted from Apple apps, Eastern overlays, and unknown numbers", () => {
  for (const value of ["tel:+12125550148", "+1 (212) 555‑0148", "‎(212) 555–0148‎", "201.555.0148", "7815550148", "8605550148", "+1 401 555 0148"]) {
    assert.equal(resolve(value).zone, base.to);
  }
  for (const value of ["212", "8005550148", "2125550148, 4155550148", "2125550148 ext 123"]) assert.equal(resolve(value), null);
});

for (const [input, expected] of [
  ["Does 7:30 work tomorrow?", "Does 7:30 my time (8:30 your time) work tomorrow?"],
  ["Tomorrow at 7?", "Tomorrow at 7 my time (8 your time)?"],
  ["What about 7 tomorrow?", "What about 7 my time (8 your time) tomorrow?"],
  ["Does 7 work for you?", "Does 7 my time (8 your time) work for you?"],
  ["7:30 works for me", "7:30 my time (8:30 your time) works for me"],
  ["Can we do 7 tomorrow?", "Can we do 7 my time (8 your time) tomorrow?"],
  ["Can I ring you at 7 tomorrow?", "Can I ring you at 7 my time (8 your time) tomorrow?"],
  ["How about 7:15?", "How about 7:15 my time (8:15 your time)?"],
  ["Call at 7 on Thursday?", "Call at 7 my time (8 your time) on Thursday?"],
  ["Does 7:30 sound good to you?", "Does 7:30 my time (8:30 your time) sound good to you?"],
]) {
  test("Messages scheduling prompt " + input, () => {
    assert.equal(run(input), expected);
    assert.equal(run(expected), expected);
    assert.equal(run(input, { to: base.from }), input);
    assert.equal(run(input, { incoming: true }), input);
  });
}
test("short question with no recipient still gets a sender label", () => {
  assert.equal(run("Does 7:30 work tomorrow?", { to: "" }), "Does 7:30 Central time work tomorrow?");
});
for (const input of [
  "7", "7?", "Does 7 people work tomorrow?", "Does room 7 work tomorrow?",
  "Does 7 dollars work?", "How about 7 tickets?", "How about a group of 7?",
  "Does option 7 work?", "How about 7%?", "How about 7 or 8?",
  "Does 7:30 PT work tomorrow?", "Does 7:30 work tomorrow or Friday?",
  "Does 11:30 work tomorrow?", "Can we do 7 on May 7?", "Let's do 7 sets",
  "Call at 7:30 or 8:30?", "Does a party of 7 work?", "Was the score 7:30?",
  "Would 7 minutes work?", "What about 7 days?", "Does version 7 work?",
  "The ratio is 7:30", "How about 7 of them?", "Under 7 works for me",
]) test("safe skip " + input, () => assert.equal(run(input), input));
