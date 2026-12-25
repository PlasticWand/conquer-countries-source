--!strict
-- Confirmed extras only. SceneOverlay owns camera timing and the two GUI passes.
local Layout = require(script.Parent.ExtrasLayout)
local Night = require(script.Parent.NightLooks)
local Camera = require(script.Parent.CameraTransform)
local Placement = require(script.Parent.LabelPlacement)
local Format = require(game:GetService("ReplicatedStorage").Shared.OpenFront.Format)
local Ui = script.Parent.Parent.Parent.Ui
local Art = require(Ui.UiAssets).comic
local Fonts = require(Ui.Theme).font

local Extras = {}
Extras.__index = Extras
local hex=Color3.fromHex
local PAPER,INK,GOLD,CREAM=hex("#FFFDF2"),hex("#111111"),hex("#FFE01B"),hex("#FFF6DC")
local ICON: {[string]: string}={meteor="meteor",gold="goldbag",kraken="kraken",raid="raider",zombie="zombie"}
local RING: {[string]: Color3}={meteor=hex("#FF6A1F"),gold=hex("#FFC21A"),kraken=hex("#8A4FE0"),raid=GOLD,zombie=hex("#2E7D1E")}
local GREEN=hex("#8CFF4A")
local MAX_THINGS=96 -- newest first, including the current night's threats ahead of old unclaimed gold
local MAX_WONDERS=12

local function badge(parent: Frame): any
	local root=Instance.new("Frame")
	root.Name,root.AnchorPoint,root.BorderSizePixel,root.Visible="Badge",Vector2.new(.5,.5),0,false
	local corner=Instance.new("UICorner")
	corner.CornerRadius,corner.Parent=UDim.new(1,0),root
	local ring=Instance.new("UIStroke")
	ring.Parent=root
	local icon=Instance.new("ImageLabel")
	icon.BackgroundTransparency,icon.AnchorPoint,icon.Position=1,Vector2.new(.5,.5),UDim2.fromScale(.5,.5)
	icon.Size,icon.ScaleType,icon.Parent=UDim2.fromScale(.96,.96),Enum.ScaleType.Fit,root
	local tag=Instance.new("TextLabel")
	tag.BackgroundColor3,tag.BorderSizePixel,tag.TextColor3=PAPER,0,INK
	tag.AnchorPoint,tag.Position=Vector2.new(.5,0),UDim2.new(.5,0,1,6)
	tag.FontFace,tag.TextSize,tag.ClipsDescendants,tag.Parent=Fonts.typewriter,14,true,root
	local stroke=Instance.new("UIStroke")
	stroke.ApplyStrokeMode,stroke.Color,stroke.Thickness,stroke.Parent=Enum.ApplyStrokeMode.Border,INK,2,tag
	local arrow=Instance.new("TextLabel")
	arrow.BackgroundTransparency,arrow.AnchorPoint,arrow.Size=1,Vector2.new(.5,.5),UDim2.fromOffset(20,20)
	arrow.FontFace,arrow.Text,arrow.TextSize,arrow.TextColor3=Fonts.stencil,"▲",18,GOLD
	arrow.TextStrokeTransparency,arrow.TextStrokeColor3,arrow.Parent=0,INK,root
	root.Parent=parent
	return {root=root,icon=icon,ring=ring,tag=tag,arrow=arrow}
end

function Extras.new(scene: any, state: any): any
	local r=scene.renderer
	local layer=Instance.new("Frame")
	layer.Name,layer.BackgroundTransparency,layer.Size,layer.ZIndex="ExtrasBadges",1,UDim2.fromScale(1,1),6
	layer.Parent=r.guiLayers:parent("Telegraphs")
	local self=setmetatable({scene=scene,state=state,layer=layer,night=Night.new(r.root),
		layout=Layout.new(function() return badge(layer) end), tracks={},names={},items={},candidates={},krakens={},dirty=true},Extras)
	scene.labelLayoutDirty=true
	return self
end

function Extras.reset(self: any)
	self.layout:reset()
	self.night:reset()
	table.clear(self.tracks)
	table.clear(self.items)
	table.clear(self.candidates)
	table.clear(self.names)
	table.clear(self.krakens)
	self.board,self.gameID,self.you=nil,self.state.gameID,self.state.you
	self.dirty,self.scene.labelLayoutDirty=true,true
	self.scene.effects.state:clearExtras()
end

function Extras.destroy(self: any)
	if self.destroyed then return end
	self.destroyed=true
	self:reset()
	self.layout:destroy()
	self.night.root:Destroy()
	self.layer:Destroy()
	self.state,self.scene=nil,nil
end

function Extras.cycleNight(self: any): string
	return self.night:cycle(os.clock())
end

-- Reuse the existing label layout invalidation. Read final shifted bounds,
-- including title/status ink. Beyond 128 names group nearby exclusions
-- conservatively, leaving the rest of a dense overview available.
function Extras.labelsChanged(self: any)
	local scene=self.scene
	self.dirty=true
	table.clear(self.names)
	local c=scene.renderer.camera
	local bounds={x=c.left,y=c.top,w=c.viewportWidth,h=c.viewportHeight}
	if not scene.layers.Names.Visible then return end
	local groups: {[number]:Placement.Rect}={}
	for id,v in scene.nameViews do
		if v.root.Visible then
			local rect=scene:nameScreenRect(id)
			if rect and Placement.intersects(rect,bounds) then
				if #self.names<128 then
					table.insert(self.names,rect)
					continue
				end
				local col=math.clamp(math.floor((rect.x+rect.w/2-c.left)*12/bounds.w),0,11)
				local row=math.clamp(math.floor((rect.y+rect.h/2-c.top)*8/bounds.h),0,7)
				local key=row*12+col
				local group=groups[key]
				if group then
					local x,y=math.min(group.x,rect.x),math.min(group.y,rect.y)
					group.w,group.h=math.max(group.x+group.w,rect.x+rect.w)-x,math.max(group.y+group.h,rect.y+rect.h)-y
					group.x,group.y=x,y
				else
					groups[key]=rect
					table.insert(self.names,rect)
				end
			end
		end
	end
end

local function position(track: any, now: number): (number,number)
	local f=math.clamp((now-track.at)/track.duration,0,1)
	return track.x0+(track.x-track.x0)*f,track.y0+(track.y-track.y0)*f
end

local function record(self: any, nextTracks: any, row: any, wonder: boolean, now: number)
	local key=row.id -- wonders have string IDs, hazards and raiders have numeric IDs
	local kind=if wonder then "wonder" else row.kind
	local old=self.tracks[key]
	local track=old or {x=row.x,y=row.y,x0=row.x,y0=row.y,at=now-.2,duration=.1}
	if old and self.scene.renderer.ready then
		if wonder and old.row.holder~=row.holder and row.holder~=0 then
			track.punch=now
		elseif old.kind=="meteor" and kind=="gold" then
			self.scene.effects.state:extrasRing(row.x,row.y,now*1000,false)
		end
	end
	if track.x~=row.x or track.y~=row.y then
		local moving=row.moving or kind=="raid" or kind=="kraken"
		track.x0,track.y0=position(track,now)
		if not moving or math.abs(track.x-row.x)+math.abs(track.y-row.y)>16 then
			track.x0,track.y0=row.x,row.y
		end
		track.x,track.y,track.at=row.x,row.y,now
		track.duration=if kind=="kraken" then .2 else .1
	end
	track.row,track.kind=row,kind
	nextTracks[key]=track
	table.insert(self.items,track)
	if kind=="kraken" then table.insert(self.krakens,row) end
end

-- Snapshot/rebound seeds history without replaying captures or impacts.
function Extras.sync(self: any, now: number)
	local state=self.state
	if self.gameID~=state.gameID or self.you~=state.you then
		self:reset()
	end
	local board=state.extras
	if self.board==board then return end
	self.board,self.dirty=board,true
	table.clear(self.items)
	table.clear(self.krakens)
	local nextTracks={}
	local homes: {[number]:number}={}
	for i=1,math.min(MAX_WONDERS,#board.wonders) do
		local w=board.wonders[i]
		record(self,nextTracks,w,true,now)
		if not w.moving then
			local tile=w.y*state.width+w.x
			homes[tile]=(homes[tile] or 0)+1
		end
	end
	self.homes=homes
	for i=#board.things,math.max(1,#board.things-MAX_THINGS+1),-1 do
		local row=board.things[i]
		if ICON[row.kind] then record(self,nextTracks,row,false,now) end
	end
	self.tracks=nextTracks
end

-- The wire gives final ship tiles, not kill attribution. Use a neutral ripple
-- at confirmed losses near the last hunting position. Warships already sink.
function Extras.shipLost(self: any, unit: any, now: number)
	if #self.krakens==0 or unit.reachedTarget or self.state.winner~=nil or not self.scene.renderer.ready then return end
	if unit.type~="Transport" and unit.type~="Trade Ship" then return end
	local x,y=unit.tile%self.state.width,unit.tile//self.state.width
	for _,k in self.krakens do
		if (k.x-x)^2+(k.y-y)^2<=64 then
			self.scene.effects.state:extrasRing(x,y,now*1000,true)
			return
		end
	end
end

local function draw(self: any, t: any, c: Camera.View)
	local row,kind=t.row,t.kind
	local v=self.layout:place(t.sx,t.sy,t.size,t.width,t.chase)
	if not v then return end
	local owner=if kind=="wonder" then row.holder else row.owner
	local color=if owner and owner~=0 then self.scene.renderer:playerColor(owner) else nil
	local icon=if kind=="wonder" then row.id else ICON[kind]
	local image=Art[icon] or ""
	if v.icon.Image~=image then v.icon.Image=image end
	local ring=color or RING[kind] or GOLD
	if v.ring.Color~=ring then v.ring.Color=ring end
	local thickness=if owner~=0 and owner==self.state.you then 4 else 2
	if v.ring.Thickness~=thickness then v.ring.Thickness=thickness end
	local fill=if kind=="zombie" then GREEN else CREAM
	if v.root.BackgroundColor3~=fill then v.root.BackgroundColor3=fill end
	local size=UDim2.fromOffset(t.size,t.size)
	local pos=UDim2.fromOffset(math.round(v.x-c.left),math.round(v.y-c.top))
	if v.root.Position~=pos then v.root.Position=pos end
	if v.root.Size~=size then v.root.Size=size end
	if v.tag.Visible~=v.tagVisible then v.tag.Visible=v.tagVisible end
	if v.tagVisible then
		if v.tag.Text~=t.text then v.tag.Text=t.text end
		local extent=UDim2.fromOffset(t.width,19)
		if v.tag.Size~=extent then v.tag.Size=extent end
	end
	if v.arrow.Visible~=(v.angle~=nil) then v.arrow.Visible=v.angle~=nil end
	if v.angle then
		local distance=math.ceil(t.size/2)+15
		v.arrow.Position=UDim2.new(.5,math.cos(v.angle)*distance,.5,math.sin(v.angle)*distance)
		v.arrow.Rotation=math.deg(v.angle)+90
	end
	if not v.root.Visible then v.root.Visible=true end
end

local function earlier(a: any,b: any): boolean
	if a.priority~=b.priority then return a.priority<b.priority end
	if a.dist~=b.dist then return a.dist<b.dist end
	return a.index<b.index
end

function Extras.step(self: any, now: number, cameraChanged: boolean)
	if self.destroyed then return end
	local state,r=self.state,self.scene.renderer
	if not r.ready or not state.extras then return end
	local c=r.camera
	local phone=math.min(c.viewportWidth,c.viewportHeight)<540
	self.night:update(state,c,phone,now,cameraChanged,if cameraChanged then 0 else 2)
	if not cameraChanged and not self.dirty and self.tick==state.tick then return end
	self.tick,self.dirty=state.tick,false
	local bounds={x=c.left+5,y=c.top+5,w=c.viewportWidth-10,h=c.viewportHeight-10}
	local layout=self.layout
	layout:begin(bounds,r.labelOccluders,self.names,phone,if cameraChanged then 0 else 2)
	local candidates=self.candidates
	table.clear(candidates)
	local base=if phone then 26 else 34
	-- Your own place on the map: the wonders nearest you come first.
	local home=self.scene.names[state.you]
	for index,t in self.items do
		local row,kind=t.row,t.kind
		local x,y=position(t,now)
		if now<t.at+t.duration then self.dirty=true end
		local sx,sy=Camera.worldToScreenCoordinates(c,x+.5,y+.5)
		local size=base
		local text=""
		local priority=4
		local relevant=false
		if kind=="wonder" then
			local mine=row.holder~=0 and row.holder==state.you
			if row.moving then
				relevant=mine or table.find(row.near,state.you)~=nil
				priority=if relevant then 1 else 4
				if relevant then
					size=math.round(base*1.25)
					text=Format.renderTroops(row.guard).." guards"
				end
			else
				priority=if mine then 2 else 4
				size=math.round(base*0.85)
			end
			if not row.moving and not phone and c.scale>4 and self.homes[row.y*state.width+row.x]==1 then
				text=row.name
			end
			if t.punch and now-t.punch<.32 then
				size+=math.round(7*(1-(now-t.punch)/.32))
				self.dirty=true
			end
		elseif kind=="meteor" then
			priority=3
			text=tostring(math.max(0,math.ceil((row.at-state.tick)/10)))
		elseif kind=="raid" or kind=="kraken" then
			priority=3
		elseif kind=="gold" then
			priority=5
		end
		-- Arrows at the edge only for a convoy you can defend or ambush.
		local chase=relevant
		if not chase and (sx<bounds.x or sy<bounds.y or sx>bounds.x+bounds.w or sy>bounds.y+bounds.h) then continue end
		t.index,t.priority,t.chase=index,priority,chase
		t.sx,t.sy,t.size,t.text=sx,sy,size,text
		t.width=if text=="" then 0 else math.max(28,#text*9+12)
		t.dist=if home then (x-home.x)^2+(y-home.y)^2 else 0
		table.insert(candidates,t)
	end
	table.sort(candidates,earlier)
	for _,t in candidates do
		if layout.used>=layout.cap then break end
		draw(self,t,c)
	end
	layout:finish()
	if layout.used==#layout.pool and layout.used<layout.cap and layout.budget==0 then self.dirty=true end
end

return Extras
