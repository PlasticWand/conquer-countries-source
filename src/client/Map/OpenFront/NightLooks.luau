--!strict
-- Static edge haze and map-anchored lamps. No full-screen colour wash,
-- drifting decoration or per-frame particle simulation.
local Camera = require(script.Parent.CameraTransform)
local Night = {}
Night.__index = Night
local NAMES = {"THEMED FOG", "FOG AND LIGHTS", "CITY LIGHTS"}
-- How see-through the fog is at the very edge (Bruno, 2026-12-25: themed fog,
-- "a bit stronger. Not too much"; it was .77).
local FOG=.65
local TINT: {[string]: Color3} = {
	zombies=Color3.fromHex("#80C673"), meteors=Color3.fromHex("#F9A657"), kraken=Color3.fromHex("#9986E2"),
}

function Night.new(parent: Frame): any
	local root=Instance.new("Frame")
	root.Name,root.BackgroundTransparency,root.ZIndex="NightLook",1,1
	root.Size,root.Visible,root.ClipsDescendants=UDim2.fromScale(1,1),false,true
	local edges={}
	for i,angle in {0,180,90,270} do
		local f=Instance.new("Frame")
		f.Name,f.BorderSizePixel="Fog",0
		f.AnchorPoint=Vector2.new(if i==2 then 1 else 0,if i==4 then 1 else 0)
		f.Position=UDim2.fromScale(f.AnchorPoint.X,f.AnchorPoint.Y)
		f.Size=if i<=2 then UDim2.fromScale(.16,1) else UDim2.fromScale(1,.2)
		local g=Instance.new("UIGradient")
		g.Rotation,g.Transparency=angle,NumberSequence.new(FOG,1)
		g.Parent,f.Parent=f,root
		edges[i]=f
	end
	root.Parent=parent
	return setmetatable({root=root,edges=edges,look=1,lights={},previewUntil=0},Night)
end

function Night.cycle(self: any, now: number): string
	self.look=self.look%#NAMES+1
	self.previewUntil=now+8
	self.dirty=true
	return NAMES[self.look]
end

function Night.reset(self: any)
	self.previewUntil,self.root.Visible,self.dirty=0,false,true
	for _, light in self.lights do light.Visible=false end
end

-- One deterministic candidate per world cell. Sample a bounded grid and
-- recheck the actual tile so lights never drift onto water or unowned land.
local function lamps(self: any, state: any, c: Camera.View, phone: boolean, budget: number)
	local used=0
	if self.look~=1 then
		local step=2^math.ceil(math.log(math.max(1,100/c.scale),2))
		local x0,y0=Camera.screenToWorldCoordinatesFloat(c,c.left,c.top)
		local x1,y1=Camera.screenToWorldCoordinatesFloat(c,c.left+c.viewportWidth,c.top+c.viewportHeight)
		local limit=if phone then 12 else 28
		local sx,sy=math.max(0,math.floor(x0/step)),math.max(0,math.floor(y0/step))
		for row=sy,math.min(sy+15,math.floor(y1/step)) do
			for col=sx,math.min(sx+27,math.floor(x1/step)) do
				if used>=limit then break end
				local x=col*step+(row*37+col*13+7)%step
				local y=row*step+(col*53+row*17+3)%step
				if x<x0 or x>x1 or y<y0 or y>y1 or x>=state.width or y>=state.height then continue end
				if state:ownerAt(y*state.width+x)==0 then continue end
				local light=self.lights[used+1]
				if not light then
					if budget<=0 then self.dirty=true; break end
					budget-=1
					light=Instance.new("ImageLabel")
					light.Name,light.BackgroundTransparency="Light",1
					light.Image="rbxasset://textures/particles/sparkles_main.dds"
					light.ImageColor3,light.ImageTransparency=Color3.fromHex("#FFE6A1"),.15
					light.AnchorPoint,light.Size=Vector2.new(.5,.5),UDim2.fromOffset(18,18)
					light.Parent=self.root
					self.lights[used+1]=light
				end
				used+=1
				local px,py=Camera.worldToScreenCoordinates(c,x+.5,y+.5)
				light.Position,light.Visible=UDim2.fromOffset(px-c.left,py-c.top),true
			end
			if used>=limit then break end
		end
	end
	for i=used+1,#self.lights do self.lights[i].Visible=false end
end

function Night.update(self: any, state: any, c: Camera.View, phone: boolean, now: number, cameraChanged: boolean, budget: number)
	local night=state.extras.night
	local on=state.winner==nil and ((night~=nil and night.phase=="night") or now<self.previewUntil)
	if not on then
		if self.root.Visible then self:reset() end
		return
	end
	local kind=if night then night.kind else "zombies"
	if not self.root.Visible or self.dirty or self.kind~=kind or self.phone~=phone then
		self.kind,self.phone=kind,phone
		for _,edge in self.edges do
			edge.Visible=self.look~=3
			edge.BackgroundColor3=TINT[kind] or TINT.zombies
		end
		self.root.Visible,self.dirty=true,true
	end
	if self.dirty or cameraChanged or self.tick~=state.tick then
		self.dirty,self.tick=false,state.tick
		lamps(self,state,c,phone,budget)
	end
end

return Night
