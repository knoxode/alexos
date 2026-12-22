--- Minimal JSON encoder for the diagnostic log (JSON Lines, read with jq).
---
--- Encode only: the log is written by Lua and read by jq. Output is
--- deterministic (keys sorted) so records diff cleanly. Values JSON cannot
--- represent (functions, userdata, cycles, NaN) degrade to strings or null
--- instead of raising, because logging must never break the thing it logs.

local M = {}

local MAX_DEPTH = 8

local escapes = {
  ['"'] = '\\"',
  ["\\"] = "\\\\",
  ["\b"] = "\\b",
  ["\f"] = "\\f",
  ["\n"] = "\\n",
  ["\r"] = "\\r",
  ["\t"] = "\\t",
}

local function quote(s)
  return '"'
    .. (s:gsub('[%c"\\]', function(c)
      return escapes[c] or string.format("\\u%04x", c:byte())
    end))
    .. '"'
end

local function is_array(t)
  local n = 0
  for _ in pairs(t) do
    n = n + 1
  end
  return n == #t
end

local function sorted_keys(t, first)
  local keys, seen = {}, {}

  -- Requested keys lead, in the order given, so records read naturally.
  for _, k in ipairs(first or {}) do
    if t[k] ~= nil then
      keys[#keys + 1] = k
      seen[k] = true
    end
  end

  local rest = {}
  for k in pairs(t) do
    if not seen[k] then
      rest[#rest + 1] = k
    end
  end
  table.sort(rest, function(a, b)
    return tostring(a) < tostring(b)
  end)

  for _, k in ipairs(rest) do
    keys[#keys + 1] = k
  end
  return keys
end

local function encode(v, depth, first)
  local kind = type(v)

  if v == nil then
    return "null"
  elseif kind == "boolean" then
    return tostring(v)
  elseif kind == "number" then
    if v ~= v or v == math.huge or v == -math.huge then
      return "null"
    end
    if math.type(v) == "integer" then
      return string.format("%d", v)
    end
    return string.format("%.14g", v)
  elseif kind == "string" then
    return quote(v)
  elseif kind == "table" then
    if depth >= MAX_DEPTH then
      return quote("<max depth>")
    end

    local out = {}
    if is_array(v) then
      for i = 1, #v do
        out[i] = encode(v[i], depth + 1)
      end
      return "[" .. table.concat(out, ",") .. "]"
    end

    for _, k in ipairs(sorted_keys(v, first)) do
      out[#out + 1] = quote(tostring(k)) .. ":" .. encode(v[k], depth + 1)
    end
    return "{" .. table.concat(out, ",") .. "}"
  end

  -- function, userdata, thread
  return quote(tostring(v))
end

--- Encode a value as one line of JSON.
---
---@param value any
---@param first? string[] keys to emit first in the top-level object
---@return string
function M.encode(value, first)
  return encode(value, 0, first)
end

return M
