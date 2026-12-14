-- 每场只保存一份入战基线。台词里不报具体死亡次数，游戏可能已经算入本次挑战。
local H = {}
local function row(snap,id)
    if not snap or not id then return nil end
    return snap.rows[id]
end

function H.opening(before,id)
    local r=row(before,id)
    if not before or not id or r==false then return end
    if not r or r.attempts==0 then return 'first' end
    -- 只有累计数据，无法从中分辨上次通关之后连败了几次。
    if r.kills>0 then return 'rematch' end
    local losses=r.attempts-r.kills
    if losses>=20 then return 'standBy' end
    if losses>=10 then return 'oldFriends' end
    if losses>=3 then return 'retry' end
    -- 1 可能是本场刚记入的一次尝试，保留原本的 Boss / 集火台词。
end

function H.outcome(before,after,id)
    if not before or not after or before.key~=after.key then return end
    local old,new=row(before,id),row(after,id)
    if old==false or not new then return end
    -- 首次打赢时，开场可能还没有这一行。只承认对应条目新增加的一次击败。
    local kills=old and old.kills or 0
    local delta=new.attempts-(old and old.attempts or 0)
    if new.kills~=kills+1 or delta<0 or delta>1 then return end
    if old and old.best and new.best and new.best<old.best then return 'faster' end
    if kills==0 and old and old.attempts>=3 then return 'hardWon' end
    return 'won'
end
return H
