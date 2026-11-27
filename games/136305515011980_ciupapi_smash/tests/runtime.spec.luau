--!strict

return function(Runtime: any, Remotes: any, features: {any})
    local flags = { CiupapiNoCooldown = true, CiupapiInstantPound = true }
    local listeners, sent = {}, {}
    local disconnected = 0
    local transport = {}
    function transport:Connect(name: string, callback: any): any
        listeners[name] = callback
        return { Disconnect = function() disconnected += 1 end }
    end
    function transport:Pound(phase: string): any
        table.insert(sent, { "PoundRequest", phase })
        return { Success = true }
    end
    function transport:Buy(key: string): any
        table.insert(sent, { "ShopRequest", "buy", key })
        return { Success = true }
    end
    function transport:Rebirth(): any
        table.insert(sent, { "ShopRequest", "rebirth" })
        return { Success = true }
    end
    function transport:Smash(): any
        table.insert(sent, { "SmashRequest" })
        return { Success = true }
    end
    function transport:Sync() end
    local humanoid = { Health = 100, FloorMaterial = Enum.Material.Grass, MoveTo = function() end }
    local root = { Parent = true, Position = Vector3.zero }
    local player = { UserId = 251591276, Character = {
        FindFirstChildOfClass = function() return humanoid end,
        FindFirstChild = function() return root end,
    } }
    local context: any = {
        LocalPlayer = player, Remotes = transport, Environment = {}, Notify = function() end,
        Flags = { Get = function(_self: any, name: string) return flags[name] end,
            Set = function(_self: any, name: string, value: any) flags[name] = value end },
    }
    local runtime = Runtime.new(context)
    context.Runtime = runtime
    runtime:Scan()
    assert(#runtime.Resources == 181, "All 181 active resources in the saved own plot must be recognized")
    assert(runtime.Locations["Zone 8"] and runtime.Locations.Hub and runtime.Locations.Spawn, "World locations must be scraped from the actual plot")
    player.UserId = 999999
    runtime:Scan()
    assert(#runtime.Resources == 0 and next(runtime.Locations) == nil, "Never fall back to another player's plot")
    player.UserId = 251591276
    runtime:Scan()
    local originalCharacter = player.Character
    local fixtureCharacter = Instance.new("Model")
    local fixtureRoot = Instance.new("Part")
    fixtureRoot.Name = "HumanoidRootPart"
    fixtureRoot.Size = Vector3.new(2, 2, 1)
    fixtureRoot.Anchored = true
    fixtureRoot.Parent = fixtureCharacter
    local fixtureHumanoid = Instance.new("Humanoid")
    fixtureHumanoid.HipHeight = 2
    fixtureHumanoid.Parent = fixtureCharacter
    player.Character = fixtureCharacter
    flags.CiupapiMovement = "Teleport"
    runtime:MoveToTarget(runtime.Resources[1])
    local targetPoint = runtime.Resources[1].Model.PrimaryPart.Position
    local horizontal = Vector3.new(targetPoint.X - fixtureRoot.Position.X, 0, targetPoint.Z - fixtureRoot.Position.Z)
    assert(math.abs(horizontal.Magnitude - 4) < 0.01 and fixtureRoot.Position.Y > 0 and fixtureRoot.Position.Y < 6,
        "Teleport farming must stand on the real ground at the selected distance")
    assert(fixtureRoot.CFrame.LookVector:Dot(horizontal.Unit) > 0.99, "Smash must face the target because the remote carries no target argument")
    local originalResources = runtime.Resources
    local lower, higher = nil, nil
    for _, entry in originalResources do
        if entry.Kind == "Tree" and entry.Zone == 7 then lower = entry end
        if entry.Kind == "Tree" and entry.Zone == 8 then higher = entry end
    end
    assert(lower and higher, "The saved fixture must provide trees in both zones")
    flags.CiupapiFarmZone = { "Zone 7", "Zone 8" }
    flags.CiupapiAutoFarm = true
    flags.CiupapiMovement = "Walk"
    runtime.Resources = { lower, higher }
    runtime.Target = lower
    runtime.TargetSince = os.clock()
    runtime.LastScan = os.clock()
    runtime.LastSmash = os.clock()
    runtime:Tick()
    assert(runtime.Target.Zone == 8 and (fixtureRoot.Position - higher.Position).Magnitude < 10,
        "A higher selected zone must interrupt the current target and teleport between islands even in walk mode")
    runtime.Resources = { lower }
    runtime:Tick()
    assert(runtime.Target.Zone == 7 and (fixtureRoot.Position - lower.Position).Magnitude < 10,
        "An empty current zone must teleport to a remaining selected zone")
    runtime.Resources = { lower, higher }
    runtime:Tick()
    assert(runtime.Target.Zone == 8, "Higher-zone respawns must preempt lower-zone farming")
    flags.CiupapiFarmZone = { "Zone 7" }
    runtime:Tick()
    assert(runtime.Target.Zone == 7, "Deselecting the current zone must release its target immediately")
    runtime:Tick()
    fixtureHumanoid:MoveTo(fixtureRoot.Position + Vector3.new(10, 0, 0))
    flags.CiupapiFarmZone = {}
    runtime.Target = nil
    runtime:Tick()
    assert(runtime.Target == nil, "Clearing selected zones must stop choosing targets")
    assert((fixtureHumanoid.WalkToPoint - fixtureRoot.Position).Magnitude < 0.01,
        "Clearing zones must cancel the previous walk command even when the dropdown already cleared Target")
    runtime.Resources = originalResources
    runtime.Target = nil
    flags.CiupapiAutoFarm = false
    player.Character = originalCharacter
    fixtureCharacter:Destroy()

    assert(runtime:Pound().Success, "Ground pound should begin when grounded")
    assert(not runtime:Pound().Success, "Two pound sequences must not overlap")
    task.wait(0.1)
    assert(#sent == 2 and sent[1][2] == "start" and sent[2][2] == "land", "Instant pound must preserve start/land order")
    assert(runtime:Pound().Success, "NoCooldown must allow another pound within four seconds")
    runtime:Destroy()
    task.wait(0.1)
    assert(#sent == 4 and sent[4][2] == "land", "Unload must finish a started pound exactly once")
    assert(disconnected == 3, "Unload must remove shop, zone and combo listeners")
    assert(not runtime:Pound().Success, "An unloaded module must not send requests")

    local nextRuntime = Runtime.new(context)
    context.Runtime = nextRuntime
    flags.CiupapiNoCooldown = false
    nextRuntime.LastPound = os.clock()
    assert(not nextRuntime:Pound().Success, "Normal pound cooldown must be restored when disabled")
    local state = { wood = 100, rebirths = 0, rbCost = 100, ups = {
        { key = "swing", level = 0, max = 5, cost = 20 },
        { key = "value", level = 0, max = 5, cost = 50 },
    } }
    listeners.ShopUpdate("state", state)
    assert(nextRuntime:BuyUpgrade("swing").Success)
    assert(not nextRuntime:BuyUpgrade("value").Success, "An unacknowledged purchase must block overlapping spending")
    listeners.ShopUpdate("state", state)
    assert(nextRuntime.PendingShop ~= nil, "An unrelated state update must not acknowledge an upgrade")
    flags.CiupapiAutoUpgrade = true
    flags.CiupapiAutoRebirth = true
    local beforeReset = #sent
    nextRuntime:ResetShopQueue()
    assert(nextRuntime.PendingShop == nil and flags.CiupapiAutoUpgrade == false and flags.CiupapiAutoRebirth == false and #sent == beforeReset,
        "Manual queue recovery must pause spending and avoid resubmitting the uncertain purchase")
    assert(nextRuntime:BuyUpgrade("swing").Success)
    listeners.ShopUpdate("state", { wood = 80, rebirths = 0, rbCost = 100, ups = { { key = "swing", level = 1, max = 5, cost = 30 } } })
    assert(nextRuntime.PendingShop == nil and not nextRuntime:Rebirth().Success, "Confirmed upgrade must release the lock and rebirth must check its current balance")
    listeners.ShopUpdate("state", state)
    assert(nextRuntime:Rebirth().Success and sent[#sent][2] == "rebirth")
    listeners.ShopUpdate("state", { wood = 0, rebirths = 1, rbCost = 200, ups = state.ups })
    assert(nextRuntime.PendingShop == nil, "Rebirth count increase must acknowledge rebirth")
    nextRuntime:Destroy()

    context.Runtime = runtime
    flags.CiupapiFarmZone = "Zone 7"
    local uiFlags = {}
    local tabs = 0
    local section = {}
    for _, method in { "AddToggle", "AddSlider", "AddDropdown" } do
        section[method] = function(_self: any, id: string, options: any)
            assert(options.Description == nil, "Feature controls must not contain descriptions")
            assert(options.Flag == id and not uiFlags[id], "Every value control must use its own persistent flag")
            uiFlags[id] = options
            return { SetValues = function() end }
        end
    end
    section.AddButton = function(_self: any, options: any)
        assert(options.Description == nil and type(options.Callback) == "function")
    end
    context.Window = { AddTab = function()
        tabs += 1
        return { AddSection = function() return section end, Destroy = function() tabs -= 1 end }
    end }
    for _, feature in features do local cleanup = feature.Init(context); cleanup() end
    assert(tabs == 0 and uiFlags.CiupapiAutoFarm and uiFlags.CiupapiNoCooldown, "Feature tabs must clean up and expose required flags")
    assert(uiFlags.CiupapiFarmZone.Multi == true and type(flags.CiupapiFarmZone) == "table" and flags.CiupapiFarmZone[1] == "Zone 7",
        "Zone controls must be multiselect and migrate existing single-zone flags")

    local wrapper = Remotes.new()
    for _, name in { "SmashRequest", "PoundRequest", "FX", "ComboUpdate", "ZoneUpdate", "ShopUpdate", "ShopRequest" } do
        assert(wrapper:Resolve(name), "Observed remote path failed: " .. name)
    end
    assert(wrapper:Resolve("InventedDamage") == nil)
    local payloads = {}
    wrapper.Fire = function(_self: any, ...: any) table.insert(payloads, table.pack(...)); return { Success = true } end
    wrapper:Smash()
    wrapper:Pound("start")
    wrapper:Pound("land")
    wrapper:Buy("reach")
    wrapper:Rebirth()
    assert(payloads[1].n == 1 and payloads[1][1] == "SmashRequest", "Smash must send no invented arguments")
    assert(payloads[2][1] == "PoundRequest" and payloads[2][2] == "start" and payloads[3][2] == "land")
    assert(payloads[4][1] == "ShopRequest" and payloads[4][2] == "buy" and payloads[4][3] == "reach")
    assert(payloads[5][2] == "rebirth")
    assert(not wrapper:Pound("bad").Success and not wrapper:Buy("damage").Success)
    wrapper:Destroy()
    return "PASS Ciupapi runtime: world resource scan, own-plot isolation, pound sequence/cooldown/unload, shop acknowledgements, names-only persisted UI, observed remote paths and payloads"
end
