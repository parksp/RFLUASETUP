-- English radio UI. Menu names and flight-controller names are independent.
local models,entries,library,store,engine,engineFactory,transport,startError,initialized
local page,selected,confirmYes,chosen,entry,identity,source,recovered,result,newEntry
local editText,editIndex,editing,editKind,editError,renameIndex,catalogRecovered
local levelContext,levelOffered,appliedIdentity
local ui,info,lowercase,accFactory
local deleteIndex,deleteReturn
local transfer
local verifySettings=false
local verifyRadio=false
local selection,selectedGroups,optionIndex,optionNotice
local function applyCompletion()
    return verifySettings and "FC settings saved and verified." or "Save acknowledged. Settings not read back."
end
local alphabet=" ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_."
local function freshEngine() if info then info.stop() end;transport.clear();engine=engineFactory(transport) end
local function menu()
    freshEngine();page="menu";selected=1;chosen=nil;entry=nil;identity=nil
    source=nil;recovered=nil;result=nil;confirmYes=false;newEntry=false;levelOffered=false
    if info then info.start() end
end
local function initialize()
    transfer=assert(loadScript("/SCRIPTS/RFPRESET/transfer.lua","t"))()
    ui=assert(loadScript("/SCRIPTS/RFPRESET/view.lua","t"),"Missing view.lua")()()
    models=assert(loadScript("/SCRIPTS/RFPRESET/presets.lua","t"),"Missing presets.lua")()
    assert(type(models)=="table" and #models==3,"Expected three installed aircraft presets")
    assert(type(crossfireTelemetryPush)=="function","ELRS/CRSF telemetry required")
    rf2={clock=function() return getTime()/100 end}
    rf2.executeScript=function(name)
        if name=="protocols" then return "crsf" end
        assert(name=="MSP/common" or name=="MSP/crsf","Unexpected dependency")
        return assert(loadScript("/SCRIPTS/RFPRESET/"..name..".lua","t"),"Missing bundled MSP transport")()
    end
    local send,tx,poll,clear=rf2.executeScript("MSP/common")
    transport={send=send,tx=tx,poll=poll,clear=clear,now=rf2.clock}
    info=assert(loadScript("/SCRIPTS/RFPRESET/info.lua","t"),"Missing info.lua")()(transport)
    engineFactory=assert(loadScript("/SCRIPTS/RFPRESET/engine.lua","t"),"Missing engine.lua")()
    accFactory=assert(loadScript("/SCRIPTS/RFPRESET/acc.lua","t"),"Missing acc.lua")()
    local storageFactory=assert(loadScript("/SCRIPTS/RFPRESET/storage.lua","t"),"Missing storage.lua")()
    store=storageFactory()
    library=assert(loadScript("/SCRIPTS/RFPRESET/library.lua","t"),"Missing library.lua")()(models,storageFactory)
    selection=assert(loadScript("/SCRIPTS/RFPRESET/selection.lua","t"),"Missing selection.lua")()
    selectedGroups={};selection.setAll(selectedGroups,true);optionIndex=1
    freshEngine();page="catalog"
    library.load(function(list,info) entries=list;catalogRecovered=info.recovered;menu() end)
end
local function fail(reason)
    if info then info.stop() end
    store.cancel();library.cancel()
    if page=="working" then engine.fail(reason)
    else
        result={phase="error",detail=tostring(reason),recovery="Operation not completed. Previous complete radio copies are kept."}
        page="result"
    end
end
local function confirmApply(e)
    entry=e;chosen=library.model(e);confirmYes=false;recovered=false
    do
        page="storage"
        store.load(chosen,function(record,info)
            recovered=info.recovered
            if record then chosen=store.asModel(chosen,record);source="Radio save #"..record.generation.." / "..record.time
            else
                assert(chosen.builtin,"No saved settings for this aircraft")
                source="Installed preset (no radio save)"
            end
            chosen=selection.select(chosen,selectedGroups)
            if #chosen.jobs==0 then
                optionNotice="No selected settings in this aircraft. Select a group."
                optionIndex=5;page="options"
            else
                freshEngine();page="working"
                engine.identify(function(found)
                 identity=found;chosen=transfer.prepare(chosen,found)
                 assert(#chosen.jobs>0,"Selected items are board-specific. Select aircraft settings in Options.")
                 if chosen.sameModel then
                  source="SAME MODEL: "..found.board.." / all selected groups"
                 elseif chosen.transfer then
                  source="OTHER FC: "..found.board.." / skipped "..chosen.excluded.." groups"
                 else source=source.." / original FC" end
                 confirmYes=false;page="confirm_apply"
                end)
            end
        end)
    end
end
local function identifyForSave()
    source=nil;recovered=false;freshEngine();page="working"
    engine.identify(function(found)
        identity=found;selected=#entries+1
        for i,e in ipairs(entries) do
            if e.label==found.name or (e.id<=3 and models[e.id].name==found.name) then selected=i;break end
        end
        page="save_select"
    end)
end
local function confirmCapture(e,isNew)
    entry=e;newEntry=isNew;chosen=library.model(e)
    chosen.name=identity.name -- verify the connected FC, independently of the menu label
    confirmYes=false;page="confirm_capture"
end
local function captureCurrent(levelStatus)
    freshEngine();page="working"
    engine.capture(chosen,identity,function(snapshot)
        page="saving_radio"
        store.save(chosen,snapshot,function(record)
            local function done()
                result={phase="radio_saved",detail="Current settings saved to radio SD card.",
                    revision=record.generation,time=record.time,radioVerified=snapshot.verified,levelStatus=levelStatus or snapshot.levelStatus}
                page="result"
            end
            if newEntry then
                page="catalog"
                library.add(entry,function(list) entries=list;done() end)
            else done() end
        end)
    end,false,not verifyRadio)
end
local function levelPrompt(context)
    levelContext=context;confirmYes=false;page="confirm_level"
    if context=="apply" then appliedIdentity={name=engine.state.name,uid=engine.state.uid} end
end
local function runLevel()
    freshEngine();page="working"
    engine=accFactory(transport)
    engine.start(appliedIdentity,function(snapshot)
        result={phase="done",detail=levelContext=="apply" and "FC settings saved. ACC calibration finished." or "Accelerometer calibration finished.",levelStatus=snapshot.levelStatus,
            accOnly=true,trimRoll=snapshot.trimRoll,trimPitch=snapshot.trimPitch}
        page="result"
    end)
end
local function standaloneLevel()
    entry=nil;chosen=nil;source=nil;result=nil;recovered=false;newEntry=false
    freshEngine();page="working"
    engine.identify(function(found)
        appliedIdentity=found;identity=found
        levelPrompt("standalone")
    end)
end
local function deleteList(returnPage)
    deleteReturn=returnPage;page="delete_select";selected=1
end
local function returnFromDelete()
    entry=nil
    if deleteReturn=="save_select" then page="save_select";selected=#entries+1
    else menu() end
end
local function editor(kind,name,index)
    editKind=kind;renameIndex=index;editText=string.sub(name,1,32)
    editText=editText..string.rep(" ",32-#editText)
    editIndex=3;editing=false;editError=nil;page="editor"
end
local function saveName()
    local name=string.gsub(string.gsub(editText,"^ +","")," +$","")
    local ok,why=pcall(library.validLabel,name,editKind=="rename" and renameIndex or nil)
    if not ok then editError=tostring(why);return end
    if editKind=="rename" then
        page="catalog"
        library.rename(renameIndex,name,function(list) entries=list;menu() end)
    else
        local success,draft=pcall(library.draft,name)
        if not success then editError=tostring(draft);return end
        confirmCapture(draft,true)
    end
end
local function editorEvent(event)
    if event==EVT_VIRTUAL_EXIT then
        if editing then editing=false
        elseif editKind=="rename" then page="rename_select";selected=renameIndex
        else page="save_select";selected=#entries+1 end
        return
    end
    if event==EVT_VIRTUAL_NEXT or event==EVT_VIRTUAL_PREV then
        local delta=event==EVT_VIRTUAL_NEXT and 1 or -1
        if editing then
            local at=editIndex-2;local char=string.sub(editText,at,at)
            local index=string.find(alphabet,char,1,true) or 1
            index=(index-1+delta)%#alphabet+1
            editText=string.sub(editText,1,at-1)..string.sub(alphabet,index,index)..string.sub(editText,at+1)
        else editIndex=(editIndex-1+delta)%34+1 end
        editError=nil
    elseif event==EVT_VIRTUAL_ENTER then
        if editIndex==1 then saveName()
        elseif editIndex==2 then editorEvent(EVT_VIRTUAL_EXIT)
        else editing=not editing end
    end
end
local function items()
    local list={}
    for _,e in ipairs(entries) do list[#list+1]=e.label end
    if page=="menu" then
        list[#list+1]="Save current settings to radio"
        list[#list+1]="Rename aircraft"
        list[#list+1]="Calibrate accelerometer"
        list[#list+1]="Options"
        list[#list+1]="Delete aircraft"
    elseif page=="save_select" then list[#list+1]="Save as new aircraft...";list[#list+1]="Delete aircraft" end
    return list
end
local function draw()
    local s=result or (engine and engine.state) or {phase="error",detail=startError or "Starting"}
    local phase=s.phase
    if page=="menu" then phase="idle"
    elseif page=="save_select" or page=="rename_select" or page=="delete_select" or page=="editor" then phase=page
    elseif page=="options" then phase="options"
    elseif page=="confirm_level" then phase="confirm_level"
    elseif page=="confirm_apply" or page=="confirm_capture" or page=="confirm_delete" then phase="confirm"
    elseif page=="storage" or page=="saving_radio" then s=store.state;phase=s.phase
    elseif page=="catalog" then s=library.state;phase=s.phase end
    if not ui then lcd.clear();lcd.drawText(12,12,tostring(startError or "Starting"),SMLSIZE or 0);return end
    local options={(verifySettings and "[x] " or "[ ] ").."Verify FC apply",(verifyRadio and "[x] " or "[ ] ").."Verify radio save","Select all settings","Clear all settings"}
    local count=0
    if selection then for i,c in ipairs(selection.categories)do
        if selectedGroups[i]then count=count+1 end
        options[#options+1]=(selectedGroups[i]and "[x] " or "[ ] ")..c.label
    end end
    ui.draw({page=page,phase=phase,state=s,verify=verifySettings,verifyRadio=verifyRadio,
        items=entries and items()or {},selected=selected,aircraftCount=entries and #entries or 0,
        entry=entry,identity=identity,appliedIdentity=appliedIdentity,source=source,
        recovered=recovered,catalogRecovered=catalogRecovered,options=options,
        optionIndex=optionIndex,optionCount=count,optionNotice=optionNotice,
        chosenCount=chosen and #chosen.jobs or 0,transfer=chosen and chosen.transfer,sameModel=chosen and chosen.sameModel,legacySource=chosen and chosen.legacySource,
        legacy=chosen and chosen.legacy,confirmYes=confirmYes,newEntry=newEntry,
        levelContext=levelContext,editKind=editKind,editText=editText,editIndex=editIndex,
        editing=editing,editError=editError,lowercase=lowercase,info=info and info.state})
end
local function touchEvent(event,t)
    if not ui then return event end
    local a=ui.touch(event,t,page)
    if not a then return event end
    local k=a.kind
    if k=="item" and (page=="menu"or page=="save_select"or page=="rename_select"or page=="delete_select")then selected=a.index;return EVT_VIRTUAL_ENTER
    elseif k=="option" and page=="options"then optionIndex=a.index;return EVT_VIRTUAL_ENTER
    elseif k=="confirm" and (page=="confirm_apply"or page=="confirm_capture"or page=="confirm_level"or page=="confirm_delete")then confirmYes=a.yes;return EVT_VIRTUAL_ENTER
    elseif k=="back"then return EVT_VIRTUAL_EXIT
    elseif k=="home"then return EVT_VIRTUAL_ENTER
    elseif k=="refresh" and page=="menu"then info.start()
    elseif k=="listPage"then selected=a.index
    elseif k=="optionPage"then optionIndex=a.index
    elseif page=="editor"then
        local at=math.max(1,math.min(32,editIndex-2))
        if k=="editSelect"then editIndex=a.index+2;editing=false
        elseif k=="character"then
            editText=string.sub(editText,1,at-1)..a.value..string.sub(editText,at+1)
            editIndex=math.min(34,at+3);editing=false;editError=nil
        elseif k=="delete"then
            at=math.max(1,at-1);editText=string.sub(editText,1,at-1)..string.sub(editText,at+1).." "
            editIndex=at+2;editing=false;editError=nil
        elseif k=="cursor"then editIndex=math.max(3,math.min(34,editIndex+a.delta));editing=false
        elseif k=="case"then lowercase=not lowercase
        elseif k=="saveName"then editIndex=1;return EVT_VIRTUAL_ENTER
        elseif k=="cancelName"then editing=false;return EVT_VIRTUAL_EXIT end
    end
    return 0
end
local function step(event)
    if page=="menu" and (event==EVT_VIRTUAL_ENTER or event==EVT_VIRTUAL_EXIT)then info.stop() end
    local phase=result and result.phase or engine.state.phase
    if page=="editor" then editorEvent(event)
    elseif event==EVT_VIRTUAL_EXIT then
        if page=="delete_select" or page=="confirm_delete" then returnFromDelete()
        elseif page=="confirm_level" and levelContext=="apply" then
            result={phase="done",detail=applyCompletion(),levelStatus="ACC calibration not run. Existing offsets kept."};page="result"
        elseif page=="options" or page=="confirm_level" or page=="confirm_apply" or page=="confirm_capture" or page=="save_select" or page=="rename_select" then menu()
        elseif page=="menu" or phase=="done" or phase=="radio_saved" or phase=="error" then return 2
        else fail("Stopped by user") end
    elseif page=="options" then
        local count=#selection.categories+4
        if event==EVT_VIRTUAL_NEXT then optionIndex=optionIndex%count+1 end
        if event==EVT_VIRTUAL_PREV then optionIndex=(optionIndex-2)%count+1 end
        if event==EVT_VIRTUAL_ENTER then
            optionNotice=nil
            if optionIndex==1 then verifySettings=not verifySettings
            elseif optionIndex==2 then verifyRadio=not verifyRadio
            elseif optionIndex==3 then selection.setAll(selectedGroups,true)
            elseif optionIndex==4 then selection.setAll(selectedGroups,false)
            else local i=optionIndex-4;selectedGroups[i]=not selectedGroups[i] end
        end
    elseif page=="menu" or page=="save_select" or page=="rename_select" or page=="delete_select" then
        local count=#items()
        if count==0 then return 0 end
        if event==EVT_VIRTUAL_NEXT then selected=selected%count+1 end
        if event==EVT_VIRTUAL_PREV then selected=(selected-2)%count+1 end
        if event==EVT_VIRTUAL_ENTER then
            if page=="delete_select" then deleteIndex=selected;entry=entries[selected];confirmYes=false;page="confirm_delete"
            elseif page=="rename_select" then editor("rename",entries[selected].label,selected)
            elseif page=="save_select" then
                if selected<=#entries then confirmCapture(entries[selected],false)
                elseif selected==#entries+1 then editor("new",identity.name)
                else deleteList("save_select") end
            elseif selected<=#entries then confirmApply(entries[selected])
            elseif selected==#entries+1 then identifyForSave()
            elseif selected==#entries+2 then page="rename_select";selected=1
            elseif selected==#entries+3 then standaloneLevel()
            elseif selected==#entries+4 then page="options";optionIndex=1;optionNotice=nil
            elseif selected==#entries+5 then deleteList("menu")
            end
        end
    elseif page=="confirm_delete" then
        if event==EVT_VIRTUAL_NEXT or event==EVT_VIRTUAL_PREV then confirmYes=not confirmYes end
        if event==EVT_VIRTUAL_ENTER then
            if not confirmYes then returnFromDelete()
            else page="catalog";library.remove(deleteIndex,entry.id,function(list)entries=list;returnFromDelete()end) end
        end
    elseif page=="confirm_apply" or page=="confirm_capture" then
        if event==EVT_VIRTUAL_NEXT or event==EVT_VIRTUAL_PREV then confirmYes=not confirmYes end
        if event==EVT_VIRTUAL_ENTER then
            if not confirmYes then menu()
            elseif page=="confirm_apply" then freshEngine();page="working";engine.start(chosen,nil,identity,nil,nil,not verifySettings)
            else captureCurrent() end
        end
    elseif page=="confirm_level" then
        if event==EVT_VIRTUAL_NEXT or event==EVT_VIRTUAL_PREV then confirmYes=not confirmYes end
        if event==EVT_VIRTUAL_ENTER then
            if confirmYes then runLevel()
            elseif levelContext=="standalone" then menu()
            else result={phase="done",detail=applyCompletion(),levelStatus="ACC calibration not run. Existing offsets kept."};page="result" end
        end
    elseif (phase=="done" or phase=="radio_saved") and event==EVT_VIRTUAL_ENTER then menu() end
    if page=="working" then
        engine.tick()
        if page=="working" and engine.state.phase=="done" and not levelOffered then
         levelOffered=true
         if chosen and chosen.transfer then result={phase="done",detail=applyCompletion(),levelStatus=chosen.sameModel and "Same model restored. Check wiring and calibrate ACC on this FC." or "Check AUX assignments. Target hardware and calibration kept."};page="result"
         else levelPrompt("apply") end
        end
    elseif page=="storage" or page=="saving_radio" then store.tick()
    elseif page=="catalog" then library.tick()
    elseif page=="menu" then
        local ok=pcall(info.tick)
        if not ok then info.stop();info.state.status="FC info unavailable - Refresh to retry" end
    end
    return 0
end
local function run(event,touchState)
    if not initialized then
        initialized=true
        local ok,err=pcall(initialize)
        if not ok then startError=tostring(err);page="result" end
    end
    if startError then
        if event==EVT_VIRTUAL_EXIT then return '/SCRIPTS/RFLUASETUP/main.lua' end
        result={phase="error",detail=startError}
    else
        local ok,value=pcall(function()return step(touchEvent(event,touchState))end)
        if not ok then fail(value) elseif value==2 then return '/SCRIPTS/RFLUASETUP/main.lua' end
    end
    draw();return 0
end
return {run=run}
