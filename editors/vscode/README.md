# Mojj Explain for VS Code

The scientific pilot completes `numpy.sum` and `scipy.special.entr`, including
after `numpy.s` or `scipy.special.`. Completion replaces the whole qualified
name; `numpy.sum ` offers `axis`. Empty-prefix suggestions focus on core words.
Explain highlights each registered dotted spelling as one verb with its original
source range. Other scientific words retain their flat spellings during the pilot.

Open a `.mojj` file and type to see completions. For example, typing `numpy_`
offers scientific words such as `numpy_multiply` and `numpy_cumsum`. After
a word that accepts an axis, the editor suggests the `axis` conjunction. Names assigned with `=:` on
earlier lines appear as nouns. Use **Trigger Suggest** (Ctrl+Space) to browse
words and symbolic spellings. Completions run locally and work in Restricted Mode.

Select one Mojj phrase and run **Mojj: Explain Selection**. For an assignment,
select its right-hand side. The preview opens beside your source and follows
that phrase as you type. You can move the cursor, collapse the selection, or
edit earlier lines. Typing at either end extends the phrase.

In `numpy_sum axis 0 A`, the preview colors `numpy_sum` as a verb, `axis` as
a conjunction, and `0` and `A` as nouns. One underline marks the derived
verb `numpy_sum axis 0`. Another marks its monadic application to `A`.

The preview updates after a short pause in typing. An incomplete phrase shows
the parser’s diagnostic beside the text. Finish the phrase and its underlines
return automatically. Run the command on a different selection to follow it.
Close the preview or its source document to stop following the phrase.

Use a trusted workspace. In **User Settings**, configure either:

- `mojj.repositoryPath`: absolute path to a trusted Mojj checkout with its pinned
  Pixi environment. `pixi` must be on VS Code's `PATH`.
- `mojj.executablePath`: absolute path to a trusted `mojj` executable, with no
  arguments. This takes precedence over the repository setting and works when
  editing source in other repositories.

When developing from `editors/vscode` in a Mojj checkout, the containing repository
is the default. The extension never discovers or runs a CLI in the edited
workspace. Workspace settings cannot override these executable settings.

The extension uses the checkout’s Pixi Python to run `bin/mojj` directly.
The CLI builds the Mojo parser once per source and toolchain version and reuses
the compiled binary across edits. For first-time environment setup it runs:

```sh
pixi run --manifest-path /absolute/path/to/mojj/pixi.toml mojj explain --html --stdin
```

An explicitly configured executable receives `explain --html --stdin`. Selected
text goes only to standard input; it is never interpolated into a shell command.
The preview disables scripts, commands, and resource loading, and allows the CLI's
inline styles. CLI requests have a 60-second timeout and an 8 MiB output limit.

## Development

Open this directory in VS Code and press F5 to start an Extension Development Host.
Open a source file in that window, select a Mojj phrase, and invoke the command.
There are no build steps or runtime npm dependencies. Run these checks with Node:

```sh
npm run check
npm test
```

To launch the extension host manually from the repository root:

```sh
code --extensionDevelopmentPath="$PWD/editors/vscode" "$PWD"
```

The Explain Selection command requires the Mojj CLI’s `explain --html --stdin` interface.
