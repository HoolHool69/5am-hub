--!strict

local Policy = require(script.Parent.Parent.policy)
local Progression = { Name = "Rewards & Grading" }

function Progression.Init(context: any)
    local runtime = context.Runtime
    local tab = context.Window:AddTab({ Title = "Rewards & Grading" })
    local rewards = tab:AddSection("Available Rewards")
    local grading = tab:AddSection("Grading Queue")

    local function Toggle(section: any, key: string, title: string, description: string)
        section:AddToggle("MLPTCG" .. key, { Title = title, Description = description, Default = false, Flag = "MLPTCG" .. key })
    end
    local function Action(section: any, title: string, callback: () -> any)
        section:AddButton({ Title = title, Callback = function()
            task.spawn(function()
                local result = runtime:Execute(title, callback)
                context.Notify(title, result.Message or (if result.Success then "Server confirmed." else result.Code), 6)
            end)
        end })
    end
    for _, info in {
        { "AutoDaily", "DailyRewards", "Daily Reward" },
        { "AutoQuests", "DailyQuests", "Completed Daily Quests" },
        { "AutoAchievements", "Achievements", "Completed Achievements" },
    } do
        Toggle(rewards, info[1], "Auto Claim " .. info[3], "Reads server progress and claims only available rewards.")
        Action(rewards, "Claim " .. info[3] .. " Now", function() return runtime:ClaimRewards(info[2]) end)
    end

    grading:AddDropdown("MLPTCGGradeRarities", { Title = "Grading Rarities", Values = Policy.Rarities, Multi = true, Default = { "R", "SR" }, Flag = "MLPTCGGradeRarities" })
    grading:AddSlider("MLPTCGMaxGradeFee", { Title = "Maximum Fee per Card", Min = 0, Max = 1000, Default = 100, Increment = 5, Flag = "MLPTCGMaxGradeFee" })
    grading:AddSlider("MLPTCGSellGradeMax", { Title = "Sell Grades at or Below", Min = 1, Max = 10, Default = 7, Increment = 1, Flag = "MLPTCGSellGradeMax" })
    Toggle(grading, "SubmitGrading", "Submit Duplicate Cards", "Uses keep-count, favorites, protected IDs, server fees, and coin reserve.")
    Toggle(grading, "SellGraded", "Sell Low Graded Cards", "Sells selected rarity/grade pairs by their server-issued UID.")
    Toggle(grading, "AutoGrading", "Auto Manage Grading", "Collects finished jobs first; then sells or submits one eligible card per pass.")
    Action(grading, "Manage Grading Once", function() return runtime:GradingPass() end)
    return function() tab:Destroy() end
end

return Progression
