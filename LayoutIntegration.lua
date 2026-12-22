local _, addon = ...

-- Optional LunaUITweaks Layout Mode support. Does nothing when LunaUITweaks is
-- absent. MSBFrame is a plain addon frame, so it is registered directly (no
-- preview frame). Layout Mode can move the bar but not resize it; size stays on
-- the config sliders.
function addon.RegisterLayoutIntegration()
    local api = _G.LunaUITweaksAPI
    if not api or not api.RegisterLayoutTarget or not api.RegisterLayoutParticipant then return end

    api.RegisterLayoutTarget("Class Resource Bar",
        function() return addon.Frame end,
        function() return addon.Frame ~= nil and addon.Frame:IsMovable() end,
        function()
            if InCombatLockdown() then return end
            -- Layout Mode moves/nudges the real frame, then calls save: convert
            -- whatever anchor it left into CENTER offsets and re-apply.
            addon.SavePositionFromFrame()
            addon.UpdateLayout()
        end)

    -- Keep the config's "Unlock Frame" checkbox in step with Layout Mode.
    api.RegisterLayoutParticipant("ClassResourceBar", function()
        if addon.RefreshConfig then addon.RefreshConfig("lock") end
    end)
end
