-- Passive identity display. Only four read commands; never lock, write or reboot.
return function(t)
    local state={status="Not checked"}
    local commands={1,2,3,10}
    local active,index,waiting,sentAt,startedAt
    local function stop()
        if active then t.clear() end
        active=false;waiting=nil
        if state.status=="Reading FC..." then state.status="Read interrupted" end
    end
    local function start()
        stop();t.clear()
        state.api=nil;state.version=nil;state.variant=nil;state.name=nil;state.time=nil
        state.status="Reading FC...";active=true;index=1;waiting=nil;startedAt=t.now()
    end
    local function bytes(b,min,max)
        if type(b)~="table" or #b<min or #b>max then return false end
        for _,n in ipairs(b)do if type(n)~="number" or n<0 or n>255 or n%1~=0 then return false end end
        return true
    end
    local function str(b)
        local s=""
        for _,n in ipairs(b)do if n==0 then break end;s=s..((n>=32 and n<=126)and string.char(n)or "?") end
        return s
    end
    local function tick()
        if not active then return end
        if t.now()-startedAt>5 then stop();state.status="No FC response - Refresh to retry";return end
        if not waiting then
            waiting=commands[index];sentAt=t.now();t.send(waiting,{})
        else
            t.tx()
            local cmd,b,err=t.poll()
            if cmd==waiting then
                local valid=not err
                if cmd==1 then valid=valid and bytes(b,3,3);if valid then state.api=b[2].."."..b[3] end
                elseif cmd==2 then valid=valid and bytes(b,4,4);if valid then state.variant=str(b) end
                elseif cmd==3 then valid=valid and bytes(b,3,3);if valid then state.version=b[1].."."..b[2].."."..b[3] end
                elseif cmd==10 then valid=valid and bytes(b,0,32);if valid then state.name=str(b);if state.name=="" then state.name="(unnamed)" end end end
                if not valid then stop();state.status="FC info unavailable - Refresh to retry";return end
                waiting=nil;index=index+1
                if index>#commands then active=false;state.status="Last read";state.time=t.now() end
            elseif t.now()-sentAt>1.2 then stop();state.status="No FC response - Refresh to retry" end
        end
    end
    return {state=state,start=start,stop=stop,tick=tick}
end
