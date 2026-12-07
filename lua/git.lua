-- Runs git synchronously in `cwd`; returns trimmed stdout or nil on failure.
local function git(cwd, args)
  if cwd and vim.fn.isdirectory(cwd) == 0 then return nil end
  local ok, res = pcall(function()
    return vim.system(vim.list_extend({ "git" }, args), { cwd = cwd, text = true }):wait()
  end)
  if not ok or res.code ~= 0 then return nil end
  return vim.trim(res.stdout)
end

-- First existing ref of master/main (remote preferred) in the repo at `cwd`.
local function default_base_ref(cwd)
  for _, ref in ipairs({ "origin/master", "origin/main", "master", "main" }) do
    if git(cwd, { "rev-parse", "--verify", "--quiet", ref }) then
      return ref
    end
  end
end

-- Commit where HEAD forked from master/main, so the diff shows only this branch's work.
local function merge_base(cwd)
  local ref = default_base_ref(cwd)
  return ref and git(cwd, { "merge-base", "HEAD", ref })
end

-- Point gitsigns of `bufnr` at the merge-base of its own repo (per buffer: repos differ).
local function gitsigns_use_merge_base(bufnr)
  if not vim.api.nvim_buf_is_valid(bufnr) then return end
  local sha = merge_base(vim.fs.dirname(vim.api.nvim_buf_get_name(bufnr)))
  if sha then
    vim.api.nvim_buf_call(bufnr, function() require("gitsigns").change_base(sha) end)
  end
end

return {
  {
    'tpope/vim-fugitive',
    lazy = false,
    keys = {
      {
        "<leader>gb",
        function()
          for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
            local buf = vim.api.nvim_win_get_buf(win)
            if vim.bo[buf].filetype == "fugitiveblame" then
              vim.api.nvim_win_close(win, false)
              return
            end
          end
          vim.cmd("Git blame")
        end,
        desc = "Toggle Git blame (Fugitive)",
      },
      -- {
      --   "<leader>gl",
      --   function()
      --     local s = vim.fn.line("'<")
      --     local e = vim.fn.line("'>")
      --     vim.cmd(string.format("Gclog -L%d,%d:%%", s, e))
      --     vim.cmd("copen")
      --   end,
      --   mode = "x",
      --   desc = "Git history for selection (Fugitive)",
      -- },
      -- {
      --   "<leader>gd",
      --   function()
      --     if vim.wo.diff then
      --       vim.cmd('diffoff!')
      --       vim.cmd('only')
      --     else
      --       local ok, _ = pcall(vim.cmd, 'Gvdiffsplit')
      --       if not ok then
      --         vim.cmd('diffthis')
      --       end
      --     end
      --   end,
      --   desc = "Toggle Git diff view",
      -- },
    },
  },
  {
    "kdheepak/lazygit.nvim",
    lazy = true,
    cmd = {
        "LazyGit",
        "LazyGitConfig",
        "LazyGitCurrentFile",
        "LazyGitFilter",
        "LazyGitFilterCurrentFile",
    },
    -- optional for floating window border decoration
    dependencies = {
        "nvim-lua/plenary.nvim",
    },
    -- setting the keybinding for LazyGit with 'keys' is recommended in
    -- order to load the plugin when the command is run for the first time
    keys = {
        { "<leader>lg", "<cmd>LazyGit<cr>", desc = "LazyGit" }
    }
  },
  {
    'pwntester/octo.nvim',
    dependencies = {
      'nvim-lua/plenary.nvim',
      'nvim-telescope/telescope.nvim',
      'nvim-tree/nvim-web-devicons',
    },
    keys = {
      { "<leader>gpl", "<cmd>Octo pr list<CR>", desc = "Octo: list PRs" },
    },
    opts = {}
  },
  {
    'sindrets/diffview.nvim',
    lazy = false,
    config = function()
      vim.keymap.set("n", "<leader>dvo", "<cmd>DiffviewOpen<CR>", { desc = "Diffview: open" })
      vim.keymap.set("n", "<leader>dvm", function()
        local base = default_base_ref(vim.fn.getcwd())
        if not base then
          vim.notify("No master/main branch found", vim.log.levels.ERROR)
          return
        end
        vim.cmd("DiffviewOpen " .. base .. "...HEAD")
      end, { desc = "Diffview: compare with master/main" })
      vim.keymap.set("n", "<leader>dvb", function()
        local actions = require("telescope.actions")
        local action_state = require("telescope.actions.state")
        require("telescope.builtin").git_branches({
          prompt_title = "Diffview: compare HEAD with branch",
          attach_mappings = function(prompt_bufnr)
            actions.select_default:replace(function()
              local entry = action_state.get_selected_entry()
              actions.close(prompt_bufnr)
              if entry then
                vim.cmd("DiffviewOpen " .. entry.value .. "...HEAD")
              end
            end)
            return true
          end,
        })
      end, { desc = "Diffview: compare with branch" })
      vim.keymap.set("n", "<leader>dvh","<cmd>DiffviewFileHistory %<CR>", { desc = "Diffview: file history" })
      vim.keymap.set("x", "<leader>dvl", ":DiffviewFileHistory %<CR>", { desc = "Diffview: line history", silent = true })
      vim.keymap.set("n", "<leader>dvc", "<cmd>DiffviewClose<CR>", { desc = "Diffview: close" })
    end
  },
  -- Second git layer: mini.diff (lua/core.lua) shows uncommitted changes in the sign
  -- column; gitsigns colors line numbers for everything this branch changed vs the
  -- merge-base with master/main. Colored number without a sign = already committed.
  {
    'lewis6991/gitsigns.nvim',
    event = { "BufReadPre", "BufNewFile" },
    opts = {
      signcolumn = false, -- sign column belongs to mini.diff
      numhl = true,
      on_attach = function(bufnr)
        -- Deferred so attach completes before the base is switched
        vim.schedule(function() gitsigns_use_merge_base(bufnr) end)
      end,
    },
    keys = {
      { "<leader>gm", function() require("gitsigns").toggle_numhl() end, desc = "Toggle branch-vs-master line numbers" },
      { "<leader>gM", function() gitsigns_use_merge_base(0) end,         desc = "Refresh merge-base (after branch switch)" },
    },
  },
}
