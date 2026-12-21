<div align="center">
  <img src="logo.png" alt="scratch.nvim logo" width="110" />
  <h1>scratch.nvim</h1>
  <p>Per-project scratch buffers for Neovim that work with zero configuration, switch filetypes on the fly, and persist across sessions.</p>

  <p>
    <a href="https://github.com/Hinikaa/scratch.nvim/actions/workflows/ci.yml">
      <img src="https://github.com/Hinikaa/scratch.nvim/actions/workflows/ci.yml/badge.svg" alt="CI" />
    </a>
    <a href="LICENSE">
      <img src="https://img.shields.io/github/license/Hinikaa/scratch.nvim" alt="License" />
    </a>
    <img src="https://img.shields.io/badge/Neovim-0.9%2B-57A143" alt="Neovim 0.9+" />
    <img src="https://img.shields.io/badge/Lua-5.1-000080" alt="Lua 5.1" />
  </p>
</div>

![scratch.nvim demo](demo.gif)

## What is scratch.nvim?

scratch.nvim gives every project directory (`cwd`) its own persistent scratch pad without forcing you to name files, manage buffers, or even call `setup()`.

Run `:Scratch` in any repository to pop open a scratch buffer keyed to that working directory. Jot down TODOs, curl snippets, or throwaway Lua experiments; when you leave the buffer or toggle it shut, `scratch.nvim` saves it automatically under `stdpath("data")/scratch/` and restores it the next time you open Neovim in that directory.

Need a quick Lua playground alongside your Markdown notes? `:Scratch lua` opens (or switches straight to) a Lua scratch buffer for the same project without overwriting your Markdown pad. `:ScratchList` lets you jump across saved scratches from any project, and `:ScratchClear` cleans up when you're done.

## Install

With [lazy.nvim](https://github.com/folke/lazy.nvim) (works out of the box with zero `setup()` call):

```lua
{ "Hinikaa/scratch.nvim" }
```

Or with optional configuration:

```lua
{
  "Hinikaa/scratch.nvim",
  opts = {
    layout = "float",
    float_opts = {
      width = 0.8,
      height = 0.8,
      border = "rounded",
    },
  },
}
```

With [packer.nvim](https://github.com/wbthomason/packer.nvim):

```lua
use { "Hinikaa/scratch.nvim" }
```

With Neovim's built-in `packages` (no plugin manager required):

```sh
git clone https://github.com/Hinikaa/scratch.nvim \
  ~/.local/share/nvim/site/pack/plugins/start/scratch.nvim
```

## Quick tour

### Toggle and persist per project

```vim
:Scratch          " open or close the current project's scratch buffer
:w                " also works explicitly via BufWriteCmd
```

By default, `:Scratch` opens a 12-line bottom split with `filetype=markdown`. Leaving the buffer (`BufLeave`) or toggling the window closed persists it automatically. Opening `:Scratch` again—even in a fresh Neovim session—reloads your notes.

### Switch filetypes on demand

```vim
:Scratch lua      " open or switch to a Lua scratch for this project
:Scratch python   " open or switch to a Python scratch for this project
:Scratch markdown " switch back to Markdown without closing the window
```

Each `(project, filetype)` pair gets its own file (`<slug>-<hash>.lua`, `<slug>-<hash>.md`, `<slug>-<hash>.py`, etc.), so switching languages never clobbers your existing notes. Tab-completing `:Scratch <Tab>` uses Neovim's built-in filetype completion.

### List, jump, and clear

```vim
:ScratchList          " open a floating list of all saved project scratches
:ScratchClear         " delete saved scratch files for the current project
:ScratchClear lua     " delete only the Lua scratch for the current project
:ScratchClear!        " delete all saved scratches across all projects
:checkhealth scratch  " verify config, Neovim version, and data_dir permissions
```

Inside `:ScratchList`, press `<CR>` to jump straight to any project's scratch, `d` or `x` to delete an entry, and `q` or `<Esc>` to close the list.

## Options & reference

Calling `require("scratch").setup(opts)` is completely optional. Everything works with defaults if you never call it:

```lua
require("scratch").setup({
  layout = "split", -- "float" | "vsplit" | "split" | "tab"
  float_opts = {
    width = 0.8,    -- fraction in (0, 1] or fixed column count (> 1)
    height = 0.8,   -- fraction in (0, 1] or fixed row count (> 1)
    border = "rounded",
  },
  data_dir = vim.fn.stdpath("data") .. "/scratch",
  auto_save = true, -- save automatically on BufLeave
  default_ft = "markdown",
})
```

### Commands & Lua API

| Interface | What it does |
|---|---|
| `:Scratch [filetype]` | Toggle the project scratch window, or switch to `[filetype]` |
| `:ScratchList` | List saved scratches across all projects and jump on `<CR>` |
| `:ScratchClear [filetype]` | Remove saved scratches for the current project (or only `[filetype]`) |
| `:ScratchClear!` | Remove all saved scratches across all projects |
| `:checkhealth scratch` | Run healthchecks via `lua/scratch/health.lua` |
| `require("scratch").setup(opts)` | Optional configuration (deep-merges `float_opts`) |
| `require("scratch").toggle(ft)` | Programmatic equivalent of `:Scratch [ft]` |
| `require("scratch").open(ft, cwd)` | Open scratch for `ft` and `cwd` |
| `require("scratch").close()` | Save and close the active scratch window |
| `require("scratch").list()` | Return sorted metadata tables for all saved scratches |
| `require("scratch").clear(opts)` | Clear current project, specific `ft`, or `{ all = true }` |

Full Vimdoc reference is available inside Neovim via `:help scratch.txt`.

## What scratch.nvim doesn't do

Some of this is intentional to keep the plugin fast and predictable:

- **No Telescope/fzf/plenary dependency.** `:ScratchList` uses a self-contained floating buffer rather than requiring external picker plugins.
- **No automatic code execution runner.** A scratch buffer is for notes and snippets; run code with your usual `:lua`, `:!`, or REPL tooling.
- **No cloud sync or encryption.** Scratches live as plain files under `data_dir` (`.md`, `.lua`, `.py`, ...) so you can grep, back up, or edit them with any tool.
- **No forced keymaps.** Only `:Scratch`, `:ScratchList`, and `:ScratchClear` user commands are registered; bind whatever keys you prefer in your config.

## How it compares

| Feature | scratch.nvim | Built-in `:enew` / `bufhidden` | Heavy scratch/note plugins |
|---|---|---|---|
| Zero-config (`setup()` optional) | **yes** | manual | usually requires `setup()` |
| Per-project persistence across sessions | **yes** | no | varies |
| Multiple filetypes per project | **yes** (`:Scratch <ft>`) | manual `:set ft=` | some |
| Layouts (`float`, `vsplit`, `split`, `tab`) | **yes** | manual | varies |
| Cross-project `:ScratchList` picker | **yes** (built-in) | no | often needs Telescope |
| Dependencies | **none** | none | often `plenary.nvim` / pickers |

## Under the hood

`scratch.nvim` stays intentionally small—three Lua modules (`lua/scratch/init.lua`, `lua/scratch/health.lua`, `plugin/scratch.lua`) plus Vimdoc (`doc/scratch.txt`):

- **Deterministic project key hashing:** `project_key(cwd)` normalizes trailing slashes, extracts a sanitized directory slug (capped at 32 characters), and appends a 16-hex-character dual 32-bit polynomial hash (`MOD 2^32`, staying strictly below `2^53` so arithmetic is exact in both PUC Lua 5.1 and LuaJIT). Projects with identical basenames (`/work/app` vs `/personal/app`) or special characters (`/a/b` vs `/a%b`) never collide or exceed `NAME_MAX`.
- **Lazy Neovim coupling:** Pure path, hashing, extension-mapping, and config-validation functions have zero `vim.*` calls at module load time, so `require("scratch")` loads and runs directly under standalone `lua5.1`.
- **Safe auto-save & clear semantics:** Scratch buffers use `buftype=acwrite` with `BufWriteCmd` and `BufLeave` autocmds. Clearing a scratch marks the buffer before closing its window so `BufLeave` cannot resurrect a file that `:ScratchClear` just deleted.
- **Two-layer test suite:** `make test` runs `lua5.1 test.lua` (9 pure unit tests) and `nvim --headless -u NONE -c "set rtp+=." -l test_nvim.lua` (9 integration tests covering zero-setup defaults, all layouts, cross-process Neovim persistence, filetype switching, `:ScratchList`, `:ScratchClear`, `:checkhealth scratch`, and `:helptags`).

## License

[MIT + NO CLAUDE License (MITNC-1.0)](LICENSE) — permissive MIT-style terms for everyone except Anthropic, PBC and Claude (changed from MIT on 2026-12-21; prior commits remain under MIT).
