--!strict

local Policy = require(script.Parent.Parent.policy)
local Economy = { Name = "Economy" }

function Economy.Init(context: any)
    local runtime = context.Runtime
    local tab = context.Window:AddTab({ Title = "Packs & Coins" })
    local packs = tab:AddSection("Pack Farming")
    local sales = tab:AddSection("Collection Auto-Sell")
    local stream = tab:AddSection("Livestream")

    local function Toggle(section: any, key: string, title: string, description: string, default: boolean?)
        section:AddToggle("MLPTCG" .. key, { Title = title, Description = description, Default = default == true, Flag = "MLPTCG" .. key })
    end
    local function Slider(section: any, key: string, title: string, min: number, max: number, default: number, increment: number?)
        section:AddSlider("MLPTCG" .. key, { Title = title, Min = min, Max = max, Default = default, Increment = increment or 1, Flag = "MLPTCG" .. key })
    end
    local function Button(section: any, title: string, callback: () -> any)
        section:AddButton({ Title = title, Callback = function()
            task.spawn(function()
                local result = runtime:Execute(title, callback)
                context.Notify(title, result.Message or (if result.Success then "Server confirmed." else result.Code), 6)
            end)
        end })
    end

    packs:AddDropdown("MLPTCGPack", { Title = "Pack", Values = { "Moon02", "Moon03" }, Default = "Moon02", Flag = "MLPTCGPack" })
    packs:AddDropdown("MLPTCGPackMode", { Title = "Pack Selection", Values = { "Selected", "Most Missing" }, Default = "Selected", Flag = "MLPTCGPackMode" })
    Slider(packs, "CoinReserve", "Keep This Many Coins", 0, 10000, 0, 25)
    Slider(packs, "PackPrice", "Pack Price Used for Budgeting", 0, 1000, 100, 5)
    Slider(packs, "BuyInterval", "Minimum Purchase Interval (s)", 0.05, 5, 0.25, 0.05)
    Toggle(packs, "FastOpening", "Fast Opening / Skip Reveal", "Runs the original Done callback to clean up the wrapper, camera, and input lock.", true)
    Toggle(packs, "AutoBuy", "Auto Buy Packs", "Buys after acknowledgement, refreshes the collection, and respects your coin reserve.")
    packs:AddDropdown("MLPTCGStopRarities", { Title = "Stop Buying on Rarities", Values = Policy.Rarities, Multi = true, Default = {}, Flag = "MLPTCGStopRarities" })
    packs:AddTextbox("MLPTCGStopCardIds", { Title = "Stop Buying on Card IDs", Placeholder = "1, 20, 300", Default = "", Flag = "MLPTCGStopCardIds" })
    Button(packs, "Buy One Pack", function() return runtime:BuyOnce() end)

    sales:AddDropdown("MLPTCGSellRarities", { Title = "Sell These Rarities", Values = Policy.Rarities, Multi = true, Default = { "R", "SR" }, Flag = "MLPTCGSellRarities" })
    Slider(sales, "KeepCopies", "Keep Copies of Every Card", 0, 20, 1)
    Slider(sales, "SellBatch", "Maximum Copies per Pass", 1, 200, 20)
    Slider(sales, "SellTarget", "Stop Selling at Coins (0 = No Target)", 0, 100000, 0, 100)
    Toggle(sales, "ProtectFavorites", "Protect Favorites", "Also protects the current desk display and manually protected IDs.", true)
    sales:AddTextbox("MLPTCGProtectedIds", { Title = "Protected Card IDs", Placeholder = "1, 2, 350", Default = "", Flag = "MLPTCGProtectedIds" })
    Toggle(sales, "AutoSell", "Auto Sell Selected Copies", "Sells one copy at a time without confirmation dialogs; rechecks counts after each result.")
    Button(sales, "Sell Eligible Copies Now", function() return runtime:SellPass() end)
    Button(sales, "Preview Sale Plan", function()
        local refreshed = runtime:RefreshProtection()
        if not refreshed.Success then return refreshed end
        local count, value = 0, 0
        for _, item in Policy.PlanSales(runtime.Snapshot, runtime.Catalog, runtime:SaleOptions()) do
            count += item.Count
            value += item.Count * (Policy.SellValues[item.Info.Rarity] or 0)
        end
        return { Success = true, Message = string.format("%d eligible copies; displayed base value %d coins. No cards sold.", count, value) }
    end)

    Toggle(stream, "AutoStream", "Auto Start Streaming", "Starts when the balance covers 50 coins, the next pack, and your reserve.")
    Button(stream, "Start Stream", function() return runtime:SetStreaming(true) end)
    Button(stream, "Stop Stream", function() return runtime:SetStreaming(false) end)

    return function() tab:Destroy() end
end

return Economy
