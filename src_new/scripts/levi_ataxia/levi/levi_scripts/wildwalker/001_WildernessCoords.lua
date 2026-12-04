--[[mudlet
type: script
name: WildernessCoords
hierarchy:
- Levi_Ataxia
- LEVI
- Levi  Scripts
- ZulahGUI - Saonji Edit
- Mapper
- WildWalker
attributes:
  isActive: 'yes'
  isFolder: 'no'
packageName: ''
]]--

-- THE WILDERNESS CONSOLE (manual section 11, row Map): the frame and the labels are `grey`, the values
-- `white`, the room we are in `green` (HERE), a direction `cyan` (a command or a direction, section 5).
-- Every name is read from the style module at CALL time and must be in 007_Custom_Colour_Table.lua: that
-- table REPLACES Mudlet's, so a name it lacks (`ansiLightBlack`, `ansiLightRed`, `ansiWhite` and
-- `ansiGreen` were all missing) makes the render throw. The fallback holds the same four names.
function WildernessCoords(...)
 local displayRoomsWithin = 100
 if gmcp.Room.Info.ohmap and gmcp.Room.Info.environment ~= "Vessel" then
    local S = ataxiagui and ataxiagui.style
    local T = S and S.TEXT or {}
    local grey, white, green, cyan = T.plain or "grey", T.value or "white", T.here or "green", T.command or "cyan"
    local posx,posy,chunkx,chunky,x,y = translateWilderness()
    cecho("Wilderness", "<"..grey..">-----[ Wilderness Coords ]----")
    cecho("Wilderness", "\n<"..grey..">-- Chunk: <"..white..">"..chunk)
    cecho("Wilderness", "<"..grey.."> : X:<"..white..">"..posx.."<"..grey.."> Y:<"..white..">"..posy.." <"..grey..">--\n")
    for k,v in pairsByKeys(wildernessExits) do
      local dir,dash = directionsTo(k)
      local here = (k == wildernessWhere)
      local name = "<" .. (here and green or white) .. ">" .. v.name
      if dir == "enter" then
        dir = "<"..green..">all around you!"
      else
        dir = "<"..grey..">to the <"..cyan..">" .. tostring(dir)
      end
      if here or (math.abs(posx-v.x)<displayRoomsWithin  and
                  math.abs(posy-v.y)<displayRoomsWithin) then
        cecho("Wilderness", "\n" .. name .. "<"..grey.."> is " .. dir)
      end -- if
    end-- for
  end-- if
end-- func

function translateWilderness(num)
  local info = gmcp.Room.Info
  local num = num or info.num
  local posx,posy,chunkx,chunky,x,y
  if info.ohmap then
    --wilderness rooms always have 6 digits for x and y, but can have
    --1, 2, or theoretically 3 digits for their chunk number
    chunk,x,y = string.match(num, "(.?.?.)(...)(...)")
    --4 chunks per row, so let's change the chunk number into a chunk position instead
    chunkx = chunk%4
    chunky = math.ceil(chunk/4)
    --set an actual x/y grid position based on our chunk and our current x/y
    posx = (chunkx-1)*250 + x 
    posy = ((chunky-1)*250 + y)*-1 --invert our y so grid math works right,
                                   --because Achaea y pos is top to bottom
  end
  return posx, posy, chunkx, chunky, x*1, y*1
end

local firstSpace, secondSpace = 25,30 