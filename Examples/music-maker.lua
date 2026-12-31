-- Music maker: tap the squares to make a pattern, which plays round and round.
-- Each column is a moment, and each row a note or a drum. Any notes of this
-- scale sound well together, so there are no wrong ones.

local steps = 8
local seconds = 0.25   -- from one column to the next

local rows = {}
for _, note in ipairs(music.scale({"A3", kind = "minor_pentatonic"})) do
  table.insert(rows, 1, {name = note, colour = "#257DE0"})
end
for _, drum in ipairs{"hat", "snare", "kick"} do
  rows[#rows + 1] = {name = drum, colour = "#F47230"}
end

-- Something to start with.
local on = {}
for row = 1, #rows do on[row] = {} end
for _, square in ipairs{{6, 1}, {4, 3}, {3, 4}, {1, 6}, {9, 1}, {8, 3}, {9, 5}, {8, 7}, {7, 2}, {7, 4}, {7, 6}, {7, 8}} do
  on[square[1]][square[2]] = true
end

local clock, step = seconds, 0

-- Everything in a column sounds at once.
local function play_column(column)
  local notes = {}
  for row, item in ipairs(rows) do
    if on[row][column] then notes[#notes + 1] = item.name end
  end
  if #notes > 0 then
    music.play({tune = {{note = notes}}, instrument = "marimba", tempo = 60 / seconds, wait = false})
  end
end

local function layout()
  local w, h = graphics.width(), graphics.height()
  local left, top = 58, 16
  return left, top, (w - left - 12) / steps, (h - top - 24) / #rows
end

graphics.show({
  title = "Music maker",
  background = "#16202C",
  on_draw = function(frame)
    clock = clock + frame.dt
    if clock >= seconds then
      clock = clock % seconds
      step = step % steps + 1
      play_column(step)
    end
    graphics.clear("#16202C")
    graphics.set_font({size = 14})
    graphics.set_text_align({horizontal = "right", vertical = "middle"})
    local left, top, wide, high = layout()
    for row, item in ipairs(rows) do
      local y = top + (row - 1) * high
      graphics.text({item.name, at = {left - 10, y + high / 2}, colour = "#FFFFFFAA"})
      for column = 1, steps do
        local x = left + (column - 1) * wide
        local colour = on[row][column] and (column == step and "white" or item.colour)
          or column == step and "#FFFFFF33" or "#FFFFFF14"
        graphics.rounded_rect({x = x + 2, y = y + 2, width = wide - 4, height = high - 4, corner_radius = 8, colour = colour})
      end
    end
  end,
  on_touch = function(touch)
    if touch.phase ~= "began" then return end
    local left, top, wide, high = layout()
    local column = (touch.x - left) // wide + 1
    local row = (touch.y - top) // high + 1
    if on[row] and column >= 1 and column <= steps then on[row][column] = not on[row][column] end
  end,
})
