-- Material Design 3 colour roles for conky (hex without '#').
--
-- They come from the wallpaper: colors.sh writes them with matugen to
-- ~/.local/state/conky/colors.lua each time the picture changes. Until it has
-- run (or without matugen) these defaults are used: a dark tonal-spot scheme
-- from a blue seed. A role missing from the generated file, or not a 6-digit
-- hex value, falls back to its default.

local defaults = {
  surface = "111318",
  surface_container_lowest = "0c0e13",
  surface_container = "1d2024",
  surface_container_high = "282a2f",
  on_surface = "e2e2e9",
  on_surface_variant = "c4c6d0",
  outline = "8e9099",
  outline_variant = "44474e",
  primary = "aac7ff",
  primary_container = "284777",
  secondary = "bec6dc",
  secondary_container = "3e4759",
  tertiary = "ddbce0",
  tertiary_container = "573e5c",
  error = "ffb4ab",
}

local state = (os.getenv("XDG_STATE_HOME") or (os.getenv("HOME") .. "/.local/state"))
  .. "/conky/colors.lua"
local ok, generated = pcall(dofile, state)
if not ok or type(generated) ~= "table" then generated = {} end

local C = {}
for role, value in pairs(defaults) do
  local v = generated[role]
  C[role] = (type(v) == "string" and v:match("^%x%x%x%x%x%x$")) and v:lower() or value
end
return C
