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

local function overlength_matches_all(win)
    return vim.tbl_filter(function(match)
        return match.group:match("^OverLength") ~= nil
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
    eq(nil, vim.w.overlength_match_ids)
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

-- multiple columns ----------------------------------------------------------

local function matches_by_group(win)
    local by_group = {}
    for _, match in ipairs(overlength_matches_all(win)) do
        by_group[match.group] = match
    end
    return by_group
end

local THREE_COLUMNS = {
    { column = 120, guibg = "#330000" },
    { column = 80, guibg = "#003300", ctermbg = "green" },
    { column = 100 },
}

test("without columns the legacy group and priority are used", function()
    local plugin = load_plugin({ column_length = 90 })
    plugin.toggle()
    local match = overlength_matches(0)[1]
    eq("OverLength", match.group)
    eq(10, match.priority)
    eq("90", colorcolumn(0))
end)

test("an empty columns list behaves like the legacy single column", function()
    local plugin = load_plugin({ column_length = 90, columns = {} })
    plugin.toggle()
    eq("90", colorcolumn(0))
    eq("OverLength", overlength_matches(0)[1].group)
end)

test("columns set colorcolumn to all columns in ascending order", function()
    local plugin = load_plugin({ columns = THREE_COLUMNS })
    plugin.toggle()
    eq("80,100,120", colorcolumn(0))
end)

test("columns add one match per column and ignore column_length", function()
    local plugin = load_plugin({ column_length = 50, columns = THREE_COLUMNS })
    plugin.toggle()
    local by_group = matches_by_group(0)
    eq("\\%81v.\\+", by_group.OverLength80.pattern)
    eq("\\%101v.\\+", by_group.OverLength100.pattern)
    eq("\\%121v.\\+", by_group.OverLength120.pattern)
    eq(nil, by_group.OverLength)
end)

test("a larger column gets a higher match priority", function()
    local plugin = load_plugin({ columns = THREE_COLUMNS })
    plugin.toggle()
    local by_group = matches_by_group(0)
    eq(true, by_group.OverLength80.priority < by_group.OverLength100.priority)
    eq(true, by_group.OverLength100.priority < by_group.OverLength120.priority)
end)

test("each column uses its own colour and falls back to the top-level one", function()
    load_plugin({ guibg = "#111111", columns = THREE_COLUMNS })
    eq(0x003300, vim.api.nvim_get_hl(0, { name = "OverLength80" }).bg)
    eq(0x111111, vim.api.nvim_get_hl(0, { name = "OverLength100" }).bg)
    eq(0x330000, vim.api.nvim_get_hl(0, { name = "OverLength120" }).bg)
end)

test("toggle off removes all matches and restores colorcolumn", function()
    vim.wo.colorcolumn = "60"
    local plugin = load_plugin({ columns = THREE_COLUMNS })
    plugin.toggle()
    plugin.toggle()
    eq(0, #overlength_matches_all(0))
    eq("60", colorcolumn(0))
    eq(nil, vim.w.overlength_match_ids)
end)

test("repeated toggling with columns leaks no matches", function()
    local plugin = load_plugin({ columns = THREE_COLUMNS })
    for _ = 1, 3 do
        plugin.toggle()
    end
    eq(3, #overlength_matches_all(0))
    plugin.toggle()
    eq(0, #overlength_matches_all(0))
end)

test("ColorScheme event restores every column highlight", function()
    load_plugin({ columns = THREE_COLUMNS })
    for _, name in ipairs({ "OverLength80", "OverLength100", "OverLength120" }) do
        vim.api.nvim_set_hl(0, name, {})
    end
    vim.api.nvim_exec_autocmds("ColorScheme", {})
    eq(0x003300, vim.api.nvim_get_hl(0, { name = "OverLength80" }).bg)
    eq(0x330000, vim.api.nvim_get_hl(0, { name = "OverLength120" }).bg)
end)

test("showing another buffer keeps all columns in colorcolumn", function()
    local plugin = load_plugin({ columns = THREE_COLUMNS })
    plugin.toggle()
    vim.cmd("enew")
    eq("80,100,120", colorcolumn(0))
end)

test("a single entry in columns works", function()
    local plugin = load_plugin({ columns = { { column = 72, guibg = "#abcdef" } } })
    plugin.toggle()
    eq("72", colorcolumn(0))
    eq(0xabcdef, vim.api.nvim_get_hl(0, { name = "OverLength72" }).bg)
end)

-- validation ----------------------------------------------------------------

local function setup_error(opts)
    local plugin = require("toggle-overlength")
    local ok, err = pcall(plugin.setup, opts)
    eq(false, ok)
    return err
end

test("setup rejects a columns value that is not a list", function()
    eq(true, setup_error({ columns = "80" }):find("must be a list", 1, true) ~= nil)
end)

test("setup rejects invalid column numbers", function()
    for _, invalid in ipairs({ 0, -5, 80.5, "80" }) do
        local err = setup_error({ columns = { { column = invalid } } })
        eq(true, err:find("positive integer", 1, true) ~= nil)
    end
end)

test("setup rejects an entry without a column", function()
    eq(true, setup_error({ columns = { { guibg = "#000000" } } }):find("positive integer", 1, true) ~= nil)
end)

test("setup rejects duplicate columns", function()
    local err = setup_error({ columns = { { column = 80 }, { column = 80 } } })
    eq(true, err:find("listed twice", 1, true) ~= nil)
end)

test("setup rejects non-string colours", function()
    local err = setup_error({ columns = { { column = 80, guibg = 123 } } })
    eq(true, err:find("guibg must be a string", 1, true) ~= nil)
end)

test("a rejected setup keeps the previous configuration", function()
    local plugin = load_plugin({ column_length = 70 })
    pcall(plugin.setup, { columns = { { column = 0 } } })
    plugin.toggle()
    eq("70", colorcolumn(0))
end)
