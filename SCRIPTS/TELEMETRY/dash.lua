-- dash.lua - Driver dashboard for the RadioMaster MT12 (128x64, EdgeTX 2.12)
-- Part of MT12 PitBox (MIT license)
-- Location on the SD card: /SCRIPTS/TELEMETRY/dash.lua
--
-- Layout (inspired by Sanwa M17 / Futaba 10PX / Flysky Noble home screens):
--   +----------------------------------+
--   | RACECAR              7.7V  14:32 |  Header: model name, TX battery, clock
--   | ST [=====|      ]          +38%  |  Channel monitor CH1 (steering)
--   | TH [     |====  ]          +25%  |  Channel monitor CH2 (throttle/brake)
--   | [STR] | [FEEL]| [BRK] | [EXP]    |  Tiles: steering rate, steering feel,
--   |  100  |   5   |   50  |   10     |  brake rate, steering expo; name in a
--   | ===== | ==    | ==    | =        |  black band, large value, fill bar below
--   EXP = expo of the currently active line of input "ST" (switched with SA)
--   | TX 250mW   ARM         > 03:21 |  Footer: TX power, arming, session timer
--   With throttle cut active (L1 on) the TH bar is replaced by
--   "THROTTLE CUT" and the footer shows "DISARM". The timer has a play
--   triangle while it runs and a pause sign while it is stopped.
--   +----------------------------------+

-- Settings: which GVARs (0 = GV1) and which channels are shown, in order.
-- fm = fixed flight mode to read (default: the active one), max = value
-- of a full fill bar (default 100), blink0 = false: 0 is a valid setting.
-- FEEL = steering level of the Feel filter (GV8, flight mode 0, 0..15).
local GVARS = {
  { idx = 0, label = "STR" },
  { idx = 7, label = "FEEL", fm = 0, max = 15, blink0 = false },
  { idx = 2, label = "BRK" },
}
-- out = output index (0 = CH1). Shown is the real channel output after
-- end points and center (getOutputValue), not the mixer value ("ch1"
-- in getValue is before the limits). A reversed channel is turned back
-- for the display, so right/gas stay on the right side.
local CHANNELS = {
  { out = 0, label = "ST" },
  { out = 1, label = "TH" },
}

-- Expo tile: the input with this name is looked up (fallback: input index below)
local EXPO_INPUT_NAME = "ST"
local EXPO_INPUT_FALLBACK = 1  -- 0 = I1, 1 = I2
local EXPO_LABEL = "EXP"
local EXPO_INTERVAL = 20       -- re-evaluate expo every 20 x 10 ms = 0.2 s

-- Session timer: 0 = timer 1 ("GES", total), 1 = timer 2 ("RUN")
local SESSION_TIMER = 1

-- Run time (countdown of the session timer), set on the dashboard:
-- ENTER while the timer is stopped, rotary changes the time, ENTER sets it
-- and resets the timer, EXIT cancels
local RUN_STEP = 15                       -- seconds per rotary step
local RUN_MIN, RUN_MAX = 30, 3600         -- 0:30 .. 60:00
local RUN_DEFAULT = 300                   -- if the timer counts up (start 0)

-- Remaining time is announced at these values (seconds) while the run
-- timer counts down. EdgeTX's own minute call is off in the model, it
-- would announce every minute. The last seconds are counted down by
-- EdgeTX itself (timer countdown: voice).
local ANNOUNCE = { 180, 120, 60 }

-- Throttle cut / arming: logical switch L1 (toggled with SD).
-- L1 on  = CH2 held at 0 by a special function (throttle cut, LED green)
-- L1 off = armed, throttle live (LED red)
local CUT_SWITCH = "ls1"
local CUT_CHANNEL = 2  -- row of the channel monitor covered during cut

-- Race Setup: GV9 > 0 = setup not finished, the header shows a hint
-- instead of the model name (see /SCRIPTS/TOOLS/RaceSetup.lua)
local SETUP_GV = 8

-- Footer: a timer counts as running if its value changed within this time
local RUN_HOLD = 150  -- 150 x 10 ms = 1.5 s

-- Values determined once in init()
local modelName = "?"
local expoInput = EXPO_INPUT_FALLBACK
local battWarn = 0
local cutId, txVoltId, tpwrId
local revert = {}            -- per channel: output reversed? (cached)
local revertTime = -1000

-- Timer run detection
local lastTimerValue = nil
local lastTimerChange = -1000
local editRun = nil          -- run time in seconds while editing, else nil
local announceLast = nil     -- run timer value at the last background call

-- Expo cache
local expoValue = nil
local expoTime = -1000

-- Translate a source name into its numeric id once (getValue with an id
-- is faster). Returns nil if the source is unknown (e.g. sensor not
-- discovered yet).
local function resolve(name)
  local f = getFieldInfo(name)
  return f and f.id or nil
end

-- Value of a source: by id if known, otherwise by name
local function value(id, name)
  return getValue(id or name) or 0
end

local function isCut()
  return value(cutId, CUT_SWITCH) > 0
end

-- Find the input index by name (input names in EdgeTX: "inputName")
local function findExpoInput()
  for i = 0, 31 do
    local n = model.getInputsCount(i)
    if n and n > 0 then
      local line = model.getInput(i, 0)
      if line and line.inputName == EXPO_INPUT_NAME then return i end
    end
  end
  return EXPO_INPUT_FALLBACK
end

-- Is bit fm set in a flight mode mask? (set = line disabled in that mode)
local function fmDisabled(mask, fm)
  return math.floor((mask or 0) / (2 ^ fm)) % 2 == 1
end

-- Pick the active line the same way the EdgeTX mixer does (applyExpos):
-- the first line that is enabled in the current flight mode, whose switch
-- is on and whose side matches the sign of the source.
-- Returns expo in %, 0 without a curve, nil for another curve type or a GVAR expo
local CURVE_EXPO = 1
local function steerExpo()
  local fm = getFlightMode()
  local n = model.getInputsCount(expoInput) or 0
  for l = 0, n - 1 do
    local line = model.getInput(expoInput, l)
    if line and not fmDisabled(line.flightModes, fm) then
      local sw = line.switch or 0
      if sw == 0 or (getSwitchValue and getSwitchValue(sw)) then
        -- Side: bit 1 = negative half, bit 2 = positive half
        local side = line.side or 3
        local src = line.source or 0
        local v = getValue(math.abs(src)) or 0
        if src < 0 then v = -v end
        local ok = (v < 0 and side % 2 == 1) or (v >= 0 and side >= 2)
        if ok then
          local cv = line.curveValue or 0
          -- The mixer only applies a curve when its value is not 0
          if cv == 0 then return 0 end
          -- Values outside -100..100 come from a GVAR/source
          if line.curveType == CURVE_EXPO and cv >= -100 and cv <= 100 then
            return cv
          end
          return nil
        end
      end
    end
  end
  return nil
end

-- Seconds as mm:ss or h:mm:ss, negative once a countdown has expired
local function fmtTime(s)
  local sign = ""
  if s < 0 then sign = "-"; s = -s end
  s = math.floor(s)
  local h = math.floor(s / 3600)
  local m = math.floor((s % 3600) / 60)
  local sec = s % 60
  if h > 0 then
    return string.format("%s%d:%02d:%02d", sign, h, m, sec)
  end
  return string.format("%s%02d:%02d", sign, m, sec)
end

-- Voltage as "7.4V", "--" when there is no value
local function fmtVolt(v)
  if not v or v <= 0 then return "--" end
  return string.format("%.1fV", v)
end

local function init()
  local info = model.getInfo()
  if info and info.name and info.name ~= "" then
    modelName = info.name
  end
  expoInput = findExpoInput()
  battWarn = getGeneralSettings().battWarn or 0
  cutId = resolve(CUT_SWITCH)
  txVoltId = resolve("tx-voltage")
  tpwrId = resolve("TPWR")
end

-- Channel output in -1024..1024 as the driver sees it
local function outValue(ch)
  local now = getTime()
  if now - revertTime > 100 then     -- re-read the revert flags once a second
    revertTime = now
    for _, c in ipairs(CHANNELS) do
      local o = model.getOutput(c.out)
      revert[c.out] = o and o.revert == 1
    end
  end
  local v = getOutputValue(ch.out) or 0
  if revert[ch.out] then v = -v end
  return v
end

-- Convert -1024..1024 to whole percent (symmetric rounding)
local function toPct(v)
  local p = v * 100 / 1024
  if p >= 0 then return math.floor(p + 0.5) end
  return -math.floor(-p + 0.5)
end

-- Bar with centre line, filled from the centre to the left/right.
-- Both halves are computed separately so each reaches its border.
local function drawBar(x, y, w, h, v)
  lcd.drawRectangle(x, y, w, h)
  local mid = x + math.floor(w / 2)
  local halfL = mid - x - 1          -- pixels between left border and centre
  local halfR = x + w - 2 - mid      -- pixels between centre and right border
  if v > 0 then
    local len = math.min(math.floor(v * halfR / 1024 + 0.5), halfR)
    if len > 0 then lcd.drawFilledRectangle(mid + 1, y + 1, len, h - 2) end
  elseif v < 0 then
    local len = math.min(math.floor(-v * halfL / 1024 + 0.5), halfL)
    if len > 0 then lcd.drawFilledRectangle(mid - len, y + 1, len, h - 2) end
  end
  lcd.drawLine(mid, y - 1, mid, y + h, SOLID, FORCE)
end

local function drawHeader()
  lcd.drawFilledRectangle(0, 0, LCD_W, 9)
  if (model.getGlobalVariable(SETUP_GV, 0) or 0) > 0 then
    lcd.drawText(2, 1, "SETUP>TOOLS", INVERS + BLINK)
  else
    lcd.drawText(2, 1, modelName, INVERS)
  end
  local t = getDateTime()
  local sep = (t.sec % 2 == 0) and ":" or " "
  lcd.drawText(LCD_W - 2, 1, string.format("%02d%s%02d", t.hour, sep, t.min), INVERS + RIGHT)
  -- TX battery left of the clock, blinks below the radio's battery warning
  local tx = value(txVoltId, "tx-voltage")
  local flags = INVERS + RIGHT
  if tx > 0 and tx < battWarn then flags = flags + BLINK end
  lcd.drawText(LCD_W - 36, 1, fmtVolt(tx), flags)
end

local function drawChannels(cut)
  for i, ch in ipairs(CHANNELS) do
    local y = 11 + (i - 1) * 9
    local v = outValue(ch)
    lcd.drawText(0, y, ch.label, SMLSIZE)
    if cut and i == CUT_CHANNEL then
      -- Throttle locked: replace the bar with an inverted box.
      -- Inverted small text covers rows y .. y+7, hence 8 px high.
      lcd.drawFilledRectangle(12, y, 86, 8)
      lcd.drawText(12 + 43, y + 1, "THROTTLE CUT", SMLSIZE + INVERS + CENTER)
    else
      drawBar(12, y, 86, 7, v)
    end
    local p = toPct(v)
    local txt = (p > 0 and "+" or "") .. p .. "%"
    lcd.drawText(LCD_W - 1, y, txt, SMLSIZE + RIGHT)
  end
end

-- One tile: name in a black band, large centred value, fill bar.
-- val = nil shows "--". With 4 tiles (31 px) there is no room for a % sign.
-- Values longer than 4 characters (e.g. -1024) do not fit in MIDSIZE and
-- are drawn small.
local function drawTile(x, y, w, h, label, val, blink, max)
  max = max or 100
  local cx = x + math.floor(w / 2)
  lcd.drawRectangle(x, y, w, h)
  lcd.drawFilledRectangle(x, y, w, 8)
  lcd.drawText(cx, y + 1, label, SMLSIZE + INVERS + CENTER)
  local txt = val and tostring(val) or "--"
  local flags, ty = MIDSIZE, y + 10
  if #txt > 4 then flags, ty = SMLSIZE, y + 13 end
  if blink then flags = flags + BLINK end
  lcd.drawText(cx, ty, txt, flags + CENTER)
  -- Fill bar 0..max
  local len = math.floor(math.min(math.abs(val or 0), max) * (w - 4) / max + 0.5)
  if len > 0 then
    lcd.drawFilledRectangle(x + 2, y + h - 3, len, 2)
  end
end

-- Tiles: 3 GVARs + steering expo
local function drawGvars()
  local fm = getFlightMode()
  local n = #GVARS + 1
  local y, h = 29, 25
  local w = math.floor((LCD_W - (n - 1)) / n)
  for i, g in ipairs(GVARS) do
    local val = model.getGlobalVariable(g.idx, g.fm or fm) or 0
    -- A max-limited value outside its range is a linked/unset GVAR: show 0
    if g.max and (val < 0 or val > g.max) then val = 0 end
    -- 0 % blinks: steering/brake would be dead
    drawTile((i - 1) * (w + 1), y, w, h, g.label, val,
      g.blink0 ~= false and val == 0, g.max)
  end
  -- Re-evaluate expo only every EXPO_INTERVAL (saves CPU time)
  local now = getTime()
  if now - expoTime >= EXPO_INTERVAL then
    expoValue = steerExpo()
    expoTime = now
  end
  -- Expo never blinks: 0 % is a deliberate setting
  drawTile(#GVARS * (w + 1), y, w, h, EXPO_LABEL, expoValue, false)
end

-- Play triangle (running) or pause sign (stopped), 3 px wide, 5 px high
local function drawTimerIcon(x, y, running)
  if running then
    lcd.drawLine(x, y, x, y + 4, SOLID, FORCE)
    lcd.drawLine(x + 1, y + 1, x + 1, y + 3, SOLID, FORCE)
    lcd.drawPoint(x + 2, y + 2)
  else
    lcd.drawLine(x, y, x, y + 4, SOLID, FORCE)
    lcd.drawLine(x + 2, y, x + 2, y + 4, SOLID, FORCE)
  end
end

local function drawFooter(cut)
  local txt = "TX --"
  if getRSSI() > 0 then
    -- The TPWR sensor only exists once telemetry has been discovered
    if not tpwrId then tpwrId = resolve("TPWR") end
    -- A 4in1 (Multi) module has no TPWR sensor: keep "TX --"
    local pwr = tpwrId and (getValue(tpwrId) or 0)
    if not pwr then
      -- no sensor
    elseif pwr >= 1000 then
      txt = string.format("TX %.1fW", pwr / 1000)
    else
      txt = string.format("TX %dmW", math.floor(pwr))
    end
  end
  lcd.drawText(0, 57, txt, SMLSIZE)
  -- Arming state in the middle: DISARM plain, ARM inverted as a warning
  if cut then
    lcd.drawText(59, 57, "DISARM", SMLSIZE + CENTER)
  else
    lcd.drawFilledRectangle(49, 56, 19, 8)
    lcd.drawText(59, 57, "ARM", SMLSIZE + INVERS + CENTER)
  end
  local tm = model.getTimer(SESSION_TIMER)
  if editRun then
    -- Editing the run time: inverted and blinking
    lcd.drawText(LCD_W - 1, 56, fmtTime(editRun), RIGHT + INVERS + BLINK)
    lcd.drawText(lcd.getLastLeftPos() - 2, 57, "RUN", SMLSIZE + RIGHT)
  elseif tm then
    lcd.drawText(LCD_W - 1, 56, fmtTime(tm.value), RIGHT)
    -- Is the timer running? Its value changed within the last RUN_HOLD
    local now = getTime()
    if tm.value ~= lastTimerValue then
      if lastTimerValue ~= nil then lastTimerChange = now end
      lastTimerValue = tm.value
    end
    -- Place the symbol right next to the actual time
    local x = lcd.getLastLeftPos() - 6
    drawTimerIcon(x, 57, now - lastTimerChange < RUN_HOLD)
  end
end

local function timerRunning()
  return getTime() - lastTimerChange < RUN_HOLD
end

local function handle(event)
  if event == nil or event == 0 then return end
  if editRun then
    if event == EVT_VIRTUAL_NEXT then
      editRun = math.min(RUN_MAX, editRun + RUN_STEP)
    elseif event == EVT_VIRTUAL_PREV then
      editRun = math.max(RUN_MIN, editRun - RUN_STEP)
    elseif event == EVT_VIRTUAL_ENTER then
      model.setTimer(SESSION_TIMER, { start = editRun })
      model.resetTimer(SESSION_TIMER)     -- back to the full run time
      lastTimerValue = nil
      editRun = nil
    elseif event == EVT_VIRTUAL_EXIT then
      editRun = nil
    end
  elseif event == EVT_VIRTUAL_ENTER and not timerRunning() then
    local tm = model.getTimer(SESSION_TIMER)
    editRun = (tm and tm.start and tm.start > 0) and tm.start or RUN_DEFAULT
  end
end

-- Runs all the time, also while another page is shown
local function background()
  local tm = model.getTimer(SESSION_TIMER)
  if not tm or not tm.start or tm.start <= 0 then announceLast = nil return end
  local v = tm.value
  if announceLast and v < announceLast then        -- counting down
    for _, a in ipairs(ANNOUNCE) do
      if announceLast > a and v <= a then playDuration(a) end
    end
  end
  announceLast = v
end

local function run(event)
  handle(event)
  local cut = isCut()
  lcd.clear()
  drawHeader()
  drawChannels(cut)
  drawGvars()
  drawFooter(cut)
  return 0
end

return { init = init, run = run, background = background }
