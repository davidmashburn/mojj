const assert = require("node:assert/strict");
const { EventEmitter } = require("node:events");
const fs = require("node:fs");
const path = require("node:path");
const test = require("node:test");
const vm = require("node:vm");

const extensionPath = path.resolve(__dirname, "..");
const extensionSource = fs.readFileSync(path.join(extensionPath, "extension.js"), "utf8");
const HTML = "<!doctype html><html><head><style>body { color: red; }</style></head><body>explanation</body></html>";

function harness({ trusted = true, selection = "sum 1 2 3", settings = {}, provisioned = true } = {}) {
  const calls = [];
  const panels = [];
  const errors = [];
  const information = [];
  const accessed = [];
  const events = new EventEmitter();
  const timers = new Map();
  let nextTimer = 0;
  const document = {
    uri: "file:///example.mojj",
    text: selection, positionAt: offset => offset, offsetAt: position => position,
    getText(range) { return this.text.slice(range.start, range.end); },
  };
  const select = (start, end) => ({ start, end, isEmpty: start === end });
  let command;
  const vscode = {
    CompletionItemKind: {},
    languages: { registerCompletionItemProvider() { return { dispose() {} }; } },
    workspace: {
      isTrusted: trusted,
      onDidChangeTextDocument: listener => events.on("change", listener),
      onDidCloseTextDocument: listener => events.on("close", listener),
      getConfiguration: () => ({ inspect: (name) => settings[name] }),
    },
    window: {
      tabGroups: {
        all: [],
        onDidChangeTabs: listener => events.on("tabs", listener),
      },
      activeTextEditor: {
        selection: select(0, selection.length), document,
      },
      showErrorMessage: (message) => errors.push(message),
      showInformationMessage: (message) => information.push(message),
      createWebviewPanel: (type, title, placement, options) => {
        let onDispose;
        const panel = {
          type, title, placement, options,
          webview: { html: "" },
          reveal() {},
          onDidDispose(callback) { onDispose = callback; },
          dispose() { onDispose?.(); },
        };
        panels.push(panel);
        return panel;
      },
    },
    Range: class { constructor(start, end) { this.start = start; this.end = end; } },
    ViewColumn: { Beside: 2 },
    commands: {
      registerCommand(id, callback) {
        assert.equal(id, "mojj.explainSelection");
        command = callback;
        return { dispose() {} };
      },
    },
  };
  const module = { exports: {} };
  vm.runInNewContext(extensionSource, {
    module,
    setTimeout(fn) { timers.set(++nextTimer, fn); return nextTimer; },
    clearTimeout(id) { timers.delete(id); },
    require(name) {
      if (name === "./completions") return require("../completions");
      if (name === "vscode") return vscode;
      if (name === "node:fs/promises") {
        return { constants: fs.constants, async access(filename) {
          accessed.push(filename);
          if (!provisioned && filename.endsWith("/python3")) {
            throw Object.assign(new Error("missing interpreter"), { code: "ENOENT" });
          }
        } };
      }
      if (name === "node:child_process") {
        return { execFile(file, args, options, callback) {
          const process = {
            stdin: new EventEmitter(),
            kill() { this.killed = true; },
          };
          process.stdin.end = (source) => { process.source = source; };
          calls.push({ file, args: [...args], options, process, finish: callback });
          return process;
        } };
      }
      return require(name);
    },
  });
  const context = { extensionPath, subscriptions: [] };
  module.exports.activate(context);
  return {
    calls, panels, errors, information, accessed, context,
    run: () => command(),
    setSelection(source) { document.text = source; this.select(0, source.length); },
    select(start, end) { vscode.window.activeTextEditor.selection = select(start, end); },
    edit(changes) {
      // Real events supply original coordinates and the already updated document.
      for (const { rangeOffset, rangeLength, text } of [...changes].sort((a,b) => b.rangeOffset - a.rangeOffset)) {
        document.text = document.text.slice(0, rangeOffset) + text + document.text.slice(rangeOffset + rangeLength);
      }
      events.emit("change", { document, contentChanges: changes });
    },
    async settle() {
      for (const [id, fn] of timers) { timers.delete(id); fn(); }
      await flush();
    },
    closeDocument() { events.emit("close", document); },
    closeSourceTab(remaining) {
      vscode.window.tabGroups.all = [{ tabs: remaining }];
      events.emit("tabs", { closed: [{ input: { uri: document.uri } }] });
    },
  };
}

const flush = () => new Promise((resolve) => setImmediate(resolve));

test("sends the selection only over stdin to the containing trusted repository", async () => {
  const source = "sum 1 2 3\n$(touch should-not-exist); `false`";
  const h = harness({ selection: source, settings: {
    repositoryPath: { workspaceValue: "/untrusted/workspace" },
    executablePath: { workspaceValue: "/untrusted/command" },
  } });
  const pending = h.run();
  await flush();
  const call = h.calls[0];
  const repository = path.resolve(extensionPath, "../..");
  assert.equal(call.file, path.join(repository, ".pixi/envs/default/bin/python3"));
  assert.deepEqual(call.args, [path.join(repository, "bin", "mojj"), "explain", "--html", "--stdin"]);
  assert.equal(call.options.cwd, repository);
  assert.equal(call.options.shell, false);
  assert.equal(call.process.source, source);
  call.finish(null, HTML, "");
  await pending;
  assert.equal(h.panels.length, 1);
  assert.match(h.panels[0].webview.html, /default-src 'none'/);
  assert.match(h.panels[0].webview.html, /style-src 'unsafe-inline'/);
  assert.equal(h.panels[0].options.enableScripts, false);
  assert.equal(h.panels[0].options.enableCommandUris, false);
  assert.equal(h.panels[0].options.localResourceRoots.length, 0);
  assert.deepEqual(h.errors, []);
});

test("uses an explicitly configured executable, without discovering workspace commands", async () => {
  const h = harness({ settings: {
    executablePath: { globalValue: "/trusted/Mojj copy/mojj" },
    repositoryPath: { globalValue: "/unused/repository" },
  } });
  const pending = h.run();
  await flush();
  assert.equal(h.calls[0].file, "/trusted/Mojj copy/mojj");
  assert.deepEqual(h.calls[0].args, ["explain", "--html", "--stdin"]);
  assert.equal(h.calls[0].options.cwd, "/trusted/Mojj copy");
  assert.deepEqual(h.accessed, []);
  h.calls[0].finish(null, HTML, "");
  await pending;
});

test("bootstraps an unprovisioned repository through Pixi", async () => {
  const h = harness({ provisioned: false, settings: { repositoryPath: { globalValue: "/trusted/Mojj copy" } } });
  const pending = h.run();
  await flush();
  assert.equal(h.calls[0].args[2], "/trusted/Mojj copy/pixi.toml");
  h.calls[0].finish(null, HTML, "");
  await pending;
});

test("blocks programmatic invocation in an untrusted workspace", async () => {
  const h = harness({ trusted: false });
  await h.run();
  assert.equal(h.calls.length, 0);
  assert.equal(h.panels.length, 0);
  assert.match(h.errors[0], /Trust this workspace/);
});

test("does not invoke the CLI for an empty selection or relative executable", async () => {
  const empty = harness({ selection: "" });
  await empty.run();
  assert.equal(empty.calls.length, 0);
  assert.match(empty.information[0], /Select Mojj source/);
  const relative = harness({ settings: { executablePath: { globalValue: "./mojj" } } });
  await relative.run();
  assert.equal(relative.calls.length, 0);
  assert.match(relative.panels[0].webview.html, /absolute path/);
});

test("keeps the newest result when an older process completes later", async () => {
  const h = harness();
  const first = h.run();
  await flush();
  h.setSelection("mean 4 5 6");
  const second = h.run();
  await flush();
  assert.equal(h.calls[0].process.killed, true);
  h.calls[1].finish(null, HTML.replace("explanation", "newest"), "");
  await second;
  h.calls[0].finish(null, HTML.replace("explanation", "stale"), "");
  await first;
  assert.match(h.panels[0].webview.html, /newest/);
  assert.doesNotMatch(h.panels[0].webview.html, /stale/);
  assert.equal(h.panels.length, 1);
  assert.deepEqual(h.errors, []);
});

test("reports CLI and malformed-output failures in the live preview", async () => {
  const h = harness();
  const first = h.run();
  await flush();
  h.calls[0].finish(null, HTML, "");
  await first;
  const second = h.run();
  await flush();
  h.calls[1].finish(new Error("exit 2"), "", "unknown verb at line 1");
  await second;
  assert.match(h.panels[0].webview.html, /unknown verb at line 1/);
  const third = h.run();
  await flush();
  h.calls[2].finish(null, "not HTML", "");
  await third;
  assert.match(h.panels[0].webview.html, /did not return an HTML document/);
  assert.deepEqual(h.errors, []);
});

test("closing the preview cancels an in-flight request", async () => {
  const h = harness();
  const first = h.run();
  await flush();
  h.calls[0].finish(null, HTML, "");
  await first;
  const second = h.run();
  await flush();
  h.panels[0].dispose();
  assert.equal(h.calls[1].process.killed, true);
  h.calls[1].finish(new Error("stopped"), "", "");
  await second;
  assert.deepEqual(h.errors, []);
  assert.equal(h.panels.length, 1);
});

const change = (rangeOffset, rangeLength, text) => ({ rangeOffset, rangeLength, text });

async function pin(h) {
  const pending = h.run();
  await flush();
  h.calls.at(-1).finish(null, HTML, "");
  await pending;
}

test("tracks batched offsets, UTF-16, multiline edits and both edges after selection collapses", async () => {
  const h = harness({ selection: "outside|sum A|tail" });
  h.select(8, 13);
  await pin(h);
  h.select(13, 13);
  h.edit([change(14, 4, "after"), change(0, 7, "🌱")]);
  await h.settle();
  assert.equal(h.calls.length, 1);
  h.edit([change(8, 0, ")"), change(3, 0, "(")]);
  h.edit([change(8, 1, "\nB")]);
  await h.settle();
  assert.equal(h.calls.length, 2);
  assert.equal(h.calls[1].process.source, "(sum \nB)");
});

test("coalesces edits during a parse, discards stale output and escapes diagnostics", async () => {
  const h = harness({ selection: "foo" });
  await pin(h);
  h.edit([change(3, 0, " (")]);
  await h.settle();
  h.edit([change(0, 3, "<X>")]);
  await h.settle();
  assert.equal(h.calls.length, 2);
  h.calls[1].finish(null, HTML.replace("explanation", "obsolete"), "");
  await flush();
  assert.doesNotMatch(h.panels[0].webview.html, /obsolete/);
  assert.equal(h.calls[2].process.source, "<X> (");
  h.calls[2].finish(new Error("syntax"), "", "Mojj syntax at byte 5: <unclosed>");
  await flush();
  assert.match(h.panels[0].webview.html, /&lt;unclosed&gt;/);
  assert.match(h.panels[0].webview.html, /&lt;X&gt;/);
  h.edit([change(0, 5, "sum A")]);
  await h.settle();
  h.calls[3].finish(null, HTML, "");
  await flush();
  assert.match(h.panels[0].webview.html, /explanation/);
  assert.deepEqual(h.errors, []);
});

test("retains an empty anchor and cancels a pending refresh on source close", async () => {
  const h = harness({ selection: "[sum A]" });
  h.select(1, 6);
  await pin(h);
  h.edit([change(1, 5, "")]);
  await h.settle();
  assert.equal(h.calls[1].process.source, "");
  h.calls[1].finish(new Error("empty"), "", "expected a phrase");
  await flush();
  h.edit([change(1, 0, "mean B")]);
  await h.settle();
  assert.equal(h.calls[2].process.source, "mean B");
  h.edit([change(7, 0, "B")]);
  h.closeDocument();
  assert.equal(h.calls[2].process.killed, true);
  await h.settle();
  assert.equal(h.calls.length, 3);
});

test("stops following a cached document only after its final source tab closes", async () => {
  const h = harness();
  await pin(h);
  h.closeSourceTab([{ input: { modified: "file:///example.mojj" } }]);
  h.edit([change(0, 0, "+ ")]);
  await h.settle();
  assert.equal(h.calls.length, 2);
  h.closeSourceTab([]);
  assert.equal(h.calls[1].process.killed, true);
  h.edit([change(0, 0, "- ")]);
  await h.settle();
  assert.equal(h.calls.length, 2);
});
