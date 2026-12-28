local M = {}

---@class ToggleOverlength.Column
---@field column integer Highlight text beyond this virtual column
---@field ctermbg? string Terminal background colour (default: top-level ctermbg)
---@field guibg? string GUI background colour (default: top-level guibg)

---@class ToggleOverlength.Config
---@field column_length integer Highlight text beyond this virtual column
---@field ctermbg string Terminal background colour of the highlight
---@field guibg string GUI background colour of the highlight
---@field columns? ToggleOverlength.Column[] Several columns with own colours; replaces column_length
---@field keymap? string Optional normal-mode keymap for the toggle
---@field desc string Description of the keymap and command (e.g. shown by which-key)
local defaults = {
    column_length = 120,
    ctermbg = "darkgrey",
    guibg = "#592929",
    desc = "Toggle highlight overlength",
}

-- Start with the defaults so toggle() also works when setup() was never called.
---@type ToggleOverlength.Config
local config = vim.deepcopy(defaults)

local HL_GROUP = "OverLength"
local BASE_PRIORITY = 10

---@class ToggleOverlength.Level
---@field column integer
---@field group string Highlight group of the text beyond the column
---@field ctermbg string
---@field guibg string
---@field priority integer

--- Build the highlight levels from the config, ordered by ascending column.
--- Without `columns` this is the single legacy level built from `column_length`.
---@return ToggleOverlength.Level[]
local function resolve_levels()
    if not config.columns or #config.columns == 0 then
        return {
            {
                column = config.column_length,
                group = HL_GROUP,
                ctermbg = config.ctermbg,
                guibg = config.guibg,
                priority = BASE_PRIORITY,
            },
        }
    end

    local entries = vim.deepcopy(config.columns)
    table.sort(entries, function(left, right)
        return left.column < right.column
    end)

    local levels = {}
    for index, entry in ipairs(entries) do
        levels[index] = {
            column = entry.column,
            group = HL_GROUP .. entry.column,
            ctermbg = entry.ctermbg or config.ctermbg,
            guibg = entry.guibg or config.guibg,
            -- A larger column wins where several matches overlap.
            priority = BASE_PRIORITY + index - 1,
        }
    end
    return levels
end

---@param columns ToggleOverlength.Column[]
local function validate_columns(columns)
    if type(columns) ~= "table" then
        error("toggle-overlength: 'columns' must be a list", 3)
    end
    local seen = {}
    for index, entry in ipairs(columns) do
        local column = type(entry) == "table" and entry.column or nil
        if type(column) ~= "number" or column < 1 or column ~= math.floor(column) then
            error(string.format("toggle-overlength: columns[%d].column must be a positive integer", index), 3)
        end
        if seen[column] then
            error(string.format("toggle-overlength: column %d is listed twice", column), 3)
        end
        seen[column] = true
        for _, field in ipairs({ "ctermbg", "guibg" }) do
            if entry[field] ~= nil and type(entry[field]) ~= "string" then
                error(string.format("toggle-overlength: columns[%d].%s must be a string", index, field), 3)
            end
        end
    end
end

---@param levels ToggleOverlength.Level[]
local function colorcolumn_value(levels)
    local columns = vim.tbl_map(function(level)
        return tostring(level.column)
    end, levels)
    return table.concat(columns, ",")
end

local function define_highlight()
    for _, level in ipairs(resolve_levels()) do
        vim.api.nvim_set_hl(0, level.group, { ctermbg = level.ctermbg, bg = level.guibg })
    end
end

-- Matches and 'colorcolumn' both belong to a window, so the on/off state is
-- stored in window variables (vim.w) as well.
local function is_enabled(win)
    return vim.w[win].overlength_match_ids ~= nil
end

local function set_colorcolumn(win, value)
    vim.api.nvim_set_option_value("colorcolumn", value, { scope = "local", win = win })
end

local function enable(win)
    define_highlight()
    local levels = resolve_levels()
    -- Remember the user's own 'colorcolumn' to restore it when turning off.
    vim.w[win].overlength_prev_cc = vim.wo[win].colorcolumn
    set_colorcolumn(win, colorcolumn_value(levels))

    local match_ids = {}
    for _, level in ipairs(levels) do
        local pattern = string.format("\\%%%dv.\\+", level.column + 1)
        table.insert(match_ids, vim.fn.matchadd(level.group, pattern, level.priority, -1, { window = win }))
    end
    vim.w[win].overlength_match_ids = match_ids
end

local function disable(win)
    for _, match_id in ipairs(vim.w[win].overlength_match_ids or {}) do
        pcall(vim.fn.matchdelete, match_id, win)
    end
    set_colorcolumn(win, vim.w[win].overlength_prev_cc or "")
    vim.w[win].overlength_match_ids = nil
    vim.w[win].overlength_prev_cc = nil
end

--- Merge user options with defaults, create the user command, and optionally set a keymap.
--- @param opts? ToggleOverlength.Config
function M.setup(opts)
    local merged = vim.tbl_deep_extend("force", defaults, opts or {})
    if merged.columns ~= nil then
        validate_columns(merged.columns)
    end
    config = merged
    define_highlight()

    local group = vim.api.nvim_create_augroup("ToggleOverlength", { clear = true })
    -- :colorscheme clears all highlight groups; define ours again.
    vim.api.nvim_create_autocmd("ColorScheme", { group = group, callback = define_highlight })
    -- Showing another buffer in the window resets its local 'colorcolumn',
    -- while the match stays: keep the column in sync with the match.
    vim.api.nvim_create_autocmd("BufWinEnter", {
        group = group,
        callback = function()
            local win = vim.api.nvim_get_current_win()
            if is_enabled(win) then
                set_colorcolumn(win, colorcolumn_value(resolve_levels()))
            end
        end,
    })
    -- :split copies 'colorcolumn' but neither the match nor the window
    -- variables: give the new window the user's original column back.
    vim.api.nvim_create_autocmd("WinNew", {
        group = group,
        callback = function()
            local win = vim.api.nvim_get_current_win()
            local prev = vim.fn.win_getid(vim.fn.winnr("#"))
            if prev ~= 0 and is_enabled(prev) and not is_enabled(win) then
                set_colorcolumn(win, vim.w[prev].overlength_prev_cc or "")
            end
        end,
    })

    vim.api.nvim_create_user_command("ToggleHiOverLength", M.toggle, { desc = config.desc })

    if config.keymap then
        vim.keymap.set("n", config.keymap, M.toggle, { silent = true, desc = config.desc })
    end
end

--- Toggle the overlength highlighting for the current window.
function M.toggle()
    local win = vim.api.nvim_get_current_win()
    if is_enabled(win) then
        disable(win)
    else
        enable(win)
    end
end

return M
