--[[mudlet
type: trigger
name: Own Attack Marker
hierarchy:
- Levi_Ataxia
- For Levi
- leviticus
- LeviAtax
- Leviticus
- Highlighting
attributes:
  isActive: 'yes'
  isFolder: 'no'
  isTempTrigger: 'no'
  isMultiline: 'no'
  isPerlSlashGOption: 'no'
  isColorizerTrigger: 'no'
  isFilterTrigger: 'no'
  isSoundTrigger: 'no'
  isColorTrigger: 'no'
  isColorTriggerFg: 'no'
  isColorTriggerBg: 'no'
triggerType: 0
conditonLineDelta: 0
mStayOpen: 0
mCommand: ''
packageName: ''
mFgColor: '#ff0000'
mBgColor: '#ffff00'
mSoundFile: ''
colorTriggerFgColor: '#000000'
colorTriggerBgColor: '#000000'
patterns:
- pattern: '^(?:[Yy]ou|[^".]*[^A-Za-z0-9_][Yy]ou) (?:(?:brutally|deftly|psychically|skilfully|swiftly|viciously|violently) )?(?:aim|attack|ball|barrel|bend|bid|blacken|blast|blow|box|breathe|bring the weapon|carve|cast|channel|chant|charge|click|cock|command|concentrate and curse|condemn|conjure|continue the motion|crack|craft|croon|cup|curse|dart|direct|draw|drive|engulf|fling|form|hack|hurl|impale|invoke|jab|lash|launch|let loose|lunge|point|pump|rain|reach out|rear|rend|rip|scour|send|sink|slash|slice|slip behind|smash|snap|spin|spit|stab|stare|strike|subject|summon|superheat|sweep|swing|tap|tear|throw|thrust|train|twist|unleash|utter|wave|weave|whip|whirl|wrap) '
  type: 1
]]--

-- Match an active attack phrase before entering Lua, then require a whole player name AFTER "you".
-- Verb/phrase evidence: basher/337_Our_Attacks.lua, 338_Our_Attacks_2.lua and the class hit triggers.
-- Perception, curing and passive "you are struck" lines never allocate a player set or scan words.
-- .tmp/bp/desitru.log:1485. This marks an attempt, not proof that it landed.
-- Only the inserted prefix is coloured; the existing name and combat highlights stay.
if ataxia and ataxia.settings and ataxia.settings.attackmark == false then
  return false, "our attack marker is off (levi attackmark on)"
end
local text = line or ""
if text:find('"', 1, true) or text:match("^%s*%(") then
  return false, "chat is not an attack line"
end
local low = text:lower()
local actor = low:find("%f[%w_]you%f[^%w_]")
if not actor then return false, "no whole-word you actor" end
local me = gmcp and gmcp.Char and gmcp.Char.Status and gmcp.Char.Status.name
me = type(me) == "string" and me:lower() or nil
local victim, otherActor = false, false
local function checkName(name)
  if type(name) ~= "string" or not name:match("^%a+$") then return false, "not a player name" end
  name = name:lower()
  if name == me then return false, "our own name is not a victim" end
  local pos = low:find("%f[%w_]" .. name .. "%f[^%w_]")
  if pos then
    if pos < actor then otherActor = true else victim = true end
  end
  return pos ~= nil, "checked whole player name"
end
-- playersHere follows AddPlayer/RemovePlayer; Room.Players is only the last full snapshot.
local live = ataxia and ataxia.playersHere
if type(live) == "table" then
  for _, name in pairs(live) do checkName(name) end
else
  local room = gmcp and gmcp.Room
  for _, player in pairs((room and room.Players) or {}) do
    if type(player) == "table" then checkName(player.name) end
  end
end
checkName(target)
if otherActor then return false, "a player is named before you" end
if not victim then return false, "no player name follows you" end
moveCursor(0, getLineNumber())
insertText(">> ")
if leviHighlight then leviHighlight("landed", ">> ") end
moveCursorEnd()
