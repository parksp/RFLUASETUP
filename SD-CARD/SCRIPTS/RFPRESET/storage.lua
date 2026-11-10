-- Plain data, never executable Lua. Two alternating files preserve the last good copy.
-- Work is split across run() calls to stay within radio execution limits.
return function()
    local ROOT="/RFMODELS/"
    local worker,handle
    local state={phase="idle",detail=""}
    local function close()
        if handle then pcall(io.close,handle);handle=nil end
    end
    local function cancel() worker=nil;close();state.phase="idle" end
    local function id(model)
        local name=string.gsub(model.file,"%.diff%.txt$","")
        assert(string.match(name,"^[A-Za-z0-9_]+$"),"Invalid aircraft file identifier")
        return name
    end
    local function paths(model)
        local base=ROOT..id(model)
        return base.."-a.rfp",base.."-b.rfp"
    end
    local function folder()
        handle=assert(io.open(ROOT.."README.txt","r"),"Copy the RFMODELS folder to the SD card")
        local s=io.read(handle,64);close()
        assert(type(s)=="string" and string.sub(s,1,35)=="RF Aircraft Presets data directory\n","Cannot read RFMODELS folder marker")
    end
    local function hex(bytes)
        local out={}
        for i=1,#bytes do
            local b=bytes[i]
            assert(type(b)=="number" and b==math.floor(b) and b>=0 and b<=255,"Invalid saved byte")
            out[i]=string.format("%02X",b)
        end
        return table.concat(out)
    end
    local function unhex(s)
        assert(#s%2==0 and string.match(s,"^[0-9A-F]*$"),"Invalid hexadecimal data")
        local out={} for i=1,#s,2 do out[#out+1]=tonumber(string.sub(s,i,i+1),16) end
        return out
    end
    local function digest(sum) return string.format("%04X%04X",sum.b,sum.a) end
    local function update(sum,s)
        for i=1,#s do
            sum.a=(sum.a+string.byte(s,i))%65521
            sum.b=(sum.b+sum.a)%65521
        end
    end
    local function bytesEqual(a,b)
        if #a~=#b then return false end
        for i=1,#a do if a[i]~=b[i] then return false end end
        return true
    end
    local function checkGroup(model,index,bytes)
        local g=assert(model.jobs[index],"Unexpected saved group")
        local size=g.size or (g.len>0 and g.len or #bytes)
        assert(#bytes==size,"Saved data length differs: "..g.label)
        if g.read==10 then
            local s={} for i=1,#bytes do s[i]=string.char(bytes[i]) end
            assert(#bytes>0 and #bytes<=32,"Invalid saved FC name")
            for _,b in ipairs(bytes) do assert(b>=32 and b<=126,"Invalid saved FC name byte") end
        end
        if g.serial then assert(#bytes>0 and #bytes<=144 and #bytes%9==0,"Invalid saved serial layout") end
        if g.read==131 then assert(bytes[8]==bytes[14],"Inconsistent motor pole data") end
    end
    local function reader(path,model,complete)
        local r={opened=false,buffer="",eof=false,total=0,line=0,sum={a=1,b=0},record={groups={},path=path}}
        local function done(result) close();worker=nil;r.completed=true;complete(result) end
        local function parse(line)
            r.line=r.line+1
            local n=r.line
            if r.record.version==4 and n>=9 then
                if n==9 then
                    local board=string.match(line,"^BOARD ([A-Za-z0-9_%.%-]+)$")
                    assert(board and #board<=64,"Invalid saved board name")
                    r.record.boardName=board;update(r.sum,line.."\n");return
                end
                n=n-1
            end
            assert(#line<=512,"Saved line too long")
            if n==1 then
                assert(line=="RFPR 1" or ((model.schema==2 or model.schema==3 or model.schema==4) and line=="RFPR 2") or ((model.schema==3 or model.schema==4) and line=="RFPR 3") or (model.schema==4 and line=="RFPR 4"),"Unsupported saved format")
                r.record.version=tonumber(string.sub(line,6))
            elseif n==2 then assert(line=="MODEL "..id(model),"Saved model identifier differs")
            elseif n==3 then assert(line=="BASE "..model.sha256,"Saved preset belongs to different source files")
            elseif n==4 then assert(line=="BUILD 118e912","Saved firmware differs")
            elseif n==5 then
                local gen=tonumber(string.match(line,"^GEN (%d+)$"))
                assert(gen and gen>=1 and gen<=1000000000,"Invalid saved revision")
                r.record.generation=gen
            elseif n==6 then
                local time=string.match(line,"^TIME ([0-9T:-]+)$")
                assert(time and #time==19,"Invalid saved date");r.record.time=time
            elseif n==7 then
                local value=string.match(line,"^UID ([0-9A-F]+)$")
                assert(value and #value==24,"Invalid source controller identity");r.record.uid=unhex(value)
            elseif n==8 then
                local count=tonumber(string.match(line,"^COUNT (%d+)$"))
                assert((count==#model.jobs and ((model.schema~=3 and model.schema~=4) or r.record.version>=3)) or ((model.schema==3 or model.schema==4) and r.record.version==2 and count==model.previousCount) or (r.record.version==1 and count==model.legacyCount),"Saved group count differs")
                r.record.count=count;r.record.legacy=count~=#model.jobs
            elseif n<=8+r.record.count then
                local index=n-8
                local prefix="DATA "..index.." "
                assert(string.sub(line,1,#prefix)==prefix,"Saved group order differs")
                local bytes=unhex(string.sub(line,#prefix+1));checkGroup(model,index,bytes)
                r.record.groups[index]=bytes
            elseif n==9+r.record.count then
                assert(line=="END "..digest(r.sum),"Saved checksum failed")
                r.record.checksum=digest(r.sum);r.finished=true;return
            else error("Unexpected data after completion marker") end
            update(r.sum,line.."\n")
        end
        local function step()
            if not r.opened then
                handle=io.open(path,"r");r.opened=true
                if not handle then done({missing=true,path=path}) end
                return
            end
            local newline=string.find(r.buffer,"\n",1,true)
            if newline then
                local line=string.sub(r.buffer,1,newline-1)
                r.buffer=string.sub(r.buffer,newline+1);parse(line);return
            end
            if r.eof then
                assert(#r.buffer==0 and r.finished,"Incomplete saved file")
                done(r.record);return
            end
            local chunk=io.read(handle,256)
            assert(type(chunk)=="string","Could not read saved file")
            r.total=r.total+#chunk;assert(r.total<=32768,"Saved file too large")
            if #chunk==0 then r.eof=true else r.buffer=r.buffer..chunk end
        end
        worker=function()
            -- Bounded work per frame: keep touch/RTN responsive, retain every validation.
            local ok,reason=pcall(function()
                for slice=1,4 do
                    step()
                    -- done() may have started the next file; never run this reader again.
                    if r.completed then break end
                end
            end)
            if not ok then
                if r.completed then error(reason,0) end
                done({invalid=true,path=path,reason=tostring(reason)})
            end
        end
    end
    local function best(a,b)
        local av=a.generation and a or nil
        local bv=b.generation and b or nil
        if av and bv then
            if av.generation==bv.generation then
                assert(av.checksum==bv.checksum,"Saved copies conflict; save current settings again")
                return av
            end
            return av.generation>bv.generation and av or bv
        end
        return av or bv
    end
    local function scan(model,complete)
        folder()
        local a,b=paths(model)
        reader(a,model,function(first)
            reader(b,model,function(second) complete(first,second) end)
        end)
    end
    local function load(model,complete)
        assert(not worker,"Storage busy");state.phase="reading";state.detail="Reading saved aircraft settings"
        scan(model,function(a,b)
            local latest=best(a,b)
            if not latest then
                assert(a.missing and b.missing,"Saved data damaged. Save current settings again.")
            end
            state.phase="idle"
            complete(latest,{recovered=a.invalid or b.invalid or false})
        end)
    end
    local function save(model,snapshot,complete)
        assert(not worker,"Storage busy")
        assert(#snapshot.groups==#model.jobs,"Wrong capture group count")
        assert(#snapshot.uid==12,"Missing capture identity")
        for i,bytes in ipairs(snapshot.groups) do checkGroup(model,i,bytes) end
        if model.schema==4 then assert(type(snapshot.boardName)=='string' and #snapshot.boardName<=64 and string.match(snapshot.boardName,'^[A-Za-z0-9_%.%-]+$'),"Missing capture board name") end
        state.phase="reading";state.detail="Keeping the previous saved copy"
        scan(model,function(a,b)
            local latest=best(a,b)
            local first,second=paths(model)
            local target=latest and latest.path==first and second or first
            local gen=(latest and latest.generation or 0)+1
            assert(gen<=1000000000,"Saved revision limit reached")
            local d=type(getDateTime)=="function" and getDateTime() or {}
            local time=string.format("%04d-%02d-%02dT%02d:%02d:%02d",d.year or 0,d.mon or 0,d.day or 0,d.hour or 0,d.min or 0,d.sec or 0)
            local headers={model.schema==4 and "RFPR 4" or (model.schema==3 and "RFPR 3" or (model.schema==2 and "RFPR 2" or "RFPR 1")),"MODEL "..id(model),"BASE "..model.sha256,"BUILD 118e912","GEN "..gen,"TIME "..time,"UID "..hex(snapshot.uid),"COUNT "..#model.jobs}
            if model.schema==4 then headers[#headers+1]="BOARD "..snapshot.boardName end
            local headerCount=#headers
            local position=1;local sum={a=1,b=0};local opened=false;local checksum
            state.phase="writing";state.detail="Saving current settings to radio"
            worker=function()
                if not opened then
                    handle=assert(io.open(target,"w"),"Cannot write to RFMODELS on SD card")
                    opened=true;return
                end
                local line
                if position<=headerCount then line=headers[position]
                elseif position<=headerCount+#model.jobs then
                    local i=position-headerCount;line="DATA "..i.." "..hex(snapshot.groups[i])
                elseif position==headerCount+1+#model.jobs then
                    checksum=digest(sum);line="END "..checksum
                else
                    close();state.phase="verifying";state.detail="Checking the saved radio file"
                    reader(target,model,function(record)
                        assert((model.schema~=4 or record.boardName==snapshot.boardName) and record.generation==gen and record.checksum==checksum,"Radio save not verified; previous copy kept")
                        for i=1,#model.jobs do
                            assert(bytesEqual(record.groups[i],snapshot.groups[i]),"Radio file differs from captured settings")
                        end
                        state.phase="idle";complete(record)
                    end)
                    return
                end
                io.write(handle,line.."\n")
                if position<=headerCount+#model.jobs then update(sum,line.."\n") end
                position=position+1
            end
        end)
    end
    local function asModel(model,record)
        local function clone(t)
            if type(t)~="table" then return t end
            local c={} for k,v in pairs(t) do c[k]=clone(v) end return c
        end
        local saved=clone(model)
        if model.schema==4 then
            saved.sourceBoardName=record.boardName
            -- These older project formats were captured only by the guarded Nexus engine.
            if not saved.sourceBoardName and record.version<=3 then saved.sourceBoardName='NEXUS_XR' end
        end
        if (model.schema==3 or model.schema==4) and record.legacy then
            -- Missing groups must never inherit template defaults, including built-ins.
            saved.legacy=true;saved.savedUID=clone(record.uid)
            for i=#saved.jobs,record.count+1,-1 do saved.jobs[i]=nil end
        elseif record.legacy then
            saved.legacy=true
            if model.builtin then
                -- The unchanged BASE hash ties the missing groups to these exact supplied diffs.
                saved.legacySource=true
            else
                -- A custom aircraft has no supplied diff; never borrow aircraft 1's defaults.
                for i=#saved.jobs,record.count+1,-1 do saved.jobs[i]=nil end
            end
        elseif model.schema==2 or model.schema==3 or model.schema==4 then saved.savedUID=clone(record.uid) end
        for i=1,#record.groups do
            local g=saved.jobs[i]
            checkGroup(model,i,record.groups[i]);g.patches=nil;g.bits=nil;g.portPatch=nil;g.bytes=record.groups[i]
            if g.read==10 then
                local t={} for _,b in ipairs(g.bytes) do t[#t+1]=string.char(b) end
                saved.name=table.concat(t)
            end
        end
        return saved
    end
    return {state=state,load=load,save=save,asModel=asModel,cancel=cancel,
        busy=function() return worker~=nil end,
        tick=function() if worker then worker() end end}
end
