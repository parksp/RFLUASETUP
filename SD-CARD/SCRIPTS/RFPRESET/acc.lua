-- Same command as Rotorflight Configurator's Calibrate Accelerometer button.
-- 118e912 acc calibration auto-saves in performAcclerationCalibration().
-- Raw offsets are not exposed by this MSP API; never claim an SD offset backup.
return function(t)
    local state={phase="idle",detail="",index=0,total=0,accOnly=true}
    local pending,expected,callback,locked,issued,waitUntil,deadline
    local polls,stable,previousRoll,previousPitch=0,0,nil,nil
    local allowed={[160]=true,[101]=true,[10]=true,[99]=true,[102]=true,[108]=true,[205]=true,[240]=true}
    local function equal(a,b)
        if type(a)~="table" or type(b)~="table" or #a~=#b then return false end
        for i=1,#a do if a[i]~=b[i] then return false end end
        return true
    end
    local function signed(b,i)local n=b[i]+256*b[i+1];return n>=32768 and n-65536 or n end
    local function fail(reason)
        pending=nil;waitUntil=nil;state.phase="error";state.detail=tostring(reason)
        state.recovery=issued and "Calibration may have changed FC. Keep level; power-cycle and retry."
            or (locked and "Calibration not sent. Power-cycle FC before retrying." or "Calibration not sent. Correct the cause and retry.")
        t.clear()
    end
    local function request(cmd,p,done)
        assert(not pending and allowed[cmd],"Invalid ACC request")
        assert((cmd==99 and #p==1 and (p[1]==0 or p[1]==1))or(cmd~=99 and #p==0),"Invalid ACC payload")
        t.clear();pending={cmd=cmd,p=p,done=done}
    end
    local function status(b)
        assert(#b==30,"Unsupported FC status")
        local flags=b[18]+b[19]*256+b[20]*65536+b[21]*16777216
        assert(b[7]%2==0,"Disarm aircraft before calibration")
        assert(math.floor(flags/67108864)%2==0,"Set ARM switch to OFF")
        assert(b[5]%2==1,"Accelerometer unavailable")
        if state.pid then assert(b[24]==state.pid and b[26]==state.rate,"Profile switch moved")
        else state.pid=b[24];state.rate=b[26] end
        return {locked=math.floor(flags/65536)%2==1,calibrating=math.floor(flags/4096)%2==1,
            uncalibrated=math.floor(flags/8388608)%2==1}
    end
    local function guard(done,lockRequired)
        request(160,{},function(b)
            assert(equal(b,expected.uid),"Controller changed or restarted")
            request(101,{},function(b)
                local s=status(b)
                if lockRequired then assert(s.locked,"Arming lock lost") end
                done(s)
            end)
        end)
    end
    local function complete()
        request(240,{},function(b)
            assert(#b==4,"Unsupported trim reply")
            state.trimPitch=signed(b,1)/10;state.trimRoll=signed(b,3)/10
            request(99,{0},function()
                guard(function(s)
                    assert(not s.locked,"Arming lock release failed")
                    assert(not s.calibrating and not s.uncalibrated,"ACC calibration not complete")
                    state.phase="done";state.detail="Accelerometer calibration finished."
                    state.levelStatus="FC reports calibrated. Raw offsets are stored only in FC."
                    state.recovery=nil
                    callback({accOnly=true,levelStatus=state.levelStatus,trimRoll=state.trimRoll,trimPitch=state.trimPitch})
                end,false)
            end)
        end)
    end
    local function finishPoll()
        assert(t.now()<deadline,"ACC calibration completion timed out")
        guard(function(s)
            if s.calibrating then waitUntil=t.now()+0.25;return end
            assert(not s.uncalibrated,"FC reports accelerometer uncalibrated")
            polls=polls+1
            if polls<2 then waitUntil=t.now()+0.25 else complete() end
        end,true)
    end
    local function sample()
        guard(function(s)
            assert(not s.calibrating,"FC is already calibrating; wait and retry")
            request(102,{},function(raw)
                assert(#raw==18,"Unsupported sensor reply")
                for i=7,11,2 do assert(math.abs(signed(raw,i))<=8,"Aircraft moved; keep it still") end
                request(108,{},function(b)
                    assert(#b==6,"Unsupported attitude reply")
                    local roll,pitch=signed(b,1),signed(b,3)
                    if previousRoll then assert(math.abs(roll-previousRoll)<=5 and math.abs(pitch-previousPitch)<=5,"Aircraft moved; keep it still") end
                    previousRoll=roll;previousPitch=pitch;stable=stable+1
                    if stable<3 then waitUntil=t.now()+0.2;return end
                    -- No ±15 degree trim restriction: operator must place aircraft upright and level.
                    guard(function(s2)
                        assert(not s2.calibrating,"FC is already calibrating")
                        state.phase="acc_calibrating";state.detail="Calibrating accelerometer. Do not move aircraft."
                        request(205,{},function()
                            -- Configurator also suspends polling for two seconds after this command.
                            waitUntil=t.now()+2;deadline=t.now()+15
                        end)
                    end,true)
                end)
            end)
        end,true)
    end
    local function start(identity,done)
        assert(state.phase=="idle" and identity and type(identity.name)=="string" and type(identity.uid)=="table" and #identity.uid==12,"Confirm FC before calibration")
        expected=identity;callback=done;state.name=identity.name;state.uid=identity.uid
        state.phase="acc_preparing";state.detail="Place aircraft upright and level. Keep it still."
        guard(function(s)
            assert(not s.locked,"Restart FC before calibration")
            assert(not s.calibrating,"FC is already calibrating; wait and retry")
            request(10,{},function(b)
                local name="";for _,n in ipairs(b)do name=name..string.char(n) end
                assert(name==expected.name,"FC name changed; confirm again")
                request(99,{1},function()
                    locked=true;waitUntil=t.now()+2
                end)
            end)
        end,false)
    end
    local function tick()
        if not pending then
            if waitUntil and t.now()>=waitUntil then
                waitUntil=nil
                if issued then finishPoll() else sample() end
            end
            return
        end
        local p=pending
        if not p.sent then
            if p.cmd==99 and p.p[1]==1 then locked=true end
            if p.cmd==205 then issued=true end -- failure/timeout must never imply old offsets were retained
            t.send(p.cmd,p.p);p.sent=t.now()
        end
        t.tx();local cmd,b,err=t.poll()
        if cmd==p.cmd then
            pending=nil;assert(not err,"FC rejected ACC command "..cmd)
            assert(type(b)=="table","Invalid ACC reply")
            for _,n in ipairs(b)do assert(type(n)=="number" and n%1==0 and n>=0 and n<=255,"Invalid ACC reply byte")end
            if cmd==99 or cmd==205 then assert(#b==0,"Unexpected ACC acknowledgement") end
            p.done(b)
        elseif t.now()-p.sent>5 then fail("No response: ACC command "..p.cmd) end
    end
    return {state=state,start=start,tick=tick,fail=fail}
end
