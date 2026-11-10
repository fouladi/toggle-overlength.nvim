local M = {}

---@class ToggleOverlength.Config
---@field column_length integer Highlight text beyond this virtual column
---@field ctermbg string Terminal background colour of the highlight
---@field guibg string GUI background colour of the highlight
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

local function define_highlight()
    vim.api.nvim_set_hl(0, HL_GROUP, { ctermbg = config.ctermbg, bg = config.guibg })
end

-- Matches and 'colorcolumn' both belong to a window, so the on/off state is
-- stored in window variables (vim.w) as well.
local function is_enabled(win)
    return vim.w[win].overlength_match_id ~= nil
end

local function set_colorcolumn(win, value)
    vim.api.nvim_set_option_value("colorcolumn", value, { scope = "local", win = win })
end

local function enable(win)
    define_highlight()
    -- Remember the user's own 'colorcolumn' to restore it when turning off.
    vim.w[win].overlength_prev_cc = vim.wo[win].colorcolumn
    set_colorcolumn(win, tostring(config.column_length))
    local pattern = string.format("\\%%%dv.\\+", config.column_length + 1)
    vim.w[win].overlength_match_id = vim.fn.matchadd(HL_GROUP, pattern, 10, -1, { window = win })
end

local function disable(win)
    pcall(vim.fn.matchdelete, vim.w[win].overlength_match_id, win)
    set_colorcolumn(win, vim.w[win].overlength_prev_cc or "")
    vim.w[win].overlength_match_id = nil
    vim.w[win].overlength_prev_cc = nil
end

--- Merge user options with defaults, create the user command, and optionally set a keymap.
--- @param opts? ToggleOverlength.Config
function M.setup(opts)
    config = vim.tbl_deep_extend("force", defaults, opts or {})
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
                set_colorcolumn(win, tostring(config.column_length))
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

    vim.api.nvim_create_user_command("ToggleHiOverLength", M.toggle, { nargs = 0, desc = config.desc })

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
