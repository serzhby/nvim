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
vim.lsp.enable("rust_analyzer")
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

-- Like vim.lsp.buf.implementation, but falls back to definition when there are no implementations
local function implementation_or_definition()
  local method = 'textDocument/implementation'
  local bufnr = vim.api.nvim_get_current_buf()
  local win = vim.api.nvim_get_current_win()

  if not next(vim.lsp.get_clients({ bufnr = bufnr, method = method })) then
    vim.lsp.buf.definition()
    return
  end

  vim.lsp.buf_request_all(bufnr, method, function(client)
    return vim.lsp.util.make_position_params(win, client.offset_encoding)
  end, function(results)
    local locations = {}
    local items = {}
    for client_id, res in pairs(results) do
      local client = assert(vim.lsp.get_client_by_id(client_id))
      local result = res and res.result or {}
      if not vim.islist(result) then
        result = { result }
      end
      for _, loc in ipairs(result) do
        table.insert(locations, { loc = loc, encoding = client.offset_encoding })
      end
      vim.list_extend(items, vim.lsp.util.locations_to_items(result, client.offset_encoding))
    end

    if #locations == 0 then
      vim.lsp.buf.definition()
    elseif #locations == 1 then
      vim.lsp.util.show_document(locations[1].loc, locations[1].encoding, { focus = true })
    else
      vim.fn.setqflist({}, ' ', { title = 'LSP implementations', items = items })
      vim.cmd('botright copen')
    end
  end)
end

-- kotlin-lsp only finds usages of the exact element under the cursor: on an `override fun`, calls
-- made through the interface/base type are missed (IntelliJ asks "search base method usages?").
-- Walk up with kotlin-lsp's custom `intellij/superDeclarations` request and merge the references
-- of the method and of every super method. Other servers get the stock references request.
local function references_with_super()
  local bufnr = vim.api.nvim_get_current_buf()
  local win = vim.api.nvim_get_current_win()
  local client = vim.lsp.get_clients({ bufnr = bufnr, name = 'kotlin' })[1]
  if not client then
    vim.lsp.buf.references()
    return
  end

  local co
  local function step()
    local ok, err = coroutine.resume(co)
    if not ok then
      vim.notify('references_with_super: ' .. tostring(err), vim.log.levels.ERROR)
    end
  end

  -- Send all requests at once, suspend until every response is in.
  local function request_all(method, params_list)
    local results, pending = {}, #params_list
    for i, params in ipairs(params_list) do
      local sent = client:request(method, params, function(err, result)
        results[i] = { err = err, result = result }
        pending = pending - 1
        if pending == 0 then step() end
      end, bufnr)
      if not sent then
        results[i] = { err = 'request not sent' }
        pending = pending - 1
      end
    end
    if pending > 0 then coroutine.yield() end
    return results
  end

  local function key(loc)
    local s, e = loc.range.start, loc.range['end']
    return table.concat({ loc.uri, s.line, s.character, e.line, e.character }, ':')
  end

  co = coroutine.create(function()
    local here = vim.lsp.util.make_position_params(win, client.offset_encoding)
    local start = { uri = here.textDocument.uri, range = { start = here.position, ['end'] = here.position } }
    local seeds, seen = { start }, { [key(start)] = true }

    -- Breadth-first walk up the override chain (impl -> abstract -> interface).
    local function walk(from)
      local queue = { from }
      for _ = 1, 5 do
        if #queue == 0 then break end
        local params = vim.tbl_map(function(loc)
          return { textDocument = { uri = loc.uri }, positions = { loc.range.start }, enclosing = false }
        end, queue)
        queue = {}
        for _, res in ipairs(request_all('intellij/superDeclarations', params)) do
          for _, entry in ipairs(not res.err and type(res.result) == 'table' and res.result or {}) do
            for _, target in ipairs(entry.targets or {}) do
              local loc = target.location
              if loc and not seen[key(loc)] then
                seen[key(loc)] = true
                table.insert(seeds, loc)
                table.insert(queue, loc)
              end
            end
          end
        end
      end
    end

    walk(start)
    if #seeds == 1 then
      -- Cursor may be on a call site: resolve the declaration and walk up from there.
      local def = request_all('textDocument/definition', { here })[1]
      local result = not def.err and def.result or {}
      if not vim.islist(result) then result = { result } end
      local d = result[1]
      if d then
        local loc = { uri = d.targetUri or d.uri, range = d.targetSelectionRange or d.range }
        seen[key(loc)] = true
        walk(loc)
      end
    end

    local params = vim.tbl_map(function(loc)
      return { textDocument = { uri = loc.uri }, position = loc.range.start, context = { includeDeclaration = true } }
    end, seeds)
    local locations, seen_ref = {}, {}
    for _, res in ipairs(request_all('textDocument/references', params)) do
      for _, ref in ipairs(not res.err and res.result or {}) do
        if not seen_ref[key(ref)] then
          seen_ref[key(ref)] = true
          table.insert(locations, ref)
        end
      end
    end

    if #locations == 0 then
      vim.notify('No references found', vim.log.levels.INFO)
      return
    end
    local items = vim.lsp.util.locations_to_items(locations, client.offset_encoding)
    table.sort(items, function(a, b)
      if a.filename ~= b.filename then return a.filename < b.filename end
      if a.lnum ~= b.lnum then return a.lnum < b.lnum end
      return a.col < b.col
    end)
    local title = #seeds > 1 and ('References (incl. %d super)'):format(#seeds - 1) or 'References'
    vim.fn.setqflist({}, ' ', { title = title, items = items })
    vim.cmd('botright copen')
  end)
  step()
end

vim.api.nvim_create_autocmd('LspAttach', {
  desc = 'Enable vim.lsp.completion',
  callback = function(event)
    local client_id = vim.tbl_get(event, 'data', 'client_id')
    if client_id == nil then
      return
    end

    vim.lsp.completion.enable(true, client_id, event.buf, {autotrigger = false})

    vim.keymap.set('n', 'grd', vim.lsp.buf.definition, { buffer = event.buf, desc = 'Go to definition' })
    if vim.lsp.get_client_by_id(client_id).name == 'kotlin' then
      vim.keymap.set('n', 'grr', references_with_super, { buffer = event.buf, desc = 'References (incl. super method)' })
    end
    vim.keymap.set('n', 'gri', implementation_or_definition, { buffer = event.buf, desc = 'Go to implementation (or definition)' })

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
