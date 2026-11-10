-- RF Aircraft Presets 0.4.4. Stock Rotorflight 118e912 / MSP 12.9.
-- One request in flight. Configuration writes are never retried automatically.
return function(transport)
    local state={phase="idle",detail="Select aircraft",index=0,total=0}
    local pending,model,plans,uid,original,currentPid,currentRate
    local lockAttempted,saveSent=false,false
    local reconnectAt,reconnectDeadline
    local operation,captureFn,expectedIdentity,fastApply,fastCapture,verifyApply
    local portableAllowed={[10]=true,[12]=true,[14]=true,[32]=true,[34]=true,[42]=true,[50]=true,[64]=true,[66]=true,[73]=true,[75]=true,[92]=true,[94]=true,[111]=true,[112]=true,[120]=true,[131]=true,[142]=true,[146]=true,[148]=true,[154]=true,[156]=true,[16384]=true,[170]=true,[172]=true}
    local portablePreserve={[32]={2,3},[73]={1,2,3,4,5,6,7,8,9,10,11,12},[92]={1},[131]={9,10,11,12,13}}
    local pairsAllowed={[146]=147,[120]=212,[170]=171,[42]=43,[172]=173,[131]=222,
        [123]=216,[142]=143,[112]=202,[94]=95,[148]=149,[111]=204,[10]=11,
        [92]=93,[154]=155,[96]=97,[38]=39,[126]=220,[240]=239,[44]=45,[64]=65,
        [66]=67,[75]=76,[50]=51,[32]=33,[16384]=16385,[80]=81,[14]=15,[12]=13,
        [34]=35,[156]=53,[54]=55,[73]=74,[36]=37}
    local reads={[1]=true,[2]=true,[4]=true,[5]=true,[101]=true,[160]=true,[238]=true,[108]=true,[102]=true}
    local writes={[99]=true,[210]=true,[250]=true,[68]=true}
    for r,w in pairs(pairsAllowed) do reads[r]=true;writes[w]=true end
    local function copy(b)
        local c={} for i=1,#b do c[i]=b[i] end return c
    end
    local function equal(a,b)
        if #a~=#b then return false end
        for i=1,#a do if a[i]~=b[i] then return false end end
        return true
    end
    local function textBytes(b,at,n)
        local c={} for i=at,at+n-1 do assert(b[i],"Short text reply");c[#c+1]=string.char(b[i]) end
        return table.concat(c)
    end
    local function fail(reason)
        pending=nil;state.phase="error";state.detail=tostring(reason)
        state.recovery=saveSent and "Save unverified. Power-cycle FC and apply again."
            or (lockAttempted and "Power-cycle FC before retrying or flying." or "No settings saved. Check connection and retry.")
        transport.clear()
    end
    local function request(cmd,payload,callback,onError,timeout)
        assert(not pending,"Overlapping request")
        assert(reads[cmd] or writes[cmd],"Blocked MSP command")
        if operation=="capture" then
            assert(reads[cmd] or cmd==99 or cmd==210,"Capture cannot write settings or EEPROM")
        elseif operation=="identify" then assert(reads[cmd],"Identification is read-only") end
        assert(not reads[cmd] or #payload==0 or (#payload==1 and ((cmd==154 and payload[1]>=0 and payload[1]<3) or (cmd==156 and payload[1]>=0 and payload[1]<42))),"Unexpected read payload")
        transport.clear()
        pending={cmd=cmd,payload=payload,callback=callback,onError=onError,timeout=timeout or 5}
    end
    local function status(b)
        assert(#b==30,"Unsupported status format")
        assert(b[25]==6 and b[27]==6,"Expected six PID and rate profiles")
        assert(((operation=='identify' or (model and model.transfer)) or (b[28]>=1 and b[28]<=4 and b[29]==4)),"This WIP supports exactly four PWM servos; extra outputs are not backed up")
        local flags=b[18]+b[19]*256+b[20]*65536+b[21]*16777216
        return {armed=b[7]%2==1,locked=math.floor(flags/65536)%2==1,
            armSwitch=math.floor(flags/67108864)%2==1,pid=b[24],rate=b[26],
            acc=b[5]%2==1,calibrating=math.floor(flags/4096)%2==1,uncalibrated=math.floor(flags/8388608)%2==1}
    end
    local function guard(callback,requireLock)
        request(160,{},function(b)
            assert(equal(b,uid),"Controller changed or restarted; apply again")
            request(101,{},function(reply)
                local s=status(reply)
                assert(not s.armed,"Disarm aircraft before continuing")
                assert(not s.armSwitch,"Set ARM switch to OFF")
                if requireLock~=false then assert(s.locked,"Arming lock lost; apply again") end
                assert(s.pid==currentPid and s.rate==currentRate,"Profile switch moved; keep switches still")
                callback(s)
            end)
        end)
    end
    local function selectProfiles(pid,rate,callback)
        if pid~=nil and pid~=currentPid then
            guard(function()
                request(210,{pid},function()
                    currentPid=pid
                    guard(function() selectProfiles(nil,rate,callback) end)
                end)
            end)
        elseif rate~=nil and rate~=currentRate then
            guard(function()
                request(210,{128+rate},function()
                    currentRate=rate
                    guard(callback)
                end)
            end)
        else guard(callback) end
    end
    local function extract(g,b)
        if g.modeIndex~=nil then assert(#b==6,"Invalid mode record")
        elseif g.len>0 then assert(#b==g.len,"Unsupported reply length: "..g.label) end
        if g.requireFirst then assert(b[1]==g.requireFirst,"Feature unavailable: "..g.label) end
        if g.serial then
            assert(#b>0 and #b<=144 and #b%9==0,"Unsupported serial port layout")
            local seen={}
            for i=1,#b,9 do assert(not seen[b[i]],"Duplicate serial port");seen[b[i]]=true end
        end
        if g.min then
            assert(#b>=g.min and b[1]>=4 and b[1]<=8 and #b==1+b[1]*16,"Unsupported servo reply")
        end
        if g.max then assert(#b<=g.max,"Unsupported name length") end
        local out={}
        if g.at then
            for i=g.at,g.at+g.size-1 do assert(b[i],"Short reply: "..g.label);out[#out+1]=b[i] end
        else out=copy(b) end
        return out
    end
    local function readGroup(g,callback)
        request(g.read,g.readPayload or {},function(b)
            if g.modeIndex==nil then callback(b);return end
            assert(#b==80,"Unsupported mode table")
            local at=1+g.modeIndex*4
            local values={b[at],b[at+1],b[at+2],b[at+3]}
            request(238,{},function(extra)
                assert(#extra==61 and extra[1]==20,"Unsupported mode logic table")
                local index=2+g.modeIndex*3
                assert(extra[index]==values[1],"Mode table changed while reading")
                values[5]=extra[index+1];values[6]=extra[index+2];callback(values)
            end)
        end)
    end
    local function makePlan(g,b)
        local before=extract(g,b)
        local wanted=g.bytes and copy(g.bytes) or copy(before)
        if g.patches then
            for _,patch in ipairs(g.patches) do
                for i=1,#patch[2] do
                    assert(wanted[patch[1]+i-1]~=nil,"Invalid patch offset")
                    wanted[patch[1]+i-1]=patch[2][i]
                end
            end
        end
        if g.bits then
            for _,p in ipairs(g.bits) do
                local at=p[1]+math.floor(p[2]/8);local mask=2^(p[2]%8)
                wanted[at]=wanted[at]-(math.floor(wanted[at]/mask)%2)*mask+p[3]*mask
            end
        end
        if g.portPatch then
            local found=false
            for at=1,#wanted,9 do
                if wanted[at]==g.portPatch[1] then
                    for j=1,9 do wanted[at+j-1]=g.portPatch[j] end
                    found=true
                end
            end
            assert(found,"Source serial port is unavailable")
        end
        -- Keep the active ELRS transport usable across the save/reboot.
        if g.read==44 then
            assert(wanted[1]==9 and wanted[1]==before[1] and wanted[2]==before[2] and wanted[3]==before[3] and wanted[14]==before[14],"ELRS link wiring differs from saved settings")
        elseif g.serial then
            assert(#wanted==#before,"Serial port layout changed")
            for at=1,#before,9 do
                assert(wanted[at]==before[at],"Serial port order changed")
                assert(math.floor(wanted[at+1]/64)%2==math.floor(before[at+1]/64)%2,"ELRS receiver port differs from saved settings")
            end
        elseif g.read==36 then
            assert(math.floor(wanted[1]/8)%2==1 and math.floor(before[1]/8)%2==1,"ELRS serial receiver feature required")
        end
        -- Motor count is read-only; a radio snapshot must not transplant it.
        if g.remove then wanted[g.remove]=before[g.remove] end
        if model.transfer and not model.sameModel and portablePreserve[g.read] then
            for _,at in ipairs(portablePreserve[g.read]) do
                assert(before[at]~=nil and wanted[at]~=nil,"Incompatible mixed settings block")
                wanted[at]=before[at]
            end
        end
        local payload=copy(g.prefix or {})
        for i=1,#wanted do if i~=g.remove then payload[#payload+1]=wanted[i] end end
        return {before=before,wanted=wanted,payload=payload}
    end
    local processJobs,beginReconnect,save,finish,prepareFast
    local function nextJob()
        state.index=state.index+1;processJobs()
    end
    finish=function()
        selectProfiles(original.pid,original.rate,function()
            guard(function()
                request(99,{0},function()
                    guard(function(s)
                        assert(not s.locked,"Arming lock release failed; restart FC")
                        state.recovery=nil
                        if operation=="capture" then
                            local snapshot={groups={},uid=copy(uid),name=model.name,boardName=state.boardName,levelStatus="Raw ACC offsets are stored only in FC, not in this SD file."}
                            for i=1,#plans do snapshot.groups[i]=plans[i].before end
                            snapshot.verified=not fastCapture
                            state.phase="captured";state.detail=fastCapture and "Current settings read once; no second FC comparison" or "Current settings read and checked"
                            captureFn(snapshot)
                        else state.phase="done";state.detail=verifyApply and "Saved and verified after restart" or "Save acknowledged. Settings not read back." end
                    end,false)
                end)
            end)
        end)
    end
    beginReconnect=function()
        pending=nil;transport.clear()
        state.phase="restarting";state.detail="Waiting for controller restart"
        reconnectAt=transport.now()+2;reconnectDeadline=transport.now()+60
    end
    save=function()
        selectProfiles(original.pid,original.rate,function()
            guard(function(s)
                assert(not s.armSwitch,"Set ARM switch to OFF before restart")
                state.phase="saving";state.detail="Saving controller settings"
                saveSent=true
                request(250,{},function()
                    guard(function(s2)
                        assert(not s2.armSwitch,"Set ARM switch to OFF before restart")
                        state.detail="Restarting controller"
                        request(68,{0},beginReconnect,function(reason)
                            if reason=="timeout" then beginReconnect() else fail("Restart rejected") end
                        end,3)
                    end)
                end,nil,12)
            end)
        end)
    end
    -- Fast apply is a single pass. Only partial/board-dependent values need reads.
    -- ACKs confirm command acceptance, not the value later stored in EEPROM.
    local function directPayload(g)
        if not g.bytes or g.patches or g.bits or g.portPatch or g.remove or g.serial or g.read==44 or g.read==36 then return nil end
        local n=g.size or g.len
        if g.max then assert(#g.bytes>0 and #g.bytes<=g.max,"Invalid saved name")
        else assert(n>0 and #g.bytes==n,"Invalid saved value length: "..g.label) end
        local p=copy(g.prefix or {})
        for _,v in ipairs(g.bytes) do
            assert(type(v)=="number" and v>=0 and v<=255 and v==math.floor(v),"Invalid saved byte")
            p[#p+1]=v
        end
        return p
    end
    prepareFast=function()
        state.phase="preparing";state.index=0;state.detail="Checking receiver link and board capabilities"
        local checklist,seen={},{}
        for _,g in ipairs(model.jobs) do
            directPayload(g) -- validate complete payloads locally before the first write
            if (g.read==44 or g.read==36 or g.serial or g.min or g.requireFirst or g.remove) and not seen[g.read] then
                seen[g.read]=true;checklist[#checklist+1]=g
            end
        end
        local at=1
        local function nextCheck()
            local g=checklist[at]
            if not g then state.phase="transferring";state.index=1;processJobs();return end
            guard(function()
                readGroup(g,function(b) makePlan(g,b);at=at+1;nextCheck() end)
            end)
        end
        nextCheck()
    end
    local function processFast()
        if state.index>#model.jobs then save();return end
        local g=model.jobs[state.index];state.detail=g.label
        selectProfiles(g.pid~=nil and g.pid or original.pid,g.rate~=nil and g.rate or original.rate,function()
            local payload=directPayload(g)
            if payload then request(g.write,payload,nextJob);return end
            if not (g.bytes or g.patches or g.bits or g.portPatch) then nextJob();return end
            readGroup(g,function(b)
                local plan=makePlan(g,b)
                if equal(plan.before,plan.wanted) then nextJob();return end
                guard(function() request(g.write,plan.payload,nextJob) end)
            end)
        end)
    end

    processJobs=function()
        if fastApply then processFast();return end
        if state.index>#model.jobs then
            if state.phase=="reading" then
                if operation=="capture" and fastCapture then finish();return end
                state.phase=operation=="capture" and "checking" or "applying"
                state.index=1;processJobs()
            elseif state.phase=="applying" then save()
            elseif state.phase=="verifying" or state.phase=="checking" then finish() end
            return
        end
        local g=model.jobs[state.index]
        state.detail=g.label
        selectProfiles(g.pid~=nil and g.pid or original.pid,g.rate~=nil and g.rate or original.rate,function()
            if operation=='apply' and state.phase=='applying' and not verifyApply then
                local plan=plans[state.index]
                if equal(plan.before,plan.wanted) then nextJob();return end
                guard(function()request(g.write,plan.payload,nextJob)end)
                return
            end
            readGroup(g,function(b)
                local got=extract(g,b)
                if state.phase=="reading" then
                    if operation=="capture" then plans[state.index]={before=got}
                    else plans[state.index]=makePlan(g,b) end
                    nextJob()
                elseif state.phase=="applying" then
                    local plan=plans[state.index]
                    if equal(got,plan.wanted) then nextJob();return end
                    assert(equal(got,plan.before),"Settings changed during transfer: "..g.label)
                    guard(function()
                        request(g.write,plan.payload,function()
                            guard(function()
                                readGroup(g,function(reply)
                                    assert(equal(extract(g,reply),plan.wanted),"Write verification failed: "..g.label)
                                    nextJob()
                                end)
                            end)
                        end)
                    end)
                elseif state.phase=="verifying" or state.phase=="checking" then
                    local expected=operation=="capture" and plans[state.index].before or plans[state.index].wanted
                    assert(equal(got,expected),"Settings changed during verification: "..g.label)
                    nextJob()
                end
            end)
        end)
    end
    local function boardInfo(b)
        assert(#b>=12,"Short controller board reply")
        local at=9
        local function str()
            local n=assert(b[at],"Short board reply");at=at+1
            local s=textBytes(b,at,n);at=at+n;return s
        end
        local target,board,design,maker=str(),str(),str(),str()
        assert(#target>0 and #board>0,"Missing board identity")
        state.boardName=board
        state.board=board.." / "..design;state.target=target;state.maker=maker
        state.boardKey=table.concat({target,board,design,maker},'|')
        if model and model.sourceBoardName and (model.sameModel or not model.transfer) then
            assert(board==model.sourceBoardName,"Target board_name differs from backup")
        end
        -- Board identity is recorded on capture; no manufacturer-specific gate.
    end
    local function start(chosen,kind,identity,callback,level,fast)
        assert(not level,"Use dedicated ACC calibration module")
        assert(state.phase=="idle","Close and reopen tool to select again")
        operation=kind or "apply";expectedIdentity=identity;captureFn=callback
        verifyApply=fast~=true;state.verifyApply=verifyApply
        fastApply=operation=="apply" and fast==true and not (chosen and chosen.transfer);state.fastApply=fastApply
        fastCapture=operation=="capture" and fast==true;state.fastCapture=fastCapture
        assert(operation=="apply" or operation=="capture" or operation=="identify","Invalid operation")
        model=chosen;plans={};state.total=model and #model.jobs or 0;state.name=model and model.name or nil
        state.levelOnly=false
        if model then
            assert(#model.jobs>0,"No settings selected")
            if operation=="apply" then
                local hasName=false
                for _,g in ipairs(model.jobs) do if g.read==10 then hasName=true end end
                if not hasName then state.name=nil end
            end
            for _,g in ipairs(model.jobs) do
             assert(pairsAllowed[g.read]==g.write,"Invalid preset operation")
             if model.transfer and not model.sameModel then
              assert(portableAllowed[g.read],"Nonportable setting blocked")
             end
            end
            if model.transfer then assert(operation=='apply' and model.targetUID,"Transfer requires confirmed target") end
        end
        state.phase="connecting";state.detail="Checking controller"
        request(1,{},function(b)
            assert(#b==3 and b[2]==12 and b[3]==9,"This preset needs MSP API 12.9")
            request(2,{},function(v)
                assert(equal(v,{82,84,70,76}),"Rotorflight controller required")
                request(5,{},function(build)
                    assert(#build>=26 and textBytes(build,20,7)=="118e912","Firmware build differs from source diffs")
                    request(4,{},function(board)
                        boardInfo(board)
                        request(160,{},function(id)
                            assert(#id==12,"Invalid controller identity")
                            local nonzero=false for i=1,12 do if id[i]~=0 then nonzero=true end end
                            assert(nonzero,"Empty controller identity");uid=copy(id);state.uid=copy(id)
                            if model and model.transfer then
                             assert(equal(uid,model.targetUID),"Target changed since confirmation")
                            elseif model and model.savedUID then assert(equal(uid,model.savedUID),"Saved settings belong to a different FC") end
                            request(101,{},function(reply)
                                local s=status(reply)
                                assert(not s.armed,"Disarm aircraft before continuing")
                                assert(not s.armSwitch,"Set ARM switch to OFF")
                                original={pid=s.pid,rate=s.rate};currentPid=s.pid;currentRate=s.rate
                                local function lockAndRead()
                                    if state.name==nil then
                                        request(10,{},function(nameBytes)
                                            assert(#nameBytes>0 and #nameBytes<=32,"Invalid current FC name")
                                            state.name=textBytes(nameBytes,1,#nameBytes);lockAndRead()
                                        end)
                                        return
                                    end
                                    lockAttempted=true
                                    request(99,{1},function()
                                        guard(function()
                                            if fastApply then prepareFast() else state.phase="reading";state.index=1;processJobs() end
                                        end)
                                    end)
                                end
                                if operation=="capture" or operation=="identify" then
                                    assert(not s.locked,"Restart FC before saving current settings")
                                    request(10,{},function(nameBytes)
                                        assert(#nameBytes>0 and #nameBytes<=32,"Invalid aircraft name")
                                        local name=textBytes(nameBytes,1,#nameBytes)
                                        guard(function()
                                            if operation=="identify" then
                                                state.phase="identified";state.name=name;state.detail="Aircraft identified"
                                                callback({name=name,uid=copy(uid),board=state.board,target=state.target,maker=state.maker,boardKey=state.boardKey,boardName=state.boardName})
                                            else
                                                assert(expectedIdentity and equal(uid,expectedIdentity.uid),"Controller changed since confirmation")
                                                assert(name==model.name and name==expectedIdentity.name,"Aircraft name changed; confirm again")
                                                lockAndRead()
                                            end
                                        end,false)
                                    end)
                                else lockAndRead() end
                            end)
                        end)
                    end)
                end)
            end)
        end)
    end
    local function reconnect()
        if transport.now()>reconnectDeadline then fail("Controller restart not verified");return end
        reconnectAt=transport.now()+1
        request(160,{},function(b)
            assert(equal(b,uid),"A different controller connected after restart")
            request(101,{},function(reply)
                local s=status(reply)
                assert(not s.armed,"Disarm aircraft before verification")
                if s.locked then return end -- old RAM is still running; no persistence proof
                assert(s.pid==original.pid and s.rate==original.rate,"Profile switch moved during restart")
                currentPid=s.pid;currentRate=s.rate
                request(99,{1},function()
                    guard(function()
                        if fastApply or not verifyApply then finish() else state.phase="verifying";state.index=1;processJobs() end
                    end)
                end)
            end,function() end,1)
        end,function() end,1)
    end
    local function tick()
        if not pending then
            if state.phase=="restarting" and transport.now()>=reconnectAt then reconnect()
            end
            return
        end
        local p=pending
        if not p.sent then
            transport.send(p.cmd,p.payload);p.sent=transport.now()
        end
        transport.tx()
        local cmd,b,err=transport.poll()
        if cmd==p.cmd then
            pending=nil
            if err then
                if p.onError then p.onError("rejected") else fail("Controller rejected MSP "..cmd) end
            else
                assert(type(b)=="table","Invalid reply")
                for i=1,#b do assert(type(b[i])=="number" and b[i]>=0 and b[i]<=255,"Invalid reply byte") end
                if writes[cmd] then
                    assert(#b==(cmd==68 and 1 or 0),"Unexpected acknowledgement: MSP "..cmd)
                    if cmd==68 then assert(b[1]==0,"Unexpected restart mode") end
                end
                p.callback(b)
            end
        elseif transport.now()-p.sent>=p.timeout then
            pending=nil
            if p.onError then p.onError("timeout") else fail("No response: MSP "..p.cmd) end
        end
    end
    return {state=state,start=start,tick=tick,fail=fail,
        identify=function(callback) start(nil,"identify",nil,callback) end,
        capture=function(chosen,identity,callback,level,fast) start(chosen,"capture",identity,callback,level,fast) end,
        -- Native calibration is handled by acc.lua; legacy trim procedure is inaccessible.
        cancel=function() fail("Stopped by user") end}
end

