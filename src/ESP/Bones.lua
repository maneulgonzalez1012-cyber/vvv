--[[
	ESP.Bones — esqueleto de los rigs de Roblox.

	No hay un "bone" en Roblox: el esqueleto son las partes del personaje y
	las líneas que las unen. Hay dos rigs estándar:

		R6  -> Head, Torso, Left/Right Arm, Left/Right Leg
		R15 -> Head, UpperTorso, LowerTorso, UpperArm/LowerArm/Hand,
		      UpperLeg/LowerLeg/Foot

	El módulo devuelve solo los pares que existen en el personaje, así que
	el mismo código sirve para rigs viejos, R15 y avatares custom.
]]

local Bones = {}

Bones.R6 = {
	{ "Head", "Torso" },
	{ "Torso", "Left Arm" },
	{ "Torso", "Right Arm" },
	{ "Torso", "Left Leg" },
	{ "Torso", "Right Leg" },
}

Bones.R15 = {
	{ "Head", "UpperTorso" },
	{ "UpperTorso", "LowerTorso" },
	{ "LowerTorso", "LeftUpperArm" },
	{ "LowerTorso", "RightUpperArm" },
	{ "LowerTorso", "LeftUpperLeg" },
	{ "LowerTorso", "RightUpperLeg" },
	{ "LeftUpperArm", "LeftLowerArm" },
	{ "LeftLowerArm", "LeftHand" },
	{ "RightUpperArm", "RightLowerArm" },
	{ "RightLowerArm", "RightHand" },
	{ "LeftUpperLeg", "LeftLowerLeg" },
	{ "LeftLowerLeg", "LeftFoot" },
	{ "RightUpperLeg", "RightLowerLeg" },
	{ "RightLowerLeg", "RightFoot" },
}

--[[
	¿El personaje usa R15?
]]
function Bones.isR15(character)
	return character ~= nil and character:FindFirstChild("UpperTorso") ~= nil
end

--[[
	Devuelve el mapa de links que corresponde al rig del personaje.
]]
function Bones.map(character)
	if Bones.isR15(character) then
		return Bones.R15
	end
	return Bones.R6
end

--[[
	Links reales del personaje: pares {parteA, parteB} que existen.

	Devuelve una tabla vacía si el personaje no tiene partes válidas.
]]
function Bones.links(character)
	local links = {}
	if not character then
		return links
	end

	for _, pair in ipairs(Bones.map(character)) do
		local from = character:FindFirstChild(pair[1])
		local to = character:FindFirstChild(pair[2])
		if from and to and from:IsA("BasePart") and to:IsA("BasePart") then
			table.insert(links, { from, to })
		end
	end

	return links
end

--[[
	Parte de la cabeza, o nil.
]]
function Bones.head(character)
	if not character then
		return nil
	end
	return character:FindFirstChild("Head")
end

return Bones
