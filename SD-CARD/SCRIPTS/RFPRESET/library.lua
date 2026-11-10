-- A data-only, alternating catalogue. Display names are independent of FC names.
return function(builtins,storageFactory)
    local MAX=32
    local store=storageFactory()
    local entries,nextId={},4
    local descriptor={name="Aircraft library",file="library.diff.txt",sha256="",jobs={{label="Next identifier",read=0,len=2}}}
    for _,m in ipairs(builtins) do descriptor.sha256=descriptor.sha256..m.sha256 end
    for i=1,MAX do descriptor.jobs[#descriptor.jobs+1]={label="Aircraft entry "..i,read=0,len=34} end
    local function clone(v)
        if type(v)~="table" then return v end
        local t={} for k,x in pairs(v) do t[k]=clone(x) end return t
    end
    local function validLabel(name,list,except)
        assert(type(name)=="string" and #name>0 and #name<=32,"Use a name with 1 to 32 characters")
        assert(string.match(name,"^[A-Za-z0-9 _%.%-]+$") and not string.match(name,"^ ") and not string.match(name," $"),"Use letters, numbers, spaces, - _ or .")
        for i,e in ipairs(list) do
            assert(i==except or string.lower(e.label)~=string.lower(name),"That name is already in the aircraft list")
        end
    end
    local function model(entry)
        local m=clone(builtins[entry.id<=3 and entry.id or 1])
        m.file=string.format("aircraft_%04d.diff.txt",entry.id)
        m.label=entry.label;m.builtin=entry.id<=3
        if not m.builtin then m.sha256="CAPTURE-118e912-V1" end
        return m
    end
    local function load(complete)
        store.load(descriptor,function(record,info)
            if not record then
                entries={};nextId=4
                for i,m in ipairs(builtins) do entries[i]={id=i,label=m.label} end
            else
                local g=record.groups;nextId=g[1][1]+256*g[1][2]
                assert(nextId>=4 and nextId<=65535,"Invalid library identifier")
                entries={};local seen={};local ended=false
                for i=2,#g do
                    local b=g[i];local n=b[1]+256*b[2];local t={};local padding=false
                    for j=3,34 do
                        if b[j]==0 then padding=true
                        else assert(not padding,"Invalid library name padding");t[#t+1]=string.char(b[j]) end
                    end
                    local label=table.concat(t)
                    if n==0 then assert(label=="","Invalid empty library entry");ended=true
                    else
                        assert(not ended and n<nextId and not seen[n],"Invalid library entry identifier")
                        validLabel(label,entries);seen[n]=true;entries[#entries+1]={id=n,label=label}
                    end
                end
                -- Installed entries can be removed; even an empty catalogue is valid.
            end
            complete(entries,info)
        end)
    end
    local function commit(updated,newNext,complete)
        local groups={{newNext%256,math.floor(newNext/256)}}
        for i=1,MAX do
            local e=updated[i];local b={e and e.id%256 or 0,e and math.floor(e.id/256) or 0}
            for j=1,32 do b[#b+1]=e and string.byte(e.label,j) or 0 end
            groups[#groups+1]=b
        end
        store.save(descriptor,{name=descriptor.name,groups=groups,uid={0,0,0,0,0,0,0,0,0,0,0,0}},function()
            entries=updated;nextId=newNext;complete(entries)
        end)
    end
    local function draft(name)
        validLabel(name,entries)
        assert(#entries<MAX,"Aircraft list is full (32 entries)")
        assert(nextId<65535,"Aircraft identifier limit reached")
        return {id=nextId,label=name}
    end
    local function add(entry,complete)
        assert(entry.id==nextId,"Aircraft list changed; try again")
        validLabel(entry.label,entries)
        local updated=clone(entries);updated[#updated+1]=clone(entry)
        commit(updated,nextId+1,complete)
    end
    local function rename(index,name,complete)
        validLabel(name,entries,index)
        local updated=clone(entries);updated[index].label=name
        commit(updated,nextId,complete)
    end
    local function remove(index,expectedId,complete)
        assert(entries[index] and entries[index].id==expectedId,"Aircraft list changed; select again")
        local updated={}
        for i,e in ipairs(entries)do if i~=index then updated[#updated+1]=clone(e) end end
        -- Keep nextId monotonic: a new aircraft must never inherit deleted backup files.
        commit(updated,nextId,complete)
    end
    return {load=load,model=model,draft=draft,add=add,rename=rename,remove=remove,
        validLabel=function(name,index) validLabel(name,entries,index) end,
        state=store.state,tick=store.tick,cancel=store.cancel,busy=store.busy}
end
