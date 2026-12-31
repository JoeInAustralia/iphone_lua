-- Dice table: everyone at the table sees everyone's rolls.
-- Run it on each phone: one hosts the table, the others join it.
-- The host's phone does the rolling, so nobody can make up a six.

local rolls = {}
local list = ui.list({hidden = true})
local nothing = ui.empty({icon = "dice", title = "No Rolls Yet", message = "Tap a die below."})

local function show_roll(roll)
  table.insert(rolls, 1, {
    title = roll.name .. " rolled " .. roll.result,
    detail = "d" .. roll.sides,
    icon = roll.result == roll.sides and "star.fill" or "dice",
  })
  rolls[51] = nil
  list.items = rolls
  list.hidden = false
  nothing.hidden = true
end

local function show_table(title, roll)
  local dice = ui.toolbar({place = "bottom"})
  for _, sides in ipairs{4, 6, 8, 12, 20} do
    dice:add(ui.button({title = "d" .. sides, on_tap = function() roll(sides) end}))
  end
  ui.push(ui.screen({title = title, nothing, list, dice}))
end

local function host()
  local dice_table
  local function roll(name, sides)
    local result = {name = name, sides = sides, result = math.random(sides)}
    show_roll(result)
    dice_table:send(result)
  end
  dice_table = nearby.host({"dice table",
    on_message = function(event)
      if math.type(event.message) == "integer" and event.message >= 2 and event.message <= 100 then
        roll(event.phone.name, event.message)
      end
    end,
  })
  local me = assert(nearby.me()).name
  show_table("Your Table", function(sides) roll(me, sides) end)
end

local function join()
  local dice_table, reason = nearby.join({"dice table",
    on_message = function(event) show_roll(event.message) end,
    on_leave = function()
      ui.alert("The table is closed")
      ui.pop()
    end,
  })
  if not dice_table then return ui.alert({"Could not join", message = reason}) end
  show_table(dice_table.name .. "'s Table", function(sides) dice_table:send(sides) end)
end

ui.show(ui.screen({
  title = "Dice Table",
  ui.button({title = "Host a Table", style = "prominent", size = "large", on_tap = host}),
  ui.button({title = "Join a Table", size = "large", on_tap = join}),
}))
