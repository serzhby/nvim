local home = os.getenv('HOME')
local jdtls = require('jdtls')

-- File types that signify a Java project's root directory. This will be
-- used by eclipse to determine what constitutes a workspace
local root_markers = {'gradlew', 'mvnw', '.git'}
local root_dir = require('jdtls.setup').find_root(root_markers)

-- eclipse.jdt.ls stores project specific data within a folder. If you are working
-- with multiple different projects, each project must use a dedicated data directory.
-- This variable is used to configure eclipse to use the directory name of the
-- current project found using the root_marker as the folder for project specific data.
local workspace_folder = home .. "/.local/share/eclipse/" .. vim.fn.fnamemodify(root_dir, ":p:h:t")

-- On NixOS the jdtls installation is read-only (Nix store). The -configuration
-- directory must be writable, so we copy it to a local path. To avoid copying on
-- every buffer open, we compare an md5 checksum of the source config.ini and only
-- re-copy when it has changed (i.e. after a Nix jdtls update).
local jdtls_config_source = home .. "/dev/jdtls/share/java/jdtls/config_linux"
local jdtls_config_dir = home .. "/.local/share/eclipse/jdtls-config"
local checksum_file = jdtls_config_dir .. "/.config_checksum"

local function get_source_checksum()
  local handle = io.popen("md5sum '" .. jdtls_config_source .. "/config.ini' 2>/dev/null")
  if not handle then return nil end
  local result = handle:read("*a")
  handle:close()
  return result:match("^(%S+)")
end

local function get_stored_checksum()
  local f = io.open(checksum_file, "r")
  if not f then return nil end
  local checksum = f:read("*l")
  f:close()
  return checksum
end

local function sync_jdtls_config()
  local source_checksum = get_source_checksum()
  if not source_checksum then
    vim.notify("jdtls: could not checksum source config", vim.log.levels.WARN)
    return
  end

  local stored_checksum = get_stored_checksum()
  if source_checksum == stored_checksum then
    return
  end

  -- chmod first: Nix store copies are read-only, rm -rf would fail without it
  os.execute("chmod -R u+w '" .. jdtls_config_dir .. "' 2>/dev/null")
  os.execute("rm -rf '" .. jdtls_config_dir .. "'")
  os.execute("mkdir -p '" .. jdtls_config_dir .. "'")
  os.execute("cp -r '" .. jdtls_config_source .. "/.' '" .. jdtls_config_dir .. "'")
  os.execute("chmod -R u+w '" .. jdtls_config_dir .. "'")

  local f = io.open(checksum_file, "w")
  if f then
    f:write(source_checksum .. "\n")
    f:close()
  end
end

sync_jdtls_config()

-- Helper function for creating keymaps
-- function nnoremap(rhs, lhs, bufopts, desc)
--   bufopts.desc = desc
--   vim.keymap.set("n", rhs, lhs, bufopts)
-- end
--
-- The on_attach function is used to set key maps after the language server
-- attaches to the current buffer
-- local on_attach = function(client, bufnr)
--   -- Regular Neovim LSP client keymappings
--   local bufopts = { noremap=true, silent=true, buffer=bufnr }
--   nnoremap('gD', vim.lsp.buf.declaration, bufopts, "Go to declaration")
--   nnoremap('gd', vim.lsp.buf.definition, bufopts, "Go to definition")
--   nnoremap('gi', vim.lsp.buf.implementation, bufopts, "Go to implementation")
--   nnoremap('K', vim.lsp.buf.hover, bufopts, "Hover text")
--   nnoremap('<C-k>', vim.lsp.buf.signature_help, bufopts, "Show signature")
--   nnoremap('<space>wa', vim.lsp.buf.add_workspace_folder, bufopts, "Add workspace folder")
--   nnoremap('<space>wr', vim.lsp.buf.remove_workspace_folder, bufopts, "Remove workspace folder")
--   nnoremap('<space>wl', function()
--     print(vim.inspect(vim.lsp.buf.list_workspace_folders()))
--   end, bufopts, "List workspace folders")
--   nnoremap('<space>D', vim.lsp.buf.type_definition, bufopts, "Go to type definition")
--   nnoremap('<space>rn', vim.lsp.buf.rename, bufopts, "Rename")
--   nnoremap('<space>ca', vim.lsp.buf.code_action, bufopts, "Code actions")
--   vim.keymap.set('v', "<space>ca", "<ESC><CMD>lua vim.lsp.buf.range_code_action()<CR>",
--     { noremap=true, silent=true, buffer=bufnr, desc = "Code actions" })
--   nnoremap('<space>f', function() vim.lsp.buf.format { async = true } end, bufopts, "Format file")
--
--   -- Java extensions provided by jdtls
--   nnoremap("<C-o>", jdtls.organize_imports, bufopts, "Organize imports")
--   nnoremap("<space>ev", jdtls.extract_variable, bufopts, "Extract variable")
--   nnoremap("<space>ec", jdtls.extract_constant, bufopts, "Extract constant")
--   vim.keymap.set('v', "<space>em", [[<ESC><CMD>lua require('jdtls').extract_method(true)<CR>]],
--     { noremap=true, silent=true, buffer=bufnr, desc = "Extract method" })
-- end

-- java-debug / java-test jdtls plugins (Nix out-links in ~/dev, see CLAUDE.md)
local bundles = {
  vim.fn.glob(home .. "/dev/java-debug/share/vscode/extensions/vscjava.vscode-java-debug/server/com.microsoft.java.debug.plugin-*.jar", true),
}
local java_test_jars = vim.fn.glob(home .. "/dev/java-test/share/vscode/extensions/vscjava.vscode-java-test/server/*.jar", true, true)
for _, jar in ipairs(java_test_jars) do
  local name = vim.fn.fnamemodify(jar, ":t")
  -- these two are runtime helpers, not jdtls bundles
  if name ~= "com.microsoft.java.test.runner-jar-with-dependencies.jar" and name ~= "jacocoagent.jar" then
    table.insert(bundles, jar)
  end
end

local config = {
  init_options = {
    bundles = vim.tbl_filter(function(b) return b ~= "" end, bundles),
  },
  flags = {
    debounce_text_changes = 80,
  },
  -- on_attach = on_attach,  -- We pass our on_attach keybindings to the configuration map
  on_attach = function(_, bufnr)
    -- Code lens: "Run | Debug" above main/tests, reference/implementation counts
    vim.lsp.codelens.enable(true, { bufnr = bufnr })
    vim.keymap.set({ 'n', 'x' }, 'grx', vim.lsp.codelens.run, { buffer = bufnr, desc = 'Run code lens' })

    -- Debug adapter + main-class debug configurations for nvim-dap
    jdtls.setup_dap({ hotcodereplace = 'auto' })
    require('jdtls.dap').setup_dap_main_class_configs()

    vim.keymap.set('n', '<leader>jm', jdtls.test_nearest_method, { buffer = bufnr, desc = 'Java: test nearest method' })
    vim.keymap.set('n', '<leader>jc', jdtls.test_class, { buffer = bufnr, desc = 'Java: test class' })
  end,
  root_dir = root_dir, -- Set the root directory to our found root_marker
  -- Here you can configure eclipse.jdt.ls specific settings
  -- These are defined by the eclipse.jdt.ls project and will be passed to eclipse when starting.
  -- See https://github.com/eclipse/eclipse.jdt.ls/wiki/Running-the-JAVA-LS-server-from-the-command-line#initialize-request
  -- for a list of options
  settings = {
    java = {
      -- added
      --format = {
      --  settings = {
      --    -- Use Google Java style guidelines for formatting
      --    -- To use, make sure to download the file from https://github.com/google/styleguide/blob/gh-pages/eclipse-java-google-style.xml
      --    -- and place it in the ~/.local/share/eclipse directory
      --    url = "/.local/share/eclipse/eclipse-java-google-style.xml",
      --    profile = "GoogleStyle",
      --  },
      --},
      signatureHelp = { enabled = true },
      referencesCodeLens = { enabled = true },
      implementationsCodeLens = { enabled = true },
      contentProvider = { preferred = 'fernflower' },  -- Use fernflower to decompile library code
      -- Specify any completion options
      completion = {
        favoriteStaticMembers = {
          "org.hamcrest.MatcherAssert.assertThat",
          "org.hamcrest.Matchers.*",
          "org.hamcrest.CoreMatchers.*",
          "org.junit.jupiter.api.Assertions.*",
          "java.util.Objects.requireNonNull",
          "java.util.Objects.requireNonNullElse",
          "org.mockito.Mockito.*"
        },
        filteredTypes = {
          "com.sun.*",
          "io.micrometer.shaded.*",
          "java.awt.*",
          "jdk.*", "sun.*",
        },
      },
      -- Specify any options for organizing imports
      sources = {
        organizeImports = {
          starThreshold = 9999;
          staticStarThreshold = 9999;
        },
      },
      -- How code generation should act
      codeGeneration = {
        toString = {
          template = "${object.className}{${member.name()}=${member.value}, ${otherMembers}}"
        },
        hashCodeEquals = {
          useJava7Objects = true,
        },
        useBlocks = true,
      },
      -- If you are developing in projects with different Java versions, you need
      -- to tell eclipse.jdt.ls to use the location of the JDK for your Java version
      -- See https://github.com/eclipse/eclipse.jdt.ls/wiki/Running-the-JAVA-LS-server-from-the-command-line#initialize-request
      -- And search for `interface RuntimeOption`
      -- The `name` is NOT arbitrary, but must match one of the elements from `enum ExecutionEnvironment` in the link above
      configuration = {
        runtimes = {
          {
            name = "JavaSE-21",
            path = home .. "/dev/jdk21",
            default = true,
          },
          {
            name = "JavaSE-25",
            path = home .. "/dev/jdk25",
          },
        }
      }
    }
  },
  -- cmd is the command that starts the language server. Whatever is placed
  -- here is what is passed to the command line to execute jdtls.
  -- Note that eclipse.jdt.ls must be started with a Java version of 17 or higher
  -- See: https://github.com/eclipse/eclipse.jdt.ls#running-from-the-command-line
  -- for the full list of options
  cmd = {
    -- jdtls >= 1.63 bundles (e.g. org.eclipse.core.filesystem) require JavaSE-25;
    -- launching on an older JDK makes OSGi fail to resolve them and the server dies.
    home .. "/dev/jdk25/bin/java",
    '-Declipse.application=org.eclipse.jdt.ls.core.id1',
    '-Dosgi.bundles.defaultStartLevel=4',
    '-Declipse.product=org.eclipse.jdt.ls.core.product',
    '-Dlog.protocol=true',
    '-Dlog.level=ALL',
    '-Xmx4g',
    -- '--add-modules=ALL-SYSTEM',
    -- '--add-opens', 'java.base/java.util=ALL-UNNAMED',
    -- '--add-opens', 'java.base/java.lang=ALL-UNNAMED',
    -- If you use lombok, download the lombok jar and place it in ~/.local/share/eclipse
    -- '-javaagent:' .. home .. '/.local/share/eclipse/lombok.jar',

    -- The jar file is located where jdtls was installed. This will need to be updated
    -- to the location where you installed jdtls
    '-jar', vim.fn.glob(home .. "/dev/jdtls/share/java/jdtls/plugins/org.eclipse.equinox.launcher_*.jar"),

    -- The configuration for jdtls is also placed where jdtls was installed. This will
    -- need to be updated depending on your environment
    '-configuration', jdtls_config_dir,

    -- Use the workspace_folder defined above to store data for this project
    '-data', workspace_folder,
  },
}

-- Finally, start jdtls. This will run the language server using the configuration we specified,
-- setup the keymappings, and attach the LSP client to the current buffer
jdtls.start_or_attach(config)
