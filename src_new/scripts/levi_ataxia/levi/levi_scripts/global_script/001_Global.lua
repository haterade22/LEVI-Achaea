--[[mudlet
type: script
name: Global
hierarchy:
- Levi_Ataxia
- LEVI
- Levi  Scripts
- Leviticus
- Global Script
attributes:
  isActive: 'yes'
  isFolder: 'no'
packageName: ''
]]--

-- this should be in login
tparrying = tparrying or "none" -- no parry seen yet; CC_BM_Ice skips the limb named here
ltarget = ltarget or "torso"
envenom1 = envenom1 or nil
taffenvenom1 = taffenvenom1 or nil
preport1 = preport1 or ""
envenom2 = evenom2 or nil
taffenvenom2 = taffenvenom2 or nil
omount = omount or ""
engaged = engaged or false
need_raze = false
need_bisect = false
if not php then php = 100 end
if not pm then pm = 100 end
if partyrelay == nil then partyrelay = true end -- `or true` could never keep false (v4.7.456)
if tAffs and (tAffs.rebounding or tAffs.shield) then -- tAffs comes at login
need_raze = true
  else
need_raze = false
  end
need_dwcempower = true
need_falcon = true
inc_imp = false
timpale = false
rtiwaz = false
