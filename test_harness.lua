-- Copyright (C) 2026 PrincessSiren
--
-- This program is free software: you can redistribute it and/or modify it
-- under the terms of the GNU General Public License as published by the Free
-- Software Foundation, either version 3 of the License, or (at your option)
-- any later version.
--
-- This program is distributed in the hope that it will be useful, but WITHOUT
-- ANY WARRANTY; without even the implied warranty of MERCHANTABILITY or
-- FITNESS FOR A PARTICULAR PURPOSE. See the GNU General Public License for
-- more details. You should have received a copy of the GNU General Public
-- License along with this program. If not, see <https://www.gnu.org/licenses/>.

-- Drives AchaeaTalismans.lua under plain luajit against a stubbed Mudlet.
--
--   luajit test_harness.lua
--
-- The listings below are the game's own output, as captured, fed through the
-- package one line at a time the way its trigger would. The pager lines are
-- left in where the game paged, because surviving them is part of the job.

local HERE = (arg and arg[0] or ""):match("^(.*)[/\\]") or "."

local ECHOED, SENT, TRIGGERS, TIMERS, HANDLERS = {}, {}, {}, {}, {}
local WINDOWS, LINKS = {}, {}
local STORED, SAVED = nil, nil
local SAVE_FAILS, RAISE_ON_LOAD = false, false
local CLOCK = 1000

function cecho(a, b)
  if b == nil then ECHOED[#ECHOED + 1] = a else WINDOWS[a] = (WINDOWS[a] or "") .. b end
end
function echo(text) ECHOED[#ECHOED + 1] = text end
function cechoLink(...)
  local args = { ... }
  local win, text, code
  if type(args[4]) == "string" then win, text, code = args[1], args[2], args[3]
  else text, code = args[1], args[2] end
  LINKS[#LINKS + 1] = { win = win, text = text, code = code }
  if win then WINDOWS[win] = (WINDOWS[win] or "") .. text
  else ECHOED[#ECHOED + 1] = text end
end
function send(cmd) SENT[#SENT + 1] = cmd end
local OPENED, HIDDEN = 0, 0
local DOCKED_TO = nil
function openUserWindow(name, _, _, area)
  OPENED = OPENED + 1; WINDOWS[name] = WINDOWS[name] or ""
  if area ~= nil then DOCKED_TO = area end
end
function setUserWindowTitle() end
local SCROLLBAR, BAR_CHANGES = {}, 0
function enableScrollBar(name) SCROLLBAR[name] = true; BAR_CHANGES = BAR_CHANGES + 1 end
function disableScrollBar(name) SCROLLBAR[name] = false; BAR_CHANGES = BAR_CHANGES + 1 end
local ROWS = nil
function getRowCount(name)
  if ROWS == nil then error("getRowCount: bad argument #1 type (window name \"" .. tostring(name) .. "\" not found)") end
  return ROWS
end
function clearWindow(name) WINDOWS[name] = "" end
function hideWindow() HIDDEN = HIDDEN + 1 end
local COLUMNS, WRAP = nil, nil
function getColumnCount(name)
  if COLUMNS == nil then error("getColumnCount: bad argument #1 type (window name \"" .. tostring(name) .. "\" not found)") end
  return COLUMNS
end
-- calcFontSize(win, true) is 5.1's cell width; 5.0 raises for the flag.
CELL, CALC_RAISES_ON_FLAG = nil, false
function calcFontSize(win, average)
  if CELL == nil then return nil end
  if average and CALC_RAISES_ON_FLAG then error("calcFontSize: bad argument #1 type (font size as number expected, got string!)") end
  return CELL, 16
end
function setWindowWrap(name, n) if name == AchaeaTalismans.WINDOW then WRAP = n end end
function getMudletHomeDir() return "/profile" end
function getEpoch() return CLOCK end
io.exists = function() return STORED ~= nil or RAISE_ON_LOAD end
table.load = function(_, into)
  if RAISE_ON_LOAD then error("unexpected symbol") end
  for key, value in pairs(STORED) do into[key] = value end
end
-- Mudlet's table.save returns nil and a message when it cannot open the
-- file; it does not raise. The stub does the same.
-- A deep copy, as the file would be: a table shared with M.data would show
-- a change that was never saved.
local function deepCopy(v)
  if type(v) ~= "table" then return v end
  local out = {}
  for key, value in pairs(v) do out[key] = deepCopy(value) end
  return out
end
table.save = function(_, t)
  if SAVE_FAILS then return nil, "Permission denied" end
  SAVED = deepCopy(t)
end
os.rename = function() return true end
local seq = 0
function tempRegexTrigger(re, fn) seq = seq + 1; TRIGGERS[seq] = { re = re, fn = fn }; return seq end
function killTrigger(id) TRIGGERS[id] = nil end
function tempTimer(delay, fn)
  assert(type(delay) == "number" and delay >= 0 and delay < 86400)
  seq = seq + 1; TIMERS[seq] = fn; return seq
end
function killTimer(id) TIMERS[id] = nil end
function registerAnonymousEventHandler(event, fn) seq = seq + 1; HANDLERS[seq] = { event = event, fn = fn }; return seq end
function killAnonymousEventHandler(id) HANDLERS[id] = nil end

local function count(t) local n = 0; for _ in pairs(t) do n = n + 1 end; return n end
local function raise(event, ...)
  for _, h in pairs(HANDLERS) do if h.event == event then h.fn(event, ...) end end
end
local function fireTimers()
  local due = TIMERS
  TIMERS = {}
  for _, fn in pairs(due) do fn() end
end

-- The main window's last line, as getLines reports it; nil for unknown.
local LAST_LINE = nil
function getLineCount() return 41 end
function getLines(from, to)
  assert(from == 41 and to == 42, "the last line alone")
  return { LAST_LINE }
end

-- deleteLine takes the line the trigger fired on off the screen.
local DELETED = false
function deleteLine() DELETED = true end
-- Mudlet knows a prompt by the game's GA. Here, by the prompt's own shape.
function isPrompt() return line ~= nil and line:find("^H:%d+|") ~= nil end

-- What the live trigger does with a line: its pattern is "^", so every line.
-- Returns the lines left on the screen. As in Mudlet 5.1, what a trigger
-- echoes goes into its line, so a line deleted takes its echoes with it.
local function game(text)
  local shown = {}
  for l in (text .. "\n"):gmatch("(.-)\n") do
    DELETED = false
    local echoedBefore = #ECHOED
    for _, t in pairs(TRIGGERS) do
      assert(t.re == "^", "the one trigger matches every line")
      line = l
      t.fn()
    end
    if DELETED then
      for i = #ECHOED, echoedBefore + 1, -1 do ECHOED[i] = nil end
    else
      shown[#shown + 1] = l
    end
  end
  return shown
end

local passed = 0
local function check(cond, what)
  if not cond then error("FAIL: " .. what, 2) end
  passed = passed + 1
end

local function load() assert(loadfile(HERE .. "/AchaeaTalismans.lua"))() end

-- ------------------------------------------------------------- the listings

-- A prompt in the game's shape, with made-up vitals: the package never reads it.
local PROMPT = "H:1000|100% M:1000|100% E:4000|100% W:4000|100% "

-- TALISMAN PIECES in the game's layout, column for column, with the pager in
-- each of the three places it was seen to break (prompt then `more`; `more`
-- typed twice; straight after a heading). The rows are a made-up collection,
-- not anyone's: the layout is what is under test, and every case the parser
-- meets is kept: all three sources, a count above 1, a name cut by its
-- column, a keyword unlike its talisman's, a level-4 piece for a level-3 slot.
local PIECES = table.concat({
  PROMPT .. "talisman pieces",
  "Num   Name                              Level Set        Keyword                  ",
  "----------------------------------------------------------------------------------",
  "      blackdragonpieces",
  "B 1   a Black Dragon's heart            1     Dragon     blackdragonheart",
  "B 2   a Black Dragon's scale            2     Dragon     blackdragonscale",
  "B 1   Black Dragon leather              1     Dragon     blackdragonleather",
  "      golddragonpieces",
  "B 3   a Gold Dragon's eye               1     Dragon     golddragoneye",
  "      silverdragonpieces",
  "B 2   a Silver Dragon's claw            1     Dragon     silverdragonclaw",
  "[Type MORE if you wish to continue reading. (30% shown)]",
  PROMPT,
  PROMPT .. "more",
  "[File continued via MORE]",
  "B 1   a Silver Dragon's claw            2     Dragon     silverdragonclaw",
  "B 1   a Silver Dragon's claw            3     Dragon     silverdragonclaw",
  "B 1   a Silver Dragon's scale           4     Dragon     silverdragonscale",
  "B 1   a Silver Dragon bone              3     Dragon     silverdragonbone",
  "      greendragonpieces",
  "B 1   a Green Dragon's tooth            1     Dragon     greendragontooth",
  "      reddragonpieces",
  "B 1   a Red Dragon's claw               2     Dragon     reddragonclaw",
  "B 1   a Red Dragon's claw               3     Dragon     reddragonclaw",
  "B 1   a Red Dragon's claw               5     Dragon     reddragonclaw",
  "[Type MORE if you wish to continue reading. (60% shown)]",
  PROMPT .. "more",
  "more",
  "[File continued via MORE]",
  "      cloverboxpieces",
  "Q 1   the sides from a cargo crate of c 1     Seafaring  cloverboxsides",
  "      icossemirrorpieces",
  "F 1   A golden mirror frame             2     forays     goldmirrorframe",
  "F 1   A cursed piece of glass           1     forays     mirrorcurse",
  "      ogrebrothpieces",
  "[Type MORE if you wish to continue reading. (85% shown)]",
  PROMPT,
  "[File continued via MORE]",
  "F 2   Some special ogre spices          1     forays     brothspice",
  "      sanityskeinpieces",
  "B 1   The thread for a skein of sanity  1     underworld sanityskeinthread",
  "----------------------------------------------------------------------------------",
  PROMPT,
}, "\n")

-- PIECES <talisman>'s own layout, for the same made-up silver rows.
local TPIECES_SILVER = table.concat({
  PROMPT .. "talisman pieces silverdragon",
  "    Num Name                             Level Set       Keyword                  ",
  "----------------------------------------------------------------------------------",
  "  B (2) a Silver Dragon's claw           1     dragon    silverdragonclaw",
  "  B (1) a Silver Dragon's claw           2     dragon    silverdragonclaw",
  "  B (1) a Silver Dragon's claw           3     dragon    silverdragonclaw",
  "  B (1) a Silver Dragon's scale          4     dragon    silverdragonscale",
  "  B (1) a Silver Dragon bone             3     dragon    silverdragonbone",
  "----------------------------------------------------------------------------------",
  PROMPT,
}, "\n")

local SETS_ROWS = {
  "Dragon                                        0/6       dragon",
  "Azatlan                                       0/7       azatlan",
  "Wonders                                       0/6       wonders",
  "Miscellaneous                                 0/4       misc",
  "Historical                                    0/12      historical",
  "Conclave                                      0/12      conclave",
  "Marks                                         0/19      marks",
  "Seafaring                                     0/15      seafaring",
  "death                                         0/8       death",
  "blackwave                                     0/13      blackwave",
  "races                                         0/16      races",
  "forays                                        0/6       forays",
  "cities                                        0/6       cities",
  "monks                                         0/8       monks",
  "elemental                                     1/12      elemental",
  "yggdrasil                                     0/11      yggdrasil",
  "contenders                                    0/8       contenders",
  "underworld                                    0/8       underworld",
  "renegades                                     0/8       renegades",
  "invasion                                      0/8       invasion",
  "war                                           0/6       war",
  "planes                                        0/10      planes",
  "eldergods                                     0/9       eldergods",
  "moderngods                                    0/9       moderngods",
  "logosmas                                      0/8       logosmas",
  "memory                                        0/7       memory",
  "wanderer                                      0/9       wanderer",
  "scholars                                      0/9       scholars",
  "empires                                       0/12      empires",
}
local SETS_HEAD = "Name                                          Status    Keyword             "
local RULE79 = "-------------------------------------------------------------------------------"

local function setsTable(breakAfter, percent)
  local out = { SETS_HEAD, RULE79 }
  for i, row in ipairs(SETS_ROWS) do
    out[#out + 1] = row
    if i == breakAfter then
      out[#out + 1] = "[Type MORE if you wish to continue reading. (" .. percent .. "% shown)]"
      out[#out + 1] = PROMPT .. "more"
      out[#out + 1] = "[File continued via MORE]"
    end
  end
  out[#out + 1] = RULE79
  return table.concat(out, "\n")
end

local SETS = PROMPT .. "talisman sets\n" .. setsTable(18, 63) .. "\n" .. PROMPT

local LIST = table.concat({
  PROMPT .. "talisman list",
  "Name                                          Set       Keyword             ",
  RULE79,
  "a miniature Air Elemental                     elemental airelemental",
  RULE79,
  "",
  "Name                                          Set       Keyword             ",
  RULE79,
  "a miniature Air Elemental                     elemental airelemental",
  RULE79,
  "",
  setsTable(8, 48),
  "",
  "You have no incomplete talismans to show.",
  PROMPT,
}, "\n")

-- LIST with no completed talisman carried, captured 2026-11-17: a line in
-- place of the first table, and a blank line, then the done talismans as
-- before. The capture stops at its page break; the rest is LIST's own.
local LIST_NONE_CARRIED = table.concat({
  PROMPT .. "talisman list",
  "There were no talismans found in your inventory.",
  "",
  "Name                                          Set       Keyword             ",
  RULE79,
  "a miniature Air Elemental                     elemental airelemental",
  RULE79,
  "",
  setsTable(11, 49),
  "",
  "You have no incomplete talismans to show.",
  PROMPT,
}, "\n")

-- The table LIST ends on in place of that last line, captured 2026-12-11: its
-- middle column is headed Pieces, where the talisman tables have Set. The
-- rows are made up.
local INCOMPLETE = table.concat({
  "Name                                          Pieces    Keyword             ",
  RULE79,
  "a miniature Earth Elemental                   1/4       earthelemental",
  "a miniature Water Elemental                   3/4       waterelemental",
  RULE79,
}, "\n")
local LIST_INCOMPLETE, swapped = LIST:gsub("You have no incomplete talismans to show%.", function() return INCOMPLETE end)
assert(swapped == 1, "LIST has the line the table takes the place of")

local SET_DRAGON = table.concat({
  PROMPT .. "talisman set dragon",
  "Name: Dragon",
  "Partial name: dragon",
  "Description: A set of Talismans that, when collected, grant the owner increased mastery over Dragonform.",
  "Talismans:",
  "a Black Dragon Talisman (blackdragon)",
  "a Gold Dragon Talisman (golddragon)",
  "a Blue Dragon Talisman (bluedragon)",
  "a Silver Dragon Talisman (silverdragon)",
  "a Green Dragon Talisman (greendragon)",
  "a Red Dragon Talisman (reddragon)",
  PROMPT,
}, "\n")

local INFO_RED = table.concat({
  PROMPT .. "talisman info reddragon",
  "Name: a Red Dragon Talisman",
  "Keyword: reddragon",
  "Brief: The power to change into a Red Dragon",
  "Pieces:",
  "(1) a Red Dragon's claw (reddragonclaw), level 7",
  "(1) a Red Dragon's heart (reddragonheart), level 7",
  "(1) a Red Dragon's tooth (reddragontooth), level 7",
  "(1) a Red Dragon's scale (reddragonscale), level 7",
  "(1) Red Dragon leather (reddragonleather), level 7",
  "(1) a Red Dragon bone (reddragonbone), level 7",
  "(1) a Red Dragon's eye (reddragoneye), level 7",
  "(1) a Red Dragon's belly (reddragonbelly), level 3",
  "Set: Dragon",
  PROMPT,
}, "\n")

-- 2026-10-15: a Brief and a piece that both wrap at 80 columns.
local INFO_HARNESS = table.concat({
  PROMPT .. "talisman info harness",
  "Name: a stratospheric harness",
  "Keyword: harness",
  "Brief: SHAKE <harness> when in an associated region and of sound body in order",
  "  to capture the far flung windstreams, these immense forces will allow you to",
  "  travel to nearby isles. Western windstream encompasses Tuar, Tapoa, and",
  "  Ageiro. Eastern windstream encompasses Zanzibaar, Clockwork, Colchis, and",
  "  Umbrin. Northern windstream encompasses Karbaz, Suliel, and Ilyrean. Note",
  "  that you must be on one of these islands to reach the windstreams.",
  "Pieces:",
  "(1) The straps for a stratospheric harness (airharnessstraps), level 1",
  "(1) The glyphs for a stratospheric harness (airharnessglyphs), level 1",
  "(1) The enchantment for a stratospheric harness (airharnessenchantment), level",
  "  1",
  "(1) The buckles for a stratospheric harness (airharnessbuckles), level 1",
  "Set: elemental",
  PROMPT,
}, "\n")

-- SET logosmas and INFO snowball (2026-12-15). This set's names end in a full
-- stop, and the snowball's INFO goes on past Set: with a Description: line.
local SET_LOGOSMAS = table.concat({
  PROMPT .. "talisman set logosmas",
  "Name: logosmas",
  "Partial name: logosmas",
  "Description: A set of talismans related to the festive season!",
  "Talismans:",
  "A reuseable snowball. (snowball)",
  "A steaming kettle of halfnog. (halfnog)",
  "A popcorn garland. (popcorngarland)",
  "Some sticky taffy. (taffy)",
  "A snowglobe of the Iron Alehouse. (snowglobe)",
  "A red and gold scarf. (logosmasscarf)",
  "A bulging sack of snowflakes. (snowsack)",
  "A garnished Logosmas gift tag. (gifttag)",
  PROMPT,
}, "\n")

local SNOWBALL_BRIEF = "This snowball will return to you when thrown no matter how many times you hurl it at your happless friends or foes."
local INFO_SNOWBALL = table.concat({
  PROMPT .. "talisman info snowball",
  "Name: A reuseable snowball.",
  "Keyword: snowball",
  "Brief: " .. SNOWBALL_BRIEF,
  "Pieces:",
  "(1) the snow for a reuseable snowball (snowballsnow), level 1",
  "(1) the reforming spell for a reuseable snowball (snowballreform), level 1",
  "(1) the returning spell for a reuseable snowball (snowballreturn), level 1",
  "(1) the binding for a reuseable snowball (snowballbinding), level 1",
  "Set: logosmas",
  "Description: " .. SNOWBALL_BRIEF,
  PROMPT,
}, "\n")

-- ------------------------------------------------------------ a fresh start

load()
local M = AchaeaTalismans
check(count(TRIGGERS) == 1, "one trigger")
check(OPENED >= 1 and WINDOWS[M.WINDOW] ~= nil, "a fresh install opens its window")
check(WINDOWS[M.WINDOW]:find("No pieces read yet", 1, true), "an empty window says what to do")
check(SCROLLBAR[M.WINDOW] == true, "a window whose lines cannot be counted has its scroll bar")
check(count(TIMERS) >= 1, "and is measured again once the bar has taken its width")
check(#SENT == 0, "installing sends nothing")

-- A recompile replaces the trigger rather than adding a second.
load()
M = AchaeaTalismans
check(count(TRIGGERS) == 1, "still one trigger after a recompile")

-- ---------------------------------------------------------------- PIECES

game(PIECES)
local held = M.data.held
check(#held == 18, "18 rows read across three page breaks, got " .. #held)
check(#SENT == 0, "reading pieces the player typed sends nothing, MORE included")
check(held[1].kw == "blackdragonheart" and held[1].group == "blackdragon" and held[1].source == "B",
      "the first row, under its heading")
check(held[4].kw == "golddragoneye" and held[4].count == 3, "the count is the second field")
local bySide
for _, r in ipairs(held) do if r.kw == "cloverboxsides" then bySide = r end end
check(bySide.name == "the sides from a cargo crate of c" and bySide.source == "Q",
      "a name cut by the column is kept as printed")
local mirror
for _, r in ipairs(held) do if r.kw == "mirrorcurse" then mirror = r end end
check(mirror.group == "icossemirror", "a piece keyword unlike its talisman's keeps its heading")
check(held[#held].set == "underworld" and held[#held].group == "sanityskein", "the last row")
check(M.data.heldAt > 0, "when it was read")
check(SAVED and #SAVED.held == 18, "what was read is saved")

check(M.units(1) == 1 and M.units(3) == 4 and M.units(7) == 64, "a level is a doubling")
check(M.heldUnits("silverdragonclaw") == 2 + 2 + 4, "every level of a keyword counts")
check(M.heldUnits("reddragonclaw") == 2 + 4 + 16, "2, 3 and 5 are 22 level-1 pieces")
check(#M.heldTalismans() == 9, "nine talismans held, got " .. #M.heldTalismans())

-- Before INFO, a talisman shows only what is held.
check(M.progress("reddragon") == nil, "no progress without INFO")
-- The pieces held are folded to one line until asked for.
check(M.data.piecesOpen == false and not WINDOWS[M.WINDOW]:find("needs not read", 1, true),
      "the pieces held are folded by default")
check(WINDOWS[M.WINDOW]:find("▸ <white>Pieces you hold", 1, true) and WINDOWS[M.WINDOW]:find(" of 9 talismans", 1, true),
      "to a line that says how many")
local fold = false
for _, l in ipairs(LINKS) do
  if l.win == M.WINDOW and l.code == "AchaeaTalismans.togglePieces()" then fold = true end
end
check(fold, "which is a link")
check(M.togglePieces() == true and SAVED.piecesOpen == true, "a click lists them, and it is kept")
check(WINDOWS[M.WINDOW]:find("▾ <white>Pieces you hold", 1, true), "the arrow turns")
check(WINDOWS[M.WINDOW]:find("needs not read", 1, true), "the window says what is missing")

-- ------------------------------------------------------------------ INFO

game(INFO_RED)
local red = M.data.talismans.reddragon
check(red and red.name == "a Red Dragon Talisman" and red.set == "Dragon", "INFO read")
check(#red.pieces == 8 and red.pieces[8].kw == "reddragonbelly" and red.pieces[8].level == 3,
      "eight pieces, the belly at level 3")
check(red.brief == "The power to change into a Red Dragon", "the brief")
local p = M.progress("reddragon")
check(p.need == 7 * 64 + 4 and p.have == 22 and p.ready == 0, "22 of 452")
check(p.slots[1].label == "claw" and p.slots[1].have == 22 and p.slots[1].need == 64, "the claw slot")
check(M.status("reddragon") == "started", "started")

game(INFO_HARNESS)
local harness = M.data.talismans.harness
check(harness and #harness.pieces == 4, "a wrapped piece is joined to its line")
check(harness.pieces[3].kw == "airharnessenchantment" and harness.pieces[3].level == 1, "the wrapped one")
check(harness.brief:find("^SHAKE <harness>") and harness.brief:find("reach the windstreams%.$"),
      "a wrapped brief is joined")
check(harness.set == "elemental", "its set")
check(M.status("harness") == "none", "no harness piece held")

-- An INFO cut short before its Set: line, here by a tell, is not the
-- talisman, and does not replace what INFO read before.
local cut = {}
for l in INFO_RED:gmatch("[^\n]+") do
  if l == "Set: Dragon" then break end
  cut[#cut + 1] = l
  if l:find("reddragontooth", 1, true) then cut[#cut + 1] = 'Someone tells you, "Hello."' end
end
local cutShown = game(table.concat(cut, "\n"))
red = M.data.talismans.reddragon
check(#red.pieces == 8 and red.set == "Dragon", "an INFO cut short does not replace a full one")
check(#cutShown == #cut and table.concat(cutShown, "\n"):find("tells you", 1, true),
      "a typed INFO is shown whole, the line that cut it included")
check(M.state.cap == nil, "nothing is left being read")

-- A piece held above the level asked for fills the slot: split it down.
M.data.talismans.test = { name = "t", pieces = { { kw = "silverdragonscale", level = 3, count = 1 } } }
check(M.progress("test").ready == 1 and M.progress("test").have == 4, "a level-4 piece covers a level-3 slot, counted at 4")
M.data.talismans.test = nil

-- ------------------------------------------------------------------- SETS

game(SETS)
check(#M.data.setOrder == 29, "29 sets, got " .. #M.data.setOrder)
check(M.data.sets.elemental.done == 1 and M.data.sets.elemental.total == 12, "elemental 1/12")
check(M.data.sets.misc.name == "Miscellaneous", "a name unlike its keyword")
check(M.setKey("Miscellaneous") == "misc" and M.setKey("Dragon") == "dragon", "a set by its name")

game(SET_DRAGON)
local dragon = M.data.sets.dragon
check(#dragon.talismans == 6 and dragon.talismans[6].kw == "reddragon", "six talismans")
check(dragon.total == 6, "SET keeps what SETS said")
check(dragon.description:find("mastery over Dragonform%.$"), "an unwrapped description")
check(M.data.setOrder[1] == "dragon" and #M.data.setOrder == 29, "a known set is not added twice")

-- ------------------------------------------------------------------- LIST

M.data.sets.elemental.done = 0
-- A tell arriving mid-table is three words and more, and is not a row.
game((LIST:gsub("(elemental airelemental\n)", '%1Somebody tells you, "hello there friend"\n', 1)))
check(M.data.completed.airelemental and M.data.completed.airelemental.name == "a miniature Air Elemental",
      "the air elemental is done")
check(count(M.data.completed) == 1, "and nothing else, the tell included")
check(M.data.sets.elemental.done == 1, "the sets table inside LIST is read too")
check(M.status("airelemental") == "done", "done")
-- The incomplete talismans after the sets table are neither done nor sets,
-- and a typed LIST shows them.
local setsBefore = #M.data.setOrder
local typedIncomplete = game(LIST_INCOMPLETE)
check(#typedIncomplete == select(2, LIST_INCOMPLETE:gsub("\n", "")) + 1, "a typed LIST is shown, its incomplete table included")
check(M.state.cap == nil, "the incomplete table is read to its end")
check(count(M.data.completed) == 1, "an incomplete talisman is not done")
check(#M.data.setOrder == setsBefore and not M.data.sets.earthelemental, "nor a set")
-- A talisman table after the sets table, or one on its own, is not taken as
-- done: nothing says what it lists.
game(LIST:gsub("\nYou have no incomplete talismans to show%.",
  "\nName                                          Set       Keyword             \n" .. RULE79 ..
  "\nthe tears of the Sea                          elemental seatears\n" .. RULE79))
check(not M.data.completed.seatears, "a talisman table after the sets is not done")
game(SETS)
check(not M.data.completed.seatears, "nor once a later SETS arrives")
-- With no completed talisman carried, LIST opens with a line in place of a
-- table. Typed, it is read as before, and every line of it is shown.
M.data.completed.airelemental = nil
SENT = {}
local typedNone = game(LIST_NONE_CARRIED)
check(M.status("airelemental") == "done", "the done talisman is read after LIST's empty-inventory line")
check(#typedNone == select(2, LIST_NONE_CARRIED:gsub("\n", "")) + 1, "a typed LIST is shown, every line")
check(typedNone[2] == "There were no talismans found in your inventory." and typedNone[3] == "",
      "its empty-inventory line and the blank after it included")
check(#SENT == 0, "and its MORE is left to the player")

-- -------------------------------------------------- PIECES for one talisman

-- Pretend the silver claws were combined since: fewer rows, read in place.
local before = #M.data.held
game((TPIECES_SILVER:gsub("  B %(1%) a Silver Dragon's claw           3     dragon    silverdragonclaw\n", "")))
check(#M.data.held == before - 1, "one talisman's rows replace only its own")
check(M.heldUnits("silverdragonclaw") == 4, "the claws now sum to 4")
check(M.data.held[5].kw == "silverdragonclaw" and M.data.held[5].group == "silverdragon",
      "the new rows sit where the old ones were, with their talisman")
check(M.heldUnits("reddragonclaw") == 22, "other talismans untouched")
game(TPIECES_SILVER)
check(#M.data.held == before and M.heldUnits("silverdragonclaw") == 8, "and back")

-- --------------------------------------------------------------- the window

M.setFocus("")
local w = WINDOWS[M.WINDOW]
check(w:find("a Red Dragon Talisman", 1, true) and w:find("0/8 ready, 4%", 1, true), "the red dragon's line")
-- Each talisman is folded to its name until clicked.
check(not w:find("22/64", 1, true) and w:find("▸ <yellow>◐ <white>a Red Dragon Talisman", 1, true), "folded to its name")
check(w:find("(blackdragon)  <dim_grey>needs not read", 1, true), "what is missing shows folded, too")
check(w:find("9 talismans  <cyan>[open all] <cyan>[fold all]\n", 1, true), "open all and fold all sit on the heading")
local toggle, all = false, false
for _, l in ipairs(LINKS) do
  if l.win == M.WINDOW and l.code == 'AchaeaTalismans.toggleTalisman("reddragon")' then toggle = true end
  if l.win == M.WINDOW and l.code == "AchaeaTalismans.openAll(true)" then all = true end
end
check(toggle and all, "its name is a link that opens it, and there is one for all of them")
check(M.toggleTalisman("reddragon") == true and SAVED.openTalismans.reddragon == true, "a click opens one, and it is kept")
w = WINDOWS[M.WINDOW]
check(w:find("▾ <yellow>◐ <white>a Red Dragon Talisman", 1, true) and w:find("22/64", 1, true), "the claw's count")
check(not w:find("heart <dim_grey>1 at L1", 1, true), "the others stay folded")
check(M.toggleTalisman("reddragon") == false and SAVED.openTalismans.reddragon == nil, "a second click folds it")
M.openAll(true)
w = WINDOWS[M.WINDOW]
check(w:find("22/64", 1, true) and w:find("heart <dim_grey>1 at L1", 1, true), "open all opens every one")
check(SAVED.openTalismans.reddragon and SAVED.openTalismans.blackdragon, "and it is kept")

-- In a set, open all and fold all act on that set's talismans and no others.
M.openAll(false)
M.data.openTalismans.ogrebroth = true          -- held, but not a dragon
M.setFocus("dragon")
M.openAll(true)
local dragons = M.listed()
check(#dragons == 6, "the dragon set lists six")
for _, tkw in ipairs(dragons) do check(M.data.openTalismans[tkw], "open all opened " .. tkw) end
check(M.data.openTalismans.cloverbox == nil, "and nothing outside the set")
M.openAll(false)
for _, tkw in ipairs(dragons) do check(M.data.openTalismans[tkw] == nil, "fold all folded " .. tkw) end
check(M.data.openTalismans.ogrebroth == true and SAVED.openTalismans.ogrebroth == true, "and left the rest alone")
M.data.openTalismans.ogrebroth = nil
M.setFocus("")
M.openAll(true)

check(w:find("Miscellaneous", 1, true), "the sets are listed")
check(not w:find("stratospheric", 1, true), "a talisman with nothing held is not in the all view")
M.setFocus("Dragon")
w = WINDOWS[M.WINDOW]
check(M.data.focus == "dragon" and w:find("0/6 done", 1, true), "one set")
check(w:find("(golddragon)", 1, true) and w:find("needs not read", 1, true), "its talismans, read or not")
check(not w:find("Sets", 1, true) and not w:find("Miscellaneous", 1, true), "and nothing else: no sets list under them")
local back = false
for _, l in ipairs(LINKS) do
  if l.win == M.WINDOW and l.text:find("[back to sets]", 1, true) and l.code == "AchaeaTalismans.setFocus('')" then back = true end
end
check(back, "a link goes back to the sets")
local foundLink = false
for _, l in ipairs(LINKS) do
  if l.win == M.WINDOW and l.code == 'AchaeaTalismans.setFocus("misc")' then foundLink = true end
end
check(foundLink, "a set's name is a link to it")
M.setFocus("")
check(WINDOWS[M.WINDOW]:find("Miscellaneous", 1, true) and not WINDOWS[M.WINDOW]:find("[back to sets]", 1, true),
      "back, the sets are listed again")
-- Given an area, openUserWindow re-docks a window that exists, so a click on
-- a set name would pull a floated window back into the right dock.
check(DOCKED_TO == nil, "the window is never told where to dock")

-- The layout: as many columns as fit the window, none of them past its edge.
local function shown(width)
  local t = {}
  for _, p in ipairs(M.render(width)) do t[#t + 1] = type(p) == "table" and p[1] or p end
  return table.concat(t)
end
local function lines(text)
  local out = {}
  for l in (text .. "\n"):gmatch("(.-)\n") do out[#out + 1] = l end
  return out
end
-- The most open talismans (▾, past the pieces heading's own) on one line.
local function across(text)
  local most = 0
  for _, l in ipairs(lines(text)) do
    if not l:find("Pieces you hold", 1, true) then
      local _, n = l:gsub("▾ ", "")
      most = math.max(most, n)
    end
  end
  return most
end
local function sideBySide(text, a, b)
  for _, l in ipairs(lines(text)) do
    if l:find(a, 1, true) and l:find(b, 1, true) then return true end
  end
  return false
end
-- The heading's count, in the singular, and a talisman with every piece.
do
  local real = M.data
  M.data = {
    sets = {}, setOrder = {}, heldAt = 1, completed = {}, focus = "", shown = true,
    piecesOpen = false, openTalismans = {},
    talismans = { box = { name = "a box", set = "misc", pieces = { { kw = "boxlid", level = 1, count = 1 } } } },
    held = { { kw = "boxlid", count = 1, level = 1, group = "box" } },
  }
  check(shown(80):find("Pieces you hold  <dim_grey>1 piece of 1 talisman, 1 with every piece\n", 1, true),
        "one piece of one talisman, which has every piece: " .. shown(80):sub(1, 200))
  M.data.held[1].count, M.data.held[1].level = 1, 1
  M.data.talismans.box.pieces[1].level = 2
  check(shown(80):find("1 talisman\n", 1, true), "and one without")
  M.data = real
end
check(M.textWidth("<green>██<dim_grey>░░ <reset>2/4") == 8, "a bar's width is its columns, not its bytes")
for _, focus in ipairs({ "", "dragon" }) do
  M.data.focus = focus
  for _, width in ipairs({ 60, 120, 200 }) do
    local widest = 0
    for _, l in ipairs(lines(shown(width))) do widest = math.max(widest, M.textWidth(l)) end
    check(widest <= width, "nothing drawn at " .. width .. " columns is wider, got " .. widest .. " in " .. focus)
  end
end
check(shown(120):find("[back to sets] <cyan>[open all]", 1, true), "a set's heading spaces its links")
M.data.focus = ""
check(across(shown(60)) == 1, "a narrow window has one column of talismans")
check(sideBySide(shown(60), "Dragon ", "yggdrasil"), "and two of sets")
check(across(shown(200)) >= 3, "a wide one has several of talismans, got " .. across(shown(200)))
check(not shown(200):find("\n\n\n", 1, true) and not shown(60):find("\n\n\n", 1, true),
      "an open talisman's blank line is never two, nor at a column's foot")
check(#lines(shown(200)) < #lines(shown(60)), "and is shorter")

-- The sets: two columns, whatever the width, and a set's marks wrap within
-- its column under the first of them. Marks, with 19 talismans, is the
-- longest set in the game.
do
  local real = M.data.sets.marks.talismans
  local nineteen = {}
  for i = 1, 19 do nineteen[i] = { name = "mark " .. i, kw = "mark" .. i } end
  local others = {}
  for kw, set in pairs(M.data.sets) do others[kw] = set.talismans; set.talismans = nil end
  M.data.sets.marks.talismans = nineteen
  local function setLines(width)
    local text = shown(width)
    return lines(text:sub((text:find("Sets", 1, true))))
  end
  local function plain(l) return (l:gsub("<[%w_,:]+>", "")) end
  -- Two sets on one line: two counts, as "0/19".
  local function twoAcross(ls)
    for _, l in ipairs(ls) do
      if select(2, plain(l):gsub("%d+/%d+", "")) >= 2 then return true end
    end
    return false
  end
  for _, width in ipairs({ 51, 67, 80, 120, 200 }) do
    local ls = setLines(width)
    local widest, marksAt, wrapped = 0, nil, nil
    for i, l in ipairs(ls) do
      widest = math.max(widest, M.textWidth(l))
      if plain(l):find("^Marks ") then marksAt = i end
    end
    check(widest <= width, "the sets fit " .. width .. " columns, got " .. widest)
    check(marksAt, "Marks is listed at " .. width)
    check(twoAcross(ls), "two columns of sets at " .. width)
    -- Marks is the only set with marks here, so every circle is its own.
    local lead = #"Miscellaneous" + 1 + 5 + 1
    local colW = math.floor((width - M.GAP) / 2)
    local perLine = colW - lead
    local function circles(l) return select(2, plain(l):gsub("○", "")) end
    check(circles(ls[marksAt]) == math.min(19, perLine),
          ("Marks shows %d marks on its first line at %d, got %d"):format(math.min(19, perLine), width, circles(ls[marksAt])))
    local total, i = 0, marksAt
    while ls[i] and circles(ls[i]) > 0 do
      total = total + circles(ls[i])
      if i > marksAt then
        check(plain(ls[i]):find(string.rep(" ", lead) .. "○", 1, true), "the rest wrap under the first mark at " .. width)
      end
      i = i + 1
    end
    check(total == 19, "all 19 marks shown at " .. width .. ", got " .. total)
  end
  -- The live window: 67 columns, two of sets, 12 marks a line.
  local ls = setLines(67)
  local twoLines = 0
  for i, l in ipairs(ls) do if plain(l):find("^Marks ") then twoLines = i end end
  check(select(2, plain(ls[twoLines]):gsub("○", "")) >= 12, "at 67 Marks' first line holds 12")
  -- Too narrow for two columns with marks: one column, of the full width.
  local narrow = setLines(40)
  check(not twoAcross(narrow), "one column of sets at 40")
  for _, l in ipairs(narrow) do check(M.textWidth(l) <= 40, "and it fits") end
  for kw, set in pairs(M.data.sets) do set.talismans = others[kw] end
  M.data.sets.marks.talismans = real
end
check(not shown(80):find(" \n"), "no line ends in padding")
check(shown(1):find("22/64", 1, true), "a window narrower than anything is one column")
check(#M.layout({}, 80, 1) == 0, "nothing to lay out is no columns")

-- Exact layouts, so a gap, a padding or a fit off by one shows. A at two
-- lines, B and C at one; with sep 1 they stack A | B | C at height 2 (4 + 6
-- + 2 wide, plus two gaps of 3: 18), or A | B, C at height 3 (4 + 6 + 3: 13).
local function L(s) return { s, w = M.textWidth(s) } end
local ABC = { { L("aaaa"), L("aa") }, { L("bbbbbb") }, { L("cc") } }
local function laid(width, sep)
  local out = {}
  M.emit(out, M.layout(ABC, width, sep))
  return (table.concat(out):gsub("<[%w_,:]+>", ""))
end
check(laid(18, 1) == "aaaa   bbbbbb   cc\naa\n", "a layout exactly as wide as the window fits: " .. laid(18, 1))
check(laid(17, 1) == "aaaa   bbbbbb\naa\n       cc\n", "one column less, and C goes under B: " .. laid(17, 1))
check(laid(17, 0) == "aaaa   bbbbbb\naa     cc\n", "with no sep, C sits right under B: " .. laid(17, 0))
check(laid(9, 1) == "aaaa\naa\n\nbbbbbb\n\ncc\n", "a window narrower than two columns is one: " .. laid(9, 1))
check(#M.layout({ { L(string.rep("x", 50)) }, { L("y") } }, 20, 0) == 1, "a block wider than the window is one column")
do
  -- A block's own `after` puts blank lines under it, between it and the next
  -- block in its column only.
  local out = {}
  M.emit(out, M.layout({ { L("aaaa"), L("aa"), after = 1 }, { L("bbbbbb") }, { L("cc") } }, 9, 0))
  local got = (table.concat(out):gsub("<[%w_,:]+>", ""))
  check(got == "aaaa\naa\n\nbbbbbb\ncc\n", "an open block's blank line, and none after the others: " .. got)
end

-- The README's example rows, as drawn: labels padded to the longest in the
-- talisman (leather, of the eight), a 10-cell bar, 22 of 64 filling three.
local plain = shown(80):gsub("<[%w_,:]+>", "")
check(plain:find("\n    claw    L7 ███░░░░░░░ 22/64", 1, true) and plain:find("\n    heart   L7 ░░░░░░░░░░ 0/64", 1, true),
      "the README's rows are what is drawn")
local readme = assert(io.open(HERE .. "/README.md")):read("*a")
check(readme:find("    claw    L7 ███░░░░░░░ 22/64", 1, true), "and the README shows them")

-- The window is measured, given a wrap to match, and laid out again when it
-- is resized to a different width, once the drag has settled.
COLUMNS = 61
M.redraw()
check(WRAP == 60 and across(WINDOWS[M.WINDOW]) == 1,
      "the window is drawn to its measured width, one column off")
fireTimers()   -- the measure after the scroll bar, still pending from the open
check(WRAP == 60, "at the same width, nothing changes")
COLUMNS = 201
raise("sysUserWindowResizeEvent", 1600, 400, "SomeOtherWindow")
fireTimers()
check(WRAP == 60, "another window's resize is not ours")
raise("sysUserWindowResizeEvent", 1500, 400, M.WINDOW)
raise("sysUserWindowResizeEvent", 1600, 400, M.WINDOW)
check(count(TIMERS) == 1, "a drag is waited out with one timer")
fireTimers()
check(WRAP == 200 and across(WINDOWS[M.WINDOW]) >= 3, "and laid out again")
local drawn = #LINKS
raise("sysUserWindowResizeEvent", 1600, 401, M.WINDOW)
fireTimers()
check(#LINKS == drawn, "a resize to the same width is not redrawn")
-- With the cell width known, the width is what fits for certain. As seen
-- live: getColumnCount said 72 of a window that showed 68 or 69 columns of
-- 8-pixel cells, from a fractional average near 7.6.
CELL = 8
COLUMNS = 72
check(M.width(M.WINDOW) == 67, "72 counted at an 8-pixel cell is 67 for certain, got " .. M.width(M.WINDOW))
-- Every average that rounds to 8 and every window that rounds to 72 of it:
-- the width given always fits in the cells drawn.
for avg = 7.5, 8.49, 0.01 do
  for px = (72 - 0.5) * avg, (72 + 0.49) * avg, 1 do
    if math.floor(px / avg + 0.5) == 72 then
      check(M.width(M.WINDOW) <= math.floor(px / 8), ("fits at average %.2f, %d px"):format(avg, px))
    end
  end
end
CALC_RAISES_ON_FLAG = true   -- 5.0: calcFontSize(win, true) raises
CELL = 9                     -- and calcFontSize(win) is a "W", not the cell
check(M.width(M.WINDOW) == 71, "before 5.1, no cell width: one column off, not the W")
CALC_RAISES_ON_FLAG, CELL = false, nil
check(M.width(M.WINDOW) == 71, "with no cell width, one column off, as before")
M.diag()
check(table.concat(ECHOED):find("getColumnCount 72", 1, true), "diag shows what Mudlet counted")
COLUMNS = nil
M.redraw()
check(WRAP == M.DEFAULT_WIDTH, "a window that cannot be measured gets the default")

-- Every link's code must compile, since Mudlet runs it as a string.
for _, l in ipairs(LINKS) do
  check(loadstring(l.code), "link code compiles: " .. l.code)
end

M.show(false)
check(HIDDEN >= 1 and M.data.shown == false, "hide")
local n = #LINKS
game(INFO_RED)
check(#LINKS == n, "a hidden window is not drawn")
M.show(true)

-- ------------------------------------------------------- what is left alone

-- A help scroll's underlined heading is not a table's rule.
game(PROMPT .. "help talismans\nPieces\n------\nEach Talisman is composed of two or more Pieces")
check(M.state.cap == nil, "nothing is being read")
-- A MORE outside any listing sends nothing, scan or not.
SENT = {}
game("[Type MORE if you wish to continue reading. (19% shown)]")
check(#SENT == 0, "a stranger's MORE is not answered")
-- A paged table abandoned for another listing is dropped, not committed.
local heldNow = #M.data.held
game("Num   Name                              Level Set        Keyword\n" ..
     "----------------------------------------------------------------------------------\n" ..
     "      reddragonpieces\n" ..
     "B 1   a Red Dragon's claw               1     Dragon     reddragonclaw\n" ..
     "[Type MORE if you wish to continue reading. (28% shown)]\n" .. PROMPT)
check(M.state.cap and M.state.cap.paused, "paged")
game(INFO_RED)
check(#M.data.held == heldNow, "the unfinished table did not replace what was held")
check(M.state.cap == nil, "and the INFO was read in its place")
-- A paged table left too long is let go at the next MORE it hears.
game("Num   Name                              Level Set        Keyword\n" ..
     "----------------------------------------------------------------------------------\n" ..
     "[Type MORE if you wish to continue reading. (28% shown)]")
CLOCK = CLOCK + M.PAUSE_MAX + 1
game("[File continued via MORE]\n----------------------------------------------------------------------------------")
check(M.state.cap == nil and #M.data.held == heldNow, "a stale page is not finished by someone else's")

-- --------------------------------------------------------------------- scan

SENT = {}
M.data.talismans = {
  reddragon = M.data.talismans.reddragon,
  silverdragon = { name = "a Silver Dragon Talisman", pieces = { { count = 1, kw = "silverdragonclaw", level = 7 } } },
}
M.scan()
check(SENT[1] == "talisman list" and #SENT == 1, "a scan starts with LIST")
game(LIST)
check(SENT[2] == "more", "a scan answers the pager for its own listing")
check(SENT[3] == "talisman pieces", "then PIECES, once LIST's sets table is read")
game(PIECES)
check(SENT[4] == "more" and SENT[5] == "more" and SENT[6] == "more", "three pages")
check(SENT[7] == "talisman set dragon", "then SET for every set LIST listed, in its order")
local queued = { set = 0, info = 0 }
local lastSet, firstInfo = 0, nil
for i, step in ipairs(M.state.scan.queue) do
  queued[step.kind] = queued[step.kind] + 1
  if step.kind == "set" then lastSet = i elseif not firstInfo then firstInfo = i end
end
check(queued.set == #M.data.setOrder - 1 and #M.data.setOrder == 29, "all 29 sets, one sent and 28 to go")
check(firstInfo and lastSet < firstInfo, "and every SET before the INFO steps")
check(M.state.scan.queue[firstInfo].cmd == "talisman info blackdragon", "INFO for the first talisman held and not read")
local asks = {}
for _, step in ipairs(M.state.scan.queue) do asks[step.cmd] = true end
check(asks["talisman info silverdragon"], "INFO again for one saved with no set, as 0.4.3 could cut it")
check(not asks["talisman info reddragon"], "and not for one read whole")
game(SET_DRAGON)
check(SENT[8] == "talisman set azatlan", "a SET read, the next is sent")
check(#M.data.sets.dragon.talismans == 6, "and the set's talismans are kept, for its marks")
check(M.data.focus == "", "a full scan's SET does not turn the window to that set")
-- A SET in the game's shape for a set SETS listed, one made-up talisman.
local function setReply(kw)
  local name = M.data.sets[kw].name
  return table.concat({
    "Name: " .. name, "Partial name: " .. kw,
    "Description: A set made up for the test.", "Talismans:",
    "a " .. name .. " Talisman (" .. kw .. "one)", PROMPT,
  }, "\n")
end
-- A SET typed for another set while the scan waits on Azatlan is not its
-- answer, and is shown but for its Name: line.
local waiting = #SENT
local typedSet = setReply("war")
local shownSet = game(typedSet)
check(#SENT == waiting and M.state.scan.step.cmd == "talisman set azatlan",
      "a SET for another set does not answer the scan's")
check(#shownSet == select(2, typedSet:gsub("\n", "")) and shownSet[1] == "Partial name: war",
      "and is shown, but for its Name: line")
-- Every set answered in turn, each hidden, and the scan goes through all.
local answered = 0
while M.state.scan.step.kind == "set" do
  local kw = M.state.scan.step.cmd:match("^talisman set (%S+)$")
  local left = game(setReply(kw))
  check(#left == 0, "SET " .. kw .. " in a full scan leaves nothing on the screen, got " .. table.concat(left, " / "))
  answered = answered + 1
end
check(answered == 28, "all 28 sets after Dragon answered, got " .. answered)
check(M.data.sets.empires.talismans[1].kw == "empiresone", "and kept")
check(SENT[#SENT] == "talisman info blackdragon", "the INFO steps come after the sets")
local sentNow = #SENT
game(INFO_RED)   -- not the one asked for: the scan keeps waiting
check(#SENT == sentNow, "an answer to something else does not move the scan on")
fireTimers()
check(SENT[#SENT] == "talisman info golddragon", "a step not answered in time is skipped")
sentNow = #SENT
ECHOED = {}
check(M.stopScan() and M.state.scan.stopped, "stop: the step already sent is still waited on")
check(table.concat(ECHOED, "\n"):find("Scan stopped", 1, true), "and the stop is said")
fireTimers()   -- INFO golddragon is never answered
check(#SENT == sentNow and M.state.scan == nil, "a stopped scan sends nothing more, and lets go when that answer never comes")
check(not table.concat(ECHOED, "\n"):find("Scan completed", 1, true), "with no summary")

-- Stopped while a full scan waits on a SET, as in game on 2026-11-18: that
-- SET was already sent, so it is answered after the stop. It is the scan's
-- answer, and is taken off the screen like the others, prompt and all.
M.scan()
game(LIST)
game(PIECES)
check(SENT[#SENT] == "talisman set dragon", "a second scan reaches its first SET")
sentNow = #SENT
ECHOED = {}
M.stopScan()
local afterStop = game(setReply("dragon"))
check(#afterStop == 0, "the SET in flight at a stop is still hidden, got " .. table.concat(afterStop, " / "))
check(#SENT == sentNow and M.state.scan == nil, "and the scan ends there, sending nothing")
check(not table.concat(ECHOED, "\n"):find("Scan completed", 1, true), "with no summary")
afterStop = game(setReply("dragon"))
check(#afterStop == select(2, setReply("dragon"):gsub("\n", "")) + 1, "the same SET typed after that is shown in full")

-- While a stopped scan waits, a SET for another set is not its answer.
M.scan()
game(LIST)
game(PIECES)
M.stopScan()
afterStop = game(setReply("war"))
check(#afterStop == select(2, setReply("war"):gsub("\n", "")) and afterStop[1] == "Partial name: war",
      "a SET for another set after a stop is shown, but for its Name: line")
check(M.state.scan and M.state.scan.stopped, "and the stopped scan still waits for its own")
ECHOED = {}
check(M.stopScan() and M.state.scan == nil, "a second stop ends the wait")
check(not table.concat(ECHOED, "\n"):find("Scan stopped", 1, true), "without saying so twice")
check(table.concat(ECHOED, "\n"):find("Stopped waiting", 1, true), "but saying it stopped waiting")
afterStop = game(setReply("dragon"))
check(#afterStop == select(2, setReply("dragon"):gsub("\n", "")) + 1, "and the answer it waited for is then shown")

-- `tals stop` with nothing to stop says so, and stops nothing.
ECHOED = {}
check(M.stopScan() == false and M.state.scan == nil, "a stop with no scan stops nothing")
check(table.concat(ECHOED, "\n"):find("No scan running", 1, true), "and says there is none")

-- A scan that ends on a step given up on lets go of a table it had begun:
-- the game stopped mid-PIECES, say. Lines shaped like that table's rows,
-- arriving later, are not hidden as if they were the rest of it.
M.scan("dragon")
game(SET_DRAGON)
check(M.state.scan.step.kind == "pieces", "a set scan waits on PIECES")
M.stopScan(true)   -- so PIECES is its last step
local piecesLines = lines((PIECES:gsub("^[^\n]*\n", "")))
local cutOff = game(table.concat(piecesLines, "\n", 1, 4))
check(#cutOff == 0, "PIECES begun after the stop is hidden")
check(M.state.cap and M.state.cap.hide, "and left half read")
fireTimers()   -- the rest never comes
check(M.state.scan == nil, "the scan gives up on it and ends")
local rowLike = game(piecesLines[5])
check(#rowLike == 1, "a line shaped like its rows is then shown, got " .. table.concat(rowLike, " / "))
M.state.cap = nil   -- as the next listing's header would
M.data.focus = ""   -- the set scan turned the window to Dragon

-- A new scan waits for a stopped one's last answer: that answer, LIST
-- here, is the kind the new scan's first step asks for, and would be taken
-- for the new scan's own, leaving the real one on the screen.
M.scan()
M.stopScan()
SENT, ECHOED = {}, {}
check(M.scan() == false and #SENT == 0, "no scan starts while a stopped one waits")
check(table.concat(ECHOED, "\n"):find("still waiting", 1, true), "and it says why")
local oldList = game((LIST:gsub("^[^\n]*\n", "")))
check(#oldList == 0, "the stopped scan's LIST, arriving then, is still hidden, got " .. table.concat(oldList, " / "))
check(M.state.scan == nil, "and that ends the wait")
for _, cmd in ipairs(SENT) do check(cmd == "more", "the wait sends nothing but MORE for its own LIST, got " .. cmd) end
SENT = {}
check(M.scan() == true and SENT[1] == "talisman list", "after which a scan starts")
check(not M.state.scan.stopped, "and is a scan of its own")
M.stopScan(true, true)

-- A second stop with the answer half read lets the rest of it show.
M.scan()
game(LIST)
game(PIECES)
check(SENT[#SENT] == "talisman set dragon", "a scan waits on its first SET")
M.stopScan()
local setLines = lines(setReply("dragon"))
local first = game(setLines[1] .. "\n" .. setLines[2])
check(#first == 0, "its Name: and Partial name: lines, after a stop, are hidden")
M.stopScan()
local rest = game(table.concat(setLines, "\n", 3))
check(#rest == #setLines - 2, "a second stop shows the rest, prompt and all, got " .. table.concat(rest, " / "))

SENT = {}
M.scan("dragon")
check(SENT[1] == "talisman set dragon", "a set scan starts with SET")
game(SET_DRAGON)
check(SENT[2] == "talisman pieces", "then PIECES, so what it counts is what it read")
check(M.state.scan.queue[1].cmd == "talisman info blackdragon", "then INFO for each of its talismans")
check(M.data.focus == "dragon", "and the window turns to it")
M.stopScan(true, true)

-- ------------------------------------------- what review found, held down

local PAGED_HEAD = "Num   Name                              Level Set        Keyword\n" ..
  "----------------------------------------------------------------------------------\n" ..
  "      reddragonpieces\n" ..
  "B 1   a Red Dragon's claw               1     Dragon     reddragonclaw\n" ..
  "[Type MORE if you wish to continue reading. (28% shown)]\n" .. PROMPT

-- A paged table left unread, then a help scroll that pages and is read on:
-- the scroll's MORE is a second page break, and its lines are not the table's.
heldNow = #M.data.held
game(PAGED_HEAD)
check(M.state.cap and M.state.cap.paused, "a table waits on its page")
game(PROMPT .. "help talismans\n19.24 Talismans\n[Type MORE if you wish to continue reading. (19% shown)]")
check(M.state.cap == nil, "another page break lets the waiting table go")
game(PROMPT .. "more\n[File continued via MORE]\n" ..
     "----------------------------------------------------------------------------------\n" .. PROMPT)
check(#M.data.held == heldNow, "the scroll did not finish the table, nor replace what was held")

-- A run of dashes of another length does not close a table.
game("Num   Name                              Level Set        Keyword\n" ..
     "----------------------------------------------------------------------------------\n" ..
     "      reddragonpieces\n" ..
     "B 1   a Red Dragon's claw               1     Dragon     reddragonclaw\n" ..
     "-------------------------------------------------------------------------------")
check(M.state.cap and M.state.cap.kind == "pieces", "a 79-dash line inside an 82-dash table is not its end")
-- A tell in the middle of a table is not a row.
-- The second is shaped like a row, so only the column check stops it.
game('Somebody tells you, "1 2 3 four five 6 seven"\n' ..
     'B 1   Somebody says, "count 3 dragon pieces"\n' ..
     "----------------------------------------------------------------------------------")
check(#M.data.held == 1 and M.data.held[1].kw == "reddragonclaw", "only the real row was read")
game(PIECES)
check(#M.data.held == 18, "and the full listing puts it back")

-- A scan answers only the pager of a listing it is waiting for.
game(PAGED_HEAD)
M.scan()
check(M.state.cap == nil, "a scan lets go of a half-read listing")
SENT = {}
game(PROMPT .. "help talismans\n19.24 Talismans\n[Type MORE if you wish to continue reading. (19% shown)]")
check(#SENT == 0, "a help scroll paged mid-scan is not answered")
game(PROMPT .. "more\n[File continued via MORE]\n" .. PROMPT)
M.stopScan(true, true)

-- One talisman's pieces read before anything else: the command says whose.
AchaeaTalismans, TRIGGERS, HANDLERS = nil, {}, {}
load()
M = AchaeaTalismans
raise("sysDataSendRequest", "TALISMAN PIECES silverdragon")
game(TPIECES_SILVER)
check(#M.heldTalismans() == 1 and M.heldTalismans()[1] == "silverdragon", "the typed command names them")
check(M.data.heldAt > 0, "and the time they were read is kept")
CLOCK = CLOCK + M.ASKED_FOR + 1
M.data.held = {}
game(TPIECES_SILVER)
check(#M.heldTalismans() == 0 and #M.data.held == 5, "too late to tell whose, kept anyway")
check(WINDOWS[M.WINDOW]:find("Pieces you hold  <dim_grey>6 pieces\n", 1, true) and
      not WINDOWS[M.WINDOW]:find("Pieces of no known talisman", 1, true),
      "folded, with no talisman to count, got: " .. WINDOWS[M.WINDOW]:sub(1, 300))
M.togglePieces()
check(WINDOWS[M.WINDOW]:find("Pieces of no known talisman", 1, true), "and shown")

-- TALISMAN SET before SETS: stored under the keyword SET printed, then taken
-- over by SETS's own keyword for the same set.
game(PROMPT .. "talisman set misc\nName: Miscellaneous\nPartial name: miscellaneous\n" ..
     "Description: Talismans that fit nowhere else.\nTalismans:\na ball of yarn (yarn)\n" .. PROMPT)
check(M.data.sets.miscellaneous and #M.data.sets.miscellaneous.talismans == 1, "kept under what SET said")
check(WINDOWS[M.WINDOW]:find("Miscellaneous%s+<dim_grey>%?"), "no counts shown before SETS gives them")
game(SETS)
check(M.data.sets.misc.talismans and M.data.sets.miscellaneous == nil, "SETS takes it over as misc")

-- The window opens once; a redraw after it was closed does not reopen it.
local opened = OPENED
game(INFO_RED)
check(OPENED == opened, "reading something does not reopen the window")
M.show(true)
check(OPENED == opened + 1, "asking for it does")

-- A keyword with a quote in it cannot break, or run, a link's code.
M.data.sets["o'brien"] = { name = "O'Brien", done = 0, total = 1 }
M.data.setOrder[#M.data.setOrder + 1] = "o'brien"
M.setFocus("o'brien")
for _, l in ipairs(LINKS) do
  check(loadstring(l.code), "link code compiles: " .. l.code)
end
M.data.sets["o'brien"] = nil
table.remove(M.data.setOrder)
M.setFocus("")

-- `tals` with words no alias answers to says so; the real ones stay quiet.
ECHOED = {}
check(M.unknown("scan dragon") and M.unknown("diag") and M.unknown("set dragon"), "real commands pass")
check(#ECHOED == 0, "quietly")
check(M.unknown("foo") == false and M.unknown("set") == false and M.unknown("diag now") == false,
      "anything else is caught")
check(#ECHOED == 3, "and said")

-- ------------------------------------------- the second review, held down

-- A scan answers a page break between two tables of the output it waits on.
SENT = {}
M.scan()
check(SENT[1] == "talisman list", "the scan starts")
-- A plain find: the rule is all dashes, which a Lua pattern would misread.
local at = select(2, LIST:find("elemental airelemental\n" .. RULE79 .. "\n", 1, true))
check(at, "the first table's end is found")
local broken = LIST:sub(1, at) ..
  "[Type MORE if you wish to continue reading. (12% shown)]\n" .. PROMPT .. "more\n[File continued via MORE]\n" ..
  LIST:sub(at + 1)
check(broken:find("(12% shown)", 1, true), "the break is in")
game(broken)
check(table.concat(SENT, ",") == "talisman list,more,more,talisman pieces",
      "both breaks answered, the one between LIST's tables and the one in its sets table, then the scan goes on")
M.stopScan(true, true)

-- A set name wider than its column pushes the keyword right; the row is kept.
game(table.concat({
  "Num   Name                              Level Set        Keyword                  ",
  "----------------------------------------------------------------------------------",
  "      yarnballpieces",
  "B 1   a strand of yarn                  1     Miscellaneous yarnstrand",
  "----------------------------------------------------------------------------------",
}, "\n"))
check(#M.data.held == 1 and M.data.held[1].kw == "yarnstrand" and M.data.held[1].set == "Miscellaneous",
      "a keyword pushed past its column is still read")
game(PIECES)

-- `TALISMAN PIECES <t>` with the talisman cut short, or typed in short.
M.data.held = {}
M.data.talismans.silverdragon = { name = "a Silver Dragon Talisman", pieces = {} }
raise("sysDataSendRequest", "tal pieces silver")
game(TPIECES_SILVER)
check(M.data.held[1].group == "silverdragon", "a short keyword resolves to the one it starts")
M.data.held = {}
M.data.talismans.silverbell = { name = "a silver bell", pieces = {} }
raise("sysDataSendRequest", "talisman pieces silver")
game(TPIECES_SILVER)
check(M.data.held[1].group == nil, "one that could be two is not guessed")
M.data.talismans.silverbell, M.data.talismans.silverdragon = nil, nil
game(PIECES)

-- `tals` commands are case-sensitive, and only the real forms pass.
ECHOED = {}
for _, rest in ipairs({ "SCAN", "Show", "scan a b", "set a b", "scan ", "diag now", "set" }) do
  check(M.unknown(rest) == false, "not a command: tals " .. rest)
end
check(#ECHOED == 7, "and each one said so")
ECHOED = {}
for _, rest in ipairs({ "show", "hide", "all", "set dragon", "set Dragon", "scan", "scan dragon", "stop", "diag" }) do
  check(M.unknown(rest) == true, "a command: tals " .. rest)
end
check(#ECHOED == 0, "quietly")

-- M.FORMS is build.py's aliases, translated.
do
  local src = assert(io.open(HERE .. "/build.py")):read("*a")
  local forms = {}
  for re in src:gmatch('r"%^tals\\s%+([^"]+)"') do
    if re ~= "(.*)$" then
      local alts = re:match("^%(([%w|]+)%)%$$")
      local list = {}
      if alts then for a in alts:gmatch("[^|]+") do list[#list + 1] = a .. "$" end else list[1] = re end
      for _, f in ipairs(list) do
        f = f:gsub("%(\\S%+%)", "%%S+"):gsub("\\s%+", "%%s+"):gsub("\\S%+", "%%S+")
        forms["^" .. f] = true
      end
    end
  end
  local have = {}
  for _, f in ipairs(M.FORMS) do have[f] = true end
  for f in pairs(forms) do check(have[f], "M.FORMS has build.py's " .. f) end
  for f in pairs(have) do check(forms[f], "build.py has M.FORMS's " .. f) end
end

-- An uninstall and reinstall in one session opens the window again.
M.show(true)
raise("sysUninstall", M.PACKAGE)
local beforeOpen = OPENED
TRIGGERS = {}
load()
M = AchaeaTalismans
check(OPENED == beforeOpen + 1, "the reinstalled copy opens its window")
check(M.state.paging == false and M.state.listed == nil, "and starts with nothing half read")
M.data.completed = {}
game(LIST)
check(M.data.completed.airelemental, "and reads a listing")

-- A recompile keeps the window as the player left it: closed stays closed.
beforeOpen = OPENED
load()
M = AchaeaTalismans
check(OPENED == beforeOpen, "a recompile does not reopen the window")

-- ------------------------------------------- the third review, held down

-- Long lines mid-table are not rows, wherever their last word falls: a
-- quote, a timing tag, or a lower-case word too far past the column.
local NOISE = {
  'Somebody tells you, "I will meet you at the north gate of Antioch tomorrow, ok?"',
  'You say, "I think we should all go to the pub afterwards"',
  '(Market): Somebody says, "Selling a whole pile of these for cheap, tell me"',
  "A mighty griffin soars high above the plains of Meropis. [0.43s]",
  "A mighty griffin soars high above the windswept plains of Meropis and lands nearby",
}
M.data.completed = {}
local at2 = select(2, LIST:find("elemental airelemental\n", 1, true))
game(LIST:sub(1, at2) .. table.concat(NOISE, "\n") .. "\n" .. LIST:sub(at2 + 1))
check(count(M.data.completed) == 1 and M.data.completed.airelemental, "no noise line was taken as a done talisman")
local at3 = select(2, PIECES:find("silverdragonbone\n", 1, true))
game(PIECES:sub(1, at3) .. table.concat(NOISE, "\n") .. "\n" .. PIECES:sub(at3 + 1))
check(#M.data.held == 18, "nor as a held piece")

-- The scan's between-tables MORE is for its own listing only.
SENT = {}
M.scan()
local firstTable = LIST:sub(1, select(2, LIST:find("elemental airelemental\n" .. RULE79 .. "\n", 1, true)))
game(firstTable .. PROMPT .. "help talismans\n19.24 Talismans\n[Type MORE if you wish to continue reading. (19% shown)]")
check(table.concat(SENT, ",") == "talisman list", "a help scroll paged after the scan's table is not answered")
M.stopScan(true, true)
SENT = {}
M.scan()
game((LIST:gsub("\nYou have no incomplete talismans to show%.", "")) .. "\n[Type MORE if you wish to continue reading. (95% shown)]")
check(SENT[#SENT] == "talisman pieces", "a break after the scan moved on is not answered")
M.stopScan(true, true)
game(PROMPT .. "more\n[File continued via MORE]\n" .. PROMPT)

-- Only real beginnings of TALISMAN and PIECES name a talisman.
M.state.asked = nil
for _, cmd in ipairs({ "talk pie bob", "tall pies sam", "tale pieces x", "ta pi x" }) do
  raise("sysDataSendRequest", cmd)
  check(M.state.asked == nil, "not a TALISMAN PIECES: " .. cmd)
end
raise("sysDataSendRequest", "tali pie silver")
check(M.state.asked and M.state.asked.kw == "silver", "a real short form is")
M.state.asked = nil

-- TALISMAN COMPLETE that works is one line, the talisman's name as the game
-- stores it, capital and all (captured 2026-12-15, for a snowball). The
-- talismans here are the Dragon set's, as SET lists them.
do
  local real = M.data
  M.data = {
    sets = {}, setOrder = {}, talismans = {}, held = {}, heldAt = 0, completed = {},
    focus = "", shown = false, piecesOpen = false, openTalismans = {},
  }
  game(SET_DRAGON)
  M.data.sets.dragon.done, M.data.sets.dragon.total = 0, 6
  local function complete(cmd, name)
    raise("sysDataSendRequest", cmd)
    return game(PROMPT .. cmd .. "\nYou quickly assemble " .. name .. ".\n" .. PROMPT)
  end

  local shownLines = complete("talisman complete silverdragon", "a Silver Dragon Talisman")
  check(M.data.completed.silverdragon and M.data.completed.silverdragon.set == "dragon",
        "the talisman COMPLETE named is done, in its set")
  check(M.status("silverdragon") == "done", "and marked done")
  check(M.data.sets.dragon.done == 1, "its set counts one more done")
  check(SAVED and SAVED.completed.silverdragon, "and it is saved")
  check(#shownLines == 3, "the line stays on the screen")
  complete("talisman complete silverdragon", "a Silver Dragon Talisman")
  check(M.data.sets.dragon.done == 1, "a talisman already done is not counted twice")

  complete("tal comp red", "A Red Dragon Talisman")
  check(M.data.completed.reddragon and M.data.completed.reddragon.name == "A Red Dragon Talisman",
        "a short form, and the name kept as the game printed it")
  check(M.state.completing == nil, "the command is used once")

  game("You quickly assemble a gold dragon talisman.")
  check(M.data.completed.golddragon, "with no command, the one known talisman of that name, case aside")

  local before = 0
  for _ in pairs(M.data.completed) do before = before + 1 end
  complete("talisman complete snowball", "A reuseable snowball")
  complete("talisman complete partial", "a Blue Dragon Talisman's remainder")
  raise("sysDataSendRequest", "talisman complete bluedragon")
  game(PROMPT .. "talisman complete bluedragon\nYou do not have all of the required pieces for that talisman.")
  CLOCK = CLOCK + M.ASKED_FOR + 1
  game("You quickly assemble a snowball.")
  local after = 0
  for _ in pairs(M.data.completed) do after = after + 1 end
  check(after == before and not M.data.completed.bluedragon,
        "a talisman never read, a name matching none, and a command gone stale change nothing")
  check(M.data.sets.dragon.done == 3, "three done, got " .. tostring(M.data.sets.dragon.done))

  -- The capture, line for line, with logosmas read from SETS and SET.
  game(SETS)
  game(SET_LOGOSMAS)
  check(M.data.sets.logosmas.done == 0 and M.data.sets.logosmas.total == 8, "logosmas is read, 0/8")
  raise("sysDataSendRequest", "talisman complete snowball")
  local captured = game(table.concat({
    PROMPT .. "talisman complete snowball",
    "You quickly assemble A reuseable snowball.",
  }, "\n"))
  check(M.data.completed.snowball and M.data.completed.snowball.name == "A reuseable snowball"
        and M.data.completed.snowball.set == "logosmas", "the captured line marks the snowball done, in logosmas")
  check(M.data.sets.logosmas.done == 1, "and logosmas is 1/8, as SETS then said")
  check(#captured == 2, "both lines stay on the screen")

  -- SET's name ends in a full stop the assemble line drops, so the name
  -- alone matches only with it taken off.
  M.data.completed.snowball, M.data.sets.logosmas.done = nil, 0
  game("You quickly assemble A reuseable snowball.")
  check(M.data.completed.snowball and M.data.sets.logosmas.done == 1,
        "with no command, the name matches SET's without its full stop")
  M.data.completed.snowball = nil
  local typedInfo = game(INFO_SNOWBALL)
  check(M.data.talismans.snowball.set == "logosmas", "INFO snowball is read to its Set: line")
  check(typedInfo[#typedInfo - 1] == "Description: " .. SNOWBALL_BRIEF,
        "typed, not scanned, its Description: line stays on the screen")
  M.data.sets.logosmas.talismans = nil
  game("You quickly assemble A reuseable snowball.")
  check(M.data.completed.snowball, "and INFO's name, full stop and all, matches too")

  local function fresh()
    M.data.sets, M.data.setOrder, M.data.talismans, M.data.completed = {}, {}, {}, {}
    M.state.completing = nil
  end

  -- Two commands sent before either is answered: the line names the first.
  fresh()
  game(SET_DRAGON)
  M.data.sets.dragon.done, M.data.sets.dragon.total = 0, 6
  raise("sysDataSendRequest", "talisman complete silverdragon")
  raise("sysDataSendRequest", "talisman complete reddragon")
  game("You quickly assemble a Silver Dragon Talisman.")
  game("You do not have all of the required pieces for that talisman.")
  check(M.data.completed.silverdragon and not M.data.completed.reddragon,
        "the talisman the line names is done, not the last one asked for")
  check(M.data.sets.dragon.done == 1, "and its set counts one")

  -- Two talismans of one name (made up): only the command can say which.
  fresh()
  M.data.talismans.twina = { name = "a twin talisman", pieces = {} }
  M.data.talismans.twinb = { name = "a twin talisman", pieces = {} }
  game("You quickly assemble a twin talisman.")
  check(next(M.data.completed) == nil, "a name two talismans share, with no command, changes nothing")
  complete("talisman complete twinb", "a twin talisman")
  check(M.data.completed.twinb and not M.data.completed.twina, "with one, it is the one asked for")

  -- INFO names the set (`Set: Dragon`), SETS keys it (`dragon`), and the
  -- set's own listing has not been read.
  fresh()
  game(SETS)
  game(INFO_RED)
  check(M.data.talismans.reddragon.set == "Dragon" and not M.data.sets.dragon.talismans,
        "the set is known only by INFO's name for it")
  local wasDone = M.data.sets.dragon.done
  M.data.sets.dragon.total = wasDone + 1
  complete("talisman complete reddragon", "a Red Dragon Talisman")
  check(M.data.completed.reddragon and M.data.completed.reddragon.set == "dragon", "done, under the set's keyword")
  check(M.data.sets.dragon.done == wasDone + 1, "and the set counts one more")

  for _, cmd in ipairs({ "talisman completed", "talisman combine clawpiece 2", "tall comp silverdragon" }) do
    M.state.completing = nil
    raise("sysDataSendRequest", cmd)
    check(M.state.completing == nil, "not a TALISMAN COMPLETE: " .. cmd)
  end
  M.data = real
  M.save()
end

-- --------------------------------------------------------- saving, loading

-- The scroll bar shows only when there is more than the window shows.
do
  M.data.shown = true
  COLUMNS, CELL, ROWS = 80, 8, 200
  fireTimers()
  M.redraw()
  check(SCROLLBAR[M.WINDOW] == false, "everything fits: no bar")
  local drawn = M.state.drawnLines
  check(drawn > 5, "the lines drawn are counted, got " .. tostring(drawn))
  fireTimers()   -- the measure after the bar went: same width, same lines
  local changes = BAR_CHANGES
  M.redraw()
  fireTimers()
  check(BAR_CHANGES == changes, "a redraw that still fits leaves the bar alone")
  -- 16-pixel lines: rows from getRowCount n are (n - 0.5)(15.5)/16, floored.
  -- 16-pixel lines: a row count of n is (n - 0.5)(15.5)/16 rows, floored.
  ROWS = 50
  check(M.rows(M.WINDOW) == math.floor(49.5 * 15.5 / 16), "rows are what fit for certain")
  -- The smallest row count that fits the lines drawn, and the one under it.
  local fits = 2
  repeat fits = fits + 1; ROWS = fits until M.rows(M.WINDOW) >= drawn
  M.redraw()
  check(SCROLLBAR[M.WINDOW] == false, "just enough rows: no bar")
  check(not WINDOWS[M.WINDOW]:find("more above", 1, true), "and no line saying there is more")
  ROWS = fits - 1
  M.redraw()
  check(SCROLLBAR[M.WINDOW] == true, "more lines than fit for certain: the bar")
  -- Too short: the foot says there is more, with the top's two links, on
  -- the empty line the drawing ends on.
  local w = WINDOWS[M.WINDOW]
  local foot = "\n<gold>↑ <dim_grey>more above  <cyan>[scan] <cyan>[all]"
  check(w:sub(-#foot) == foot, "a line at the foot says there is more: " .. w:sub(-80))
  local footLinks = {}
  for i = #LINKS - 1, #LINKS do footLinks[#footLinks + 1] = LINKS[i].code end
  check(footLinks[1] == "AchaeaTalismans.scan()" and footLinks[2] == "AchaeaTalismans.setFocus('')", "and its links are the top's")
  check(M.state.drawnLines == drawn, "it adds no line")
  -- In a focused set, the set's own two.
  M.data.focus = "dragon"
  ROWS = 3
  M.redraw()
  local setFoot = "↑ <dim_grey>more above  <cyan>[scan set] <cyan>[back to sets]"
  check(WINDOWS[M.WINDOW]:sub(-#setFoot) == setFoot, "a set's foot has its own links")
  M.data.focus = ""
  ROWS = fits - 1
  M.redraw()
  -- The window made taller, at the same width: the bar and the foot go.
  ROWS = 200
  raise("sysUserWindowResizeEvent", 600, 2000, M.WINDOW)
  fireTimers()
  check(SCROLLBAR[M.WINDOW] == false, "a taller window drops the bar")
  check(not WINDOWS[M.WINDOW]:find("more above", 1, true), "and the foot")
  -- Taller still, nothing to change: neither drawn again nor the bar touched.
  local links, changes = #LINKS, BAR_CHANGES
  ROWS = 300
  raise("sysUserWindowResizeEvent", 600, 3000, M.WINDOW)
  fireTimers()
  check(#LINKS == links and BAR_CHANGES == changes, "a resize that changes nothing draws nothing")
  -- And shorter again: both come back.
  ROWS = fits - 1
  raise("sysUserWindowResizeEvent", 600, 200, M.WINDOW)
  fireTimers()
  check(SCROLLBAR[M.WINDOW] == true and WINDOWS[M.WINDOW]:find("more above", 1, true), "a shorter window gets both back")
  -- A window that cannot say its rows keeps the bar.
  ROWS = nil
  M.redraw()
  check(SCROLLBAR[M.WINDOW] == true, "rows unknown: the bar stays")
  fireTimers()
  COLUMNS, CELL = nil, nil
end

local saved = SAVED
STORED = {}
for k, v in pairs(saved) do STORED[k] = v end
STORED.focus = 42          -- the wrong type does not come back
STORED.stray = "x"         -- nor a key nobody saves
STORED.openTalismans = { reddragon = true }
AchaeaTalismans = nil
TRIGGERS = {}
load()
M = AchaeaTalismans
check(#M.data.held == #saved.held and M.data.sets.dragon, "what was saved comes back")
check(M.data.focus == "" and M.data.stray == nil, "filtered by key and type")
check(M.data.openTalismans.reddragon == true, "what was open comes back open")

-- A file from before the fold, and one with a fold of the wrong type.
STORED.piecesOpen, STORED.openTalismans = nil, nil
AchaeaTalismans = nil
TRIGGERS = {}
load()
M = AchaeaTalismans
check(M.data.piecesOpen == false and type(M.data.openTalismans) == "table" and next(M.data.openTalismans) == nil,
      "an older file loads folded")
STORED.openTalismans = "yes"
AchaeaTalismans = nil
TRIGGERS = {}
load()
M = AchaeaTalismans
check(type(M.data.openTalismans) == "table", "a fold of the wrong type is not taken")

-- A recompile with no file over data from an older version: the new keys
-- are filled in rather than read as nil.
local stored = STORED
STORED = nil
M.data.openTalismans, M.data.piecesOpen = nil, nil
TRIGGERS = {}
load()
M = AchaeaTalismans
check(type(M.data.openTalismans) == "table" and M.data.piecesOpen == false and #M.data.held > 0,
      "a recompile fills in what an older version lacked, and keeps the rest")
STORED = stored

SAVE_FAILS = true
ECHOED = {}
check(M.save() == false, "a failed save says so")
check(table.concat(ECHOED):find("could not write", 1, true), "out loud")
SAVE_FAILS = false

RAISE_ON_LOAD, STORED = true, nil
AchaeaTalismans = nil
TRIGGERS = {}
load()
M = AchaeaTalismans
check(M.state.loaded == "unreadable" and #M.data.held == 0, "an unreadable file starts empty")
RAISE_ON_LOAD, STORED = false, nil

-- ------------------------------------------------------- a scan is silent

-- What the game prints for a command the scan sent: the listing as captured,
-- without the line it was typed on, which was the prompt before it.
local function reply(text) return (text:gsub("^[^\n]*\n", "")) end
local function infoFor(kw) return reply(INFO_RED):gsub("reddragon", kw) end
local function any(shown) return #shown == 0 and "nothing" or table.concat(shown, " / ") end

M.stopScan(true, true)
M.data.talismans = {}
SENT, ECHOED = {}, {}
M.scan()
local shown = game(reply(LIST))
check(#shown == 0, "LIST answered to a scan leaves nothing on the screen, got " .. any(shown))
check(SENT[3] == "talisman pieces", "and the scan read it, and went on")
-- In a scan, MORE is sent once per page: the second `more` typed by hand in
-- the capture is not the scan's.
local scanPieces = reply(PIECES):gsub("\nmore\n", "\n")
shown = game(scanPieces)
check(#shown == 0, "nor does PIECES, with its three pages, got " .. any(shown))
check(#M.data.held > 0 and SENT[#SENT] == "talisman set dragon", "PIECES was read, and the sets are next")
M.stopScan(true, true)

-- A set scan, to its end: SET, PIECES, then INFO for each of its six
-- talismans. Nothing held beforehand: the count is what PIECES says.
SENT, ECHOED = {}, {}
M.data.talismans = {}
M.data.held = {}
M.scan("dragon")
shown = game(reply(SET_DRAGON))
check(#shown == 0, "SET answered to a scan leaves nothing, got " .. any(shown))
check(SENT[#SENT] == "talisman pieces", "a set scan reads PIECES")
shown = game(scanPieces)
check(#shown == 0, "PIECES in a set scan leaves nothing, got " .. any(shown))
local dragons = { "blackdragon", "golddragon", "bluedragon", "silverdragon", "greendragon", "reddragon" }
for i, kw in ipairs(dragons) do
  check(SENT[#SENT] == "talisman info " .. kw, "the scan asks for " .. kw)
  shown = game(infoFor(kw))
  check(#shown == 0, "INFO " .. kw .. " leaves nothing, got " .. any(shown))
end
check(M.state.scan == nil, "the set scan finished")
check(not table.concat(ECHOED, "\n"):find("Scan completed", 1, true),
      "the closing line waits for the trigger to finish, not to go out with its line")
LAST_LINE = ""   -- what the hidden lines left: an empty line to write on
fireTimers()
LAST_LINE = nil
check(ECHOED[#ECHOED]:find("^<gold>%[tals%]<reset> Scan completed"),
      "written on the empty line, with no blank line above it: " .. ECHOED[#ECHOED])
local said = table.concat(ECHOED, "\n")
check(said:find("[tals]<reset> Scan started (set dragon)", 1, true), "a scan says it started")
-- The made-up PIECES holds 17 dragon pieces: black 4, gold 3, silver 6,
-- green 1, red 3.
check(said:find("[tals]<reset> Scan completed (17 pieces found for Dragon)", 1, true),
      "and that it finished, with the pieces it read toward the set: " .. said)
check(not said:find("Not answered", 1, true), "every step answered, so nothing is listed as missed")
local _, lines = said:gsub("%[tals%]", "")
check(lines == 2, "two lines, and no more, got " .. lines)

-- The pieces found are counted as the game lists them, one per piece.
M.data.held = {
  { kw = "reddragonclaw", count = 2, level = 3, group = "reddragon" },
  { kw = "brothspice", count = 1, level = 1, group = "ogrebroth" },
}
check(M.piecesHeld() == 3, "three pieces held in all")
check(M.piecesHeld("dragon") == 2, "two of them toward the Dragon set")
check(M.scanSummary({ unanswered = {} }) == "Scan completed (3 pieces found)", "the summary of a full scan")

-- A step the game never answered is named on the closing line.
ECHOED = {}
M.scan("dragon")
game(reply(SET_DRAGON))
game(scanPieces)
fireTimers()   -- blackdragon: no answer
for i = 2, #dragons do game(infoFor(dragons[i])) end
check(M.state.scan == nil, "the scan finished past the missed step")
LAST_LINE = "Some line still on the screen"
fireTimers()
LAST_LINE = nil
check(ECHOED[#ECHOED]:find("^\n<gold>%[tals%]"), "after a line with text on it, a line of its own")
said = table.concat(ECHOED, "\n")
check(said:find("Scan completed (17 pieces found for Dragon). <red>Not answered: talisman info blackdragon<reset>", 1, true),
      "the closing line names what went unanswered, got " .. said)

-- INFO snowball goes on past Set: with a Description: line, which the scan
-- hides with the rest, and so its wrapped lines if it wraps as Brief: can.
-- What comes after that is shown.
do
  M.stopScan(true, true)
  local real = M.data
  M.data = {
    sets = {}, setOrder = {}, talismans = {}, held = {}, heldAt = 0, completed = {},
    focus = "", shown = false, piecesOpen = false, openTalismans = {},
  }
  M.scan("logosmas")
  shown = game(reply(SET_LOGOSMAS))
  check(#shown == 0, "SET logosmas answered to a scan leaves nothing, got " .. any(shown))
  shown = game(scanPieces)
  check(SENT[#SENT] == "talisman info snowball", "the set scan asks for the snowball first")
  shown = game(reply(INFO_SNOWBALL))
  check(#shown == 0, "INFO snowball, its Description: line included, leaves nothing, got " .. any(shown))
  check(M.data.talismans.snowball and M.data.talismans.snowball.set == "logosmas", "and it was read")
  check(SENT[#SENT] == "talisman info halfnog", "and the scan went on")
  local wrapped = reply(INFO_SNOWBALL):gsub("snowball", "halfnog")
    :gsub("\nDescription: [^\n]*", "\nDescription: This snowball will return to you when thrown no matter how\n"
      .. "  many times you hurl it at your happless friends or foes.\nSomebody tells you, \"hi\"", 1)
  shown = game(wrapped)
  check(#shown == 2 and shown[1] == 'Somebody tells you, "hi"',
        "a wrapped description is hidden too, and a tell after it is not, got " .. any(shown))
  M.stopScan(true, true)
  M.data = real
  M.save()
end

-- An INFO the scan asked for, cut short by a tell, is not its answer: nothing
-- is saved, the tell is shown, and the step goes unanswered.
ECHOED = {}
M.data.talismans = {}
M.scan("dragon")
game(reply(SET_DRAGON))
game(scanPieces)
check(SENT[#SENT] == "talisman info blackdragon", "the scan asks for blackdragon")
local cutInfo = infoFor("blackdragon"):gsub("([^\n]*%(blackdragontooth%)[^\n]*\n)", "%1Someone tells you, \"Hello.\"\n")
shown = game(cutInfo)
check(any(shown):find("tells you", 1, true), "the tell that cut it is shown, got " .. any(shown))
check(M.data.talismans.blackdragon == nil, "the cut INFO is not saved")
check(M.state.scan and SENT[#SENT] == "talisman info blackdragon", "and the scan still waits on it")
fireTimers()
check(SENT[#SENT] == "talisman info golddragon", "until its time is up")
for i = 2, #dragons do game(infoFor(dragons[i])) end
fireTimers()
said = table.concat(ECHOED, "\n")
check(said:find("Not answered: talisman info blackdragon", 1, true), "and it is named, got " .. said)

-- Incomplete talismans come after LIST's sets table, by when the scan has
-- moved on to PIECES; they are still LIST's, and hidden with it.
M.data.talismans = {}
M.scan()
shown = game(reply(LIST_INCOMPLETE))
check(#shown == 0, "the incomplete table after LIST's sets table is hidden with it, got " .. any(shown))
check(M.state.scan.step.kind == "pieces", "the scan had moved on before it")
M.stopScan(true, true)

-- With no completed talisman carried, LIST opens with a line, and a blank
-- line, before its first table. In a scan they are LIST's, and hidden.
M.data.completed.airelemental = nil
M.data.talismans = {}
SENT = {}
M.scan()
shown = game(reply(LIST_NONE_CARRIED))
check(#shown == 0, "LIST's empty-inventory line in a scan leaves nothing on the screen, got " .. any(shown))
check(M.status("airelemental") == "done", "the done talisman after it is still counted")
check(table.concat(SENT, ",") == "talisman list,more,talisman pieces",
      "its MORE answered, and the scan goes on, got " .. table.concat(SENT, ","))
M.stopScan(true, true)

-- What the package cannot place in a scan's listing stays on the screen.
local TELL = "Somebody tells you, \"hello there friend.\""
M.data.talismans = {}
M.scan()
local withTell = reply(LIST):gsub("(Wonders%s+0/6%s+wonders\n)", "%1" .. TELL .. "\n")
check(withTell:find(TELL, 1, true), "the tell is in")
shown = game(withTell)
check(#shown == 1 and shown[1] == TELL, "a tell in the middle of a scan's table is shown, and only it, got " .. any(shown))
M.stopScan(true, true)

-- An answer the package does not read is shown, so a skipped step says why.
-- The game's answer to SET for a set that does not exist (2026-11-18).
M.scan("dragon")
shown = game("That is not a valid set.\n" .. PROMPT)
check(#shown == 2, "an answer it cannot read is left, with its prompt")
M.stopScan(true, true)

-- A help scroll paged mid-scan is not the scan's, and is left to the player.
M.scan()
shown = game("HELP TALISMANS\n[Type MORE if you wish to continue reading. (10% shown)]\n" .. PROMPT)
check(#shown == 3, "a page break the scan does not answer is shown")
M.stopScan(true, true)

-- What you type yourself is shown in full, scan or none.
shown = game(SETS)
local lineCount = select(2, SETS:gsub("\n", "")) + 1
check(#shown == lineCount, "a typed SETS is shown, every line")
M.scan("dragon")
shown = game(SETS)
check(#shown == lineCount, "and still while a scan waits on something else")
M.stopScan(true, true)

-- A scan's tail ends at its prompt, or, with no prompt marked, soon after:
-- a listing typed then is not taken for the scan's.
M.scan("dragon")
local noPrompt = reply(SET_DRAGON):gsub("\n" .. PROMPT:gsub("%p", "%%%0") .. "$", "\n")
game(noPrompt)
M.stopScan(true, true)
CLOCK = CLOCK + M.TAIL_WAIT + 1
shown = game(SETS)
check(#shown == lineCount, "a tail no prompt closed is let go")

-- One scan at a time: a second, or a double click on [scan], sends nothing.
SENT, ECHOED = {}, {}
check(M.scan() == true and #SENT == 1, "a scan starts")
check(M.scan("dragon") == false and #SENT == 1, "a second, while it runs, does not")
check(table.concat(ECHOED, "\n"):find("already running", 1, true), "and says why")
M.stopScan(true, true)

-- A page break the scan answered, and never saw continued: once the scan
-- gives up on the step, or is stopped, the prompts after are shown again.
local listUpToBreak = reply(LIST):match("^(.-%[Type MORE[^\n]*)\n")
check(listUpToBreak, "LIST up to its page break")
M.scan()
game(listUpToBreak)
check(M.state.answered, "the scan answered the break")
fireTimers()   -- no [File continued via MORE]: the step times out
shown = game(PROMPT)
check(#shown == 1, "a prompt after a step given up on is shown")
M.stopScan(true, true)
M.scan()
game(listUpToBreak)
M.stopScan(true)
shown = game(PROMPT)
check(#shown == 0, "a stop mid-page waits for the rest of the page it answered")
fireTimers()   -- and the rest never comes
shown = game(PROMPT)
check(#shown == 1, "and after the stop has given up on it")
M.scan()
game(listUpToBreak)
M.stopScan(true)
M.stopScan(true)
shown = game(PROMPT)
check(#shown == 1, "or straight away after a second stop")
game("[File continued via MORE]")

-- INFO or SET the scan did not ask for, typed while it waits on another, is
-- shown, all but its "Name:" line, which is hidden before the line saying
-- which listing it is. The scan goes on waiting.
M.data.talismans = {}
M.scan("dragon")
game(reply(SET_DRAGON))
game(scanPieces)
check(SENT[#SENT] == "talisman info blackdragon", "the scan waits on blackdragon")
local sentNow = #SENT
local typed = infoFor("reddragon")
local typedLines = select(2, typed:gsub("\n", "")) + 1
shown = game(typed)
check(#shown == typedLines - 1 and shown[1] == "Keyword: reddragon",
      "INFO for another talisman is shown but for its Name: line, got " .. any(shown))
check(#SENT == sentNow and M.state.scan.step.kw == "blackdragon", "and the scan still waits")
shown = game(reply(SET_DRAGON))
check(#shown == select(2, reply(SET_DRAGON):gsub("\n", "")), "a SET typed meanwhile is shown, but for its Name: line")
shown = game(infoFor("blackdragon"))
check(#shown == 0, "the one it waits for is still hidden")
M.stopScan(true, true)

-- -------------------------------------------------------------- uninstall

-- This uninstalls the package, so nothing after it reads a line: a test
-- added below needs load() first.

raise("sysUninstall", "SomethingElse")
check(count(TRIGGERS) == 1, "another package's uninstall is not ours")
raise("sysUninstall", M.PACKAGE)
check(count(TRIGGERS) == 0, "ours stops the trigger")

-- ---------------------------------------------------- build.py agrees

local src = assert(io.open(HERE .. "/build.py")):read("*a")
check(src:match('PACKAGE_NAME = "([^"]+)"') == M.PACKAGE, "build.py names the same package")
local called = 0
for fn in src:gmatch("AchaeaTalismans%.(%w+)%(") do
  check(type(M[fn]) == "function", "an alias calls AchaeaTalismans." .. fn .. ", which exists")
  called = called + 1
end
check(called == 9, "nine aliases call into the package, got " .. called)
check(src:find("22/64", 1, true) and src:find("0/8 ready, 4%", 1, true),
      "the description's example is what the window draws for the capture")

-- What changes in every release stays more than 20 lines from the
-- sysDataSendRequest handler, or the package repository holds each update for
-- a maintainer (CONTRIBUTING.md, "Releasing").
do
  local stamps, versions, handlers, n = {}, {}, {}, 0
  for l in io.lines(HERE .. "/AchaeaTalismans.xml") do
    n = n + 1
    if l:find('^M%.BUILD = "%x%x%x%x%x%x%x%x"$') then stamps[#stamps + 1] = n end
    if l:find('^M%.VERSION = "') then versions[#versions + 1] = n end
    if l:find("sysDataSendRequest", 1, true) then handlers[#handlers + 1] = n end
  end
  check(#stamps == 1 and #versions == 1, "the built package has one stamp and one version")
  check(#handlers > 0, "and the handler this is about")
  for _, h in ipairs(handlers) do
    check(math.abs(h - stamps[1]) > 20, "the stamp is clear of the handler on line " .. h)
    check(math.abs(h - versions[1]) > 20, "and so is the version")
  end
  -- The release workflow reads the stamp back out of that line, and runs only
  -- on a tag, so a line it cannot find would not show until then.
  local release = assert(io.open(HERE .. "/.github/workflows/release.yml")):read("*a")
  check(release:find([[sed -n 's/^M\.BUILD = "\(.*\)"$/\1/p' AchaeaTalismans.xml]], 1, true),
        "the release workflow looks for the stamp where build.py writes it")
end

print(("ok: %d checks"):format(passed))
