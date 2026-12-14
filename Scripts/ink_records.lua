-- 只在游戏线程上读取当前内存快照。不加载槽位、不保存、不输出原始 JSON。
local U = require('ue_observe')
local R = {}

-- 只解析目标对象。根层的背包、场景等大块在 C 中跳过，不复制到 Lua 表。
-- 快速跳过遇到字符串内不配对的括号时，改用识别引号和转义符的扫描。
local function decode(raw, fast)
    local i=1
    local function peek()
        i=raw:match('^%s*()',i)
        return raw:sub(i,i)
    end
    local function quoted(key)
        local start=i+1
        i=start
        while true do
            local j=assert(raw:find('["\\]',i))
            if raw:byte(j)==34 then
                i=j+1
                if key then return raw:sub(start,j-1) end
                return false
            end
            i=j+2
        end
    end
    local function value(depth,keep)
        assert(depth<=32)
        local c=peek()
        if c=='"' then return quoted(false) end
        if c~='{' and c~='[' then
            local atom,stop=raw:match('^([^%s,%]%}]+)()',i)
            assert(atom and (tonumber(atom) or atom=='true' or atom=='false' or atom=='null'))
            i=stop
            return tonumber(atom) or false
        end
        local object=c=='{'
        local close=object and '}' or ']'
        if fast and not keep then
            local _,last=raw:find(object and '^%b{}' or '^%b[]',i)
            assert(last)
            i=last+1
            return false
        end
        local out=keep and object and {} or false
        i=i+1
        if peek()~=close then
            while true do
                local k
                if object then
                    assert(peek()=='"')
                    k=quoted(true)
                    assert(peek()==':')
                    i=i+1
                end
                local want=out and (depth==0 and (k=='PBZGameSystem' or k=='BossRecord') or depth>0)
                local item=value(depth+1,want)
                if want then
                    assert(out[k]==nil)
                    out[k]=item
                end
                local sep=peek()
                if sep==close then break end
                assert(sep==',')
                i=i+1
            end
        end
        i=i+1
        return out
    end
    assert(peek()=='{')
    local root=value(0,true)
    assert(peek()=='')
    return root
end

local function uint(n)
    return type(n)=='number' and n>=0 and n<=2147483647 and n%1==0
end

function R.parse(raw,cycle,difficulty)
    if type(raw)~='string' or #raw==0 or #raw>16*1024*1024 then return nil,'size' end
    local ok,root=pcall(decode,raw,true)
    if not ok then ok,root=pcall(decode,raw,false) end
    if not ok then return nil,'json' end
    if type(root.BossRecord)~='table' then return nil,'no-boss-record' end
    local sys=root.PBZGameSystem
    if type(sys)=='table' then
        if cycle==nil then cycle=sys.CycleCount end
        if difficulty==nil then difficulty=sys.DifficultModeByte end
        if (sys.CycleCount~=nil and sys.CycleCount~=cycle) or
           (sys.DifficultModeByte~=nil and sys.DifficultModeByte~=difficulty) then
            return nil,'scope-mismatch'
        end
    end
    if not uint(cycle) or not uint(difficulty) or difficulty>4 then return nil,'scope' end
    local key=('%d_%d'):format(cycle,difficulty)
    local rows={}
    for id,boss in pairs(root.BossRecord) do
        if id:match('^BP_Monster_[%w_]+$') then
            local records=type(boss)=='table' and boss.Records
            if type(records)~='table' then
                rows[id]=false -- 结构未知，不能当成从未遭遇。
            elseif records[key]~=nil then
                local row=records[key]
                rows[id]=false
                if type(row)=='table' then
                    local attempts,kills,best=row.AttemptCount,row.KillCount,row.BestTimeMs
                    if kills==nil then kills=0 end
                    if uint(attempts) and uint(kills) and kills<=attempts then
                        rows[id]={attempts=attempts,kills=kills,
                            best=kills>0 and uint(best) and best>0 and best or nil}
                    end
                end
            end
        end
    end
    return {key=key,rows=rows}
end

local function subsystem(world,name,instance)
    local ok,obj=pcall(function()
        local lib=StaticFindObject('/Script/Engine.Default__SubsystemBlueprintLibrary')
        local class=StaticFindObject('/Script/ProjectPBZ.'..name)
        if not U.valid(lib) or not U.valid(class) then return end
        if instance then return lib:GetGameInstanceSubsystem(world,class) end
        return lib:GetWorldSubsystem(world,class)
    end)
    if ok and U.valid(obj) then return obj end
    local found,v=pcall(FindFirstOf,name)
    if not found or not U.valid(v) then return end
    local owner=world
    if instance then
        owner=U.field(world,'OwningGameInstance')
        if not U.valid(owner) then
            local lib=StaticFindObject('/Script/Engine.Default__GameplayStatics')
            if not U.valid(lib) then return end
            owner=lib:GetGameInstance(world)
        end
    end
    if U.inWorld(v,owner) then return v end
end
local function numberFrom(game,method)
    if game then
        local ok,v=pcall(function() return U.unwrap(game[method](game)) end)
        if ok and type(v)=='number' then return v end
    end
end

-- 调用者用 pcall 隔离各版本 UE4SS 的反射差异。返回值只含普通 Lua 数据。
function R.read(world)
    local save=subsystem(world,'PBZSaveLoadSubsystem',true)
    if not save then return nil,'no-subsystem' end
    local game=subsystem(world,'PBZGameSystem',false)
    local cycle=numberFrom(game,'GetCycleCount')
    local difficulty=numberFrom(game,'GetDifficultModeByte')
    local s=U.unwrap(save:SaveJsonObjectToString())
    if s and type(s)~='string' then s=s:ToString() end
    return R.parse(s,cycle,difficulty)
end
return R
