-- Minimal test runner without external dependencies.
-- Usage: nvim --headless -u NONE --cmd "set rtp+=." -l tests/run.lua
local results = { passed = 0, failed = 0 }

local function describe_failure(name, err)
    results.failed = results.failed + 1
    io.stderr:write(string.format("FAIL  %s\n      %s\n", name, tostring(err)))
end

---@param name string
---@param body fun()
function _G.test(name, body)
    -- Fresh tab page, so every test starts with an unmodified window.
    vim.cmd("tabnew | tabonly!")
    vim.go.hidden = true
    vim.go.colorcolumn = ""
    package.loaded["toggle-overlength"] = nil
    pcall(vim.api.nvim_del_user_command, "ToggleHiOverLength")
    pcall(vim.api.nvim_del_augroup_by_name, "ToggleOverlength")
    pcall(vim.keymap.del, "n", "<leader>th")
    vim.api.nvim_set_hl(0, "OverLength", {})

    local ok, err = pcall(body)
    if ok then
        results.passed = results.passed + 1
        print("ok    " .. name)
    else
        describe_failure(name, err)
    end
end

---@param expected any
---@param actual any
function _G.eq(expected, actual)
    if not vim.deep_equal(expected, actual) then
        error(
            string.format("expected %s, got %s", vim.inspect(expected), vim.inspect(actual)),
            2
        )
    end
end

for _, spec in ipairs(vim.fn.glob("tests/*_spec.lua", false, true)) do
    dofile(spec)
end

print(string.format("\n%d passed, %d failed", results.passed, results.failed))
os.exit(results.failed == 0 and 0 or 1)
