-- 修改游戏内 Scripts 中的这一份，保存为 UTF-8，重启游戏。
return {
    name = "阿墨",             -- 字幕中使用的称呼，不修改角色模型或原名
    dogOnly = true,            -- true 只给普通犬配音并召回。false 可绑定你在助手中另选的随从
    subtitles = true,          -- 游戏内字幕
    voice = true,              -- 写入一条本机语音消息。朗读需要另开 StartVoice.cmd
    hotkeys = true,            -- Ctrl+F6 召唤或召回，Ctrl+F7 搭话，Ctrl+F8 静音或恢复。已占用的组合会跳过
    ambientMin = 65,           -- 随机闲聊间隔下限，单位为游戏秒
    ambientMax = 105,          -- 随机闲聊间隔上限
    lowHealth = 0.30,          -- 玩家生命比例提醒线
    font = 26,                 -- 字号，宽度不够时会自动缩小
    height = 0.76,             -- 字幕中心距屏幕顶端的比例
    debug = false,             -- true 会把敌人类型变化写到 PhantomGladiator 运行日志
}
