--
-- Pro Work Camera global configuration.
--

ProWorkCameraConfig = {}
local ProWorkCameraConfig_mt = Class(ProWorkCameraConfig)

PWCGlobals = {
    configVersion = 6,
    cameraRotFactor = 0.5,
    cameraRotFactorReverse = 0.3,
    cameraRotTime = 0.001,
    smoothRotationTime = 250,
    rotateWithHeadTracking = true,
    peekMode = true,
    defaultInsideRotation = 2,
    defaultOutsideRotation = 2,
    defaultInsideReverseLook = true,
    defaultOutsideReverseLook = true,
    defaultRearCameraEnabled = false,
    defaultAutoCenter = false,
    defaultSmoothRotation = false,
    defaultInsideRotationSpeed = 0.5,
    defaultOutsideRotationSpeed = 0.5
}

local ConfigItems = {
    configVersion = { get = getXMLInt, set = setXMLInt },
    cameraRotFactor = { get = getXMLFloat, set = setXMLFloat },
    cameraRotFactorReverse = { get = getXMLFloat, set = setXMLFloat },
    cameraRotTime = { get = getXMLFloat, set = setXMLFloat },
    smoothRotationTime = { get = getXMLFloat, set = setXMLFloat },
    rotateWithHeadTracking = { get = getXMLBool, set = setXMLBool },
    peekMode = { get = getXMLBool, set = setXMLBool },
    defaultInsideRotation = { get = getXMLInt, set = setXMLInt },
    defaultOutsideRotation = { get = getXMLInt, set = setXMLInt },
    defaultInsideReverseLook = { get = getXMLBool, set = setXMLBool },
    defaultOutsideReverseLook = { get = getXMLBool, set = setXMLBool },
    defaultRearCameraEnabled = { get = getXMLBool, set = setXMLBool },
    defaultAutoCenter = { get = getXMLBool, set = setXMLBool },
    defaultSmoothRotation = { get = getXMLBool, set = setXMLBool },
    defaultInsideRotationSpeed = { get = getXMLFloat, set = setXMLFloat },
    defaultOutsideRotationSpeed = { get = getXMLFloat, set = setXMLFloat }
}

function ProWorkCameraConfig.new()
    local self = {}
    setmetatable(self, ProWorkCameraConfig_mt)
    return self
end

function ProWorkCameraConfig:getFileName()
    return getUserProfileAppPath() .. "modSettings/FS25_ProWorkCamera/config.xml"
end

function ProWorkCameraConfig:load()
    local fileName = self:getFileName()
    if fileName == nil or not fileExists(fileName) then
        return
    end

    local xmlFile = loadXMLFile("proWorkCameraConfig", fileName, "proWorkCamera")
    if xmlFile == nil then
        return
    end

    local loadedConfigVersion = getXMLInt(xmlFile, "proWorkCamera.configVersion")

    for name, item in pairs(ConfigItems) do
        local value = item.get(xmlFile, "proWorkCamera." .. name)
        if value ~= nil then
            PWCGlobals[name] = value
        end
    end

    delete(xmlFile)

    local needsMigration = loadedConfigVersion == nil or loadedConfigVersion < 6
    if needsMigration then
        ProWorkCameraConfig.migrateLegacyDefaults()
    end

    PWCGlobals.configVersion = 6
    if needsMigration then
        self:save()
    end
end

function ProWorkCameraConfig.migrateLegacyDefaults()
    if PWCGlobals.defaultInsideRotation == 0 then
        PWCGlobals.defaultInsideRotation = 2
    end
    if PWCGlobals.defaultOutsideRotation == 0 then
        PWCGlobals.defaultOutsideRotation = 2
    end
    if PWCGlobals.defaultInsideReverseLook == false then
        PWCGlobals.defaultInsideReverseLook = true
    end
    if PWCGlobals.defaultOutsideReverseLook == false then
        PWCGlobals.defaultOutsideReverseLook = true
    end
    if PWCGlobals.defaultRearCameraEnabled == true then
        PWCGlobals.defaultRearCameraEnabled = false
    end
    if PWCGlobals.defaultAutoCenter == true then
        PWCGlobals.defaultAutoCenter = false
    end
end

function ProWorkCameraConfig:save()
    local fileName = self:getFileName()
    createFolder(getUserProfileAppPath() .. "modSettings/FS25_ProWorkCamera")

    local xmlFile = createXMLFile("proWorkCameraConfig", fileName, "proWorkCamera")
    if xmlFile == nil then
        return
    end

    for name, item in pairs(ConfigItems) do
        item.set(xmlFile, "proWorkCamera." .. name, PWCGlobals[name])
    end

    saveXMLFile(xmlFile)
    delete(xmlFile)
end
