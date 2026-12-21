vim.bo.commentstring = "// %s"

-- Not in Mason: npm i -g @informalsystems/quint-language-server
local function clamp_symbols(bufnr, symbols, encoding)
    for _, s in ipairs(symbols or {}) do
        for _, r in ipairs({ s.range, s.selectionRange }) do
            local line = vim.api.nvim_buf_get_lines(bufnr, r["end"].line, r["end"].line + 1, false)[1] or ""
            r["end"].character = math.min(r["end"].character, vim.str_utfindex(line, encoding))
        end
        clamp_symbols(bufnr, s.children, encoding)
    end
end

vim.lsp.config("quint", {
    cmd = { "quint-language-server", "--stdio" },
    filetypes = { "quint" },
    root_markers = { ".git" },
    -- Server puts multi-line symbol end columns past the line end, breaking Snacks pickers: https://github.com/quint-co/quint/issues/2148
    on_init = function(client)
        local request = client.request
        client.request = function(self, method, params, handler, bufnr)
            if method == "textDocument/documentSymbol" and handler then
                local orig = handler
                handler = function(err, result, ctx, config)
                    clamp_symbols(vim.uri_to_bufnr(params.textDocument.uri), result, self.offset_encoding)
                    return orig(err, result, ctx, config)
                end
            end
            return request(self, method, params, handler, bufnr)
        end
    end,
})
vim.lsp.enable("quint")
