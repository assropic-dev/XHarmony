const assert = require("node:assert/strict");
const { createHash } = require("node:crypto");
const fs = require("node:fs");
const path = require("node:path");
const test = require("node:test");
const vm = require("node:vm");

const html = fs.readFileSync(path.join(__dirname, "callback.html"), "utf8");
const script = html.match(/<script>([\s\S]*?)<\/script>/)[1];
const style = html.match(/<style>([\s\S]*?)<\/style>/)[1];
const callback = "https://xharmony.test/xharmony/oauth/callback";
const state = "HARMONY_mock_state_12345678901234567890";

function simulate(query, options = {}) {
  const listeners = new Map();
  const calls = [];
  const elements = {
    title: { textContent: "" },
    detail: { textContent: "" },
    return: {
      hidden: true,
      addEventListener(event, fn) { this[event] = fn; }
    }
  };
  const location = {
    href: (options.base || callback) + query,
    assign(target) {
      calls.push(target);
      if (calls.length === 1 && options.blockAutomatic) throw new Error("gesture required");
    },
    replace(url) { this.href = url; }
  };
  const window = {
    location,
    history: {
      replaceState(_state, _title, url) {
        if (options.blockHistory) throw new Error("history unavailable");
        location.href = url;
      }
    },
    addEventListener(event, handler) { listeners.set(event, handler); }
  };
  vm.runInNewContext(script, {
    window, URL, URLSearchParams,
    document: { getElementById(id) { return elements[id]; } }
  });
  // The browser address is already clean before any page controls appear.
  assert.equal(location.href, options.base || callback);
  assert.deepEqual(calls, []);
  listeners.get("DOMContentLoaded")();
  return { calls, elements, listeners };
}

function checkTarget(target, expected) {
  const uri = new URL(target);
  assert.equal(uri.protocol, "com.xharmony.opensource:");
  assert.equal(uri.host, "oauth");
  assert.equal(uri.pathname, "/callback");
  assert.equal(uri.hash, "");
  assert.deepEqual(Object.fromEntries(uri.searchParams), expected);
}

test("CSP matches the exact local script and style", () => {
  for (const [tag, source] of [["script", script], ["style", style]]) {
    const hash = createHash("sha256").update(source).digest("base64");
    assert.ok(html.includes(tag + "-src 'sha256-" + hash + "'"));
  }
  assert.ok(html.includes("default-src 'none'"));
  assert.ok(html.includes('name="referrer" content="no-referrer"'));
});

test("success preserves the opaque code and exposes only code and state", () => {
  const code = "dummy:/+&state=other%|";
  const input = new URLSearchParams({ state, code, return_to: "https://elsewhere.test/" });
  const page = simulate("?" + input);
  assert.equal(page.elements.return.hidden, false);
  assert.equal(page.calls.length, 1);
  checkTarget(page.calls[0], { code, state });
  page.elements.return.click();
  assert.equal(page.calls[1], page.calls[0]);
  assert.ok(!page.elements.detail.textContent.includes(code));
});

test("denial and provider errors retain only the error identifier and state", () => {
  for (const error of ["access_denied", "temporarily_unavailable"]) {
    const page = simulate("?" + new URLSearchParams({ state, error, error_description: "dummy detail" }));
    assert.equal(page.elements.return.hidden, false);
    checkTarget(page.calls[0], { error, state });
    assert.ok(!page.elements.detail.textContent.includes("dummy detail"));
    if (error === "access_denied") assert.equal(page.elements.title.textContent, "已取消 X 授权");
  }
});

const rejected = {
  "no query": "",
  "no state": "?code=mock",
  "no result": "?state=" + state,
  "duplicated state": "?code=mock&state=" + state + "&state=" + state,
  "duplicated code": "?code=mock&code=other&state=" + state,
  "duplicated error": "?error=denied&error=other&state=" + state,
  "mixed result": "?code=mock&error=access_denied&state=" + state,
  "short state": "?code=mock&state=tiny",
  "long state": "?code=mock&state=" + "a".repeat(257),
  "invalid state": "?code=mock&state=" + state + "%2F",
  "empty code": "?code=&state=" + state,
  "control character in code": "?code=mock%0A&state=" + state,
  "outsize code": "?code=" + "a".repeat(4097) + "&state=" + state,
  "malformed percent escape": "?code=mock%ZZ&state=" + state,
  "invalid error identifier": "?error=not%20valid&state=" + state,
  "fragment": "?code=mock&state=" + state + "#unrelated"
};

for (const [description, query] of Object.entries(rejected)) {
  test("rejects " + description, () => {
    const page = simulate(query);
    assert.equal(page.elements.return.hidden, true);
    assert.deepEqual(page.calls, []);
  });
}

test("rejects a callback served over HTTP", () => {
  const page = simulate("?code=mock&state=" + state, {base: callback.replace("https:", "http:")});
  assert.equal(page.elements.return.hidden, true);
  assert.deepEqual(page.calls, []);
});

test("falls back to a clean same-origin address if history cannot be edited", () => {
  const page = simulate("?code=mock&state=" + state, {blockHistory: true});
  assert.equal(page.elements.return.hidden, true);
  assert.deepEqual(page.calls, []);
});

test("offers a manual return after a blocked automatic launch", () => {
  const page = simulate("?code=mock&state=" + state, {blockAutomatic: true});
  assert.equal(page.elements.return.hidden, false);
  page.elements.return.click();
  checkTarget(page.calls[1], {code: "mock", state});
});

test("a restored page does not reopen a previously used result", () => {
  const page = simulate("?code=mock&state=" + state);
  page.listeners.get("pagehide")();
  page.listeners.get("pageshow")();
  assert.equal(page.elements.return.hidden, true);
  page.elements.return.click();
  assert.equal(page.calls.length, 1);
});
