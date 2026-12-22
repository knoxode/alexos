--- Minimal JSON for the diagnostic log (JSON Lines, read with jq) and for the
--- small state files the config keeps.
---
--- `encode` is lenient: output is deterministic (keys sorted) so records diff
--- cleanly, and values JSON cannot represent (functions, userdata, cycles, NaN)
--- degrade to strings or null instead of raising, because logging must never
--- break the thing it logs.
---
--- `decode` is the opposite, strict: a state file someone edited by hand, or a
--- half-written one, must be refused with a reason, not guessed at.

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

local MAX_DECODE_DEPTH = 32

local unescapes = {
  ['"'] = '"',
  ["\\"] = "\\",
  ["/"] = "/",
  b = "\b",
  f = "\f",
  n = "\n",
  r = "\r",
  t = "\t",
}

--- Decode JSON text. Strict: the whole text must be one value, with nothing
--- after it. `null` becomes nil, so an object key set to null is simply absent.
---
--- Returns the value, or nil and a reason with the character position. Never
--- raises on bad input.
---
---@param text string
---@return any value
---@return string? err
function M.decode(text)
  if type(text) ~= "string" then
    return nil, "not a string"
  end

  local pos = 1

  -- Failures unwind through error() with this table, and decode turns them
  -- into the nil, reason pair.
  local function fail(message)
    error({ message = message, pos = pos }, 0)
  end

  local function skip_space()
    pos = text:find("[^ \t\r\n]", pos) or (#text + 1)
  end

  local function utf8_of(code)
    return utf8.char(code)
  end

  local function parse_string()
    pos = pos + 1 -- the opening quote
    local parts = {}
    while true do
      local stop = text:find('["\\%c]', pos)
      if not stop then
        fail("unterminated string")
      end
      parts[#parts + 1] = text:sub(pos, stop - 1)
      local c = text:sub(stop, stop)
      pos = stop
      if c == '"' then
        pos = pos + 1
        return table.concat(parts)
      elseif c == "\\" then
        local e = text:sub(pos + 1, pos + 1)
        if unescapes[e] then
          parts[#parts + 1] = unescapes[e]
          pos = pos + 2
        elseif e == "u" then
          local hex = text:match("^%x%x%x%x", pos + 2)
          if not hex then
            fail("bad \\u escape")
          end
          local code = tonumber(hex, 16)
          pos = pos + 6
          if code >= 0xD800 and code <= 0xDBFF then
            local low = text:match("^\\u(%x%x%x%x)", pos)
            low = low and tonumber(low, 16)
            if not low or low < 0xDC00 or low > 0xDFFF then
              fail("unpaired surrogate")
            end
            code = 0x10000 + (code - 0xD800) * 0x400 + (low - 0xDC00)
            pos = pos + 6
          elseif code >= 0xDC00 and code <= 0xDFFF then
            fail("unpaired surrogate")
          end
          parts[#parts + 1] = utf8_of(code)
        else
          fail("bad escape \\" .. e)
        end
      else
        fail("raw control character in string")
      end
    end
  end

  local function parse_number()
    local start = pos
    local int = text:match("^-?0", pos) or text:match("^-?[1-9]%d*", pos)
    if not int then
      fail("bad number")
    end
    pos = pos + #int
    local frac = text:match("^%.%d+", pos)
    if frac then
      pos = pos + #frac
    end
    local exp = text:match("^[eE][+-]?%d+", pos)
    if exp then
      pos = pos + #exp
    end
    return tonumber(text:sub(start, pos - 1))
  end

  local parse_value

  local function parse_array(depth)
    pos = pos + 1
    local out = {}
    skip_space()
    if text:sub(pos, pos) == "]" then
      pos = pos + 1
      return out
    end
    while true do
      out[#out + 1] = parse_value(depth + 1)
      skip_space()
      local c = text:sub(pos, pos)
      pos = pos + 1
      if c == "]" then
        return out
      elseif c ~= "," then
        pos = pos - 1
        fail("expected , or ] in array")
      end
    end
  end

  local function parse_object(depth)
    pos = pos + 1
    local out = {}
    skip_space()
    if text:sub(pos, pos) == "}" then
      pos = pos + 1
      return out
    end
    while true do
      skip_space()
      if text:sub(pos, pos) ~= '"' then
        fail("expected a string key")
      end
      local key = parse_string()
      skip_space()
      if text:sub(pos, pos) ~= ":" then
        fail("expected : after a key")
      end
      pos = pos + 1
      out[key] = parse_value(depth + 1)
      skip_space()
      local c = text:sub(pos, pos)
      pos = pos + 1
      if c == "}" then
        return out
      elseif c ~= "," then
        pos = pos - 1
        fail("expected , or } in object")
      end
    end
  end

  function parse_value(depth)
    if depth > MAX_DECODE_DEPTH then
      fail("nested too deeply")
    end
    skip_space()
    local c = text:sub(pos, pos)
    if c == "{" then
      return parse_object(depth)
    elseif c == "[" then
      return parse_array(depth)
    elseif c == '"' then
      return parse_string()
    elseif c == "-" or c:match("%d") then
      return parse_number()
    elseif text:sub(pos, pos + 3) == "true" then
      pos = pos + 4
      return true
    elseif text:sub(pos, pos + 4) == "false" then
      pos = pos + 5
      return false
    elseif text:sub(pos, pos + 3) == "null" then
      pos = pos + 4
      return nil
    elseif c == "" then
      fail("unexpected end of text")
    end
    fail("unexpected character " .. string.format("%q", c))
  end

  local ok, result = pcall(function()
    local value = parse_value(1)
    skip_space()
    if pos <= #text then
      fail("text after the value")
    end
    return value
  end)

  if ok then
    return result, nil
  end
  if type(result) == "table" and result.message then
    return nil, string.format("%s at character %d", result.message, result.pos)
  end
  return nil, tostring(result)
end

return M
