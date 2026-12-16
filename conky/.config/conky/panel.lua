-- What the conky panels share (conky.conf: system, keys.conf: key bindings):
-- the colours, the card behind them and the space around the text.
--
--   local P = dofile(os.getenv("HOME") .. "/.config/conky/panel.lua")
--   conky.config = P.config({ name = "keys", alignment = "top_left", width = 400 })
--   conky.text = P.text(body, conky.config)
--
-- The card (card.lua, drawn by conky.lua's conky_card) is a Material card:
-- the surface colour at BG_ALPHA, RADIUS corners and a 1 px outline in
-- outline_variant. The text area is the whole card: the PAD around the text
-- is added to each line, as conky skips a bar (the card's pieces) that
-- starts past maximum_width from the margin.

local M = {}

M.here = os.getenv("HOME") .. "/.config/conky"
M.C = dofile(M.here .. "/palette.lua")
M.PAD = 22        -- space around the text, inside the card
M.GAP = 28        -- from the corner of the screen
M.BG_ALPHA = "b3" -- card opacity (hex: b3 = 70 %)
M.RADIUS = 16     -- card corners (px)
-- Where bars land at the start of the first line (measured on conky 1.22.1
-- with the default font and no window margins): a 1-row bar CARD_K rows
-- down; a line's x position stands for window column CARD_X.
M.CARD_K, M.CARD_X = 6, -2
-- Level of detail from panels.sh (CONKY_TRIM): 0 shows everything; each
-- level up leaves out more, so the panel fits a shorter output.
M.TRIM = math.max(0, math.floor(tonumber(os.getenv("CONKY_TRIM") or "") or 0))

local C = M.C

function M.icon(glyph) return "${font Lilex Nerd Font Propo:size=11}" .. glyph .. "${font}" end
function M.label(s) return "${color1}" .. s .. "${color}" end
-- a section title: icon and name in the accent colour, centred; RIGHT
-- (optional) at the right. ${alignc} centres all the rest of its line, so
-- the title goes alone on its line and RIGHT on the next one, moved up onto
-- it (TITLE_UP: the height of a line of text)
local TITLE_UP = 18
function M.title(glyph, name, right)
  return "${voffset 10}${alignc}${color2}" .. M.icon(glyph) .. "  ${font Lilex Nerd Font Mono:bold:size=10}" .. name
    .. "${font}${color}\n" .. (right and ("${voffset -" .. TITLE_UP .. "}${alignr}${color1}" .. right .. "${color}\n") or "")
end

-- config OPTS: the conky.config of a panel. OPTS: name (for the geometry
-- file), alignment (top_left or top_right), width (of the text, px); any
-- other conky setting in OPTS is passed through.
function M.config(opts)
  local cw = opts.width + 2 * M.PAD
  local cfg = {
    out_to_wayland = true,
    out_to_x = false,
    gap_x = M.GAP,
    gap_y = M.GAP,
    minimum_width = cw,
    maximum_width = cw,

    update_interval = 2,
    -- a reload would put the panel on whichever output has the focus:
    -- panels.sh starts it again instead
    disable_auto_reload = true,
    double_buffer = true,
    text_buffer_size = 65536, -- the card is long conky text
    max_user_text = 65536,

    own_window = true,
    own_window_argb_visual = true,
    own_window_transparent = true,
    border_inner_margin = 0,
    border_outer_margin = 0,
    border_width = 0,
    draw_borders = false,
    draw_outline = false,
    draw_shades = false,
    draw_graph_borders = false,
    stippled_borders = 0,

    use_xft = true,
    font = "Lilex Nerd Font Mono:size=10",
    default_bar_height = 4,
    default_graph_height = 22,

    default_color = C.on_surface,   -- values
    color1 = C.on_surface_variant,  -- labels
    color2 = C.primary,             -- titles, bars, keys
    color3 = C.tertiary,            -- warning
    color4 = C.error,               -- critical
    color5 = C.outline_variant,     -- idle, rules
    color6 = C.outline,             -- idle CPU threads (lighter than rules)

    lua_load = M.here .. "/conky.lua",
  }
  for k, v in pairs(opts) do
    if k ~= "name" and k ~= "width" then cfg[k] = v end
  end
  cfg.__name, cfg.__width = opts.name, cw
  return cfg
end

-- text BODY CFG: the panel's conky.text: the card first, then BODY, PAD from
-- every side of the card: each line starts PAD in, right-aligned parts stop
-- PAD short; the line the card is drawn on plus a voffset make the top space,
-- an empty last line the bottom one. Removes the helper fields from CFG.
function M.text(body, cfg)
  local name, cw = cfg.__name, cfg.__width
  cfg.__name, cfg.__width = nil, nil
  local pad = M.PAD
  body = body:gsub("\n", "\n${offset " .. pad .. "}"):gsub("%${alignr}", "${alignr " .. pad .. "}")
  return "${lua_parse card " .. table.concat({ cw, M.RADIUS, 1, "#" .. M.BG_ALPHA .. C.surface,
      "#ff" .. C.outline_variant, M.CARD_K, M.CARD_X, pad, cfg.gap_x, cfg.gap_y, cfg.alignment, name }, " ")
    .. "}\n${voffset -2}${offset " .. pad .. "}" .. body .. "${voffset 8}"
end

return M
