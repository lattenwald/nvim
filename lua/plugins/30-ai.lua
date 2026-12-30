return {
    {
        "ai_helpers",
        virtual = true,
        cmd = { "AIHelperManage", "AIHelperToggle", "AIHelperSend", "AIHelperSendBuffer" },
        opts = {
            terminal = {
                type = "split", -- "float" or "split"
                position = "right", -- for split: "right", "left", "top", "bottom"
                size = 0.4, -- for split: fraction of screen (0.0-1.0)
            },
        },
        config = function(_, opts)
            require("config.ai_helpers").setup(opts)
        end,
        keys = {
            { "<C-.>", "<cmd>AIHelperToggle<cr>", mode = { "n", "i", "v", "t" }, desc = "Toggle AI Terminal" },
            { "<leader>.", "<cmd>AIHelperToggle<cr>", mode = { "n", "v" }, desc = "Toggle AI Terminal" },
            {
                "<C-,>",
                function()
                    require("config.ai_helpers").next_terminal()
                end,
                mode = { "n", "i", "v", "t" },
                desc = "Next AI Terminal",
            },
            {
                "<C-S-.>",
                function()
                    require("config.ai_helpers").hide_all()
                end,
                mode = { "n", "i", "v", "t" },
                desc = "Hide All AI Terminals",
            },
            { "<leader>w", nil, desc = "AI/Claude Code" },
            { "<leader>wt", "<cmd>AIHelperToggle<cr>", mode = { "n", "v" }, desc = "Toggle AI Helper Terminal" },
            { "<leader>wh", "<cmd>AIHelperManage<cr>", mode = { "n", "v" }, desc = "Manage AI Helpers" },
            { "<leader>wb", "<cmd>AIHelperSendBuffer<cr>", desc = "Send buffer to AI" },
            { "<leader>ws", "<cmd>AIHelperSend<cr>", mode = "v", desc = "Send selection to AI" },
        },
    },
}
