-- Selection changes only the model used for FC apply, never SD snapshot ordering.
local categories={
    {label="Servos",reads={120}},
    {label="Mixer",reads={170,42,172}},
    {label="Motor and gear ratios",reads={131}},
    {label="ESC connection",reads={123}},
    {label="Governor",reads={142,148}},
    {label="PID and feedforward",reads={112,94}},
    {label="Rates",reads={111}},
    {label="Rescue (all PID profiles)",reads={146}},
    {label="Gyro and sensors",reads={92,154,96,38,126}},
    {label="Level trims",reads={240}},
    {label="Receiver and failsafe",reads={44,64,66,75,50}},
    {label="Modes",reads={34}},
    {label="Adjustments",reads={156}},
    {label="Telemetry",reads={73}},
    {label="Battery and fuel",reads={32,16384}},
    {label="Serial ports and features",reads={54,36}},
    {label="Logs and radio parameters",reads={80,14,12}},
    {label="Aircraft name",reads={10}},
}
local lookup={}
for i,c in ipairs(categories) do for _,cmd in ipairs(c.reads) do assert(not lookup[cmd],"Duplicate settings category");lookup[cmd]=i end end
local function setAll(enabled,value) for i=1,#categories do enabled[i]=value==true end end
local function select(model,enabled)
    local selected={}
    for k,v in pairs(model) do selected[k]=v end
    selected.jobs={}
    for _,g in ipairs(model.jobs) do
        local index=assert(lookup[g.read],"Settings category missing: "..g.label)
        if enabled[index] then selected.jobs[#selected.jobs+1]=g end
    end
    return selected
end
return {categories=categories,setAll=setAll,select=select}
