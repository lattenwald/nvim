vim.bo.commentstring = "// %s"

-- Not in Mason: npm i -g @informalsystems/quint-language-server
vim.lsp.config("quint", {
    cmd = { "quint-language-server", "--stdio" },
    filetypes = { "quint" },
    root_markers = { ".git" },
})
vim.lsp.enable("quint")
