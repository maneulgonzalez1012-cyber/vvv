--[[
	NovaUI.Components — fachada única de la librería de componentes.

	La ventana no conoce a Controls ni a Inputs; pide por nombre a esta tabla.
	Agregar un componente es agregar una entrada acá y su implementación en
	el archivo de la familia correcta.
]]

local Controls = require(script.Controls)
local Inputs = require(script.Inputs)
local Display = require(script.Display)
local Tooltip = require(script.Tooltip)

local Components = {}

-- controles interactivos
Components.button = Controls.button
Components.toggle = Controls.toggle
Components.slider = Controls.slider
Components.keybind = Controls.keybind

-- inputs
Components.dropdown = Inputs.dropdown
Components.multiDropdown = Inputs.multiDropdown
Components.textbox = Inputs.textbox
Components.colorPicker = Inputs.colorPicker

-- display
Components.section = Display.section
Components.label = Display.label
Components.paragraph = Display.paragraph
Components.divider = Display.divider
Components.progressBar = Display.progressBar
Components.image = Display.image
Components.searchBar = Display.searchBar
Components.tooltip = Tooltip.attach
Components.tabs = Display.nestedTabs

return Components
