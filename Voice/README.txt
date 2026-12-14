离线中文语音（可选）

将 Voice 文件夹与 Scripts 放在同一级。双击 StartVoice.cmd 保留窗口，在这个窗口按 T 试听、按 Q 退出。游戏关闭后请手动退出语音窗口。

程序只读取相邻 Scripts 文件夹下的 ink_voice.tsv。先启动语音助手，然后在游戏里触发新台词。启动时已有的台词不会补读。新台词会打断旧台词，空消息会停播。语音来自 Windows 本地 System.Speech，不需要账号、麦克风或联网。

若提示无中文声音，可使用字幕。部分 Windows 语音包只供系统朗读器使用，传统桌面程序可能无法读取。如果系统策略阻止运行，请保留系统策略，直接使用字幕。

可选调节
在此文件夹打开 Windows PowerShell 5.1。按窗口列出的声音名替换示例名称。
.\InkVoice.ps1 -VoiceName "Microsoft Huihui Desktop" -Rate 0 -Volume 82
语速范围 -10 到 10，音量范围 0 到 100。可省略声音名称，默认优先选用普通话。

开发者自测
.\InkVoice.ps1 -SelfTest
该命令仅验证消息解析、防重复与停止标记，不播放语音。
