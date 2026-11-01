return {
  {
    'tpope/vim-fugitive',
    lazy = false,
    keys = {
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
        local function ref_exists(ref)
          vim.fn.system({ "git", "rev-parse", "--verify", "--quiet", ref })
          return vim.v.shell_error == 0
        end
        local base
        for _, candidate in ipairs({ "origin/master", "origin/main" }) do
          if ref_exists(candidate) then
            base = candidate
            break
          end
        end
        if not base then
          vim.notify("Neither origin/master nor origin/main found", vim.log.levels.ERROR)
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
  }
}
