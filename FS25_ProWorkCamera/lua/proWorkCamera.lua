--
-- Pro Work Camera vehicle specialization.
--

proWorkCamera = {}

proWorkCamera.MODE_OFF = 0
proWorkCamera.MODE_LIGHT = 1
proWorkCamera.MODE_NORMAL = 2
proWorkCamera.MODE_STRONG = 3

local TWO_PI = math.pi * 2
local STATUS_TIME_MS = 3000
local AUTO_CENTER_WAIT_MS = 800
local AUTO_CENTER_SPEED = 0.00025
local AUTO_CENTER_DEADZONE = math.rad(1)
local AUTO_CENTER_STEERING_EPSILON = 0.02
local MANUAL_ROTATION_EPSILON = 0.001
local DIRECTION_SPEED_EPSILON = 0.25
local DIRECTION_DEBOUNCE_MS = 250
local CAB_PEEK_SPEED = 0.0012
local CAB_PEEK_OFFSET_Z = 0.35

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

function proWorkCamera.prerequisitesPresent(specializations)
    return SpecializationUtil.hasSpecialization(Drivable, specializations)
        and SpecializationUtil.hasSpecialization(Enterable, specializations)
        and SpecializationUtil.hasSpecialization(Motorized, specializations)
        and SpecializationUtil.hasSpecialization(Wheels, specializations)
end

function proWorkCamera.initSpecialization()
    local schemaSavegame = Vehicle.xmlSchemaSavegame
    if schemaSavegame ~= nil then
        local base = "vehicles.vehicle(?).proWorkCamera"
        schemaSavegame:register(XMLValueType.INT, base .. "#insideRotationMode", "Pro Work Camera inside rotation mode")
        schemaSavegame:register(XMLValueType.INT, base .. "#outsideRotationMode", "Pro Work Camera outside rotation mode")
        schemaSavegame:register(XMLValueType.BOOL, base .. "#insideReverseLook", "Pro Work Camera inside reverse look")
        schemaSavegame:register(XMLValueType.BOOL, base .. "#outsideReverseLook", "Pro Work Camera outside reverse look")
        schemaSavegame:register(XMLValueType.BOOL, base .. "#peekMode", "Pro Work Camera peek mode")
        schemaSavegame:register(XMLValueType.BOOL, base .. "#autoCenterEnabled", "Pro Work Camera auto-center enabled")
        schemaSavegame:register(XMLValueType.FLOAT, base .. "#insideRotationSpeed", "Pro Work Camera inside rotation speed")
        schemaSavegame:register(XMLValueType.FLOAT, base .. "#outsideRotationSpeed", "Pro Work Camera outside rotation speed")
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
    local spec = {}
    self.spec_proWorkCamera = spec

    spec.isEntered = false
    spec.isForward = true
    spec.currentCameraIsInside = false
    spec.lastCameraIndex = nil
    spec.baseCameraRotY = nil
    spec.lastCameraRotY = nil
    spec.lastForwardState = true
    spec.directionInitialized = false
    spec.directionCandidate = nil
    spec.directionCandidateTimer = 0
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
    spec.actionEvents = {}
    spec.cabPeekHoldPressed = false
    spec.cabPeekToggleActive = false
    spec.cabPeekLean = 0
    spec.cabPeekCameraNode = nil

    spec.insideRotationMode = PWCGlobals.defaultInsideRotation
    spec.outsideRotationMode = PWCGlobals.defaultOutsideRotation
    spec.insideReverseLook = PWCGlobals.defaultInsideReverseLook
    spec.outsideReverseLook = PWCGlobals.defaultOutsideReverseLook
    spec.peekMode = PWCGlobals.peekMode
    spec.autoCenterEnabled = PWCGlobals.defaultAutoCenter
    spec.insideRotationSpeed = PWCGlobals.defaultInsideRotationSpeed
    spec.outsideRotationSpeed = PWCGlobals.defaultOutsideRotationSpeed
end

function proWorkCamera:onPostLoad(savegame)
    local spec = self.spec_proWorkCamera
    if spec == nil or savegame == nil or savegame.xmlFile == nil then
        return
    end

    local key = savegame.key .. ".proWorkCamera"
    spec.insideRotationMode = savegame.xmlFile:getValue(key .. "#insideRotationMode", spec.insideRotationMode)
    spec.outsideRotationMode = savegame.xmlFile:getValue(key .. "#outsideRotationMode", spec.outsideRotationMode)
    spec.insideReverseLook = savegame.xmlFile:getValue(key .. "#insideReverseLook", spec.insideReverseLook)
    spec.outsideReverseLook = savegame.xmlFile:getValue(key .. "#outsideReverseLook", spec.outsideReverseLook)
    spec.peekMode = savegame.xmlFile:getValue(key .. "#peekMode", spec.peekMode)
    spec.autoCenterEnabled = savegame.xmlFile:getValue(key .. "#autoCenterEnabled", spec.autoCenterEnabled)
    spec.insideRotationSpeed = savegame.xmlFile:getValue(key .. "#insideRotationSpeed", spec.insideRotationSpeed)
    spec.outsideRotationSpeed = savegame.xmlFile:getValue(key .. "#outsideRotationSpeed", spec.outsideRotationSpeed)
    proWorkCamera.sanitizeSettings(spec)
end

function proWorkCamera:saveToXMLFile(xmlFile, key, usedModNames)
    local spec = self.spec_proWorkCamera
    if spec == nil then
        return
    end

    proWorkCamera.sanitizeSettings(spec)

    local base = key .. ".proWorkCamera"
    xmlFile:setValue(base .. "#insideRotationMode", spec.insideRotationMode)
    xmlFile:setValue(base .. "#outsideRotationMode", spec.outsideRotationMode)
    xmlFile:setValue(base .. "#insideReverseLook", spec.insideReverseLook)
    xmlFile:setValue(base .. "#outsideReverseLook", spec.outsideReverseLook)
    xmlFile:setValue(base .. "#peekMode", spec.peekMode)
    xmlFile:setValue(base .. "#autoCenterEnabled", spec.autoCenterEnabled)
    xmlFile:setValue(base .. "#insideRotationSpeed", spec.insideRotationSpeed)
    xmlFile:setValue(base .. "#outsideRotationSpeed", spec.outsideRotationSpeed)
end

function proWorkCamera:onEnterVehicle()
    local spec = self.spec_proWorkCamera
    if spec ~= nil then
        spec.isEntered = true
        proWorkCamera.resetRuntime(spec)
    end
end

function proWorkCamera:onLeaveVehicle()
    local spec = self.spec_proWorkCamera
    if spec ~= nil then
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
        proWorkCamera.addAction(self, "pwcCameraCycle", false, true, false)
        proWorkCamera.addAction(self, "pwcLookForward", true, true, false)
        proWorkCamera.addAction(self, "pwcLookBackward", true, true, false)
        proWorkCamera.addAction(self, "pwcLookLeft", true, true, false)
        proWorkCamera.addAction(self, "pwcLookRight", true, true, false)
        proWorkCamera.addAction(self, "pwcKeepRotationHold", true, false, true)
        proWorkCamera.addAction(self, "pwcKeepRotationToggle", false, true, false)
        proWorkCamera.addAction(self, "pwcAutoCenterToggle", false, true, false)
        proWorkCamera.addAction(self, "pwcCabPeekHold", true, true, false)
        proWorkCamera.addAction(self, "pwcCabPeekToggle", false, true, false)
    end
end

function proWorkCamera.addAction(vehicle, actionName, triggerKeyUp, triggerKeyDown, triggerAlways)
    if InputAction[actionName] == nil then
        return
    end

    local spec = vehicle.spec_proWorkCamera
    local _, eventName = vehicle:addActionEvent(spec.actionEvents, InputAction[actionName], vehicle, proWorkCamera.actionCallback, triggerKeyUp, triggerKeyDown, triggerAlways, true, nil)
    if g_inputBinding ~= nil and g_inputBinding.events ~= nil and g_inputBinding.events[eventName] ~= nil then
        g_inputBinding.events[eventName].displayPriority = 3
    end
end

function proWorkCamera:actionCallback(actionName, keyStatus, callbackState, isAnalog, isMouse, deviceCategory)
    local spec = self.spec_proWorkCamera
    if spec == nil then
        return
    end

    if actionName == "pwcCameraCycle" and keyStatus >= 0.5 then
        proWorkCamera.cycleCameraMode(self)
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
        proWorkCamera.printStatus(spec, getText(spec.keepRotation and "pwc_keep_on" or "pwc_keep_off"))
        proWorkCamera.resetAutoCenter(spec)
    elseif actionName == "pwcAutoCenterToggle" and keyStatus >= 0.5 then
        spec.autoCenterEnabled = not spec.autoCenterEnabled
        proWorkCamera.resetAutoCenter(spec)
        proWorkCamera.printStatus(spec, getText(spec.autoCenterEnabled and "pwc_autocenter_on" or "pwc_autocenter_off"))
    elseif actionName == "pwcLookForward" or actionName == "pwcLookBackward" or actionName == "pwcLookLeft" or actionName == "pwcLookRight" then
        proWorkCamera.handleLookAction(self, actionName, keyStatus)
    end
end

function proWorkCamera.cycleCameraMode(vehicle)
    local spec = vehicle.spec_proWorkCamera

    if spec.insideReverseLook and spec.outsideReverseLook then
        spec.insideRotationMode = proWorkCamera.MODE_OFF
        spec.outsideRotationMode = proWorkCamera.MODE_OFF
        spec.insideReverseLook = false
        spec.outsideReverseLook = false
        proWorkCamera.printStatus(spec, getText("pwc_mode_off", "Pro Work Camera: off"))
    elseif spec.insideReverseLook then
        spec.insideRotationMode = proWorkCamera.MODE_NORMAL
        spec.outsideRotationMode = proWorkCamera.MODE_NORMAL
        spec.insideReverseLook = true
        spec.outsideReverseLook = true
        proWorkCamera.printStatus(spec, getText("pwc_mode_all", "Pro Work Camera: inside and outside cameras"))
    else
        spec.insideRotationMode = proWorkCamera.MODE_NORMAL
        spec.outsideRotationMode = proWorkCamera.MODE_OFF
        spec.insideReverseLook = true
        spec.outsideReverseLook = false
        proWorkCamera.printStatus(spec, getText("pwc_mode_inside", "Pro Work Camera: inside camera"))
    end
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

    proWorkCamera.sanitizeSettings(spec)
    proWorkCamera.updateStatus(spec, dt)

    local camera, cameraIndex = proWorkCamera.getCurrentCamera(self)
    if camera == nil then
        proWorkCamera.resetRuntime(spec)
        return
    end

    local isInside = camera.isInside == true
    spec.currentCameraIsInside = isInside
    proWorkCamera.updateDirection(self, spec, dt)

    local rotationMode = isInside and spec.insideRotationMode or spec.outsideRotationMode
    local reverseLook = isInside and spec.insideReverseLook or spec.outsideReverseLook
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
        proWorkCamera.switchCamera(self, spec, camera, cameraIndex)
    end

    local keepRotation = spec.keepRotationPressed or (isInside and spec.keepRotationToggleInside or spec.keepRotationToggleOutside)
    spec.keepRotation = keepRotation

    local delta = normalizePi((camera.rotY or 0) - (spec.lastCameraRotY or camera.rotY or 0))
    local hasManualRotation = math.abs(delta) > MANUAL_ROTATION_EPSILON
    if hasManualRotation then
        proWorkCamera.resetAutoCenter(spec)
    end

    if rotationMode <= 0 and not reverseLook and not keepRotation and spec.pendingLookYaw == nil and not spec.autoCenterEnabled then
        spec.lastCameraRotY = camera.rotY
        return
    end

    if keepRotation then
        local worldYaw = proWorkCamera.getVehicleWorldYaw(self)
        if spec.worldYaw ~= nil and worldYaw ~= nil then
            spec.baseCameraRotY = (spec.baseCameraRotY or camera.rotY or 0) - normalizePi(worldYaw - spec.worldYaw)
        end
        spec.worldYaw = worldYaw
    elseif spec.pendingLookYaw ~= nil then
        spec.baseCameraRotY = (camera.origRotY or 0) + spec.pendingLookYaw
        spec.pendingLookYaw = nil
    elseif rotationMode > 0 then
        spec.baseCameraRotY = (spec.baseCameraRotY or camera.rotY or 0) + delta
    else
        spec.baseCameraRotY = camera.rotY or 0
    end

    if reverseLook and not keepRotation and spec.lastForwardState ~= spec.isForward then
        if proWorkCamera.shouldReverseLookTurn(self, camera, spec.baseCameraRotY or camera.rotY or 0, spec.isForward) then
            spec.baseCameraRotY = (spec.baseCameraRotY or 0) + math.pi
        end
        spec.lastForwardState = spec.isForward
    end

    local newRotY = spec.baseCameraRotY or camera.rotY or 0

    if not keepRotation and rotationMode > 0 then
        local factor = proWorkCamera.getSteeringFactor(self, rotationMode, dt)
        local isReverseView = proWorkCamera.isReverseView(self, camera, newRotY)
        local rotationFactor = isReverseView and PWCGlobals.cameraRotFactorReverse or PWCGlobals.cameraRotFactor
        newRotY = newRotY + rotationFactor * rotationSpeed * factor
    else
        spec.lastSteeringFactor = 0
    end

    newRotY = proWorkCamera.updateAutoCenter(self, spec, camera, newRotY, keepRotation, dt)

    camera.rotY = proWorkCamera.limitCameraRotation(self, camera, newRotY)
    spec.lastCameraRotY = camera.rotY
end

function proWorkCamera.getCurrentCamera(vehicle)
    if vehicle.spec_enterable == nil or vehicle.spec_enterable.cameras == nil then
        return nil
    end

    local cameraIndex = vehicle.spec_enterable.camIndex
    local camera = vehicle.spec_enterable.cameras[cameraIndex]
    if camera == nil or camera.vehicle ~= vehicle or not camera.isRotatable then
        return nil
    end

    return camera, cameraIndex
end

function proWorkCamera.sanitizeSettings(spec)
    spec.insideRotationMode = clamp(tonumber(spec.insideRotationMode) or tonumber(PWCGlobals.defaultInsideRotation) or proWorkCamera.MODE_OFF, proWorkCamera.MODE_OFF, proWorkCamera.MODE_STRONG)
    spec.outsideRotationMode = clamp(tonumber(spec.outsideRotationMode) or tonumber(PWCGlobals.defaultOutsideRotation) or proWorkCamera.MODE_OFF, proWorkCamera.MODE_OFF, proWorkCamera.MODE_STRONG)
    spec.insideRotationSpeed = tonumber(spec.insideRotationSpeed) or tonumber(PWCGlobals.defaultInsideRotationSpeed) or 0.5
    spec.outsideRotationSpeed = tonumber(spec.outsideRotationSpeed) or tonumber(PWCGlobals.defaultOutsideRotationSpeed) or 0.5
    spec.insideReverseLook = spec.insideReverseLook == true
    spec.outsideReverseLook = spec.outsideReverseLook == true
    spec.peekMode = spec.peekMode ~= false
    spec.autoCenterEnabled = spec.autoCenterEnabled == true
end

function proWorkCamera.restoreCabPeek(spec)
    local node = spec.cabPeekCameraNode
    local camera = spec.cabPeekCamera
    if node ~= nil and camera ~= nil then
        setTranslation(node, camera.transX or 0, camera.transY or 0, camera.transZ or 0)
    end

    spec.cabPeekCameraNode = nil
    spec.cabPeekCamera = nil
    spec.cabPeekLean = 0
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

    local lookYaw = normalizePi((camera.rotY or 0) - (camera.origRotY or 0))
    local offset = CAB_PEEK_OFFSET_Z * newLean
    local baseX = camera.transX or 0
    local baseY = camera.transY or 0
    local baseZ = camera.transZ or 0
    setTranslation(node, baseX + math.sin(lookYaw) * offset, baseY, baseZ + math.cos(lookYaw) * offset)

    spec.cabPeekLean = newLean
end

function proWorkCamera.vehicleCameraUpdateAppend(camera, dt)
    if camera == nil or camera.vehicle == nil then
        return
    end

    local spec = camera.vehicle.spec_proWorkCamera
    if spec == nil or not spec.isEntered then
        return
    end

    proWorkCamera.updateCabPeek(spec, camera, dt or 0)
end

function proWorkCamera.switchCamera(vehicle, spec, camera, cameraIndex)
    if spec.lastCameraIndex ~= nil and spec.baseCameraRotY ~= nil and spec.lastCameraRotY ~= nil then
        local oldCamera = vehicle.spec_enterable.cameras[spec.lastCameraIndex]
        if oldCamera ~= nil then
            local resetCamera = oldCamera.resetCameraOnVehicleSwitch
            if resetCamera == nil and g_gameSettings ~= nil and g_gameSettings.getValue ~= nil then
                resetCamera = g_gameSettings:getValue("resetCamera")
            end
            if not resetCamera then
                oldCamera.rotY = proWorkCamera.limitCameraRotation(vehicle, oldCamera, spec.baseCameraRotY + (oldCamera.rotY or 0) - spec.lastCameraRotY)
            end
        end
    end

    proWorkCamera.resetRuntime(spec)
    spec.lastCameraIndex = cameraIndex
    spec.baseCameraRotY = camera.rotY
    spec.lastCameraRotY = camera.rotY
    spec.lastForwardState = spec.isForward
    spec.worldYaw = proWorkCamera.getVehicleWorldYaw(vehicle)
    spec.keepRotation = camera.isInside and spec.keepRotationToggleInside or spec.keepRotationToggleOutside
end

function proWorkCamera.resetRuntime(spec)
    proWorkCamera.restoreCabPeek(spec)
    spec.lastCameraIndex = nil
    spec.baseCameraRotY = nil
    spec.lastCameraRotY = nil
    spec.lastForwardState = spec.isForward
    spec.pendingLookYaw = nil
    spec.previousLookYaw = nil
    spec.worldYaw = nil
    spec.lastSteeringFactor = 0
    spec.directionInitialized = false
    spec.directionCandidate = nil
    spec.directionCandidateTimer = 0
    proWorkCamera.resetAutoCenter(spec)
end

function proWorkCamera.updateDirection(vehicle, spec, dt)
    local isForward, _, isReliable = proWorkCamera.getMovementDirection(vehicle)

    if not isReliable then
        spec.directionCandidate = nil
        spec.directionCandidateTimer = 0
        return
    end

    if not spec.directionInitialized then
        spec.isForward = isForward
        spec.directionInitialized = true
        spec.directionCandidate = nil
        spec.directionCandidateTimer = 0
        return
    end

    if spec.isForward == isForward then
        spec.directionCandidate = nil
        spec.directionCandidateTimer = 0
        return
    end

    if spec.directionCandidate ~= isForward then
        spec.directionCandidate = isForward
        spec.directionCandidateTimer = 0
        return
    end

    spec.directionCandidateTimer = (spec.directionCandidateTimer or 0) + (dt or 0)
    if spec.directionCandidateTimer >= DIRECTION_DEBOUNCE_MS then
        spec.isForward = isForward
        spec.directionCandidate = nil
        spec.directionCandidateTimer = 0
    end
end

function proWorkCamera.getMovementDirection(vehicle)
    local speed = 0
    if vehicle.getLastSpeed ~= nil then
        speed = math.abs(vehicle:getLastSpeed() or 0)
    end

    if speed < DIRECTION_SPEED_EPSILON then
        return vehicle.spec_proWorkCamera ~= nil and vehicle.spec_proWorkCamera.isForward or true, speed, false
    end

    if vehicle.spec_motorized ~= nil and vehicle.spec_motorized.motor ~= nil then
        local motor = vehicle.spec_motorized.motor
        if type(motor.getDrivingDirection) == "function" then
            local direction = motor:getDrivingDirection()
            if direction ~= nil and direction < 0 then
                return false, speed, true
            elseif direction ~= nil and direction > 0 then
                return true, speed, true
            end
        end
    end

    if vehicle.movingDirection ~= nil then
        if vehicle.movingDirection < 0 then
            return false, speed, true
        elseif vehicle.movingDirection > 0 then
            return true, speed, true
        end
    end

    if vehicle.spec_motorized ~= nil and vehicle.spec_motorized.motor ~= nil then
        local direction = vehicle.spec_motorized.motor.currentDirection
        if direction ~= nil and direction < 0 and speed >= 0.95 then
            return false, speed, true
        elseif direction ~= nil and direction > 0 and speed >= 0.95 then
            return true, speed, true
        end
    end

    return vehicle.spec_proWorkCamera ~= nil and vehicle.spec_proWorkCamera.isForward or true, speed, false
end

function proWorkCamera.printStatus(spec, text)
    spec.statusText = text
    spec.statusTimer = STATUS_TIME_MS
end

function proWorkCamera.updateStatus(spec, dt)
    if spec.statusText == nil or spec.statusTimer <= 0 then
        return
    end

    if g_currentMission ~= nil and g_currentMission.addExtraPrintText ~= nil then
        g_currentMission:addExtraPrintText(spec.statusText)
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

function proWorkCamera.updateAutoCenter(vehicle, spec, camera, newRotY, keepRotation, dt)
    if not spec.autoCenterEnabled or keepRotation or spec.pendingLookYaw ~= nil or spec.previousLookYaw ~= nil then
        proWorkCamera.resetAutoCenter(spec)
        return newRotY
    end

    if math.abs(spec.lastSteeringFactor or 0) > AUTO_CENTER_STEERING_EPSILON then
        proWorkCamera.resetAutoCenter(spec)
        return newRotY
    end

    spec.autoCenterWaitTimer = (spec.autoCenterWaitTimer or 0) + dt
    if spec.autoCenterWaitTimer < AUTO_CENTER_WAIT_MS then
        return newRotY
    end

    local targetRotY = proWorkCamera.getAutoCenterTargetRotY(camera, newRotY)
    local offset = normalizePi(targetRotY - newRotY)
    if math.abs(offset) <= AUTO_CENTER_DEADZONE then
        return newRotY
    end

    local maxChange = AUTO_CENTER_SPEED * dt
    newRotY = newRotY + clamp(offset, -maxChange, maxChange)
    spec.baseCameraRotY = newRotY

    return newRotY
end

function proWorkCamera.getAutoCenterTargetRotY(camera, rotY)
    local forwardRotY = camera.origRotY or 0
    local backwardRotY = forwardRotY + math.pi
    if math.abs(normalizePi(backwardRotY - rotY)) < math.abs(normalizePi(forwardRotY - rotY)) then
        return backwardRotY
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
    local vehicleYaw = proWorkCamera.getVehicleWorldYaw(vehicle)
    local cameraYaw = proWorkCamera.getCameraWorldYaw(vehicle, camera, newRotY)
    if vehicleYaw ~= nil and cameraYaw ~= nil then
        return math.abs(normalizePi(cameraYaw - vehicleYaw)) > math.pi * 0.5
    end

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

function proWorkCamera.getCameraWorldYaw(vehicle, camera, rotY)
    local node = vehicle.rootNode
    if node == nil and vehicle.components ~= nil and vehicle.components[1] ~= nil then
        node = vehicle.components[1].node
    end

    if node == nil then
        return nil
    end

    local relYaw = normalizePi((rotY or camera.rotY or 0) - (camera.origRotY or 0))
    local x, _, z = localDirectionToWorld(node, math.sin(relYaw), 0, math.cos(relYaw))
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
