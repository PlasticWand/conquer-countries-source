--!strict
-- Loads the comic supply crate (art/crate/comic, uploaded as World_Echo
-- 2026-12-24; docs/design/store-items.md) into ReplicatedStorage.CrateModels
-- for the client's crate opening: Comic, with the MeshParts named in
-- CrateTrack.offset (its paint is a picture the client puts on). If it can't
-- load, the client shows the "You got" card on its own.

local InsertService = game:GetService("InsertService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CrateModels = {}

-- Each model's copies, tried in order. InsertService loads only models the
-- game's owner owns: add a copy here if the game ever changes hands.
local ASSETS: { [string]: { number } } = {
	Comic = { 73339109377386 },
}

function CrateModels.start()
	local folder = Instance.new("Folder")
	folder.Name = "CrateModels"
	folder.Parent = ReplicatedStorage
	for name, ids in ASSETS do
		task.spawn(function()
			for attempt = 1, 3 * #ids do
				local id = ids[(attempt - 1) % #ids + 1]
				local ok, container = pcall(function()
					return InsertService:LoadAsset(id)
				end)
				if ok and container then
					local model = container:FindFirstChildWhichIsA("Model") or container
					local crate = Instance.new("Model")
					crate.Name = name
					-- Parts arrive as X_Lid; keep the bare names.
					for _, part in model:GetDescendants() do
						if part:IsA("MeshPart") then
							part.Name = (string.gsub(part.Name, "^X_", ""))
							part.Anchored = true
							part.CanCollide = false
							part.CastShadow = false
							part.Parent = crate
						end
					end
					container:Destroy()
					crate.Parent = folder
					return
				end
				-- (the next copy at once; a short wait before going round again)
				if attempt % #ids == 0 then
					task.wait(2 * attempt / #ids)
				end
			end
			warn(`[CrateModels] could not load {name} ({table.concat(ids, ", ")})`)
		end)
	end
end

return CrateModels
