--!strict
-- Original Conquer Countries artwork (Bruno's pick, 2026-12-25): comic
-- buildings in their owner's colour, drawn by Codex. One uploaded sheet with
-- two layers a building, made by scripts/art/building_sheet.py: the owner's
-- part, white, tinted here, and over it the ink with a white edge round it.
-- SceneOverlay keeps the plain symbols (StructureAtlas) until it has loaded.
local Art = {url="rbxassetid://122387128656766", cell=192, pitch=204, across=5, columns=11}

-- Every building is this much of its 64-unit root: the white edge reaches past it.
Art.SPAN = 1.135

-- Bigger from far away, where a plain symbol would do with less: 1 from three
-- pixels a tile, FAR at the source's dots.
local FAR,NEAR_ZOOM,FAR_ZOOM = 1.45,3,1.2
function Art.boost(zoom: number): number
	return 1+(FAR-1)*math.clamp((NEAR_ZOOM-zoom)/(NEAR_ZOOM-FAR_ZOOM),0,1)
end

-- `column`: UnitVisuals.sprite's. `layer`: 0 the owner's part, 1 the ink.
function Art.rect(column: number, layer: number): (number, number, number, number)
	local n=column*2+layer
	return n%Art.across*Art.pitch+6,n//Art.across*Art.pitch+6,Art.cell,Art.cell
end

-- The owner's colour, a pale one a little stronger: it would read as white.
function Art.tint(r: number, g: number, b: number): (number, number, number)
	local top=math.max(r,g,b)
	local pale=if top>0 then (top-math.min(r,g,b))/top else 0 -- (its saturation)
	if pale<.05 or pale>=.38 then return r,g,b end
	local k=math.min(.38,pale*1.7)/pale
	return top-(top-r)*k,top-(top-g)*k,top-(top-b)*k
end

return Art
