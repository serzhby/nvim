-- kotlin-lsp locks its --system-path: one server per directory. Derive the system path from
-- the project root so different projects (in different Neovim instances) each get their own
-- stdio server. The same project open in two instances still conflicts.
local cache = vim.fs.normalize("~/.cache/kotlin-lsp")

return {
  cmd = function(dispatchers, config)
    local key = config.root_dir and vim.fn.sha256(config.root_dir):sub(1, 12) or "default"
    return vim.lsp.rpc.start({ "kotlin-lsp", "--stdio", "--system-path", cache .. "/" .. key }, dispatchers)
  end,
  single_file_support = true,
  filetypes = { "kotlin" },
  root_markers = { "settings.gradle", "settings.gradle.kts", "build.gradle", "build.gradle.kts", "pom.xml" },
  -- Keep the per-project index in <root>/.kotlin-lsp instead of ~/.cache/JetBrains/IntelliJServer/workspaces
  before_init = function(params, config)
    if not config.root_dir then return end -- no project root: keep the server default
    params.initializationOptions = vim.tbl_extend("force", params.initializationOptions or {}, {
      indexDir = config.root_dir .. "/.kotlin-lsp",
    })
  end,
}
