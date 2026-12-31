-- Score board: a page that everyone on the same Wi-Fi can open to see the
-- scores and add points. Scan the code with another phone, or type the
-- address into a browser.

local teams = {{name = "Red", points = 0}, {name = "Blue", points = 0}}
local labels = {}

local function add(i)
  teams[i].points = teams[i].points + 1
  labels[i].text = teams[i].points
  sound.beep()
end

local function page()
  local parts = {}
  for i, team in ipairs(teams) do
    parts[i] = ('<h2>%s: %d</h2><form method="post" action="/add"><button name="team" value="%d">+1</button></form>')
      :format(team.name, team.points, i)
  end
  return '<meta name="viewport" content="width=device-width"><meta http-equiv="refresh" content="5">'
    .. '<style>body{font:20px system-ui;text-align:center}button{font-size:24px;padding:8px 32px}</style>'
    .. "<h1>Score Board</h1>" .. table.concat(parts)
end

local server = assert(webserver.start({port = 8080, on_request = function(request)
  if request.path == "/" then return page() end
  if request.path == "/scores" then return {body = teams} end
  if request.path == "/add" and request.method == "POST" then
    -- Anyone can send anything, so only a team that exists counts.
    local team = math.tointeger(tonumber(request.form and request.form.team))
    if teams[team] then add(team) end
    return {redirect = "/"}
  end
end}))
bonjour.advertise({"Score Board", type = "_http._tcp", port = server.port})

local screen = ui.screen({title = "Score Board"})
for i, team in ipairs(teams) do
  labels[i] = ui.label({text = team.points, style = "title"})
  screen:add(ui.hstack({ui.label({text = team.name, style = "headline"}), ui.spacer(), labels[i],
                       ui.button({title = "+1", on_tap = function() add(i) end})}))
end
screen:add(ui.qrcode({text = server.url}))
screen:add(ui.label({text = server.url}))
ui.show(screen)
