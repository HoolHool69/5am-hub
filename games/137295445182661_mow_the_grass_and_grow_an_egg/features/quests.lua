--!strict

local Quests = { Name = "Quests" }

function Quests.Init(context: any): () -> ()
    local tab = context.Window:AddTab({ Title = "Quests" })
    local automation = tab:AddSection("Quest Rewards")
    automation:AddToggle("MowEggAutoQuests", { Title = "Auto Quests", Default = false, Flag = "MowEggAutoQuests" })
    automation:AddToggle("MowEggAutoClaimQuests", { Title = "Auto Claim Quests", Default = false, Flag = "MowEggAutoClaimQuests" })
    automation:AddToggle("MowEggMovementQuests", { Title = "Movement & Boss Quests", Default = false, Flag = "MowEggMovementQuests" })
    automation:AddButton({ Title = "Claim Ready Quests", Callback = function()
        local snapshot = context.Runtime:GetSnapshot()
        if snapshot then context.Runtime:QuestStep(snapshot) end
    end })
    automation:AddButton({ Title = "Quest Status", Callback = function()
        local focus = context.Runtime.QuestFocus
        context.Notify("Quests", focus and ("Focused: " .. focus.id) or "No actionable quest currently focused.")
    end })
    return function() tab:Destroy() end
end

return Quests
