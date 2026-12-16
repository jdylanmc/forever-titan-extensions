local addonName, ns = ...
local events = CreateFrame("Frame")

local function copy(value)
	if type(value) ~= "table" then return value end
	local result = {}
	for key, child in pairs(value) do result[key] = copy(child) end
	return result
end

local function import(db, legacy, keys)
	if db.legacyImported or type(legacy) ~= "table" then return end
	for _, key in ipairs(keys) do
		if db[key] == nil and type(legacy[key]) == "table" then db[key] = copy(legacy[key]) end
	end
	db.legacyImported = true
end

function ns.AnnouncementNotice(message)
	DEFAULT_CHAT_FRAME:AddMessage("Doctor's Titan Extensions: " .. message)
end

local function initialize()
	if ns.Ready then return end
	if type(DoctorsTitanExtensionsDB) ~= "table" then DoctorsTitanExtensionsDB = {} end
	if type(DoctorsTitanExtensionsCharacterDB) ~= "table" then DoctorsTitanExtensionsCharacterDB = {} end
	-- At login all enabled addons' SavedVariables have loaded, regardless of TOC order.
	import(DoctorsTitanExtensionsDB, ForeverMacroManagerDB, { "smartConsumables", "foodBuffs" })
	import(DoctorsTitanExtensionsCharacterDB, ForeverMacroManagerCharacterDB, { "specGear" })
	ns.Ready = true
	ns.AnnouncementConfig = DoctorsTitanExtensionsDB
	ns.InitializeSmartConsumables()
	ns.InitializeFoodBuffs()
	ns.InitializeSpecGear()
	ns.RegisterSettings()
end

events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", initialize)

SLASH_DOCTORSTITANEXTENSIONS1 = "/dte"
SlashCmdList.DOCTORSTITANEXTENSIONS = function()
	if ns.SettingsCategory then Settings.OpenToCategory(ns.SettingsCategory:GetID()) end
end

ns.AddonName = addonName
