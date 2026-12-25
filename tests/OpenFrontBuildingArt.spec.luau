--!strict
-- The comic buildings: the sheet's layout, the swap once it has loaded, and
-- every state a building is drawn in.
return function(t)
	local fs,luau,rb=require("@lune/fs"),require("@lune/luau"),require("@lune/roblox")
	local native=luau.load(fs.readFile("tests/OpenFrontEffectsHarness.luau"))()
	local root=t.mount("src/client/Map/OpenFront","OpenFront")
	local Art,Visual=t.load(root.BuildingArt),t.load(root.UnitVisuals)
	local KINDS={"City","Port","Factory","Defense Post","SAM Launcher","Missile Silo","Airfield","Artillery","Railgun","Coastal Battery","Field Works"}
	local white=rb.Color3.new(1,1,1)
	local function near(a:any,b:any)
		t.near(a.R,b.R,1e-3);t.near(a.G,b.G,1e-3);t.near(a.B,b.B,1e-3)
	end
	local function setup():(any,any,any)
		local e=native(true)
		local s=e.client()
		s.tick,s.startTick=1,0
		local r=e.Renderer.new(e.instance("Frame"),buffer.create(4096),64,64,{autoStep=false,coasts=false,firstPaint="full"})
		r:setRoster({{id="me",smallID=1,playerType="HUMAN"},{id="other",smallID=2,playerType="HUMAN"}})
		return e,s,r
	end
	local function settle(r:any)
		for _=1,60 do r:step(1e9,1e9) end
	end
	local function fill(r:any,owner:number):any
		local c=r.core.palette[owner].fill
		return rb.Color3.new(Art.tint(c.r,c.g,c.b))
	end
	t.test("the sheet has a cell of its own for both layers of every building",function()
		local seen={}
		for _,kind in KINDS do
			local column=assert((Visual.sprite({type=kind})))
			for layer=0,1 do
				local x,y,w,h=Art.rect(column,layer)
				t.ok(x>=0 and y>=0 and x+w<=1024 and y+h<=1024,kind)
				for _,o in seen do t.ok(x+w<=o.x or o.x+w<=x or y+h<=o.y or o.y+h<=y,kind) end
				table.insert(seen,{x=x,y=y})
			end
		end
		t.eq(#seen,Art.columns*2)
	end)
	t.test("a pale owner gets a stronger tint, others and greys stay as they are",function()
		local r,g,b=Art.tint(.98,.8,.87)
		t.eq(r,.98)
		t.ok(g<.75 and b<.87 and b>g,"the same hue, stronger")
		for _,c in {{.8,.15,.25},{.78,.78,.78},{0,0,0},{1,1,1}} do
			local x,y,z=Art.tint(c[1],c[2],c[3])
			t.eq(x,c[1]);t.eq(y,c[2]);t.eq(z,c[3])
		end
		local last=Art.boost(.1)
		for i=2,80 do local b=Art.boost(i/10);t.ok(b<=last and b>=1);last=b end
		t.eq(Art.boost(3),1)
	end)
	t.test("plain symbols until the sheet has loaded, a refused sheet keeps them, then all swap at once",function()
		local e,s,r=setup()
		for i,kind in KINDS do s.units[i]={id=i,type=kind,owner=i%2+1,tile=100+i*3,active=true,level=1} end
		r:attachState(s);settle(r)
		t.ok(table.find(e.preloaded,Art.url)~=nil)
		local scene=r.scene
		t.eq(#scene.unitViews[1].parts,1)
		e.assetDone(Art.url,rb.Enum.AssetFetchStatus.Failure);settle(r)
		t.ok(not scene.comicBuildings and scene.unitViews[1].iconSlot~=nil)
		e.assetDone(Art.url,rb.Enum.AssetFetchStatus.Success);settle(r)
		for i,kind in KINDS do
			local v=scene.unitViews[i]
			local column=Visual.sprite({type=kind}) :: number
			t.eq(#v.parts,2,kind);t.eq(v.iconSlot,nil)
			for layer=0,1 do
				local x,y,w,h=Art.rect(column,layer)
				local part=v.parts[layer+1]
				t.eq(part.Image,Art.url);t.eq(part.ImageRectOffset,rb.Vector2.new(x,y));t.eq(part.ImageRectSize,rb.Vector2.new(w,h))
				t.eq(part.ImageTransparency,0);t.ok(part.Visible)
			end
			near(v.parts[1].ImageColor3,fill(r,i%2+1))
			t.eq(v.parts[2].ImageColor3,white)
			t.eq(v.root.Size,rb.UDim2.fromOffset(64,64))
		end
		for _,entry in scene.structureCache.slots do t.eq(entry.refs,0) end
		r:destroy()
	end)
	t.test("capture, construction, sabotage, dimming and a new building after the swap",function()
		local e,s,r=setup()
		s.units[1]={id=1,type="City",owner=1,tile=100,active=true,level=1}
		r:attachState(s);settle(r)
		e.assetDone(Art.url,rb.Enum.AssetFetchStatus.Success);settle(r)
		local scene=r.scene
		local v=scene.unitViews[1]
		local function change(key:string,value:any)
			s.units[1][key]=value
			s.UnitsChanged:Fire({s.units[1]},{});settle(r)
		end
		change("owner",2);near(v.parts[1].ImageColor3,fill(r,2))
		change("underConstruction",true);t.eq(v.parts[1].ImageColor3,rb.Color3.fromRGB(198,198,198))
		change("underConstruction",false);near(v.parts[1].ImageColor3,fill(r,2))
		change("dark",true)
		t.near(v.parts[1].ImageColor3.R,v.parts[1].ImageColor3.B,1e-3)
		for i=2,30 do e.now+=.1;s.TickApplied:Fire(i);r:step(1e9,1e9);t.ok(v.parts[1].ImageTransparency<.3) end
		change("dark",false);t.eq(v.parts[1].ImageTransparency,0);near(v.parts[1].ImageColor3,fill(r,2))
		scene:setHighlightStructureTypes({"Port"});settle(r)
		for _,part in v.parts do t.near(part.ImageTransparency,.7,1e-6) end
		scene:setHighlightStructureTypes(nil);settle(r)
		for _,part in v.parts do t.eq(part.ImageTransparency,0) end
		s.units[2]={id=2,type="Port",owner=1,tile=140,active=true,level=2}
		s.UnitsChanged:Fire({s.units[2]},{});settle(r)
		t.eq(#scene.unitViews[2].parts,2);t.eq(scene.unitViews[2].parts[1].Image,Art.url);t.eq(scene.unitViews[2].level.Text,"2")
		-- Idle frames and pans touch no building.
		local draws=scene.unitDraws
		settle(r);r:pan(30,10);r:step(1e9,1e9)
		t.eq(scene.unitDraws,draws)
		r:destroy()
	end)
	t.test("the build preview shows the comic building, half clear, red where it can't go",function()
		local e,s,r=setup()
		r:attachState(s);settle(r)
		e.assetDone(Art.url,rb.Enum.AssetFetchStatus.Success);settle(r)
		local ghost={ghostType="Port",tileX=20,tileY=20,ownerID=1,canBuild=true,validated=true,cost=0}
		r.scene:setBuildPreview(ghost);settle(r)
		local v=r.scene.ghostViews[1]
		t.eq(#v.parts,2);near(v.parts[1].ImageColor3,fill(r,1))
		for _=1,30 do r:pan(3,1);r:step(1e9,1e9) end
		for _,part in v.parts do t.near(part.ImageTransparency,.5,1e-6);t.eq(part.Image,Art.url) end
		ghost.canBuild=false
		r.scene:setBuildPreview(ghost);settle(r)
		t.ok(v.parts[1].ImageColor3.R>.99 and v.parts[1].ImageColor3.G<.4)
		r:destroy()
	end)
end
