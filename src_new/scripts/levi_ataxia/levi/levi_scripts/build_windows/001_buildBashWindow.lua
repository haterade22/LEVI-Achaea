--[[mudlet
type: script
name: buildBashWindow
hierarchy:
- Levi_Ataxia
- LEVI
- Levi  Scripts
- ZulahGUI - Saonji Edit
- zGUI Redux
- Build Windows
attributes:
  isActive: 'yes'
  isFolder: 'no'
packageName: ''
]]--

function zgui.buildBashWindow()
  zgui.bashWindowSize = zgui.bashWindowSize or 7
  zgui.bwindow = {}

  -- The window chrome of section 2 of the UI style manual. Read the style module here, at call time
  -- (misc_scripts/047 may not have loaded when this file does); the fallback is the same text.
  local S = ataxiagui and ataxiagui.style
  local C = S and S.CHROME or {
    adjLabelstyle = "background-color:rgba(0,0,0,235); border: 1px solid #404040;",
    lockStyle = "border: 1px solid #404040;",
    titleStyle = "color: gray; font-size: 8pt;",
    buttonstyle = [[QLabel{ border-radius: 4px; background-color: rgba(140,140,140,100%);}
                      QLabel::hover{ background-color: rgba(160,160,160,100%);}]],
  }

  --Create the enemy Adjustable
  zgui.bwindow.window = Adjustable.Container:new({
    name = "zgui.bwindow.window",
    x = 0, y = 0,
    width = "50%",
    height = "50%",
    adjLabelstyle = C.adjLabelstyle,
    buttonstyle = C.buttonstyle,
    titleText = "Bash Log",
    titleStyle = C.titleStyle,
    lockStyle = C.lockStyle,
    buttonFontSize = 10,
    buttonsize = 15,
  },main)
  zgui.bwindow.window:changeMenuStyle("dark")

  --Create the enemy container
  zgui.bwindow.container = Geyser.Container:new({
    name = "zgui.bwindow.back",
    x = 0, y = 0,
    width = "100%",
    height = "100%",        
  },zgui.bwindow.window)  

  --Create the enemy Console
  zgui.bwindow.console = Geyser.MiniConsole:new({
    name = "bashDisplay",
    x = 0, y = 0,
    autoWrap = true,
    width = "100%",
    height = "100%",
    color="black",
  },zgui.bwindow.container) 

  setFontSize("bashDisplay", zgui.bashWindowSize)
  --zgui.bwindow.window:setTitle("Basher Window","gray")
  zgui.bwindow.window:show()
  
  if not table.contains(zgui.modules, "buildBashWindow") then
    table.insert(zgui.modules, "buildBashWindow")
  end  
end