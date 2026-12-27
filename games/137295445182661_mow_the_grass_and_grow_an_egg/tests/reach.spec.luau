--!strict

local Reach = require("../reach")

local prompt = { MaxActivationDistance = 10, ClassName = "ProximityPrompt" }
function prompt:IsA(name) return name == self.ClassName end
local handle = { Size = { X = 2, Y = 2, Z = 2 }, ClassName = "BasePart" }
function handle:IsA(name) return name == self.ClassName end
local tool = { FindFirstChild = function(_, name) return if name == "Handle" then handle else nil end }
local model = { GetDescendants = function() return { prompt } end }
local reach = Reach.new({ Flags = { Get = function(_, name) return name == "MowEggExpandLocalReach" end },
    NewVector = function(x, y, z) return { X = x, Y = y, Z = z } end })
reach:Apply(model, tool)
assert(prompt.MaxActivationDistance > 10, "Owner prompts should gain local activation distance")
assert(handle.Size.X > 2, "Tool handle should gain local reach")
reach:Destroy()
assert(prompt.MaxActivationDistance == 10 and handle.Size.X == 2,
    "Original prompt and handle bounds must be restored on unload")
print("PASS grass egg reach lifecycle")
