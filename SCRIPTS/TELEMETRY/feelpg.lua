-- feelpg.lua - Feel page for the RadioMaster MT12 (128x64, EdgeTX 2.12)
-- Part of MT12 PitBox (MIT license)
-- Location on the SD card: /SCRIPTS/TELEMETRY/feelpg.lua
-- Fourth telemetry page of the RACECAR model (PAGE> from the steering page).
--
--   +----------------------------------+
--   | FEEL                       14:32 |  Header
--   | [   STEER    ] [     GAS     ]   |  Feel level 0..15 (OFF = 0),
--   |       5               3          |  fill bar
--   | Steering soft: 75 ms             |  What the selected value does
--   | [=====|        ]  IN             |  Live: real value (top) and
--   | [===  |        ]  OUT            |  smoothed value (bottom)
--   | Turn=select ENT=edit      T3=ST  |  Help line
--   +----------------------------------+
--
-- The filter itself is the mixer script /SCRIPTS/MIXES/feel.lua, this
-- page only shows and sets its levels in GV8 "Fel":
--   flight mode 0 value = steering (also on trim T3),
--   flight mode 1 value = gas
--   (flight mode 1 has its own GV8 value in the model, so the two do
--   not share one value)
-- Level n smooths with a time constant of n * 15 ms (15 = 225 ms).
-- Gas is only smoothed when it rises, lifting stays instant.

local GV = 7
local MAX = 15
local MS_PER_LEVEL = 15
local ITEMS = {
  { label = "STEER", fm = 0, text = "Steering soft", src = "ch14", out = "ch1" },
  { label = "GAS",   fm = 1, text = "Gas up soft",   src = "ch9",  out = "ch2" },
}

local selected = 1
local editing = false

local function getLevel(it)
  local v = model.getGlobalVariable(GV, it.fm) or 0
  if v < 0 or v > MAX then return 0 end      -- > 1024 = linked, not set
  return v
end

local function setLevel(it, v)
  if v < 0 then v = 0 elseif v > MAX then v = MAX end
  model.setGlobalVariable(GV, it.fm, v)
end

local function drawHeader()
  lcd.drawFilledRectangle(0, 0, LCD_W, 9)
  lcd.drawText(2, 1, "FEEL", INVERS)
  local t = getDateTime()
  local sep = (t.sec % 2 == 0) and ":" or " "
  lcd.drawText(LCD_W - 2, 1, string.format("%02d%s%02d", t.hour, sep, t.min), INVERS + RIGHT)
end

local function drawTile(x, y, w, h, it, val, sel)
  local cx = x + math.floor(w / 2)
  lcd.drawRectangle(x, y, w, h)
  lcd.drawFilledRectangle(x, y, w, 8)
  lcd.drawText(cx, y + 1, it.label, SMLSIZE + INVERS + CENTER)
  local flags = MIDSIZE + CENTER
  if sel then
    lcd.drawFilledRectangle(x + 1, y + 8, w - 2, h - 9)
    flags = flags + INVERS
    if editing then flags = flags + BLINK end
  end
  lcd.drawText(cx, y + 10, val == 0 and "OFF" or tostring(val), flags)
  local len = math.floor(val * (w - 4) / MAX + 0.5)
  if len > 0 then
    lcd.drawFilledRectangle(x + 2, y + h - 3, len, 2, sel and ERASE or 0)
  end
end

-- One half of the live bar: value -1024..1024 from the middle
local function half(x, y, w, v)
  local mid = x + math.floor(w / 2)
  local len = math.min(math.floor(math.abs(v) * (w / 2 - 1) / 1024 + 0.5), w / 2 - 1)
  if v > 0 then lcd.drawFilledRectangle(mid, y, len, 3)
  elseif v < 0 then lcd.drawFilledRectangle(mid - len, y, len, 3) end
end

local function drawLive(it)
  local x, y, w = 0, 46, 96
  lcd.drawRectangle(x, y, w, 9)
  half(x, y + 1, w, getValue(it.src) or 0)
  half(x, y + 5, w, getValue(it.out) or 0)
  lcd.drawLine(x + math.floor(w / 2), y - 1, x + math.floor(w / 2), y + 9, SOLID, FORCE)
  lcd.drawText(100, 44, "IN", SMLSIZE)
  lcd.drawText(100, 50, "OUT", SMLSIZE)
end

local function handle(event)
  if event == nil or event == 0 then return end
  local it = ITEMS[selected]
  if event == EVT_VIRTUAL_ENTER then
    editing = not editing
  elseif event == EVT_VIRTUAL_EXIT then
    editing = false
  elseif event == EVT_VIRTUAL_NEXT or event == EVT_VIRTUAL_NEXT_REPT then
    if editing then setLevel(it, getLevel(it) + 1) else selected = selected % #ITEMS + 1 end
  elseif event == EVT_VIRTUAL_PREV or event == EVT_VIRTUAL_PREV_REPT then
    if editing then setLevel(it, getLevel(it) - 1) else selected = (selected - 2) % #ITEMS + 1 end
  end
end

local function run(event)
  handle(event)
  lcd.clear()
  drawHeader()
  local w = math.floor((LCD_W - 1) / 2)
  for i, it in ipairs(ITEMS) do
    drawTile((i - 1) * (w + 1), 11, w, 25, it, getLevel(it), i == selected)
  end
  local it = ITEMS[selected]
  local lv = getLevel(it)
  lcd.drawText(0, 38, it.text .. ": " .. (lv == 0 and "off" or (lv * MS_PER_LEVEL .. " ms")), SMLSIZE)
  drawLive(it)
  lcd.drawText(0, 57, editing and "Turn=value  ENT=ok" or "Turn=select ENT=edit", SMLSIZE)
  if not editing then lcd.drawText(LCD_W - 1, 57, "T3=ST", SMLSIZE + RIGHT) end
  return 0
end

return { run = run }
