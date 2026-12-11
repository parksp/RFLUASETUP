return function(ui)
 local M={}
 local values,originals={},{}
 local focus,state,busy,loaded=1,'NOT READ',false,false
 local startProfile,changed,restoreFailed=nil,false,false
 local pendingJob=nil
 local total,view,activeProfile,rangeMax=6,1,nil,4000
 local edit,editOriginal,drag,dragMax=nil,nil,nil,nil
 local lastLive,lastInput=-1000,-1000
 local step=1
 local nextStep={[1]=5,[5]=10,[10]=50,[50]=100,[100]=1}
 local gaugeX,gaugeWidth=224,530
 local function first()return (view-1)*3+1 end
 local function pageDirty()
  for i=first(),math.min(first()+2,total)do if values[i]~=originals[i]then return true end end
  return false
 end
 local function pageCached()
  if not loaded then return false end
  for i=first(),math.min(first()+2,total)do if values[i]==nil or originals[i]==nil then return false end end
  return true
 end
 local function dirty()
  for i=1,total do if values[i]~=originals[i]then return true end end
  return false
 end
 local function send(cmd,payload,reply,err)
  rf2.mspQueue:add({command=cmd,payload=payload,maxAttempts=(cmd==149 or cmd==250)and 1 or 3,replyTimeout=3,processReply=function(_,b)reply(b or{})end,errorHandler=err})
 end
 local function status(reply,err)
  send(101,nil,function(b)
   if #b<25 or b[24]>=b[25] or b[25]<1 then err();return end
   reply(b[24],b[7]%2==1,math.min(6,b[25]))
  end,err)
 end
 local function restore(done)
  if startProfile==nil then done(true);return end
  local function bad()done(false)end
  status(function(p,armed)
   if p==startProfile then activeProfile=p;done(true);return end
   if armed then bad();return end
   send(210,{startProfile},function()
    status(function(q)activeProfile=q;done(q==startProfile)end,bad)
   end,bad)
  end,bad)
 end
 local function fail(reason)
  loaded=false
  if changed then values={};originals={}end
  restore(function(ok)
   busy=false;restoreFailed=not ok
   state=not ok and'ERROR: CHECK ACTIVE PROFILE ON FC' or (changed and'PARTIAL WRITE / NOT SAVED - CHECK FC' or reason)
  end)
 end
 local function check(p,ok)
  status(function(q,armed)
   if armed then fail('DISARM FC FIRST')elseif q~=p then fail('PROFILE CHANGED - READ AGAIN')else ok()end
  end,function()fail('STATUS READ ERROR')end)
 end
 local function selectProfile(p,ok)
  status(function(current,armed)
   if armed then fail('DISARM FC FIRST');return end
   if current==p then ok();return end
   send(210,{p},function()check(p,ok)end,function()fail('PROFILE SELECT ERROR')end)
  end,function()fail('STATUS READ ERROR')end)
 end
 local function readGovernor(ok)
  send(148,nil,function(b)
   local n=rf2.apiVersion>=12.09 and 17 or(rf2.apiVersion>=12.07 and 14 or 13)
   if #b~=n then fail('GOVERNOR DATA LENGTH ERROR');return end
   local raw={};for i=1,n do raw[i]=b[i]end
   ok(raw)
  end,function()fail('GOVERNOR READ ERROR')end)
 end
 local function rpm(b)return b[1]+256*b[2]end
 local function begin(label,work)
  if busy then return end
  if not ui.ready()then state='FC NOT CONNECTED';return end
  if not rf2.mspQueue:isProcessed()then pendingJob={label=label,work=work};state='WAITING FOR FC...';return end
  busy=true;changed=false;restoreFailed=false;startProfile=nil;state=label
  status(function(p,armed,count)
   activeProfile=p
   if armed then busy=false;state='DISARM FC FIRST';return end
   startProfile=p;work(count)
  end,function()busy=false;state='STATUS READ ERROR'end)
 end
 local function readPage()
  begin('READING PROFILES...',function(count)
   if total~=count then values={};originals={}end
   total=count;if view==2 and total<=3 then view=1 end;loaded=false
   local last=math.min(first()+2,total)
   for i=first(),last do values[i]=nil;originals[i]=nil end
   local function nextProfile(i,known)
    if i>last then
     restore(function(ok)busy=false;loaded=ok;restoreFailed=not ok;state=ok and'READ COMPLETE' or'ERROR: CHECK ACTIVE PROFILE ON FC'end);return
    end
    state='READING PROFILE '..i
    local function readSelected()
     readGovernor(function(raw)check(i-1,function()
      local v=rpm(raw);if v>50000 then fail('HEADSPEED OUT OF RANGE');return end
      values[i]=v;originals[i]=v;nextProfile(i+1,i-1)
     end)end)
    end
    if known==i-1 then readSelected()else send(210,{i-1},function()check(i-1,readSelected)end,function()fail('PROFILE SELECT ERROR')end)end
   end
   nextProfile(first(),startProfile)
  end)
 end
 local function saveAll()
  if not loaded or not dirty()then return end
  begin('SAVING PROFILES...',function(count)
   if count~=total then fail('PROFILE COUNT CHANGED - READ AGAIN');return end
   local function nextProfile(i)
    if i>total then
     restore(function(ok)
      if not ok then busy=false;loaded=false;values={};originals={};restoreFailed=true;state='NOT SAVED - CHECK ACTIVE PROFILE';return end
      check(startProfile,function()
       send(250,nil,function()
        for j=1,total do originals[j]=values[j]end
        busy=false;state='SAVED TO FC EEPROM'
       end,function()fail('EEPROM SAVE ERROR')end)
      end)
     end);return
    end
    if values[i]==originals[i]then nextProfile(i+1);return end
    selectProfile(i-1,function()
     readGovernor(function(raw)
      if rpm(raw)~=originals[i]then fail('HEADSPEED CHANGED ON FC - READ AGAIN');return end
      check(i-1,function()
       raw[1]=values[i]%256;raw[2]=math.floor(values[i]/256);changed=true
       send(149,raw,function()
        readGovernor(function(actual)
         for j=1,#raw do if actual[j]~=raw[j]then fail('GOVERNOR VERIFY ERROR');return end end
         check(i-1,function()nextProfile(i+1)end)
        end)
       end,function()fail('GOVERNOR WRITE ERROR')end)
      end)
     end)
    end)
   end
   nextProfile(1)
  end)
 end
 local function blocked()return busy or pendingJob~=nil end
 local function gaugeMax(i)return math.min(50000,math.max(rangeMax,math.ceil((values[i]or 0)/1000)*1000))end
 local function endEdit(cancel)
  if edit and cancel and editOriginal~=nil then values[edit]=editOriginal;state=dirty()and'CHANGED / PRESS SAVE'or'READ COMPLETE'end
  edit=nil;editOriginal=nil;drag=nil;dragMax=nil
 end
 local function startEdit(i)
  if not loaded or values[i]==nil or blocked()then return false end
  if edit~=i then endEdit(false);edit=i;editOriginal=values[i]end
  focus=(i-first())*2+1;return true
 end
 function M.open()
  focus=1;view=1;total=6;values={};originals={};step=1;loaded=false;busy=false;pendingJob=nil;activeProfile=nil;restoreFailed=false;lastLive=-1000;lastInput=-1000;endEdit(false);state='NOT READ';readPage()
 end
 function M.tick(event)
  if rf2.mspQueue.linkOffline then activeProfile=nil end
  if (busy or pendingJob)and rf2.mspQueue.linkOffline then busy=false;pendingJob=nil;loaded=false;restoreFailed=true;activeProfile=nil;state='LINK LOST - CHECK ACTIVE PROFILE';endEdit(false)end
  if pendingJob and rf2.mspQueue:isProcessed()then local job=pendingJob;pendingJob=nil;begin(job.label,job.work);return end
  local now=getTime and getTime()or 0
  if event and event~=0 then lastInput=now end
  if not blocked()and ui.ready()and not rf2.mspQueue.linkOffline and rf2.mspQueue:isProcessed()and now-lastLive>=100 and now-lastInput>=20 then
   lastLive=now;status(function(p)activeProfile=p end,function()activeProfile=nil end)
  end
 end
 function M.commit(i,v)
  if blocked()or not loaded or values[i]==nil then return end
  values[i]=math.max(0,math.min(50000,math.floor(v+.5)))
  state=dirty()and'CHANGED / PRESS SAVE'or'READ COMPLETE'
 end
 function M.back()
  if blocked()then return end
  endEdit(false)
  if dirty()and loaded and state~='PRESS BACK AGAIN TO DISCARD'then state='PRESS BACK AGAIN TO DISCARD';return end
  ui.back()
 end
 local function chooseRange()
  local opts={{'3000 RPM',3000},{'4000 RPM',4000},{'5000 RPM',5000},{'6000 RPM',6000},{'7000 RPM',7000}}
  ui.choice('SELECT GAUGE MAX RPM',opts,math.floor(rangeMax/1000)-2,function(v)rangeMax=v end)
 end
 function M.activate(a)
  if blocked()then return end
  local op,i=a.op,a.index
  if op=='gauge'then startEdit(i)
  elseif op=='step'then step=nextStep[step];if not edit then focus=12 end
  elseif op=='number'then endEdit(false);focus=(i-first())*2+2;if loaded and values[i]~=nil then ui.number(i,values[i],0,50000)end
  else
   endEdit(false)
   if op=='read'then focus=7;if not pageDirty()or not loaded then readPage()else state='SAVE OR BACK TO DISCARD FIRST'end
   elseif op=='next'then focus=1;if total>3 then view=3-view;if not pageCached()then readPage()end end
   elseif op=='save'then focus=9;saveAll()
   elseif op=='back'then focus=10;M.back()
   elseif op=='range'then focus=11;chooseRange()end
  end
 end
 local function focusAction()
  if focus<=6 then return {op=focus%2==1 and'gauge'or'number',index=first()+math.floor((focus-1)/2)}end
  return {op=({'read','next','save','back','range','step'})[focus-6]}
 end
 function M.event(e,fast)
  if blocked()then if e==EVT_VIRTUAL_ENTER or e==EVT_VIRTUAL_NEXT or e==EVT_VIRTUAL_PREV then return 0 end;return e end
  if edit then
   if e==EVT_VIRTUAL_NEXT or e==EVT_VIRTUAL_PREV then M.commit(edit,values[edit]+(e==EVT_VIRTUAL_NEXT and 1 or-1)*step);return 0
   elseif e==EVT_VIRTUAL_ENTER then endEdit(false);return 0
   elseif e==EVT_VIRTUAL_EXIT then endEdit(true);return 0 end
  end
  if e==EVT_VIRTUAL_NEXT then focus=focus%12+1;return 0
  elseif e==EVT_VIRTUAL_PREV then focus=(focus-2)%12+1;return 0
  elseif e==EVT_VIRTUAL_ENTER then M.activate(focusAction());return 0 end
  return e
 end
 -- Gauge tap selects an editor without jumping RPM. Only an actual drag moves it.
 -- A fixed maximum is held for the entire drag so the scale never moves under a finger.
 function M.touch(e,x,y)
  if drag and EVT_TOUCH_BREAK and e==EVT_TOUCH_BREAK then drag=nil;dragMax=nil;return true end
  if drag and EVT_TOUCH_SLIDE and e==EVT_TOUCH_SLIDE and x then
   local q=math.max(0,math.min(1,(x-gaugeX)/gaugeWidth));M.commit(drag,math.min(dragMax,math.floor(q*dragMax/step+.5)*step));return true
  end
  if not blocked()and x and y and (e==EVT_TOUCH_FIRST or e==EVT_TOUCH_TAP)and x>=212 and x<=766 and y>=112 and y<396 then
   local row=math.floor((y-112)/96);local i=first()+row
   if row<3 and y-(112+row*96)<88 and startEdit(i)then
    if e==EVT_TOUCH_FIRST then drag=i;dragMax=gaugeMax(i)end
    return true
   end
  end
  return false
 end
 local function action(op,i,delta)return{kind='rpmSetup',op=op,index=i,delta=delta}end
 function M.draw()
  ui.header('RPM SETUP',state)
  ui.txt(20,86,'FULL HEADSPEED [RPM]','muted')
  ui.button('rpmRange','RANGE '..rangeMax,222,62,174,35,focus==11,action('range'))
  ui.txt(406,68,busy and'READING / SAVING'or(activeProfile~=nil and'ACTIVE PROFILE '..(activeProfile+1)or'ACTIVE PROFILE --'),busy and'orange'or(activeProfile~=nil and'green'or'muted'),true)
  ui.button('rpmStep','STEP '..step,619,62,118,35,focus==12 or edit~=nil,action('step'),'orange')
  for r=0,2 do
   local i=first()+r;local y=112+r*96;local live=not busy and activeProfile==i-1;local editing=edit==i;local available=i<=total and values[i]~=nil and (loaded or busy)
   ui.fill(20,y,760,88,'panel');ui.box(20,y,760,88,live and'green'or'line');ui.fill(20,y,5,88,live and'green'or'line')
   ui.txt(32,y+6,'PROFILE '..i,live and'green'or'cyan',true);if live then ui.txt(152,y+8,'LIVE','green')end
   ui.fill(32,y+30,169,50,focus==r*2+2 and'blue'or'panel2');ui.box(32,y+30,169,50,focus==r*2+2 and'cyan'or'line')
   ui.large(38,y+30,available and tostring(values[i])or'----',available and'text'or'muted',157,50)
   ui.hit('rpmNumber'..i,32,y+30,169,50,action('number',i))
   local max=drag==i and dragMax or gaugeMax(i);local gc=editing and'orange'or(focus==r*2+1 and'cyan'or'line')
   ui.box(212,y+9,554,68,gc);ui.fill(gaugeX,y+32,gaugeWidth,8,'line')
   if available then local px=gaugeX+math.floor(values[i]/max*gaugeWidth+.5);ui.fill(gaugeX,y+32,math.max(1,px-gaugeX),8,editing and'orange'or'cyan');ui.fill(px-5,y+21,10,29,editing and'orange'or'cyan')end
   for t=0,4 do local x=gaugeX+t*gaugeWidth/4;ui.fill(math.floor(x),y+42,1,6,'muted');local v=tostring(math.floor(max*t/4));local tx=t==0 and gaugeX or(t==4 and gaugeX+gaugeWidth-#v*8 or math.floor(x-#v*4));ui.txt(tx,y+53,v,'muted')end
   ui.hit('rpmGauge'..i,212,y+9,554,68,action('gauge',i))
  end
  ui.button('rpmRead','READ FC',20,405,148,38,focus==7,action('read'))
  ui.button('rpmNext',view==1 and'NEXT >  1/2'or'< PREV  2/2',178,405,174,38,focus==8,action('next'))
  ui.button('rpmSave','SAVE',440,405,156,38,focus==9,action('save'))
  ui.button('rpmBack','< HOME',606,405,174,38,focus==10,action('back'))
  ui.footer('STEP: 1/5/10/50/100   Roller: adjust   RPM: keypad')
 end
 return M
end
