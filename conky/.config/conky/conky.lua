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
-- $XDG_RUNTIME_DIR/conky-panel-NAME whenever they change, for panels.sh. The
-- file is written on the first draw too, with height 0 (the height of the
-- text is only known from the second one on): panels.sh waits for it to know
-- the surface is there.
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

local function icon(glyph) return "${font Lilex Nerd Font Propo:size=11}" .. glyph .. "${font}" end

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

-- ${lua_parse profile}: the power profile (power-profiles-daemon), with the
-- bar's icons (sway/bar/icons.sh, modules/power.sh): from the ACPI platform
-- profile, or else the cpufreq governor and EPP. Empty when neither is there.
local PROFILE_ICONS = { ["power-saver"] = "\u{f032a}", balanced = "\u{f05d1}", performance = "\u{f14de}" }
function conky_profile()
  local name
  local p = read("/sys/firmware/acpi/platform_profile")
  if p then
    name = ({ ["low-power"] = "power-saver", quiet = "power-saver", cool = "power-saver",
      balanced = "balanced", performance = "performance", ["balanced-performance"] = "performance" })[p] or p
  else
    local cpu = "/sys/devices/system/cpu/cpu0/cpufreq/"
    local g, epp = read(cpu .. "scaling_governor"), read(cpu .. "energy_performance_preference") or ""
    if not g then return "" end
    if g == "performance" or epp == "performance" then name = "performance"
    elseif g == "schedutil" or g == "ondemand" or epp:match("^balance_") or epp == "default" then name = "balanced"
    else name = "power-saver" end
  end
  return icon(PROFILE_ICONS[name] or "\u{f02d7}") .. " " .. esc(name)
end

-- ${lua_parse fans}: the speed of every fan in rpm, one figure when they all
-- agree ("off" when all stand still). The fans are those of a hwmon driver, looked up once: the
-- laptop's own (thinkpad, dell_smm...) before acpi_fan, which only repeats
-- one of them.
local fan_inputs
local function fans()
  if fan_inputs then return fan_inputs end
  local by = {}
  local p = io.popen("ls -1 /sys/class/hwmon/hwmon*/fan*_input 2>/dev/null")
  for f in (p and p:lines() or function() end) do
    local dir = f:match("^(.*)/fan%d+_input$")
    local name = dir and read(dir .. "/name") or ""
    by[name] = by[name] or {}
    table.insert(by[name], f)
  end
  if p then p:close() end
  fan_inputs = {}
  for name, list in pairs(by) do
    if name ~= "acpi_fan" and #list > #fan_inputs then fan_inputs = list end
  end
  if #fan_inputs == 0 then fan_inputs = by.acpi_fan or {} end
  table.sort(fan_inputs)
  return fan_inputs
end
function conky_fans()
  local rpm, any = {}, false
  for _, f in ipairs(fans()) do
    local v = num(f) or 0
    any = any or v > 0
    rpm[#rpm + 1] = tostring(int(v))
  end
  if #rpm == 0 then return "-" end
  if not any then return "${color1}off${color}" end
  -- thinkpad_acpi lists a lone fan twice: one figure when they all agree
  local same = true
  for _, v in ipairs(rpm) do same = same and v == rpm[1] end
  return (same and rpm[1] or table.concat(rpm, " · ")) .. "${color1} rpm${color}"
end

-- ${lua_parse cores}: the load of every CPU thread as a cell (▁ to █) in the
-- accent colour (idle ones in the outline colour, color6, busy ones warn), laid out
-- by the CPU's topology (topology() below): the threads of one core
-- together, a space between cores, a row for each kind of core or L3 cache,
-- at most 8 cores a row. Each row ends with its average load.
local cells = { "▁", "▂", "▃", "▄", "▅", "▆", "▇", "█" }
local rows

-- "0-3,8" -> { 0, 1, 2, 3, 8 }
local function ranges(s)
  local t = {}
  for a, b in (s or ""):gmatch("(%d+)%-?(%d*)") do
    for i = tonumber(a), tonumber(b ~= "" and b or a) do t[#t + 1] = i end
  end
  return t
end

-- sysfs root: CONKY_SYSFS points it at a made-up tree, to try other CPUs
local SYS = os.getenv("CONKY_SYSFS") or "/sys"
local unpack = table.unpack or unpack

-- rows of cores: { name, cores = { {cpu, cpu}, ... } }. A hybrid Intel CPU
-- has a row for its performance cores (P) and one for its efficient ones (E,
-- listed in cpu_atom); any other, AMD included, a row for each group of cores
-- sharing an L3 cache (a CCD or CCX: two on a Ryzen 9 7950X, the Zen 5 and
-- the Zen 5c cores of a Ryzen AI apart), numbered when there are several.
local function topology()
  local cpu = SYS .. "/devices/system/cpu/cpu"
  local atom = {}
  for _, i in ipairs(ranges(read(SYS .. "/devices/cpu_atom/cpus"))) do atom[i] = true end
  local hybrid = next(atom) ~= nil
  local groups, byname, seen = {}, {}, {}
  for _, n in ipairs(ranges(read(SYS .. "/devices/system/cpu/online"))) do
    local core = read(cpu .. n .. "/topology/core_cpus_list")
      or read(cpu .. n .. "/topology/thread_siblings_list") or tostring(n)
    if not seen[core] then
      seen[core] = true
      local name = hybrid and (atom[n] and "E" or "P") or (read(cpu .. n .. "/cache/index3/shared_cpu_list") or "")
      local g = byname[name]
      if not g then
        g = { name = name, cores = {} }
        byname[name], groups[#groups + 1] = g, g
      end
      local c = ranges(core)
      table.sort(c)
      table.insert(g.cores, c)
    end
  end
  if hybrid then
    table.sort(groups, function(a, b) return a.name > b.name end) -- P before E
  else
    for i, g in ipairs(groups) do g.name = #groups > 1 and tostring(i) or "" end
  end
  local out = {}
  for _, g in ipairs(groups) do
    for i = 1, #g.cores, 8 do
      out[#out + 1] = { name = i == 1 and g.name or "", cores = { unpack(g.cores, i, math.min(#g.cores, i + 7)) } }
    end
  end
  return out
end

function conky_cores()
  rows = rows or topology()
  local named = false
  for _, r in ipairs(rows) do named = named or r.name ~= "" end
  local out = {}
  for _, r in ipairs(rows) do
    local groups, sum, n = {}, 0, 0
    for _, core in ipairs(r.cores) do
      local g = {}
      for _, cpu in ipairs(core) do
        -- conky counts from 1 (cpu0 is the whole CPU)
        local v = tonumber(conky_parse("${cpu cpu" .. (cpu + 1) .. "}")) or 0
        sum, n = sum + v, n + 1
        local glyph = cells[math.min(#cells, 1 + math.floor(v * #cells / 100))]
        local colour = v < 5 and "${color6}" or (alert(v, 75, 95) ~= "" and alert(v, 75, 95) or "${color2}")
        g[#g + 1] = colour .. glyph
      end
      groups[#groups + 1] = table.concat(g)
    end
    local avg = n > 0 and sum / n or 0
    -- all in the panel's font: a bigger one for the cells would not share
    -- the baseline of the label and the average (conky tops the text of a
    -- line, and ignores a voffset in the middle of one)
    out[#out + 1] = (named and ("${color1}" .. (r.name ~= "" and r.name or " ") .. "${color}  ") or "")
      .. table.concat(groups, " ") .. "${color}"
      .. ALIGNR .. "${color1}" .. paint(("%d%%"):format(int(avg)), alert(avg, 80, 95)) .. "${color}"
  end
  return table.concat(out, "\n" .. INDENT)
end

-- Cached output of slow commands (Taskwarrior, libvirt, apt...): run at most every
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

-- s cut to WIDTH characters, with an ellipsis
local function cut(s, width)
  if utf8.len(s) and utf8.len(s) > width then return s:sub(1, utf8.offset(s, width) - 1) .. "…" end
  return s
end

local function relative(secs)
  local a, sign = math.abs(secs), secs < 0 and "-" or ""
  if a < 3600 then return sign .. math.floor(a / 60) .. "min" end
  if a < 86400 then return sign .. math.floor(a / 3600) .. "h" end
  if a < 14 * 86400 then return sign .. math.floor(a / 86400) .. "d" end
  return sign .. math.floor(a / 604800) .. "w"
end

-- ${lua_parse tasks N WIDTH}: the N most urgent pending tasks, each with its
-- project first (dimmed, in a column, a rule after it) and when it is due at
-- the right; overdue in the error colour, due within
-- a day in the tertiary one. WIDTH counts the description and the project.
function conky_tasks(n, width)
  n, width = tonumber(n) or 5, tonumber(width) or 40
  return cached("tasks", 60, function()
    local rows = lines("task rc.verbose=nothing rc.hooks=off rc.gc=off status:pending export"
      .. " | jq -r 'sort_by(-.urgency) | .[:" .. n .. "][] | [(.due // \"\"), (.project // \"\"), .description] | @tsv'")
    if #rows == 0 then return "${color1}nothing pending${color}" end
    -- the project in a column of its own, as wide as the longest one and
    -- closed by a vertical rule: its last part (phd.paper: paper), up to 12
    -- characters
    local parsed, pw = {}, 0
    for _, row in ipairs(rows) do
      local due, project, desc = row:match("^([^\t]*)\t([^\t]*)\t(.*)$")
      if desc then
        project = cut(project:match("([^.]+)$") or "", 12)
        pw = math.max(pw, utf8.len(project) or #project)
        parsed[#parsed + 1] = { due = due, project = project, desc = desc }
      end
    end
    local out = {}
    for _, r in ipairs(parsed) do
      local col = ""
      if pw > 0 then
        col = "${color1}" .. esc(r.project) .. (" "):rep(pw - (utf8.len(r.project) or #r.project) + 1)
          .. "│${color} "
      end
      local desc = esc(cut(r.desc, math.max(8, width - (pw > 0 and pw + 3 or 0))))
      local t, when = r.due ~= "" and utc(r.due), ""
      if t then
        local left = os.difftime(t, os.time())
        when = paint(relative(left), alert(-left, -86400, 0))
      end
      out[#out + 1] = col .. desc .. ALIGNR .. when
    end
    return table.concat(out, "\n" .. INDENT)
  end)
end

-- "N running" at the right of the line's label and the names (of the VMs)
-- on a line of their own below it, dimmed and cut to the panel's width
-- (beside the label they ran into it); "none running" when there are none
local function running(names)
  if #names == 0 then return "${color1}none running${color}" end
  return #names .. " running\n" .. INDENT .. "${color1}" .. esc(cut(table.concat(names, ", "), 41)) .. "${color}"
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
    return running(up)
  end)
end

-- ${lua_parse containers}: how many of the user's podman containers are
-- running (rootless: the system's would need root); no names
function conky_containers()
  return cached("containers", 30, function()
    local n = 0
    for _, c in ipairs(lines("podman ps -q")) do
      if c ~= "" then n = n + 1 end
    end
    if n == 0 then return "${color1}none running${color}" end
    return n .. " running"
  end)
end

-- ${lua_parse pressure [any]}: memory pressure and OOM kills, only when
-- there are any: the share of time tasks stalled waiting for memory (PSI
-- "some", the higher of the last 10 and 60 s; shown from 1 %, warning from
-- 10 %, error from 40 %) and the processes the kernel's OOM killer killed
-- since boot (/proc/vmstat; a unit killed by systemd-oomd shows up as a
-- failed unit in the status instead). "any": "1" when there is something.
local function pressure()
  return cached("pressure", 4, function()
    local some = read("/proc/pressure/memory") or ""
    local a10, a60 = some:match("avg10=([%d.]+) avg60=([%d.]+)")
    local psi = math.max(tonumber(a10) or 0, tonumber(a60) or 0)
    local kills = 0
    for l in io.lines("/proc/vmstat") do
      local n = l:match("^oom_kill (%d+)")
      if n then kills = tonumber(n); break end
    end
    return { psi = psi, kills = kills }
  end)
end

function conky_pressure(what)
  local p = pressure()
  local show = p.psi >= 1 or p.kills > 0
  if what == "any" then return show and "1" or "0" end
  if not show then return "" end
  local out = {}
  if p.psi >= 1 then
    out[#out + 1] = "${color1}pressure${color} " .. paint(("%d%%"):format(int(p.psi)), alert(p.psi, 10, 40))
  end
  if p.kills > 0 then
    out[#out + 1] = "${color4}" .. icon("\u{f0028}") .. (" %d OOM kill%s"):format(p.kills, p.kills > 1 and "s" or "")
      .. "${color}" .. (p.psi >= 1 and "" or "${color1}  since boot${color}")
  end
  return table.concat(out, "   ")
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

-- ${lua_parse backup next|body [WARN_H]}: the borgmatic backups (backup.service,
-- started by backup.timer), from systemd and the stamps, every 30 s; the
-- repository itself is never opened (slow, and it would take borg's lock
-- from a backup). "next": when the timer fires next, for the section title.
-- "body": how long ago the last backup succeeded (the stamp backup.service
-- touches, as for the bar and the dashboard; warning past WARN_H hours, error
-- past twice that), one running for how long, or the last run failed (the
-- timer fired after the last success and nothing runs: also right after a
-- reboot, when systemd has forgotten the result), and when the repository was
-- last checked (backup-verify, where there is one; warning past 8 days, the
-- check is weekly).
local function backup_state()
  return cached("backup", 30, function()
    local r = lines([[bash -c '
      show() { systemctl --user show "$1" -p "$2" --value; }
      epoch() { [ -n "$1" ] && date -d "$1" +%s 2>/dev/null || echo; }
      s=${XDG_STATE_HOME:-$HOME/.local/state}
      show backup.service ActiveState
      epoch "$(show backup.service ExecMainStartTimestamp)"
      epoch "$(show backup.timer NextElapseUSecRealtime)"
      epoch "$(show backup.timer LastTriggerUSec)"
      stat -c %Y "$s/backup-last-success" 2>/dev/null || echo
      stat -c %Y "$s/backup-verify-last-ok" 2>/dev/null || echo']])
    return {
      running = r[1] == "active" or r[1] == "activating",
      started = tonumber(r[2] or ""),
      next = tonumber(r[3] or ""),
      fired = tonumber(r[4] or ""),
      ok = tonumber(r[5] or ""),
      checked = tonumber(r[6] or ""),
    }
  end)
end

function conky_backup(what, warn)
  local b, now = backup_state(), os.time()
  if what == "next" then
    if b.running or not b.next or b.next < now then return "" end
    return "${color1}next " .. os.date(b.next - now < 86400 and "%H:%M" or "%a %H:%M", b.next) .. "${color}"
  end
  warn = (tonumber(warn) or 48) * 3600
  local out = {}
  if b.ok then
    local age = now - b.ok
    out[#out + 1] = "${color1}last OK${color}" .. ALIGNR .. paint(relative(age) .. " ago", alert(age, warn, 2 * warn))
  else
    out[#out + 1] = "${color1}last OK${color}" .. ALIGNR .. "${color4}never${color}"
  end
  if b.running then
    out[#out + 1] = "${color3}" .. icon("\u{f0450}") .. " running${color}"
      .. (b.started and (ALIGNR .. "${color1}for " .. relative(now - b.started) .. "${color}") or "")
  elseif b.fired and (not b.ok or b.fired > b.ok) then
    out[#out + 1] = "${color4}" .. icon("\u{f0028}") .. " last run failed${color}"
      .. ALIGNR .. "${color1}" .. os.date("%a %H:%M", b.fired) .. "${color}"
  end
  if b.checked then
    local age = now - b.checked
    out[#out + 1] = "${color1}checked${color}" .. ALIGNR .. paint(relative(age) .. " ago", alert(age, 8 * 86400, 15 * 86400))
  end
  return table.concat(out, "\n" .. INDENT)
end

-- ${lua_parse status}: what needs doing, empty when nothing does: package
-- updates (apt, looked at every hour), failed systemd units (the system's and the user's) and a
-- reboot pending (Debian's /run/reboot-required, or a newer kernel installed
-- than the one running).
function conky_status()
  local updates = cached("updates", 3600, function()
    if os.execute("command -v apt-get >/dev/null") ~= true then return 0 end
    return #lines("apt-get -s -qq -o Debug::NoLocking=1 dist-upgrade | grep '^Inst '")
  end)
  local failed = cached("failed", 60, function()
    return #lines("systemctl --failed --no-legend --plain") + #lines("systemctl --user --failed --no-legend --plain")
  end)
  local reboot = cached("reboot", 300, function()
    if read("/run/reboot-required") then return true end
    local newest = lines("ls -1 /boot | sed -n 's/^vmlinuz-//p' | sort -V | tail -1")[1]
    local running = lines("uname -r")[1]
    return newest ~= nil and running ~= nil and newest ~= running
  end)
  local out = {}
  if updates > 0 then out[#out + 1] = icon("\u{f03d7}") .. (" %d update%s"):format(updates, updates > 1 and "s" or "") end
  if failed > 0 then
    out[#out + 1] = "${color4}" .. icon("\u{f0028}") .. (" %d failed unit%s"):format(failed, failed > 1 and "s" or "") .. "${color}"
  end
  if reboot then out[#out + 1] = "${color3}" .. icon("\u{f0709}") .. " reboot needed${color}" end
  return table.concat(out, "   ")
end

-- Devices on battery (mouse, keyboard, headphones...) from upower, looked at
-- every minute: { kind, model, pct }. The laptop's own battery and the
-- chargers are left out.
local function peripherals()
  return cached("peripherals", 60, function()
    local found, dev = {}, nil
    for _, l in ipairs(lines("upower -d")) do
      local path = l:match("^Device: .*/(.-)%s*$")
      if path then
        dev = nil
        if not (path:match("^battery_BAT") or path:match("^line_power") or path == "DisplayDevice") then
          dev = { kind = path:match("^(%a+)") or "" }
          found[#found + 1] = dev
        end
      elseif dev then
        local model = l:match("^%s+model:%s+(.-)%s*$")
        local pct = l:match("^%s+percentage:%s+(%d+)")
        if model then dev.model = model end
        if pct and not dev.pct then dev.pct = tonumber(pct) end
      end
    end
    local out = {}
    for _, d in ipairs(found) do
      if d.pct and d.model then out[#out + 1] = d end
    end
    return out
  end)
end

-- ${lua_parse peripherals}: each device as its icon, name and charge, warning
-- under 20 %, critical under 10 %; "0" with ${lua_parse peripherals any}
-- when there are none (for ${if_match})
local DEVICE_ICONS = { mouse = "\u{f037d}", keyboard = "\u{f030c}", headphones = "\u{f02cb}",
  headset = "\u{f02cb}", gaming = "\u{f0297}", phone = "\u{f011c}", tablet = "\u{f04f7}" }
function conky_peripherals(what)
  local list = peripherals()
  if what == "any" then return #list > 0 and "1" or "0" end
  local out = {}
  for _, d in ipairs(list) do
    out[#out + 1] = icon(DEVICE_ICONS[d.kind] or "\u{f0079}") .. " " .. esc(cut(d.model, 14))
      .. " " .. paint(("%d%%"):format(d.pct), alert(d.pct, 20, 10, true))
  end
  return table.concat(out, "   ")
end

-- What is playing, from the MPRIS players (playerctl): Firefox with YouTube
-- Music, Spotify, mpv... The first one playing, looked at once per update.
local function playing()
  return cached("music", 1, function()
    for _, l in ipairs(lines("playerctl -a metadata --format"
      .. " '{{status}}\t{{playerName}}\t{{artist}}\t{{title}}\t{{position}}\t{{mpris:length}}'")) do
      local st, player, artist, title, pos, len = l:match("^(%w+)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t(%d*)\t(%d*)$")
      if st == "Playing" then
        return { player = player, artist = artist, title = title, pos = tonumber(pos), len = tonumber(len) }
      end
    end
    return false
  end)
end

-- ${lua_parse playing}: 1 while something plays (for ${if_match})
function conky_playing() return playing() and "1" or "0" end

-- ${lua_parse music WHAT [WIDTH]}: the player's name (WHAT player), the
-- track (track: title, and artist on a second line), or its time (time:
-- position / length)
function conky_music(what, width)
  local m = playing()
  if not m then return "" end
  width = tonumber(width) or 40
  if what == "player" then return esc(m.player:gsub("^%l", string.upper)) end
  if what == "time" then
    local function mmss(us) local secs = math.floor(us / 1000000)
      return ("%d:%02d"):format(math.floor(secs / 60), secs % 60) end
    if not (m.pos and m.len and m.len > 0) then return "" end
    return mmss(m.pos) .. " / " .. mmss(m.len)
  end
  local s = esc(cut(m.title, width))
  if m.artist ~= "" then s = s .. "\n" .. INDENT .. "${color1}" .. esc(cut(m.artist, width)) .. "${color}" end
  return s
end

-- ${lua_bar H,W music_pos}: how far into the track
function conky_music_pos()
  local m = playing()
  if not (m and m.pos and m.len and m.len > 0) then return 0 end
  return math.min(100, 100 * m.pos / m.len)
end

-- ${lua_parse events N WIDTH DAYS [SKIP...]}: the next N events of
-- Thunderbird's calendars within DAYS days (calendar.py, read every 5 min),
-- calendars named SKIP left out. Starting within 15 minutes or going on: in
-- the tertiary colour.
local CALENDAR = debug.getinfo(1, "S").source:match("^@(.*/)") .. "calendar.py"
function conky_events(n, width, days, ...)
  n, width, days = tonumber(n) or 5, tonumber(width) or 34, tonumber(days) or 7
  local skip = ""
  for _, name in ipairs({ ... }) do
    if name:match("^[%w_-]+$") then skip = skip .. " --skip " .. name end
  end
  local rows = cached("events", 300, function()
    return lines("python3 -I " .. CALENDAR .. " --days " .. days .. " --max " .. n .. skip)
  end)
  if #rows == 0 then return "${color1}nothing in the next " .. days .. " days${color}" end
  local now = os.time()
  local today = os.date("%Y%m%d", now)
  local tomorrow = os.date("%Y%m%d", now + 86400)
  local out = {}
  for _, row in ipairs(rows) do
    local s, e, allday, title = row:match("^(%d+)\t(%d+)\t(%d)\t(.*)$")
    s, e = tonumber(s), tonumber(e)
    if s and e > now then
      local day = os.date("%Y%m%d", s)
      local when = day == today and "today" or day == tomorrow and "tomorrow" or os.date("%a %d", s)
      local colour = ""
      if allday == "1" then
        if s <= now then when = "today" end
      elseif s <= now then
        when, colour = "now", "${color3}"
      else
        when = (day == today and "" or when .. " ") .. os.date("%H:%M", s)
        if s - now <= 900 then colour = "${color3}" end
      end
      out[#out + 1] = esc(cut(title, width)) .. ALIGNR .. paint(when, colour)
    end
  end
  return table.concat(out, "\n" .. INDENT)
end
