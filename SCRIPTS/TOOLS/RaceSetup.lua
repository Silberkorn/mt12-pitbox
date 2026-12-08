-- TNS|Race Setup|TNE
-- RaceSetup.lua - Setup wizard for the RadioMaster MT12 race car model
-- Part of MT12 PitBox (MIT license)
-- Location on the SD card: /SCRIPTS/TOOLS/RaceSetup.lua (SYS > Tools)
--
-- Only the entry point. The parts are loaded on demand from /SCRIPTS/RACE/
-- to save Lua memory:
--   setup1.lua  New car: name, receiver ID, free slot, copy template.yml
--   elrs.lua    Steps 1-2: ELRS settings, receiver link / ID
--   multi.lua   Steps 1-2 for a 4in1 module: protocol, binding
--   setup2.lua  Steps 3-8: steering, throttle, failsafe, drive aids profile
--
-- GV9 ("Set") of a race car model holds the next setup step (1..8),
-- 0 = setup done. That way the wizard continues where it stopped, e.g.
-- after leaving it to switch Model Match in the ExpressLRS tool.

local DIR = "/SCRIPTS/RACE/"
local SETUP_GV = 8
local TYPE_MULTI = 6   -- model.getModule().Type of a Multi (4in1) module

local part = nil      -- loaded part { init, run }
local menu = nil      -- start menu entries
local sel = 1
local err = nil

local function isRaceModel()
  local d = model.getGlobalVariableDetails and model.getGlobalVariableDetails(SETUP_GV)
  return d ~= nil and d.name == "Set"
end

local function step()
  return model.getGlobalVariable(SETUP_GV, 0) or 0
end

local function load(name)
  part = nil
  collectgarbage()
  local chunk = loadScript(DIR .. name .. ".lua")
  if not chunk then
    err = "Missing " .. DIR .. name .. ".lua"
    return
  end
  part = chunk()
  if part.init then part.init() end
end

-- Load the part for the current step of this model
local function loadStep()
  local s = step()
  if s >= 1 and s <= 2 then
    local m = model.getModule and model.getModule(0)
    load((m and m.Type == TYPE_MULTI) and "multi" or "elrs")
  else
    load("setup2")
  end
end

local function init()
  if isRaceModel() and step() > 0 then
    loadStep()
    return
  end
  menu = { { "New car", "setup1" } }
  if isRaceModel() then
    menu[2] = { "Set up this car", "again" }
  end
end

local function drawMenu()
  lcd.clear()
  lcd.drawText(0, 0, "RACE SETUP", INVERS)
  for i, m in ipairs(menu) do
    lcd.drawText(4, 10 + i * 10, m[1], (i == sel) and INVERS or 0)
  end
  if not isRaceModel() then
    lcd.drawText(0, 42, "This model is not a race", SMLSIZE)
    lcd.drawText(0, 50, "car model, so only New car.", SMLSIZE)
  end
  lcd.drawText(0, 57, "ENTER = select  EXIT = quit", SMLSIZE)
end

local function run(event)
  if err then
    lcd.clear()
    lcd.drawText(0, 0, "RACE SETUP", INVERS)
    lcd.drawText(0, 12, "ERROR:", SMLSIZE)
    lcd.drawText(0, 20, err, SMLSIZE)
    lcd.drawText(0, 57, "EXIT = quit", SMLSIZE)
    return (event == EVT_VIRTUAL_EXIT) and 1 or 0
  end

  if part then
    local r = part.run(event)
    if r == "exit" then return 1 end
    if r == "next" then loadStep() end
    return 0
  end

  -- Start menu
  if event == EVT_VIRTUAL_EXIT then return 1 end
  if event == EVT_VIRTUAL_NEXT then sel = sel % #menu + 1
  elseif event == EVT_VIRTUAL_PREV then sel = (sel - 2) % #menu + 1
  elseif event == EVT_VIRTUAL_ENTER then
    local what = menu[sel][2]
    menu = nil
    if what == "again" then
      model.setGlobalVariable(SETUP_GV, 0, 1)
      loadStep()
    else
      load(what)
    end
    return 0
  end
  drawMenu()
  return 0
end

return { init = init, run = run }
