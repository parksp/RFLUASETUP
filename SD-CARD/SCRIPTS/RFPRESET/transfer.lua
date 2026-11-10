-- Portable fields only; layout compatibility still checked by the engine.
local allowed={[10]=true,[12]=true,[14]=true,[32]=true,[34]=true,[42]=true,[50]=true,[64]=true,[66]=true,[73]=true,[75]=true,[92]=true,[94]=true,[111]=true,[112]=true,[120]=true,[131]=true,[142]=true,[146]=true,[148]=true,[154]=true,[156]=true,[16384]=true,[170]=true,[172]=true}
local function same(a,b)
 if not a or not b or #a~=#b then return false end
 for i=1,#a do if a[i]~=b[i] then return false end end return true
end
-- Schemas1..3 of this project only captured the guarded NEXUS_XR/F7C5/RDMS board.
-- This is legacy provenance, not a guess from the aircraft name or the new target.
local legacyBoardKey='STM32F7X2|NEXUS_XR|F7C5|RDMS'
local function prepare(model,target)
 local out={} for k,v in pairs(model)do out[k]=v end
 out.transfer=not same(model.savedUID,target.uid)
 out.sourceBoardKey=model.sourceBoardKey
 if not out.sourceBoardKey and model.schema==3 and model.savedUID then out.sourceBoardKey=legacyBoardKey end
 out.sourceBoardName=model.sourceBoardName
 if not out.sourceBoardName and model.schema==3 and model.savedUID then out.sourceBoardName='NEXUS_XR' end
 out.sameModel=out.transfer and out.sourceBoardName~=nil and out.sourceBoardName==target.boardName
 out.targetUID=target.uid;out.targetBoard=target.board;out.jobs={};out.excluded=0;out.excludedLabels={}
 for _,g in ipairs(model.jobs)do
  if not out.transfer or out.sameModel or allowed[g.read] then out.jobs[#out.jobs+1]=g
  else out.excluded=out.excluded+1;out.excludedLabels[#out.excludedLabels+1]=g.label end
 end
 return out
end
return {prepare=prepare,allowed=allowed}
