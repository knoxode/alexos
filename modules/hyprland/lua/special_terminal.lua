--- The "terminal" special workspace: opening it while empty starts a terminal.

local shared = require("shared")

hl.on("workspace.created", function(workspace)
  if workspace.name == "special:terminal" and workspace.is_empty then
    hl.dispatch(hl.dsp.exec_cmd(shared.terminal))
  end
end)
