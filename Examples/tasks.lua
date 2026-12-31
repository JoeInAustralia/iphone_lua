-- Tasks: a small to-do app, to show what the 'ui' library can do.
-- It has tabs, a list with search and swipe to delete, a sheet for adding a
-- task, a page for each task, and keeps everything between runs.

local tasks = storage.get("tasks") or {}
local settings = storage.get("task_settings") or {show_done = true}
local query = ""

local function save()
  storage.set({"tasks", value = tasks})
  storage.set({"task_settings", value = settings})
end

local function due_text(task)
  return task.due and date.format({task.due, format = "%d %b"}) or nil
end

---------------------------------------------------------------------------
-- The screens of the three tabs

local list = ui.list()
local nothing = ui.empty({icon = "checklist"})
local home = ui.screen({title = "Tasks", icon = "checklist", large_title = true,
                       search_placeholder = "Search tasks"})

local progress = ui.progress({value = 0})
local progress_text = ui.label({style = "title2", bold = true})
local next_title = ui.label({style = "headline"})
local next_due = ui.label({colour = "secondary"})
local summary = ui.screen({
  title = "Summary", icon = "chart.bar", large_title = true, spacing = 16,
  ui.card({
    ui.label({text = "Progress", style = "subheadline", colour = "secondary"}),
    progress_text,
    progress,
  }),
  ui.card({
    ui.label({text = "Next up", style = "subheadline", colour = "secondary"}),
    next_title,
    next_due,
  }),
})

-- Rows of the list, and which task each one is.
local shown = {}

local function refresh()
  shown = {}
  local items, open, done = {}, 0, 0
  local next_task
  for pass = 1, 2 do           -- first those to do, then those done
    for _, task in ipairs(tasks) do
      if (pass == 2) == (task.done == true) then
        if task.done then done = done + 1 else open = open + 1 end
        if not task.done and task.due and (not next_task or task.due < next_task.due) then
          next_task = task
        end
        local matches = task.title:lower():find(query:lower(), 1, true)
        if matches and (settings.show_done or not task.done) then
          shown[#shown + 1] = task
          items[#items + 1] = {
            title = task.title,
            subtitle = task.notes ~= "" and task.notes or nil,
            detail = due_text(task),
            icon = task.done and "checkmark.circle.fill" or "circle",
            colour = task.done and "secondary" or "accent",
            section = task.done and "Done" or "To do",
          }
        end
      end
    end
  end

  list.items = items
  list.hidden = #items == 0
  nothing.hidden = #items > 0
  nothing.title = query == "" and "No Tasks" or "No Results"
  nothing.message = query == "" and "Tap + to add one." or "Nothing matches “" .. query .. "”."
  home.badge = open > 0 and open or nil

  local total = open + done
  progress.value = total > 0 and done / total or 0
  progress_text.text = done .. " of " .. total .. " done"
  next_title.text = next_task and next_task.title or "Nothing due"
  next_due.text = next_task and date.format({next_task.due, format = "%A %d %B"}) or "Enjoy the quiet."
end

local function changed()
  save()
  refresh()
end

---------------------------------------------------------------------------
-- Adding and changing tasks

local function add_task()
  local add
  local title = ui.textfield({placeholder = "What needs doing?", on_change = function(w)
    add.enabled = w.value ~= ""
  end})
  local notes = ui.textfield({placeholder = "Notes", lines = 3})
  local due = ui.datepicker({title = "Due"})
  local has_due = ui.switch({title = "Due date", on_change = function(w) due.hidden = not w.value end})
  due.hidden = true
  add = ui.button({title = "Add", style = "prominent", enabled = false, on_tap = function()
    table.insert(tasks, {title = title.value, notes = notes.value, done = false,
                         due = has_due.value and due.value or nil})
    ui.dismiss()
    changed()
  end})
  ui.sheet({ui.screen({
    title = "New Task",
    ui.toolbar({place = "leading", ui.button({title = "Cancel", on_tap = function() ui.dismiss() end})}),
    ui.toolbar({add}),
    ui.form({
      ui.section({title, notes}),
      ui.section({has_due, due}),
    }),
  }), size = "medium"})
end

local function remove(task)
  for i, t in ipairs(tasks) do
    if t == task then table.remove(tasks, i) break end
  end
  changed()
end

local function open_task(task)
  local finish = ui.button({style = "prominent", size = "large", grow = true})
  local function show_state()
    finish.title = task.done and "Mark as Not Done" or "Mark as Done"
    finish.icon = task.done and "arrow.uturn.backward" or "checkmark"
  end
  finish.on_tap = function()
    task.done = not task.done
    show_state()
    changed()
  end
  show_state()
  ui.push(ui.screen({
    title = "Task", spacing = 16,
    ui.toolbar({ui.menu({
      ui.button({title = "Rename", icon = "pencil", on_tap = function()
        local name = ui.prompt({"Rename Task", text = task.title})
        if name and name ~= "" then
          task.title = name
          changed()
          ui.pop()
        end
      end}),
      ui.divider(),
      ui.button({title = "Delete", icon = "trash", style = "destructive", on_tap = function()
        if ui.confirm({"Delete this task?", message = task.title, action = "Delete"}) then
          ui.pop()
          remove(task)
        end
      end}),
    })}),
    ui.label({text = task.title, style = "title", bold = true}),
    ui.label({text = task.due and "Due " .. date.format({task.due, format = "%A %d %B"}) or "No due date",
             colour = "secondary"}),
    ui.card({ui.label({text = task.notes ~= "" and task.notes or "No notes"})}),
    finish,
  }))
end

list.on_select = function(event) open_task(shown[event.index]) end
list.on_delete = function(event) remove(shown[event.index]) end
home.on_search = function(event)
  query = event.text
  refresh()
end
home:add({ui.toolbar({ui.button({title = "Add Task", icon = "plus", on_tap = add_task})}), list, nothing})

---------------------------------------------------------------------------
-- Settings, and the app itself

local preferences = ui.screen({
  title = "Settings", icon = "gearshape", large_title = true,
  ui.form({
    ui.section({title = "List",
      ui.switch({title = "Show finished tasks", value = settings.show_done, on_change = function(w)
        settings.show_done = w.value
        changed()
      end}),
      ui.row({title = "Remove finished tasks", icon = "trash", colour = "red", chevron = false,
        on_tap = function()
          if ui.confirm({"Remove finished tasks?", message = "This cannot be undone.", action = "Remove"}) then
            for i = #tasks, 1, -1 do
              if tasks[i].done then table.remove(tasks, i) end
            end
            changed()
          end
        end}),
    }),
    ui.section({
      ui.row({title = "About", icon = "info.circle", on_tap = function()
        ui.push(ui.screen({title = "About", ui.label({text = "Written in Lua, on an iPhone."})}))
      end}),
    }),
  }),
})

refresh()
ui.show(ui.tabs({tint = "indigo", home, summary, preferences}))
