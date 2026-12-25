--!strict
-- All geometry is absolute screen pixels until the final viewport translation.
local Placement = require(script.Parent.LabelPlacement)
type Rect = Placement.Rect
local Layout = {}
Layout.__index = Layout

local OFFSETS = {{0,0},{0,-1},{0,1},{1,0},{-1,0},{1,-1},{-1,-1},{1,1},{-1,1}}
local SLIDES = {0,1,-1,2,-2,3,-3,4,-4,5,-5,6,-6}

function Layout.new(create: () -> any): any
	return setmetatable({create=create, pool={}, used=0, budget=0, obstacles={}, destroyed=false}, Layout)
end

function Layout.begin(self: any, bounds: Rect, hud: {Rect}, names: {Rect}, phone: boolean, budget: number)
	self.bounds, self.used, self.budget = bounds, 0, budget
	-- (Bruno, 2026-12-24: wonders popping up everywhere overwhelm, on a phone
	-- most of all: few badges at a time, and one arrow or two.)
	self.cap = if phone then 6 else 12
	self.pointers = if phone then 1 else 2
	table.clear(self.obstacles)
	for _, rect in hud do table.insert(self.obstacles, rect) end
	for _, rect in names do table.insert(self.obstacles, rect) end
end

function Layout.finish(self: any)
	for i=self.used+1,#self.pool do
		local root=self.pool[i].root
		if root.Visible then root.Visible=false end
	end
end

function Layout.reset(self: any)
	self.used, self.budget = 0, 0
	table.clear(self.obstacles)
	self:finish()
end

function Layout.destroy(self: any)
	if self.destroyed then return end
	self.destroyed=true
	self:reset()
	for _, v in self.pool do v.root:Destroy() end
	table.clear(self.pool)
end

-- A slot is borrowed only after finding room. Draw supplies all style fields
-- anew, including defaults, so e.g. a gold slip cannot survive on a raider.
local function take(self: any, rect: Rect, x: number, y: number, angle: number?, tag: boolean): any?
	local i=self.used+1
	local v=self.pool[i]
	if not v then
		if self.budget<=0 then return nil end
		self.budget-=1
		v=self.create()
		self.pool[i]=v
	end
	self.used=i
	table.insert(self.obstacles,rect)
	if angle then self.pointers-=1 end
	v.x,v.y,v.angle,v.tagVisible=x,y,angle,tag
	return v
end

-- Prefer dropping a slip to displacing its badge. Never promote an interior
-- marker to an edge pointer just because there is no room around its tile.
function Layout.place(self: any, x: number, y: number, diameter: number, tagWidth: number, chase: boolean): any?
	if self.destroyed or self.used>=self.cap or (self.used==#self.pool and self.budget<=0) then return nil end
	local b: Rect=self.bounds
	local r=math.ceil(diameter/2)+6
	local step=2*r+5
	if x>=b.x+r and x<=b.x+b.w-r and y>=b.y+r and y<=b.y+b.h-r then
		for _, d in OFFSETS do
			local cx,cy=x+d[1]*step,y+d[2]*step
			local rect={x=cx-r,y=cy-r,w=r*2,h=r*2}
			if Placement.clear(rect,b,self.obstacles,4) then
				if tagWidth>0 then
					local half=math.max(r,tagWidth/2+3)
					local withTag={x=cx-half,y=cy-r,w=half*2,h=r*2+26}
					if Placement.clear(withTag,b,self.obstacles,4) then
						return take(self,withTag,cx,cy,nil,true)
					end
				end
				return take(self,rect,cx,cy,nil,false)
			end
		end
		return nil
	end
	if not chase or self.pointers<=0 then return nil end
	local mx,my=b.x+b.w/2,b.y+b.h/2
	local dx,dy=x-mx,y-my
	local halfW,halfH=b.w/2-r-30,b.h/2-r-30
	if halfW<=0 or halfH<=0 then return nil end
	local tx,ty=halfW/math.max(0.001,math.abs(dx)),halfH/math.max(0.001,math.abs(dy))
	local f=math.min(tx,ty)
	local side=tx<ty
	for _, slide in SLIDES do
		local cx=mx+dx*f+(if side then 0 else slide*step)
		local cy=my+dy*f+(if side then slide*step else 0)
		local angle=math.atan2(y-cy,x-cx)
		local px,py=cx+math.cos(angle)*(r+9),cy+math.sin(angle)*(r+9)
		local l,t=math.min(cx-r,px-19),math.min(cy-r,py-19)
		local rect={x=l,y=t,w=math.max(cx+r,px+19)-l,h=math.max(cy+r,py+19)-t}
		if Placement.clear(rect,b,self.obstacles,4) then
			return take(self,rect,cx,cy,angle,false)
		end
	end
	return nil
end

return Layout
