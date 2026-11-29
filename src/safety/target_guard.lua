-- TargetGuard V1
-- Conservative target validation for Safe Zone / Dungeon / obstruction / display decoys.
-- This module is adapter-driven: game-specific zone detection must be supplied by the caller.

local TargetGuard = {}
TargetGuard.__index = TargetGuard

local DISPLAY_NAME_HINTS = {
    "display", "showcase", "statue", "decor", "decoration",
    "preview", "hologram", "billboard", "sign", "poster",
    "noticeboard", "notice_board", "dummy", "exhibit"
}

local function safeCall(fn, ...)
    if type(fn) ~= "function" then
        return false, "missing_adapter"
    end

    local ok, result, detail = pcall(fn, ...)
    if not ok then
        return false, "adapter_error"
    end

    return true, result, detail
end

local function containsHint(value)
    value = string.lower(tostring(value or ""))
    for _, hint in ipairs(DISPLAY_NAME_HINTS) do
        if string.find(value, hint, 1, true) then
            return true
        end
    end
    return false
end

local function hasDisplayAttribute(instance)
    if not instance or type(instance.GetAttribute) ~= "function" then
        return false
    end

    for _, key in ipairs({
        "DisplayOnly", "IsDisplay", "IsShowcase", "IsDecoy",
        "Decoration", "IsDecorative"
    }) do
        local ok, value = pcall(instance.GetAttribute, instance, key)
        if ok and value == true then
            return true
        end
    end
    return false
end

local function isInsideTarget(hit, target)
    if hit == target then
        return true
    end
    if hit and type(hit.IsDescendantOf) == "function" then
        local ok, result = pcall(hit.IsDescendantOf, hit, target)
        return ok and result == true
    end
    return false
end

function TargetGuard.new(adapter, config)
    adapter = adapter or {}
    config = config or {}

    return setmetatable({
        adapter = adapter,
        config = config,
    }, TargetGuard)
end

function TargetGuard:isDisplayDecoy(model)
    if not model then
        return true, "invalid_model"
    end

    local current = model
    local depth = 0
    while current and depth < 12 do
        if hasDisplayAttribute(current) or containsHint(current.Name) then
            return true, "display_ancestor"
        end
        current = current.Parent
        depth = depth + 1
    end

    if type(model.GetDescendants) == "function" then
        local ok, descendants = pcall(model.GetDescendants, model)
        if ok and type(descendants) == "table" then
            for _, item in ipairs(descendants) do
                if hasDisplayAttribute(item) or containsHint(item.Name) then
                    return true, "display_child"
                end
            end
        end
    end

    return false
end

function TargetGuard:isForbiddenPosition(position)
    if position == nil then
        return true, "position_unavailable"
    end

    local checks = {
        { name = "safe_zone", fn = self.adapter.isSafeZone },
        { name = "dungeon", fn = self.adapter.isDungeon },
    }

    for _, check in ipairs(checks) do
        local ok, blocked = safeCall(check.fn, position)
        if not ok then
            return true, check.name .. "_check_unavailable"
        end
        if blocked == true then
            return true, check.name
        end
    end

    if type(self.adapter.isForbiddenArea) == "function" then
        local ok, blocked, reason = safeCall(self.adapter.isForbiddenArea, position)
        if not ok then
            return true, "forbidden_area_check_error"
        end
        if blocked == true then
            return true, reason or "forbidden_area"
        end
    end

    return false
end

function TargetGuard:hasClearRoute(origin, targetModel, targetPosition)
    if origin == nil or targetPosition == nil then
        return false, "route_position_unavailable"
    end

    local ok, hit = safeCall(self.adapter.raycast, origin, targetPosition, targetModel)
    if not ok then
        return false, "raycast_unavailable"
    end

    if hit == nil or isInsideTarget(hit, targetModel) then
        return true
    end

    return false, "route_obstructed"
end

function TargetGuard:evaluate(model, origin)
    if not model then
        return false, "invalid_model"
    end

    local decoy, decoyReason = self:isDisplayDecoy(model)
    if decoy then
        return false, decoyReason
    end

    local ok, position = safeCall(self.adapter.getPosition, model)
    if not ok or position == nil then
        return false, "target_position_unavailable"
    end

    local forbidden, forbiddenReason = self:isForbiddenPosition(position)
    if forbidden then
        return false, forbiddenReason
    end

    local clear, routeReason = self:hasClearRoute(origin, model, position)
    if not clear then
        return false, routeReason
    end

    return true, "valid_target", position
end

return TargetGuard
