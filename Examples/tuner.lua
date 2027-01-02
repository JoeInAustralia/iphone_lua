-- A tuner for a guitar, a violin or your voice: play one note at a time.
-- The needle points up, and turns green, when the note is in tune.

local paper, ink, faint, green, red = "#15202B", "#F2F5F7", "#7C8B99", "#3CCB7F", "#FF6B5E"
local tone            -- the last reading with a pitch
local needle = 0      -- where the needle is, in cents; it moves smoothly

local function draw()
  local w, h = graphics.width(), graphics.height()
  graphics.clear(paper)
  local is_fresh = tone and app.elapsed() - tone.elapsed < 1.5
  local in_tune = is_fresh and math.abs(tone.cents) <= 5
  needle = needle + ((is_fresh and tone.cents or 0) - needle) * 0.15

  local x, y = w / 2, h * 0.62
  local radius = math.min(w * 0.42, h * 0.4)
  graphics.set_text_align({horizontal = "center", vertical = "middle"})
  for cents = -50, 50, 10 do
    local angle = math.rad(cents * 1.2)
    local sin, cos = math.sin(angle), math.cos(angle)
    local inner = radius - (cents == 0 and 26 or 14)
    graphics.line({from = {x + sin * inner, y - cos * inner}, to = {x + sin * radius, y - cos * radius},
                   color = cents == 0 and ink or faint, line_width = cents == 0 and 4 or 2})
  end
  local angle = math.rad(needle * 1.2)
  local color = in_tune and green or is_fresh and red or faint
  graphics.line({from = {x, y}, to = {x + math.sin(angle) * (radius - 34), y - math.cos(angle) * (radius - 34)},
                 color = color, line_width = 5})
  graphics.circle({center = {x, y}, radius = 9, color = color})

  graphics.set_font({"system", size = 72, style = "bold"})
  graphics.text({is_fresh and tone.note or "–", at = {x, y + 70}, color = ink})
  graphics.set_font({size = 17})
  local words = "Play a note"
  if in_tune then
    words = "In tune"
  elseif is_fresh then
    words = ("%.0f cents too %s"):format(math.abs(tone.cents), tone.cents > 0 and "high" or "low")
  end
  graphics.text({words, at = {x, y + 122}, color = color})
  if is_fresh then graphics.text({("%.1f hertz"):format(tone.pitch), at = {x, y + 150}, color = faint}) end
end

assert(sound.watch_pitch({function(reading)
  if reading.pitch then tone = reading end
end, rate = 15}))
graphics.show({title = "Tuner", background = paper, on_draw = draw})
