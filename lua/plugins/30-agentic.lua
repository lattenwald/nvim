local function agentic(fn)
    return function()
        require("agentic")[fn]()
    end
end

local claude_bin = vim.fn.expand("~/.local/bin/claude")

return {
    {
        "carlos-algms/agentic.nvim",
        opts = {
            acp_providers = {
                ["claude-agent-acp"] = {
                    env = { CLAUDE_CODE_EXECUTABLE = claude_bin },
                },
                ["claude-personal"] = {
                    name = "Claude Agent ACP (personal)",
                    command = "bash",
                    -- Script's stdout would corrupt the ACP stream
                    args = { "-c", vim.fn.expand("~/.claude/scripts/sync-personal-links.sh") .. " >&2; exec claude-agent-acp" },
                    env = {
                        CLAUDE_CONFIG_DIR = vim.fn.expand("~/.claude-personal"),
                        CLAUDE_CODE_EXECUTABLE = claude_bin,
                    },
                },
            },
        },
        config = function(_, opts)
            if not require("config.ai_helpers").claude_has_personal_config() then
                opts.acp_providers["claude-personal"] = nil
            end

            -- Upstream pickers list only built-in providers
            require("agentic.acp.acp_health").get_default_provider_names = function()
                local names = vim.tbl_keys(require("agentic.config").acp_providers)
                table.sort(names)
                return names
            end

            -- opencode-acp lacks the planit MCP token its ~/.zsh/functions wrapper sets
            for _, pkg in ipairs({ "claude-agent-acp", "codex-acp" }) do
                require("config.utils").mason_install(pkg)
            end
            require("agentic").setup(opts)
        end,
        keys = {
            { "<leader>x", nil, desc = "Agentic (ACP)" },
            { "<leader>xx", agentic("toggle"), mode = { "n", "v" }, desc = "Toggle Agentic chat" },
            { "<leader>xc", agentic("add_selection_or_file_to_context"), mode = { "n", "v" }, desc = "Add selection/file to context" },
            { "<leader>xn", agentic("new_session"), desc = "New Agentic session" },
            { "<leader>xp", agentic("new_session_with_provider"), desc = "New Agentic session with provider" },
            { "<leader>xr", agentic("restore_session"), desc = "Restore Agentic session" },
            { "<leader>xd", agentic("add_current_line_diagnostics"), desc = "Add line diagnostics" },
            { "<leader>xb", agentic("add_buffer_diagnostics"), desc = "Add buffer diagnostics" },
        },
    },
}
