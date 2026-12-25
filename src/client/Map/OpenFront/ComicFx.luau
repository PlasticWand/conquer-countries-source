--!strict
-- Confirmed presentation only. One slot owns one view for its whole life.
local Camera = require(script.Parent.CameraTransform)
local Policy = require(script.Parent.RenderPolicy)
local Comic = {}
Comic.__index = Comic

local function sheet(id:string, ms:number, ground:number, fallback:number, minPx:number, maxPx:number)
	return {url='rbxassetid://'..id,ms=ms,ground=ground,fallback=fallback,minPx=minPx,maxPx=maxPx}
end
-- art/fx/assets.json. Only radius-matched sheets grow past their native size.
local sheets = {
	atom=sheet('136851184413197',75,.70,0,28,math.huge),
	hydrogen=sheet('139687542889939',110,.70,0,28,math.huge),
	mega=sheet('81927076887147',100,.70,0,28,math.huge),
	warhead=sheet('132078519201846',55,.5,0,28,math.huge),
	scatter=sheet('73517144387262',75,.5,0,28,math.huge),
	strike=sheet('71653768434262',60,.5,4,14,math.huge),
	hit=sheet('99443052342893',40,.62,4,14,64),
	air=sheet('114278537167104',55,.5,1,20,128),
	building=sheet('75988406462998',65,.62,2,18,128),
	splash=sheet('133149387030585',75,.72,3,18,96),
	launch=sheet('114509574083332',65,.68,7,14,64),
	muzzle=sheet('122927126446404',35,.5,4,14,56),
	smoke=sheet('122457262615848',90,.86,7,12,64),
	flame=sheet('102293349979145',60,.84,6,12,52),
}
Comic.sheets=sheets
local bombs = {['Atom Bomb']='atom',['Hydrogen Bomb']='hydrogen',['Mega Nuke']='mega',
	['MIRV Warhead']='warhead',Scattershot='scatter'}

function Comic.new(renderer:any,touch:boolean):any
	local clouds=if touch then Policy.comicTouchClouds else Policy.comicDesktopClouds
	local puffs=if touch then Policy.comicTouchPuffs else Policy.comicDesktopPuffs
	local slots=table.create(clouds+puffs)
	for i=1,clouds+puffs do slots[i]={finish=0} end
	return setmetatable({renderer=renderer,slots=slots,clouds=clouds,diameters={},pending={},merged=0,culled=0},Comic)
end

function Comic.configure(self:any,config:any)
	for kind in bombs do self.diameters[kind]=config:nukeMagnitudes(kind).outer*2/.9 end
end

function Comic.clear(self:any)
	for _,e in self.slots do
		e.finish=0
		if e.view then e.view.Visible=false end
		if e.hull then e.hull.Visible=false end
	end
	self.merged,self.culled=0,0
end

function Comic.frame(e:any,now:number):number
	return math.floor(math.max(0,now-e.start)/e.sheet.ms)%16
end

-- The impact is the ground contact, not the centre of the square texture.
-- Re-evaluate projected bounds on pan/zoom and whenever a full pool competes.
function Comic.project(c:any,e:any):number
	local size=math.clamp(e.tiles*c.scale,e.sheet.minPx,e.sheet.maxPx)
	local x,y=Camera.worldToScreenCoordinates(c,e.x,e.y)
	x-=c.left; y-=c.top
	local top=y-size*e.sheet.ground
	if x+size*.5<0 or x-size*.5>=c.viewportWidth or top+size<0 or top>=c.viewportHeight then return 0 end
	return size
end

-- All finals in one confirmed update share a timestamp and camera. A MIRV
-- barrage needs one projection per occupant, not one per pair of warheads.
local function score(c:any,e:any,now:number):number
	if e.scoredAt==now then return e.priority end
	local size=Comic.project(c,e)
	local x,y=Camera.worldToScreenCoordinates(c,e.x,e.y)
	local dx=(x-c.left)/c.viewportWidth-.5
	local dy=(y-c.top)/c.viewportHeight-.5
	e.scoredAt=now
	e.priority=if size==0 or e.hidden then 0 else (size+e.tiles)/(1+3*(dx*dx+dy*dy))
	return e.priority
end

-- Separate budgets keep 15s embers from starving hits. The common case takes
-- the first free slot. Never sort a barrage or enqueue a backlog for later.
function Comic.emit(self:any,name:string,tile:number,now:number,tiles:number,life:number?,fallout:boolean?):any?
	local r=self.renderer
	if not r.ready or not r.root.Visible or tile<0 or tile>=r.core.width*r.core.height then return nil end
	local c,w=r.camera,r.core.width
	local x,y=tile%w+.5,math.floor(tile/w)+.5
	local pending=self.pending
	pending.x,pending.y,pending.tiles,pending.sheet=x,y,tiles,(sheets::any)[name]
	if Comic.project(c,pending)==0 then return nil end
	local first,last=if life then self.clouds+1 else 1,if life then #self.slots else self.clouds
	local best:any=nil
	for i=first,last do
		local e=self.slots[i]
		if now>=e.finish then
			if not best then best=e end
			if name~='warhead' then break end
		elseif name=='warhead' and e.name==name and now-e.start<100 and (x-e.x)^2+(y-e.y)^2<=64 then
			self.merged+=1
			return nil
		end
	end
	if not best then
		local lowest=math.huge
		for i=first,last do
			local e=self.slots[i]
			local priority=score(c,e,now)
			if priority<lowest then best,lowest=e,priority end
		end
		pending.scoredAt=nil
		if score(c,pending,now)<=lowest then self.culled+=1; return nil end
	end
	local e:any=best
	e.scoredAt,e.hidden,e.hullStart=nil,false,nil
	e.x,e.y,e.tiles,e.sheet,e.name=x,y,tiles,pending.sheet,name
	e.start,e.finish=now,now+(life or (if name=='splash' then 1260 else e.sheet.ms*16))
	e.loop=life~=nil
	e.falloutTile=if fallout then tile else nil
	e.tint,e.rotation,e.shipOwner,e.heading=nil,0,nil,nil
	return e
end

-- Smoke and little flames over `spread` tiles round the middle, by turns: the
-- sunflower's angle, so any number of them lie evenly. The bigger the crater
-- the bigger they are (Bruno's Hydrogen Bomb left four specks, 2026-12-25).
local TURN=2.39996
local function puffs(self:any,tile:number,now:number,spread:number,count:number,size:number,fallout:boolean)
	local w=self.renderer.core.width
	local lifetime=if fallout then Policy.falloutLifetimeMs else Policy.defenseSmokeLifetimeMs
	for i=1,count do
		local r=spread*math.sqrt((i-.5)/count)
		local dx,dy=math.round(math.cos(i*TURN)*r),math.round(math.sin(i*TURN)*r)
		if tile%w+dx<0 or tile%w+dx>=w then continue end
		local smoke=i%2==1
		self:emit(if smoke then 'smoke' else 'flame',tile+dx+dy*w,now,if smoke then size else size*.75,lifetime,fallout)
	end
end

function Comic.bomb(self:any,u:any,now:number,tint:any)
	if not u.reachedTarget then self:emit('air',u.tile,now,32); return end
	local width=self.diameters[u.type]
	local e=self:emit(bombs[u.type],u.tile,now,width)
	if not e then return end
	e.tint=tint
	if not u.cosmeticPreview then
		local big=width>=100
		puffs(self,u.tile,now,width*(if big then .34 else .16),if big then math.min(9,(#self.slots-self.clouds)//2) else 3,math.clamp(width*.11,10,26),true)
	end
end

function Comic.building(self:any,tile:number,now:number,defense:boolean)
	local e=self:emit('building',tile,now,if defense then 17*Policy.defenseExplosionScale else 17)
	if e and defense then puffs(self,tile,now,3,2,10,false) end
end

function Comic.muzzle(self:any,source:number,target:number?,now:number)
	if not target or target==source then return end
	local w=self.renderer.core.width
	local e=self:emit('muzzle',source,now,10)
	if e then e.rotation=math.deg(math.atan2(math.floor(target/w)-math.floor(source/w),target%w-source%w)) end
end
return Comic
