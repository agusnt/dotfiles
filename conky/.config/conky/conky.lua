-- Helpers for conky.conf, called from its text with ${lua_parse NAME ARGS}.
-- Each returns conky text that conky parses again, so it may hold ${colorN}.
--
-- Same rule as the bar: values in the plain text colour, coloured only when
-- they need attention: ${color3} (tertiary) to warn, ${color4} (error) when
-- critical.

local function read(path)
  local f = io.open(path)
  if not f then return nil end
  local s = f:read("l")
  f:close()
  return s
end

local function num(path) return tonumber(read(path) or "") end

-- a number as an integer, for %d (Lua 5.4 refuses a float there: k10temp
-- gives 43875 millidegrees)
local function int(v) return math.floor(v + 0.5) end

-- text from outside (task names, file contents) for conky's text: "$" and
-- "#" (which starts a comment there) escaped
local function esc(s) return (s:gsub("%$", "$$"):gsub("#", "\\#")) end

-- alert V WARN CRIT [LOW]: colour for V (higher is worse; LOW: lower is worse)
local function alert(v, warn, crit, low)
  if not v then return "" end
  if low then v, warn, crit = -v, -warn, -crit end
  if v >= crit then return "${color4}" end
  if v >= warn then return "${color3}" end
  return ""
end

-- ${lua_bar H,W full}: a full bar. ${lua_bar H,W frac W}: a bar whose fill
-- is 0 px wide, only its outline drawn. Both for the card (card.lua).
function conky_full() return 100 end
function conky_frac(w) return 100 / (tonumber(w) or 100) end

-- ${lua_parse card WIDTH RADIUS BORDER FILL LINE K X0 PAD GAP_X GAP_Y ANCHOR
-- NAME}: the panel background, drawn first: a rounded card WIDTH wide and as
-- tall as the text was in the last update (see card.lua, panel.lua). PAD is
-- also kept for the helpers below whose text spans several lines: each of
-- their lines starts PAD in. The panel's place (ANCHOR: top_left or
-- top_right, GAP_X and GAP_Y from that corner), size and output (from
-- panels.sh; absent when conky was started some other way) go to
-- $XDG_RUNTIME_DIR/conky-panel-NAME whenever they change, for panels.sh and
-- sway/scripts/conky-peek.py. The file is written on the first draw too, with
-- height 0 (the height of the text is only known from the second one on):
-- panels.sh waits for it to know the surface is there.
local card = dofile(debug.getinfo(1, "S").source:match("^@(.*/)") .. "card.lua")
local INDENT, ALIGNR, geometry, draws = "", "${alignr}", nil, 0
function conky_card(width, radius, border, fill, line, k, x0, pad, gap_x, gap_y, anchor, name)
  INDENT = "${offset " .. (tonumber(pad) or 0) .. "}"
  ALIGNR = "${alignr " .. (tonumber(pad) or 0) .. "}"
  local th = conky_window and conky_window.text_height or 0
  draws = draws + 1
  local w, h = tonumber(width), draws > 1 and math.max(0, math.floor(th)) or 0
  local out = (os.getenv("CONKY_OUTPUT") or ""):match("^[%w_.-]*$") or ""
  local g = ("%s %d %d %d %d %s"):format(anchor, tonumber(gap_x) or 0, tonumber(gap_y) or 0, w, h, out)
    :gsub(" $", "") .. "\n"
  local run = os.getenv("XDG_RUNTIME_DIR")
  if g ~= geometry and run and name and name:match("^[%w_-]+$") then
    local f = io.open(run .. "/conky-panel-" .. name, "w")
    if f then f:write(g); f:close(); geometry = g end
  end
  if h == 0 then return "" end
  return card.text(w, h, tonumber(radius), tonumber(border), fill, line, tonumber(k), tonumber(x0))
end

local function paint(text, colour) return colour == "" and text or colour .. text .. "${color}" end

-- ${lua_parse pct WARN CRIT VAR [ARGS]}: a conky percentage (${VAR ARGS}) as
-- "NN%", coloured from WARN and CRIT.
function conky_pct(warn, crit, ...)
  local v = tonumber(conky_parse("${" .. table.concat({ ... }, " ") .. "}"))
  if not v then return "-" end
  return paint(("%d%%"):format(int(v)), alert(v, tonumber(warn), tonumber(crit)))
end

-- plugged: a charger is connected (a supply that is not a battery, nor a
-- device's own like a mouse's, is online: the mains adapter or a USB-C one)
local function plugged()
  local p = io.popen("ls -1 /sys/class/power_supply 2>/dev/null")
  if not p then return false end
  local on = false
  for s in p:lines() do
    local dir = "/sys/class/power_supply/" .. s .. "/"
    if read(dir .. "type") ~= "Battery" and read(dir .. "scope") ~= "Device" and read(dir .. "online") == "1" then
      on = true
    end
  end
  p:close()
  return on
end

-- ${lua_parse battery BAT}: level, state and time left of a battery
-- (/sys/class/power_supply/BAT); warns below 20 %, critical below 10 % when
-- discharging. A status the driver leaves as "Unknown" (thinkpad_acpi does
-- between the charge thresholds) is read from the charger instead.
function conky_battery(bat)
  local dir = "/sys/class/power_supply/" .. bat .. "/"
  local cap = num(dir .. "capacity")
  if not cap then return "-" end
  local status = read(dir .. "status") or "Unknown"
  if status ~= "Charging" and status ~= "Discharging" and status ~= "Full" and status ~= "Not charging" then
    status = plugged() and "Not charging" or "Discharging"
  end
  local colour = status == "Discharging" and alert(cap, 20, 10, true) or ""
  local text = paint(("%d%%"):format(int(cap)), colour)
  local what = ({ Charging = "charging", Discharging = "on battery", Full = "full",
    ["Not charging"] = "plugged in" })[status]
  if status == "Charging" or status == "Discharging" then
    local left = conky_parse("${battery_time " .. bat .. "}")
    if left ~= "" and left ~= "unknown" then what = what .. " · " .. left end
  end
  return text .. "${color1}  " .. what .. "${color}"
end

-- hwmon directory by driver name (coretemp, k10temp, amdgpu...), looked up once
local hwmons = {}
local function hwmon(name)
  if hwmons[name] == nil then
    hwmons[name] = false
    local p = io.popen("grep -lx '" .. name:gsub("[^%w_-]", "") .. "' /sys/class/hwmon/hwmon*/name 2>/dev/null")
    if p then
      local first = p:read("l")
      p:close()
      if first then hwmons[name] = first:gsub("/name$", "") end
    end
  end
  return hwmons[name] or nil
end

-- ${lua_parse temp DRIVER N WARN CRIT}: temperature N of a hwmon driver, "NN°C"
function conky_temp(name, n, warn, crit)
  local dir = hwmon(name)
  local t = dir and num(dir .. "/temp" .. n .. "_input")
  if not t then return "-" end
  t = t / 1000
  return paint(("%d°C"):format(int(t)), alert(t, tonumber(warn), tonumber(crit)))
end

-- ${lua_parse fan DRIVER N}: fan N of a hwmon driver in rpm
function conky_fan(name, n)
  local dir = hwmon(name)
  local r = dir and num(dir .. "/fan" .. n .. "_input")
  return r and ("%d rpm"):format(int(r)) or "-"
end

-- ${lua_parse gpu CARD}: load and VRAM of an amdgpu card (cardN)
local function gib(bytes) return ("%.1f"):format(bytes / 2 ^ 30) end
function conky_gpu(card)
  local dev = "/sys/class/drm/" .. card .. "/device/"
  local busy = num(dev .. "gpu_busy_percent")
  local used, total = num(dev .. "mem_info_vram_used"), num(dev .. "mem_info_vram_total")
  local s = busy and paint(("%d%%"):format(int(busy)), alert(busy, 80, 95)) or "-"
  if used and total and total > 0 then
    s = s .. "${color1}   VRAM ${color}" .. paint(gib(used) .. "/" .. gib(total) .. " GiB",
      alert(100 * used / total, 85, 95))
  end
  return s
end

-- ${lua_parse cores}: one cell per CPU thread, two rows, its height and colour
-- following its load; idle threads in the outline colour.
local ncpu
local cells = { "▁", "▂", "▃", "▄", "▅", "▆", "▇", "█" }
function conky_cores()
  if not ncpu then
    ncpu = 0
    for line in io.lines("/proc/stat") do
      if line:match("^cpu%d") then ncpu = ncpu + 1 end
    end
  end
  local per_row = ncpu > 16 and math.ceil(ncpu / 2) or ncpu
  local out = {}
  for i = 1, ncpu do
    local v = tonumber(conky_parse("${cpu cpu" .. i .. "}")) or 0
    local glyph = cells[math.min(#cells, 1 + math.floor(v * #cells / 100))]
    local colour = v < 5 and "${color5}" or (alert(v, 75, 95) ~= "" and alert(v, 75, 95) or "${color2}")
    out[#out + 1] = colour .. glyph .. "${color}"
    if i % per_row == 0 and i < ncpu then
      out[#out + 1] = "\n" .. INDENT
    elseif i < ncpu then
      out[#out + 1] = " "
    end
  end
  return table.concat(out)
end

-- Cached output of slow commands (Taskwarrior, libvirt): run at most every
-- TTL seconds.
local cache = {}
local function cached(key, ttl, fn)
  local c = cache[key]
  if not c or os.time() - c.at >= ttl then
    c = { at = os.time(), value = fn() }
    cache[key] = c
  end
  return c.value
end

local function lines(cmd)
  local p = io.popen(cmd .. " 2>/dev/null")
  if not p then return {} end
  local t = {}
  for l in p:lines() do t[#t + 1] = l end
  p:close()
  return t
end

-- "20261216T230000Z" -> seconds since the epoch (the date is UTC)
local function utc(stamp)
  local y, mo, d, h, mi, s = stamp:match("^(%d%d%d%d)(%d%d)(%d%d)T(%d%d)(%d%d)(%d%d)Z$")
  if not y then return nil end
  local t = os.time({ year = y, month = mo, day = d, hour = h, min = mi, sec = s })
  -- os.time read it as local time: add the local offset back
  local now = os.time()
  return t + os.difftime(now, os.time(os.date("!*t", now)))
end

local function relative(secs)
  local a, sign = math.abs(secs), secs < 0 and "-" or ""
  if a < 3600 then return sign .. math.floor(a / 60) .. "min" end
  if a < 86400 then return sign .. math.floor(a / 3600) .. "h" end
  if a < 14 * 86400 then return sign .. math.floor(a / 86400) .. "d" end
  return sign .. math.floor(a / 604800) .. "w"
end

-- ${lua_parse tasks N WIDTH}: the N most urgent pending tasks, due date first;
-- overdue in the error colour, due within a day in the tertiary one.
function conky_tasks(n, width)
  n, width = tonumber(n) or 5, tonumber(width) or 40
  return cached("tasks", 60, function()
    local rows = lines("task rc.verbose=nothing rc.hooks=off rc.gc=off status:pending export"
      .. " | jq -r 'sort_by(-.urgency) | .[:" .. n .. "][] | [(.due // \"\"), .description] | @tsv'")
    if #rows == 0 then return "${color1}nothing pending${color}" end
    local out = {}
    for _, row in ipairs(rows) do
      local due, desc = row:match("^([^\t]*)\t(.*)$")
      if desc then
        if utf8.len(desc) and utf8.len(desc) > width then
          desc = desc:sub(1, utf8.offset(desc, width) - 1) .. "…"
        end
        desc = esc(desc)
        local t, when = due ~= "" and utc(due), ""
        if t then
          local left = os.difftime(t, os.time())
          when = paint(relative(left), alert(-left, -86400, 0))
        end
        out[#out + 1] = desc .. ALIGNR .. when
      end
    end
    return table.concat(out, "\n" .. INDENT)
  end)
end

-- ${lua_parse vms}: virtual machines running under libvirt, the user's own
-- (qemu:///session) and the system ones (qemu:///system)
function conky_vms()
  return cached("vms", 30, function()
    local up = {}
    for _, uri in ipairs({ "qemu:///session", "qemu:///system" }) do
      for _, v in ipairs(lines("virsh -c " .. uri .. " list --name")) do
        if v ~= "" then up[#up + 1] = v end
      end
    end
    if #up == 0 then return "${color1}none running${color}" end
    return #up .. " running${color1}  " .. esc(table.concat(up, ", ")) .. "${color}"
  end)
end

-- ${lua_parse caption WIDTH}: what the picture of the day shows (wallpaper.sh),
-- cut to WIDTH characters
function conky_caption(width)
  width = tonumber(width) or 40
  return cached("caption", 300, function()
    local f = (os.getenv("XDG_CACHE_HOME") or (os.getenv("HOME") .. "/.cache")) .. "/wallpaper/current.txt"
    local title = read(f)
    if not title then return "" end
    if utf8.len(title) and utf8.len(title) > width then
      title = title:sub(1, utf8.offset(title, width) - 1) .. "…"
    end
    return esc(title)
  end)
end
