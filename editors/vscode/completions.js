const vocabulary = require("./vocabulary.json");
const axisVerbs = new Set(vocabulary.axisVerbs);
const verbSymbols = new Set(vocabulary.verbSymbols);

function registerCompletions(vscode, context) {
  const kind = vscode.CompletionItemKind;
  const entries = new Map();

  function add(labels, role, itemKind) {
    for (const label of labels) entries.set(label, { role, itemKind });
  }
  add([...vocabulary.verbs, ...vocabulary.verbSymbols], "Mojj verb", kind.Function);
  add([...vocabulary.modifiers, ...vocabulary.modifierSymbols], "Mojj modifier", kind.Operator);
  add(vocabulary.grouping, "Mojj grouping", kind.Keyword);
  add(["=:"], "Mojj assignment", kind.Operator);

  // Keep preceding bindings while the user types on the same line. A change
  // above the cursor invalidates the scanned prefix, including renamed nouns.
  const bindings = new WeakMap();
  context.subscriptions.push(vscode.workspace.onDidChangeTextDocument(event => {
    const cached = bindings.get(event.document);
    if (cached && event.contentChanges.some(change => change.range.start.line < cached.endLine)) {
      bindings.delete(event.document);
    }
  }));

  function precedingNames(document, line) {
    let cached = bindings.get(document);
    if (!cached || cached.endLine > line) {
      cached = { endLine: 0, names: new Set() };
      bindings.set(document, cached);
    }
    while (cached.endLine < line) {
      const match = /^\s*([A-Za-z][A-Za-z0-9_]*)\s*=:/u.exec(document.lineAt(cached.endLine++).text);
      if (match) cached.names.add(match[1]);
    }
    return cached.names;
  }

  function allowsAxis(document, line, before) {
    while (!before.trim() && line > 0) before = document.lineAt(--line).text + "\n";
    return axisVerbs.has(/\b([A-Za-z][A-Za-z0-9_]*(?:\.[A-Za-z][A-Za-z0-9_]*)*)\s+$/.exec(before)?.[1]);
  }

  context.subscriptions.push(vscode.languages.registerCompletionItemProvider("mojj", {
    provideCompletionItems(document, position, _token, completionContext) {
      const line = document.lineAt(position.line).text;
      const left = line.slice(0, position.character);
      const word = /[A-Za-z0-9_]+(?:\.[A-Za-z][A-Za-z0-9_]*)*\.?$/.exec(left)?.[0];
      if (word && !/^[A-Za-z]/.test(word)) return [];
      const symbol = !word && /(?:[io]\.|[^\s\w])$/.exec(left)?.[0];
      const prefix = word || symbol || "";
      const start = position.character - prefix.length;
      const suffix = symbol || verbSymbols.has(prefix) ? "" : /^[A-Za-z0-9_]*(?:\.[A-Za-z][A-Za-z0-9_]*)*/.exec(line.slice(position.character))[0];
      const range = new vscode.Range(position.line, start, position.line, position.character + suffix.length);
      const items = [];
      function suggest(label, role, itemKind, priority) {
        if (!label.startsWith(prefix)) return;
        const item = new vscode.CompletionItem(label, itemKind);
        item.detail = role;
        item.sortText = priority + label;
        item.range = range;
        items.push(item);
      }
      const axis = allowsAxis(document, position.line, line.slice(0, start));
      if (axis) suggest("axis", "Mojj conjunction · select an array axis", kind.Operator, "0");
      if (completionContext.triggerCharacter === " ") return items;
      for (const name of precedingNames(document, position.line)) {
        if (!entries.has(name) && !(axis && name === "axis")) {
          suggest(name, "Mojj noun assigned above", kind.Variable, "1");
        }
      }
      for (const [label, { role, itemKind }] of entries) {
        if (!prefix && /^(?:numpy|scipy)[_.]/.test(label)) continue;
        suggest(label, role, itemKind, "2");
      }
      return items;
    },
  }, " ", "."));
}

module.exports = { registerCompletions };
