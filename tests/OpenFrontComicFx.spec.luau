--!strict
-- Pure event scheduling plus the renderer property shim. No GPU or CDN.
return function(t)
	local fs,luau,rb,serde=require('@lune/fs'),require('@lune/luau'),require('@lune/roblox'),require('@lune/serde')
	local native=luau.load(fs.readFile('tests/OpenFrontEffectsHarness.luau'))()
	local H=luau.load(fs.readFile('tests/harness.luau'))()
	local root,of=H.mount('src/client/Map/OpenFront','OpenFront'),H.shared().OpenFront
	local Comic,Fx,Art=H.require(root.ComicFx),H.require(root.FxState),H.require(root.ArtilleryState)
	local specs,config=H.require(of.Executions.StrikeExecution).SPEC,H.require(of.Config)
	local policy=H.require(root.RenderPolicy)
	local center=128*256+128
	local function setup(touch:boolean?):(any,any,any)
		local r={ready=true,root={Visible=true},core={width=256,height=256},
			camera={width=256,height=256,viewportWidth=256,viewportHeight=256,left=12,top=-36,offsetX=0,offsetY=0,scale=1}}
		local comic=Comic.new(r,touch==true)
		comic:configure(config)
		local fx=Fx.new(256,{comic=comic,maskCap=4})
		local art=Art.new(256,specs); art.comic=comic
		return comic,fx,art
	end
	local function count(c:any,name:string?):number
		local n=0
		for _,e in c.slots do if e.finish>0 and (not name or e.name==name) then n+=1 end end
		return n
	end
	t.test('all 14 supplied URLs, row-major frame intervals and loop boundaries',function()
		t.eq(policy.comicFx,true)
		local ids=serde.decode('json',fs.readFile('art/fx/assets.json'))
		local n=0
		for name,ms in {atom=75,hydrogen=110,mega=100,warhead=55,scatter=75,strike=60,hit=40,air=55,
			building=65,splash=75,launch=65,muzzle=35,smoke=90,flame=60} do
			local s=Comic.sheets[name]
			t.eq(s.url,'rbxassetid://'..string.format('%.0f',ids[name])); n+=1
			local e={sheet=s,start=53}
			for i=0,16 do
				t.eq(Comic.frame(e,53+i*ms),i%16)
				t.eq(Comic.frame(e,52+(i+1)*ms),i%16)
			end
		end
		t.eq(n,14)
	end)
	t.test('each bomb uses config diameter, anchored ground, minimum zoom size, tint and independent masks',function()
		local c,fx=setup()
		for kind,name in {['Atom Bomb']='atom',['Hydrogen Bomb']='hydrogen',['Mega Nuke']='mega',
			['MIRV Warhead']='warhead',Scattershot='scatter'} do
			fx:clear()
			fx:deadUnit({type=kind,tile=center,reachedTarget=true},100,nil,'x_blast_ironroad')
			local e=c.slots[1]
			t.eq(e.name,name); t.eq(e.tiles,config:nukeMagnitudes(kind).outer*2/.9)
			t.eq(e.x,128.5);t.eq(e.y,128.5);t.ok(e.tint)
			t.eq(e.sheet.ground,if name=='warhead' or name=='scatter' then .5 else .7)
			local cam=c.renderer.camera
			cam.scale=.05;t.eq(Comic.project(cam,e),28);cam.scale=1
			t.eq(#fx.shockwaves,0); t.eq(#fx.sprites,0); t.eq(#fx.impacts,1)
			-- More and bigger puffs in a bigger crater, all inside it.
			local n=if e.tiles>=100 then math.min(9,(#c.slots-c.clouds)//2) else 3
			t.eq(count(c,'smoke'),math.ceil(n/2)); t.eq(count(c,'flame'),n//2)
			for _,p in c.slots do if p.loop and p.finish>0 then
				t.eq(p.finish,15100); t.ok(p.falloutTile); t.ok(p.tiles>=7 and p.tiles<=26)
				t.ok((p.x-e.x)^2+(p.y-e.y)^2<=(e.tiles*.45)^2,'inside the crater')
			end end
			fx:clear()
			fx:deadUnit({type=kind,tile=center,reachedTarget=false},100,nil,'x_blast_ironroad')
			t.eq(e.name,'air');t.eq(e.tint,nil);t.eq(#fx.impacts,0);t.eq(count(c),1)
		end
	end)
	t.test('train, shell, building, post and sinking only on the matching confirmed final record',function()
		local c,fx=setup()
		for id,kind in {'Shell','Train','City','Defense Post','Warship'} do
			local u={type=kind,id=id,tile=center,active=false,owner=1,reachedTarget=kind=='Shell'}
			fx:unitUpdates({u},{},100); fx:unitUpdates({u},{},101)
		end
		t.eq(count(c,'hit'),2); t.eq(count(c,'building'),2); t.eq(count(c,'splash'),1)
		t.eq(count(c),7);t.eq(c.slots[5].shipOwner,1);t.eq(c.slots[5].finish,1360)
		local p=c.slots[c.clouds+1]
		t.eq(p.finish,3100); t.eq(p.falloutTile,nil)
		c.renderer.camera.scale=.05; t.eq(Comic.project(c.renderer.camera,c.slots[1]),14)
		c.renderer.camera.scale=10; t.eq(Comic.project(c.renderer.camera,p),64)
	end)
	t.test('MIRV thins within eight tiles and 100ms, preserves mask path, bounded re-use under barrage',function()
		for _,touch in {true,false} do
			local c,fx=setup(touch)
			local function land(tile,now) fx:deadUnit({type='MIRV Warhead',tile=tile,reachedTarget=true},now) end
			land(center,100);land(center+8,199);land(center+9,199);land(center,200)
			t.eq(c.merged,1);t.eq(count(c,'warhead'),3);t.eq(#fx.impacts,4)
			for i=1,500 do land((i*29)%256+256*((i*17)%256),210) end
			t.eq(c.clouds,if touch then 20 else 40);t.eq(#c.slots,if touch then 32 else 64)
			t.eq(count(c,'warhead'),c.clouds);t.ok(c.culled>0);t.eq(#fx.impacts,4)
			t.eq(count(c),#c.slots)
			local slot=c.slots[1]
			c:clear();t.eq(c:emit('hit',center,300,13),slot)
		end
	end)
	t.test('at capacity a central hit and large blast displace edge hits, hidden and far offscreen drop',function()
		local c=setup(true)
		for i=1,c.clouds do c:emit('hit',i,1,13) end
		t.ok(c:emit('hit',center,1,13))
		t.ok(c:emit('hydrogen',center,1,220)); t.eq(c:emit('hit',0,1,13),nil)
		c.renderer.camera.scale=3;t.eq(c:emit('hit',0,2,13),nil)
		c.renderer.root.Visible=false;t.eq(c:emit('atom',center,2,66),nil)
	end)
	local function visible() return true end
	t.test('launch history excludes snapshots, waiting, upgrades, duplicate changes and MIRV submunitions',function()
		local c,_,a=setup()
		local n={type='Atom Bomb',id=1,tile=center,active=true,waitTicks=2}
		local sam={type='SAM Launcher',id=2,owner=1,level=1,tile=center,missileTimerQueue={1}}
		a:seed({n,sam});n.waitTicks=1;a:updates({n,sam},{},visible,1,1)
		n.waitTicks=0;sam.level=2;sam.missileTimerQueue={1,2}
		a:updates({n,sam},{},visible,1,1); t.eq(count(c),0)
		n.id=3;n.waitTicks=1;a:updates({n},{},visible,1,1);t.eq(count(c),0)
		n.waitTicks=0;sam.missileTimerQueue={2,3}
		a:updates({n,sam},{},visible,1,1);a:updates({n,sam},{},visible,1,1)
		t.eq(count(c,'launch'),2); t.eq(c.slots[1].tiles,16);t.eq(c.slots[2].tiles,8)
		n.type='MIRV Warhead';n.id=4;a:updates({n},{},visible,1,1);t.eq(count(c),2)
		n.type='MIRV';n.id=5;n.lastTile=center-1;a:updates({n},{},visible,1,1)
		t.eq(c.slots[3].x,127.5)
		n.id=6;a:updates({n},{},function() return false end,1,1);t.eq(count(c),3)
	end)
	t.test('rotated guns, rail beam and strike radii share the original visibility and once-only gates',function()
		local c,_,a=setup()
		local shot={type='Shell',id=1,sourceTile=center,tile=center,active=true}
		a:updates({shot},{},visible,1,1); t.eq(count(c),0)
		shot.tile+=256;a:updates({shot},{},visible,1.1,1);t.eq(c.slots[1].rotation,90)
		for id,kind in {'Artillery Shell','Air Strike','Railgun Shot'} do
			local u={type=kind,id=id+1,sourceTile=center,targetTile=center-4,tile=center,active=true}
			a:updates({u},{},visible,1.2,1);u.active=false;u.reachedTarget=true
			a:updates({u},{},visible,1.3,1);a:updates({u},{},visible,1.4,1)
		end
		t.eq(count(c,'muzzle'),3);t.eq(count(c,'hit'),1);t.eq(count(c,'launch'),1)
		t.eq(count(c,'strike'),2);t.eq(#a.marks,1);t.eq(a.marks[1].kind,'railBeam')
		t.eq(c.slots[5].tiles,specs['Air Strike'].radius*2/.9);t.eq(c.slots[7].tiles,specs['Railgun Shot'].radius*2/.9)
	end)
	t.test('preload, per-sheet fallback, reuse, fallout gate, hull order, snapshot and teardown',function()
		local env=native(true); local state=env.client()
		state.startTick=0
		local r=env.Renderer.new(env.instance('Frame'),buffer.create(4096),64,64,{autoStep=false,coasts=false,firstPaint='full'})
		r:attachState(state)
		local effects=r.scene.effects;local c=effects.comic
		t.eq(#env.preloaded,15);t.eq(r.ready,false) -- 14 effects and the buildings
		for _=1,300 do r:step(1e9,1e9);if r:isReady() then break end end
		t.ok(r:isReady());t.ok(effects.cloudLayer.ZIndex<r.scene.layers.Names.ZIndex)
		local total=#env.images
		local pos=32*64+32
		local s=c:emit('hit',pos,100,13)
		env.assetDone(s.sheet.url,rb.Enum.AssetFetchStatus.Failure)
		effects:step(120);local f=s.view;t.eq(f.ImageContent,effects.content);t.ok(f.Visible)
		env.assetDone(s.sheet.url,rb.Enum.AssetFetchStatus.Success)
		effects:step(300);t.eq(f.Image,s.sheet.url);t.eq(f.ImageRectOffset,rb.Vector2.new(256,256))
		effects:step(740);t.eq(f.Visible,false)
		c:clear()
		for _,url in env.preloaded do env.assetDone(url,rb.Enum.AssetFetchStatus.Success) end
		effects.state:deadUnit({tile=pos,type='Atom Bomb',reachedTarget=true},1000,nil,'x_blast_ironroad')
		effects:step(1200);t.eq(s.view,f);t.ok(f.ImageColor3~=rb.Color3.new(1,1,1))
		local puff=c.slots[c.clouds+1]
		t.eq(puff.view,nil)
		buffer.writeu16(r.core.tileState,puff.falloutTile*2,8192);effects:step(1210);t.ok(puff.view.Visible)
		buffer.writeu16(r.core.tileState,puff.falloutTile*2,0);effects:step(1220);t.eq(puff.view.Visible,false)
		effects.state:deadUnit({tile=pos,type='Warship',owner=1,lastTile=pos-1},3000)
		effects:step(3050);t.eq(s.view,f);t.eq(f.ImageColor3,rb.Color3.new(1,1,1))
		t.ok(s.hull.Visible and s.hull.ZIndex<f.ZIndex);t.eq(#env.images,total)
		state.Snapshot:Fire();t.eq(f.Visible,false);t.eq(s.hull.Visible,false);t.eq(count(c),0)
		r:destroy();t.ok(f.destroyed);t.eq(#c.slots,0)
	end)
	t.test('real client signals seed without launching, later shots reach the split layer while preload waits',function()
		local env=native(true)
		env.uis.TouchEnabled=true;env.holdPreload=true;env.policy.splitMapGuis=true;env.mapGui.DisplayOrder=0
		local state=env.client();state.startTick=0
		local pos=32*64+32
		local seeded={id=1,type='Atom Bomb',tile=pos,lastTile=pos,owner=1,active=true,targetTile=pos+4}
		state.units[1]=seeded
		local r=env.Renderer.new(env.instance('Frame'),buffer.create(4096),64,64,
			{autoStep=false,coasts=false,firstPaint='full',guiHost=env.mapGui})
		r:attachState(state)
		for _=1,300 do r:step(1e9,1e9);if r:isReady() then break end end
		local effects=r.scene.effects;local c=effects.comic
		t.ok(r:isReady());t.eq(c.clouds,20);t.eq(coroutine.status(c.job),'suspended')
		t.eq(effects.cloudLayer.Parent,r.guiLayers:parent('Telegraphs'))
		state.UnitsChanged:Fire({seeded},{})
		t.eq(count(c),0)
		local shot={id=2,type='Artillery Shell',tile=pos,sourceTile=pos,targetTile=pos+4,owner=1,active=true}
		state.units[2]=shot;state.UnitsChanged:Fire({shot},{})
		t.eq(count(c,'muzzle'),1)
		shot.active=false;shot.reachedTarget=true;shot.tile=pos+4
		state.UnitsChanged:Fire({shot},{})
		t.eq(count(c,'hit'),1);t.eq(#r.scene.artillery.state.marks,0)
		seeded.active=false;seeded.reachedTarget=true
		state.Snapshot:Fire();state.UnitsChanged:Fire({shot,seeded},{})
		t.eq(count(c),0)
		r:destroy();t.eq(coroutine.status(c.job),'dead')
	end)
end
