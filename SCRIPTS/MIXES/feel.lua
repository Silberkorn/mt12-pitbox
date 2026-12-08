-- feel.lua - Feel: smooth steering and gas response (PT1 low-pass filter)
-- Part of MT12 PitBox (MIT license)
-- Location on the SD card: /SCRIPTS/MIXES/feel.lua
-- Model > Custom scripts, slot 1 (in the RACECAR model already set).
--
-- Similar in idea to the "Feeling" setting of Futaba race radios: the
-- servo follows the wheel/trigger softly instead of instantly. Each run
-- moves the filtered value a part of the way to the real one:
--   y = y + (x - y) * (1 - e^(-dt / tau)),  tau = level * 15 ms
-- Level 0 = off, 15 = softest (tau 225 ms).
--
-- Safety: the script does NOT drive the car. It only returns the
-- difference "filtered - real", and the model ADDS it to CH1 / CH2:
--   * script stopped by an error: EdgeTX disables these mix lines
--   * script frozen (Lua out of memory, a tool running): the output
--     "Alv" stops toggling, after 0.3 s logical switches L7/L8 turn
--     L9 off and the mix lines are off as well
-- In both cases the car drives on, just without the filter.
--
-- Settings: GV8 "Fel". Flight mode 0 value = steering level, flight
-- mode 1 value = gas level (flight mode 1 is never active, it is only
-- used to store the second value; the model gives it its own GV8 value,
-- by default EdgeTX would link it to flight mode 0). Set them on the
-- FEEL page; the steering level also with trim T3.
-- Gas is only smoothed when it rises, lifting stays instant (like the
-- soft launch). Brake is never smoothed.
--
-- Sources: CH14 = steering input (helper channel), CH9 = gas channel.

local GV = 7                 -- GV8
local TAU_PER_LEVEL = 1.5    -- in 10 ms ticks (15 ms per level)
local MAX_LEVEL = 15
local RESET_GAP = 50         -- no run for 0.5 s: start again at the input

local ys, yt                 -- filtered steering / gas
local last = 0
local alive = 1024

local function level(fm)
  local v = model.getGlobalVariable(GV, fm) or 0
  if v < 0 or v > MAX_LEVEL then return 0 end   -- > 1024 = linked, not set
  return v
end

local function step(y, x, lvl, dt)
  return y + (x - y) * (1 - math.exp(-dt / (lvl * TAU_PER_LEVEL)))
end

local function run()
  local now = getTime()
  local dt = now - last
  last = now
  local xs = getValue("ch14") or 0
  local xt = getValue("ch9") or 0
  if not ys or dt > RESET_GAP then ys, yt = xs, xt; dt = 0 end

  local ls, lt = level(0), level(1)
  if ls == 0 then ys = xs elseif dt > 0 then ys = step(ys, xs, ls, dt) end
  if lt == 0 or xt <= yt then yt = xt elseif dt > 0 then yt = step(yt, xt, lt, dt) end

  alive = -alive
  return math.floor(ys - xs + 0.5), math.floor(yt - xt + 0.5), alive
end

return { output = { "dSt", "dTh", "Alv" }, run = run }
