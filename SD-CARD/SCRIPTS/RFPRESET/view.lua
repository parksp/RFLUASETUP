-- Native EdgeTX LCD controls: no bitmap files, LVGL dependency or animation loop.
return function()
    local hitboxes,viewKey,pageAt,lastKey,lastTap={},nil,0,nil,-1000
    local downKey,downId,moved,swipeUsed
    local menuFirst,listFirst,optionFirst=1,1,5
    local scrollUp,scrollDown
    local palette={bg={14,22,35},panel={24,36,53},line={45,63,84},text={232,240,247},muted={157,177,195},accent={52,206,185},focus={36,86,110},warn={243,179,78},danger={239,112,110}}
    local rgb={}
    if lcd.RGB then for k,v in pairs(palette) do rgb[k]=lcd.RGB(v[1],v[2],v[3]) end end
    local sx,sy=1,1
    local function X(v)return math.floor(v*sx+0.5)end
    local function Y(v)return math.floor(v*sy+0.5)end
    local function color(k)
        if lcd.setColor and CUSTOM_COLOR and rgb[k] then lcd.setColor(CUSTOM_COLOR,rgb[k]);return CUSTOM_COLOR end
        return 0
    end
    local function fill(x,y,w,h,c)if lcd.drawFilledRectangle then lcd.drawFilledRectangle(X(x),Y(y),X(w),Y(h),color(c))end end
    local function border(x,y,w,h,c)if lcd.drawRectangle then lcd.drawRectangle(X(x),Y(y),X(w),Y(h),color(c))end end
    local function line(x1,y1,x2,y2,c)if lcd.drawLine then lcd.drawLine(X(x1),Y(y1),X(x2),Y(y2),SOLID or 0,color(c))end end
    local function text(x,y,s,c,focus,big)
        lcd.drawText(X(x),Y(y),tostring(s or ""),(big and 0 or (SMLSIZE or 0))+color(c or "text")+(focus and not CUSTOM_COLOR and (INVERS or 0) or 0))
    end
    local function paragraph(s,x,y,w,step)
        local max=math.max(20,math.floor(w/9));s=tostring(s or "")
        while #s>0 do
            local n=math.min(max,#s)
            if n<#s then
                for i=n,math.max(1,n-22),-1 do if string.sub(s,i,i)==" " then n=i;break end end
            end
            text(x,y,string.sub(s,1,n));s=string.sub(s,n+1);y=y+step
        end
        return y
    end
    local function icon(kind,x,y,c)
        if kind=="aircraft" then
            line(x+3,y+9,x+27,y+9,c);line(x+15,y+3,x+15,y+25,c)
            line(x+7,y+24,x+23,y+24,c);line(x+10,y+16,x+20,y+16,c)
        elseif kind=="save" then
            border(x+3,y+2,25,29,c);border(x+8,y+4,13,9,c);border(x+8,y+20,15,9,c)
        elseif kind=="level" then
            line(x+2,y+16,x+29,y+16,c);line(x+15,y+3,x+15,y+29,c)
            border(x+9,y+10,12,12,c)
        else
            for i=0,2 do line(x+3,y+6+i*9,x+29,y+6+i*9,c);fill(x+8+i*5,y+3+i*9,5,7,c)end
        end
    end
    local function button(id,label,x,y,w,h,action,focus,kind)
        fill(x,y,w,h,focus and "focus" or "panel");border(x,y,w,h,focus and "accent" or "line")
        if focus then fill(x,y,3,h,"accent")end
        local tx=x+14
        if kind then icon(kind,x+12,y+(h-32)/2,focus and "accent" or "muted");tx=x+56 end
        text(tx,y+(h-20)/2,label,"text",focus)
        if action then hitboxes[#hitboxes+1]={id=id,x=X(x),y=Y(y),w=X(w),h=Y(h),action=action}end
    end
    local function scrollButtons(previous,nextIndex,kind,y)
        if previous then button("previous","Prev",20,y,84,44,{kind=kind,index=previous});scrollUp={kind=kind,index=previous}end
        if nextIndex then button("next","Next",114,y,84,44,{kind=kind,index=nextIndex});scrollDown={kind=kind,index=nextIndex}end
    end
    local function draw(vm)
        local now=getTime and getTime()or 0
        if vm.page~=viewKey then viewKey=vm.page;pageAt=now end
        hitboxes={};scrollUp=nil;scrollDown=nil
        sx=(LCD_W or 800)/800;sy=(LCD_H or 480)/480
        lcd.clear();fill(0,0,800,480,"bg");fill(0,0,800,58,"panel");fill(0,0,5,58,"accent")
        text(20,19,"RF Aircraft Presets 0.4.5 WIP | "..vm.phase)
        text(684,19,"ELRS","accent")
        local page,s=vm.page,vm.state
        if page=="menu" then
            local info=vm.info or {status="Not checked"}
            fill(20,68,620,62,"panel")
            text(32,75,"Craft: "..(info.name or "--"),"accent")
            local variant=info.variant=="RTFL" and "Rotorflight" or (info.variant or "FC")
            text(32,103,info.time and (variant.." "..(info.version or "--").." | API "..(info.api or "--").." | Last read "..math.max(0,math.floor(now/100-info.time)).."s ago")or info.status,"muted")
            button("refresh","Refresh",652,68,128,62,{kind="refresh"})
            if vm.selected<=vm.aircraftCount then menuFirst=math.floor((vm.selected-1)/3)*3+1 end
            menuFirst=math.max(1,math.min(menuFirst,math.max(1,vm.aircraftCount)))
            for i=menuFirst,math.min(vm.aircraftCount,menuFirst+2)do
                local y=142+(i-menuFirst)*82
                button("item"..i,vm.items[i],20,y,424,70,{kind="item",index=i},vm.selected==i,"aircraft")
            end
            if vm.aircraftCount==0 then text(34,180,"No aircraft in the list.","muted");text(34,212,"Use Save current settings to radio.","muted")end
            for j=1,5 do local i=vm.aircraftCount+j
                button("item"..i,vm.items[i],464,j==5 and 388 or 142+(j-1)*60,316,j==5 and 40 or 52,{kind="item",index=i},vm.selected==i)
            end
            text(220,404,vm.aircraftCount==0 and "0 aircraft" or menuFirst.."-"..math.min(vm.aircraftCount,menuFirst+2).." / "..vm.aircraftCount.." aircraft","muted")
            scrollButtons(menuFirst>1 and menuFirst-3 or nil,menuFirst+3<=vm.aircraftCount and menuFirst+3 or nil,"listPage",392)
            text(20,452,vm.catalogRecovered and "Recovered aircraft list from the valid radio copy." or "ARM OFF. Disconnect motor leads and servo plugs.","muted")
            button("exit","Close",670,434,110,40,{kind="back"})
        elseif page=="save_select" or page=="rename_select" or page=="delete_select" then
            text(20,78,page=="save_select" and "Save current settings: choose a destination" or (page=="delete_select" and "Choose an aircraft to remove from the list" or "Choose a menu name to change"),"muted")
            if #vm.items==0 then text(34,160,"No aircraft in the list.","muted")end
            listFirst=math.floor((vm.selected-1)/6)*6+1
            for i=listFirst,math.min(#vm.items,listFirst+5)do
                local slot=i-listFirst
                button("item"..i,vm.items[i],20+(slot%2)*390,112+math.floor(slot/2)*86,370,72,{kind="item",index=i},vm.selected==i)
            end
            if vm.identity then text(20,377,"Current FC name: "..vm.identity.name,"muted")end
            scrollButtons(listFirst>1 and listFirst-6 or nil,listFirst+6<=#vm.items and listFirst+6 or nil,"listPage",410)
            button("back","Back",670,424,110,44,{kind="back"})
        elseif page=="options" then
            local list=vm.options;local selected=vm.optionIndex
            text(20,76,"Options: choose settings to load","muted")
            button("option1",list[1],20,106,370,46,{kind="option",index=1},selected==1)
            button("option2",list[2],410,106,370,46,{kind="option",index=2},selected==2)
            button("option3",list[3],20,160,370,46,{kind="option",index=3},selected==3)
            button("option4",list[4],410,160,370,46,{kind="option",index=4},selected==4)
            if selected>=5 then optionFirst=math.floor((selected-5)/8)*8+5 end
            for i=optionFirst,math.min(#list,optionFirst+7)do
                local slot=i-optionFirst
                button("option"..i,list[i],20+(slot%2)*390,216+math.floor(slot/2)*44,370,40,{kind="option",index=i},selected==i)
            end
            text(20,392,vm.optionNotice or (vm.optionCount.." / 16 groups selected. Verify: "..(vm.verify and "ON" or "OFF (fast)")),"muted")
            scrollButtons(optionFirst>5 and optionFirst-8 or nil,optionFirst+8<=#list and optionFirst+8 or nil,"optionPage",424)
            text(220,426,"Reopen: all; both checks OFF.","muted")
            button("back","Back",670,424,110,44,{kind="back"})
        elseif page=="confirm_apply" or page=="confirm_capture" or page=="confirm_level" or page=="confirm_delete" then
            fill(20,82,760,274,"panel");fill(20,82,760,3,"accent")
            if page=="confirm_delete" then
                text(40,102,"Delete this aircraft from the list?",nil,nil,true)
                text(40,150,vm.entry.label,"accent",nil,true)
                paragraph("Yes: remove this aircraft from the radio menu.",40,208,710,24)
                paragraph("Saved files remain on SD. FC settings are unchanged.",40,256,710,24)
            elseif page=="confirm_level" then
                text(40,102,"Calibrate accelerometer now?",nil,nil,true)
                if vm.levelContext=="standalone" then text(40,140,"Connected FC: "..vm.appliedIdentity.name,"muted")end
                paragraph("Place aircraft upright and level. Keep completely still.",40,182,710,24)
                text(40,222,"Yes: run the same ACC calibration as Configurator.")
                paragraph("FC auto-saves calibration. No: keep existing calibration.",40,264,710,24)
            else
                text(40,100,vm.sameModel and "SAME MODEL / NEW FC" or vm.page=="confirm_apply" and vm.source and string.sub(vm.source,1,8)=="OTHER FC" and "TRANSFER TO ANOTHER FC" or "Is this the correct aircraft?",nil,nil,true)
                text(40,143,vm.entry.label,"accent",nil,true)
                if page=="confirm_apply" then
                    text(40,184,"Selected: "..vm.chosenCount.." settings","muted")
                    text(395,184,vm.verify and "Verification: ON" or "Verification: OFF (fast)","muted")
                    text(40,222,vm.sameModel and "Yes: restore ALL selected settings to the same model FC." or vm.source and string.sub(vm.source,1,8)=="OTHER FC" and "Transfer selected aircraft settings; keep target hardware." or "Yes: send these settings to the flight controller.")
                    paragraph(vm.source,40,255,710,22)
                    if vm.sameModel then
                        paragraph("Matching board_name and supported firmware; UID differs.",40,290,710,22)
                        paragraph("Selected ports / directions / hardware settings WILL copy.",40,314,710,22)
                        paragraph("Check wiring and recalibrate ACC on this physical FC.",40,338,710,22)
                    elseif vm.transfer then
                        paragraph("Check servo numbers / AUX. Target motor protocol is kept.",40,290,710,22)
                        paragraph("Skip: ports / RX protocol / ESC / features / blackbox.",40,314,710,22)
                        paragraph("Skip: board and sensor alignment / sensors / level trims.",40,338,710,22)
                    elseif vm.legacySource then paragraph("Older save + new fields from your supplied aircraft file.",40,303,710,22)
                    elseif vm.legacy then paragraph("Older save: extra settings stay unchanged. Save again to include them.",40,303,710,22)
                    elseif vm.recovered then paragraph("One radio copy is damaged; using the valid copy.",40,303,710,22)end
                else
                    text(40,192,"Current FC name: "..vm.identity.name,"muted")
                    paragraph(vm.newEntry and "Yes: save current settings as this new aircraft." or "Yes: replace this aircraft's radio save with current settings.",40,244,710,24)
                    text(40,309,vm.verifyRadio and "FC read: twice + compare. SD file checked." or "FC read: once (fast). SD file checked.","muted")
                end
            end
            button("yes","Yes",410,370,370,60,{kind="confirm",yes=true},vm.confirmYes)
            button("no","No",20,370,370,60,{kind="confirm",yes=false},not vm.confirmYes)
            text(20,452,page=="confirm_delete" and "No: keep this aircraft. No FC settings are changed." or "ARM OFF. Disconnect motor leads. Keep switches still.","muted")
        elseif page=="editor" then
            text(20,76,vm.editKind=="rename" and "Change aircraft menu name" or "Name for the new aircraft","muted")
            fill(20,106,760,58,"panel")
            for i=1,32 do
                local x=24+((i-1)%16)*47;local y=109+math.floor((i-1)/16)*27
                local c=string.sub(vm.editText,i,i);if c==" " then c="_" end
                if vm.editIndex==i+2 then fill(x,y,42,25,"focus")end
                text(x+11,y+3,c,"text",vm.editIndex==i+2)
                hitboxes[#hitboxes+1]={id="cursor"..i,x=X(x),y=Y(y),w=X(42),h=Y(25),action={kind="editSelect",index=i}}
            end
            local rows={"1234567890","QWERTYUIOP","ASDFGHJKL","ZXCVBNM_."}
            for row,keys in ipairs(rows)do
                local keyW=70;local left=400-(#keys*76-6)/2
                for i=1,#keys do
                    local key=string.sub(keys,i,i);if vm.lowercase then key=string.lower(key)end
                    button("key"..key,key,left+(i-1)*76,176+(row-1)*46,keyW,40,{kind="character",value=key})
                end
            end
            button("case",vm.lowercase and "abc" or "ABC",20,366,70,46,{kind="case"})
            button("space","Space",98,366,142,46,{kind="character",value=" "})
            button("minus","-",248,366,44,46,{kind="character",value="-"})
            button("delete","DEL",300,366,70,46,{kind="delete"})
            button("left","<",378,366,44,46,{kind="cursor",delta=-1})
            button("right",">",430,366,44,46,{kind="cursor",delta=1})
            button("saveName","Save name",492,366,140,46,{kind="saveName"},vm.editIndex==1)
            button("cancelName","Cancel",640,366,140,46,{kind="cancelName"},vm.editIndex==2)
            paragraph(vm.editError or (vm.editing and "Roller: change character    ENTER: finish character" or "Tap keys to type. Roller and ENTER also work. 32 characters."),20,428,760,22)
        else
            if vm.entry then text(20,78,vm.entry.label,"accent",nil,true)end
            local y=vm.entry and 122 or 90
            if vm.source then y=paragraph(vm.source,20,y,760,22)+12 end
            if vm.recovered then y=paragraph("Using the valid radio copy; the other copy is damaged.",20,y,760,22)+10 end
            fill(20,y,760,64,"panel")
            local ratio
            if s.accOnly then
                text(36,y+11,"Accelerometer calibration")
            elseif s.levelOnly then
                text(36,y+11,"Level measurements: "..(s.measurements or 0).." / 16")
                ratio=(s.measurements or 0)/16
            elseif s.total and s.total>0 and vm.phase~="done" then
                text(36,y+11,"Group "..math.min(s.index,s.total).." / "..s.total)
                ratio=math.min(s.index,s.total)/s.total
            else text(36,y+11,(vm.phase=="done" or vm.phase=="radio_saved")and "Complete" or (vm.phase=="error" and "Operation stopped" or "Please wait"))end
            if ratio then fill(36,y+44,728,6,"line");fill(36,y+44,math.max(0,math.min(1,ratio))*728,6,"accent")end
            y=paragraph(s.detail,20,y+83,760,24)+14
            if s.levelStatus then y=paragraph(s.levelStatus,20,y,760,24)+14 end
            if s.recovery then paragraph(s.recovery,20,y,760,24)
            elseif vm.phase=="done" then
                if s.accOnly then paragraph("Existing level trims kept: roll "..tostring(s.trimRoll or 0)..", pitch "..tostring(s.trimPitch or 0).." deg.",20,y,760,24)
                else paragraph("Check servo direction and travel before flight.",20,y,760,24) end
            elseif vm.phase=="radio_saved" then
                text(20,y,"Radio save #"..s.revision.." / "..s.time,"muted")
                paragraph(s.radioVerified==false and "FC read once, without second comparison. SD file verified." or "FC settings compared twice. SD file verified.",20,y+34,760,22)
            end
            if vm.phase=="done" or vm.phase=="radio_saved" then button("home","Aircraft menu",570,424,210,44,{kind="home"})
            elseif vm.phase=="error" then button("exit","Close",670,424,110,44,{kind="back"})
            else text(20,437,"Keep switches still. Do not turn off power.","muted");button("stop","Stop",670,424,110,44,{kind="back"})end
        end
    end
    local function at(x,y)
        for _,b in ipairs(hitboxes)do if x>=b.x and x<b.x+b.w and y>=b.y and y<b.y+b.h then return b end end
    end
    local function touch(event,t,key)
        if type(t)~="table" or type(t.x)~="number" or type(t.y)~="number" or key~=viewKey then return nil end
        local now=getTime and getTime()or 0
        if EVT_TOUCH_FIRST and event==EVT_TOUCH_FIRST then
            local b=at(t.x,t.y);downKey=key;downId=b and b.id;moved=false;swipeUsed=false;return nil
        elseif EVT_TOUCH_SLIDE and event==EVT_TOUCH_SLIDE then
            moved=true
            if swipeUsed then return nil end
            if t.swipeUp or (type(t.startY)=="number" and t.y-t.startY < -40*sy)then swipeUsed=true;return scrollDown
            elseif t.swipeDown or (type(t.startY)=="number" and t.y-t.startY > 40*sy)then swipeUsed=true;return scrollUp end
            return nil
        elseif EVT_TOUCH_BREAK and event==EVT_TOUCH_BREAK then downKey=nil;downId=nil;return nil
        elseif not EVT_TOUCH_TAP or event~=EVT_TOUCH_TAP then return nil end
        local b=at(t.x,t.y)
        if not b or moved or (t.tapCount and t.tapCount>1)or(downKey and(downKey~=key or downId~=b.id))then downKey=nil;downId=nil;return nil end
        downKey=nil;downId=nil
        local id=key..":"..b.id
        if id==lastKey and now-lastTap<20 then return nil end
        if b.action.kind=="confirm" and now-pageAt<25 then return nil end
        lastKey=id;lastTap=now;return b.action
    end
    return {draw=draw,touch=touch}
end
