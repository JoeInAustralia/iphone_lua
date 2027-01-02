-- A tour of charts, drawing, maps, web pages, sharing and choosing.

-- Charts
local days = {"Mon", "Tue", "Wed", "Thu", "Fri"}
local week = ui.chart({style = "bar", labels = days, values = {4, 7, 3, 8, 5}, color = "indigo"})
local charts = ui.screen({
  title = "Charts", icon = "chart.bar.fill",
  ui.label({text = "Steps this week (thousands)", style = "headline"}),
  week,
  ui.button({title = "Another week", on_tap = function()
    local values = {}
    for i = 1, #days do values[i] = math.random(1, 12) end
    week.values = values
  end}),
  ui.label({text = "Temperature", style = "headline"}),
  ui.chart({y_title = "°C", labels = days, series = {
    {title = "Highest", color = "red", values = {24, 27, 31, 22, 20}},
    {title = "Lowest", color = "blue", values = {12, 14, 18, 13, 11}},
  }}),
})

-- Drawing with a finger, in a color of your choice
local ink = "#FF2D55"
local pad = ui.canvas({height = 320, background = "white", corner_radius = 12, on_touch = function(touch)
  touch.widget:draw(function()
    graphics.set_line_cap("round")
    graphics.line({from = {touch.x - touch.dx, touch.y - touch.dy}, to = {touch.x, touch.y}, color = ink, line_width = 8})
  end)
end})
local angle = 0
local drawing = ui.screen({
  title = "Drawing", icon = "scribble",
  pad,
  ui.color_picker({title = "Ink", value = ink, on_change = function(w) ink = w.value end}),
  ui.hstack({
    ui.button({title = "Clear", on_tap = function() pad:draw(function() graphics.clear() end) end}),
    ui.spacer(),
    ui.canvas({width = 60, height = 60, frame_rate = 30, on_draw = function(frame)
      angle = angle + frame.dt * 120
      graphics.clear()
      graphics.translate({30, 30})
      graphics.rotate(angle)
      graphics.rounded_rect({x = -18, y = -18, width = 36, height = 36, corner_radius = 8, color = ink})
    end}),
  }),
})

-- A map that you can add places to, with a line through them
local places = {
  {latitude = -37.8098, longitude = 144.9652, title = "State Library", icon = "book.fill", color = "indigo"},
  {latitude = -37.8183, longitude = 144.9671, title = "Flinders Street", icon = "tram.fill", color = "orange"},
}
local map = ui.screen({
  title = "Map", icon = "map.fill",
  ui.map({markers = places, lines = {{points = places, color = "orange"}}, on_tap = function(event)
    places[#places + 1] = {latitude = event.place.latitude, longitude = event.place.longitude, title = "Place " .. #places + 1}
    event.widget:set({markers = places, lines = {{points = places, color = "orange"}}})
  end}),
})

-- Photos, files, sharing and a web page that answers
local photos = ui.grid({columns = 3, spacing = 4})
local chosen = ui.label({text = "No file chosen", color = "secondary"})
local more = ui.screen({
  title = "More", icon = "ellipsis",
  ui.button({title = "Choose photos", icon = "photo", on_tap = function()
    for _, photo in ipairs(ui.photo_picker({multiple = true}) or {}) do
      photos:add(ui.image({file = photo, height = 110, fit = "fill", on_tap = function()
        ui.share({file = photo})
      end}))
    end
  end}),
  photos,
  ui.button({title = "Choose a file", icon = "folder", on_tap = function()
    chosen.text = ui.file_picker() or "No file chosen"
  end}),
  chosen,
  ui.button({title = "Share", icon = "square.and.arrow.up", on_tap = function()
    ui.share({text = "Made with Lua", url = "https://www.lua.org"})
  end}),
  ui.button({title = "Web page", icon = "globe", on_tap = function()
    ui.push(ui.screen({title = "Pancakes", ui.webview({html = [[
      <h2>Pancakes</h2>
      <ul><li>2 eggs</li><li>1 cup of flour</li><li>1 cup of milk</li></ul>
      <p>Mix, then fry in butter.</p>
      <button onclick="lua.send('Enjoy your pancakes!')">They are ready</button>
    ]], on_message = function(event) ui.alert(event.message) end})}))
  end}),
  ui.qrcode({text = "https://www.lua.org", width = 160}),
})

ui.show(ui.tabs({charts, drawing, map, more}))
