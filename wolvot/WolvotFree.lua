--!native
--!optimize 2
-- Wolvot Free local Luau policy. Blox League and Turbo Soccer adapters.
local Players=game:GetService("Players")
local RunService=game:GetService("RunService")
local UIS=game:GetService("UserInputService")
local RS=game:GetService("ReplicatedStorage")
local LP=Players.LocalPlayer
local env=type(getgenv)=="function" and getgenv() or _G
if type(env.ExperimentalBotUnload)=="function"then pcall(env.ExperimentalBotUnload)end
if type(env.WolvotFreeUnload)=="function"then pcall(env.WolvotFreeUnload)end

local alive,enabled,ready=false,false,false
alive=true
local connections={}
local gui=Instance.new("ScreenGui")
gui.Name="WolvotFreeBot"
gui.ResetOnSpawn=false
gui.IgnoreGuiInset=true
gui.DisplayOrder=80
gui.ZIndexBehavior=Enum.ZIndexBehavior.Sibling
gui.Parent=LP:WaitForChild("PlayerGui")
local frame=Instance.new("Frame")
frame.Name="Panel";frame.Size=UDim2.fromOffset(250,124);frame.Position=UDim2.new(0,20,.28,0)
frame.BackgroundColor3=Color3.fromRGB(22,24,32);frame.BorderSizePixel=0;frame.Active=true;frame.Parent=gui
local corner=Instance.new("UICorner");corner.CornerRadius=UDim.new(0,12);corner.Parent=frame
local header=Instance.new("TextLabel")
header.Name="DragHandle";header.Size=UDim2.new(1,-20,0,34);header.Position=UDim2.fromOffset(12,0)
header.BackgroundTransparency=1;header.Text="Wolvot Free · v1.0.1 tuned · F6/F7";header.Font=Enum.Font.GothamBold
header.TextColor3=Color3.fromRGB(223,227,244);header.TextSize=14;header.TextXAlignment=Enum.TextXAlignment.Left;header.Active=true;header.Parent=frame
local toggle=Instance.new("TextButton")
toggle.Name="Toggle";toggle.Size=UDim2.new(1,-24,0,38);toggle.Position=UDim2.fromOffset(12,36)
toggle.BackgroundColor3=Color3.fromRGB(60,64,83);toggle.Text="BOT OFF";toggle.Font=Enum.Font.GothamBold
toggle.TextSize=15;toggle.TextColor3=Color3.new(1,1,1);toggle.BorderSizePixel=0;toggle.Parent=frame
local tc=Instance.new("UICorner");tc.CornerRadius=UDim.new(0,8);tc.Parent=toggle
local label=Instance.new("TextLabel")
label.Name="Status";label.Size=UDim2.new(1,-24,0,38);label.Position=UDim2.fromOffset(12,80)
label.Text="Loading model...";label.TextColor3=Color3.fromRGB(172,182,208);label.Font=Enum.Font.Gotham
label.TextSize=12;label.TextWrapped=true;label.TextXAlignment=Enum.TextXAlignment.Left;label.TextYAlignment=Enum.TextYAlignment.Top
label.BackgroundTransparency=1;label.Parent=frame
local message="Loading model..."
local function connect(signal,callback)local c=signal:Connect(callback);table.insert(connections,c);return c end
local function status(value)message=value end
local function clampPanel(x,y)
    local camera=workspace.CurrentCamera
    if camera then local s=camera.ViewportSize;x=math.clamp(x,0,math.max(0,s.X-frame.AbsoluteSize.X));y=math.clamp(y,0,math.max(0,s.Y-frame.AbsoluteSize.Y))end
    frame.Position=UDim2.fromOffset(x,y)
end
local drag
connect(header.InputBegan,function(input)
    if input.UserInputType==Enum.UserInputType.MouseButton1 or input.UserInputType==Enum.UserInputType.Touch then
        drag={input=input,start=input.Position,position=frame.AbsolutePosition,touch=input.UserInputType==Enum.UserInputType.Touch}
    end
end)
connect(UIS.InputChanged,function(input)
    if drag and ((drag.touch and input==drag.input)or(not drag.touch and input.UserInputType==Enum.UserInputType.MouseMovement))then
        local delta=input.Position-drag.start;clampPanel(drag.position.X+delta.X,drag.position.Y+delta.Y)
    end
end)
connect(UIS.InputEnded,function(input)
    if drag and(input==drag.input or(not drag.touch and input.UserInputType==Enum.UserInputType.MouseButton1))then drag=nil end
end)

local generation=0
local action,job,pending
local nextTick,lastProgress,lastTick=0,0,nil
local lastPublished,decisions,computeMs,latencyMs=0,0,0,0
local identity,arenaIdentity,carIdentity,opponentIdentity
local centered=false
local previous={0,0,0,0,0,0,0,0}
local P,Input,Prediction,refreshGame
local Controller
local matchWaiting="Finding game interfaces"
local blocked=false
local hooked={}
local errorAt=0
local function reset()
    generation+=1;action=nil;job=nil;pending=nil;nextTick=0;lastPublished=0
    for i=1,8 do previous[i]=0 end
end
-- An action is only applied while it is recent; if decisions stop arriving
-- (stalled inference, frozen simulation) the player's own input takes over.
local STALE_AFTER=.75
local function fresh()return os.clock()-lastPublished<STALE_AFTER end
local unload
unload=function()
    if not alive then return end
    alive=false;enabled=false;reset()
    for _,c in connections do c:Disconnect()end
    for i=#hooked,1,-1 do
        local h=hooked[i]
        if h.object[h.key]==h.wrapper then h.object[h.key]=h.restore end
    end
    table.clear(hooked)
    if env.WolvotFreeUnload==unload then env.WolvotFreeUnload=nil end
    gui:Destroy()
end
env.WolvotFreeUnload=unload
connect(gui.Destroying,unload)
local function setEnabled(value)
    enabled=value;reset()
    toggle.Text=enabled and "BOT ON" or "BOT OFF"
    toggle.BackgroundColor3=enabled and Color3.fromRGB(76,122,219)or Color3.fromRGB(60,64,83)
    status(enabled and "ON · Waiting for live match" or "OFF · Ready")
end
connect(toggle.Activated,function()setEnabled(not enabled)end)
connect(UIS.InputBegan,function(input,processed)
    if processed then return end
    if input.KeyCode==Enum.KeyCode.F6 then setEnabled(not enabled)
    elseif input.KeyCode==Enum.KeyCode.F7 then unload()end
end)
local uiClock=0
connect(RunService.Heartbeat,function(dt)
    uiClock+=dt
    if uiClock>=.2 then uiClock=0;if label.Text~=message then label.Text=message end end
end)

task.spawn(function()
while alive do
local connectionStart=#connections
local ok,err=xpcall(function()
    assert(type(vector)=="table" and type(vector.create)=="function","This runner needs Luau vector support")
    assert(type(buffer)=="table" and type(buffer.readf32)=="function","This runner needs Luau buffer support")
    local Policy=(function()
local Policy = {}
Policy.__index = Policy
local create, zero = vector.create, vector.zero
local specs = {{109,1024},{1024,1024},{1024,1024},{1024,1024},{1024,1024},{1024,1024},{1024,1024},{1024,1024},{1024,90}}
Policy.bytes = 30273896
Policy.actions = {}
for _,throttle in {-1,0,1} do
    for _,steer in {-1,0,1} do
        for _,boost in {0,1} do
            for _,brake in {0,1} do
                if boost==0 or throttle==1 then
                    table.insert(Policy.actions,{throttle,steer,0,steer,0,0,boost,brake})
                end
            end
        end
    end
end
for _,pitch in {-1,0,1} do
    for _,yaw in {-1,0,1} do
        for _,roll in {-1,0,1} do
            for _,jump in {0,1} do
                for _,boost in {0,1} do
                    if not(jump==1 and yaw~=0) and not(pitch==0 and roll==0 and jump==0) then
                        table.insert(Policy.actions,{boost,yaw,pitch,yaw,roll,jump,boost,(jump==1 and (pitch~=0 or yaw~=0 or roll~=0)) and 1 or 0})
                    end
                end
            end
        end
    end
end
assert(#Policy.actions==90,"Invalid action table")

function Policy.decode(chunks,checkpoint,fastDecoder)
    local output=buffer.create(Policy.bytes)
    local offset=0
    local alphabet="ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
    local map=table.create(256,0)
    for i=1,64 do map[string.byte(alphabet,i)]=i-1 end
    for index,chunk in chunks do
        local encoded=chunk.encoded
        assert(type(encoded)=="string" and #encoded%4==0,"Invalid model chunk")
        local decoded
        if fastDecoder then
            local ok,value=pcall(fastDecoder,encoded)
            if ok and type(value)=="string"and #value==chunk.bytes then decoded=value end
        end
        if decoded then buffer.writestring(output,offset,decoded);offset+=#decoded
        else
            local finish=offset+chunk.bytes
            for i=1,#encoded,4 do
                local a,b,c,d=string.byte(encoded,i,i+3)
                local n=map[a]*262144+map[b]*4096+map[c]*64+map[d]
                if offset<finish then buffer.writeu8(output,offset,bit32.rshift(n,16));offset+=1 end
                if offset<finish then buffer.writeu8(output,offset,bit32.band(bit32.rshift(n,8),255));offset+=1 end
                if offset<finish then buffer.writeu8(output,offset,bit32.band(n,255));offset+=1 end
                if i%16384==1 and checkpoint then checkpoint("Decoding Wolvot weights",offset/Policy.bytes)end
            end
            assert(offset==finish,"Incomplete model chunk")
        end
        chunk.encoded=nil
        if checkpoint then checkpoint("Decoded chunk "..index.."/"..#chunks,offset/Policy.bytes)end
    end
    assert(offset==Policy.bytes,"Incomplete Wolvot model")
    return output
end

function Policy.load(bytes,checkpoint)
    assert(buffer.len(bytes)==Policy.bytes,"Model size mismatch")
    local layers, offset = {}, 0
    local read=buffer.readf32
    for index,spec in specs do
        local inputs, outputs = spec[1],spec[2]
        local groups=math.ceil(inputs/3)
        -- One weight table per output row: the forward pass walks a row
        -- linearly instead of recomputing row*groups+j on every element.
        local layer={inputs=inputs,outputs=outputs,groups=groups,rows=table.create(outputs),b=table.create(outputs),packed=table.create(groups),x=table.create(outputs,0)}
        for row=0,outputs-1 do
            local base=offset+row*inputs*4
            local weights=table.create(groups)
            for group=0,groups-1 do
                local col=group*3
                weights[group+1]=create(read(bytes,base+col*4),col+1<inputs and read(bytes,base+(col+1)*4) or 0,col+2<inputs and read(bytes,base+(col+2)*4) or 0)
            end
            layer.rows[row+1]=weights
            if row%16==0 and checkpoint then checkpoint("Preparing layer "..index.."/9",(index-1+row/outputs)/9) end
        end
        offset+=inputs*outputs*4
        for i=1,outputs do layer.b[i]=read(bytes,offset);offset+=4 end
        if index<#specs then
            layer.g,layer.n=table.create(outputs),table.create(outputs)
            for i=1,outputs do layer.g[i]=read(bytes,offset);offset+=4 end
            for i=1,outputs do layer.n[i]=read(bytes,offset);offset+=4 end
        end
        layers[index]=layer
    end
    assert(offset==Policy.bytes,"Model layout mismatch")
    return setmetatable({layers=layers},Policy)
end

-- Dot product of one weight row with the packed input. Typed locals let
-- native codegen keep the accumulators in SIMD registers; six products per
-- iteration across three accumulators hide the add latency. About 3x faster
-- than the plain loop under --!native and no slower when interpreted.
local function dot(w:{vector},packed:{vector},groups:number,tail:number):number
    local a:vector,b:vector,c:vector=zero,zero,zero
    local j=1
    while j<=tail do
        a+=w[j]*packed[j]+w[j+1]*packed[j+1]
        b+=w[j+2]*packed[j+2]+w[j+3]*packed[j+3]
        c+=w[j+4]*packed[j+4]+w[j+5]*packed[j+5]
        j+=6
    end
    for k=tail+1,groups do a+=w[k]*packed[k] end
    local s=a+b+c
    return s.x+s.y+s.z
end

function Policy:forward(observation,checkpoint)
    assert(#observation==109,"Expected 109 observations")
    local x=observation
    for _,layer in self.layers do
        local packed:{vector},rows:{{vector}},bias:{number},y:{number}=layer.packed,layer.rows,layer.b,layer.x
        local groups:number,outputs:number,inputs:number=layer.groups,layer.outputs,layer.inputs
        local tail=groups-groups%6
        for j=1,groups do
            local col=(j-1)*3
            packed[j]=create(x[col+1],col+2<=inputs and x[col+2] or 0,col+3<=inputs and x[col+3] or 0)
        end
        for row=1,outputs do
            y[row]=dot(rows[row],packed,groups,tail)+bias[row]
            if row%16==0 and checkpoint then checkpoint() end
        end
        if layer.g then
            local gain:{number},shift:{number}=layer.g,layer.n
            local mean=0
            for i=1,outputs do mean+=y[i] end
            mean/=outputs
            local variance=0
            for i=1,outputs do local d=y[i]-mean;variance+=d*d end
            local inv=1/math.sqrt(variance/outputs+1e-5)
            for i=1,outputs do y[i]=math.max(0,(y[i]-mean)*inv*gain[i]+shift[i]) end
        end
        x=y
        if checkpoint then checkpoint() end
    end
    return x
end

function Policy.select(logits,flags)
    local best,value=1,-math.huge
    for i=1,90 do
        local v=logits[i]
        assert(v==v and math.abs(v)<math.huge,"Non-finite Wolvot output")
        if v>value then best,value=i,v end
    end
    return best,Policy.actions[best]
end
return Policy

end)()
    Controller=(function()
-- Scheduling only. Never modifies, replaces, or reselects a policy action.
local Controller={}
function Controller.budget(dt)
    -- Match v0.1 on fast devices. Allow slightly longer slices at low FPS.
    if dt<=1/60 then return math.clamp(dt*.42,.0025,.008) end
    return math.clamp(dt*.25,.007,.010)
end
return Controller

end)()
    local Observation=(function()
local Observation={}
Observation.locations={{0,-4240,70},{-1792,-4184,70},{1792,-4184,70},{-3072,-4096,73},{3072,-4096,73},{-940,-3308,70},{940,-3308,70},{0,-2816,70},{-3584,-2484,70},{3584,-2484,70},{-1788,-2300,70},{1788,-2300,70},{-2048,-1036,70},{0,-1024,70},{2048,-1036,70},{-3584,0,73},{-1024,0,70},{1024,0,70},{3584,0,73},{-2048,1036,70},{0,1024,70},{2048,1036,70},{-1788,2300,70},{1788,2300,70},{-3584,2484,70},{3584,2484,70},{0,2816,70},{-940,3310,70},{940,3308,70},{-3072,4096,73},{3072,4096,73},{-1792,4184,70},{1792,4184,70},{0,4240,70}}
local function append(o,v,scale,invert)
    local sign=invert and -scale or scale
    o[#o+1]=v.x*sign;o[#o+1]=v.y*sign;o[#o+1]=v.z*scale
end
local function localVec(o,v,rotation,scale)
    o[#o+1]=vector.dot(v,rotation.forward)*scale
    o[#o+1]=vector.dot(v,rotation.right)*scale
    o[#o+1]=vector.dot(v,rotation.up)*scale
end
local air={0,0};local lastTick
function Observation.reset()air={0,0};lastTick=nil end
function Observation.track(own,opponent,tick)
    local elapsed=lastTick and math.max(0,tick-lastTick)or 0
    if lastTick and tick<lastTick then air={0,0}end
    lastTick=tick
    for i,st in {own,opponent}do air[i]=st and not st.isOnGround and(air[i]+elapsed)or 0 end
end
function Observation.flags(st)
    return {ground=st.isOnGround,boost=st.boost>0,jump=st.isOnGround or not st.hasJumped,
        flip=not(st.hasDoubleJumped or st.hasFlipped)or not st.hasJumped}
end
local function player(o,st,ball,invert,airborneTicks)
    append(o,st.pos,1/5000,invert);append(o,st.rot.forward,1,invert);append(o,st.rot.up,1,invert)
    append(o,st.vel,1/2300,invert);append(o,st.angVel,1/3,invert)
    localVec(o,st.angVel,st.rot,1/3)
    localVec(o,ball.pos-st.pos,st.rot,1/5000)
    localVec(o,ball.vel-st.vel,st.rot,1/2300)
    o[#o+1]=st.boost/100;o[#o+1]=(st.isOnGround or airborneTicks<=6)and 1 or 0
    o[#o+1]=(not(st.hasDoubleJumped or st.hasFlipped)or not st.hasJumped)and 1 or 0
    o[#o+1]=st.isDemoed and 1 or 0;o[#o+1]=st.hasJumped and 1 or 0
end
function Observation.mapPads(pads)
    assert(#pads==34,"Expected the standard 34 boost pads")
    local result,used={},{}
    for i,target in Observation.locations do
        local chosen,best
        for _,pad in pads do
            if not used[pad] and pad.pos then
                local p=pad.pos
                local d=(p.x-target[1])^2+(p.y-target[2])^2+(p.z-target[3])^2
                if not best or d<best then chosen,best=pad,d end
            end
        end
        assert(chosen and best<256,"Boost-pad coordinates do not match training")
        result[i]=chosen;used[chosen]=true
    end
    return result
end
function Observation.build(ball,own,opponent,pads,previous,team)
    local o={};local invert=team==1
    append(o,ball.pos,1/5000,invert);append(o,ball.vel,1/2300,invert);append(o,ball.angVel,1/3,invert)
    for i=1,8 do o[#o+1]=previous[i] end
    for i=1,34 do
        local pad=pads[invert and 35-i or i]
        assert(type(pad.isActive)=="boolean","Boost-pad active flag unavailable")
        assert(pad.isActive or type(pad.cooldown)=="number","Boost cooldown unavailable")
        o[#o+1]=pad.isActive and 1 or 1/(1+math.max(0,pad.cooldown))
    end
    player(o,own,ball,invert,air[1])
    if opponent then player(o,opponent,ball,invert,air[2])else for _=1,29 do o[#o+1]=0 end end
    assert(#o==109,"Invalid observation layout")
    for _,v in o do assert(type(v)=="number" and v==v and math.abs(v)<math.huge,"Non-finite observation") end
    return o
end
return Observation

end)()
    local encoded={{url="https://vanta-lua.brahlamapringles.workers.dev/wolvot-free/66b5599996325f73-01.b64",bytes=8388608,encoded_bytes=11184812,sha256="e321e34cd37b3d372c55969539960a66e80afe41852b142e55a3e87d5c740673"},{url="https://vanta-lua.brahlamapringles.workers.dev/wolvot-free/66b5599996325f73-02.b64",bytes=8388608,encoded_bytes=11184812,sha256="50a1bee396bbb8b8ea8de1e1412144275c6d07ba8e446ba3b08b1c990090a6e7"},{url="https://vanta-lua.brahlamapringles.workers.dev/wolvot-free/66b5599996325f73-03.b64",bytes=8388608,encoded_bytes=11184812,sha256="2186e0232f00002a06a96923f35946532c4ce89cee35d73d4cbcce6da4e48fc7"},{url="https://vanta-lua.brahlamapringles.workers.dev/wolvot-free/66b5599996325f73-04.b64",bytes=5108072,encoded_bytes=6810764,sha256="1db22e7663a1eaf0048b59f40128f2bdd958fb13a5f7bc7d6395ae176cd3da3f"}}
    local MODEL_ID="66b5599996325f73"
    local loadSlice=os.clock()
    local function loading(stage,fraction)
        if not alive then error("Unloaded",0)end
        if os.clock()-loadSlice>=.005 then
            status(stage.." · "..math.floor(fraction*100).."%")
            task.wait();loadSlice=os.clock()
        end
    end
    local fastDecoder=type(crypt)=="table" and crypt.base64decode or nil

    -- Published SHA-256 per chunk; checked when the executor has crypt.hash.
    -- Accepts a hash of either the base64 text or the decoded bytes.
    local function sha256(data)
        if type(crypt)~="table" or type(crypt.hash)~="function" then return nil end
        local good,value=pcall(crypt.hash,data,"sha256")
        if good and type(value)=="string" then
            value=string.lower(value)
            if #value==64 and not string.find(value,"[^0-9a-f]") then return value end
        end
        return nil
    end
    local function chunkMatches(chunk,body)
        local digest=sha256(body)
        if not digest then return nil end
        if digest==chunk.sha256 then return true end
        if fastDecoder then
            local good,raw=pcall(fastDecoder,body)
            if good and type(raw)=="string" and sha256(raw)==chunk.sha256 then return true end
        end
        return false
    end

    -- On-disk cache of the decoded weights, so later runs skip the 40 MB
    -- download and the base64 decode. Validated with a checksum on every read.
    local fs=type(readfile)=="function" and type(writefile)=="function" and type(isfile)=="function"
    local cacheDir="WolvotFree"
    local cachePath=cacheDir.."/model-"..MODEL_ID..".bin"
    local sumPath=cachePath..".sum"
    local function checksum(b)
        local a,s=0,0
        local words=buffer.len(b)//4
        local readu32=buffer.readu32
        for i=0,words-1 do
            a=(a+readu32(b,i*4))%4294967296
            s=(s+a)%4294967296
            if i%524288==0 then loading("Checking model",i/words) end
        end
        return string.format("%08x%08x",a,s)
    end
    local function removeCache()
        pcall(function()
            if type(delfile)~="function" then return end
            if isfile(cachePath) then delfile(cachePath) end
            if isfile(sumPath) then delfile(sumPath) end
        end)
    end
    local function cacheRead()
        if not fs or env.WolvotNoCache==true then return nil end
        local good,result=pcall(function()
            if not isfile(cachePath) then return nil end
            if not isfile(sumPath) then return false end
            local data=readfile(cachePath)
            if type(data)~="string" or #data~=Policy.bytes then return false end
            local b=buffer.fromstring(data)
            data=nil
            if checksum(b)~=readfile(sumPath) then return false end
            return b
        end)
        if not alive then error("Unloaded",0) end
        if good and result then return result end
        if not good or result==false then removeCache() end
        return nil
    end
    local function cacheWrite(b)
        if not fs or env.WolvotNoCache==true then return end
        pcall(function()
            if type(isfolder)=="function" and type(makefolder)=="function" and not isfolder(cacheDir) then makefolder(cacheDir) end
            local sum=checksum(b)
            writefile(cachePath,buffer.tostring(b))
            -- Some executors' file APIs are not binary-safe: read it back and
            -- only keep the cache if it survived intact.
            local back=readfile(cachePath)
            if type(back)=="string" and #back==Policy.bytes and checksum(buffer.fromstring(back))==sum then
                writefile(sumPath,sum)
            else
                removeCache()
            end
        end)
        if not alive then error("Unloaded",0) end
    end

    local bytes=cacheRead()
    local modelSource="cached"
    if not bytes then
        local verified,checked=0,0
        for i,chunk in encoded do
            local attempts=0
            while true do
                attempts+=1
                status("Downloading Wolvot model "..i.."/"..#encoded..(attempts>1 and " (retry)" or ""))
                local body=game:HttpGet(chunk.url)
                assert(alive,"Unloaded")
                assert(type(body)=="string"and #body==chunk.encoded_bytes,"Incomplete Wolvot model download")
                local match=nil
                if env.WolvotSkipVerify~=true then match=chunkMatches(chunk,body) end
                if match~=nil then checked+=1 end
                if match==true then verified+=1 end
                if match~=false or attempts>=2 then
                    if match==false then
                        -- Same mismatch twice is not transfer corruption.
                        assert(env.WolvotStrictVerify~=true,"Model chunk "..i.." failed its SHA-256 check")
                        warn("[Wolvot Free] Model chunk "..i.." does not match its published SHA-256; using it anyway")
                    end
                    chunk.encoded=body
                    break
                end
            end
            task.wait()
        end
        bytes=Policy.decode(encoded,loading,fastDecoder)
        cacheWrite(bytes)
        modelSource=checked==0 and "downloaded" or ("downloaded, "..verified.."/"..#encoded.." SHA-256 verified")
    end
    encoded=nil
    local network=Policy.load(bytes,loading)
    bytes=nil
    print("[Wolvot Free] Model ready ("..modelSource..")")
    ready=true
    status(enabled and "ON - Ready - Finding match" or "OFF - Ready - Waiting for match")

    local function warnOnce(value)
        local now=os.clock()
        if now-errorAt>3 then errorAt=now;warn("[Wolvot Free] "..tostring(value))end
    end
    local function install(object,key,factory)
        local original=object[key]
        local restore=rawget(object,key)
        assert(type(original)=="function","Missing "..key.." interface")
        local wrapper=factory(original)
        object[key]=wrapper
        table.insert(hooked,{object=object,key=key,wrapper=wrapper,original=original,restore=restore})
    end
        local function attachTurbo(input,prediction,const)
        local function vec(value)
            if typeof(value)=="vector"then return value end
            return vector.create(value.X,value.Y,value.Z)
        end
        local proxy,sourceMatch,padSourceTurbo,livePredictor
        local probeAt,liveAdvancedAt=0,0
        local seen=setmetatable({},{__mode="k"})
        local bound=setmetatable({},{__mode="k"})
        local cachedTick,cachedPrint,cachedIndex
        local numericKeys={}
        local function discover()
            if type(getgc)~="function"then return end
            for _,item in getgc(true)do
                if type(item)=="table"and rawget(item,1)=="boost"and rawget(item,7)=="supersonicTime"and #item==13 then
                    numericKeys[#numericKeys+1]=item
                end
            end
        end
        discover()
        local function timer(car,index,name)
            if type(car[name])=="number"then return car[name]end
            for _,keys in numericKeys do
                if type(car[keys[2]])=="number"and type(car[keys[3]])=="number"and type(car[keys[4]])=="number"then return car[keys[index]]end
            end
            return nil
        end
        local function refresh(self,force)
            local match=self.match
            local print=match and self.prints and self.prints[match.tick]
            if not print then P=nil;matchWaiting="Waiting for Turbo Soccer simulation";return end
            -- _remember refreshes corrected data immediately. A following step
            -- with the same print can reuse it without rebuilding every table.
            if not force and match==sourceMatch and match.tick==cachedTick
                and print==cachedPrint and self.localIndex==cachedIndex then
                P=proxy
                return
            end
            if match~=sourceMatch then
                reset();sourceMatch=match;padSourceTurbo=nil
                local arena={cars={},boostPads={},phase=print[1],ball={}}
                function arena:IsBallScored()return self.phase~="play"end
                function arena.ball:GetState()return self.state end
                proxy={arena=arena,tick=match.tick,localCarId=self.localIndex}
                function proxy:LocalCar()return self.localCarId and self.arena.cars[self.localCarId]end
            end
            proxy.tick=match.tick;proxy.localCarId=self.localIndex
            local arena=proxy.arena
            arena.phase=print[1]
            arena.ball.state={pos=vec(print[6]),vel=vec(print[7]),angVel=vec(print[8])}
            for i,record in match.cars do
                local at=9+(i-1)*7
                local car=arena.cars[i]
                if not car or car.source~=record.car then
                    car={id=i,source=record.car}
                    function car:GetState()return self.state end
                    arena.cars[i]=car
                end
                car.team=record.team
                local flags=print[at+6]
                assert(type(flags)=="number","Incomplete Turbo Soccer car snapshot")
                local function flag(bit)return bit32.band(flags,bit)~=0 end
                local forward,up=vec(print[at+3]),vec(print[at+4])
                car.state={pos=vec(print[at]),vel=vec(print[at+1]),angVel=vec(print[at+2]),
                    rot={forward=forward,up=up,right=vector.cross(up,forward)},
                    boost=print[at+5],isOnGround=flag(1),hasJumped=flag(2),hasDoubleJumped=flag(4),
                    hasFlipped=flag(8),isFlipping=flag(16),isJumping=flag(32),isDemoed=flag(2048),
                    airTimeSinceJump=timer(record.car,4,"airTimeSinceJump"),flipTime=timer(record.car,3,"flipTime")}
            end
            for i=#arena.cars,#match.cars+1,-1 do arena.cars[i]=nil end
            local rawPads=assert(match.pads and match.pads.pads,"Missing Turbo Soccer boost pads")
            if padSourceTurbo~=rawPads then
                arena.boostPads={};padSourceTurbo=rawPads
                local index=0
                for _,positions in {const.PADS_BIG,const.PADS_SMALL}do
                    for _,position in positions do index+=1;arena.boostPads[index]={pos=vec(position)}end
                end
                assert(index==34,"Unsupported Turbo Soccer boost-pad layout")
            end
            for i,pad in arena.boostPads do
                local raw=assert(rawPads[i],"Missing Turbo Soccer boost pad")
                pad.isActive=raw.isActive
                pad.cooldown=raw.cooldown or (raw.ticks and raw.ticks*(const.TICK_TIME or 1/120))
                assert(type(pad.cooldown)=="number","Missing Turbo Soccer boost-pad timer")
            end
            cachedTick,cachedPrint,cachedIndex=match.tick,print,self.localIndex
            P=proxy
            matchWaiting=proxy.localCarId and "Waiting for live match"or"Waiting for your car"
            if proxy~=identity or proxy.tick~=lastTick then lastProgress=os.clock()end
            lastTick=proxy.tick
        end
        local function selectControls(controls)
            local own=P and P:LocalCar()
            if enabled and ready and not blocked and action and fresh() and own and controls
                and own==carIdentity and P==identity and P.arena==arenaIdentity
                and not own.state.isDemoed and not P.arena:IsBallScored()then
                local result=table.clone(controls)
                result.throttle,result.steer,result.pitch,result.yaw,result.roll=action[1],action[2],action[3],action[4],action[5]
                result.jump,result.boost,result.handbrake=action[6]>0,action[7]>0,action[8]>0
                for i=1,8 do previous[i]=action[i]end
                return result
            end
            return controls
        end
        local function refreshLive(self,force)
            if livePredictor~=self or not proxy or proxy.tick~=(self.match and self.match.tick)then liveAdvancedAt=os.clock()end
            livePredictor=self
            return refresh(self,force)
        end
        local function wrapStep(original)
            return function(self,controls,...)
                if alive and type(self.localIndex)=="number"then
                    local good,why=pcall(refreshLive,self)
                    if good then controls=selectControls(controls)
                    else reset();P=nil;matchWaiting="Turbo data · "..tostring(why):sub(1,100);warnOnce(why)end
                end
                return original(self,controls,...)
            end
        end
        local function wrapRemember(original)
            return function(self,...)
                local result=table.pack(original(self,...))
                if alive and self.localIndex then
                    local good,why=pcall(refreshLive,self,true)
                    if not good then reset();P=nil;matchWaiting="Turbo data · "..tostring(why):sub(1,100);warnOnce(why)end
                end
                return table.unpack(result,1,result.n)
            end
        end
        local function bindInstance(instance)
            if bound[instance]then return end
            bound[instance]=true
            -- A live object can use a different loaded copy of Prediction, or
            -- hide its metatable. Hook that object instead of requiring identity.
            if type(instance.step)=="function"and instance.step~=prediction.step then install(instance,"step",wrapStep)end
            if type(instance._remember)=="function"and instance._remember~=prediction._remember then install(instance,"_remember",wrapRemember)end
        end
        local function reacquire()
            if type(getgc)~="function"or os.clock()<probeAt then return end
            probeAt=os.clock()+1
            local best,bestScore
            local ok,items=pcall(getgc,true)
            if not ok or type(items)~="table"then return end
            for _,candidate in items do
                if type(candidate)=="table"then
                    local match,prints,index=rawget(candidate,"match"),rawget(candidate,"prints"),rawget(candidate,"localIndex")
                    if type(match)=="table"and type(prints)=="table"and type(index)=="number"
                        and type(match.tick)=="number"and type(match.cars)=="table"and match.cars[index]
                        and type(prints[match.tick])=="table"then
                        local changed=seen[candidate]~=nil and seen[candidate]~=match.tick
                        seen[candidate]=match.tick
                        local phase=prints[match.tick][1]
                        local score=(phase=="play"and 10000 or 0)+(changed and 100000 or 0)+(candidate==livePredictor and 100 or 0)
                        if not bestScore or score>bestScore then best,bestScore=candidate,score end
                    end
                end
            end
            if best then
                local good=pcall(function()bindInstance(best);refreshLive(best,true)end)
                if not good then P=nil end
            end
        end
        refreshGame=function()
            if livePredictor then
                local good=pcall(refreshLive,livePredictor)
                if not good then P=nil end
            end
            if not P or not livePredictor or os.clock()-liveAdvancedAt>2 then reacquire()end
        end
        install(input,"read",function(original)
            return function(controls,camera,allowed,...)
                if alive then
                    local nextBlocked=allowed~=true
                    if nextBlocked~=blocked then reset()end
                    blocked=nextBlocked
                end
                local result=table.pack(original(controls,camera,allowed,...))
                if alive and controls and allowed==true then
                    -- Also support clients that cached their step function
                    -- before this script was loaded. Keep input's return values.
                    if refreshGame then pcall(refreshGame)end
                    local selected=selectControls(controls)
                    if selected~=controls then for key,value in selected do controls[key]=value end end
                end
                return table.unpack(result,1,result.n)
            end
        end)
        install(prediction,"step",wrapStep)
        if type(prediction._remember)=="function"then install(prediction,"_remember",wrapRemember)end
        if type(prediction.reset)=="function"then install(prediction,"reset",function(original)
            return function(self,...)
                if alive then reset();P=nil;sourceMatch=nil;identity=nil end
                return original(self,...)
            end
        end)end
        Input,Prediction=input,prediction
        matchWaiting="Waiting for Turbo Soccer simulation"
        reacquire()
        status(enabled and "ON · Waiting for car"or"OFF · Ready · Turbo Soccer")
    end

    local function attach(input,prediction)
        Input,Prediction=input,prediction
        install(prediction,"Step",function(original)
            return function(self,...)
                if alive then
                    P=self
                    local tick=self.tick or 0
                    if self~=identity or tick~=lastTick then lastProgress=os.clock()end
                    lastTick=tick
                end
                return original(self,...)
            end
        end)
        if type(prediction.Clear)=="function"then install(prediction,"Clear",function(original)
            return function(self,...)
                if alive and self==P then reset();P=nil;identity=nil end
                return original(self,...)
            end
        end)end
        if type(input.Gate)=="function"then install(input,"Gate",function(original)
            return function(value,...)
                if alive then
                    local nextBlocked=value==true
                    if nextBlocked~=blocked then reset()end
                    blocked=nextBlocked
                end
                return original(value,...)
            end
        end)end
        install(input,"Read",function(original)
            return function(...)
                local controls=original(...)
                if not alive or not enabled or not ready or blocked or not P or not P.localCarId then return controls end
                local now=os.clock()
                local own=P:LocalCar()
                if not own or own~=carIdentity or P~=identity or P.arena~=arenaIdentity or own.state and own.state.isDemoed then return controls end
                local selected=action
                if not selected or not fresh() then return controls end
                local result=table.clone(controls)
                result.throttle,result.steer,result.pitch,result.yaw,result.roll=selected[1],selected[2],selected[3],selected[4],selected[5]
                -- Keep each policy action's jump duration; never add alternating jump pulses.
                result.jump,result.boost,result.handbrake=selected[6]>0,selected[7]>0,selected[8]>0
                for i=1,8 do previous[i]=selected[i]end
                return result
            end
        end)
        if type(getgc)=="function"then
            pcall(function()
                for _,item in getgc(true)do
                    if type(item)=="table" and rawget(item,"shadow") and rawget(item,"carsById") and rawget(item,"arena")then
                        local mt=getmetatable(item)
                        if mt==prediction or (type(mt)=="table" and mt.__index==prediction)then P=item;lastTick=item.tick;lastProgress=os.clock();break end
                    end
                end
            end)
        end
        status(enabled and "ON · Waiting for car" or "OFF · Ready · Blox League")
    end
    local acquisitionAt,acquiring=0,false
    local function acquire()
        if Input or acquiring or os.clock()<acquisitionAt then return end
        acquisitionAt=os.clock()+2;acquiring=true
        task.spawn(function()
            local good,why=pcall(function()
                if game.PlaceId==101880234193261 then
                    local scripts=LP:FindFirstChild("PlayerScripts")
                    local function modules(holder,clientOverride)
                        local shared=holder and holder:FindFirstChild("Shared")
                        local client=clientOverride or(holder and holder:FindFirstChild("Client"))
                        local net=shared and shared:FindFirstChild("Net")
                        local sim=shared and shared:FindFirstChild("Sim")
                        local im=client and client:FindFirstChild("Input")
                        local pm=net and net:FindFirstChild("Prediction")
                        local cm=sim and sim:FindFirstChild("Const")
                        if im and pm and cm then return im,pm,cm end
                    end
                    local im,pm,cm=modules(scripts)
                    if not im and scripts then
                        for _,holder in scripts:GetDescendants()do
                            im,pm,cm=modules(holder)
                            if im then break end
                        end
                    end
                    if not im and not(scripts and scripts:FindFirstChild("PrivateLiveHost"))then
                        im,pm,cm=modules(RS,RS:FindFirstChild("Client")or(scripts and scripts:FindFirstChild("Client")))
                    end
                    if im then
                        local input,prediction,const=require(im),require(pm),require(cm)
                        if alive and not Input then attachTurbo(input,prediction,const)end
                    end
                    return
                end
                local shared=RS:FindFirstChild("Shared")
                local playerScripts=LP:FindFirstChild("PlayerScripts")
                local client=playerScripts and playerScripts:FindFirstChild("Client")
                local net=shared and shared:FindFirstChild("Net")
                local inputModule=client and client:FindFirstChild("Input")
                local predictionModule=net and net:FindFirstChild("Prediction")
                if not(inputModule and predictionModule)then return end
                local input=require(inputModule);local prediction=require(predictionModule)
                if alive and not Input then attach(input,prediction)end
            end)
            acquiring=false
            if not good then matchWaiting="Interface unavailable · "..tostring(why):sub(1,75);status(matchWaiting);warnOnce(why)end
        end)
    end
    local padArena,padSource,pads
    local function snapshot()
        if refreshGame then refreshGame() end
        if not P or not P.tick or not P.localCarId then return nil,matchWaiting end
        local arena=P.arena
        local car=P:LocalCar()
        if not arena or not car then return nil,"Waiting for your car"end
        if blocked then return nil,"Game controls paused"end
        if arena:IsBallScored()then return nil,"Goal · Waiting for kickoff"end
        local st=car:GetState()
        if st.isDemoed then return nil,"Respawning"end
        if padArena~=arena or padSource~=arena.boostPads then
            pads=Observation.mapPads(arena.boostPads);padArena,padSource=arena,arena.boostPads
        end
        local opponent
        for _,other in arena.cars do
            if other~=car and other.team~=car.team and (not opponent or other.id<opponent.id) then opponent=other end
        end
        local ball=arena.ball:GetState()
        local isCenter=math.abs(ball.pos.x)<1 and math.abs(ball.pos.y)<1 and vector.magnitude(ball.vel)<1 and st.isOnGround and vector.magnitude(st.vel)<10 and vector.magnitude(st.pos-ball.pos)>1000
        local changed=P~=identity or arena~=arenaIdentity or car~=carIdentity or opponent~=opponentIdentity or(P.tick<(nextTick-16))
        if changed or(isCenter and not centered)then reset();Observation.reset()end
        identity,arenaIdentity,carIdentity,opponentIdentity=P,arena,car,opponent
        centered=isCenter
        return {tick=P.tick,ball=ball,own=st,opponent=opponent and opponent:GetState(),team=car.team}
    end
    local averageFrame=1/60
    local function publish(frame)
        if not pending then return end
        local result=pending;pending=nil
        if result.generation==generation then
            local flags=Observation.flags(frame.own)
            local best,chosen=Policy.select(result.logits,flags)
            action=chosen;lastPublished=os.clock();decisions+=1
            computeMs=result.compute*1000;latencyMs=(os.clock()-result.started)*1000
            status(string.format("ON - Playing - %.0f FPS - %.0f ms delay (%.0f ms CPU)",1/math.max(averageFrame,.001),latencyMs,computeMs))
        end
    end
    connect(RunService.Heartbeat,function(dt)
        if not alive then return end
        averageFrame=averageFrame*.9+math.min(dt,.1)*.1
        acquire()
        if not enabled then return end
        local worked,why=pcall(function()
            local frame,waiting=snapshot()
            if not frame then
                if job or action or pending then reset()end
                centered=false
                status("ON · "..waiting)
                return
            end
            Observation.track(frame.own,frame.opponent,frame.tick)
            publish(frame)
            if not job and frame.tick>=nextTick then
                local obs=Observation.build(frame.ball,frame.own,frame.opponent,pads,previous,frame.team)
                local requestedGeneration,requestedTick= generation,frame.tick
                local began=os.clock()
                nextTick=frame.tick+8
                job=coroutine.create(function()
                    local sliceStart=os.clock();local compute=0
                    local function checkpoint()
                        if not alive or not enabled or generation~=requestedGeneration then error("cancelled",0)end
                        local duration=os.clock()-sliceStart
                        if duration>=Controller.budget(averageFrame)then
                            compute+=duration;coroutine.yield();sliceStart=os.clock()
                        end
                    end
                    local logits=network:forward(obs,checkpoint)
                    compute+=os.clock()-sliceStart
                    return {generation=requestedGeneration,tick=requestedTick,started=began,logits=table.clone(logits),compute=compute}
                end)
            end
            if job then
                local current=job
                local success,result=coroutine.resume(current)
                if not success then job=nil;error(result,0)end
                if coroutine.status(current)=="dead"then
                    job=nil;pending=result;publish(frame)
                        end
            end
        end)
        if not worked then
            -- Drop the last action too: holding it while the data is broken
            -- would keep the car driving on stale inputs indefinitely.
            reset();status("ON · Data error · "..tostring(why):sub(1,60));warnOnce(why)
        end
    end)
    acquire()
end,function(problem)return tostring(problem)end)
if ok then break end
if alive then
    ready=false;reset()
    for i=#connections,connectionStart+1,-1 do connections[i]:Disconnect();connections[i]=nil end
    for i=#hooked,1,-1 do
        local h=hooked[i]
        if h.object[h.key]==h.wrapper then h.object[h.key]=h.restore end
        hooked[i]=nil
    end
    P,Input,Prediction,refreshGame=nil,nil,nil,nil
    status((enabled and "ON" or "OFF").." - Retrying setup - "..tostring(err):sub(1,75))
    warn("[Wolvot Free] "..tostring(err))
    task.wait(2)
end
end
end)
