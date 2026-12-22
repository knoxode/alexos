--- Parser for the runtime debug file.
---
--- The file is ephemeral by design (~/.local/state/hypr/debug): it selects
--- how operations behave while you are working on them, and is never
--- declared in Nix. One rule per line: a name glob, then one or more words.
--- `#` starts a comment.
---
---   workspaces.*     debug               # log more
---   display.apply    trace
---   brightness.*     off                 # log less
---   workspaces.apply dryrun              # plan and log, never apply
---   monitorChange    live                # cancel a dryrun set higher up
---   workspaces.apply skip=bind,focus     # drop those action kinds before apply
---
--- Words: a level (off error warn info debug trace), `dryrun`, `live`,
--- `skip=<kind>[,<kind>...]`. `*` in the glob matches any run of characters.
--- Later lines override earlier ones.

local M = {}

M.LEVELS = { off = 0, error = 1, warn = 2, info = 3, debug = 4, trace = 5 }

--- Level used when no rule matches an operation.
M.DEFAULT = M.LEVELS.info

local function glob_to_pattern(glob)
  local escaped = glob:gsub("[%^%$%(%)%%%.%[%]%+%-%?]", "%%%0"):gsub("%*", ".*")
  return "^" .. escaped .. "$"
end

---@class rules.Rule
---@field glob string
---@field pattern string
---@field level integer|nil
---@field dryrun boolean|nil  true = dryrun, false = live, nil = not mentioned
---@field skip table<string, boolean>|nil

--- Parse the file text.
---
---@param text string
---@return rules.Rule[] rules
---@return string[] problems  one entry per unusable line
function M.parse(text)
  local rules, problems = {}, {}

  local n = 0
  for raw in (text or ""):gmatch("[^\n]*") do
    n = n + 1
    local line = raw:gsub("#.*$", ""):match("^%s*(.-)%s*$")

    if line ~= "" then
      local words = {}
      for word in line:gmatch("%S+") do
        words[#words + 1] = word
      end

      local rule = { glob = words[1], pattern = glob_to_pattern(words[1]) }
      local bad = nil

      if #words < 2 then
        bad = "needs a glob and at least one word"
      end

      for i = 2, #words do
        local word = words[i]
        if M.LEVELS[word] then
          if rule.level then
            bad = "two levels"
          end
          rule.level = M.LEVELS[word]
        elseif word == "dryrun" then
          rule.dryrun = true
        elseif word == "live" then
          rule.dryrun = false
        elseif word:match("^skip=.+") then
          rule.skip = {}
          for kind in word:sub(6):gmatch("[^,]+") do
            rule.skip[kind] = true
          end
        else
          bad = string.format("unknown word %q", word)
        end
      end

      if bad then
        problems[#problems + 1] = string.format("line %d: %s (%q)", n, bad, raw)
      else
        rules[#rules + 1] = rule
      end
    end
  end

  return rules, problems
end

--- The level the rules assign to one operation name, or nil if none does.
---
---@param rules rules.Rule[]
---@param name string
---@return integer|nil
function M.level_for(rules, name)
  local found = nil
  for _, rule in ipairs(rules) do
    if rule.level and name:match(rule.pattern) then
      found = rule.level
    end
  end
  return found
end

--- The dryrun flag and skip set the rules assign to one operation name.
--- Each is nil when no matching rule mentions it.
---
---@param rules rules.Rule[]
---@param name string
---@return boolean|nil dryrun
---@return table<string, boolean>|nil skip
function M.modifiers_for(rules, name)
  local dryrun, skip = nil, nil
  for _, rule in ipairs(rules) do
    if name:match(rule.pattern) then
      if rule.dryrun ~= nil then
        dryrun = rule.dryrun
      end
      if rule.skip then
        skip = rule.skip
      end
    end
  end
  return dryrun, skip
end

return M
