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
	t.test("same-bearing arrows spread, fit and share one phone or desktop limit",function()
		for _,b in {phone,desktop} do
			local l=Layout.new(function() return {root={}} end)
			l:begin(b,{}, {},b==phone,8)
			local count=if b==phone then 1 else 2
			for i=1,count do
				local v=l:place(1800,159,40,90,true)
				t.ok(v and v.angle and not v.tagVisible)
				local rect=l.obstacles[i]
				t.ok(Placement.clear(rect,b,{}))
				for j=1,i-1 do t.ok(not Placement.intersects(rect,l.obstacles[j])) end
			end
			t.eq(l:place(-300,159,40,0,true),nil)
			t.eq(l:place(-300,159,40,0,false),nil)
		end
	end)
	t.test("unavailable slots suppress slips or markers, including tiny viewports",function()
		local l=Layout.new(function() return {root={}} end)
		local panel={x=175,y=224,w=180,h=30}
		l:begin(phone,{panel},{},true,2)
		local v=l:place(220,196,28,120,false)
		t.ok(v and not v.tagVisible)
		local name={x=388,y=120,w=64,h=30}
		l:begin(phone,{panel},{name},true,2)
		t.ok(l:place(420,135,28,0,false))
		t.ok(Placement.clear(l.obstacles[3],phone,{name,panel},4))
		l:begin(phone,{phone},{},true,2)
		t.eq(l:place(420,135,28,0,true),nil)
		t.eq(l:place(900,135,28,0,true),nil)
		l:begin({x=0,y=0,w=40,h=50},{},{},true,2)
		t.eq(l:place(200,200,40,0,true),nil)
	end)
	t.test("bounded construction, reuse, slot reset and idempotent teardown",function()
		local created,destroyed=0,0
		local l=Layout.new(function()
			created+=1
			return {root={Visible=true,Destroy=function() destroyed+=1 end}}
		end)
		l:begin(desktop,{},{},false,2)
		local a=assert(l:place(1800,159,40,90,true))
		local b=assert(l:place(1800,159,40,90,true))
		t.eq(l:place(232,182,30,0,false),nil)
		l:begin(desktop,{},{},false,1)
		local v=assert(l:place(200,300,44,120,false))
		t.ok(v==a and v.tagVisible and v.angle==nil)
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
			t.eq(a.layer.Parent,r.guiLayers:parent("Telegraphs"))
			t.ok(a.layer.ZIndex<r.scene.layers.Names.ZIndex)
			local v=a.layout.pool[1]
			local x,y=r:worldToScreen(15.5,16.5)
			t.eq(v.root.Position,rb.UDim2.fromOffset(math.round(x-12),math.round(y+36)))
			r:pan(24,12)
			x,y=r:worldToScreen(15.5,16.5)
			t.eq(v.root.Position,rb.UDim2.fromOffset(math.round(x-12),math.round(y+36)))
			r:setLabelOccluders({phone})
			t.eq(v.root.Visible,false)
			r:setLabelOccluders({})
			t.eq(v.root.Visible,true)
			t.eq(#e.images,images)
			r:destroy()
			t.ok(a.night.root.destroyed and a.layer.destroyed and v.root.destroyed)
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
	t.test("real name bounds have priority over a convoy and recover when labels hide",function()
		local _,s,r=setup(board(nil,1))
		s.names={[1]={x=32,y=32,size=300}}
		s.NamesChanged:Fire()
		r:step(1e9,1e9)
		local a=r.scene.extras
		local rect=assert(r:playerNameScreenRect(1))
		t.ok(#a.names>0)
		t.eq(a.layout.used,1)
		t.ok(not Placement.intersects(a.layout.obstacles[#a.layout.obstacles],rect))
		r:setTerritoryLabelsVisible(false)
		t.eq(#a.names,0)
		local x,y=r:worldToScreen(32.5,32.5)
		t.near(a.layout.pool[1].x,x,.01)
		t.near(a.layout.pool[1].y,y,.01)
		r:setTerritoryLabelsVisible(true)
		t.ok(not Placement.intersects(a.layout.obstacles[#a.layout.obstacles],rect))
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
		t.eq(#a.layout.pool,0)
		t.eq(#a.items,97)
		for i=1,12 do
			r:step(1e9,1e9)
			t.ok(#a.layout.pool<=math.min(6,i*2))
		end
		t.ok(a.layout.used>2)
		t.ok(a.layout.pool[1].tag.Text:find("guards"))
		local before=#a.layout.pool
		r:pan(11,0)
		t.eq(#a.layout.pool,before)
		update(s,board())
		r:step(1e9,1e9)
		for _,v in a.layout.pool do t.eq(v.root.Visible,false) end
		r:destroy()
	end)
	t.test("three static looks, bounded owned lights, preview reset and picture reuse",function()
		local e,s,r=setup(board("zombie"))
		local a=r.scene.extras
		local v=a.layout.pool[1]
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
