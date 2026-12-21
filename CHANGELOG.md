# Changelog

Notable changes to this fork of `zHaOdANiuu/.emacs.d`, newest first inside each group. It loosely follows [Keep a Changelog](https://keepachangelog.com/). The fork has no releases yet, so all changes are under "Unreleased". Changes of the Upstream before the fork are not listed.

## Unreleased

### Added
- `denote-org` (GNU ELPA) adds Org dynamic blocks for Denote links, backlinks, and files, links to single Org headings (`denote-org-link-to-heading`), and backlinks for a heading. `SPC d e` (`C-c d e`) runs `denote-org-extract-org-subtree`: it moves the Org subtree at point into a new Denote note, with the heading as the title, and leaves no link in the source.
- `SPC j m` (`C-c j m`) moves the Org subtree at point (for example from `~/org/notes.org`) to the end of today's Journal entry, as a level-1 heading with the time before its title: `** Test` becomes `* 19:00 Test`. Children keep their relative levels, and the TODO keyword, priority, tags, and COMMENT stay. It saves the Journal entry first, then cuts the subtree and saves its file. A read-only source, or a source or Journal entry with unsaved changes, gives an error and changes no file. When the source changes during the move, the subtree stays there, and the Journal entry already has the copy.
- In `M-x calendar`, `h` and `l` move by one day, and `j` and `k` move by one week (`init-local-hel.el`). `h` no longer shows the holidays of the date; use `M-x calendar-cursor-holidays`.
- `SPC j u` (`C-c j u`) turns each bare URL on the current line into an Org link with the page title, as a Journelly sync does. It needs the network. When no URL gets a title, it gives an error and changes nothing.
- `SPC j h` (`C-c j h`) in an Org buffer inserts a heading with a link to a Journal heading, after the current subtree: it reads a day (today by default), then a heading of that day's Journal entry. `SPC j t` (`C-c j t`) in a Journal entry adds a link to the Journal heading at point to the end of the Notes Inbox (the `* Inbox` heading in `~/org/notes.org`) and saves that file. Both commands give an error, and change no file, when the Journal entry or the Notes file has unsaved changes. A heading with no `CUSTOM_ID` gets one, in the form that Denote uses, and the entry is saved.
- Plain `special-mode` buffers start in Hel Normal state (`init-local-hel.el`), so `v`, arrow keys, `y`, `Esc`, and `q` select, copy to the clipboard, clear selections, and close the window immediately; derived `special-mode` buffers keep Hel Emacs state and enter Normal state with extending selection on `v`.
- `SPC j s` (`C-c j s`) runs `journelly-denote-sync` (pinned at `v0.3.2` in `init-local-package-list.el` through `async-installer`), incrementally syncing new entries, three-way in-place updates, and resized photos from iCloud `Journelly.org` into `~/org/note/journal/` without modifying `Journelly.org`. Also autoloads `journelly-denote-sync-all`, `journelly-denote-preview`, `journelly-denote-preview-all`, `journelly-denote-preview-existing-links`, and `journelly-denote-convert-existing-links`.
- `my/denote-journal-add` adds a `* HH:MM` heading with a text to today's Denote journal entry and saves it, so a shell can write to the journal: `emacsclient -e '(my/denote-journal-add "text")'`. It creates the entry when the day has none.
- `SPC j i` (`C-c j i`) opens the Journelly journal from iCloud Drive read-only, so Emacs does not overwrite the edits of the Journelly app. On a machine without the file, the key gives an error.
- Emacs runs in GMT+8 whatever the system time zone is (`init-local-time-zone.el`), so the agenda, its "now" line, the calendar, Org timestamps, and the Denote journal use GMT+8 days and times. Git, shell commands, and other subprocesses keep the system zone. When the system zone is already GMT+8, only the zone name changes (`+08` for `CST`).
- scmpuff in Eshell (`init-local-scmpuff.el`): `gs` prints the numbered, colored Git status and sets `$e1`, `$e2`, ... to its files. `git add`, `commit`, `blame`, `log`, `rebase`, `merge`, `checkout`, `diff`, `rm`, `reset`, and `restore` take those numbers and ranges such as `1-3`, through `scmpuff exec`, and `git add` prints the status again. `gdte 1 3` (or file names, or nothing for every changed file) runs Ediff on the unstaged changes in the running Emacs, one file after another; zsh `gdt` starts a terminal Emacs instead. `gdtec` does the same for the staged changes, as zsh `gdtc` (`git difftool --cached`). The aliases `ga`, `gd`, `gco`, and `grs` pass their arguments. `gs` no longer opens Magit status. Without the `scmpuff` program, startup shows a warning and none of these commands exist.
- Eshell (`init-local-eshell.el`) has the aliases and startup scripts of the Earlier configuration (`eshell/alias`, `eshell/profile-mac`, `eshell/profile-windows`), a history that skips `ls` lines and stores `cd` with an absolute path, buffer names with the project and directory, Corfu and Cape completion, syntax highlighting, autosuggest, `z` jumps (`eshell-z`), and `eshell/update-claude-plugins`. `SPC e c` (`C-c e c`) opens Eshell in the directory of the current buffer. Eshell programs run on a pty: the Base sets `process-connection-type` to nil, and `eza`, the `ls` alias, then waits for its file names on stdin, so a bare `ls` never finished. The history and last directories stay in `eshell/`, and Git ignores them. `eshell-git-prompt` is not installed, because the Earlier configuration never chose a theme.
- `M-=` in a `vc-dir` buffer runs `vc-ediff` on the marked files or the file at point, as in the Earlier configuration (`init-local-vc.el`). `=` stays on `vc-diff`. When you quit Ediff, you return to `vc-dir`: the Base saved the window layout after `vc-version-ediff` had already visited the file, so an advice now saves it before.
- `SPC d j` (`C-c d j`) joins the selected lines with no space between them, so a URL that was split over lines becomes whole again. With one line or no selection, it joins the current line and the next line.
- `SPC o g a` (`C-c o g a`) moves the heading at point, with its children, into an existing Org GTD Project. A heading with no TODO keyword gets `TODO` in the Clarify buffer. If you cancel the Project prompt, the Clarify buffer closes, so the next run copies the current heading. The Agenda task menu moved to `SPC o g A`.
- Ghostel copies non-empty mouse selections to the clipboard when you release the mouse button.
- In Dired, press `'` once to go to the parent directory in either Hel state.
- `telega`, the Telegram client, on macOS only (`init-local-telega.el`); no other system installs or loads it. It uses no proxy: it disables the proxy that TDLib saved in an earlier run before each login. It needs TDLib 1.8.66 or newer: nix-config links it to `~/.local/share/tdlib` on the Apple silicon Macs, and the first `M-x telega` offers to build `telega-server` there. The Intel Mac has no TDLib. It uses the Symbola font (installed by nix-config) as the last fallback, as the telega FAQ advises, so symbols that macOS fonts lack no longer show as hex boxes; without the font, the first `M-x telega` shows a warning. Telega buffers start in Hel Normal state for `h`, `j`, `k`, and `l` navigation. In chat input, press `i` to type and `TAB` to open the completion popup next to the input. The Leisure menu has its entry back on macOS.
- `SPC g t` (`C-c g t`) translates with `gt` and StarDict (`sdcv`), between English and Chinese, as in the Earlier configuration. Without `sdcv`, startup shows a warning and the key is not bound.
- Harper, an offline grammar checker, runs through Eglot in Org, Markdown, and text buffers (`init-local-harper.el`). `SPC e g g` (`C-c e g g`) turns it on or off in the current buffer, and `SPC e g a` (`C-c e g a`) shows the fixes for a mark. No mode hook starts it, because Harper marks Org syntax too. It uses the American dialect and the user dictionary `~/.config/harper-ls/dictionary.txt`. nix-config installs `harper-ls`; without it, Eglot shows a warning when it loads.
- A terminal-only session (`emacs -nw`) loads only the Base, Hel, the Modus theme, and Markdown mode (`init-local-tui.el`). It has no case guard, so it does not protect `~/org` from case damage: do not edit those files there. The Base's `init-lang`, `init-www`, and `init-home` (language modes, EWW, Gnus, ERC, the start screen) do not load there: `init.el` skips them and saves about 115 ms, and the session opens in `*scratch*`. The theme adds about 13 ms and Markdown about 3 ms. `use-package` installs nothing there. The whole start takes about 0.45 s (`emacs -nw -Q`: 0.16 s). It starts no server, no Anvil workers, and no `async-installer`, so it can run next to Emacs.app.
- Built-in Which-Key shows Hel leader menus after 1.5 seconds, matching the Earlier configuration. Menu labels describe this fork's commands, including VC, proofreading, Ghostel, and Org GTD.
- `SPC n b r` (`C-c n b r`) posts the region to Blinko, a note server. `M-x my/blinko-post-buffer` and `M-x my/blinko-post-content` post the buffer or typed text. The server and token come from auth-source (`login apikey`); with several such entries, set `my/blinko-endpoint`. The client is the `blinko.el` of the Earlier configuration, rewritten in the Local layer.
- `SPC g p` (`C-c g p`) proofreads selected text with `llm`; a prefix argument asks for a freer rewrite. The original and suggestion stay together in a merge conflict, with changed words highlighted. Endpoint settings stay in a Git-ignored file, and credentials come from auth-source.
- `README.org` has the one-time steps that build the `markdown` and `markdown-inline` tree-sitter grammars, so `.md` files open in `markdown-ts-mode`. The Base skips its Markdown setup until both grammars exist, so a new machine had no Markdown styling. Windows needs `scoop install gcc` for the build (see `docs/windows-setup.md`), and `scripts/windows-setup.ps1` prints this as a next step.
- In Dired, `/` goes to a file (`my/dired-goto-file-or-folder`) and `K` kills lines (`dired-do-kill-lines`), in both Hel states. `/` replaces the buffer search there. When the listing does not have the folder of the file, `/` opens that folder. A missing file, or a line that `K` or omit mode hides, gives an error.
- `SPC z t` (`C-c z t`) runs `zoxide-travel`: pick a ranked directory in the fido list and open it. The key and the package exist only when the `zoxide` program is on `PATH`; without it, startup shows a warning and goes on.
- The `org-case-check` skill (ported from the Earlier configuration) and the `elisp-reviewer` agent, which checks Emacs Lisp changes against the rules of this fork.
- `scripts/windows-setup.ps1` makes `anvil-stdio.cmd` in `~\.local\bin` and puts that folder on the user `PATH`, so MCP clients can start the Anvil bridge on Windows.
- Anvil runs on Windows too and starts by itself on macOS and Windows. Its `worker` module is on and its `org` module stays off. The bridge script `anvil-stdio.sh` lives in the config root.
- `scripts/windows-setup.ps1` checks for Aporetic Sans Mono and MonoLisa and can install fonts from a folder (`-FontDir`).
- `scripts/windows-setup.ps1` and a "New Windows PC" section in `docs/windows-setup.md` set up a new Windows PC: Scoop, programs, the fork, `auto-save`, and fonts.
- A Vim-style tab bar with `M-1` to `M-9` for tabs.
- Herdr (the agent multiplexer) on Windows as well as macOS.
- A saved undo history (`undo-fu-session`), with `C-r` as the built-in redo.
- `auto-save` loads from its checkout (`~/github/auto-save`) and is skipped with a warning when the checkout is missing.
- Herdr, the agent multiplexer, as a pinned Git package.
- Ghostel with Hel, a vi copy mode, fixes for upstream bugs, and a shell for Windows.
- `marginalia` and `nerd-icons-completion` on top of fido, for file details and icons.
- The Modus Operandi Tinted theme, and MonoLisa and Maple Mono in the font lists.
- Vulpea, the note database.
- Denote and the Denote journal.
- `org-gtd` for capture, clarify, organize, and engage.
- An append-and-review note in Org.
- Org clocking, reminders, and agenda order from the Norang guide.
- Org moves to the Local layer, with `org-directory` set to `~/org`.
- Hel and `hel-leader`, with one leader table (`my/hel-leader-bindings`) and the Hel state in the mode line.
- Anvil (AI tools that run inside Emacs), at first off by default.
- The pinned Git packages install through `async-installer`.
- JIT native compilation is on, except on Windows. There a helper turns it off and loads no `.eln` file, because Defender scans each `.eln` file as a DLL and makes loading much slower (ADR 0001).
- The case guard, the PATH import for macOS, and `ws-butler`; `init.el` loads the Local layer with one `(require 'init-local)` line.
- `./test-startup.sh` loads the config in batch Emacs and runs the checks in `tests/startup/checks.el`. The CI workflow runs it on macOS (GUI build) and Windows, and a second time on the installed state, but GitHub Actions is off for this repository.

### Changed
- The glossary is now `GLOSSARY.md`, not `CONTEXT.md`, the current name that the agent skills use. `AGENTS.md` and the `elisp-reviewer` agent name the new file.
- `AGENTS.md` says that CI is off, so local test runs are the only check, and Windows is not tested.
- In Hel Normal state, `gh` and `gl` move to the beginning and the end of the line without a selection (`init-local-hel.el`). `gH` and `gL` move there and select the text, as `gh` and `gl` did before. After `v`, `gh` and `gl` still extend the selection.
- Long lines wrap at word boundaries in Org and Markdown buffers (`visual-line-mode`, `init-local.el`), in GUI and terminal sessions. The Base truncates long lines in every other buffer.
- Long lines wrap in Ediff buffers (`init-local-vc.el`). When you quit Ediff, a buffer that did not wrap before goes back to truncated lines.
- Denote has one folder, `~/org/note/` (`init-local-denote.el`). A new note is an Org file, not Markdown, and the journal is the `journal/` folder below it, so links and searches cover both. Move an existing `~/org/journal/` to `~/org/note/journal/`, then restart Emacs. The notes in the Obsidian vault are outside this folder, so Denote does not find them.
- Windows now uses Maple Mono NL NF CN first for default, Chinese, Greek, box, block, geometric, and Braille ranges, with OpenMono Nerd as the primary fallback (`nn-font-init` in `init.el`). Extra ranges now prepend each installed monospace font in priority order instead of overwriting the fallback list, and `braille` falls back to Segoe UI Symbol (or Apple Symbols) instead of Segoe UI, so missing Geometric Shapes (such as `U+25D0`) and Braille keep 1-column fallback glyphs.
- Quitting Ediff no longer asks "Kill buffer A?" for each unmodified buffer (`init-local-vc.el`). `ediff-keep-variants` is now t, so your files and buffers stay open, and the unmodified `FILE.~REV~` copies that `vc-ediff` makes are killed.
- `SPC g p` (`C-c g p`) now puts the proofread text on the next line, with no conflict markers, and highlights the changed words in both lines. The merge-conflict version moved to `SPC g P` (`C-c g P`).
- The default font height (`nn-font-init` in `init.el`) is 100 on Windows and 160 on every other system. It was 140 on every system that is not macOS.
- The Eshell aliases `gps` (`git push`) and `gpl` (`git pull`) are now `gu` (`git push`) and `gf` (`git pull --ff-only`). `gplr` and `gpt` stay.
- The Denote journal (`init-local-denote-journal.el`) keeps one Org file for each day in `~/org/note/journal/`, named like `20261130T224641__journal.org` with no title. `SPC j n` opens today's entry and adds a `* HH:MM ` heading at its end, in Hel insert state. `SPC j o` opens or creates today's entry, `SPC j l` links to an entry, and `SPC j c` captures a `* HH:MM` heading into today's entry through `denote-journal-capture` (`org-capture` template `j`). In `M-x calendar`, days with an entry are bold in the link color of the theme (blue in Modus); `N` opens or creates the entry for the day at point, and `F` or `RET` opens it. The Markdown commands that carried open todos forward and added `# HH:MM #` headings are gone.
- `SPC o g a` writes `TODO` on a heading that has no TODO keyword, instead of refusing it. After you confirm the Project, Org GTD may still set `NEXT` when the task is ready.
- Org agenda no longer adds agenda files to `recentf` when it only opens them in the background. A file goes into `recentf` the first time a window shows it.
- Dired uses a block cursor in Hel Emacs state without changing its keybindings.
- Fido file prompts, including `Load file:`, sort local files by modification time, newest first.
- Telega on macOS draws two-line avatars without gaps, uses Nerd Font glyphs for both checkmarks and the close button when the font is available, and redraws open chats and the root view when you enable a theme.
- `early-init.el` no longer loads `package.el` at start, in any session (about 75 ms). `package.el` loads when a command needs it, and the `package` settings (archives, quickstart, signature check) apply then.
- Proofreading no longer shows the `llm` non-free API license warning.
- Dired starts in Hel Emacs state, so Dired's own `m`, `u`, `d`, `C`, and `R` keys work without `Esc`. `h`, `j`, `k`, and `l` still move, and the leader `SPC` still works.
- Dired sorts files and directories by modification date, newest first (`-Ahlt --time-style=long-iso`), as in the Earlier configuration. A newer file stays above an older directory. `-A` hides `.` and `..`. The GNU-only `--time-style` is dropped when `ls` rejects it, so a stock macOS `ls` still opens Dired.
- Olivetti no longer starts by itself in Gnus article, EWW, Org, or Markdown buffers. Run `M-x olivetti-mode` when you want it.
- Markdown buffers no longer show the fill-column indicator, because a line longer than `fill-column` hid the bar.
- Links open in the system browser, not in EWW (`browse-url-browser-function` is `browse-url-default-browser`). `M-x eww` and `C-c /` still open EWW.
- Symbols and punctuation use the default monospace font when it has the glyph (`use-default-font-for-symbols` is `t`; the Base set `nil`), so Ghostel and Herdr keep 1-column symbols instead of falling back to Apple Symbols or Segoe UI Symbol. A glyph that the default font lacks, such as `⎿`, still falls back.
- The Emacs server has the default name `server`, so plain `emacsclient` reaches it.
- Aporetic Sans Mono is the first font on Windows, and MonoLisa is the first font on macOS.
- Tabs use the built-in tab keys.
- `TAB` in fido inserts the selected candidate.
- `F5` runs `dape` again.
- The Base lets async native compilation run.
- Package archives are the official ones; the signature check is off on Windows only.
- The post-startup checks moved into `tests/startup/checks.el`.
- The fork is set up: the personal identity is out of the Base, and a startup test, CI, and docs are added.

### Fixed
- The mode line reads `.git` `gitdir:` files in linked worktrees and submodules without error and shows the checked-out branch (`init-local-mode-line.el`), instead of failing when `.git` is not a directory.
- Windows batch tests use byte code and native paths, and startup checks accept an unset Telega hook outside macOS. The scmpuff color test skips on Windows because Emacs has no pseudo-terminal there. Emacs keeps GMT+8 without changing the time zone of Windows subprocesses.
- Eshell lists the current directory with eza on a pipe, even when `--icons` takes an optional value.
- Without Aspell, automatic Flyspell stays off and startup warns.
- Telega installs on first use on macOS only.
- Math letters (`U+1D400` to `U+1D7FF`), which some people use in their names on X, show as letters and not as hex boxes (`init-local-themes.el`). The font is STIX Two Math on macOS and Segoe UI Symbol on Windows.
- Anvil's MCP discovery reply includes the cache fields Codex 0.174.0 needs to connect to `anvil` and `emacs-eval`.
- `C-c m` (`my/herdr-send-raw`) sends a reply line such as `• ! git status` as `! git status`, so Claude Code runs it as a bash command. It removed only the `❯` and `⏺` marks, not the `■` and `•` list bullets.
- The `SPC g` Which-Key label is now "git / text / ghostel". Which-Key cuts labels at 27 characters, so "git / translate / proofread / ghostel" showed as "git / translate / proofre..".
- Eshell no longer fails after each command when `~/.z` has a line without `|`. eshell-z reads that file after each command and could not parse such a line. When the read fails, the line is now removed from the file and the file is read again.
- `TAB` in Eshell completes commands and file names again with the Corfu popup. `esh-autosuggest` turns on `company-mode`, and its remap sent `TAB` to company, which searched only the Eshell history and said "No completion found". Company now leaves `TAB` alone, and Eshell turns on `corfu-mode`, because the Base turns it on only in `prog-mode`. The history preview still works with `<right>`, `C-f`, and `M-f`. In the Eshell popup, `RET` inserts the candidate and runs the line (`cd`, `TAB`, pick a directory, `RET`), and `TAB` only inserts it; other buffers keep `RET` as before. When the typed input is already a valid directory, the popup selects that input, not the first candidate, so `cd var/` `TAB` `RET` runs `cd var/`.
- Eshell on Windows decodes external process output as UTF-8 (`utf-8-dos`) instead of the legacy system code page (`locale-coding-system`), so UTF-8 output such as `eza` Nerd Font icons no longer renders as garbled text and raw bytes. Command-line arguments and stdin still use the system code page.
- `eza` in Eshell no longer hangs on Windows or other pipe-only sessions when invoked without a path argument. Because Emacs on Windows has no pty support, `eza` waited for file names on stdin; a buffer-local `eshell-named-command-hook` now appends `.` when needed, and all `eza` aliases in `eshell/alias` forward `$*`.
- The Magit status of `magit-fast` (Base) labels files with theme faces, so "modified" is readable on Modus Operandi Tinted. The package used fixed Catppuccin Mocha colors, and its pale yellow had a contrast of 1.2 on the light theme. A startup check covers it.
- `$EMACSC` in Eshell on macOS is `emacsclient` from the PATH. The old path inside `Emacs.app` does not exist on this Emacs build.
- Eshell starts in Hel Insert state, so you can type a command at once. Hel chose Normal state, where `l` and `s` are commands and `RET` does not run the line. A startup check covers it. `Esc` goes to Normal state.
- Copying in a terminal-only session (`emacs -nw`) inside Herdr reaches the system clipboard. Herdr does not report OSC 52 support, so Emacs never turned copy on; `init-local-tui.el` now turns it on. Kitty and other terminals that pass the sequence work the same.
- In Dired, `h`, `j`, `k`, and `l` move in Hel Emacs state, the state Dired starts in. Dired's own `j` opened "Goto file:" and did not move down.
- Organizing a Project in `org-gtd` no longer fails with "State `NEXT' not valid in this file": `org-todo-keywords` is `TODO NEXT WAIT | DONE CNCL`, and a startup check covers it.
- The cutover review: `scripts/windows-setup.ps1` identifies the fork by `user-lisp\init-local.el` and not only by its URL, the docs say to run only one Emacs, and they warn that an Emacs run as administrator gets no worker daemons.
- The minibuffer frame fits a multi-line prompt, caps its height, and uses the editor background.
- Box and block characters draw with MonoLisa.
- The fringe has the text background.
- `project` loads before Ghostel can load.
- Dired picks the `ls` program again after the PATH import, and drops the GNU-only option when the program rejects it.
- A failure to load Hel no longer stops the Local layer.
- `async-installer` is not upgraded with the other VC packages.
- The load-path filter is set only when its callees are loaded.
- Several test fixes: file names compare with `file-equal-p` and `expand-file-name`, and the startup check lists Dired with plain switches.

### Removed
- Vulpea, the note database (`init-local-vulpea.el`), and its `C-c v` keys. Org no longer starts its autosync, so a first Org buffer no longer syncs the notes. The package in `elpa/` and the database `var/vulpea/vulpea.db` stay on disk; delete them if you want the space.
- The `simple-mpv` music player.
