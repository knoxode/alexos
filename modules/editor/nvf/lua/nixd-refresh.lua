--- Keep nixd's options current.
---
--- nixd reads a flake once, when it starts, and never again: asking it to re-read
--- its settings returns the same options. So restart it when a file that declares
--- options changed, in this editor or outside it. Other edits leave it alone.

--- What decides the options of the flake in `root`: its lock file, which files it
--- has, and the contents of those that declare options.
local function fingerprint(root)
  -- A flake sees only the files git knows.
  local res = vim.system({ "git", "ls-files", "*.nix", "flake.lock" }, { cwd = root, text = true }):wait()
  local parts = { res.stdout or "" }
  for name in vim.gsplit(parts[1], "\n", { trimempty = true }) do
    local file = io.open(root .. "/" .. name)
    if file then
      local text = file:read("a")
      file:close()
      if name == "flake.lock" or text:find("mk%a*Option") or text:find("imports") then
        parts[#parts + 1] = text
      end
    end
  end
  return vim.fn.sha256(table.concat(parts, "\0"))
end

local seen = {}

--- Restart nixd if the options of the flake changed, once the flake evaluates. Until
--- then the running nixd goes on completing from what it read last.
local function refresh()
  for _, client in ipairs(vim.lsp.get_clients({ name = "nixd" })) do
    local root = client.root_dir
    local now = root and fingerprint(root)
    if now and seen[root] and now ~= seen[root] then
      local expr = "builtins.attrNames (" .. client.settings.nixd.options.nixos.expr .. ")"
      vim.system(
        { "nix", "eval", "--impure", "--json", "--expr", expr },
        { cwd = root },
        vim.schedule_wrap(function(res)
          if res.code == 0 and now ~= seen[root] then
            seen[root] = now
            vim.lsp.enable("nixd", false)
            vim.lsp.enable("nixd")
          end
        end)
      )
    end
  end
end

local group = vim.api.nvim_create_augroup("nixd-refresh", {})

vim.api.nvim_create_autocmd("LspAttach", {
  group = group,
  callback = function(args)
    local client = vim.lsp.get_client_by_id(args.data.client_id)
    local root = client and client.name == "nixd" and client.root_dir
    if root and not seen[root] then
      seen[root] = fingerprint(root)
    end
  end,
})

vim.api.nvim_create_autocmd("BufWritePost", {
  group = group,
  pattern = { "*.nix", "flake.lock" },
  callback = refresh,
})

-- Back from another window or a terminal: a pull, `git add`, or an agent's edit.
vim.api.nvim_create_autocmd({ "FocusGained", "TermLeave" }, { group = group, callback = refresh })
