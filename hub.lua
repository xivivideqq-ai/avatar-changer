repeat task.wait() until game:IsLoaded()

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local InsertService = game:GetService("InsertService")
local MarketplaceService = game:GetService("MarketplaceService")
local AssetService = game:GetService("AssetService")
local UserInputService = game:GetService("UserInputService")
local Stats = game:GetService("Stats")
local HttpService = game:GetService("HttpService")
local CoreGui = game:GetService("CoreGui")

local player = Players.LocalPlayer
while not player do
    task.wait()
    player = Players.LocalPlayer
end
local camera = workspace.CurrentCamera

-- ==========================================
-- DEFAULT CATALOG
-- ==========================================
local Catalog = {
    Limited = {
        {Name = "Frozen Horns of the Frigid Planes", ID = 74891470},
        {Name = "Fiery Horns of the Netherworld", ID = 215718515},
        {Name = "Poisoned Horns of the Toxic Wasteland", ID = 1744060292},
        {Name = "Dominus Empyreus", ID = 21070012},
        {Name = "Dominus Frigidus", ID = 48545806},
        {Name = "Valkyrie Helm", ID = 1365767},
        {Name = "Violet Valkyrie", ID = 1402432199},
        {Name = "Clockwork Shades", ID = 11748356},
        {Name = "Blackvalk", ID = 124730194},
    },
    Accessories = {},
    Gears = {
        {Name = "Rainbow Periastron Omega", ID = 168141301},
        {Name = "Crimson Periastron Mu", ID = 99119240},
        {Name = "Chartreuse Periastron Gamma", ID = 80661504},
        {Name = "Azure Periastron Alpha", ID = 69499437},
        {Name = "Darkheart", ID = 16895215},
        {Name = "Venomshank", ID = 68539623},
        {Name = "Ghostwalker", ID = 37816777},
        {Name = "Rainbow Magic Carpet", ID = 225921000},
        {Name = "Gravity Coil", ID = 16688968},
        {Name = "Speed Coil", ID = 99119158},
    },
    Special = {
        {Name = "Korblox Right Leg", Key = "Korblox"},
        {Name = "Headless Head", Key = "Headless"},
    },
    Clothing = {
        {Name = "Black Adidas Hoodie (Shirt)", ID = 144076358},
        {Name = "Black Jeans (Pants)", ID = 144076760},
        {Name = "White Aesthetic Shirt", ID = 4047884046},
        {Name = "Black Ripped Jeans", ID = 398633812},
    }
}

-- ==========================================
-- SETTINGS & STORAGE
-- ==========================================
local SETTINGS_FILE = "VisualAvatarHub_Settings.json"
local CUSTOM_ITEMS_FILE = "VisualAvatarHub_CustomItems.json"
local ALL_CONFIGS_FILE = "VisualAvatarHub_AllConfigs.json"
local CustomItemsList = {}
local ToggleKeybind = Enum.KeyCode.L
local AutoLoadConfigName = nil
local isBindingKey = false

local hasFileSupport = (writefile ~= nil and readfile ~= nil and isfile ~= nil)

local function saveSettingsToDisk()
    if not hasFileSupport then return end
    pcall(function()
        writefile(SETTINGS_FILE, HttpService:JSONEncode({
            ToggleKey = ToggleKeybind.Name,
            AutoConfig = AutoLoadConfigName
        }))
    end)
end

local function loadSettingsFromDisk()
    if not hasFileSupport or not isfile(SETTINGS_FILE) then return end
    pcall(function()
        local raw = readfile(SETTINGS_FILE)
        local decoded = HttpService:JSONDecode(raw)
        if type(decoded) == "table" then
            if decoded.ToggleKey then
                local key = Enum.KeyCode[decoded.ToggleKey]
                if key then ToggleKeybind = key end
            end
            if decoded.AutoConfig and decoded.AutoConfig ~= "" then
                AutoLoadConfigName = decoded.AutoConfig
            end
        end
    end)
end

loadSettingsFromDisk()

local function saveCustomItemsToDisk()
    if not hasFileSupport then return end
    pcall(function()
        writefile(CUSTOM_ITEMS_FILE, HttpService:JSONEncode(CustomItemsList))
    end)
end

local function loadCustomItemsFromDisk()
    if not hasFileSupport or not isfile(CUSTOM_ITEMS_FILE) then return end
    pcall(function()
        local raw = readfile(CUSTOM_ITEMS_FILE)
        local decoded = HttpService:JSONDecode(raw)
        if type(decoded) == "table" then
            CustomItemsList = decoded
        end
    end)
end

loadCustomItemsFromDisk()

local renderTab

local function getTargetTab(itemType, isLimited)
    if isLimited then
        return "Limited"
    elseif itemType == "Accessory" then
        return "Accessories"
    elseif itemType == "Gear" then
        return "Gears"
    elseif itemType == "Shirt" or itemType == "Pants" then
        return "Clothing"
    else
        return "Body"
    end
end

local function addOrUpdateCustomItemAsync(id, itemType, customName, isLimited)
    for _, item in ipairs(CustomItemsList) do
        if item.ID == id then return end
    end

    local targetTab = getTargetTab(itemType, isLimited)

    local entry = {
        Name = customName or ("Loading #" .. tostring(id) .. "..."),
        ID = id,
        Type = itemType,
        Tab = targetTab
    }
    table.insert(CustomItemsList, 1, entry)
    saveCustomItemsToDisk()

    if not customName then
        task.spawn(function()
            local ok, info = pcall(function()
                return MarketplaceService:GetProductInfo(id)
            end)
            if ok and info then
                if info.Name then
                    entry.Name = info.Name
                else
                    entry.Name = "Item #" .. tostring(id)
                end
                local lim = (info.IsLimited == true) or (info.IsLimitedUnique == true)
                entry.Tab = getTargetTab(itemType, lim)
            else
                entry.Name = "Item #" .. tostring(id)
            end
            saveCustomItemsToDisk()
            if renderTab then renderTab() end
        end)
    end
end

local function removeCustomItem(id)
    for i, item in ipairs(CustomItemsList) do
        if item.ID == id then
            table.remove(CustomItemsList, i)
            break
        end
    end
    saveCustomItemsToDisk()
end

-- ==========================================
-- LOADOUT STATE & ORIGINAL BACKUP
-- ==========================================
local ActiveLoadout = {
    Accessories = {},
    AccessoryOffsets = {},
    Gears = {},
    BodyParts = {},
    Face = nil,
    Shirt = nil,
    Pants = nil,
    Korblox = false,
    Headless = false
}

local OriginalBodyBackup = {
    CharacterMeshes = {},
    HeadMesh = nil,
    HeadTransparency = 0,
    FaceTexture = nil,
    HadFace = false,
    SavedSurfaceAppearances = {}
}

local AssetCache = {}
local LoadingAssets = {}
local RenderedAccessories = {}
local ParsedBodyDataCache = {}
local LoadingBodyParts = {}
local rebuildLoadout

local function saveOriginalBodyBackup(character)
    table.clear(OriginalBodyBackup.SavedSurfaceAppearances)
    OriginalBodyBackup.HeadMesh = nil
    OriginalBodyBackup.FaceTexture = nil
    OriginalBodyBackup.HadFace = false

    for _, child in ipairs(character:GetChildren()) do
        if child:IsA("CharacterMesh") and not child:GetAttribute("HubBodyMesh") then
            OriginalBodyBackup.CharacterMeshes[child.BodyPart] = child:Clone()
        end
    end

    local humanoid = character:FindFirstChildOfClass("Humanoid")
    if humanoid and humanoid.RigType == Enum.HumanoidRigType.R6 then
        task.spawn(function()
            local ok, desc = pcall(function() return humanoid:GetAppliedDescription() end)
            if ok and desc then
                local bodyIds = {desc.Torso, desc.LeftArm, desc.RightArm, desc.LeftLeg, desc.RightLeg}
                for _, bId in ipairs(bodyIds) do
                    if bId and bId > 0 then
                        local okD, dummy = pcall(function()
                            return Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R6)
                        end)
                        if okD and dummy then
                            for _, cm in ipairs(dummy:GetChildren()) do
                                if cm:IsA("CharacterMesh") and not OriginalBodyBackup.CharacterMeshes[cm.BodyPart] then
                                    OriginalBodyBackup.CharacterMeshes[cm.BodyPart] = cm:Clone()
                                end
                            end
                            dummy:Destroy()
                        end
                        break
                    end
                end
            end
        end)
    end

    local head = character:FindFirstChild("Head")
    if head then
        OriginalBodyBackup.HeadTransparency = head.Transparency
        local hm = head:FindFirstChildOfClass("SpecialMesh")
        if hm and hm.Name ~= "HubDirectMesh" then
            OriginalBodyBackup.HeadMesh = hm:Clone()
        end
        local face = head:FindFirstChild("face") or head:FindFirstChildOfClass("Decal")
        if face then
            OriginalBodyBackup.HadFace = true
            OriginalBodyBackup.FaceTexture = face.Texture
        end
        for _, child in ipairs(head:GetChildren()) do
            if child:IsA("SurfaceAppearance") then
                table.insert(OriginalBodyBackup.SavedSurfaceAppearances, child:Clone())
            end
        end
    end
end

local function fetchRawAsset(id)
    local url = "rbxassetid://" .. tostring(id)
    local ok1, objs = pcall(function()
        return game:GetObjects(url)
    end)
    if ok1 and type(objs) == "table" and #objs > 0 then
        if #objs == 1 then
            local firstObj = table.unpack(objs, 1, 1)
            return firstObj
        else
            local folder = Instance.new("Folder")
            folder.Name = "AssetContainer_" .. tostring(id)
            for _, o in ipairs(objs) do
                o.Parent = folder
            end
            return folder
        end
    end

    local ok2, asset = pcall(function()
        return InsertService:LoadLocalAsset(url)
    end)
    if ok2 and asset then
        return asset
    end

    return nil
end
local function getAssetAsync(id, onLoaded)
id = tonumber(id)
if not id then return nil end
if AssetCache[id] then
if onLoaded then onLoaded(AssetCache[id]) end
return AssetCache[id]
end
if LoadingAssets[id] then return nil end
LoadingAssets[id] = true
task.spawn(function()
local asset = fetchRawAsset(id)
LoadingAssets[id] = nil
if asset then
AssetCache[id] = asset
if onLoaded then onLoaded(asset) end
if rebuildLoadout then rebuildLoadout() end
if renderTab then renderTab() end
else
if onLoaded then onLoaded(nil) end
end
end)
return nil
end
local function clearRenderedAccessories()
for _, data in ipairs(RenderedAccessories) do
if data.part then data.part:Destroy() end
end
table.clear(RenderedAccessories)
for _, obj in ipairs(camera:GetChildren()) do
if obj.Name == "HubVisualAcc" then
obj:Destroy()
end
end
end
-- ==========================================
-- ZERO-LAG BODY & BUNDLE ENGINE
-- ==========================================
local AssetTypeToDescProp = {
["17"] = "Head",
["27"] = "Torso",
["28"] = "RightArm",
["29"] = "LeftArm",
["30"] = "LeftLeg",
["31"] = "RightLeg",
["79"] = "Head",
}
local function getBodyDescProp(assetTypeId)
if not assetTypeId then return nil end
return AssetTypeToDescProp[tostring(assetTypeId)]
end
local BodyPartEnumToR6Name = {
[Enum.BodyPart.Head] = "Head",
[Enum.BodyPart.Torso] = "Torso",
[Enum.BodyPart.LeftArm] = "Left Arm",
[Enum.BodyPart.RightArm] = "Right Arm",
[Enum.BodyPart.LeftLeg] = "Left Leg",
[Enum.BodyPart.RightLeg] = "Right Leg",
}
local R15ToR6Map = {
["Head"] = "Head",
["UpperTorso"] = "Torso",
["LowerTorso"] = "Torso",
["LeftUpperArm"] = "Left Arm",
["LeftLowerArm"] = "Left Arm",
["LeftHand"] = "Left Arm",
["RightUpperArm"] = "Right Arm",
["RightLowerArm"] = "Right Arm",
["RightHand"] = "Right Arm",
["LeftUpperLeg"] = "Left Leg",
["LeftLowerLeg"] = "Left Leg",
["LeftFoot"] = "Left Leg",
["RightUpperLeg"] = "Right Leg",
["RightLowerLeg"] = "Right Leg",
["RightFoot"] = "Right Leg",
}
local NameToTargetPart = {
["head"] = "Head",
["torso"] = "Torso",
["uppertorso"] = "UpperTorso",
["lowertorso"] = "LowerTorso",
["leftarm"] = "Left Arm",
["leftupperarm"] = "LeftUpperArm",
["leftlowerarm"] = "LeftLowerArm",
["lefthand"] = "LeftHand",
["rightarm"] = "Right Arm",
["rightupperarm"] = "RightUpperArm",
["rightlowerarm"] = "RightLowerArm",
["righthand"] = "RightHand",
["leftleg"] = "Left Leg",
["leftupperleg"] = "LeftUpperLeg",
["leftlowerleg"] = "LeftLowerLeg",
["leftfoot"] = "LeftFoot",
["rightleg"] = "Right Leg",
["rightupperleg"] = "RightUpperLeg",
["rightlowerleg"] = "RightLowerLeg",
["rightfoot"] = "RightFoot",
}
local function formatAssetId(val)
if not val or val == 0 or val == "" then return "" end
local str = tostring(val)
if str:find("rbxassetid://") or str:find("http") then
return str
end
return "rbxassetid://" .. str
end
local function applyDirectSpecialMesh(character, partName, meshId, textureId, scale)
local part = character:FindFirstChild(partName)
if not part or not part:IsA("BasePart") then return end
if part:IsA("MeshPart") then
for _, child in ipairs(part:GetChildren()) do
if child:IsA("SurfaceAppearance") then
child:Destroy()
end
end
end
for _, v in ipairs(part:GetChildren()) do
if v:IsA("SpecialMesh") or v:IsA("CharacterMesh") then
v:Destroy()
end
end
for enumVal, name in pairs(BodyPartEnumToR6Name) do
if name == partName then
for _, cm in ipairs(character:GetChildren()) do
if cm:IsA("CharacterMesh") and cm.BodyPart == enumVal then
cm:Destroy()
end
end
end
end
local mesh = Instance.new("SpecialMesh")
mesh.Name = "HubDirectMesh"
mesh.MeshType = Enum.MeshType.FileMesh
mesh.MeshId = formatAssetId(meshId)
mesh.TextureId = formatAssetId(textureId)
mesh.Scale = scale or Vector3.new(1, 1, 1)
mesh.Parent = part
end
local function equipR6MeshData(character, data)
for _, oldCm in ipairs(character:GetChildren()) do
if oldCm:IsA("CharacterMesh") and oldCm.BodyPart == data.BodyPart then
oldCm:Destroy()
end
end
local r6PartName = BodyPartEnumToR6Name[data.BodyPart]
local part = r6PartName and character:FindFirstChild(r6PartName)
if part then
local dm = part:FindFirstChild("HubDirectMesh")
if dm then dm:Destroy() end
end
local cm = Instance.new("CharacterMesh")
cm.BodyPart = data.BodyPart
cm.MeshId = data.MeshId
cm.BaseTextureId = data.BaseTextureId
cm.OverlayTextureId = data.OverlayTextureId
cm:SetAttribute("HubBodyMesh", true)
cm.Parent = character
end
local function applyCachedBodyData(character, isR15, cached)
if not cached then return end
if not isR15 and cached.R6 then
for _, entry in ipairs(cached.R6) do
equipR6MeshData(character, entry)
end
elseif isR15 and cached.R15 then
for _, entry in ipairs(cached.R15) do
if character:FindFirstChild(entry.PartName) then
applyDirectSpecialMesh(character, entry.PartName, entry.MeshId, entry.TextureID, Vector3.new(1, 1, 1))
end
end
elseif cached.Special then
for _, entry in ipairs(cached.Special) do
local target = entry.TargetName
if not isR15 and R15ToR6Map[target] then
target = R15ToR6Map[target]
end
if character:FindFirstChild(target) then
applyDirectSpecialMesh(character, target, entry.MeshId, entry.TextureId, entry.Scale)
end
end
end
end
local function fetchAndCacheBodyPartAsync(assetId, onReady)
assetId = tonumber(assetId)
if not assetId then return end
if ParsedBodyDataCache[assetId] then
if onReady then onReady(ParsedBodyDataCache[assetId]) end
return
end
if LoadingBodyParts[assetId] then return end
LoadingBodyParts[assetId] = true
task.spawn(function()
local result = {R6 = {}, R15 = {}, Special = {}}
local okInfo, info = pcall(function()
return MarketplaceService:GetProductInfo(assetId)
end)
local propName = okInfo and info and getBodyDescProp(info.AssetTypeId)
if propName then
local okR6, dummyR6 = pcall(function()
local desc = Instance.new("HumanoidDescription")
desc[propName] = assetId
return Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R6)
end)
if okR6 and dummyR6 then
for _, cm in ipairs(dummyR6:GetChildren()) do
if cm:IsA("CharacterMesh") then
table.insert(result.R6, {
BodyPart = cm.BodyPart,
MeshId = cm.MeshId,
BaseTextureId = cm.BaseTextureId,
OverlayTextureId = cm.OverlayTextureId
})
end
end
dummyR6:Destroy()
end
local okR15, dummyR15 = pcall(function()
local desc = Instance.new("HumanoidDescription")
desc[propName] = assetId
return Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15)
end)
if okR15 and dummyR15 then
for _, dPart in ipairs(dummyR15:GetChildren()) do
if dPart:IsA("MeshPart") and dPart.MeshId ~= "" then
table.insert(result.R15, {
PartName = dPart.Name,
MeshId = dPart.MeshId,
TextureID = dPart.TextureID
})
end
end
dummyR15:Destroy()
end
end
if #result.R6 == 0 and #result.R15 == 0 then
local raw = fetchRawAsset(assetId)
if raw then
local allItems = {raw}
for _, desc in ipairs(raw:GetDescendants()) do
table.insert(allItems, desc)
end
for _, obj in ipairs(allItems) do
if obj:IsA("CharacterMesh") then
table.insert(result.R6, {
BodyPart = obj.BodyPart,
MeshId = obj.MeshId,
BaseTextureId = obj.BaseTextureId,
OverlayTextureId = obj.OverlayTextureId
})
elseif obj:IsA("MeshPart") and obj.MeshId ~= "" then
table.insert(result.R15, {
PartName = obj.Name,
MeshId = obj.MeshId,
TextureID = obj.TextureID
})
elseif obj:IsA("SpecialMesh") and obj.MeshId ~= "" then
local pName = obj.Parent and obj.Parent.Name or "Head"
local target = NameToTargetPart[pName:lower():gsub("%s+", "")] or "Head"
table.insert(result.Special, {
TargetName = target,
MeshId = obj.MeshId,
TextureId = obj.TextureId,
Scale = obj.Scale
})
end
end
end
end
LoadingBodyParts[assetId] = nil
ParsedBodyDataCache[assetId] = result
if onReady then onReady(result) end
if rebuildLoadout then rebuildLoadout() end
if renderTab then renderTab() end
end)
end
local function updateAllBodyModifications(character)
local head = character:FindFirstChild("Head")
local humanoid = character:FindFirstChildOfClass("Humanoid")
if not head or not humanoid then return end
local isR15 = (humanoid.RigType == Enum.HumanoidRigType.R15)
for _, part in ipairs(character:GetChildren()) do
if part:IsA("BasePart") then
local dm = part:FindFirstChild("HubDirectMesh")
if dm then dm:Destroy() end
end
end
for _, child in ipairs(character:GetChildren()) do
if child:IsA("CharacterMesh") and child:GetAttribute("HubBodyMesh") then
child:Destroy()
end
end
for bodyPartEnum, origCM in pairs(OriginalBodyBackup.CharacterMeshes) do
local hasMesh = false
for _, child in ipairs(character:GetChildren()) do
if child:IsA("CharacterMesh") and child.BodyPart == bodyPartEnum then
hasMesh = true
break
end
end
if not hasMesh then
origCM:Clone().Parent = character
end
end
head.Transparency = OriginalBodyBackup.HeadTransparency
if OriginalBodyBackup.HeadMesh and not head:IsA("MeshPart") then
local hm = head:FindFirstChildOfClass("SpecialMesh")
if not hm then
OriginalBodyBackup.HeadMesh:Clone().Parent = head
else
hm.MeshId = OriginalBodyBackup.HeadMesh.MeshId
hm.TextureId = OriginalBodyBackup.HeadMesh.TextureId
hm.Scale = OriginalBodyBackup.HeadMesh.Scale
end
end
for id, enabled in pairs(ActiveLoadout.BodyParts) do
if enabled then
local cached = ParsedBodyDataCache[id]
if cached then
applyCachedBodyData(character, isR15, cached)
else
fetchAndCacheBodyPartAsync(id)
end
end
end
if ActiveLoadout.Korblox then
if isR15 then
applyDirectSpecialMesh(character, "RightUpperLeg", "101851696", "101851254", Vector3.new(1, 1, 1))
applyDirectSpecialMesh(character, "RightLowerLeg", "1095708", "", Vector3.new(0.001, 0.001, 0.001))
applyDirectSpecialMesh(character, "RightFoot", "1095708", "", Vector3.new(0.001, 0.001, 0.001))
else
applyDirectSpecialMesh(character, "Right Leg", "101851696", "101851254", Vector3.new(1, 1, 1))
end
end
if ActiveLoadout.Face then
local faceAsset = getAssetAsync(ActiveLoadout.Face)
if faceAsset then
local decal = faceAsset:IsA("Decal") and faceAsset or faceAsset:FindFirstChildWhichIsA("Decal", true)
if decal then
for _, child in ipairs(head:GetChildren()) do
if child:IsA("SurfaceAppearance") or child:IsA("Decal") then
child:Destroy()
end
end
local newFace = Instance.new("Decal")
newFace.Name = "face"
newFace.Face = Enum.NormalId.Front
newFace.Texture = decal.Texture
newFace.Parent = head
end
end
else
local curFace = head:FindFirstChild("face") or head:FindFirstChildOfClass("Decal")
if OriginalBodyBackup.HadFace and OriginalBodyBackup.FaceTexture then
if curFace then
curFace.Texture = OriginalBodyBackup.FaceTexture
else
local f = Instance.new("Decal")
f.Name = "face"
f.Face = Enum.NormalId.Front
f.Texture = OriginalBodyBackup.FaceTexture
f.Parent = head
end
else
if curFace then curFace:Destroy() end
end
if #OriginalBodyBackup.SavedSurfaceAppearances > 0 and not head:FindFirstChildOfClass("SurfaceAppearance") then
for _, sa in ipairs(OriginalBodyBackup.SavedSurfaceAppearances) do
sa:Clone().Parent = head
end
end
end
if ActiveLoadout.Headless then
head.Transparency = 1
head.CanCollide = false
local face = head:FindFirstChildOfClass("Decal")
if face then face:Destroy() end
applyDirectSpecialMesh(character, "Head", "1095708", "", Vector3.new(0.001, 0.001, 0.001))
end
end
local function updateClothingState(character)
for _, child in ipairs(character:GetChildren()) do
if child.Name == "HubCustomShirt" or child.Name == "HubCustomPants" then
child:Destroy()
end
end
local origShirt = character:FindFirstChildOfClass("Shirt")
if ActiveLoadout.Shirt then
local asset = getAssetAsync(ActiveLoadout.Shirt)
local shirtObj = asset and (asset:IsA("Shirt") and asset or asset:FindFirstChildWhichIsA("Shirt", true))
if shirtObj then
if origShirt then
if origShirt:GetAttribute("OrigTemplate") == nil then
origShirt:SetAttribute("OrigTemplate", origShirt.ShirtTemplate)
end
origShirt.ShirtTemplate = shirtObj.ShirtTemplate
else
local newS = Instance.new("Shirt")
newS.Name = "HubCustomShirt"
newS.ShirtTemplate = shirtObj.ShirtTemplate
newS.Parent = character
end
end
else
if origShirt and origShirt:GetAttribute("OrigTemplate") ~= nil then
origShirt.ShirtTemplate = origShirt:GetAttribute("OrigTemplate")
origShirt:SetAttribute("OrigTemplate", nil)
end
end
local origPants = character:FindFirstChildOfClass("Pants")
if ActiveLoadout.Pants then
local asset = getAssetAsync(ActiveLoadout.Pants)
local pantsObj = asset and (asset:IsA("Pants") and asset or asset:FindFirstChildWhichIsA("Pants", true))
if pantsObj then
if origPants then
if origPants:GetAttribute("OrigTemplate") == nil then
origPants:SetAttribute("OrigTemplate", origPants.PantsTemplate)
end
origPants.PantsTemplate = pantsObj.PantsTemplate
else
local newP = Instance.new("Pants")
newP.Name = "HubCustomPants"
newP.PantsTemplate = pantsObj.PantsTemplate
newP.Parent = character
end
end
else
if origPants and origPants:GetAttribute("OrigTemplate") ~= nil then
origPants.PantsTemplate = origPants:GetAttribute("OrigTemplate")
origPants:SetAttribute("OrigTemplate", nil)
end
end
end
local function updateGearsState(character)
local backpack = player:FindFirstChildOfClass("Backpack")
if backpack then
for _, tool in ipairs(backpack:GetChildren()) do
if tool:IsA("Tool") and tool:GetAttribute("HubGear") then
tool:Destroy()
end
end
end
for _, tool in ipairs(character:GetChildren()) do
if tool:IsA("Tool") and tool:GetAttribute("HubGear") then
tool:Destroy()
end
end
if not backpack then return end
for id, enabled in pairs(ActiveLoadout.Gears) do
if enabled then
local asset = getAssetAsync(id)
local toolObj = asset and (asset:IsA("Tool") and asset or asset:FindFirstChildWhichIsA("Tool", true))
if toolObj then
local gearClone = toolObj:Clone()
gearClone:SetAttribute("HubGear", true)
for _, desc in ipairs(gearClone:GetDescendants()) do
if desc:IsA("BasePart") then
desc.Anchored = false
desc.CanCollide = false
desc.Massless = true
end
end
gearClone.Parent = backpack
end
end
end
end
local function applyAccessoryObject(character, humanoid, obj, itemId)
local acc = (obj:IsA("Accessory") or obj:IsA("Hat")) and obj or obj:FindFirstChildWhichIsA("Accessory", true) or obj:FindFirstChildWhichIsA("Hat", true)
if acc then
local handle = acc:FindFirstChild("Handle")
if handle then
local clone = handle:Clone()
clone.Name = "HubVisualAcc"
clone.Anchored = true
clone.CanCollide = false
clone.CastShadow = false
clone.Parent = camera
local accAtt = clone:FindFirstChildOfClass("Attachment")
local attName = accAtt and accAtt.Name or "HatAttachment"
local offset = accAtt and accAtt.CFrame:Inverse() or CFrame.new(0, 0, 0)
if ActiveLoadout.AccessoryOffsets[itemId] == nil then
if attName == "HatAttachment" or attName == "HairAttachment" then
ActiveLoadout.AccessoryOffsets[itemId] = -0.25
else
ActiveLoadout.AccessoryOffsets[itemId] = 0
end
end
table.insert(RenderedAccessories, {
id = itemId,
part = clone,
attName = attName,
offset = offset
})
end
end
end
rebuildLoadout = function()
local char = player.Character
if not char then return end
local humanoid = char:FindFirstChildOfClass("Humanoid")
if not humanoid then return end
clearRenderedAccessories()
for id, enabled in pairs(ActiveLoadout.Accessories) do
if enabled then
local asset = getAssetAsync(id)
if asset then applyAccessoryObject(char, humanoid, asset, id) end
end
end
updateAllBodyModifications(char)
updateClothingState(char)
updateGearsState(char)
end
local function findPartWithAttachment(character, attName)
for _, part in ipairs(character:GetChildren()) do
if part:IsA("BasePart") then
local att = part:FindFirstChild(attName)
if att then return part, att end
end
end
return nil, nil
end
RunService.RenderStepped:Connect(function()
local char = player.Character
if not char then return end
for _, data in ipairs(RenderedAccessories) do
local bodyPart, bodyAtt = findPartWithAttachment(char, data.attName)
if bodyPart and bodyAtt then
local yVal = ActiveLoadout.AccessoryOffsets[data.id] or 0
data.part.CFrame = (bodyPart.CFrame * bodyAtt.CFrame * CFrame.new(0, yVal, 0)) * data.offset
data.part.Transparency = 0
else
data.part.Transparency = 1
end
end
end)
-- ==========================================
-- CONFIG SYSTEM (SINGLE-FILE + AUTO-LOAD)
-- ==========================================
local SavedConfigsMap = {}
local function loadAllConfigsFromDisk()
if not hasFileSupport or not isfile(ALL_CONFIGS_FILE) then return end
pcall(function()
local raw = readfile(ALL_CONFIGS_FILE)
local decoded = HttpService:JSONDecode(raw)
if type(decoded) == "table" then
SavedConfigsMap = decoded
end
end)
end
local function saveAllConfigsToDisk()
if not hasFileSupport then return end
pcall(function()
writefile(ALL_CONFIGS_FILE, HttpService:JSONEncode(SavedConfigsMap))
end)
end
loadAllConfigsFromDisk()
local function saveConfig(name)
name = tostring(name or ""):gsub("[^%w_%-%s]", ""):match("^%s*(.-)%s*$")
if not name or name == "" then return false end
local accStr, offStr, gearStr, bodyStr = {}, {}, {}, {}
for k, v in pairs(ActiveLoadout.Accessories) do if v then accStr[tostring(k)] = true end end
for k, v in pairs(ActiveLoadout.AccessoryOffsets) do offStr[tostring(k)] = v end
for k, v in pairs(ActiveLoadout.Gears) do if v then gearStr[tostring(k)] = true end end
for k, v in pairs(ActiveLoadout.BodyParts) do if v then bodyStr[tostring(k)] = true end end
SavedConfigsMap[name] = {
Accessories = accStr,
AccessoryOffsets = offStr,
Gears = gearStr,
BodyParts = bodyStr,
Face = ActiveLoadout.Face,
Shirt = ActiveLoadout.Shirt,
Pants = ActiveLoadout.Pants,
Korblox = ActiveLoadout.Korblox,
Headless = ActiveLoadout.Headless
}
saveAllConfigsToDisk()
return true
end
local function loadConfig(name)
if not name or name == "" then return false end
local decoded = SavedConfigsMap[name]
if type(decoded) ~= "table" then return false end
table.clear(ActiveLoadout.Accessories)
table.clear(ActiveLoadout.AccessoryOffsets)
table.clear(ActiveLoadout.Gears)
table.clear(ActiveLoadout.BodyParts)
if decoded.Accessories then
for k, v in pairs(decoded.Accessories) do if v then ActiveLoadout.Accessories[tonumber(k)] = true end end
end
if decoded.AccessoryOffsets then
for k, v in pairs(decoded.AccessoryOffsets) do ActiveLoadout.AccessoryOffsets[tonumber(k)] = tonumber(v) end
end
if decoded.Gears then
for k, v in pairs(decoded.Gears) do if v then ActiveLoadout.Gears[tonumber(k)] = true end end
end
if decoded.BodyParts then
for k, v in pairs(decoded.BodyParts) do if v then ActiveLoadout.BodyParts[tonumber(k)] = true end end
end
ActiveLoadout.Face = decoded.Face
ActiveLoadout.Shirt = decoded.Shirt
ActiveLoadout.Pants = decoded.Pants
ActiveLoadout.Korblox = decoded.Korblox == true
ActiveLoadout.Headless = decoded.Headless == true
rebuildLoadout()
return true
end
local function deleteConfig(name)
SavedConfigsMap[name] = nil
if AutoLoadConfigName == name then
AutoLoadConfigName = nil
saveSettingsToDisk()
end
saveAllConfigsToDisk()
end
local function getSavedConfigNames()
local list = {}
for name, _ in pairs(SavedConfigsMap) do
table.insert(list, name)
end
table.sort(list)
return list
end
if AutoLoadConfigName then
loadConfig(AutoLoadConfigName)
end
for _, item in ipairs(CustomItemsList) do
if item.Type == "BodyPart" then
fetchAndCacheBodyPartAsync(item.ID)
end
end
local function onCharacterReady(char)
if not player:HasAppearanceLoaded() then
player.CharacterAppearanceLoaded:Wait()
end
task.wait(0.35)
saveOriginalBodyBackup(char)
rebuildLoadout()
task.delay(1, function()
if player.Character == char then
saveOriginalBodyBackup(char)
rebuildLoadout()
end
end)
end
if player.Character then
task.spawn(onCharacterReady, player.Character)
end
player.CharacterAdded:Connect(onCharacterReady)
-- ==========================================
-- DASHBOARD UI
-- ==========================================
local Theme = {
WindowBg = Color3.fromRGB(16, 16, 19),
TitleBarBg = Color3.fromRGB(20, 20, 24),
NavBarBg = Color3.fromRGB(24, 24, 29),
TabActiveBg = Color3.fromRGB(36, 36, 43),
CardBg = Color3.fromRGB(23, 23, 27),
CardActiveBg = Color3.fromRGB(31, 31, 37),
InputBg = Color3.fromRGB(13, 13, 16),
Border = Color3.fromRGB(42, 42, 49),
BorderActive = Color3.fromRGB(125, 125, 140),
TextPrimary = Color3.fromRGB(240, 240, 245),
TextMuted = Color3.fromRGB(135, 135, 146),
AccentOrange = Color3.fromRGB(220, 150, 75),
AccentGreen = Color3.fromRGB(75, 185, 115),
BtnPrimary = Color3.fromRGB(44, 44, 52),
BtnActive = Color3.fromRGB(235, 235, 240),
DangerBg = Color3.fromRGB(38, 22, 25),
DangerText = Color3.fromRGB(240, 95, 100)
}
local guiParent = (gethui and gethui()) or CoreGui
local oldGui = guiParent:FindFirstChild("DashboardAvatarHub")
if oldGui then oldGui:Destroy() end
local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "DashboardAvatarHub"
ScreenGui.ResetOnSpawn = false
ScreenGui.Parent = guiParent
local MainFrame = Instance.new("Frame")
MainFrame.Size = UDim2.new(0, 710, 0, 460)
MainFrame.Position = UDim2.new(0.5, -355, 0.5, -230)
MainFrame.BackgroundColor3 = Theme.WindowBg
MainFrame.BorderSizePixel = 0
MainFrame.Visible = false
MainFrame.ClipsDescendants = true
MainFrame.Parent = ScreenGui
Instance.new("UICorner", MainFrame).CornerRadius = UDim.new(0, 11)
local MainStroke = Instance.new("UIStroke", MainFrame)
MainStroke.Color = Theme.Border
MainStroke.Thickness = 1.2
-- 1. TOP WINDOW HEADER
local TitleBar = Instance.new("Frame")
TitleBar.Size = UDim2.new(1, 0, 0, 34)
TitleBar.BackgroundColor3 = Theme.TitleBarBg
TitleBar.BorderSizePixel = 0
TitleBar.Parent = MainFrame
Instance.new("UICorner", TitleBar).CornerRadius = UDim.new(0, 11)
local TitleBottomPatch = Instance.new("Frame")
TitleBottomPatch.Size = UDim2.new(1, 0, 0, 12)
TitleBottomPatch.Position = UDim2.new(0, 0, 1, -12)
TitleBottomPatch.BackgroundColor3 = Theme.TitleBarBg
TitleBottomPatch.BorderSizePixel = 0
TitleBottomPatch.Parent = TitleBar
local TitleDivider = Instance.new("Frame")
TitleDivider.Size = UDim2.new(1, 0, 0, 1)
TitleDivider.Position = UDim2.new(0, 0, 1, 0)
TitleDivider.BackgroundColor3 = Theme.Border
TitleDivider.BorderSizePixel = 0
TitleDivider.ZIndex = 3
TitleDivider.Parent = TitleBar
local CloudImg = Instance.new("ImageLabel")
CloudImg.Size = UDim2.new(0, 20, 0, 20)
CloudImg.Position = UDim2.new(0, 12, 0.5, -10)
CloudImg.BackgroundTransparency = 1
CloudImg.Image = "rbxassetid://6031302918"
CloudImg.ImageColor3 = Color3.fromRGB(235, 235, 242)
CloudImg.ScaleType = Enum.ScaleType.Fit
CloudImg.ZIndex = 4
CloudImg.Parent = TitleBar
local LOGO_URL = "githubusercontent.com"
local LogoImg = Instance.new("ImageLabel")
LogoImg.Size = UDim2.new(0, 22, 0, 22)
LogoImg.Position = UDim2.new(0.5, -11, 0.5, -11)
LogoImg.BackgroundTransparency = 1
LogoImg.ScaleType = Enum.ScaleType.Fit
LogoImg.ZIndex = 4
LogoImg.Parent = TitleBar
local FallbackLogo = Instance.new("TextLabel")
FallbackLogo.Size = UDim2.new(1, 0, 1, 0)
FallbackLogo.BackgroundTransparency = 1
FallbackLogo.Text = "A"
FallbackLogo.TextColor3 = Color3.fromRGB(245, 245, 250)
FallbackLogo.Font = Enum.Font.GothamBlack
FallbackLogo.TextSize = 16
FallbackLogo.ZIndex = 4
FallbackLogo.Parent = LogoImg
task.spawn(function()
if getcustomasset and writefile then
local fileName = "AvatarHub_Logo_v4.png"
local ok, imgData = pcall(function()
return game:HttpGet(LOGO_URL)
end)
if ok and imgData and #imgData > 200 then
writefile(fileName, imgData)
LogoImg.Image = getcustomasset(fileName)
FallbackLogo.Visible = false
end
end
end)
local CloseBtn = Instance.new("TextButton")
CloseBtn.Size = UDim2.new(0, 20, 0, 20)
CloseBtn.Position = UDim2.new(1, -28, 0.5, -10)
CloseBtn.BackgroundTransparency = 1
CloseBtn.Text = ""
CloseBtn.ZIndex = 3
CloseBtn.Parent = TitleBar
local Line1 = Instance.new("Frame")
Line1.Size = UDim2.new(0, 11, 0, 2)
Line1.Position = UDim2.new(0.5, -5, 0.5, -1)
Line1.Rotation = 45
Line1.BackgroundColor3 = Color3.fromRGB(220, 220, 228)
Line1.BorderSizePixel = 0
Line1.ZIndex = 4
Line1.Parent = CloseBtn
Instance.new("UICorner", Line1).CornerRadius = UDim.new(1, 0)
local Line2 = Instance.new("Frame")
Line2.Size = UDim2.new(0, 11, 0, 2)
Line2.Position = UDim2.new(0.5, -5, 0.5, -1)
Line2.Rotation = -45
Line2.BackgroundColor3 = Color3.fromRGB(220, 220, 228)
Line2.BorderSizePixel = 0
Line2.ZIndex = 4
Line2.Parent = CloseBtn
Instance.new("UICorner", Line2).CornerRadius = UDim.new(1, 0)
CloseBtn.MouseButton1Click:Connect(function()
MainFrame.Visible = false
end)
-- 2. NAVIGATION TAB BAR
local NavBar = Instance.new("Frame")
NavBar.Size = UDim2.new(1, 0, 0, 40)
NavBar.Position = UDim2.new(0, 0, 0, 35)
NavBar.BackgroundColor3 = Theme.NavBarBg
NavBar.BorderSizePixel = 0
NavBar.Parent = MainFrame
local NavDivider = Instance.new("Frame")
NavDivider.Size = UDim2.new(1, 0, 0, 1)
NavDivider.Position = UDim2.new(0, 0, 1, 0)
NavDivider.BackgroundColor3 = Theme.Border
NavDivider.BorderSizePixel = 0
NavDivider.Parent = NavBar
local TabStrip = Instance.new("Frame")
TabStrip.Size = UDim2.new(1, -155, 1, 0)
TabStrip.Position = UDim2.new(0, 12, 0, 0)
TabStrip.BackgroundTransparency = 1
TabStrip.Parent = NavBar
local TabLayout = Instance.new("UIListLayout")
TabLayout.FillDirection = Enum.FillDirection.Horizontal
TabLayout.VerticalAlignment = Enum.VerticalAlignment.Center
TabLayout.Padding = UDim.new(0, 4)
TabLayout.Parent = TabStrip
local ProfileBox = Instance.new("Frame")
ProfileBox.Size = UDim2.new(0, 130, 0, 28)
ProfileBox.Position = UDim2.new(1, -142, 0.5, -14)
ProfileBox.BackgroundColor3 = Theme.WindowBg
ProfileBox.BorderSizePixel = 0
ProfileBox.Parent = NavBar
Instance.new("UICorner", ProfileBox).CornerRadius = UDim.new(0, 6)
Instance.new("UIStroke", ProfileBox).Color = Theme.Border
local AvatarImg = Instance.new("ImageLabel")
AvatarImg.Size = UDim2.new(0, 20, 0, 20)
AvatarImg.Position = UDim2.new(0, 5, 0.5, -10)
AvatarImg.BackgroundColor3 = Theme.TabActiveBg
AvatarImg.Parent = ProfileBox
Instance.new("UICorner", AvatarImg).CornerRadius = UDim.new(1, 0)
task.spawn(function()
local ok, thumb = pcall(function()
return Players:GetUserThumbnailAsync(player.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size48x48)
end)
if ok and thumb then
AvatarImg.Image = thumb
end
end)
local UserLbl = Instance.new("TextLabel")
UserLbl.Size = UDim2.new(1, -32, 1, 0)
UserLbl.Position = UDim2.new(0, 30, 0, 0)
UserLbl.BackgroundTransparency = 1
UserLbl.Text = player.Name
UserLbl.TextColor3 = Theme.TextPrimary
UserLbl.Font = Enum.Font.GothamMedium
UserLbl.TextSize = 11
UserLbl.TextXAlignment = Enum.TextXAlignment.Left
UserLbl.TextTruncate = Enum.TextTruncate.AtEnd
UserLbl.Parent = ProfileBox
-- 3. SUBHEADER & INPUT BAR
local ActionBar = Instance.new("Frame")
ActionBar.Size = UDim2.new(1, -28, 0, 32)
ActionBar.Position = UDim2.new(0, 14, 0, 84)
ActionBar.BackgroundTransparency = 1
ActionBar.Parent = MainFrame
local SectionHeader = Instance.new("TextLabel")
SectionHeader.Size = UDim2.new(0, 180, 1, 0)
SectionHeader.BackgroundTransparency = 1
SectionHeader.Text = "LIMITED ACCESSORIES"
SectionHeader.TextColor3 = Theme.TextMuted
SectionHeader.Font = Enum.Font.GothamBold
SectionHeader.TextSize = 11
SectionHeader.TextXAlignment = Enum.TextXAlignment.Left
SectionHeader.Parent = ActionBar
local IdInput = Instance.new("TextBox")
IdInput.Size = UDim2.new(1, -276, 1, 0)
IdInput.Position = UDim2.new(0, 184, 0, 0)
IdInput.BackgroundColor3 = Theme.InputBg
IdInput.PlaceholderText = "Enter Asset, Bundle, Body Part or Face ID..."
IdInput.PlaceholderColor3 = Theme.TextMuted
IdInput.Text = ""
IdInput.TextColor3 = Theme.TextPrimary
IdInput.Font = Enum.Font.GothamMedium
IdInput.TextSize = 11
IdInput.ClearTextOnFocus = false
IdInput.Parent = ActionBar
Instance.new("UICorner", IdInput).CornerRadius = UDim.new(0, 6)
Instance.new("UIStroke", IdInput).Color = Theme.Border
local ApplyIdBtn = Instance.new("TextButton")
ApplyIdBtn.Size = UDim2.new(0, 84, 1, 0)
ApplyIdBtn.Position = UDim2.new(1, -84, 0, 0)
ApplyIdBtn.BackgroundColor3 = Theme.TabActiveBg
ApplyIdBtn.Text = "Equip ID"
ApplyIdBtn.TextColor3 = Theme.TextPrimary
ApplyIdBtn.Font = Enum.Font.GothamBold
ApplyIdBtn.TextSize = 11
ApplyIdBtn.Parent = ActionBar
Instance.new("UICorner", ApplyIdBtn).CornerRadius = UDim.new(0, 6)
Instance.new("UIStroke", ApplyIdBtn).Color = Theme.BorderActive
-- 4. MAIN SCROLL AREA
local ContentScroll = Instance.new("ScrollingFrame")
ContentScroll.Size = UDim2.new(1, -28, 1, -164)
ContentScroll.Position = UDim2.new(0, 14, 0, 124)
ContentScroll.BackgroundTransparency = 1
ContentScroll.BorderSizePixel = 0
ContentScroll.ScrollBarThickness = 2
ContentScroll.ScrollBarImageColor3 = Theme.BorderActive
ContentScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
ContentScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
ContentScroll.Parent = MainFrame
local ContentLayout = Instance.new("UIListLayout")
ContentLayout.Padding = UDim.new(0, 6)
ContentLayout.Parent = ContentScroll
local ContentPad = Instance.new("UIPadding")
ContentPad.PaddingBottom = UDim.new(0, 6)
ContentPad.PaddingTop = UDim.new(0, 1)
ContentPad.PaddingLeft = UDim.new(0, 1)
ContentPad.PaddingRight = UDim.new(0, 4)
ContentPad.Parent = ContentScroll
-- 5. BOTTOM STATUS BAR
local BottomBar = Instance.new("Frame")
BottomBar.Size = UDim2.new(1, 0, 0, 32)
BottomBar.Position = UDim2.new(0, 0, 1, -32)
BottomBar.BackgroundColor3 = Theme.TitleBarBg
BottomBar.BorderSizePixel = 0
BottomBar.Parent = MainFrame
Instance.new("UICorner", BottomBar).CornerRadius = UDim.new(0, 11)
local BottomTopPatch = Instance.new("Frame")
BottomTopPatch.Size = UDim2.new(1, 0, 0, 12)
BottomTopPatch.Position = UDim2.new(0, 0, 0, 0)
BottomTopPatch.BackgroundColor3 = Theme.TitleBarBg
BottomTopPatch.BorderSizePixel = 0
BottomTopPatch.Parent = BottomBar
local BottomLine = Instance.new("Frame")
BottomLine.Size = UDim2.new(1, 0, 0, 1)
BottomLine.BackgroundColor3 = Theme.Border
BottomLine.BorderSizePixel = 0
BottomLine.ZIndex = 3
BottomLine.Parent = BottomBar
local StatsLbl = Instance.new("TextLabel")
StatsLbl.Size = UDim2.new(0, 320, 1, 0)
StatsLbl.Position = UDim2.new(0, 14, 0, 0)
StatsLbl.BackgroundTransparency = 1
StatsLbl.Text = "Avg. Ping: 0 ms   FPS: 60   Version: 2.0.2"
StatsLbl.TextColor3 = Theme.TextMuted
StatsLbl.Font = Enum.Font.GothamMedium
StatsLbl.TextSize = 10
StatsLbl.TextXAlignment = Enum.TextXAlignment.Left
StatsLbl.ZIndex = 3
StatsLbl.Parent = BottomBar
task.spawn(function()
local frames = 0
local lastTick = tick()
RunService.RenderStepped:Connect(function()
frames = frames + 1
local now = tick()
if now - lastTick >= 1 then
local fps = math.floor(frames / (now - lastTick) + 0.5)
frames = 0
lastTick = now
local ping = 0
pcall(function()
ping = math.floor(Stats.Network.ServerStatsItem["Data Ping"]:GetValue())
end)
StatsLbl.Text = string.format("Avg. Ping: %d ms   FPS: %d   Version: 2.0.2", ping, fps)
end
end)
end)
local BindBtn = Instance.new("TextButton")
BindBtn.Size = UDim2.new(0, 100, 0, 20)
BindBtn.Position = UDim2.new(1, -206, 0.5, -10)
BindBtn.BackgroundColor3 = Theme.WindowBg
BindBtn.Text = "Bind: " .. ToggleKeybind.Name
BindBtn.TextColor3 = Theme.TextPrimary
BindBtn.Font = Enum.Font.GothamSemibold
BindBtn.TextSize = 10
BindBtn.ZIndex = 3
BindBtn.Parent = BottomBar
Instance.new("UICorner", BindBtn).CornerRadius = UDim.new(0, 5)
Instance.new("UIStroke", BindBtn).Color = Theme.Border
BindBtn.MouseButton1Click:Connect(function()
if isBindingKey then return end
isBindingKey = true
BindBtn.Text = "Press key..."
BindBtn.TextColor3 = Theme.AccentOrange
end)
UserInputService.InputBegan:Connect(function(input, gameProcessed)
if input.UserInputType ~= Enum.UserInputType.Keyboard then return end
if isBindingKey then
if input.KeyCode ~= Enum.KeyCode.Unknown then
ToggleKeybind = input.KeyCode
saveSettingsToDisk()
end
isBindingKey = false
BindBtn.Text = "Bind: " .. ToggleKeybind.Name
BindBtn.TextColor3 = Theme.TextPrimary
return
end
if not gameProcessed and input.KeyCode == ToggleKeybind then
MainFrame.Visible = not MainFrame.Visible
end
end)
local ResetBtn = Instance.new("TextButton")
ResetBtn.Size = UDim2.new(0, 88, 0, 20)
ResetBtn.Position = UDim2.new(1, -98, 0.5, -10)
ResetBtn.BackgroundColor3 = Theme.DangerBg
ResetBtn.Text = "Reset Avatar"
ResetBtn.TextColor3 = Theme.DangerText
ResetBtn.Font = Enum.Font.GothamBold
ResetBtn.TextSize = 10
ResetBtn.ZIndex = 3
ResetBtn.Parent = BottomBar
Instance.new("UICorner", ResetBtn).CornerRadius = UDim.new(0, 5)
Instance.new("UIStroke", ResetBtn).Color = Color3.fromRGB(85, 35, 38)
local currentTab = "Limited"
ResetBtn.MouseButton1Click:Connect(function()
table.clear(ActiveLoadout.Accessories)
table.clear(ActiveLoadout.AccessoryOffsets)
table.clear(ActiveLoadout.Gears)
table.clear(ActiveLoadout.BodyParts)
ActiveLoadout.Face = nil
ActiveLoadout.Korblox = false
ActiveLoadout.Headless = false
ActiveLoadout.Shirt = nil
ActiveLoadout.Pants = nil
rebuildLoadout()
if renderTab then renderTab() end
end)
local function makeDraggable(dragTarget, moveTarget)
local dragging, dragStart, startPos
dragTarget.InputBegan:Connect(function(input)
if input.UserInputType == Enum.UserInputType.MouseButton1 then
dragging = true
dragStart = input.Position
startPos = moveTarget.Position
end
end)
UserInputService.InputChanged:Connect(function(input)
if dragging and input.UserInputType == Enum.UserInputType.MouseMovement then
local delta = input.Position - dragStart
moveTarget.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
end
end)
UserInputService.InputEnded:Connect(function(input)
if input.UserInputType == Enum.UserInputType.MouseButton1 then dragging = false end
end)
end
makeDraggable(MainFrame, MainFrame)
makeDraggable(TitleBar, MainFrame)
makeDraggable(NavBar, MainFrame)
makeDraggable(BottomBar, MainFrame)
local function createCard(title, subInfo, isEquipped, isLoading, onClick, itemIdForHeight, onDeleteCustom)
local row = Instance.new("Frame")
row.Size = UDim2.new(1, 0, 0, 42)
row.BackgroundColor3 = isEquipped and Theme.CardActiveBg or Theme.CardBg
row.BorderSizePixel = 0
row.Parent = ContentScroll
Instance.new("UICorner", row).CornerRadius = UDim.new(0, 7)
local stroke = Instance.new("UIStroke", row)
stroke.Color = isEquipped and Theme.BorderActive or Theme.Border
stroke.Thickness = 1
local rightReserved = 92
if isEquipped and itemIdForHeight then rightReserved = rightReserved + 96 end
if onDeleteCustom then rightReserved = rightReserved + 32 end
local clickArea = Instance.new("TextButton")
clickArea.Size = UDim2.new(1, -rightReserved, 1, 0)
clickArea.BackgroundTransparency = 1
clickArea.Text = ""
clickArea.Parent = row
clickArea.MouseButton1Click:Connect(onClick)
local lbl = Instance.new("TextLabel")
lbl.Size = UDim2.new(1, -16, 0, 18)
lbl.Position = UDim2.new(0, 14, 0, subInfo and 5 or 12)
lbl.BackgroundTransparency = 1
lbl.Text = title
lbl.TextColor3 = Theme.TextPrimary
lbl.Font = Enum.Font.GothamSemibold
lbl.TextSize = 12
lbl.TextXAlignment = Enum.TextXAlignment.Left
lbl.TextTruncate = Enum.TextTruncate.AtEnd
lbl.Parent = clickArea
if subInfo then
local subLbl = Instance.new("TextLabel")
subLbl.Size = UDim2.new(1, -16, 0, 12)
subLbl.Position = UDim2.new(0, 14, 0, 24)
subLbl.BackgroundTransparency = 1
subLbl.Text = subInfo
subLbl.TextColor3 = Theme.TextMuted
subLbl.Font = Enum.Font.GothamMedium
subLbl.TextSize = 10
subLbl.TextXAlignment = Enum.TextXAlignment.Left
subLbl.Parent = clickArea
end
local cursorX = -10
if onDeleteCustom then
local delBtn = Instance.new("TextButton")
delBtn.Size = UDim2.new(0, 24, 0, 24)
delBtn.Position = UDim2.new(1, cursorX - 24, 0.5, -12)
delBtn.BackgroundColor3 = Theme.DangerBg
delBtn.Text = "X"
delBtn.TextColor3 = Theme.DangerText
delBtn.Font = Enum.Font.GothamBold
delBtn.TextSize = 10
delBtn.Parent = row
Instance.new("UICorner", delBtn).CornerRadius = UDim.new(0, 5)
delBtn.MouseButton1Click:Connect(onDeleteCustom)
cursorX = cursorX - 30
end
local badgeBtn = Instance.new("TextButton")
badgeBtn.Size = UDim2.new(0, 76, 0, 24)
badgeBtn.Position = UDim2.new(1, cursorX - 76, 0.5, -12)
badgeBtn.BackgroundColor3 = isLoading and Color3.fromRGB(65, 50, 28) or (isEquipped and Theme.BtnActive or Theme.BtnPrimary)
badgeBtn.Text = isLoading and "Loading..." or (isEquipped and "Equipped" or "Equip")
badgeBtn.TextColor3 = isLoading and Theme.AccentOrange or (isEquipped and Color3.fromRGB(16, 16, 18) or Theme.TextPrimary)
badgeBtn.Font = Enum.Font.GothamBold
badgeBtn.TextSize = 11
badgeBtn.Parent = row
Instance.new("UICorner", badgeBtn).CornerRadius = UDim.new(0, 5)
badgeBtn.MouseButton1Click:Connect(onClick)
cursorX = cursorX - 82
if isEquipped and itemIdForHeight then
local currentY = ActiveLoadout.AccessoryOffsets[itemIdForHeight] or 0
local upBtn = Instance.new("TextButton")
upBtn.Size = UDim2.new(0, 22, 0, 24)
upBtn.Position = UDim2.new(1, cursorX - 22, 0.5, -12)
upBtn.BackgroundColor3 = Theme.BtnPrimary
upBtn.Text = "+"
upBtn.TextColor3 = Theme.TextPrimary
upBtn.Font = Enum.Font.GothamBold
upBtn.TextSize = 12
upBtn.Parent = row
Instance.new("UICorner", upBtn).CornerRadius = UDim.new(0, 5)
cursorX = cursorX - 25
local valLbl = Instance.new("TextLabel")
valLbl.Size = UDim2.new(0, 38, 0, 24)
valLbl.Position = UDim2.new(1, cursorX - 38, 0.5, -12)
valLbl.BackgroundTransparency = 1
valLbl.Text = string.format("%.2f", currentY)
valLbl.TextColor3 = Theme.TextMuted
valLbl.Font = Enum.Font.GothamBold
valLbl.TextSize = 10
valLbl.Parent = row
cursorX = cursorX - 40
local downBtn = Instance.new("TextButton")
downBtn.Size = UDim2.new(0, 22, 0, 24)
downBtn.Position = UDim2.new(1, cursorX - 22, 0.5, -12)
downBtn.BackgroundColor3 = Theme.BtnPrimary
downBtn.Text = "-"
downBtn.TextColor3 = Theme.TextPrimary
downBtn.Font = Enum.Font.GothamBold
downBtn.TextSize = 12
downBtn.Parent = row
Instance.new("UICorner", downBtn).CornerRadius = UDim.new(0, 5)
local function adjustY(delta)
local cur = ActiveLoadout.AccessoryOffsets[itemIdForHeight] or 0
cur = math.floor((cur + delta) * 100 + 0.5) / 100
ActiveLoadout.AccessoryOffsets[itemIdForHeight] = cur
valLbl.Text = string.format("%.2f", cur)
end
downBtn.MouseButton1Click:Connect(function() adjustY(-0.05) end)
upBtn.MouseButton1Click:Connect(function() adjustY(0.05) end)
end
end
local function createConfigRow(cfgName)
local isAuto = (AutoLoadConfigName == cfgName)
local row = Instance.new("Frame")
row.Size = UDim2.new(1, 0, 0, 42)
row.BackgroundColor3 = isAuto and Theme.CardActiveBg or Theme.CardBg
row.BorderSizePixel = 0
row.Parent = ContentScroll
Instance.new("UICorner", row).CornerRadius = UDim.new(0, 7)
local stroke = Instance.new("UIStroke", row)
stroke.Color = isAuto and Theme.BorderActive or Theme.Border
local lbl = Instance.new("TextLabel")
lbl.Size = UDim2.new(1, -210, 1, 0)
lbl.Position = UDim2.new(0, 14, 0, 0)
lbl.BackgroundTransparency = 1
lbl.Text = cfgName
lbl.TextColor3 = Theme.TextPrimary
lbl.Font = Enum.Font.GothamSemibold
lbl.TextSize = 12
lbl.TextXAlignment = Enum.TextXAlignment.Left
lbl.TextTruncate = Enum.TextTruncate.AtEnd
lbl.Parent = row
local autoBtn = Instance.new("TextButton")
autoBtn.Size = UDim2.new(0, 70, 0, 24)
autoBtn.Position = UDim2.new(1, -188, 0.5, -12)
autoBtn.BackgroundColor3 = isAuto and Theme.AccentGreen or Theme.BtnPrimary
autoBtn.Text = isAuto and "Auto: ON" or "Auto: OFF"
autoBtn.TextColor3 = isAuto and Color3.fromRGB(16, 16, 18) or Theme.TextPrimary
autoBtn.Font = Enum.Font.GothamBold
autoBtn.TextSize = 10
autoBtn.Parent = row
Instance.new("UICorner", autoBtn).CornerRadius = UDim.new(0, 5)
autoBtn.MouseButton1Click:Connect(function()
if AutoLoadConfigName == cfgName then
AutoLoadConfigName = nil
else
AutoLoadConfigName = cfgName
end
saveSettingsToDisk()
renderTab()
end)
local loadBtn = Instance.new("TextButton")
loadBtn.Size = UDim2.new(0, 72, 0, 24)
loadBtn.Position = UDim2.new(1, -112, 0.5, -12)
loadBtn.BackgroundColor3 = Theme.BtnActive
loadBtn.Text = "Load"
loadBtn.TextColor3 = Color3.fromRGB(16, 16, 18)
loadBtn.Font = Enum.Font.GothamBold
loadBtn.TextSize = 11
loadBtn.Parent = row
Instance.new("UICorner", loadBtn).CornerRadius = UDim.new(0, 5)
loadBtn.MouseButton1Click:Connect(function()
if loadConfig(cfgName) then
loadBtn.Text = "Loaded"
loadBtn.BackgroundColor3 = Theme.AccentGreen
task.wait(0.8)
loadBtn.Text = "Load"
loadBtn.BackgroundColor3 = Theme.BtnActive
end
end)
local delBtn = Instance.new("TextButton")
delBtn.Size = UDim2.new(0, 24, 0, 24)
delBtn.Position = UDim2.new(1, -34, 0.5, -12)
delBtn.BackgroundColor3 = Theme.DangerBg
delBtn.Text = "X"
delBtn.TextColor3 = Theme.DangerText
delBtn.Font = Enum.Font.GothamBold
delBtn.TextSize = 10
delBtn.Parent = row
Instance.new("UICorner", delBtn).CornerRadius = UDim.new(0, 5)
delBtn.MouseButton1Click:Connect(function()
deleteConfig(cfgName)
renderTab()
end)
end
local function renderCustomItemsForTab(targetTabName)
local count = 0
for _, item in ipairs(CustomItemsList) do
local itemTab = item.Tab
if not itemTab or itemTab == "Added" or itemTab == "Special" then
if item.Type == "Accessory" then
itemTab = "Accessories"
elseif item.Type == "Gear" then
itemTab = "Gears"
elseif item.Type == "Shirt" or item.Type == "Pants" then
itemTab = "Clothing"
else
itemTab = "Body"
end
end
if itemTab == targetTabName then
count = count + 1
local isEq = false
local isAcc = (item.Type == "Accessory")
local loading = (LoadingAssets[item.ID] == true) or (LoadingBodyParts[item.ID] == true)
if isAcc then
isEq = ActiveLoadout.Accessories[item.ID] == true
elseif item.Type == "Gear" then
isEq = ActiveLoadout.Gears[item.ID] == true
elseif item.Type == "BodyPart" then
isEq = ActiveLoadout.BodyParts[item.ID] == true
elseif item.Type == "Face" then
isEq = ActiveLoadout.Face == item.ID
elseif item.Type == "Shirt" then
isEq = ActiveLoadout.Shirt == item.ID
elseif item.Type == "Pants" then
isEq = ActiveLoadout.Pants == item.ID
end
createCard(
item.Name,
item.Type .. "  |  ID: " .. tostring(item.ID),
isEq,
loading,
function()
if isAcc then
ActiveLoadout.Accessories[item.ID] = not isEq
elseif item.Type == "Gear" then
ActiveLoadout.Gears[item.ID] = not isEq
elseif item.Type == "BodyPart" then
ActiveLoadout.BodyParts[item.ID] = not isEq
elseif item.Type == "Face" then
ActiveLoadout.Face = isEq and nil or item.ID
elseif item.Type == "Shirt" then
ActiveLoadout.Shirt = isEq and nil or item.ID
elseif item.Type == "Pants" then
ActiveLoadout.Pants = isEq and nil or item.ID
end
rebuildLoadout()
renderTab()
end,
isAcc and item.ID or nil,
function()
if isAcc then
ActiveLoadout.Accessories[item.ID] = nil
elseif item.Type == "Gear" then
ActiveLoadout.Gears[item.ID] = nil
elseif item.Type == "BodyPart" then
ActiveLoadout.BodyParts[item.ID] = nil
elseif item.Type == "Face" and ActiveLoadout.Face == item.ID then
ActiveLoadout.Face = nil
elseif item.Type == "Shirt" and ActiveLoadout.Shirt == item.ID then
ActiveLoadout.Shirt = nil
elseif item.Type == "Pants" and ActiveLoadout.Pants == item.ID then
ActiveLoadout.Pants = nil
end
removeCustomItem(item.ID)
rebuildLoadout()
renderTab()
end
)
end
end
return count
end
renderTab = function()
for _, child in ipairs(ContentScroll:GetChildren()) do
if child:IsA("GuiObject") then child:Destroy() end
end
if currentTab == "Configs" then
IdInput.PlaceholderText = "Enter new config name..."
ApplyIdBtn.Text = "Save"
else
IdInput.PlaceholderText = "Enter Asset, Bundle, Body Part or Face ID..."
ApplyIdBtn.Text = "Equip ID"
end
if currentTab == "Limited" then
SectionHeader.Text = "LIMITED ACCESSORIES"
renderCustomItemsForTab("Limited")
for _, item in ipairs(Catalog.Limited) do
local eq = ActiveLoadout.Accessories[item.ID] == true
local loading = LoadingAssets[item.ID] == true
createCard(item.Name, "ID: " .. item.ID, eq, loading, function()
ActiveLoadout.Accessories[item.ID] = not eq
rebuildLoadout()
renderTab()
end, item.ID, nil)
end
elseif currentTab == "Accessories" then
SectionHeader.Text = "ACCESSORIES"
local customCount = renderCustomItemsForTab("Accessories")
if customCount == 0 and #Catalog.Accessories == 0 then
local emptyLbl = Instance.new("TextLabel")
emptyLbl.Size = UDim2.new(1, 0, 0, 40)
emptyLbl.BackgroundTransparency = 1
emptyLbl.Text = "No accessories added yet. Enter an Accessory ID above to add it here."
emptyLbl.TextColor3 = Theme.TextMuted
emptyLbl.Font = Enum.Font.GothamMedium
emptyLbl.TextSize = 11
emptyLbl.Parent = ContentScroll
else
for _, item in ipairs(Catalog.Accessories) do
local eq = ActiveLoadout.Accessories[item.ID] == true
local loading = LoadingAssets[item.ID] == true
createCard(item.Name, "ID: " .. item.ID, eq, loading, function()
ActiveLoadout.Accessories[item.ID] = not eq
rebuildLoadout()
renderTab()
end, item.ID, nil)
end
end
elseif currentTab == "Gears" then
SectionHeader.Text = "CLASSIC GEARS"
renderCustomItemsForTab("Gears")
for _, item in ipairs(Catalog.Gears) do
local eq = ActiveLoadout.Gears[item.ID] == true
local loading = LoadingAssets[item.ID] == true
createCard(item.Name, "ID: " .. item.ID, eq, loading, function()
ActiveLoadout.Gears[item.ID] = not eq
rebuildLoadout()
renderTab()
end, nil, nil)
end
elseif currentTab == "Body" then
SectionHeader.Text = "BODY PARTS & FACES"
local bodyCount = renderCustomItemsForTab("Body")
if bodyCount == 0 then
local emptyLbl = Instance.new("TextLabel")
emptyLbl.Size = UDim2.new(1, 0, 0, 40)
emptyLbl.BackgroundTransparency = 1
emptyLbl.Text = "No body parts, bundles or faces added yet. Enter an ID above."
emptyLbl.TextColor3 = Theme.TextMuted
emptyLbl.Font = Enum.Font.GothamMedium
emptyLbl.TextSize = 11
emptyLbl.Parent = ContentScroll
end
elseif currentTab == "Special" then
SectionHeader.Text = "KORBLOX & HEADLESS"
for _, item in ipairs(Catalog.Special) do
local eq = ActiveLoadout[item.Key] == true
createCard(item.Name, nil, eq, false, function()
ActiveLoadout[item.Key] = not eq
rebuildLoadout()
renderTab()
end, nil, nil)
end
elseif currentTab == "Clothing" then
SectionHeader.Text = "CLOTHING"
renderCustomItemsForTab("Clothing")
for _, item in ipairs(Catalog.Clothing) do
local eq = (ActiveLoadout.Shirt == item.ID) or (ActiveLoadout.Pants == item.ID)
local loading = LoadingAssets[item.ID] == true
createCard(item.Name, "ID: " .. item.ID, eq, loading, function()
if ActiveLoadout.Shirt == item.ID then
ActiveLoadout.Shirt = nil
rebuildLoadout()
renderTab()
return
elseif ActiveLoadout.Pants == item.ID then
ActiveLoadout.Pants = nil
rebuildLoadout()
renderTab()
return
end
getAssetAsync(item.ID, function(asset)
if not asset then return end
local s = asset:IsA("Shirt") and asset or asset:FindFirstChildWhichIsA("Shirt", true)
local p = asset:IsA("Pants") and asset or asset:FindFirstChildWhichIsA("Pants", true)
if s then
ActiveLoadout.Shirt = item.ID
elseif p then
ActiveLoadout.Pants = item.ID
end
rebuildLoadout()
renderTab()
end)
renderTab()
end, nil, nil)
end
elseif currentTab == "Configs" then
SectionHeader.Text = "SAVED CONFIGS"
local configs = getSavedConfigNames()
if #configs == 0 then
local emptyLbl = Instance.new("TextLabel")
emptyLbl.Size = UDim2.new(1, 0, 0, 40)
emptyLbl.BackgroundTransparency = 1
emptyLbl.Text = "No saved configs. Enter a name above and click Save."
emptyLbl.TextColor3 = Theme.TextMuted
emptyLbl.Font = Enum.Font.GothamMedium
emptyLbl.TextSize = 11
emptyLbl.Parent = ContentScroll
else
for _, cfgName in ipairs(configs) do
createConfigRow(cfgName)
end
end
end
end
local function processEquipAsset(id, asset, assetTypeId, info)
local itemName = info and info.Name
local isLim = info and ((info.IsLimited == true) or (info.IsLimitedUnique == true))
if getBodyDescProp(assetTypeId) then
ActiveLoadout.BodyParts[id] = true
addOrUpdateCustomItemAsync(id, "BodyPart", itemName, isLim)
fetchAndCacheBodyPartAsync(id)
return true
end
if asset:IsA("Accessory") or asset:IsA("Hat") or asset:FindFirstChildWhichIsA("Accessory", true) or asset:FindFirstChildWhichIsA("Hat", true) then
ActiveLoadout.Accessories[id] = true
addOrUpdateCustomItemAsync(id, "Accessory", itemName, isLim)
return true
elseif asset:IsA("Tool") or asset:FindFirstChildWhichIsA("Tool", true) then
ActiveLoadout.Gears[id] = true
addOrUpdateCustomItemAsync(id, "Gear", itemName, isLim)
return true
elseif asset:IsA("Decal") or (asset:FindFirstChildWhichIsA("Decal", true) and not asset:FindFirstChildWhichIsA("CharacterMesh", true) and not asset:FindFirstChildWhichIsA("MeshPart", true)) then
ActiveLoadout.Face = id
addOrUpdateCustomItemAsync(id, "Face", itemName, isLim)
return true
elseif asset:IsA("Shirt") or asset:FindFirstChildWhichIsA("Shirt", true) then
ActiveLoadout.Shirt = id
addOrUpdateCustomItemAsync(id, "Shirt", itemName, isLim)
return true
elseif asset:IsA("Pants") or asset:FindFirstChildWhichIsA("Pants", true) then
ActiveLoadout.Pants = id
addOrUpdateCustomItemAsync(id, "Pants", itemName, isLim)
return true
elseif asset:IsA("CharacterMesh") or asset:IsA("MeshPart") or asset:IsA("SpecialMesh") or asset:IsA("Folder") or asset:IsA("Model") or asset:IsA("Configuration") then
ActiveLoadout.BodyParts[id] = true
addOrUpdateCustomItemAsync(id, "BodyPart", itemName, isLim)
fetchAndCacheBodyPartAsync(id)
return true
end
return false
end
ApplyIdBtn.MouseButton1Click:Connect(function()
if currentTab == "Configs" then
local name = IdInput.Text
if saveConfig(name) then
IdInput.Text = ""
ApplyIdBtn.Text = "Saved"
renderTab()
task.wait(0.8)
ApplyIdBtn.Text = "Save"
end
return
end
local id = tonumber(IdInput.Text)
if not id then return end
IdInput.Text = ""
ApplyIdBtn.Text = "Loading..."
task.spawn(function()
local okInfo, info = pcall(function()
return MarketplaceService:GetProductInfo(id)
end)
local assetTypeId = okInfo and info and info.AssetTypeId
local isLim = okInfo and info and ((info.IsLimited == true) or (info.IsLimitedUnique == true))
if getBodyDescProp(assetTypeId) then
ActiveLoadout.BodyParts[id] = true
addOrUpdateCustomItemAsync(id, "BodyPart", info and info.Name, isLim)
fetchAndCacheBodyPartAsync(id)
ApplyIdBtn.Text = "Equip ID"
renderTab()
return
end
getAssetAsync(id, function(asset)
if asset then
if processEquipAsset(id, asset, assetTypeId, info) then
ApplyIdBtn.Text = "Equip ID"
rebuildLoadout()
renderTab()
else
ApplyIdBtn.Text = "Unsupported"
task.wait(1)
ApplyIdBtn.Text = "Equip ID"
end
else
task.spawn(function()
local okBundle, bundleInfo = pcall(function()
return AssetService:GetBundleDetailsAsync(id)
end)
if okBundle and bundleInfo and bundleInfo.Items then
for _, bItem in ipairs(bundleInfo.Items) do
if bItem.Type == "Asset" and bItem.Id then
local subId = bItem.Id
task.spawn(function()
local okSub, subInfo = pcall(function()
return MarketplaceService:GetProductInfo(subId)
end)
local subType = okSub and subInfo and subInfo.AssetTypeId
local subLim = okSub and subInfo and ((subInfo.IsLimited == true) or (subInfo.IsLimitedUnique == true))
if getBodyDescProp(subType) then
ActiveLoadout.BodyParts[subId] = true
addOrUpdateCustomItemAsync(subId, "BodyPart", subInfo and subInfo.Name, subLim)
fetchAndCacheBodyPartAsync(subId)
renderTab()
else
getAssetAsync(subId, function(subAsset)
if subAsset then
processEquipAsset(subId, subAsset, subType, subInfo)
rebuildLoadout()
renderTab()
end
end)
end
end)
end
end
ApplyIdBtn.Text = "Bundle OK"
task.wait(1)
ApplyIdBtn.Text = "Equip ID"
else
ApplyIdBtn.Text = "Invalid ID"
task.wait(1)
ApplyIdBtn.Text = "Equip ID"
end
end)
end
end)
end)
end)
local tabs = {
{Key = "Limited", Label = "Limited", Width = 58},
{Key = "Accessories", Label = "Accessories", Width = 78},
{Key = "Gears", Label = "Gear", Width = 46},
{Key = "Body", Label = "Body", Width = 46},
{Key = "Special", Label = "Exclusive", Width = 56},
{Key = "Clothing", Label = "Clothing", Width = 62},
{Key = "Configs", Label = "Configs", Width = 58},
}
local tabButtons = {}
for _, t in ipairs(tabs) do
local tBtn = Instance.new("TextButton")
tBtn.Size = UDim2.new(0, t.Width, 0, 28)
tBtn.BackgroundColor3 = (t.Key == currentTab) and Theme.TabActiveBg or Theme.NavBarBg
tBtn.Text = t.Label
tBtn.TextColor3 = (t.Key == currentTab) and Theme.TextPrimary or Theme.TextMuted
tBtn.Font = Enum.Font.GothamSemibold
tBtn.TextSize = 11
tBtn.Parent = TabStrip
Instance.new("UICorner", tBtn).CornerRadius = UDim.new(0, 6)
local tStroke = Instance.new("UIStroke", tBtn)
tStroke.Color = (t.Key == currentTab) and Theme.Border or Theme.NavBarBg
tStroke.Thickness = 1
tabButtons[t.Key] = {Btn = tBtn, Stroke = tStroke}
tBtn.MouseButton1Click:Connect(function()
currentTab = t.Key
for k, obj in pairs(tabButtons) do
local active = (k == currentTab)
obj.Btn.BackgroundColor3 = active and Theme.TabActiveBg or Theme.NavBarBg
obj.Btn.TextColor3 = active and Theme.TextPrimary or Theme.TextMuted
obj.Stroke.Color = active and Theme.Border or Theme.NavBarBg
end
renderTab()
end)
end
renderTab()
