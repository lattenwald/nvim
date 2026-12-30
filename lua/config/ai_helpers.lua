local M = {}

local prefs_file = vim.fn.stdpath("data") .. "/ai_helpers.yaml"
local prefs = nil

local function read_prefs()
    local data = require("config.utils").load_yaml(prefs_file, true)
    if type(data) ~= "table" then
        return nil
    end
    return {
        order = type(data.order) == "table" and data.order or {},
        disabled = type(data.disabled) == "table" and data.disabled or {},
        last = type(data.last) == "string" and data.last or nil,
    }
end

local function get_prefs()
    prefs = prefs or read_prefs() or { order = {}, disabled = {} }
    return prefs
end

local function save_prefs()
    require("config.utils").save_yaml(prefs_file, prefs, true)
end

-- Terminal configuration (can be overridden in setup)
M.terminal_config = {
    type = "float", -- "float" or "split"
    position = "right", -- for split: "right", "left", "top", "bottom"
    size = 0.5, -- for split: fraction of screen (0.0-1.0)
}

-- Helper configurations
M.helpers = {
    antigravity = {
        name = "Antigravity",
        cmd = "agy --add-dir .",
        icon = "󰊭",
    },
    droid = {
        name = "Droid",
        cmd = "droid",
        icon = "󰚩",
    },
    codex = {
        name = "Codex",
        cmd = "codex",
        icon = "󰧑",
    },
    cursor = {
        name = "Cursor",
        cmd = "cursor-agent",
        icon = "",
    },
    opencode = {
        name = "OpenCode",
        cmd = "opencode",
        icon = "󱚟",
    },
}

local claude_personal_dir = vim.fn.expand("~/.claude-personal")

function M.claude_has_personal_config()
    return vim.fn.isdirectory(claude_personal_dir) == 1
end

local function sync_personal_links()
    vim.fn.system({ "bash", vim.fn.expand("~/.claude/scripts/sync-personal-links.sh") })
end

local claude_env = { CLAUDE_CODE_DISABLE_TERMINAL_TITLE = "1" }

M.helpers.claude_code = {
    name = "Claude Code",
    cmd = "claude",
    icon = "✻",
    env = claude_env,
}

if M.claude_has_personal_config() then
    M.helpers.claude_personal = vim.tbl_extend("force", M.helpers.claude_code, {
        name = "Claude Code (personal)",
        env = vim.tbl_extend("force", claude_env, { CLAUDE_CONFIG_DIR = claude_personal_dir }),
        before_spawn = sync_personal_links,
    })
    M.helpers.claude_code.name = "Claude Code (work)"
end

M.terminal_instances = {}

-- Machine-local map of helper -> env var -> pass entry, e.g.
--   opencode:
--     OPENROUTER_API_KEY: api/openrouter
local env_file = vim.fn.stdpath("data") .. "/ai_helper_env.yaml"
local env_cache = nil
local env_cache_mtime = nil
-- Resolved values, cached for the session so gpg-agent is hit once per entry.
local secrets = {}

-- Memoized; reloaded whenever ai_helper_env.yaml's mtime changes.
local function read_env_map()
    local stat = (vim.uv or vim.loop).fs_stat(env_file)
    local mtime = stat and stat.mtime
    if env_cache and env_cache_mtime and mtime and env_cache_mtime.sec == mtime.sec and env_cache_mtime.nsec == mtime.nsec then
        return env_cache
    end

    -- Silent: the file is optional. load_yaml requires lyaml lazily, keeping it off the startup path.
    local parsed = require("config.utils").load_yaml(env_file, true)

    env_cache = type(parsed) == "table" and parsed or {}
    env_cache_mtime = mtime
    return env_cache
end

-- false marks a failed lookup so a broken entry isn't retried on every spawn.
local function pass_show(entry)
    if secrets[entry] == nil then
        local ok, res = pcall(function()
            return vim.system({ "pass", "show", entry }, { text = true }):wait(15000)
        end)
        if ok and res.code == 0 then
            secrets[entry] = vim.split(res.stdout, "\n")[1]
        else
            secrets[entry] = false
            vim.notify("pass: could not read " .. entry, vim.log.levels.ERROR)
        end
    end
    return secrets[entry] or nil
end

local function helper_env(helper_name)
    local env = vim.deepcopy(M.helpers[helper_name].env or {})
    local mapping = read_env_map()[helper_name]
    if type(mapping) == "table" then
        for var, entry in pairs(mapping) do
            env[var] = pass_show(entry)
        end
    end
    return next(env) and env or nil
end

-- cmd may carry args (e.g. "agy --add-dir ."), so match only the binary token
local function helper_bin(helper)
    return helper.cmd:match("^%S+")
end

function M.is_available(helper_name)
    local helper = M.helpers[helper_name]
    return helper ~= nil and vim.fn.executable(helper_bin(helper)) == 1
end

function M.is_enabled(helper_name)
    return not get_prefs().disabled[helper_name]
end

function M.ordered_helpers()
    local seen, names = {}, {}
    for _, name in ipairs(get_prefs().order) do
        if M.helpers[name] and not seen[name] then
            seen[name] = true
            names[#names + 1] = name
        end
    end
    local rest = vim.tbl_filter(function(name)
        return not seen[name]
    end, vim.tbl_keys(M.helpers))
    table.sort(rest)
    return vim.list_extend(names, rest)
end

function M.enabled_helpers()
    return vim.tbl_filter(function(name)
        return M.is_enabled(name) and M.is_available(name)
    end, M.ordered_helpers())
end

local function is_running(helper_name)
    local term = M.terminal_instances[helper_name]
    return term ~= nil and term:buf_valid() and not term.exited
end

local function running_helpers()
    return vim.tbl_filter(is_running, M.ordered_helpers())
end

local function visible_helpers()
    return vim.tbl_filter(function(name)
        local term = M.terminal_instances[name]
        return term ~= nil and term:valid()
    end, M.ordered_helpers())
end

local function remember_last(helper_name)
    if get_prefs().last ~= helper_name then
        prefs = read_prefs() or prefs -- another nvim may have changed the file
        prefs.last = helper_name
        save_prefs()
    end
end

local function pick_helper(on_choice)
    local names = vim.tbl_filter(function(name)
        return is_running(name) or (M.is_enabled(name) and M.is_available(name))
    end, M.ordered_helpers())
    if #names == 0 then
        vim.notify("No AI helpers enabled. Use :AIHelperManage", vim.log.levels.WARN)
        return
    end
    if #names == 1 then
        return on_choice(names[1])
    end

    local target = visible_helpers()[1] or get_prefs().last
    local confirm_keys = { ["<C-.>"] = { "confirm", mode = { "n", "i" } } }
    vim.ui.select(names, {
        prompt = "AI Helper",
        format_item = function(name)
            local helper = M.helpers[name]
            return helper.icon .. " " .. helper.name .. (is_running(name) and " [running]" or "")
        end,
        snacks = {
            on_show = function(picker)
                for i, name in ipairs(names) do
                    if name == target then
                        picker.list:set_target(i) -- snacks holds the target until row i exists
                        break
                    end
                end
            end,
            win = { input = { keys = confirm_keys }, list = { keys = confirm_keys } },
        },
    }, function(name)
        if name then
            on_choice(name)
        end
    end)
end

function M.manage_helpers()
    local p = get_prefs()

    local function move(picker, delta)
        local item = picker:current()
        local names = M.ordered_helpers()
        local to = item and item.idx + delta
        if not to or to < 1 or to > #names then
            return
        end
        names[item.idx], names[to] = names[to], names[item.idx]
        p.order = names
        save_prefs()
        picker.list:set_target(picker.list.cursor + delta, nil, { force = true })
        picker:refresh()
    end

    local keys = {
        ["<Tab>"] = { "toggle_helper", mode = { "n", "i" } },
        ["<a-j>"] = { "move_down", mode = { "n", "i" } },
        ["<a-k>"] = { "move_up", mode = { "n", "i" } },
    }

    Snacks.picker.pick({
        title = "AI Helpers  <Tab> toggle  <A-j/k> move  <CR> open",
        layout = { preset = "select" },
        finder = function()
            local items = {}
            for i, name in ipairs(M.ordered_helpers()) do
                items[#items + 1] = { idx = i, name = name, text = M.helpers[name].name, installed = M.is_available(name) }
            end
            return items
        end,
        format = function(item)
            local helper = M.helpers[item.name]
            local enabled = M.is_enabled(item.name)
            local ret = {
                { enabled and "● " or "○ ", enabled and "DiagnosticOk" or "Comment" },
                { helper.icon .. " " .. helper.name, item.installed and "Normal" or "Comment" },
            }
            if not item.installed then
                ret[#ret + 1] = { "  not installed", "Comment" }
            elseif is_running(item.name) then
                ret[#ret + 1] = { "  running", "DiagnosticInfo" }
            end
            return ret
        end,
        actions = {
            toggle_helper = function(picker, item)
                if item then
                    p.disabled[item.name] = M.is_enabled(item.name) or nil
                    save_prefs()
                    picker:refresh()
                end
            end,
            move_up = function(picker)
                move(picker, -1)
            end,
            move_down = function(picker)
                move(picker, 1)
            end,
            confirm = function(picker, item)
                picker:close()
                if item then
                    vim.schedule(function()
                        M.toggle_terminal(item.name)
                    end)
                end
            end,
        },
        win = { input = { keys = keys }, list = { keys = keys } },
    })
end

-- Visual marks '< and '> are only set after leaving visual mode (:help '<).
-- When invoked via lazy.nvim's first-load stub the marks may still be [0,0,0,0],
-- so we read live positions while in visual mode and fall back to marks otherwise.
local function visual_lines()
    local mode = vim.fn.mode()
    local first, last
    if mode == "v" or mode == "V" or mode == "\22" then
        first, last = vim.fn.getpos("v")[2], vim.fn.getpos(".")[2]
    else
        first, last = vim.fn.getpos("'<")[2], vim.fn.getpos("'>")[2]
    end
    if first > last then
        first, last = last, first
    end
    return first, last
end

-- Swap terminals inside one window: resizing makes agents redraw their whole screen
local function swap_window(from, open)
    local win = from.win
    local state = vim.w[win].snacks_win
    pcall(vim.api.nvim_del_augroup_by_id, from.augroup)
    if from.backdrop then
        from.backdrop:close()
    end
    from.win, from.augroup, from.backdrop = nil, nil, nil
    vim.api.nvim_set_current_win(win)
    local term = open()
    vim.w[win].snacks_win = state
    -- snacks puts the terminal's own cmd in on_buf
    term.opts = vim.tbl_extend("force", from.opts, { on_buf = term.opts.on_buf })
    term:update()
    return term
end

local function create_terminal(helper_name, from)
    local existing = M.terminal_instances[helper_name]
    if existing then
        existing:close()
    end

    local helper = M.helpers[helper_name]
    if helper.before_spawn then
        helper.before_spawn()
    end

    local term_opts = {
        cwd = vim.fn.getcwd(),
        env = helper_env(helper_name),
        win = { wo = { winbar = "%{%v:lua.require'config.ai_helpers'.winbar()%}" } },
    }

    if M.terminal_config.type == "split" then
        local pos = M.terminal_config.position
        local size = M.terminal_config.size
        term_opts.win.position = pos
        term_opts.win.width = (pos == "left" or pos == "right") and size or nil
        term_opts.win.height = (pos == "top" or pos == "bottom") and size or nil
    end

    local term
    if from then
        term = swap_window(from, function()
            term_opts.win.position = "current"
            return Snacks.terminal.open(helper.cmd, term_opts)
        end)
    else
        term = Snacks.terminal.open(helper.cmd, term_opts)
    end
    M.terminal_instances[helper_name] = term
    -- Not term:on(): snacks drops those handlers while the terminal is hidden
    vim.api.nvim_create_autocmd("TermClose", {
        buffer = term.buf,
        callback = function(ev)
            local status = vim.v.event.status
            term.exited = true
            vim.schedule(function()
                if status == 0 then
                    term:close()
                elseif not term:valid() and term:buf_valid() then
                    vim.notify(("%s exited with code %d, output: :sb %d"):format(helper.name, status, ev.buf), vim.log.levels.ERROR)
                end
                vim.cmd("redrawstatus!")
            end)
        end,
    })
    term.ai_helper = helper_name
    -- Spawn cwd, kept for relative sends: nvim's cwd drifts via autochdir while the agent stays here
    term.ai_cwd = term_opts.cwd

    return term
end

function M.hide_all()
    for _, name in ipairs(visible_helpers()) do
        M.terminal_instances[name]:hide()
    end
end

local function switch_to(helper_name)
    local previous = vim.tbl_filter(function(name)
        return name ~= helper_name
    end, visible_helpers())
    local term = M.terminal_instances[helper_name]
    local running = is_running(helper_name)

    local from = M.terminal_instances[previous[1] or get_prefs().last]
    if from == term or (running and term:valid()) or (from and not from:buf_valid()) then
        from = nil
    end
    if from and not (from:valid() and from:on_current_tab()) then
        from:hide()
        from:show()
    end

    if not running then
        term = create_terminal(helper_name, from)
    elseif from then
        swap_window(from, function()
            term.opts.position = "current"
            return term:show()
        end)
    else
        term:show()
    end
    for _, name in ipairs(previous) do
        M.terminal_instances[name]:hide()
    end
    term:focus()
    vim.cmd("startinsert")
    remember_last(helper_name)
    return term
end

function M.next_terminal()
    local names = running_helpers()
    if #names == 0 then
        return M.toggle_terminal()
    end
    local current = visible_helpers()[1]
    local idx = current and vim.fn.index(names, current) + 1 or 0
    switch_to(names[idx % #names + 1])
end

function M.winbar()
    local buf = vim.api.nvim_get_current_buf()
    local tabs = {}
    for i, name in ipairs(running_helpers()) do
        local helper = M.helpers[name]
        local hl = M.terminal_instances[name].buf == buf and "TabLineSel" or "TabLine"
        tabs[i] = ("%%#%s#%%%d@v:lua.require'config.ai_helpers'.click_tab@ %s %s %%X"):format(hl, i, helper.icon, helper.name)
    end
    return table.concat(tabs) .. "%#TabLineFill#"
end

function M.click_tab(idx)
    local name = running_helpers()[idx]
    if name then
        vim.schedule(function()
            switch_to(name)
        end)
    end
end

-- The buffer path must be read before the picker or terminal takes focus.
local function send_to_terminal(text)
    local abs = vim.fn.expand("%:p")
    local function send(helper_name)
        local term = switch_to(helper_name)
        local file = vim.fs.relpath(term.ai_cwd or vim.fn.getcwd(), abs) or abs
        vim.api.nvim_chan_send(vim.b[term.buf].terminal_job_id, text(file))
    end

    local visible = visible_helpers()
    if #visible > 0 then
        send(visible[1])
    else
        pick_helper(send)
    end
end

function M.toggle_terminal(helper_name)
    if not helper_name then
        return pick_helper(M.toggle_terminal)
    end

    if not M.is_available(helper_name) then
        vim.notify("AI helper not installed: " .. tostring(helper_name), vim.log.levels.WARN)
        return
    end

    if vim.list_contains(visible_helpers(), helper_name) then
        M.terminal_instances[helper_name]:hide()
    else
        switch_to(helper_name)
    end
end

-- Claude Code format: @file#L1 or @file#L1-5
function M.send_selection(start_line, end_line)
    if not start_line then
        start_line, end_line = visual_lines()
    end
    local range = start_line == end_line and start_line or (start_line .. "-" .. end_line)
    send_to_terminal(function(file)
        return "@" .. file .. "#L" .. range .. " "
    end)
end

function M.send_buffer()
    send_to_terminal(function(file)
        return "@" .. file .. " "
    end)
end

function M.get_helper_from_buffer(bufnr)
    bufnr = bufnr or vim.api.nvim_get_current_buf()

    for helper_name, term in pairs(M.terminal_instances) do
        if term and term:buf_valid() and term.buf == bufnr then
            return helper_name
        end
    end

    return nil
end

local ai_cmd_set = nil

-- Binary names that mark an AI terminal we don't own: every helper command.
function M.ai_commands()
    if not ai_cmd_set then
        ai_cmd_set = {}
        for _, helper in pairs(M.helpers) do
            ai_cmd_set[vim.fs.basename(helper_bin(helper))] = true
        end
    end
    return ai_cmd_set
end

function M.setup(opts)
    opts = opts or {}

    if opts.terminal then
        M.terminal_config = vim.tbl_deep_extend("force", M.terminal_config, opts.terminal)
    end

    if opts.helpers then
        M.helpers = vim.tbl_deep_extend("force", M.helpers, opts.helpers)
        ai_cmd_set = nil
    end

    vim.api.nvim_create_user_command("AIHelperManage", M.manage_helpers, { desc = "Enable, disable and reorder AI helpers" })

    vim.api.nvim_create_user_command("AIHelperToggle", function(cmd_opts)
        M.toggle_terminal(cmd_opts.args ~= "" and cmd_opts.args or nil)
    end, {
        nargs = "?",
        complete = M.enabled_helpers,
        desc = "Toggle AI helper terminal",
    })

    vim.api.nvim_create_user_command("AIHelperSend", function(cmd_opts)
        if cmd_opts.range > 0 then
            M.send_selection(cmd_opts.line1, cmd_opts.line2)
        else
            M.send_selection()
        end
    end, { desc = "Send selection to AI helper", range = true })

    vim.api.nvim_create_user_command("AIHelperSendBuffer", M.send_buffer, { desc = "Send current buffer to AI helper" })
end

return M
