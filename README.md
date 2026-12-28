# toggle-overlength.nvim

A Neovim plugin to toggle the highlighting of text exceeding the
column length.

![alt text](doc/images/toggle-overlength.gif)

# Installation

Install the plugin with your package manager:

[lazy.nvim](https://github.com/folke/lazy.nvim):

Default configuration with a column length of `120`:

```lua
{
    "fouladi/toggle-overlength.nvim",
    config = function()
        require("toggle-overlength").setup({})
    end,
}
```

Custom column length, colours, and keymap:

```lua
{
    "fouladi/toggle-overlength.nvim",
    config = function()
        require("toggle-overlength").setup({
            column_length = 80,      -- Set column length to 80
            ctermbg = "red",         -- Set terminal background color to red
            guibg = "#ff0000",       -- Set GUI background color to red
            keymap = "<leader>th",   -- Optional: set a toggle keymap
            desc = "Toggle highlight overlength", -- Optional: keymap description
        })
    end,
}
```

## Several columns with own colours

Use `columns` to highlight more than one column, each with its own colour.
`:ToggleHiOverLength` toggles all of them at once. A colour that is left out
falls back to the top-level `ctermbg` / `guibg`.

```lua
require("toggle-overlength").setup({
    columns = {
        { column = 80, guibg = "#3a3a00", ctermbg = "yellow" },
        { column = 100, guibg = "#4a2a00", ctermbg = "brown" },
        { column = 120, guibg = "#592929", ctermbg = "red" },
    },
})
```

Text beyond each column is highlighted in that column's colour. Where
columns overlap, the largest column wins, so text beyond column 120 shows
the colour of column 120. All columns appear in `colorcolumn`. When `columns`
is set, `column_length` is not used. Without `columns` nothing changes.
Each column must be a positive integer and may be listed only once;
otherwise `setup()` raises an error.

# Usage

After setup, the `:ToggleHiOverLength` command is available. It works as
a toggle — the same command turns highlighting on and off.

### Command

`:ToggleHiOverLength` — toggle overlength highlighting for the current window.

### Key Mapping

No keymap is set by default. Pass `keymap` in the setup options to bind one:

```lua
require("toggle-overlength").setup({ keymap = "<leader>th" })
```
The keymap gets the description `Toggle highlight overlength` (shown e.g. by
which-key). Override it with the `desc` option.

# Development

Run the tests (requires Neovim, no other dependencies):

```sh
make test
```
