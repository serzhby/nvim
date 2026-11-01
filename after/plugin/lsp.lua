vim.lsp.enable("nixd")
vim.lsp.enable("lua_ls")
vim.lsp.enable("groovyls")
vim.lsp.enable("kotlin")
vim.lsp.enable("javascript")
vim.lsp.enable("pyright")
vim.lsp.enable('bashls')
vim.lsp.enable("html")
vim.lsp.enable("tinymist")
vim.lsp.enable("docker")
vim.lsp.enable("graphql")
vim.lsp.enable("json")
vim.lsp.enable("yamlls")
-- vim.lsp.enable("rust_analyzer")
vim.opt.completeopt = {'menu', 'menuone', 'noinsert', 'noselect'}

vim.diagnostic.config({
  virtual_text = {
    prefix = '', -- Could be '●', '▎', 'x'
    spacing = 4,
    current_line = true,
  },
  signs = true,
  underline = true,
  update_in_insert = false,
  severity_sort = true,
})

vim.api.nvim_create_autocmd('LspAttach', {
  desc = 'Enable vim.lsp.completion',
  callback = function(event)
    local client_id = vim.tbl_get(event, 'data', 'client_id')
    if client_id == nil then
      return
    end

    vim.lsp.completion.enable(true, client_id, event.buf, {autotrigger = false})

    vim.keymap.set('n', 'grd', vim.lsp.buf.definition, { buffer = event.buf, desc = 'Go to definition' })

    vim.keymap.set('n', 'grf', function() vim.lsp.buf.format({ async = true }) end, { buffer = event.buf, desc = 'Format buffer' })
    vim.keymap.set('n', 'grl', vim.diagnostic.open_float, { buffer = event.buf, desc = 'Line diagnostics' })
    vim.keymap.set('n', 'grc', vim.lsp.buf.incoming_calls, { buffer = event.buf, desc = 'Incoming calls' })
    vim.keymap.set('n', 'grh', function()
      vim.lsp.inlay_hint.enable(not vim.lsp.inlay_hint.is_enabled({ bufnr = event.buf }), { bufnr = event.buf })
    end, { buffer = event.buf, desc = 'Toggle inlay hints' })

    -- Trigger lsp completion manually using Ctrl + Space
    vim.keymap.set('i', '<C-Space>', '<cmd>lua vim.lsp.completion.get()<cr>')
  end
})
