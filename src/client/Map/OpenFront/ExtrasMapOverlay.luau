--!strict
-- Confirmed extras only. SceneOverlay owns camera timing and the two GUI passes.
-- Every badge is pinned to its tile in a layer that moves and scales as one
-- with the map, as the structures' does, and keeps its own view while it is in
-- sight (Bruno, 2026-12-25: they hopped around names and swapped pictures as
-- the map moved). They lie over the names.
local Layout = require(script.Parent.ExtrasLayout)
local Night = require(script.Parent.NightLooks)
local Camera = require(script.Parent.CameraTransform)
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
-- In sight at once, besides yours and the ones to act on (few on a phone:
-- Bruno, 2026-12-24). Each kind has its own room, so nothing that comes into
-- sight pushes another away.
local CAP={phone={wonder=6,threat=4,gold=2},desktop={wonder=12,threat=8,gold=4}}
-- Smaller from far away: full size from FULL_ZOOM pixels a tile, FAR_SIZE at FAR_ZOOM.
local FULL_ZOOM,FAR_ZOOM,FAR_SIZE=4,.4,.65
local MARGIN=48 -- pixels past the screen's edge, where badges come and go unseen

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
	local grow=Instance.new("UIScale")
	grow.Parent=root
	root.Parent=parent
	return {root=root,icon=icon,ring=ring,tag=tag,arrow=arrow,grow=grow}
end

function Extras.new(scene: any, state: any): any
	local r=scene.renderer
	local layer=Instance.new("Frame")
	layer.Name,layer.BackgroundTransparency,layer.Size,layer.ZIndex="ExtrasPointers",1,UDim2.fromScale(1,1),9
	local pins=Instance.new("Frame")
	pins.Name,pins.BackgroundTransparency,pins.ZIndex="ExtrasBadges",1,9
	local pinScale=Instance.new("UIScale")
	pinScale.Parent=pins
	pins.Parent=r.guiLayers:parent("Names")
	layer.Parent=r.guiLayers:parent("Names")
	return setmetatable({scene=scene,state=state,layer=layer,pins=pins,pinScale=pinScale,night=Night.new(r.root),
		layout=Layout.new(function() return badge(layer) end), tracks={},items={},candidates={},spare={},krakens={},dirty=true},Extras)
end

local function release(self: any, track: any)
	local v=track.view
	if v then
		track.view=nil
		v.root.Visible=false
		table.insert(self.spare,v)
	end
end

function Extras.reset(self: any)
	self.layout:reset()
	for _,track in self.tracks do release(self,track) end
	self.night:reset()
	table.clear(self.tracks)
	table.clear(self.items)
	table.clear(self.candidates)
	table.clear(self.krakens)
	self.board,self.gameID,self.you=nil,self.state.gameID,self.state.you
	self.dirty=true
	self.scene.effects.state:clearExtras()
end

function Extras.destroy(self: any)
	if self.destroyed then return end
	self.destroyed=true
	self:reset()
	self.layout:destroy()
	self.night.root:Destroy()
	self.pins:Destroy()
	self.layer:Destroy()
	table.clear(self.spare)
	self.state,self.scene=nil,nil
end

function Extras.cycleNight(self: any): string
	return self.night:cycle(os.clock())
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
			self.items[#self.items].slot=homes[tile]
		end
	end
	self.homes=homes
	for i=#board.things,math.max(1,#board.things-MAX_THINGS+1),-1 do
		local row=board.things[i]
		if ICON[row.kind] then record(self,nextTracks,row,false,now) end
	end
	for key,track in self.tracks do
		if not nextTracks[key] then release(self,track) end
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

-- A badge's own looks, the same pinned or as a pointer.
local function paint(self: any, v: any, t: any, tagged: boolean)
	local row,kind=t.row,t.kind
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
	if v.root.Size~=size then v.root.Size=size end
	if v.tag.Visible~=tagged then v.tag.Visible=tagged end
	if tagged then
		if v.tag.Text~=t.text then v.tag.Text=t.text end
		local extent=UDim2.fromOffset(math.max(28,#t.text*9+12),19)
		if v.tag.Size~=extent then v.tag.Size=extent end
	end
end

local function pin(self: any, t: any, zoomed: number)
	local v=t.view
	paint(self,v,t,t.text~="")
	local core=self.scene.renderer.core
	-- (several at one home stand side by side, three to a row, always in the
	-- same places)
	local dx,dy=0,0
	local row=t.row
	local count=if t.kind=="wonder" and not row.moving then self.homes[row.y*core.width+row.x] or 1 else 1
	if count>1 then
		local at,apart=t.slot-1,t.size+7
		local line=at//3
		dx=math.round((at%3-(math.min(3,count-line*3)-1)/2)*apart)
		dy=math.round((line-((count-1)//3)/2)*apart)
	end
	local pos=UDim2.new((t.px+.5)/core.width,dx,(t.py+.5)/core.height,dy)
	if v.root.Position~=pos then v.root.Position=pos end
	-- (one to act on keeps its size from far away)
	local grow=(if t.relevant then 1/zoomed else 1)*(1+t.pop)
	if v.grow.Scale~=grow then v.grow.Scale=grow end
	local z=10-t.priority
	if v.root.ZIndex~=z then v.root.ZIndex=z end
	if v.arrow.Visible then v.arrow.Visible=false end
	if not v.root.Visible then v.root.Visible=true end
end

local function point(self: any, t: any, c: Camera.View): boolean
	local v=self.layout:place(t.sx,t.sy,t.size)
	if not v then return false end
	paint(self,v,t,false)
	local pos=UDim2.fromOffset(math.round(v.x-c.left),math.round(v.y-c.top))
	if v.root.Position~=pos then v.root.Position=pos end
	local distance=math.ceil(t.size/2)+15
	v.arrow.Position=UDim2.new(.5,math.cos(v.angle)*distance,.5,math.sin(v.angle)*distance)
	v.arrow.Rotation=math.deg(v.angle)+90
	if not v.arrow.Visible then v.arrow.Visible=true end
	if not v.root.Visible then v.root.Visible=true end
	return true
end

-- Yours and the ones to act on, then those already in sight (so moving the
-- map never swaps one for another), then by kind and nearness to you.
local function earlier(a: any,b: any): boolean
	local first,second=a.priority<=2,b.priority<=2
	if first~=second then return first end
	if not first and (a.view~=nil)~=(b.view~=nil) then return a.view~=nil end
	if a.priority~=b.priority then return a.priority<b.priority end
	if a.dist~=b.dist then return a.dist<b.dist end
	return a.index<b.index
end

-- The pinned layer goes where the map goes, exactly.
local function moveLayer(self: any, c: Camera.View): number
	local core=self.scene.renderer.core
	local far=math.log(math.max(c.scale,1e-3)/FAR_ZOOM)/math.log(FULL_ZOOM/FAR_ZOOM)
	local zoomed=FAR_SIZE+(1-FAR_SIZE)*math.clamp(far,0,1)
	local x,y=Camera.worldToScreenCoordinates(c,0,0)
	local w,h=math.max(1,c.viewportWidth),math.max(1,c.viewportHeight)
	local position=UDim2.fromScale((x-c.left)/w,(y-c.top)/h)
	if self.pins.Position~=position then self.pins.Position=position end
	local extent=UDim2.fromScale(core.width*c.scale/zoomed/w,core.height*c.scale/zoomed/h)
	if self.pins.Size~=extent then self.pins.Size=extent end
	if self.pinScale.Scale~=zoomed then self.pinScale.Scale=zoomed end
	return zoomed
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
	local zoomed=moveLayer(self,c)
	local layout=self.layout
	layout:begin({x=c.left+5,y=c.top+5,w=c.viewportWidth-10,h=c.viewportHeight-10},r.labelOccluders,phone,if cameraChanged then 0 else 2)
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
		local pop=0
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
				pop=.25*(1-(now-t.punch)/.32)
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
		t.index,t.priority,t.relevant,t.pop=index,priority,relevant,pop
		t.px,t.py,t.sx,t.sy,t.size,t.text=x,y,sx,sy,size,text
		t.dist=if home then (x-home.x)^2+(y-home.y)^2 else 0
		-- Arrows at the edge only for a convoy you can defend or ambush.
		local reach=size/2+6
		local inside=sx>=c.left+reach and sy>=c.top+reach and sx<=c.left+c.viewportWidth-reach and sy<=c.top+c.viewportHeight-reach
		if relevant and not inside and point(self,t,c) then
			release(self,t)
		elseif sx<c.left-MARGIN or sy<c.top-MARGIN or sx>c.left+c.viewportWidth+MARGIN or sy>c.top+c.viewportHeight+MARGIN then
			release(self,t)
		else
			table.insert(candidates,t)
		end
	end
	layout:finish()
	table.sort(candidates,earlier)
	local cap=if phone then CAP.phone else CAP.desktop
	local room={wonder=cap.wonder,threat=cap.threat,gold=cap.gold}
	-- Let go first, so what comes in takes a spare view.
	for _,t in candidates do
		local group=if t.kind=="wonder" or t.kind=="gold" then t.kind else "threat"
		local always=t.priority<=2
		t.shown=always or room[group]>0
		if not t.shown then release(self,t) elseif not always then room[group]-=1 end
	end
	-- (never a new view on a camera callback, and two at most a step)
	local budget=if cameraChanged then 0 else 2
	for _,t in candidates do
		if not t.shown then continue end
		if not t.view then
			local v=table.remove(self.spare)
			if not v and budget>0 then
				budget-=1
				v=badge(self.pins)
			end
			t.view=v
		end
		if t.view then pin(self,t,zoomed) else self.dirty=true end
	end
end

return Extras
