--
-- Pro Work Camera vehicle specialization.
--

proWorkCamera = {}

proWorkCamera.MODE_OFF = 0
proWorkCamera.MODE_LIGHT = 1
proWorkCamera.MODE_NORMAL = 2
proWorkCamera.MODE_STRONG = 3

local specName = (g_currentModName ~= nil and g_currentModName .. "." or "") .. "proWorkCamera"
local stableSpecName = "FS25_ProWorkCamera.proWorkCamera"
local legacySpecName = "proWorkCamera"
local TWO_PI = math.pi * 2
local STATUS_TIME_MS = 3000
local SETTINGS_VERSION = 4
local FRAME_TIME_MS = 1000 / 60
local AUTO_CENTER_WAIT_MS = 800
local AUTO_CENTER_SPEED = 0.00025
local AUTO_CENTER_DEADZONE = math.rad(1)
local AUTO_CENTER_STEERING_EPSILON = 0.02
local MANUAL_ROTATION_EPSILON = 0.001
local MANUAL_CAMERA_OVERRIDE_MS = 300
local DIRECTION_SPEED_EPSILON = 0.25
local CAB_PEEK_SPEED = 0.0012
local CAB_PEEK_OFFSET_Z = 0.35

local PersistedSettings = {
    { name = "insideRotationMode", streamType = "int" },
    { name = "outsideRotationMode", streamType = "int" },
    { name = "insideReverseLook", streamType = "bool" },
    { name = "outsideReverseLook", streamType = "bool" },
    { name = "rearCameraEnabled", streamType = "bool" },
    { name = "peekMode", streamType = "bool" },
    { name = "autoCenterEnabled", streamType = "bool" },
    { name = "smoothRotationEnabled", streamType = "bool" },
    { name = "insideRotationSpeed", streamType = "float" },
    { name = "outsideRotationSpeed", streamType = "float" }
}

local ActionDefinitions = {
    { name = "pwcCameraCycle", triggerKeyUp = false, triggerKeyDown = true, triggerAlways = false },
    { name = "pwcLookForward", triggerKeyUp = true, triggerKeyDown = true, triggerAlways = false },
    { name = "pwcLookBackward", triggerKeyUp = true, triggerKeyDown = true, triggerAlways = false },
    { name = "pwcLookLeft", triggerKeyUp = true, triggerKeyDown = true, triggerAlways = false },
    { name = "pwcLookRight", triggerKeyUp = true, triggerKeyDown = true, triggerAlways = false },
    { name = "pwcKeepRotationHold", triggerKeyUp = true, triggerKeyDown = false, triggerAlways = true },
    { name = "pwcKeepRotationToggle", triggerKeyUp = false, triggerKeyDown = true, triggerAlways = false },
    { name = "pwcRearCameraToggle", triggerKeyUp = false, triggerKeyDown = true, triggerAlways = false },
    { name = "pwcAutoCenterToggle", triggerKeyUp = false, triggerKeyDown = true, triggerAlways = false },
    { name = "pwcSmoothRotationToggle", triggerKeyUp = false, triggerKeyDown = true, triggerAlways = false },
    { name = "pwcCabPeekHold", triggerKeyUp = true, triggerKeyDown = true, triggerAlways = false },
    { name = "pwcCabPeekToggle", triggerKeyUp = false, triggerKeyDown = true, triggerAlways = false }
}

local function clamp(value, minValue, maxValue)
    return math.max(minValue, math.min(maxValue, value))
end

local function normalizePi(angle)
    while angle > math.pi do
        angle = angle - TWO_PI
    end
    while angle <= -math.pi do
        angle = angle + TWO_PI
    end
    return angle
end

local function normalizeCamera(angle)
    while angle > TWO_PI do
        angle = angle - TWO_PI
    end
    while angle < 0 do
        angle = angle + TWO_PI
    end
    return angle
end

local function getText(name, fallback)
    if g_i18n ~= nil and g_i18n:hasText(name) then
        return g_i18n:getText(name)
    end
    return fallback or name
end

local function hasTractorText(value)
    if type(value) ~= "string" then
        return false
    end

    local lowerValue = string.lower(value)
    return string.find(lowerValue, "tractors", 1, true) ~= nil
        or string.find(lowerValue, "tractor", 1, true) ~= nil
end

local function tableFieldHasTractorText(data, fields)
    if type(data) ~= "table" then
        return false
    end

    for _, field in ipairs(fields) do
        if hasTractorText(data[field]) then
            return true
        end
    end

    return false
end

local function copyPersistedSettings(spec)
    local settings = {}
    if spec == nil then
        return settings
    end

    for _, item in ipairs(PersistedSettings) do
        settings[item.name] = spec[item.name]
    end

    settings.settingsVersion = SETTINGS_VERSION
    return settings
end

local function readStreamSetting(streamId, streamType)
    if streamType == "int" then
        return streamReadInt32(streamId)
    elseif streamType == "bool" then
        return streamReadBool(streamId)
    elseif streamType == "float" then
        return streamReadFloat32(streamId)
    end

    return nil
end

local function writeStreamSetting(streamId, streamType, value)
    if streamType == "int" then
        streamWriteInt32(streamId, tonumber(value) or 0)
    elseif streamType == "bool" then
        streamWriteBool(streamId, value == true)
    elseif streamType == "float" then
        streamWriteFloat32(streamId, tonumber(value) or 0)
    end
end

local function getSavegameValue(xmlFile, keys, fieldName, defaultValue)
    for _, key in ipairs(keys) do
        local value = xmlFile:getValue(key .. "#" .. fieldName)
        if value ~= nil then
            return value
        end
    end

    return defaultValue
end

ProWorkCameraSettingsEvent = {}
local ProWorkCameraSettingsEvent_mt = Class(ProWorkCameraSettingsEvent, Event)
InitEventClass(ProWorkCameraSettingsEvent, "ProWorkCameraSettingsEvent")

function ProWorkCameraSettingsEvent.emptyNew()
    return Event.new(ProWorkCameraSettingsEvent_mt)
end

function ProWorkCameraSettingsEvent.new(vehicle)
    local self = ProWorkCameraSettingsEvent.emptyNew()
    self.vehicle = vehicle
    self.settings = copyPersistedSettings(vehicle ~= nil and vehicle.spec_proWorkCamera or nil)
    return self
end

function ProWorkCameraSettingsEvent:readStream(streamId, connection)
    self.vehicle = NetworkUtil.readNodeObject(streamId)
    self.settings = {
        settingsVersion = streamReadInt32(streamId)
    }

    for _, item in ipairs(PersistedSettings) do
        self.settings[item.name] = readStreamSetting(streamId, item.streamType)
    end

    self:run(connection)
end

function ProWorkCameraSettingsEvent:writeStream(streamId, connection)
    NetworkUtil.writeNodeObject(streamId, self.vehicle)
    streamWriteInt32(streamId, SETTINGS_VERSION)

    local settings = self.settings or {}
    for _, item in ipairs(PersistedSettings) do
        writeStreamSetting(streamId, item.streamType, settings[item.name])
    end
end

function ProWorkCameraSettingsEvent:run(connection)
    if self.vehicle == nil or self.settings == nil then
        return
    end

    proWorkCamera.applyPersistedSettings(self.vehicle, self.settings)

    if connection ~= nil and not connection:getIsServer() and g_server ~= nil then
        g_server:broadcastEvent(ProWorkCameraSettingsEvent.new(self.vehicle), nil, connection, self.vehicle)
    end
end

local function registerSavegameFields(schema, base)
    schema:register(XMLValueType.INT, base .. "#settingsVersion", "Pro Work Camera settings version")
    schema:register(XMLValueType.INT, base .. "#insideRotationMode", "Pro Work Camera inside rotation mode")
    schema:register(XMLValueType.INT, base .. "#outsideRotationMode", "Pro Work Camera outside rotation mode")
    schema:register(XMLValueType.BOOL, base .. "#insideReverseLook", "Pro Work Camera inside reverse look")
    schema:register(XMLValueType.BOOL, base .. "#outsideReverseLook", "Pro Work Camera outside reverse look")
    schema:register(XMLValueType.BOOL, base .. "#rearCameraEnabled", "Pro Work Camera rear camera enabled")
    schema:register(XMLValueType.BOOL, base .. "#peekMode", "Pro Work Camera peek mode")
    schema:register(XMLValueType.BOOL, base .. "#autoCenterEnabled", "Pro Work Camera auto-center enabled")
    schema:register(XMLValueType.BOOL, base .. "#smoothRotationEnabled", "Pro Work Camera smooth rotation enabled")
    schema:register(XMLValueType.FLOAT, base .. "#insideRotationSpeed", "Pro Work Camera inside rotation speed")
    schema:register(XMLValueType.FLOAT, base .. "#outsideRotationSpeed", "Pro Work Camera outside rotation speed")
end

function proWorkCamera.prerequisitesPresent(specializations)
    return SpecializationUtil.hasSpecialization(Drivable, specializations)
        and SpecializationUtil.hasSpecialization(Enterable, specializations)
        and SpecializationUtil.hasSpecialization(Motorized, specializations)
        and SpecializationUtil.hasSpecialization(Wheels, specializations)
end

function proWorkCamera.initSpecialization()
    local schemaSavegame = Vehicle.xmlSchemaSavegame
    if schemaSavegame ~= nil then
        local registeredBases = {}
        local bases = {
            "vehicles.vehicle(?)." .. specName,
            "vehicles.vehicle(?)." .. stableSpecName,
            "vehicles.vehicle(?)." .. legacySpecName
        }

        for _, base in ipairs(bases) do
            if not registeredBases[base] then
                registerSavegameFields(schemaSavegame, base)
                registeredBases[base] = true
            end
        end
    end
end

function proWorkCamera.registerEventListeners(vehicleType)
    SpecializationUtil.registerEventListener(vehicleType, "onLoad", proWorkCamera)
    SpecializationUtil.registerEventListener(vehicleType, "onPostLoad", proWorkCamera)
    SpecializationUtil.registerEventListener(vehicleType, "onUpdate", proWorkCamera)
    SpecializationUtil.registerEventListener(vehicleType, "onEnterVehicle", proWorkCamera)
    SpecializationUtil.registerEventListener(vehicleType, "onLeaveVehicle", proWorkCamera)
    SpecializationUtil.registerEventListener(vehicleType, "onRegisterActionEvents", proWorkCamera)
    SpecializationUtil.registerEventListener(vehicleType, "saveToXMLFile", proWorkCamera)
end

function proWorkCamera.registerOverwrittenFunctions(vehicleType)
end

function proWorkCamera:onLoad(savegame)
    local spec = self["spec_" .. specName] or self.spec_proWorkCamera or {}
    self.spec_proWorkCamera = spec

    spec.isEntered = false
    spec.isForward = true
    spec.currentCameraIsInside = false
    spec.lastCameraIndex = nil
    spec.rotationStateCameraIndex = nil
    spec.baseCameraRotY = nil
    spec.lastCameraRotY = nil
    spec.targetCameraRotY = nil
    spec.targetCameraRotYSource = nil
    spec.lastAppliedCameraRotY = nil
    spec.lastAppliedCameraIndex = nil
    spec.lastForwardState = true
    spec.directionInitialized = false
    spec.lastSteeringFactor = 0
    spec.keepRotation = false
    spec.keepRotationPressed = false
    spec.keepRotationToggleInside = false
    spec.keepRotationToggleOutside = false
    spec.pendingLookYaw = nil
    spec.previousLookYaw = nil
    spec.worldYaw = nil
    spec.statusText = nil
    spec.statusTimer = 0
    spec.autoCenterWaitTimer = 0
    spec.autoCenterActive = false
    spec.autoCenterTimer = 0
    spec.autoCenterStartRotY = nil
    spec.autoCenterTargetRotY = nil
    spec.manualCameraOverrideTimer = 0
    spec.actionEvents = {}
    spec.cabPeekHoldPressed = false
    spec.cabPeekToggleActive = false
    spec.cabPeekLean = 0
    spec.cabPeekCameraNode = nil
    spec.cabPeekCamera = nil
    spec.cabPeekOriginalTranslation = nil

    spec.insideRotationMode = PWCGlobals.defaultInsideRotation
    spec.outsideRotationMode = PWCGlobals.defaultOutsideRotation
    spec.insideReverseLook = PWCGlobals.defaultInsideReverseLook
    spec.outsideReverseLook = PWCGlobals.defaultOutsideReverseLook
    spec.peekMode = PWCGlobals.peekMode
    spec.rearCameraEnabled = proWorkCamera.getDefaultRearCameraEnabled(self)
    spec.autoCenterEnabled = PWCGlobals.defaultAutoCenter
    spec.smoothRotationEnabled = PWCGlobals.defaultSmoothRotation
    spec.insideRotationSpeed = PWCGlobals.defaultInsideRotationSpeed
    spec.outsideRotationSpeed = PWCGlobals.defaultOutsideRotationSpeed
    spec.settingsVersion = SETTINGS_VERSION
end

function proWorkCamera:onPostLoad(savegame)
    local spec = self.spec_proWorkCamera
    if spec == nil or savegame == nil or savegame.xmlFile == nil then
        return
    end

    local keys = {
        savegame.key .. "." .. specName,
        savegame.key .. "." .. stableSpecName,
        savegame.key .. "." .. legacySpecName
    }

    local savedSettingsVersion = tonumber(getSavegameValue(savegame.xmlFile, keys, "settingsVersion", nil))
    for _, item in ipairs(PersistedSettings) do
        spec[item.name] = getSavegameValue(savegame.xmlFile, keys, item.name, spec[item.name])
    end

    if savedSettingsVersion == nil or savedSettingsVersion < SETTINGS_VERSION then
        proWorkCamera.migrateLegacySettings(self, spec)
    end
    spec.settingsVersion = SETTINGS_VERSION
    proWorkCamera.sanitizeSettings(spec, self)
end

function proWorkCamera:saveToXMLFile(xmlFile, key, usedModNames)
    local spec = self.spec_proWorkCamera
    if spec == nil then
        return
    end

    proWorkCamera.sanitizeSettings(spec, self)

    local base = key
    xmlFile:setValue(base .. "#settingsVersion", SETTINGS_VERSION)
    for _, item in ipairs(PersistedSettings) do
        xmlFile:setValue(base .. "#" .. item.name, spec[item.name])
    end
end

function proWorkCamera:onEnterVehicle()
    local spec = self.spec_proWorkCamera
    if spec ~= nil then
        spec.isEntered = true
        proWorkCamera.resetRuntime(spec)
        proWorkCamera.sanitizeSettings(spec, self)
        local camera, cameraIndex = proWorkCamera.getCurrentCamera(self)
        if camera ~= nil then
            local modEnabled = proWorkCamera.isModEnabled(spec)
            proWorkCamera.initializeCameraState(self, spec, camera, cameraIndex, modEnabled, true)
        end
    end
end

function proWorkCamera:onLeaveVehicle()
    local spec = self.spec_proWorkCamera
    if spec ~= nil then
        proWorkCamera.sanitizeSettings(spec, self)
        if proWorkCamera.isModEnabled(spec) then
            local camera, cameraIndex = proWorkCamera.getCurrentCamera(self)
            if proWorkCamera.isValidCamera(self, camera, cameraIndex) and not proWorkCamera.getKeepRotationForCamera(spec, camera) then
                proWorkCamera.resetCameraToForward(self, camera)
            end
        end

        spec.isEntered = false
        spec.keepRotationPressed = false
        spec.keepRotation = false
        spec.cabPeekHoldPressed = false
        spec.cabPeekToggleActive = false
        proWorkCamera.resetRuntime(spec)
    end
end

function proWorkCamera:onRegisterActionEvents(isSelected, isOnActiveVehicle)
    local spec = self.spec_proWorkCamera
    if spec == nil then
        return
    end

    self:clearActionEventsTable(spec.actionEvents)

    if self.isClient and self:getIsActiveForInput(true, true) then
        for _, action in ipairs(ActionDefinitions) do
            proWorkCamera.addAction(self, action.name, action.triggerKeyUp, action.triggerKeyDown, action.triggerAlways)
        end
    end
end

function proWorkCamera.addAction(vehicle, actionName, triggerKeyUp, triggerKeyDown, triggerAlways)
    if InputAction[actionName] == nil then
        return
    end

    local spec = vehicle.spec_proWorkCamera
    local _, actionEventId = vehicle:addActionEvent(spec.actionEvents, InputAction[actionName], vehicle, proWorkCamera.actionCallback, triggerKeyUp, triggerKeyDown, triggerAlways, true, nil)
    if actionEventId ~= nil and g_inputBinding ~= nil and g_inputBinding.setActionEventTextVisibility ~= nil then
        g_inputBinding:setActionEventTextVisibility(actionEventId, false)
    end
end

function proWorkCamera:actionCallback(actionName, keyStatus, callbackState, isAnalog, isMouse, deviceCategory)
    local spec = self.spec_proWorkCamera
    if spec == nil then
        return
    end

    if actionName == "pwcCameraCycle" and keyStatus >= 0.5 then
        proWorkCamera.cycleCameraMode(self)
    elseif not proWorkCamera.isModEnabled(spec) and not proWorkCamera.isManualAction(actionName) then
        return
    elseif actionName == "pwcKeepRotationHold" then
        spec.keepRotationPressed = keyStatus >= 0.5
    elseif actionName == "pwcCabPeekHold" then
        spec.cabPeekHoldPressed = keyStatus >= 0.5
    elseif actionName == "pwcCabPeekToggle" and keyStatus >= 0.5 then
        spec.cabPeekToggleActive = not spec.cabPeekToggleActive
    elseif actionName == "pwcKeepRotationToggle" and keyStatus >= 0.5 then
        if spec.currentCameraIsInside then
            spec.keepRotationToggleInside = not spec.keepRotationToggleInside
            spec.keepRotation = spec.keepRotationToggleInside
        else
            spec.keepRotationToggleOutside = not spec.keepRotationToggleOutside
            spec.keepRotation = spec.keepRotationToggleOutside
        end
        proWorkCamera.printStatus(spec)
        proWorkCamera.resetAutoCenter(spec)
    elseif actionName == "pwcRearCameraToggle" and keyStatus >= 0.5 then
        spec.rearCameraEnabled = not spec.rearCameraEnabled
        proWorkCamera.resetAutoCenter(spec)
        proWorkCamera.printStatus(spec)
        proWorkCamera.sendSettingsEvent(self)
    elseif actionName == "pwcAutoCenterToggle" and keyStatus >= 0.5 then
        spec.autoCenterEnabled = not spec.autoCenterEnabled
        proWorkCamera.resetAutoCenter(spec)
        proWorkCamera.printStatus(spec)
        proWorkCamera.sendSettingsEvent(self)
    elseif actionName == "pwcSmoothRotationToggle" and keyStatus >= 0.5 then
        spec.smoothRotationEnabled = not spec.smoothRotationEnabled
        proWorkCamera.resetSmoothRotation(spec)
        proWorkCamera.printStatus(spec)
        proWorkCamera.sendSettingsEvent(self)
    elseif actionName == "pwcLookForward" or actionName == "pwcLookBackward" or actionName == "pwcLookLeft" or actionName == "pwcLookRight" then
        proWorkCamera.handleLookAction(self, actionName, keyStatus)
    end
end

function proWorkCamera.cycleCameraMode(vehicle)
    local spec = vehicle.spec_proWorkCamera

    proWorkCamera.sanitizeSettings(spec, vehicle)

    if spec.insideRotationMode <= proWorkCamera.MODE_OFF and spec.outsideRotationMode <= proWorkCamera.MODE_OFF then
        proWorkCamera.setCameraMode(spec, proWorkCamera.MODE_NORMAL, proWorkCamera.MODE_OFF)
    elseif spec.insideRotationMode > proWorkCamera.MODE_OFF and spec.outsideRotationMode <= proWorkCamera.MODE_OFF then
        proWorkCamera.setCameraMode(spec, proWorkCamera.MODE_NORMAL, proWorkCamera.MODE_NORMAL)
    else
        proWorkCamera.setCameraMode(spec, proWorkCamera.MODE_OFF, proWorkCamera.MODE_OFF)
    end

    if not proWorkCamera.isModEnabled(spec) then
        proWorkCamera.resetRuntime(spec)
    end

    proWorkCamera.sendSettingsEvent(vehicle)
end

function proWorkCamera.handleLookAction(vehicle, actionName, keyStatus)
    local spec = vehicle.spec_proWorkCamera
    local camera = proWorkCamera.getCurrentCamera(vehicle)
    if camera == nil then
        return
    end

    proWorkCamera.resetAutoCenter(spec)

    if keyStatus >= 0.5 then
        if spec.peekMode and spec.previousLookYaw == nil then
            spec.previousLookYaw = normalizePi((camera.rotY or 0) - (camera.origRotY or 0))
        elseif not spec.peekMode then
            spec.previousLookYaw = nil
        end
        spec.pendingLookYaw = proWorkCamera.getLookYaw(vehicle, actionName)
    elseif spec.peekMode and spec.previousLookYaw ~= nil then
        spec.pendingLookYaw = spec.previousLookYaw
        spec.previousLookYaw = nil
    end
end

function proWorkCamera.getLookYaw(vehicle, actionName)
    if actionName == "pwcLookForward" then
        return 0
    elseif actionName == "pwcLookBackward" then
        return math.pi
    end

    local camera = proWorkCamera.getCurrentCamera(vehicle)
    local relYaw = 0
    if camera ~= nil then
        relYaw = math.abs(normalizePi((camera.rotY or 0) - (camera.origRotY or 0)))
    end

    local yaw = 0.5 * math.pi
    if relYaw > 0.7 * math.pi then
        yaw = 0.7 * math.pi
    elseif relYaw < 0.3 * math.pi then
        yaw = 0.3 * math.pi
    end

    if actionName == "pwcLookRight" then
        yaw = -yaw
    end

    return yaw
end

function proWorkCamera:onUpdate(dt, isActiveForInput, isActiveForInputIgnoreSelection, isSelected)
    local spec = self.spec_proWorkCamera
    if spec == nil or not self.isClient or not self:getIsActive() or not spec.isEntered then
        return
    end

    proWorkCamera.sanitizeSettings(spec, self)
    proWorkCamera.updateStatus(spec, dt)
    local modEnabled = proWorkCamera.isModEnabled(spec)

    local camera, cameraIndex = proWorkCamera.getCurrentCamera(self)
    if camera == nil then
        proWorkCamera.resetRuntime(spec)
        return
    end

    local isInside = camera.isInside == true
    spec.currentCameraIsInside = isInside

    if modEnabled then
        proWorkCamera.updateDirection(self, spec, dt)
    end

    local rotationMode = modEnabled and (isInside and spec.insideRotationMode or spec.outsideRotationMode) or proWorkCamera.MODE_OFF
    local reverseLook = modEnabled and spec.rearCameraEnabled and (isInside and spec.insideReverseLook or spec.outsideReverseLook)
    local rotationSpeed = isInside and spec.insideRotationSpeed or spec.outsideRotationSpeed

    if isInside
        and g_gameSettings ~= nil
        and g_gameSettings.getValue ~= nil
        and GameSettings ~= nil
        and GameSettings.SETTING ~= nil
        and g_gameSettings:getValue(GameSettings.SETTING.IS_HEAD_TRACKING_ENABLED)
        and isHeadTrackingAvailable ~= nil
        and isHeadTrackingAvailable()
        and camera.headTrackingNode ~= nil
        and not PWCGlobals.rotateWithHeadTracking then
        rotationMode = proWorkCamera.MODE_OFF
        reverseLook = false
    end

    if spec.lastCameraIndex ~= cameraIndex then
        proWorkCamera.switchCamera(self, spec, camera, cameraIndex, modEnabled)
    end

    local keepRotation = spec.keepRotationPressed or (isInside and spec.keepRotationToggleInside or spec.keepRotationToggleOutside)
    spec.keepRotation = keepRotation

    local externalDelta, hasManualRotation = proWorkCamera.getExternalCameraRotation(spec, camera, cameraIndex)
    if hasManualRotation then
        proWorkCamera.resetAutoCenter(spec)
        proWorkCamera.resetRotationTarget(spec)
        spec.lastSteeringFactor = 0
        spec.manualCameraOverrideTimer = MANUAL_CAMERA_OVERRIDE_MS
        proWorkCamera.rememberCameraRotation(spec, camera, cameraIndex)
        return
    end

    if (spec.manualCameraOverrideTimer or 0) > 0
        and not keepRotation
        and spec.pendingLookYaw == nil
        and spec.targetCameraRotY == nil then
        spec.manualCameraOverrideTimer = math.max((spec.manualCameraOverrideTimer or 0) - dt, 0)
        spec.lastSteeringFactor = 0
        proWorkCamera.resetAutoCenter(spec)
        proWorkCamera.rememberCameraRotation(spec, camera, cameraIndex)
        return
    end

    if rotationMode <= 0
        and not reverseLook
        and not keepRotation
        and spec.pendingLookYaw == nil
        and spec.targetCameraRotY == nil
        and (not modEnabled or not spec.autoCenterEnabled) then
        proWorkCamera.rememberCameraRotation(spec, camera, cameraIndex)
        return
    end

    local rotationSource = "direct"

    if keepRotation then
        proWorkCamera.resetRotationTarget(spec)
        local worldYaw = proWorkCamera.getVehicleWorldYaw(self)
        if spec.worldYaw ~= nil and worldYaw ~= nil then
            spec.baseCameraRotY = (spec.baseCameraRotY or camera.rotY or 0) - normalizePi(worldYaw - spec.worldYaw)
        end
        spec.worldYaw = worldYaw
        rotationSource = "keep"
    elseif spec.pendingLookYaw ~= nil then
        spec.baseCameraRotY = (camera.origRotY or 0) + spec.pendingLookYaw
        proWorkCamera.setRotationTarget(spec, spec.baseCameraRotY, "smooth")
        spec.pendingLookYaw = nil
        rotationSource = "smooth"
    elseif spec.targetCameraRotY ~= nil then
        spec.baseCameraRotY = spec.targetCameraRotY
        rotationSource = spec.targetCameraRotYSource or "smooth"
    elseif rotationMode > 0 then
        spec.baseCameraRotY = (spec.baseCameraRotY or camera.rotY or 0) + externalDelta
        rotationSource = "steering"
    else
        spec.baseCameraRotY = camera.rotY or 0
    end

    if reverseLook and not keepRotation and spec.lastForwardState ~= spec.isForward then
        if proWorkCamera.shouldReverseLookTurn(self, camera, spec.baseCameraRotY or camera.rotY or 0, spec.isForward) then
            spec.baseCameraRotY = (spec.baseCameraRotY or 0) + math.pi
            proWorkCamera.setRotationTarget(spec, spec.baseCameraRotY, "smooth")
            rotationSource = "smooth"
        end
        spec.lastForwardState = spec.isForward
    end

    local newRotY = spec.baseCameraRotY or camera.rotY or 0

    if not keepRotation and rotationMode > 0 and rotationSource ~= "smooth" then
        local factor = proWorkCamera.getSteeringFactor(self, rotationMode, dt)
        local isReverseView = proWorkCamera.isReverseView(self, camera, newRotY)
        local rotationFactor = isReverseView and PWCGlobals.cameraRotFactorReverse or PWCGlobals.cameraRotFactor
        local drivingDirectionFactor = spec.isForward == false and -1 or 1
        local steeringDelta = rotationFactor * rotationSpeed * factor * drivingDirectionFactor
        newRotY = newRotY + steeringDelta
        rotationSource = "steering"
    else
        spec.lastSteeringFactor = 0
    end

    if rotationSource == "smooth" then
        proWorkCamera.resetAutoCenter(spec)
    elseif modEnabled then
        local autoCenterRotY, autoCenterApplied = proWorkCamera.updateAutoCenter(self, spec, camera, newRotY, keepRotation, dt)
        if autoCenterApplied then
            newRotY = autoCenterRotY
            rotationSource = "autoCenter"
        end
    else
        proWorkCamera.resetAutoCenter(spec)
    end

    proWorkCamera.applyCameraRotation(self, spec, camera, cameraIndex, newRotY, rotationSource, dt)
end

function proWorkCamera.getCurrentCamera(vehicle)
    if vehicle.spec_enterable == nil or vehicle.spec_enterable.cameras == nil then
        return nil
    end

    local cameraIndex = vehicle.spec_enterable.camIndex
    if type(cameraIndex) ~= "number" then
        return nil
    end

    local camera = vehicle.spec_enterable.cameras[cameraIndex]
    if not proWorkCamera.isValidCamera(vehicle, camera, cameraIndex) then
        return nil
    end

    return camera, cameraIndex
end

function proWorkCamera.isValidCamera(vehicle, camera, cameraIndex)
    if vehicle == nil or vehicle.spec_enterable == nil or vehicle.spec_enterable.cameras == nil then
        return false
    end

    if camera == nil or type(cameraIndex) ~= "number" then
        return false
    end

    if vehicle.spec_enterable.cameras[cameraIndex] ~= camera then
        return false
    end

    return camera.vehicle == vehicle
        and camera.isRotatable == true
        and type(camera.rotY) == "number"
        and type(camera.origRotY) == "number"
end

function proWorkCamera.applyPersistedSettings(vehicle, settings)
    local spec = vehicle ~= nil and vehicle.spec_proWorkCamera or nil
    if spec == nil or settings == nil then
        return
    end

    for _, item in ipairs(PersistedSettings) do
        if settings[item.name] ~= nil then
            spec[item.name] = settings[item.name]
        end
    end

    spec.settingsVersion = SETTINGS_VERSION
    proWorkCamera.sanitizeSettings(spec, vehicle)
end

function proWorkCamera.sendSettingsEvent(vehicle)
    if vehicle == nil or vehicle.isServer == true or ProWorkCameraSettingsEvent == nil then
        return
    end

    if g_client ~= nil and g_client.getServerConnection ~= nil then
        local connection = g_client:getServerConnection()
        if connection ~= nil then
            connection:sendEvent(ProWorkCameraSettingsEvent.new(vehicle))
        end
    end
end

function proWorkCamera.sanitizeSettings(spec, vehicle)
    spec.insideRotationMode = clamp(tonumber(spec.insideRotationMode) or tonumber(PWCGlobals.defaultInsideRotation) or proWorkCamera.MODE_OFF, proWorkCamera.MODE_OFF, proWorkCamera.MODE_STRONG)
    spec.outsideRotationMode = clamp(tonumber(spec.outsideRotationMode) or tonumber(PWCGlobals.defaultOutsideRotation) or proWorkCamera.MODE_OFF, proWorkCamera.MODE_OFF, proWorkCamera.MODE_STRONG)
    spec.insideRotationSpeed = tonumber(spec.insideRotationSpeed) or tonumber(PWCGlobals.defaultInsideRotationSpeed) or 0.5
    spec.outsideRotationSpeed = tonumber(spec.outsideRotationSpeed) or tonumber(PWCGlobals.defaultOutsideRotationSpeed) or 0.5
    spec.insideReverseLook = spec.insideReverseLook == true
    spec.outsideReverseLook = spec.outsideReverseLook == true
    spec.peekMode = spec.peekMode ~= false
    if spec.rearCameraEnabled == nil then
        spec.rearCameraEnabled = proWorkCamera.getDefaultRearCameraEnabled(vehicle)
    else
        spec.rearCameraEnabled = spec.rearCameraEnabled == true
    end
    spec.autoCenterEnabled = spec.autoCenterEnabled == true
    spec.smoothRotationEnabled = spec.smoothRotationEnabled == true
end

function proWorkCamera.isModEnabled(spec)
    if spec == nil then
        return false
    end

    return (tonumber(spec.insideRotationMode) or proWorkCamera.MODE_OFF) > proWorkCamera.MODE_OFF
        or (tonumber(spec.outsideRotationMode) or proWorkCamera.MODE_OFF) > proWorkCamera.MODE_OFF
end

function proWorkCamera.isManualAction(actionName)
    return actionName == "pwcKeepRotationHold"
        or actionName == "pwcKeepRotationToggle"
        or actionName == "pwcCabPeekHold"
        or actionName == "pwcCabPeekToggle"
        or actionName == "pwcLookForward"
        or actionName == "pwcLookBackward"
        or actionName == "pwcLookLeft"
        or actionName == "pwcLookRight"
end

function proWorkCamera.getDefaultRearCameraEnabled(vehicle)
    if PWCGlobals.defaultRearCameraEnabled == true then
        return true
    end

    return proWorkCamera.isTractor(vehicle)
end

function proWorkCamera.isTractor(vehicle)
    if vehicle == nil then
        return false
    end

    local fields = {
        "typeName",
        "vehicleType",
        "category",
        "categoryName"
    }

    if tableFieldHasTractorText(vehicle, fields)
        or tableFieldHasTractorText(vehicle.typeDesc, fields)
        or tableFieldHasTractorText(vehicle.typeDef, fields)
        or tableFieldHasTractorText(vehicle.storeItem, fields) then
        return true
    end

    if vehicle.typeDesc ~= nil and tableFieldHasTractorText(vehicle.typeDesc.storeItem, fields) then
        return true
    end

    return false
end

function proWorkCamera.migrateLegacySettings(vehicle, spec)
    if spec.insideRotationMode == 0 then
        spec.insideRotationMode = proWorkCamera.MODE_NORMAL
    end
    if spec.outsideRotationMode == 0 then
        spec.outsideRotationMode = proWorkCamera.MODE_NORMAL
    end
end

function proWorkCamera.setCameraMode(spec, insideRotationMode, outsideRotationMode)
    spec.insideRotationMode = insideRotationMode
    spec.outsideRotationMode = outsideRotationMode
    spec.insideReverseLook = insideRotationMode > proWorkCamera.MODE_OFF
    spec.outsideReverseLook = outsideRotationMode > proWorkCamera.MODE_OFF

    proWorkCamera.resetSmoothRotation(spec)
    proWorkCamera.printStatus(spec, proWorkCamera.getStatusText(spec))
end

function proWorkCamera.restoreCabPeek(spec)
    if spec == nil then
        return
    end

    local node = spec.cabPeekCameraNode
    local camera = spec.cabPeekCamera
    if node ~= nil and camera ~= nil then
        local translation = spec.cabPeekOriginalTranslation
        if translation ~= nil then
            setTranslation(node, translation[1] or 0, translation[2] or 0, translation[3] or 0)
        else
            setTranslation(node, camera.transX or 0, camera.transY or 0, camera.transZ or 0)
        end
        proWorkCamera.refreshCameraPose(camera)
    end

    spec.cabPeekCameraNode = nil
    spec.cabPeekCamera = nil
    spec.cabPeekOriginalTranslation = nil
    spec.cabPeekLean = 0
end

function proWorkCamera.refreshCameraPose(camera)
    if camera == nil
        or type(camera.setSeparateCameraPose) ~= "function"
        or camera.cameraPositionNode == nil
        or camera.position == nil
        or camera.lookAtPosition == nil
        or camera.upVector == nil then
        return
    end

    camera.position[1], camera.position[2], camera.position[3] = getWorldTranslation(camera.cameraPositionNode)

    if camera.lookAtPosition ~= nil and camera.rotateNode ~= nil then
        local xlook, ylook, zlook = getWorldTranslation(camera.rotateNode)
        camera.lookAtPosition[1] = xlook + (camera.offsetX or 0)
        camera.lookAtPosition[2] = ylook + (camera.offsetY or 0)
        camera.lookAtPosition[3] = zlook + (camera.offsetZ or 0)
    end

    if camera.upVector ~= nil and camera.rotateNode ~= nil then
        local tiltOffset = 0
        if type(camera.getTiltDirectionOffset) == "function" then
            tiltOffset = camera:getTiltDirectionOffset()
        end
        camera.upVector[1], camera.upVector[2], camera.upVector[3] = localDirectionToWorld(camera.rotateNode, tiltOffset, 1, 0)
    end

    camera:setSeparateCameraPose()
end

function proWorkCamera.updateCabPeek(spec, camera, dt)
    if camera == nil or camera.isInside ~= true or camera.cameraPositionNode == nil then
        proWorkCamera.restoreCabPeek(spec)
        return
    end

    local node = camera.cameraPositionNode
    if spec.cabPeekCameraNode ~= nil and spec.cabPeekCameraNode ~= node then
        proWorkCamera.restoreCabPeek(spec)
    end

    if spec.cabPeekOriginalTranslation == nil then
        local x, y, z = getTranslation(node)
        spec.cabPeekOriginalTranslation = { x, y, z }
    end

    spec.cabPeekCameraNode = node
    spec.cabPeekCamera = camera
    local isCabPeekActive = spec.cabPeekHoldPressed == true or spec.cabPeekToggleActive == true
    local targetLean = isCabPeekActive and 1 or 0
    local currentLean = spec.cabPeekLean or 0
    local maxChange = CAB_PEEK_SPEED * dt
    local newLean = currentLean + clamp(targetLean - currentLean, -maxChange, maxChange)
    if math.abs(newLean) < 0.00001 then
        newLean = 0
    end

    if newLean == 0 and not isCabPeekActive then
        proWorkCamera.restoreCabPeek(spec)
        return
    end

    local baseTranslation = spec.cabPeekOriginalTranslation
    local baseX = baseTranslation ~= nil and baseTranslation[1] or camera.transX or 0
    local baseY = baseTranslation ~= nil and baseTranslation[2] or camera.transY or 0
    local baseZ = baseTranslation ~= nil and baseTranslation[3] or camera.transZ or 0
    local lookYaw = normalizePi((camera.rotY or 0) - (camera.origRotY or 0))
    local offset = CAB_PEEK_OFFSET_Z * newLean
    setTranslation(node, baseX + math.sin(lookYaw) * offset, baseY, baseZ + math.cos(lookYaw) * offset)
    proWorkCamera.refreshCameraPose(camera)

    spec.cabPeekLean = newLean
end

function proWorkCamera.vehicleCameraUpdate(camera, superFunc, dt)
    if superFunc ~= nil then
        superFunc(camera, dt)
    end

    if camera == nil or camera.vehicle == nil or camera.vehicle.isClient ~= true then
        return
    end

    local vehicle = camera.vehicle
    if vehicle.getIsActive ~= nil and not vehicle:getIsActive() then
        return
    end

    local currentCamera = proWorkCamera.getCurrentCamera(vehicle)
    if currentCamera ~= camera then
        return
    end

    local spec = vehicle.spec_proWorkCamera
    if spec == nil or not spec.isEntered then
        return
    end

    if not proWorkCamera.isModEnabled(spec)
        and spec.cabPeekHoldPressed ~= true
        and spec.cabPeekToggleActive ~= true
        and (spec.cabPeekLean or 0) <= 0 then
        proWorkCamera.restoreCabPeek(spec)
        return
    end

    proWorkCamera.updateCabPeek(spec, camera, dt or 0)
end

function proWorkCamera.switchCamera(vehicle, spec, camera, cameraIndex, resetToForward)
    if spec.lastCameraIndex ~= nil
        and spec.rotationStateCameraIndex == spec.lastCameraIndex
        and spec.baseCameraRotY ~= nil
        and spec.lastCameraRotY ~= nil then
        local oldCamera = vehicle.spec_enterable.cameras[spec.lastCameraIndex]
        if proWorkCamera.isValidCamera(vehicle, oldCamera, spec.lastCameraIndex) then
            if proWorkCamera.getKeepRotationForCamera(spec, oldCamera) then
                oldCamera.rotY = proWorkCamera.limitCameraRotation(vehicle, oldCamera, spec.baseCameraRotY + (oldCamera.rotY or 0) - spec.lastCameraRotY)
            elseif resetToForward then
                proWorkCamera.resetCameraToForward(vehicle, oldCamera)
            end
        end
    end

    proWorkCamera.resetRuntime(spec)
    proWorkCamera.initializeCameraState(vehicle, spec, camera, cameraIndex, resetToForward == true, false)
end

function proWorkCamera.initializeCameraState(vehicle, spec, camera, cameraIndex, resetToForward, resetDirectionToForward)
    if not proWorkCamera.isValidCamera(vehicle, camera, cameraIndex) then
        return
    end

    local keepRotation = proWorkCamera.getKeepRotationForCamera(spec, camera)
    if resetToForward and not keepRotation then
        proWorkCamera.resetCameraToForward(vehicle, camera)
    end

    if resetDirectionToForward then
        spec.isForward = true
        spec.lastForwardState = true
        spec.directionInitialized = false
    end

    spec.lastCameraIndex = cameraIndex
    spec.rotationStateCameraIndex = cameraIndex
    spec.baseCameraRotY = camera.rotY
    spec.lastCameraRotY = camera.rotY
    spec.targetCameraRotY = nil
    spec.targetCameraRotYSource = nil
    spec.lastAppliedCameraRotY = camera.rotY
    spec.lastAppliedCameraIndex = cameraIndex
    spec.lastForwardState = spec.isForward
    spec.worldYaw = proWorkCamera.getVehicleWorldYaw(vehicle)
    spec.keepRotation = keepRotation
end

function proWorkCamera.getKeepRotationForCamera(spec, camera)
    if spec == nil or camera == nil then
        return false
    end

    local toggleActive = camera.isInside and spec.keepRotationToggleInside or spec.keepRotationToggleOutside
    return spec.keepRotationPressed == true or toggleActive == true
end

function proWorkCamera.resetCameraToForward(vehicle, camera)
    if vehicle == nil or camera == nil then
        return
    end

    camera.rotY = proWorkCamera.limitCameraRotation(vehicle, camera, camera.origRotY or camera.rotY or 0)
end

function proWorkCamera.resetRuntime(spec)
    proWorkCamera.restoreCabPeek(spec)
    spec.cabPeekHoldPressed = false
    spec.cabPeekToggleActive = false
    spec.lastCameraIndex = nil
    spec.rotationStateCameraIndex = nil
    spec.baseCameraRotY = nil
    spec.lastCameraRotY = nil
    spec.targetCameraRotY = nil
    spec.targetCameraRotYSource = nil
    spec.lastAppliedCameraRotY = nil
    spec.lastAppliedCameraIndex = nil
    spec.lastForwardState = spec.isForward
    spec.pendingLookYaw = nil
    spec.previousLookYaw = nil
    spec.worldYaw = nil
    spec.lastSteeringFactor = 0
    spec.directionInitialized = false
    spec.manualCameraOverrideTimer = 0
    proWorkCamera.resetAutoCenter(spec)
    proWorkCamera.resetSmoothRotation(spec)
end

function proWorkCamera.updateDirection(vehicle, spec, dt)
    local isForward, _, isReliable = proWorkCamera.getMovementDirection(vehicle)

    if not isReliable then
        return
    end

    if not spec.directionInitialized then
        spec.isForward = isForward
        spec.directionInitialized = true
        return
    end

    spec.isForward = isForward
end

function proWorkCamera.getMovementDirection(vehicle)
    local speed = 0
    if vehicle.getLastSpeed ~= nil then
        speed = math.abs(vehicle:getLastSpeed() or 0)
    end

    if speed < DIRECTION_SPEED_EPSILON then
        return vehicle.spec_proWorkCamera ~= nil and vehicle.spec_proWorkCamera.isForward or true, speed, false
    end

    local motor = vehicle.spec_motorized ~= nil and vehicle.spec_motorized.motor or nil
    if motor ~= nil and type(motor.getDrivingDirection) == "function" then
        local direction = motor:getDrivingDirection()
        if direction == -1 then
            return false, speed, true
        elseif direction == 1 then
            return true, speed, true
        end
    end

    return vehicle.spec_proWorkCamera ~= nil and vehicle.spec_proWorkCamera.isForward or true, speed, false
end

function proWorkCamera.printStatus(spec, text)
    spec.statusText = text or proWorkCamera.getStatusText(spec)
    spec.statusTimer = STATUS_TIME_MS
end

function proWorkCamera.getStatusText(spec)
    local modeTextKey = proWorkCamera.getStatusModeTextKey(spec)
    local modeTextFallback = proWorkCamera.getStatusModeTextFallback(modeTextKey)

    local onText = getText("pwc_status_on", "On")
    local offText = getText("pwc_status_off", "Off")
    local autoCenterText = spec.autoCenterEnabled and onText or offText
    local rearCameraText = spec.rearCameraEnabled and onText or offText
    local keepText = spec.keepRotation and onText or offText
    local smoothText = spec.smoothRotationEnabled and onText or offText

    return string.format(
        "%s=%s\n%s %s | %s %s | %s %s | %s %s",
        getText("pwc_status_pwc", "PWC"),
        getText(modeTextKey, modeTextFallback),
        getText("pwc_status_autocenter_short", "AC"),
        autoCenterText,
        getText("pwc_status_rear_camera_short", "Rear"),
        rearCameraText,
        getText("pwc_status_keep", "Keep"),
        keepText,
        getText("pwc_status_smooth", "Smooth"),
        smoothText
    )
end

function proWorkCamera.getStatusModeTextKey(spec)
    local insideActive = (tonumber(spec.insideRotationMode) or proWorkCamera.MODE_OFF) > proWorkCamera.MODE_OFF
    local outsideActive = (tonumber(spec.outsideRotationMode) or proWorkCamera.MODE_OFF) > proWorkCamera.MODE_OFF

    if insideActive and outsideActive then
        return "pwc_status_mode_all"
    elseif insideActive then
        return "pwc_status_mode_inside"
    elseif outsideActive then
        return "pwc_status_mode_outside"
    end

    return "pwc_status_mode_off"
end

function proWorkCamera.getStatusModeTextFallback(modeTextKey)
    if modeTextKey == "pwc_status_mode_all" then
        return "All Cameras"
    elseif modeTextKey == "pwc_status_mode_inside" then
        return "Inside Camera"
    elseif modeTextKey == "pwc_status_mode_outside" then
        return "Outside Camera"
    end

    return "Off"
end

function proWorkCamera.updateStatus(spec, dt)
    if spec.statusTimer <= 0 then
        return
    end

    if g_currentMission ~= nil and g_currentMission.addExtraPrintText ~= nil then
        g_currentMission:addExtraPrintText(spec.statusText or proWorkCamera.getStatusText(spec))
    end
    spec.statusTimer = spec.statusTimer - dt
    if spec.statusTimer <= 0 then
        spec.statusText = nil
    end
end

function proWorkCamera.resetAutoCenter(spec)
    spec.autoCenterWaitTimer = 0
    spec.autoCenterActive = false
    spec.autoCenterTimer = 0
    spec.autoCenterStartRotY = nil
    spec.autoCenterTargetRotY = nil
end

function proWorkCamera.resetRotationTarget(spec)
    spec.targetCameraRotY = nil
    spec.targetCameraRotYSource = nil
end

function proWorkCamera.resetSmoothRotation(spec)
    proWorkCamera.resetRotationTarget(spec)
end

function proWorkCamera.setRotationTarget(spec, targetRotY, source)
    spec.targetCameraRotY = targetRotY
    spec.targetCameraRotYSource = source or "smooth"
end

function proWorkCamera.rememberCameraRotation(spec, camera, cameraIndex)
    if spec == nil or camera == nil then
        return
    end

    spec.lastAppliedCameraRotY = camera.rotY
    spec.lastAppliedCameraIndex = cameraIndex
    spec.lastCameraRotY = camera.rotY
end

function proWorkCamera.getExternalCameraRotation(spec, camera, cameraIndex)
    if spec == nil or camera == nil or spec.lastAppliedCameraIndex ~= cameraIndex or spec.lastAppliedCameraRotY == nil then
        return 0, false
    end

    local delta = normalizePi((camera.rotY or spec.lastAppliedCameraRotY) - spec.lastAppliedCameraRotY)
    return delta, math.abs(delta) > MANUAL_ROTATION_EPSILON
end

function proWorkCamera.applyCameraRotation(vehicle, spec, camera, cameraIndex, targetRotY, source, dt)
    local limitedTargetRotY = proWorkCamera.limitCameraRotation(vehicle, camera, targetRotY or camera.rotY or 0)
    local newRotY = limitedTargetRotY

    if source == "smooth" and spec.smoothRotationEnabled then
        local smoothTime = math.max(tonumber(PWCGlobals.smoothRotationTime) or 250, 1)
        local currentRotY = camera.rotY or newRotY
        local offset = normalizePi(limitedTargetRotY - currentRotY)
        local maxStep = math.pi * (dt or 0) / smoothTime

        if math.abs(offset) > maxStep then
            newRotY = currentRotY + clamp(offset, -maxStep, maxStep)
        else
            proWorkCamera.resetRotationTarget(spec)
        end
    else
        proWorkCamera.resetRotationTarget(spec)
    end

    camera.rotY = proWorkCamera.limitCameraRotation(vehicle, camera, newRotY)
    proWorkCamera.rememberCameraRotation(spec, camera, cameraIndex)
    return camera.rotY
end

function proWorkCamera.updateAutoCenter(vehicle, spec, camera, newRotY, keepRotation, dt)
    if not spec.autoCenterEnabled or keepRotation or spec.pendingLookYaw ~= nil or spec.previousLookYaw ~= nil then
        proWorkCamera.resetAutoCenter(spec)
        return newRotY, false
    end

    if math.abs(spec.lastSteeringFactor or 0) > AUTO_CENTER_STEERING_EPSILON then
        proWorkCamera.resetAutoCenter(spec)
        return newRotY, false
    end

    spec.autoCenterWaitTimer = (spec.autoCenterWaitTimer or 0) + dt
    if spec.autoCenterWaitTimer < AUTO_CENTER_WAIT_MS then
        return newRotY, false
    end

    local targetRotY = proWorkCamera.getAutoCenterTargetRotY(camera, spec.isForward)
    local offset = normalizePi(targetRotY - newRotY)
    if math.abs(offset) <= AUTO_CENTER_DEADZONE then
        return newRotY, false
    end

    local maxChange = AUTO_CENTER_SPEED * dt
    newRotY = newRotY + clamp(offset, -maxChange, maxChange)
    spec.baseCameraRotY = newRotY

    return newRotY, true
end

function proWorkCamera.getAutoCenterTargetRotY(camera, isForward)
    local forwardRotY = camera.origRotY or 0
    if isForward == false then
        return forwardRotY + math.pi
    end

    return forwardRotY
end

function proWorkCamera.getSteeringFactor(vehicle, rotationMode, dt)
    local steering = 0
    if vehicle.rotatedTime ~= nil and vehicle.maxRotTime ~= nil and vehicle.minRotTime ~= nil then
        if vehicle.rotatedTime > 0 and vehicle.maxRotTime ~= 0 then
            steering = vehicle.rotatedTime / vehicle.maxRotTime
        elseif vehicle.rotatedTime < 0 and vehicle.minRotTime ~= 0 then
            steering = vehicle.rotatedTime / vehicle.minRotTime
            steering = -steering
        end
    end

    local sign = steering < 0 and -1 or 1
    steering = math.abs(steering)
    if steering < 0.1 then
        steering = 0
    else
        steering = ((steering - 0.1) / 0.9) ^ 2
    end

    local modeFactor = 1
    if rotationMode == proWorkCamera.MODE_LIGHT then
        modeFactor = 0.5
    elseif rotationMode == proWorkCamera.MODE_STRONG then
        modeFactor = 1.5
    end

    local target = sign * steering * modeFactor
    local spec = vehicle.spec_proWorkCamera
    local maxChange = PWCGlobals.cameraRotTime * dt
    spec.lastSteeringFactor = spec.lastSteeringFactor + clamp(target - spec.lastSteeringFactor, -maxChange, maxChange)
    return spec.lastSteeringFactor
end

function proWorkCamera.isReverseView(vehicle, camera, newRotY)
    return math.abs(normalizePi((newRotY or camera.rotY or 0) - (camera.origRotY or 0))) > math.pi * 0.5
end

function proWorkCamera.shouldReverseLookTurn(vehicle, camera, rotY, isForward)
    local isReverseView = proWorkCamera.isReverseView(vehicle, camera, rotY)
    return (isForward and isReverseView) or (not isForward and not isReverseView)
end

function proWorkCamera.getVehicleWorldYaw(vehicle)
    local node = vehicle.rootNode
    if node == nil and vehicle.components ~= nil and vehicle.components[1] ~= nil then
        node = vehicle.components[1].node
    end

    if node == nil then
        return nil
    end

    local x, _, z = localDirectionToWorld(node, 0, 0, 1)
    return math.atan2(x, z)
end

function proWorkCamera.limitCameraRotation(vehicle, camera, rotY)
    local specCabView = vehicle.spec_cabView or vehicle["spec_FS22_CabView.cabView"]

    if type(specCabView) == "table" and camera.isInside then
        if specCabView.rotationOffset == nil then
            return clamp(rotY, 0, TWO_PI)
        end
        return clamp(rotY, -0.1 * math.pi + specCabView.rotationOffset, 2.1 * math.pi + specCabView.rotationOffset)
    end

    return normalizeCamera(rotY)
end
