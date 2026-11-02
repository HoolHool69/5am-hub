--!strict
-- Controlled transport only: no live inventory, currency, or trade is mutated.
return function(Runtime: any, Features: any)
    local flags = { MLPTCGGradeRarities = { "R" }, MLPTCGKeepCopies = 1 }
    local counts = { ["1"] = 2 }
    local coins = 500
    local listeners, writes = {}, {}
    local grading = { pending = {}, graded = {}, fees = { R = 5 } }
    local transport = {}
    function transport:Connect(name: string, callback: any): any
        listeners[name] = callback
        return { Disconnect = function() listeners[name] = nil end }
    end
    function transport:Invoke(name: string, action: any, id: any): any
        if name == "GetCollection" then return { Success = true, Value = { cards = table.clone(counts), favorites = {}, coins = coins } } end
        if name == "GetDeskDisplay" then return { Success = true, Value = 0 } end
        if action == "Get" then
            if name == "Grading" then return { Success = true, Value = { ok = true, data = grading } } end
            if name == "DailyRewards" then return { Success = true, Value = { ok = true, claimedToday = false } } end
            return { Success = true, Value = { ok = true, items = {
                { id = "ready", progress = 10, goal = 10 },
                { id = "incomplete", progress = 0, goal = 10 },
                { id = "already", progress = 10, goal = 10, claimed = true },
            } } }
        end
        table.insert(writes, { name, action, id })
        return { Success = true, Value = { ok = true } }
    end
    function transport:Fire(name: string, value: any): any
        table.insert(writes, { name, value })
        if name == "BuyPack" then
            counts["1"] += 1
            coins -= 100
            listeners.OpenPack({ success = true, packId = value, cards = { { id = 1, rarity = "R" } } })
        elseif name == "StreamControl" and value == true then
            coins -= 50
            listeners.StreamCareerUpdate({ type = "streamStartResult", ok = true })
        end
        return { Success = true }
    end
    local context = {
        Remotes = transport, Environment = {}, Notify = function() end,
        LocalPlayer = { GetAttribute = function() return coins end, FindFirstChildOfClass = function() return nil end },
        Flags = { Get = function(_self: any, name: string) return flags[name] end, Set = function(_self: any, name: string, value: any) flags[name] = value end },
    }
    local runtime = Runtime.new(context)
    context.Runtime = runtime
    runtime.Catalog = { [1] = { Id = 1, Rarity = "R", Series = "Moon02" } }
    assert(runtime:Execute("Buy", function() return runtime:BuyOnce() end).Success and counts["1"] == 3 and runtime.Stats.Packs == 1)
    assert(runtime:Execute("Stream", function() return runtime:SetStreaming(true) end).Success and coins == 350)
    assert(runtime:ClaimRewards("DailyRewards").Success and writes[#writes][2] == "Claim")
    for _, kind in { "DailyQuests", "Achievements" } do
        local previous = #writes
        assert(runtime:ClaimRewards(kind).Success and #writes == previous + 1 and writes[#writes][3] == "ready")
    end
    grading.pending = { { uid = "finished", finishAt = os.time() - 1 } }
    assert(runtime:GradingPass().Success and writes[#writes][2] == "Collect" and writes[#writes][3] == "finished")
    grading.pending = {}
    flags.MLPTCGSubmitGrading = true
    assert(runtime:GradingPass().Success and writes[#writes][2] == "Submit" and writes[#writes][3] == 1)
    flags.MLPTCGSubmitGrading = false
    flags.MLPTCGSellGraded = true
    grading.graded = { { uid = "low-grade", cardId = 1, grade = 2 } }
    assert(runtime:GradingPass().Success and writes[#writes][2] == "Sell" and writes[#writes][3] == "low-grade")

    local controls, tabs, destroyedTabs = {}, 0, 0
    local section = {}
    for _, method in { "AddToggle", "AddSlider", "AddDropdown", "AddTextbox" } do
        section[method] = function(_self: any, id: string, options: any)
            assert(options.Flag == id and string.sub(id, 1, 6) == "MLPTCG", "Controls must persist under their prefixed UI.Flags key")
            assert(controls[id] == nil, "Control keys must be unique")
            controls[id] = options
        end
    end
    section.AddButton = function(_self: any, options: any) assert(type(options.Callback) == "function") end
    context.Window = { AddTab = function()
        tabs += 1
        return { AddSection = function() return section end, Destroy = function() destroyedTabs += 1 end }
    end }
    for _, feature in Features do local cleanup = feature.Init(context); cleanup() end
    assert(tabs == 3 and destroyedTabs == 3 and controls.MLPTCGAutoBuy and controls.MLPTCGAutoSell and controls.MLPTCGAutoGrading)
    runtime:Destroy()
    print("PASS workflows: purchase receipts/inventory, streaming budget, available rewards, grading collect/submit/sell, persisted UI controls and tab cleanup")
end
