--- Workspaces 1-10 always exist, even when empty. Which monitor each lives
--- on is decided at runtime by the workspaces system (systems/workspaces).

for i = 1, 10 do
  hl.workspace_rule({ workspace = tostring(i), persistent = true })
end
