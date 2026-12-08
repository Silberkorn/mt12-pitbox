-- multi.lua - Race Setup, steps 1-2 for a 4in1 (Multi) module
-- Part of MT12 PitBox (MIT license)
-- Loaded by /SCRIPTS/TOOLS/RaceSetup.lua instead of elrs.lua when the
-- internal module of this model is a Multi module.
--
-- Step 1: protocol of the receivers (MT12 4in1 is a CC2500 module),
--         set live with model.setModule (protocol is 1-based, as in the
--         Multi protocol list).
-- Step 2: binding. Lua cannot start a bind, so the screen tells the
--         driver where the Bind button is and shows the link state.

local SETUP_GV = 8
-- name, Multi protocol, sub protocol
local PROTOS = {
  { "FrSky X2 D16", 64, 0 },
  { "FrSky X D16", 15, 0 },
  { "FrSky X EU LBT", 15, 2 },
  { "FrSky D8", 3, 0 },
  { "Futaba SFHSS", 21, 0 },
  { "Radiolink Surf", 74, 0 },
  { "Corona V1", 37, 0 },
  { "Hitec Optima", 39, 0 },
}
local SHOW = 4             -- list lines on screen

local step = 1
local sel = 1
local note = ""

local function title(t, n)
  lcd.clear()
  lcd.drawText(0, 0, t, INVERS)
  lcd.drawText(LCD_W - 1, 0, n .. "/8", SMLSIZE + RIGHT)
end

local function lines(y, t)
  for i, l in ipairs(t) do lcd.drawText(0, y + (i - 1) * 8, l, SMLSIZE) end
end

local function goStep(n)
  step = n
  model.setGlobalVariable(SETUP_GV, 0, n)
end

local function current()
  local m = model.getModule(0)
  if not m then return end
  for i, p in ipairs(PROTOS) do
    if m.protocol == p[2] and m.subProtocol == p[3] then sel = i return end
  end
end

local function runStep1(event)
  if event == EVT_VIRTUAL_EXIT then return "exit" end
  if event == EVT_VIRTUAL_NEXT then sel = sel % #PROTOS + 1
  elseif event == EVT_VIRTUAL_PREV then sel = (sel - 2) % #PROTOS + 1
  elseif event == EVT_VIRTUAL_ENTER then
    local p = PROTOS[sel]
    model.setModule(0, { protocol = p[2], subProtocol = p[3] })
    local m = model.getModule(0)
    if m and m.protocol == p[2] then
      goStep(2)
    else
      note = "Not set, use MDL>Setup"
    end
    return nil
  end
  title("4IN1 PROTOCOL", 1)
  local first = math.max(1, math.min(sel - 1, #PROTOS - SHOW + 1))
  for i = first, first + SHOW - 1 do
    lcd.drawText(4, 10 + (i - first) * 9, PROTOS[i][1], i == sel and INVERS or 0)
  end
  if note ~= "" then lcd.drawText(0, 48, note, SMLSIZE) end
  lcd.drawText(0, 57, "Turn=choose ENTER=set", SMLSIZE)
  return nil
end

local function runStep2(event)
  if event == EVT_VIRTUAL_EXIT then return "exit" end
  if event == EVT_VIRTUAL_ENTER then
    goStep(3)
    return "next"
  end
  title("BIND RECEIVER", 2)
  lines(9, { "Receiver in bind mode (see", "its manual). EXIT, MDL >", "Setup > Internal RF > Bind.", "Then Race Setup again." })
  if (getRSSI() or 0) > 0 then
    lcd.drawText(0, 44, "LINK OK", INVERS)
  else
    lcd.drawText(0, 44, "NO LINK", INVERS + BLINK)
  end
  lcd.drawText(0, 57, "ENTER = next  EXIT = bind", SMLSIZE)
  return nil
end

local function init()
  step = model.getGlobalVariable(SETUP_GV, 0) or 1
  if step < 1 or step > 2 then step = 1 end
  current()
end

local function run(event)
  if step == 1 then return runStep1(event) end
  return runStep2(event)
end

return { init = init, run = run }
