--- Harper messages as virtual lines, hidden by default and toggled with
--- :HarperVirtualLines (<leader>dh).
---
--- Harper flags a lot of jargon in code comments, and each flag becomes a line
--- of text under the comment. Only the virtual lines are hidden: the underline
--- stays, and other servers (nixd, lua_ls, ...) keep theirs.
---
--- Diagnostics config can be set per diagnostic namespace, and every LSP client
--- owns one, so this changes Harper's namespace and nothing else.

local lines_shown = false

local function is_harper(client)
  return client.name:find("harper", 1, true) ~= nil
end

local function apply(client)
  local ns = vim.lsp.diagnostic.get_namespace(client.id)
  vim.diagnostic.config({ virtual_lines = lines_shown }, ns)
end

vim.api.nvim_create_autocmd("LspAttach", {
  desc = "Hide Harper's virtual lines by default",
  callback = function(args)
    local client = vim.lsp.get_client_by_id(args.data.client_id)
    if client and is_harper(client) then
      apply(client)
    end
  end,
})

vim.api.nvim_create_user_command("HarperVirtualLines", function()
  lines_shown = not lines_shown
  for _, client in ipairs(vim.lsp.get_clients()) do
    if is_harper(client) then
      apply(client)
    end
  end
  vim.notify("Harper virtual lines " .. (lines_shown and "shown" or "hidden"), vim.log.levels.INFO)
end, { desc = "Toggle Harper's virtual lines" })
