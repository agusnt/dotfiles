-- The panel background: a Material card (rounded corners, thin outline,
-- semi-transparent fill), for conky on Wayland.
--
-- There conky 1.22 clears its window to transparent whatever
-- own_window_colour says, and gives Lua no Cairo surface, so the card is
-- built from the one filled shape conky draws there: bars, in the current
-- colour with its alpha (#AARRGGBB). The rounded rows are drawn one by one,
-- each pixel in the colour that the outline and the fill covering it give
-- (4 x 4 samples, so the curve is smooth); the straight middle in strips a
-- few rows tall.
--
-- What a bar paints, measured on conky 1.22.1 (x: the position where the bar
-- starts; it moves x by w):
--   ${lua_bar h,w full}     columns x+1 .. x+w+1 (w+1), h+1 rows: a block
--   ${lua_bar 0,w frac w}   columns x+2 .. x+w (w-1), one row: only its
--                           outline (the fill is 0 px wide), so 1 px runs work
-- A 1-px column in a strip (the side outlines) is a 2-px block half outside
-- the window, which clips it. A bar taller than the font would make the line
-- taller, so strips stay below it; and conky skips a bar that starts past
-- maximum_width, so conky.conf leaves that unset.

local M = {}

local SS = 4       -- samples per pixel side
local STRIP = 12   -- rows per strip in the straight middle (below the font height)

-- coverage of pixel (px, py) by a rounded rectangle [x0, x1] x [y0, y1] of radius r
local function coverage(px, py, x0, y0, x1, y1, r)
  if x1 <= x0 or y1 <= y0 then return 0 end
  local n = 0
  for sy = 0, SS - 1 do
    local y = py + (sy + 0.5) / SS
    for sx = 0, SS - 1 do
      local x = px + (sx + 0.5) / SS
      if x >= x0 and x <= x1 and y >= y0 and y <= y1 then
        local cx = math.max(x0 + r, math.min(x, x1 - r))
        local cy = math.max(y0 + r, math.min(y, y1 - r))
        local dx, dy = x - cx, y - cy
        if dx * dx + dy * dy <= r * r then n = n + 1 end
      end
    end
  end
  return n / (SS * SS)
end

-- "#AARRGGBB" or "#RRGGBB" -> alpha (0-1), r, g, b (0-255)
local function rgba(hex)
  hex = hex:gsub("^#", "")
  if #hex == 6 then hex = "ff" .. hex end
  return tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16),
    tonumber(hex:sub(5, 6), 16), tonumber(hex:sub(7, 8), 16)
end

-- premultiplied pixel {a, r, g, b} -> "#AARRGGBB" (nil when transparent)
local function hex(p)
  local a = p[1]
  if a < 0.5 / 255 then return nil end
  local function c(v) return math.max(0, math.min(255, math.floor(v / a + 0.5))) end
  return ("#%02x%02x%02x%02x"):format(math.floor(a * 255 + 0.5), c(p[2]), c(p[3]), c(p[4]))
end

-- row y of a W x H card as runs {x, len, colour} (transparent pixels left out)
local function row(y, W, H, r, bw, fill, line)
  local fa, fr, fg, fb = table.unpack(fill)
  local la, lr, lg, lb = table.unpack(line)
  local runs, prev = {}, nil
  for x = 0, W - 1 do
    local o = coverage(x, y, 0, 0, W, H, r)
    local i = coverage(x, y, bw, bw, W - bw, H - bw, math.max(0, r - bw))
    local b = o - i
    local c = hex({ b * la + i * fa, b * la * lr + i * fa * fr, b * la * lg + i * fa * fg,
      b * la * lb + i * fa * fb })
    if c and prev and prev[3] == c and prev[1] + prev[2] == x then
      prev[2] = prev[2] + 1
    elseif c then
      prev = { x, 1, c }
      runs[#runs + 1] = prev
    end
  end
  return runs
end

-- The conky text that draws a W x H card whose top-left corner is the
-- window's, from the start of a line. X0: where the line starts (the left
-- margin); K: the window row a 1-row bar lands on when the line is not moved
-- (depends on the font and the top margin). The moves add up to nothing in y,
-- so the line ends where it started.
local cache = {}
function M.text(W, H, r, bw, fill_hex, line_hex, K, X0)
  local key = table.concat({ W, H, r, bw, fill_hex, line_hex, K, X0 }, " ")
  if cache.key == key then return cache.text end

  local fill, line = { rgba(fill_hex) }, { rgba(line_hex) }
  -- cur, cx: the line's vertical offset and its x position so far; colour_now
  -- the colour set last. Moves are relative (voffset, offset: goto does not
  -- take window coordinates on Wayland).
  local out, cur, cx, colour_now = {}, 0, X0, nil
  local function move(s, start, colour)
    if s ~= cur then out[#out + 1] = ("${voffset %d}"):format(s - cur) end
    if start ~= cx then out[#out + 1] = ("${offset %d}"):format(start - cx) end
    if colour ~= colour_now then out[#out + 1] = ("${color %s}"):format(colour) end
    cur, colour_now = s, colour
  end
  -- one row, LEN px from x
  local function line_run(x, y, len, colour)
    move(y - K, x - 2, colour)
    out[#out + 1] = ("${lua_bar 0,%d frac %d}"):format(len + 1, len + 1)
    cx = x - 2 + len + 1
  end
  -- a block ROWS tall and LEN wide from (x, y); 1 px wide only at the window's edges
  local function block(x, y, len, rows, colour)
    if len == 1 then
      if x == 0 then x = -1 end
      len = 2
    end
    local h = rows - 1
    move(y - K + h // 2, x - 1, colour)
    out[#out + 1] = ("${lua_bar %d,%d full}"):format(h, len - 1)
    cx = x - 1 + len - 1
  end

  local top = math.max(r, bw)
  for y = 0, top - 1 do
    for _, run in ipairs(row(y, W, H, r, bw, fill, line)) do line_run(run[1], y, run[2], run[3]) end
  end
  local mid = row(top, W, H, r, bw, fill, line)
  local y = top
  while y < H - top do
    local rows = math.min(STRIP, H - top - y)
    for _, run in ipairs(mid) do block(run[1], y, run[2], rows, run[3]) end
    y = y + rows
  end
  for y = H - top, H - 1 do
    for _, run in ipairs(row(y, W, H, r, bw, fill, line)) do line_run(run[1], y, run[2], run[3]) end
  end
  -- back to where the line started, so the card adds no width to it either
  out[#out + 1] = ("${color}${voffset %d}${offset %d}"):format(-cur, X0 - cx)

  cache.key, cache.text = key, table.concat(out)
  return cache.text
end

return M
