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
-- It returns the library table, the event dispatcher and the idle function.
-- Only the base library may be relied on: scripts can run without the
-- others.

local graphics, methods, native, decode = ...

local type, pairs, error, tostring = type, pairs, error, tostring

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

-- What each option of graphics.show must be.
local options = {
  title = "string",
  background = "colour",
  fullscreen = "boolean",
  frame_rate = "number",
  on_draw = "function",
  on_touch = "function",
  on_key = "function",
  on_resize = "function",
}

-- Checks the options and returns a copy; errors point at the script.
local function checked(given)
  local copy = {}
  if given == nil then return copy end
  if type(given) ~= "table" then
    error("bad argument #1 to 'show' (table expected, got " .. type(given) .. ")", 3)
  end
  for name, value in pairs(given) do
    local expected = options[name]
    if expected == nil then
      error("graphics.show has no option '" .. tostring(name) .. "'", 3)
    end
    if expected == "colour" then
      if native.colour(value) == nil then
        error("graphics.show: background must be a colour name such as 'red' or a hex colour such as '#FF8800'", 3)
      end
    elseif type(value) ~= expected then
      error("graphics.show: " .. name .. " must be a " .. expected .. ", got " .. type(value), 3)
    end
    copy[name] = value
  end
  local rate = copy.frame_rate
  if rate and not (rate >= 1 and rate <= 120) then
    error("graphics.show: frame_rate must be between 1 and 120", 3)
  end
  return copy
end

-- graphics.show{...}: fills the screen with an empty canvas. Shown again,
-- it starts afresh with the new options.
function graphics.show(given)
  local new = checked(given)
  if not native.is_canvas_target() then
    error("graphics.show cannot be called while drawing into an image", 2)
  end
  local background = new.background or "white"
  local size, message = native.request("show", {
    title = new.title or "",
    background = native.colour(background),
    fullscreen = new.fullscreen or false,
    frame_rate = new.frame_rate or 60,
    animated = new.on_draw ~= nil,
  })
  if size == nil then error(message, 2) end
  canvas = new
  touches = {}
  keys = {}
  last_frame = nil
  native.open_canvas(size.width, size.height, size.scale, background)
end

-- graphics.close(): takes the canvas away, which ends the program unless a
-- 'ui' screen is shown.
function graphics.close()
  if canvas == nil then return end
  canvas = nil
  touches = {}
  keys = {}
  native.close_canvas()
  local _, message = native.request("close")
  if message then error(message, 2) end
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

-- graphics.is_key_down(key)
function graphics.is_key_down(key)
  if type(key) ~= "string" then
    error("bad argument #1 to 'is_key_down' (string expected, got " .. type(key) .. ")", 2)
  end
  return keys[key] == true
end

-- }======================================================


-- {======================================================
-- Drawing into images and documents
-- =======================================================

-- image:draw(fn): graphics functions draw into the image while fn runs.
function methods.draw(image, fn)
  if type(fn) ~= "function" then
    error("bad argument #1 to 'draw' (function expected, got " .. type(fn) .. ")", 2)
  end
  local target <close> = native.enter(image)
  if target == nil then error("the image is already being drawn into", 2) end
  fn(image)
  return image
end

-- graphics.save_pdf(path, width, height, draw, pages): draw(page) is
-- called for each page.
function graphics.save_pdf(path, width, height, draw, pages)
  if type(path) ~= "string" then
    error("bad argument #1 to 'save_pdf' (string expected, got " .. type(path) .. ")", 2)
  end
  for i, size in pairs{[2] = width or false, [3] = height or false} do
    if type(size) ~= "number" or not (size > 0 and size <= 14400) then
      error("bad argument #" .. i .. " to 'save_pdf' (a number of points expected)", 2)
    end
  end
  if type(draw) ~= "function" then
    error("bad argument #4 to 'save_pdf' (function expected, got " .. type(draw) .. ")", 2)
  end
  if pages == nil then pages = 1 end
  if type(pages) ~= "number" or pages % 1 ~= 0 or pages < 1 then
    error("bad argument #5 to 'save_pdf' (a number of pages expected)", 2)
  end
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
    return canvas.on_touch({id = id, phase = phase, x = x, y = y, dx = dx, dy = dy,
                            taps = event.taps, time = event.time, radius = event.radius})
  end
end

local function key(event)
  local name = event.key
  local down = event.phase == "began"
  keys[name] = down or nil
  if canvas.on_key then
    return canvas.on_key({
      key = name, phase = event.phase, text = event.text or "",
      shift = event.shift == true, control = event.control == true,
      option = event.option == true, command = event.command == true,
    })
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
    if canvas.on_draw then return canvas.on_draw(dt) end
  elseif name == "touch" then
    return touch(event)
  elseif name == "key" then
    return key(event)
  elseif name == "resize" then
    native.resize_canvas(event.width, event.height, event.scale)
    if canvas.on_resize then return canvas.on_resize(graphics.width(), graphics.height()) end
  end
end

-- Called by the runtime at the end of every execution: transformations and
-- clipping last until then, and the canvas shows what was drawn.
local function idle()
  native.reset()
  native.present()
end

-- }======================================================

return graphics, dispatch, idle
