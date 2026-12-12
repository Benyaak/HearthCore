local listeners = {}

local eventFrame = CreateFrame("Frame")
eventFrame:SetScript("OnEvent", function(_, event, ...)
    local bucket = listeners[event]
    if not bucket then
        return
    end
    -- Iterate over a shallow snapshot so handlers may unregister safely during dispatch
    local snapshot = {}
    for owner, handler in pairs(bucket) do
        snapshot[owner] = handler
    end
    for owner, handler in pairs(snapshot) do
        if bucket[owner] then
            if type(handler) == "function" then
                HearthCore:SafeCall(handler, owner, event, ...)
            elseif type(handler) == "string" and type(owner) == "table" and type(owner[handler]) == "function" then
                HearthCore:SafeCall(owner[handler], owner, event, ...)
            end
        end
    end
end)

function HearthCore:RegisterEvent(owner, event, handler)
    if not owner or type(event) ~= "string" then
        return
    end
    local bucket = listeners[event]
    if not bucket then
        bucket = {}
        listeners[event] = bucket
        eventFrame:RegisterEvent(event)
    end
    bucket[owner] = handler or event
end

function HearthCore:UnregisterEvent(owner, event)
    local bucket = listeners[event]
    if not bucket then
        return
    end
    bucket[owner] = nil
    if not next(bucket) then
        listeners[event] = nil
        eventFrame:UnregisterEvent(event)
    end
end

function HearthCore:UnregisterAllEvents(owner)
    for event, bucket in pairs(listeners) do
        if bucket[owner] then
            bucket[owner] = nil
            if not next(bucket) then
                listeners[event] = nil
                eventFrame:UnregisterEvent(event)
            end
        end
    end
end
