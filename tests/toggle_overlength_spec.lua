local function load_plugin(opts)
    local plugin = require("toggle-overlength")
    plugin.setup(opts)
    return plugin
end

local function overlength_matches(win)
    return vim.tbl_filter(function(match)
        return match.group == "OverLength"
    end, vim.fn.getmatches(win))
end

local function colorcolumn(win)
    return vim.api.nvim_get_option_value("colorcolumn", { scope = "local", win = win })
end

-- setup ---------------------------------------------------------------------

test("setup registers the ToggleHiOverLength command", function()
    load_plugin()
    eq(2, vim.fn.exists(":ToggleHiOverLength"))
end)

test("require alone registers no command", function()
    require("toggle-overlength")
    eq(0, vim.fn.exists(":ToggleHiOverLength"))
end)

test("setup sets no keymap by default", function()
    load_plugin()
    eq("", vim.fn.maparg("<leader>th", "n"))
end)

test("setup maps the configured keymap", function()
    load_plugin({ keymap = "<leader>th" })
    eq(true, vim.fn.maparg("<leader>th", "n", false, true).callback ~= nil)
end)

test("setup defines the highlight group from guibg", function()
    load_plugin({ guibg = "#112233" })
    eq(0x112233, vim.api.nvim_get_hl(0, { name = "OverLength" }).bg)
end)

test("setup keeps defaults for options that are not given", function()
    local plugin = load_plugin({ column_length = 80 })
    plugin.toggle()
    eq("80", colorcolumn(0))
    eq(0x592929, vim.api.nvim_get_hl(0, { name = "OverLength" }).bg)
end)

-- toggle --------------------------------------------------------------------

test("toggle works without setup using defaults", function()
    local plugin = require("toggle-overlength")
    plugin.toggle()
    eq("120", colorcolumn(0))
    eq(1, #overlength_matches(0))
end)

test("toggle on sets colorcolumn and adds exactly one match", function()
    local plugin = load_plugin({ column_length = 100 })
    plugin.toggle()
    eq("100", colorcolumn(0))
    local matches = overlength_matches(0)
    eq(1, #matches)
    eq("\\%101v.\\+", matches[1].pattern)
end)

test("toggle off removes the match and clears window variables", function()
    local plugin = load_plugin()
    plugin.toggle()
    plugin.toggle()
    eq(0, #overlength_matches(0))
    eq(nil, vim.w.overlength_match_id)
    eq(nil, vim.w.overlength_prev_cc)
end)

test("toggle off restores the user's own colorcolumn", function()
    vim.wo.colorcolumn = "60,70"
    local plugin = load_plugin()
    plugin.toggle()
    plugin.toggle()
    eq("60,70", colorcolumn(0))
end)

test("repeated toggling leaks no matches", function()
    local plugin = load_plugin()
    for _ = 1, 5 do
        plugin.toggle()
    end
    eq(1, #overlength_matches(0))
    plugin.toggle()
    eq(0, #overlength_matches(0))
end)

test(":ToggleHiOverLength toggles like the Lua function", function()
    load_plugin()
    vim.cmd("ToggleHiOverLength")
    eq(1, #overlength_matches(0))
    vim.cmd("ToggleHiOverLength")
    eq(0, #overlength_matches(0))
end)

test("toggle only affects the current window", function()
    local plugin = load_plugin()
    local first = vim.api.nvim_get_current_win()
    vim.cmd("vsplit")
    local second = vim.api.nvim_get_current_win()
    plugin.toggle()
    eq(1, #overlength_matches(second))
    eq(0, #overlength_matches(first))
    eq("", colorcolumn(first))
end)

-- highlighting --------------------------------------------------------------

test("pattern matches only text beyond the column length", function()
    local plugin = load_plugin({ column_length = 5 })
    plugin.toggle()
    local pattern = overlength_matches(0)[1].pattern
    eq(-1, vim.fn.match("1234", pattern))
    eq(-1, vim.fn.match("12345", pattern))
    eq(5, vim.fn.match("12345X", pattern))
    eq("XYZ", vim.fn.matchstr("12345XYZ", pattern))
end)

-- autocommands --------------------------------------------------------------

test("ColorScheme event restores the highlight group", function()
    load_plugin({ guibg = "#445566" })
    vim.api.nvim_set_hl(0, "OverLength", {})
    vim.api.nvim_exec_autocmds("ColorScheme", {})
    eq(0x445566, vim.api.nvim_get_hl(0, { name = "OverLength" }).bg)
end)

test("showing another buffer keeps the colorcolumn in sync with the match", function()
    local plugin = load_plugin({ column_length = 90 })
    plugin.toggle()
    vim.cmd("enew")
    eq("90", colorcolumn(0))
end)

test("a split window gets the original colorcolumn, not the plugin's", function()
    vim.wo.colorcolumn = "60"
    local plugin = load_plugin()
    plugin.toggle()
    vim.cmd("split")
    eq("60", colorcolumn(0))
    eq(0, #overlength_matches(0))
end)
