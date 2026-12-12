--!strict
-- The visual stand-in. The real character stays in ServerStorage and never reaches the client.
--
-- The boring part that matters: this carries nothing that says whose it is. A clone with a Player
-- reference, a health field, a team or a name is an ESP that never needs a position - the client
-- reads the metadata instead. So it's geometry and nothing else.

local Proxy = {}

local ANONYMOUS = "u" -- every proxy has the same name, so the name says nothing either

export type Proxy = {
	model: Model,
	parts: { BasePart }, -- the clones, parallel to `sources`
	sources: { BasePart }, -- the character's parts they mirror, in the same order
}

-- everything identifying or interactable gets stripped: name, attributes, tags, collision, queries.
-- only BaseParts are copied, so no scripts come along.
function Proxy.attach(character: Model, parent: Instance): Proxy
	local model = Instance.new("Model")
	model.Name = ANONYMOUS

	local parts: { BasePart } = {}
	local sources: { BasePart } = {}

	for _, descendant in character:GetDescendants() do
		if descendant:IsA("BasePart") and descendant.Transparency < 1 then
			local part = descendant:Clone()
			part.Name = ANONYMOUS
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.Parent = model

			for _, attribute in part:GetAttributes() do
				part:SetAttribute(attribute, nil)
			end
			for _, tag in part:GetTags() do
				part:RemoveTag(tag)
			end

			table.insert(parts, part)
			table.insert(sources, descendant)
		end
	end

	model.Parent = parent

	return { model = model, parts = parts, sources = sources }
end

-- CFrame only. Nothing about velocity, health or state crosses over.
--
-- paired by index against the list attach built. pairing on "every BasePart in order" instead would
-- shift everything onto the wrong limb the moment a character gained an invisible part.
function Proxy.sync(proxy: Proxy)
	local count = math.min(#proxy.parts, #proxy.sources)

	for index = 1, count do
		proxy.parts[index].CFrame = proxy.sources[index].CFrame
	end
end

function Proxy.detach(proxy: Proxy)
	proxy.model:Destroy()
end

export type Entry = {
	proxy: Proxy,
	visible: boolean,
}

-- entered gets cloned, left gets deleted outright.
--
-- deleting is the important bit. a proxy parked off-screen or faded to zero transparency is still a
-- position in the client's memory, and that ring is the thing this whole repo exists to remove.
function Proxy.apply(
	entries: { [any]: Entry },
	decision: { visible: { any }, entered: { any }, left: { any } },
	characterOf: (any) -> Model?,
	parent: Instance
)
	for _, id in ipairs(decision.entered) do
		local character = characterOf(id)
		if character then
			entries[id] = { proxy = Proxy.attach(character, parent), visible = true }
		end
	end

	for _, id in ipairs(decision.left) do
		local entry = entries[id]
		if entry then
			Proxy.detach(entry.proxy)
			entries[id] = nil
		end
	end

	for _, id in ipairs(decision.visible) do
		local entry = entries[id]
		if entry then
			Proxy.sync(entry.proxy)
		end
	end
end

return Proxy
