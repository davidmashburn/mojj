const vscode = require("vscode");
const { registerCompletions } = require("./completions");
const { execFile } = require("node:child_process");
const fs = require("node:fs/promises");
const path = require("node:path");

const COMMAND_ID = "mojj.explainSelection";
const PANEL_TYPE = "mojj.explanation";
const TITLE = "Mojj Explain";
const EXPLAIN_ARGS = ["explain", "--html", "--stdin"];
const EDIT_DELAY_MS = 32;
const TIMEOUT_MS = 60_000;
const MAX_OUTPUT_BYTES = 8 * 1024 * 1024;
const CSP = '<meta http-equiv="Content-Security-Policy" content="default-src \'none\'; style-src \'unsafe-inline\'; base-uri \'none\'; form-action \'none\';">';

function userSetting(name) {
  // Do not honor workspace settings that could select an executable or manifest.
  const setting = vscode.workspace.getConfiguration("mojj").inspect(name);
  return setting?.globalValue ?? "";
}

async function invocation(extensionPath) {
  const executable = userSetting("executablePath");
  if (executable) {
    if (!path.isAbsolute(executable)) {
      throw new Error("Set mojj.executablePath to an absolute path to a trusted executable, without arguments.");
    }
    return { command: executable, args: EXPLAIN_ARGS, cwd: path.dirname(executable) };
  }

  const configuredRepository = userSetting("repositoryPath");
  const repository = configuredRepository || path.resolve(extensionPath, "../..");
  if (!path.isAbsolute(repository)) {
    throw new Error("Set mojj.repositoryPath to an absolute path to a trusted Mojj repository.");
  }
  const manifest = path.join(repository, "pixi.toml");
  try {
    await Promise.all([fs.access(manifest), fs.access(path.join(repository, "bin", "mojj"))]);
  } catch {
    throw new Error("Set mojj.repositoryPath to a trusted Mojj checkout, or mojj.executablePath to a trusted mojj executable, in User Settings.");
  }
  // Once Pixi has provisioned the checkout, avoid starting its task runner
  // for every edit. Keep the repository task for first-time setup.
  const python = path.join(repository, ".pixi", "envs", "default", "bin", "python3");
  try {
    await fs.access(python, fs.constants.X_OK);
    return { command: python, args: [path.join(repository, "bin", "mojj"), ...EXPLAIN_ARGS], cwd: repository };
  } catch (error) {
    if (error.code !== "ENOENT" && error.code !== "EACCES") throw error;
  }
  return {
    command: "pixi",
    args: ["run", "--manifest-path", manifest, "mojj", ...EXPLAIN_ARGS],
    cwd: repository,
  };
}

function previewHtml(html) {
  if (!/<head\b[^>]*>/i.test(html)) {
    throw new Error("The Mojj CLI did not return an HTML document.");
  }
  return html.replace(/<head\b[^>]*>/i, (head) => `${head}${CSP}`);
}

// VS Code reports every change in one event against the previous document,
// in UTF-16 offsets. Insertions at either edge belong to the pinned phrase.
function moveEndpoint(offset, changes, isEnd) {
  let delta = 0;
  for (const { rangeOffset: start, rangeLength, text } of changes) {
    const end = start + rangeLength;
    if (start > offset) break;
    if (rangeLength === 0 && start === offset) {
      if (isEnd) delta += text.length;
    } else if (end <= offset) {
      delta += text.length - rangeLength;
    } else if (start < offset) {
      return start + delta + (isEnd ? text.length : 0);
    }
  }
  return offset + delta;
}

function escapeText(text) {
  return text.replaceAll("&", "&amp;").replaceAll("<", "&lt;").replaceAll(">", "&gt;");
}

function statusHtml(message, source) {
  return `<!doctype html><html lang="en"><head>${CSP}<title>${TITLE}</title>
    <style>pre { white-space: pre-wrap; overflow-wrap: anywhere; }</style></head>
    <body><p role="status">${escapeText(message)}</p><pre>${escapeText(source)}</pre></body></html>`;
}

function runCli(target, command, source) {
  return new Promise((resolve, reject) => {
    let inputError;
    const child = execFile(command.command, command.args, {
      cwd: command.cwd, shell: false, windowsHide: true, timeout: TIMEOUT_MS,
      maxBuffer: MAX_OUTPUT_BYTES, encoding: "utf8",
    }, (error, stdout, stderr) => {
      target.child = undefined;
      if (error || inputError) {
        const diagnostic = stderr.split(/\r?\n/).find(line => line.startsWith("Mojj syntax at byte "));
        const detail = diagnostic || stderr.trim().slice(0, 4000) || (inputError || error).message;
        reject(new Error(error?.killed ? "The Mojj CLI timed out or was stopped." : detail));
      } else {
        resolve(stdout);
      }
    });
    target.child = child;
    child.stdin.on("error", error => { inputError = error; });
    child.stdin.end(source, "utf8");
  });
}

function activate(context) {
  registerCompletions(vscode, context);
  let panel;
  let pinned;

  function unpin() {
    if (!pinned) return;
    clearTimeout(pinned.timer);
    pinned.child?.kill();
    pinned = undefined;
  }

  async function refresh(target) {
    if (target !== pinned || target.busy) return;
    const { revision, source } = target;
    const current = () => target === pinned && revision === target.revision;
    target.busy = true;
    target.ready = false;
    try {
      const command = await invocation(context.extensionPath);
      if (!current()) return;
      const html = await runCli(target, command, source);
      if (current()) panel.webview.html = previewHtml(html);
    } catch (error) {
      if (current()) panel.webview.html = statusHtml(error.message, source);
    } finally {
      target.busy = false;
      if (current()) panel.title = TITLE;
      // An edit can finish debouncing while an older CLI call is still running.
      if (target === pinned && target.ready) void refresh(target);
    }
  }

  context.subscriptions.push(vscode.workspace.onDidChangeTextDocument(event => {
    const target = pinned;
    if (!target || event.document !== target.document || !event.contentChanges.length) return;
    const changes = [...event.contentChanges].sort((a, b) =>
      a.rangeOffset - b.rangeOffset || a.rangeLength - b.rangeLength);
    target.start = moveEndpoint(target.start, changes, false);
    target.end = moveEndpoint(target.end, changes, true);
    const range = new vscode.Range(event.document.positionAt(target.start), event.document.positionAt(target.end));
    const source = event.document.getText(range);
    if (source === target.source) return;
    target.source = source;
    target.revision += 1;
    target.ready = false;
    panel.title = TITLE + " · Updating…";
    clearTimeout(target.timer);
    target.timer = setTimeout(() => {
      target.ready = true;
      void refresh(target);
    }, EDIT_DELAY_MS);
  }));
  context.subscriptions.push(vscode.workspace.onDidCloseTextDocument(document => {
    if (document === pinned?.document) panel.dispose();
  }));
  // VS Code can keep a TextDocument alive after its last editor tab closes.
  context.subscriptions.push(vscode.window.tabGroups.onDidChangeTabs(({ closed }) => {
    if (!pinned || !closed.length) return;
    const sourceUri = pinned.document.uri.toString();
    function showsSource({ input }) {
      return [input?.uri, input?.original, input?.modified].some(uri => uri?.toString() === sourceUri);
    }
    if (closed.some(showsSource) && !vscode.window.tabGroups.all.some(group => group.tabs.some(showsSource))) {
      panel.dispose();
    }
  }));
  context.subscriptions.push({ dispose() { unpin(); panel?.dispose(); } });
  context.subscriptions.push(vscode.commands.registerCommand(COMMAND_ID, async () => {
    if (!vscode.workspace.isTrusted) {
      vscode.window.showErrorMessage("Trust this workspace before running Mojj Explain Selection.");
      return;
    }
    const editor = vscode.window.activeTextEditor;
    if (!editor || editor.selection.isEmpty) {
      vscode.window.showInformationMessage("Select Mojj source to explain first.");
      return;
    }
    unpin();
    const { document, selection } = editor;
    const target = {
      document, start: document.offsetAt(selection.start), end: document.offsetAt(selection.end),
      source: document.getText(selection), revision: 0, ready: false, busy: false,
    };
    pinned = target;
    if (!panel) {
      panel = vscode.window.createWebviewPanel(PANEL_TYPE, TITLE, {
        viewColumn: vscode.ViewColumn.Beside, preserveFocus: true,
      }, { enableScripts: false, enableCommandUris: false, localResourceRoots: [] });
      panel.onDidDispose(() => { unpin(); panel = undefined; });
    } else {
      panel.reveal(undefined, true);
    }
    panel.title = TITLE + " · Updating…";
    panel.webview.html = statusHtml("Reading the selected phrase…", target.source);
    await refresh(target);
  }));
}

module.exports = { activate };
