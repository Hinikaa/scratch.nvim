# scratch.nvim

Per-project scratch buffer, toggled and persisted.

## Overview

`:Scratch` opens a small split with a markdown scratch buffer for the
current project (keyed by `cwd`), and toggling it closed saves the
content to `stdpath("data")/scratch/<encoded-cwd>.md`. Reopen it -- even
in a fresh Neovim session -- and your notes for that project are still
there.

## Install

With [lazy.nvim](https://github.com/folke/lazy.nvim):

```lua
{ "Hinikaa/scratch.nvim" }
```

## Usage

```
:Scratch   " toggle the scratch buffer open/closed
```

Content is saved automatically when the scratch window closes.

## Notes

- One scratch file per project directory (`cwd`), not per Neovim
  instance -- switch directories and `:Scratch` opens a different note.
- The cwd-to-filename mapping (`path_for_cwd`) is pure and tested both
  offline (`lua5.1 test.lua`) and via a real headless Neovim round trip:
  write content, close, quit, start a completely fresh instance, reopen,
  confirm the content is still there.

## License

MIT, see `LICENSE`.
