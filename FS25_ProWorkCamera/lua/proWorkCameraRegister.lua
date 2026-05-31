--
-- Pro Work Camera specialization registration.
--

local directory = g_currentModDirectory
local modName = g_currentModName
local specName = "proWorkCamera"

ProWorkCameraRegister = {}
local ProWorkCameraRegister_mt = Class(ProWorkCameraRegister)

function ProWorkCameraRegister.new()
    local self = {}
    setmetatable(self, ProWorkCameraRegister_mt)
    self.directory = directory
    self.modName = modName
    self.specName = specName
    self.configuration = ProWorkCameraConfig.new()
    return self
end

local function beforeFinalizeTypes(typeManager)
    if proWorkCamera == nil then
        print("Failed to add specialization proWorkCamera")
        return
    end

    proWorkCamera.initSpecialization()

    local allTypes = typeManager:getTypes()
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
                elseif name == specName then
                    hasProWorkCamera = true
                end
            end

            if not hasProWorkCamera and hasDrivable and hasEnterable and hasMotorized and hasWheels then
                print("  adding proWorkCamera to vehicleType '" .. tostring(typeName) .. "'")
                typeDef.specializationsByName[specName] = proWorkCamera
                table.insert(typeDef.specializationNames, specName)
                table.insert(typeDef.specializations, proWorkCamera)
            end
        end
    end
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
    if g_proWorkCamera == nil then
        local register = ProWorkCameraRegister.new()
        getfenv(0)["g_proWorkCamera"] = register
        addModEventListener(register)
    end
end

local function init()
    if VehicleCamera ~= nil and VehicleCamera.update ~= nil then
        VehicleCamera.update = Utils.appendedFunction(VehicleCamera.update, proWorkCamera.vehicleCameraUpdateAppend)
    end

    Mission00.load = Utils.prependedFunction(Mission00.load, beforeLoadMission)
    TypeManager.finalizeTypes = Utils.prependedFunction(TypeManager.finalizeTypes, beforeFinalizeTypes)
end

init()
