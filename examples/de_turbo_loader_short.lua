--[[
	de_turbo_loader_short.lua — la versión corta, para pegar y listo.

	La línea de abajo es todo lo que hace falta: Rayfield + motor + panel.
	Si algo falla no dice nada (por eso existe de_turbo_loader.lua, que sí
	avisa qué pasó):

		loadstring(game:HttpGet("https://sirius.menu/gen2"))();loadstring(game:HttpGet("https://raw.githubusercontent.com/maneulgonzalez1012-cyber/vvv/d641d4c/roblox/de_turbo.lua"))();loadstring(game:HttpGet("https://raw.githubusercontent.com/maneulgonzalez1012-cyber/vvv/d641d4c/examples/de_turbo_rayfield.lua"))()

	Sin el panel, solo el motor y los atajos:

		loadstring(game:HttpGet("https://raw.githubusercontent.com/maneulgonzalez1012-cyber/vvv/d641d4c/roblox/de_turbo.lua"))()

	Atajos: RightCtrl prende/apaga, RightAlt cambia de modo. Sin pedal no
	empuja. Al soltar el pedal, bajarte del auto o apagar el turbo, el
	auto vuelve a sus valores de fábrica.
]]

loadstring(game:HttpGet("https://raw.githubusercontent.com/maneulgonzalez1012-cyber/vvv/d641d4c/roblox/de_turbo.lua"))()
