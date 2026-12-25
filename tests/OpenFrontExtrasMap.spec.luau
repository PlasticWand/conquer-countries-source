--!strict
-- Screen pixels and renderer lifecycle under the native-property shim.
return function(t)
	local fs,luau,rb=require("@lune/fs"),require("@lune/luau"),require("@lune/roblox")
	local native=luau.load(fs.readFile("tests/OpenFrontEffectsHarness.luau"))()
	local root=t.mount("src/client/Map/OpenFront","OpenFront")
	local Layout,Placement=t.load(root.ExtrasLayout),t.load(root.LabelPlacement)
	local phone={x=12,y=-36,w=844,h=390}
	local desktop={x=0,y=-36,w=1280,h=720}
	local function board(kind:string?,holder:number?):any
		return {night={phase="day",kind="meteors",endsAt=900},news={},need=3,wonders=if holder then {
			{id="eiffel",name="EIFFEL TOWER",x=32,y=32,holder=holder,moving=true,guard=400,near={1}},
		} else {},things=if kind then {{id=1,kind=kind,x=15,y=16,at=82,owner=2}} else {}}
	end
	local function setup(extras:any,split:boolean?):(any,any,any)
		local e=native()
		e.mapGui.DisplayOrder=0
		e.policy.splitMapGuis=split==true
		local s=e.client()
		s.tick,s.startTick,s.gameID,s.extras=2,0,"match",extras
		local parent=e.instance("Frame")
		parent.AbsolutePosition=rb.Vector2.new(12,-36)
		local terrain=buffer.create(4096)
		buffer.fill(terrain,0,128)
		local r=e.Renderer.new(parent,terrain,64,64,{autoStep=false,coasts=false,firstPaint="full",guiHost=e.mapGui})
		r:setRoster({{id="me",smallID=1,playerType="HUMAN"},{id="other",smallID=2,playerType="HUMAN"}})
		r:attachState(s)
		t.eq(r.root.Visible,false)
		if r.scene.extras then t.eq(#r.scene.extras.layout.pool,0) end
		for _=1,300 do
			r:step(1e9,1e9)
			if r:isReady() then break end
		end
		t.ok(r:isReady())
		r:step(1e9,1e9)
		return e,s,r
	end
	local function update(s:any,extras:any)
		s:applyDelta({tick=s.tick+1,tiles=buffer.create(0),extras=extras})
	end
	-- Where a pinned badge's centre is on the screen, from its layer.
	local function centre(r:any,v:any):(number,number)
		local pins,c=r.scene.extras.pins,r.camera
		local k=pins.UIScale and pins.UIScale.Scale or r.scene.extras.pinScale.Scale
		local x=(pins.Position.X.Scale+pins.Size.X.Scale*k*v.root.Position.X.Scale)*c.viewportWidth+c.left
		local y=(pins.Position.Y.Scale+pins.Size.Y.Scale*k*v.root.Position.Y.Scale)*c.viewportHeight+c.top
		return x,y
	end
	t.test("same-bearing arrows spread, fit and share one phone or desktop limit",function()
		for _,b in {phone,desktop} do
			local l=Layout.new(function() return {root={}} end)
			l:begin(b,{},b==phone,8)
			local count=if b==phone then 1 else 2
			for i=1,count do
				local v=l:place(1800,159,40)
				t.ok(v and v.angle)
				local rect=l.obstacles[i]
				t.ok(Placement.clear(rect,b,{}))
				for j=1,i-1 do t.ok(not Placement.intersects(rect,l.obstacles[j])) end
			end
			t.eq(l:place(-300,159,40),nil)
		end
	end)
	t.test("no room for an arrow: none, including tiny viewports",function()
		local l=Layout.new(function() return {root={}} end)
		l:begin(phone,{phone},true,2)
		t.eq(l:place(1800,135,28),nil)
		l:begin({x=0,y=0,w=40,h=50},{},true,2)
		t.eq(l:place(200,200,40),nil)
	end)
	t.test("bounded construction, reuse, slot reset and idempotent teardown",function()
		local created,destroyed=0,0
		local l=Layout.new(function()
			created+=1
			return {root={Visible=true,Destroy=function() destroyed+=1 end}}
		end)
		l:begin(desktop,{},false,1)
		local a=assert(l:place(1800,159,40))
		t.eq(l:place(1800,159,40),nil)
		l:begin(desktop,{},false,1)
		t.ok(l:place(-900,300,44)==a)
		local b=assert(l:place(1800,159,40))
		l:begin(desktop,{},false,1)
		l:place(1800,159,40)
		l:finish()
		t.eq(b.root.Visible,false)
		l:reset()
		t.eq(a.root.Visible,false)
		t.eq(#l.obstacles,0)
		t.eq(created,2)
		l:destroy();l:destroy()
		t.eq(destroyed,2)
	end)
	t.test("late board, tile centre, camera callbacks, HUD changes and split layer order",function()
		for _,split in {false,true} do
			local e,s,r=setup(nil,split)
			local images=#e.images
			t.eq(r.scene.extras,nil)
			update(s,board("zombie"))
			r:step(1e9,1e9)
			local a=r.scene.extras
			t.eq(a.night.root.Parent,r.root)
			t.ok(a.night.root.ZIndex<r.scene.effects.spawn.ZIndex)
			t.eq(a.pins.Parent,r.guiLayers:parent("Names"))
			t.ok(a.pins.ZIndex>r.scene.layers.Names.ZIndex)
			local v=a.tracks[1].view
			local spot=v.root.Position
			for _=1,3 do
				local x,y=r:worldToScreen(15.5,16.5)
				local bx,by=centre(r,v)
				t.near(bx,x,.01)
				t.near(by,y,.01)
				r:pan(24,12)
			end
			-- (the map moves its layer; the badge itself never changes place)
			t.eq(v.root.Position,spot)
			r:setLabelOccluders({phone})
			t.eq(v.root.Visible,true)
			t.eq(v.root.Position,spot)
			r:setLabelOccluders({})
			t.eq(#e.images,images)
			r:destroy()
			t.ok(a.night.root.destroyed and a.layer.destroyed and a.pins.destroyed)
		end
	end)
	t.test("capture, impact, ship loss, rebound, snapshot and winner isolate history",function()
		local _,s,r=setup(board("meteor",1))
		local a,fx=r.scene.extras,r.scene.effects.state
		t.eq(#fx.shockwaves,0)
		t.eq(a.tracks.eiffel.punch,nil)
		update(s,board("gold",2))
		t.ok(a.tracks.eiffel.punch)
		t.eq(#fx.shockwaves,1)
		local effects=r.scene.effects
		effects:step(fx.shockwaves[1].start+225)
		t.near(effects.rings[1].Size.X.Offset*r.camera.scale/64,30,.11)
		update(s,board("gold",2))
		t.eq(#fx.shockwaves,1)
		update(s,board("kraken",2))
		a:shipLost({type="Transport",tile=16*64+15,reachedTarget=true},os.clock())
		a:shipLost({type="Trade Ship",tile=0},os.clock())
		t.eq(#fx.shockwaves,1)
		a:shipLost({type="Transport",tile=16*64+15},os.clock())
		t.eq(#fx.shockwaves,2)
		table.insert(fx.shockwaves,{start=os.clock()*1000,lifetime=500,radius=10,x=0,y=0})
		s.you=2
		s.Rebound:Fire()
		t.eq(a.layout.used,0)
		t.eq(a.tracks.eiffel.punch,nil)
		t.eq(#fx.shockwaves,1)
		s.gameID="rematch"
		s.extras=board("gold",1)
		s.Snapshot:Fire()
		t.eq(a.tracks.eiffel.punch,nil)
		t.eq(#fx.shockwaves,1)
		s.winner="me"
		s.PhaseChanged:Fire()
		t.ok(a.destroyed and r.scene.extras==nil)
		t.eq(r:cycleNightLook(),nil)
		r:destroy()
	end)
	t.test("a wonder lies over a name and never moves for it",function()
		local _,s,r=setup(board(nil,1))
		s.names={[1]={x=32,y=32,size=300}}
		s.NamesChanged:Fire()
		r:step(1e9,1e9)
		local v=r.scene.extras.tracks.eiffel.view
		t.ok(r:playerNameScreenRect(1))
		local spot=v.root.Position
		t.eq(v.root.Visible,true)
		r:setTerritoryLabelsVisible(false)
		r:step(1e9,1e9)
		t.eq(v.root.Position,spot)
		r:setTerritoryLabelsVisible(true)
		r:step(1e9,1e9)
		t.eq(v.root.Position,spot)
		t.eq(v.root.Visible,true)
		r:destroy()
	end)
	t.test("panning and zooming never swaps, moves or drops a badge in sight",function()
		local _,s,r=setup(nil)
		local b=board()
		for i=1,12 do
			table.insert(b.wonders,{id="w"..i,name="W",x=(i*17)%64,y=(i*23)%64,holder=if i==5 then 1 else 0,moving=false,guard=0,near={}})
		end
		for i=1,30 do table.insert(b.things,{id=i,kind="gold",x=(i*7)%64,y=(i*11)%64}) end
		update(s,b)
		for _=1,20 do r:step(1e9,1e9) end
		local a,c=r.scene.extras,r.camera
		local seen=0
		local function check(move:()->())
			local before={}
			for key,track in a.tracks do
				if track.view then before[key]={view=track.view,image=track.view.icon.Image,at=track.view.root.Position} end
			end
			move()
			for key,was in before do
				local track=a.tracks[key]
				local x,y=r:worldToScreen(track.px+.5,track.py+.5)
				if x<c.left or y<c.top or x>c.left+c.viewportWidth or y>c.top+c.viewportHeight then continue end
				seen+=1
				t.ok(track.view==was.view and was.view.root.Visible,`{key} was dropped`)
				t.eq(was.view.icon.Image,was.image)
				t.eq(was.view.root.Position,was.at)
			end
		end
		for i=1,60 do
			check(function() r:pan(math.sin(i/5)*60,math.cos(i/7)*40) end)
			check(function() r:zoom(400,200,if i%20<10 then -120 else 120) end)
			check(function() r:step(1e9,1e9) end)
		end
		t.ok(seen>500,`only {seen} looks`)
		t.ok(a.tracks.w5.view~=nil or a.tracks.w5.sx~=nil)
		r:destroy()
	end)
	t.test("wonders at one home stand apart, in the same places at any zoom",function()
		local _,s,r=setup(nil)
		for count=1,7 do
			local b=board()
			for i=1,count do table.insert(b.wonders,{id="w"..i,name="W",x=20,y=20,holder=1,moving=false,guard=0,near={}}) end
			update(s,b)
			for _=1,5 do r:step(1e9,1e9) end
			local a=r.scene.extras
			local spots={}
			local sum=0
			for i=1,count do
				local t1=a.tracks["w"..i]
				local at=t1.view.root.Position
				sum+=at.Y.Offset
				for _,other in spots do
					t.ok(math.abs(other.X.Offset-at.X.Offset)>=t1.size or math.abs(other.Y.Offset-at.Y.Offset)>=t1.size)
				end
				spots[i]=at
			end
			if count==1 then t.eq(spots[1].X.Offset,0) end
			if count<=3 then t.eq(sum,0) end
			r:pan(30,10);r:zoom(300,200,-120)
			for i=1,count do t.eq(a.tracks["w"..i].view.root.Position,spots[i]) end
			r:zoom(300,200,120)
		end
		r:destroy()
	end)
	t.test("badges shrink with the map from far away, one to act on does not",function()
		local _,s,r=setup(board("gold",1))
		local a=r.scene.extras
		for _=1,3 do r:step(1e9,1e9) end
		local mine,gold=a.tracks.eiffel.view,a.tracks[1].view
		for _,scale in {.3,1,2.5,6} do
			r.camera.scale=scale
			a:step(os.clock(),true)
			local k=a.pinScale.Scale
			t.ok(k>=.65 and k<=1)
			t.eq(gold.grow.Scale,1)
			t.near(mine.grow.Scale*k,1,1e-3)
		end
		t.eq(a.pinScale.Scale,1)
		r:destroy()
	end)
	t.test("phone pressure favours actionable convoys and never allocates on a camera callback",function()
		local _,s,r=setup(nil)
		local b=board(nil,1)
		for i=1,150 do
			table.insert(b.things,{id=i,kind="gold",x=i%10*6,y=i//10%10*6})
		end
		update(s,b)
		local a=r.scene.extras
		r:pan(3,4)
		local function views():number
			local n=#a.spare
			for _,track in a.tracks do if track.view then n+=1 end end
			return n
		end
		t.eq(views(),0)
		t.eq(#a.items,97)
		for i=1,12 do
			r:step(1e9,1e9)
			t.ok(views()<=math.min(10,i*2))
		end
		t.ok(views()>2)
		t.ok(a.tracks.eiffel.view.tag.Text:find("guards"))
		local before=views()
		r:pan(11,0)
		t.eq(views(),before)
		local held=a.tracks.eiffel.view
		update(s,board())
		r:step(1e9,1e9)
		t.eq(held.root.Visible,false)
		t.eq(#a.spare,before)
		r:destroy()
	end)
	t.test("three static looks, bounded owned lights, preview reset and picture reuse",function()
		local e,s,r=setup(board("zombie"))
		local a=r.scene.extras
		local v=a.tracks[1].view
		local oldImage,oldFill=v.icon.Image,v.root.BackgroundColor3
		for i=0,4095 do buffer.writeu16(s.tileState,2*i,1) end
		update(s,board("meteor"))
		r:step(1e9,1e9)
		t.ok(v.icon.Image~=oldImage and v.root.BackgroundColor3~=oldFill)
		t.ok(v.tag.Visible and v.tag.Text=="8")
		local images=#e.images
		t.eq(r:cycleNightLook(),"FOG AND LIGHTS")
		r:step(1e9,1e9)
		t.ok(a.night.root.Visible and a.night.edges[1].Visible)
		t.ok(#a.night.lights>0 and #a.night.lights<=2)
		t.eq(r:cycleNightLook(),"CITY LIGHTS")
		r:step(1e9,1e9)
		t.eq(a.night.edges[1].Visible,false)
		t.eq(r:cycleNightLook(),"THEMED FOG")
		r:step(1e9,1e9)
		t.eq(a.night.lights[1].Visible,false)
		t.eq(#e.images,images)
		s.Rebound:Fire()
		t.eq(a.night.previewUntil,0)
		t.eq(a.night.root.Visible,false)
		r:destroy()
	end)
	t.test("screen orders survive HUD replacement without repeated alerts and clear on Rebound",function()
		local e,s,r=setup(board(nil,1))
		local ui=t.mount("src/client/Ui","Ui")
		local function gui(class,props)
			local o=e.instance(class)
			for k,v in props do o[k]=v end
			return o
		end
		local style={WASH={},panel=gui,setHeaderWash=function() end}
		style.header=function()
			return {FindFirstChild=function() return {} end}
		end
		style.goldPlate=function(props)
			local b=gui("ImageButton",props)
			b.FindFirstChildOfClass=function() return {} end
			b.Activated={Connect=function(_,callback) b.press=callback end}
			return b
		end
		local modules={
			[ui.Kit]={new=gui,clock=tostring,padding=function() return {} end,list=function() return {} end},[ui.Theme]={font={}},[ui.HudStyle]=style,
			[ui.Comic]={pic=function(_,props) return gui("ImageLabel",props) end},
			[ui.UiAssets]={comic={}},format=t.require("OpenFront.Format"),
		}
		local services={
			RunService={RenderStepped=e.render,IsStudio=function() return true end},
			UserInputService=e.uis,ReplicatedStorage={Shared={OpenFront={Format="format"}}},
			TweenService={Create=function() return {Play=function() end,Cancel=function() end} end},
		}
		local env={script=ui.OpenFront.ExtrasOverlay,require=function(m) return assert(modules[m]) end,
			game={GetService=function(_,name) return services[name] end},Color3=rb.Color3,ColorSequence=rb.ColorSequence,
			UDim2=rb.UDim2,Vector2=rb.Vector2,Enum=rb.Enum,TweenInfo={new=function() return {} end}}
		local screen=luau.load(fs.readFile(ui.OpenFront.ExtrasOverlay.path),{environment=env,injectGlobals=true})()
		local alerts,orders,busy=0,0,true
		local hud={top=e.instance("Frame"),match=e.instance("Frame")}
		local a=screen.new(e.playerGui,{
			state=s,hud=function() return hud end,renderer=function() return r end,
			phone=function() return false end,visible=function() return true end,busy=function() return busy end,
			sound=function(key) if key=="alert.attacked" then alerts+=1 end end,
			order=function() orders+=1 end,
		})
		e.render:Fire(.016)
		t.eq(alerts,1)
		e.uis.InputBegan:Fire({KeyCode=rb.Enum.KeyCode.N},false)
		e.render:Fire(.016)
		t.eq(a.headline.Visible,false)
		t.eq(r.scene.extras.night.look,2)
		busy=false
		e.render:Fire(.016)
		t.ok(a.headline.Visible)
		a.buttons.defend.root.press()
		t.eq(orders,1)
		local old=a.buttons.defend.root
		hud.match:Destroy();hud.top:Destroy()
		-- The basic shim marks destruction without clearing Parent.
		for _,b in a.buttons do b.root.Parent=nil end
		a.card.Parent=nil
		hud={top=e.instance("Frame"),match=e.instance("Frame")}
		e.render:Fire(.016)
		t.ok(old.destroyed and a.buttons.defend.root.Parent==hud.match)
		t.eq(alerts,1)
		a.buttons.defend.root.press()
		t.eq(orders,1)
		s.you=2
		s.Rebound:Fire()
		t.eq(a.sentUntil,0)
		t.eq(a.headline.Visible,false)
		t.eq(a.buttons.defend.id,nil)
		e.render:Fire(.016)
		t.eq(a.buttons.defend.root.Visible,false)
		s.Snapshot:Fire()
		t.eq(next(a.holders),nil)
		a:destroy()
		e.render:Fire(.016)
		t.ok(a.gui.destroyed and a.card.destroyed and a.buttons.defend.root.destroyed)
		r:destroy()
	end)
end
