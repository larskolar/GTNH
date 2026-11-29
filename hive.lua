local c=require('component')
local computer=require('computer')
local event=require('event')
local unicode=require('unicode')
local serialization=require('serialization')
local t,g=c.transposer,c.gpu
local args={...}
local sector=(args[1] or 'NORMAL'):upper()
local colors={NORMAL=0xFFFFFF,ICY=0x85DFFF,COLD=0x729CEB,WARM=0xF2CF63,HOT=0xFF9944,HELLISH=0xFF5555}
assert(colors[sector],'Unknown sector')
local accent=colors[sector]
local input,output=tonumber(args[2]) or 3,tonumber(args[3]) or 5
assert(input~=output,'Input and output must differ')
local path='/home/hive-'..sector:lower()..'.dat'
local totals,labels,history={},{},{}
local f=io.open(path,'r')
if f then local ok,d=pcall(serialization.unserialize,f:read('*a')); f:close(); if ok and type(d)=='table' then totals=d.totals or {}; labels=d.labels or {} end end
local saveError=false
local function save()
 local file=io.open(path..'.tmp','w'); if not file then saveError=true; return end
 local ok=file:write(serialization.serialize({totals=totals,labels=labels})); file:close()
 if ok then
  local fs=require('filesystem')
  if fs.exists(path..'.bak') then fs.remove(path..'.bak') end
  if fs.exists(path) and not fs.rename(path,path..'.bak') then saveError=true; return end
  if not fs.rename(path..'.tmp',path) then if fs.exists(path..'.bak') then fs.rename(path..'.bak',path) end; saveError=true; return end
  saveError=false
 else saveError=true end
end
assert(t.getInventorySize(input),'Input chest missing')
assert(t.getInventorySize(output),'Output chest missing')
local mw,mh=g.maxResolution()
local w=math.min(mw, math.max(60, math.floor(tonumber(args[4]) or 80)))
local h=math.min(mh, math.max(20, math.floor(tonumber(args[5]) or 25)))
g.setResolution(w,h)
assert(w>=60 and h>=20,'Screen resolution too small')
local bg,muted,green,red=0x10151C,0x8795A5,0x65E6A4,0xFF6868
local start=computer.uptime(); local lastSave=start; local page=1
local function put(x,y,s,col,b)
 if y<1 or y>h or x>w then return end
 g.setBackground(b or bg); g.setForeground(col or accent)
 g.set(x,y,unicode.sub(tostring(s),1,w-x+1))
end
local function bar(y) g.setBackground(0x26313D); g.fill(1,y,w,1,' ') end
local function fmt(n) return string.format('%.1f',n) end
local function scan()
 local batch,blocked={},false
 for slot=1,t.getInventorySize(input) do
  local item=t.getStackInSlot(input,slot)
  if item and item.size>0 then
   local key=(item.name or '?')..':'..tostring(item.damage or 0)..':'..(item.label or '')
   local n=t.transferItem(input,output,item.size,slot) or 0
   if n>0 then labels[key]=item.label or item.name; totals[key]=(totals[key] or 0)+n; batch[key]=(batch[key] or 0)+n end
   if n<item.size then blocked=true end
  end
 end
 history[#history+1]={time=computer.uptime(),items=batch}
 return blocked
end
local function draw(blocked)
 local now=computer.uptime(); local r={}; local sum,total=0,0
 while history[1] and history[1].time<=now-300 do table.remove(history,1) end
 local window=math.max(1,math.min(300,now-start))
 for _,e in ipairs(history) do for k,n in pairs(e.items) do r[k]=(r[k] or 0)+n*60/window end end
 local names={}; for k,n in pairs(totals) do names[#names+1]=k; total=total+n; sum=sum+(r[k] or 0) end
 table.sort(names,function(a,b) if (r[a] or 0)==(r[b] or 0) then return a<b end return (r[a] or 0)>(r[b] or 0) end)
 g.setBackground(bg); g.fill(1,1,w,h,' ')
 bar(1); put(3,1,'H I V E   /   C O N T R O L   S Y S T E M',accent,0x26313D)
 put(3,3,sector..' SECTOR',accent); put(math.floor(w*.65),3,blocked and 'OUTPUT BLOCKED' or 'TRANSFER ONLINE',blocked and red or green)
 put(3,5,'ITEMS / MIN',muted); put(math.floor(w*.35),5,'ITEMS / HOUR (EST)',muted); put(math.floor(w*.70),5,'LIFETIME OUTPUT',muted)
 put(3,6,fmt(sum),accent); put(math.floor(w*.35),6,fmt(sum*60),accent); put(math.floor(w*.70),6,total,accent)
 bar(8); local rx=math.floor(w*.55); local tx=math.floor(w*.77)
 put(3,9,'RESOURCE',muted); put(rx,9,'/MIN',muted); put(tx,9,'TOTAL',muted)
 local rows=math.max(1,h-15); local pages=math.max(1,math.ceil(#names/rows)); page=math.min(page,pages)
 for i=(page-1)*rows+1,math.min(page*rows,#names) do
  local k=names[i]; local y=10+i-(page-1)*rows
  put(3,y,unicode.sub(labels[k] or k,1,rx-5),accent); put(rx,y,fmt(r[k] or 0),green); put(tx,y,totals[k],accent)
 end
 if #names==0 then put(3,12,'Waiting for output from your hives...',muted) end
 bar(h-4); put(3,h-3,'5 MIN ROLLING RATE  |  '..(window<300 and 'WARMING UP' or 'LIVE'),muted)
 put(3,h-2,'Page '..page..'/'..pages..'   Left/Right: page   Q: quit',muted)
 put(3,h-1,saveError and 'WARNING: STATISTICS SAVE FAILED' or ('HCS 2.1  |  Input '..input..' > Output '..output..'  |  Runtime '..math.floor((now-start)/60)..' min'),saveError and red or muted)
end
while true do
 local blocked=scan()
 if computer.uptime()-lastSave>=30 then save(); lastSave=computer.uptime() end
 draw(blocked)
 local deadline=computer.uptime()+3
 repeat
  local e,_,char,code=event.pull(math.max(0,deadline-computer.uptime()),'key_down')
  if e then if char==113 or char==81 then save(); g.setBackground(0); g.setForeground(0xFFFFFF); require('term').clear(); return end
   if code==203 then page=math.max(1,page-1) elseif code==205 then page=page+1 end
  end
 until computer.uptime()>=deadline
end
