--
-- Pro Work Camera specialization registration.
--

local directory = g_currentModDirectory
local modName = g_currentModName or "FS25_ProWorkCamera"
local specName = "proWorkCamera"
local modSpecName = modName .. "." .. specName

ProWorkCameraRegister = {}
local ProWorkCameraRegister_mt = Class(ProWorkCameraRegister)
local vehicleCameraOverwritten = false

function ProWorkCameraRegister.new()
    local self = {}
    setmetatable(self, ProWorkCameraRegister_mt)
    self.directory = directory
    self.modName = modName
    self.specName = specName
    self.configuration = ProWorkCameraConfig.new()
    return self
end

local function installVehicleCameraOverwrite()
    if not vehicleCameraOverwritten and proWorkCamera ~= nil and VehicleCamera ~= nil and VehicleCamera.update ~= nil then
        VehicleCamera.update = Utils.overwrittenFunction(VehicleCamera.update, proWorkCamera.vehicleCameraUpdate)
        vehicleCameraOverwritten = true
    end
end

local function addSpecializationToVehicleTypes(typeManager)
    if typeManager == nil or typeManager.typeName ~= "vehicle" then
        return
    end

    if proWorkCamera == nil then
        print("Failed to add specialization proWorkCamera")
        return
    end

    local allTypes = typeManager:getTypes()
    local addedCount = 0
    for typeName, typeDef in pairs(allTypes) do
        if typeDef ~= nil and typeName ~= "locomotive" and typeDef.specializationsByName ~= nil then
            local hasDrivable = false
            local hasEnterable = false
            local hasMotorized = false
            local hasWheels = false
            local hasProWorkCamera = false

            for name, _ in pairs(typeDef.specializationsByName) do
                if name == "drivable" then
                    hasDrivable = true
                elseif name == "enterable" then
                    hasEnterable = true
                elseif name == "motorized" then
                    hasMotorized = true
                elseif name == "wheels" then
                    hasWheels = true
                elseif name == modSpecName or name == specName then
                    hasProWorkCamera = true
                end
            end

            if not hasProWorkCamera and hasDrivable and hasEnterable and hasMotorized and hasWheels then
                typeManager:addSpecialization(typeName, modSpecName)
                addedCount = addedCount + 1
            end
        end
    end

    print("ProWorkCamera: added specialization to " .. tostring(addedCount) .. " vehicle types")
end

function ProWorkCameraRegister:loadMap(name)
    self.configuration:load()
end

function ProWorkCameraRegister:deleteMap()
    self.configuration:save()
end

function ProWorkCameraRegister:keyEvent(unicode, sym, modifier, isDown)
end

function ProWorkCameraRegister:mouseEvent(posX, posY, isDown, isUp, button)
end

function ProWorkCameraRegister:update(dt)
end

function ProWorkCameraRegister:draw()
end

local function beforeLoadMission(mission)
    installVehicleCameraOverwrite()

    if g_proWorkCamera == nil then
        local register = ProWorkCameraRegister.new()
        getfenv(0)["g_proWorkCamera"] = register
        addModEventListener(register)
    end
end

local function init()
    Mission00.load = Utils.prependedFunction(Mission00.load, beforeLoadMission)
    TypeManager.validateTypes = Utils.appendedFunction(TypeManager.validateTypes, addSpecializationToVehicleTypes)
end

init()
