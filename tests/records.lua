-- Pure Lua fixtures only. No access to player files or the game.
return function(check)
    local R=require('ink_records')
    local name='BP_Monster_Name'
    local multi=[=[
    {
      "PBZGameSystem": {
        "CycleCount": 0,
        "DifficultModeByte": 2
      },
      "BossRecord": {
        "BP_Monster_Name": {
          "Records": {
            "0_1": {"AttemptCount":51, "KillCount":4},
            "1_2": {"AttemptCount":89, "KillCount":3},
            "0_2": {
              "BestTimeMs": 134000,
              "KillCount": 1,
              "AttemptCount": 12
            }
          }
        },
        "BP_Monster_Name_P2": {
          "Records": {"0_2": {"AttemptCount":3}}
        },
        "BP_Monster_Other": {
          "Records": {"2_1": {"AttemptCount":57}}
        },
        "BP_Monster_Empty": {"Records": {}}
      }
    }
    ]=]
    local function row(snap,who)
        return snap and snap.rows and snap.rows[who or name]
    end
    local s=R.parse(multi)
    local a,b=row(s),row(s,name..'_P2')
    check('records: indented JSON, saved cycle and difficulty',s and s.key=='0_2')
    check('records: attempts, kills, best milliseconds',a and a.attempts==12 and a.kills==1 and a.best==134000)
    check('records: phases stay separate, missing kills and time',b and b.attempts==3 and b.kills==0 and b.best==nil)
    check('records: omit empty and unmatched records',row(s,'BP_Monster_Empty')==nil and row(s,'BP_Monster_Other')==nil)
    local explicit=row(R.parse(multi,0,2))
    check('records: matching runtime context',explicit and explicit.attempts==12)
    check('records: reject mismatched live cycle',R.parse(multi,1,2)==nil)
    check('records: reject mismatched live difficulty',R.parse(multi,0,1)==nil)
    local nextCycle=R.parse((multi:gsub('"CycleCount": 0','"CycleCount": 1')))
    local altLevel=R.parse((multi:gsub('"DifficultModeByte": 2','"DifficultModeByte": 1')))
    check('records: isolate new cycle',row(nextCycle) and row(nextCycle).attempts==89 and row(nextCycle,name..'_P2')==nil)
    check('records: isolate new difficulty',row(altLevel) and row(altLevel).attempts==51 and row(altLevel).best==nil)

    local head='{"PBZGameSystem":{"CycleCount":0,"DifficultModeByte":2}'
    local function document(fields)
        return head..',"BossRecord":{'..fields..'}}'
    end
    local empty=R.parse(document(''))
    check('records: empty BossRecord is a valid snapshot',empty and empty.key=='0_2' and type(empty.rows)=='table' and next(empty.rows)==nil)
    check('records: missing BossRecord is not an empty snapshot',R.parse(head..'}')==nil)
    local misleading=[=["Title":"{\"BossRecord\":{\"Fake\":{}}} }\\\" { \n 世界","Notes":["} {",null,false,{"x":"["}],]=]
    local noisy=R.parse('{'..misleading..multi:match('^%s*{(.*)$'))
    check('records: skip escaped braces, quotes and arrays',row(noisy) and row(noisy).attempts==12 and row(noisy,'Fake')==nil)
    local function invalid(number)
        local text=document('"BP_Monster_Name":{"Records":{"0_2":{"AttemptCount":'..number..'}}}')
        return type(row(R.parse(text)))~='table'
    end
    check('records: reject negative and fractional attempts',invalid('-1') and invalid('1.5'))
    check('records: reject non-numeric and overflowing attempts',invalid('"oops"') and invalid('1e999'))
    check('records: reject truncated JSON',R.parse(multi:match('^(.*)}%s*$'))==nil and R.parse('{"BossRecord":"unterminated')==nil)
    check('records: reject trailing garbage',R.parse(multi..' extra')==nil)
    -- Simulate an unrelated large inventory before the section and many distinct bosses.
    local many={}
    for i=1,240 do
        many[i]=('"BP_Monster_Test%d":{"Records":{"0_2":{"AttemptCount":%d},"0_1":{"AttemptCount":999}}}'):format(i,i)
    end
    local long='{"Inventory":"'..string.rep('0123456789ABCDEF',8192)..'",'..document(table.concat(many,',\r\n')):sub(2)
    local big=R.parse(long)
    local first,final=row(big,'BP_Monster_Test1'),row(big,'BP_Monster_Test240')
    check('records: large snapshot and CRLF delimiters',first and first.attempts==1 and final and final.attempts==240)
end
