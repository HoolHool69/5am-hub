--!strict

local Diagnostics = { Name = "Collection & Diagnostics" }

function Diagnostics.Init(context: any)
    local runtime = context.Runtime
    local tab = context.Window:AddTab({ Title = "Collection & Diagnostics" })
    local collection = tab:AddSection("Collection")
    local audit = tab:AddSection("Transaction Diagnostics")

    local function Run(title: string, callback: () -> any)
        task.spawn(function()
            local result = callback()
            context.Notify(title, result.Message or tostring(result.Code or "Complete"), 9)
        end)
    end
    collection:AddButton({ Title = "Refresh Server Collection", Callback = function()
        Run("Collection", function()
            local result = runtime:Refresh()
            if result.Success then result.Message = runtime:Summary() end
            return result
        end)
    end })
    collection:AddButton({ Title = "Show Status & Session Statistics", Callback = function()
        context.Notify("My Little Pony TCG", runtime:Summary(), 10)
    end })
    collection:AddButton({ Title = "Show Missing Cards", Callback = function()
        Run("Collection Completion", function()
            local result = runtime:Refresh()
            if not result.Success then return result end
            local missing = { Moon02 = 0, Moon03 = 0 }
            for id, info in runtime.Catalog do
                if missing[info.Series] ~= nil and not runtime.Snapshot.Cards[tostring(id)] then
                    missing[info.Series] += 1
                end
            end
            return { Message = string.format("Missing: Moon02 = %d; Moon03 = %d. Includes recovered catalog entries.", missing.Moon02, missing.Moon03) }
        end)
    end })

    audit:AddButton({ Title = "Capture / Compare Server Counts", Description = "First click captures a baseline; subsequent clicks compare quantities from GetCollection.", Callback = function()
        Run("Server Inventory Comparison", function() return runtime:AuditSnapshot() end)
    end })
    audit:AddButton({ Title = "Print Recent Transactions", Description = "Writes the last 80 transaction records to the executor console.", Callback = function()
        for _, item in runtime.History do print("[5AM TCG]", item.Time, item.Action) end
        context.Notify("Transaction Log", string.format("Printed %d records to the console.", #runtime.History))
    end })
    audit:AddButton({ Title = "Duplication Test Status", Description = "The analyzed Studio copy has no inventory or cross-server trade backend.", Callback = function()
        context.Notify("Duplication Tests", "Unverified: the Studio copy has no server handlers. Local cache changes and replay-protection tests do not establish a persistent duplication exploit.", 12)
    end })
    audit:AddButton({ Title = "Stop All Automation", Callback = function()
        runtime:StopAutomation()
        context.Notify("Automation", "Stopped. Any already-sent server request will still be allowed to complete.")
    end })
    return function() tab:Destroy() end
end

return Diagnostics
