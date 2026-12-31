-- graphics.lua
-- The part of the 'graphics' library that is not drawing: showing the
-- canvas, its events, and drawing into images and PDF documents. The rest
-- is graphics.c, which describes how drawing reaches the app.
--
-- This file is compiled into the runtime (graphics_script.h, made by
-- Scripts/embed-lua.py) and runs once per Lua state, with:
--   graphics   the library table, with the drawing functions
--   methods    the methods of images
--   native     functions for this file
--   decode     decodes JSON
--   name_arguments(methods, kind)   has the methods of a kind of object take
--              their arguments by name
-- It returns the library table, the event dispatcher and the idle function.
-- Only the base library may be relied on: scripts can run without the
-- others.

local graphics, methods, native, decode, name_arguments = ...

local error = error

-- The callbacks and settings given to graphics.show, or nil when no canvas
-- is shown.
local canvas

-- Fingers on the canvas, by id, in the order they came down.
local touches = {}
-- Keys held down, by name.
local keys = {}
-- When the last frame was drawn, by the app's clock.
local last_frame


-- {======================================================
-- The canvas
-- =======================================================

-- graphics.show: fills the screen with an empty canvas. Shown again, it
-- starts afresh with the new options.
function graphics.show(options)
  local new = options
  local rate = new.frame_rate
  if rate and not (rate >= 1 and rate <= 120) then
    error("graphics.show: 'frame_rate' must be from 1 to 120, not " .. rate, 2)
  end
  if new.background and native.color(new.background) == nil then
    error("graphics.show: '" .. new.background .. "' is not a color: use a name such as 'red', a hex color " ..
          "such as '#FF8800', or {255, 136, 0}", 2)
  end
  if not native.is_canvas_target() then
    error("graphics.show cannot be called while drawing into an image", 2)
  end
  local background = new.background or "white"
  local size, reason, code = native.request("show", {
    title = new.title or "",
    background = native.color(background),
    fullscreen = new.fullscreen or false,
    frame_rate = new.frame_rate or 60,
    animated = new.on_draw ~= nil,
  })
  if size == nil then return nil, reason, code end
  canvas = new
  touches = {}
  keys = {}
  last_frame = nil
  native.open_canvas(size.width, size.height, size.scale, background)
  return true
end

-- graphics.close(): takes the canvas away, which ends the program unless a
-- 'ui' screen is shown.
function graphics.close()
  if canvas == nil then return end
  canvas = nil
  touches = {}
  keys = {}
  native.close_canvas()
  native.request("close")
end

-- graphics.update(): shows what has been drawn so far, during a long
-- drawing.
function graphics.update()
  native.present()
end

-- graphics.touches(): the fingers on the canvas now.
function graphics.touches()
  local list = {}
  for i = 1, #touches do
    local t = touches[i]
    list[i] = {id = t.id, x = t.x, y = t.y}
  end
  return list
end

function graphics.is_key_down(key)
  return keys[key] == true
end

-- }======================================================


-- {======================================================
-- Drawing into images and documents
-- =======================================================

-- image:draw: graphics functions draw into the image while 'draw' runs.
function methods.draw(image, draw)
  local target <close> = native.enter(image)
  if target == nil then error("the image is already being drawn into", 2) end
  draw(image)
  return image
end

-- Turns a rectangle or a point in fractions of a picture, as 'vision' gives,
-- into one in points of a picture drawn with this size.
function graphics.from_fractions(place, size)
  local width, height = size.width or size[1], size.height or size[2]
  if place.width then
    return {x = place.x * width, y = place.y * height, width = place.width * width, height = place.height * height}
  end
  return {x = (place.x or place[1]) * width, y = (place.y or place[2]) * height}
end

-- graphics.save_pdf: draw(page) is called for each page.
function graphics.save_pdf(path, size, draw, pages)
  local width, height = size.width or size[1], size.height or size[2]
  if not (width > 0 and width <= 14400 and height > 0 and height <= 14400) then
    error("graphics.save_pdf: the width and height of 'size' must be more than 0 and at most 14400 points", 2)
  end
  pages = pages or 1
  if pages < 1 then error("graphics.save_pdf: 'pages' must be at least 1, not " .. pages, 2) end
  local document = native.new_pdf(width, height)
  do
    local target <close> = native.enter(document)
    for page = 1, pages do
      native.pdf_page()
      draw(page)
    end
  end
  return native.pdf_save(document, path)
end

-- }======================================================


-- {======================================================
-- Events from the app
-- =======================================================

local function touch_index(id)
  for i = 1, #touches do
    if touches[i].id == id then return i end
  end
end

-- Gives an event its two times: 'elapsed' is by the app, or now.
local function timed(event, elapsed)
  event.timestamp, event.elapsed = native.clock(elapsed)
  return event
end

local function touch(event)
  local id, phase, x, y = event.id, event.phase, event.x, event.y
  local index = touch_index(id)
  local known = touches[index or 0]
  local dx, dy = 0, 0
  if known then dx, dy = x - known.x, y - known.y end
  if phase == "began" or phase == "moved" then
    if known then
      known.x, known.y = x, y
    else
      touches[#touches + 1] = {id = id, x = x, y = y}
    end
  elseif index then
    for i = index, #touches do touches[i] = touches[i + 1] end
  end
  if canvas.on_touch then
    return canvas.on_touch(timed({id = id, phase = phase, x = x, y = y, dx = dx, dy = dy,
                                  taps = event.taps, radius = event.radius}, event.time))
  end
end

local function key(event)
  local name = event.key
  local down = event.phase == "began"
  keys[name] = down or nil
  if canvas.on_key then
    return canvas.on_key(timed({
      key = name, phase = event.phase, text = event.text or "",
      shift = event.shift == true, control = event.control == true,
      option = event.option == true, command = event.command == true,
    }))
  end
end

-- Called by the runtime with each event's JSON text.
local function dispatch(text)
  if canvas == nil then return end
  local event = decode(text)
  local name = event.event
  if name == "frame" then
    local time = event.time
    -- After a pause (the app was in the background) time does not jump.
    local dt = last_frame and time - last_frame or 0
    if dt < 0 then dt = 0 elseif dt > 0.25 then dt = 0.25 end
    last_frame = time
    if canvas.on_draw then return canvas.on_draw(timed{dt = dt}) end
  elseif name == "touch" then
    return touch(event)
  elseif name == "key" then
    return key(event)
  elseif name == "resize" then
    native.resize_canvas(event.width, event.height, event.scale)
    if canvas.on_resize then return canvas.on_resize(timed{width = graphics.width(), height = graphics.height()}) end
  end
end

-- Called by the runtime at the end of every execution: transformations and
-- clipping last until then, and the canvas shows what was drawn.
local function idle()
  native.reset()
  native.present()
end

-- }======================================================

name_arguments(methods, "image")

return graphics, dispatch, idle
