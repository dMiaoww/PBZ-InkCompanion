# 影随 · 阿墨

**《影之刃零》Steam 单人版的会说话跟宠** · v0.2.0 测试版

> 「先顾着你自己！欠我的那顿饭，可不许赖。」

`Ctrl + F6` 叫来一只嘴贫、护短的犬。它用游戏里的随从 AI 跟着你，接敌后能帮忙打怪和打 Boss。平常它会嫌你跑太快，绕回老地方会拿你打趣，受重创时会先提醒你保命。

这是 [PhantomGladiator v0.40.30](https://github.com/LingYi-Liang/PhantomGladiator/releases/tag/v0.40.30) 的非官方扩展。**只安装本仓库不能运行**。无需麻将 Mod。召唤、寻路、阵营、招式与伤害由 PhantomGladiator 和游戏负责。本扩展增加犬类召唤与召回、战况识别、中文对白、字幕和可选的本机朗读。包里没有游戏资源、加载器 DLL 或第三方角色配音。

**验证范围**　已在 Lua 5.4 下使用模拟游戏对象运行离线检查。还未在 Windows 真机上运行安装器、实际游戏、字幕或语音。普通犬的实际寻路、对各 Boss 造成的伤害、转阶段及结算仍需实测。上游标注的目标版本为 Windows 10/11 x64、Steam 1.0304629（Build 26936481）。更新后的游戏可能不兼容。先备份存档和现有 Mod，优先在非关键存档的普通场景测试。

## 阿墨记得你打过谁

v0.2.0 新增 26 句 Boss 战绩对白，默认开启。阿墨根据当前游戏里同一个 Boss、同一周目和同一难度的记录选词。无需联网、额外服务或 API Key。

| 触发条件 | 可能听到的台词 |
| --- | --- |
| 初遇或暂时没有这一条记录 | 这家伙瞧着不好惹。你先上……哎，等等我！ |
| 还没打赢，估算失败 3 到 9 次 | 这地方咱俩是不是来过？得，连门槛都认得我了。 |
| 还没打赢，估算失败 10 到 19 次 | 要不咱俩在这儿置办套宅子？来回跑也怪累的。 |
| 还没打赢，估算失败至少 20 次 | 行了，不逗你了。今儿你打到什么时候，我就陪到什么时候。 |
| 以前赢过，再次交手 | 你都赢过他了，这回可别光顾着耍帅。 |
| 多次尝试后首次获胜 | 过了，真过了！方才还想了句损你的话，忘了，全忘了。 |
| 新增一次击败且刷新了已有的最快用时 | 嚯，比咱俩最快那回还利索！ |

**怎么判断**　从游戏提供的内存快照中取 `BossRecord`，以 `AttemptCount − KillCount` 估算失败次数。1 到 2 次沿用普通战斗台词。游戏何时把本次挑战计入、退出是否计数仍待实测，因此不报精确死亡数。已击败过的对手用再战台词。低血量提醒优先。

**战后确认**　入战读取一次，脱战满 9 个游戏秒后核对，若同一范围内未确认结果，通常在 2 秒后补查一次。只比较最后识别到的 Boss 条目，保留 `_P2` 等阶段后缀。击败数恰好增加 1 且挑战数不变或加 1 才庆祝。最快用时 `BestTimeMs` 必须有正的旧值且新值更低才算破纪录。多阶段战中，游戏若单独结算某一阶段，台词也可能对应该阶段。缺数据、换地图或结算过晚时，可能只听到普通对白。

**隐私与开关**　扩展不载入或改写存档文件，不调用 Steam 或小黑盒。解析后仅暂存本场对比所需的战绩数字和标识，不建立历史文件。可在已安装的 `Scripts/ink_settings.lua` 中设置 `bossHistory = false` 并重启，完全跳过读取。若进出 Boss 战时出现卡顿，也可用这个开关对照。

## 从 v0.1.0 升级

先退出游戏、助手和语音窗口，备份自行编辑过的配置或对白。双击 **Uninstall.cmd** 卸载旧版，再双击新版 **Install.cmd** 安装。已修改的文件会保留，如有同名冲突，先把这些文件移到模组目录外。升级后把个人设置填入新版文件，保留新增的台词组。

## 第一次使用

1. 在 Steam 里打开《影之刃零》的本地文件目录。用[上游指定版本的助手](https://github.com/LingYi-Liang/PhantomGladiator/releases/tag/v0.40.30)按提示装好 PhantomGladiator 和适配的 UE4SS。已有其他加载器时先核对兼容性。启动游戏，读档进入可自由活动的区域，确认助手显示已连接。完全退出游戏和助手。
2. 把本包解压到游戏目录之外的普通文件夹。双击 **Install.cmd**，选择游戏根目录 **PBZ**。也可以选游戏内的 **PhantomGladiator** 模组目录。安装器核对上游版本和三个接入位置，备份原入口后添加扩展。不要选择桌面助手的下载目录。
3. 默认已开启字幕。需要听到声音时，打开**游戏目录**下的 `platform\steam\ue4ss\Mods\PhantomGladiator\Voice\StartVoice.cmd`，保留窗口。按 **T** 试听，按 **Q** 退出。使用本机 Windows System.Speech 中文语音，无需网络、API Key 或麦克风。没有可用的中文语音时仍能用字幕。更多设置见 [语音说明](Voice/README.txt)。
4. 再启动游戏和助手，进入开阔、可控制的场景，确认助手关闭召唤排队模式。按 **Ctrl + F6** 一次。见到犬并听到或看到招呼后，先走一段路，再靠近一只普通敌人测试助战。

## 操作

| 按键 | 效果 |
| --- | --- |
| Ctrl + F6 | 无普通犬时召一只。已经有犬时召回原来的犬，两次请求至少间隔 3 个游戏秒。 |
| Ctrl + F7 | 探索时搭话。等它说完，30 秒内再按一次听下半段。战斗时给短回应。 |
| Ctrl + F8 | 关闭或恢复对白与朗读。跟随与战斗仍由助手管理。 |
| 助手的随从页 | 解散、调整随从行为或数值。不要选「和平」或待命来测试参战。 |

- **探索**　111 句原创台词中有 6 段两轮小故事。常规闲聊间隔随机为 65 到 105 个游戏秒。赶路、爬高、绕回原地、停留与走散各有台词。走散和战斗等事件有自己的触发条件。
- **战斗**　按双方的仇恨列表和随从当前目标判断接敌。优先提醒玩家生命降至 30% 或以下。战斗中短时间损失至少 25% 最大生命也会提醒。识别到 Boss、共同目标、随从挂彩或 Boss 残血时有单独台词。目标消失 9 秒后才考虑收尾，避免把换阶段当作通关。随从可能转向小怪或被地形阻挡，不能保证特定 Boss 全程受击。
- **剧情和传送**　检测到暂停、观战、转场或过场时会尝试停播。个别剧情可能识别不到，可用 Ctrl + F8。换地图或读档后若随从消失，重新按 Ctrl + F6。已倒下或待命的犬仍在名单时，先在助手中恢复或解散它。
- **换搭档**　在游戏目录的 `PhantomGladiator\Scripts\ink_settings.lua` 将 `dogOnly` 改为 `false` 并重启，先用助手把你喜欢的一名单位以「随从」阵营召出。此时扩展会绑定第一名合适的存活随从，Ctrl + F6 也会召回它。无可用随从时首次召唤仍为普通犬。默认只绑定直接召唤的普通犬，忽略其他随从和它们的召唤物。
- **个性化**　同一设置文件可改字幕称呼、字号、高度、闲聊间隔和提醒血线。改对白请编辑 `ink_lines.lua` 并保存为 UTF-8。使用预写对白和本机合成音，不接收玩家语音或自由文本。台词不会改变同伴的战斗行为。

## 卸载与排错

- **先卸载扩展，再升级或修复上游助手。** 退出游戏、助手和语音窗口，双击本包的 **Uninstall.cmd**，选择相同目录。原始入口保存在 `PhantomGladiator\InkCompanion.backup\main.lua.original`。卸载器按校验值恢复入口并移除未改动的扩展文件。编辑过的扩展文件和最后一条本地语音记录 `Scripts\ink_voice.tsv` 可能保留。重装遇到同名冲突时，把自己改过的文件另存再移走。入口已被其他程序更新时不要拿旧版备份覆盖新版。
- **无响应**　查看游戏内 `PhantomGladiator\Runtime\run-*.log` 的最新文件，查找 `[Ink]`。启动日志应有「影随 v0.2.0 已启动」，成功召唤后有「已绑定一名存活随从」。如果组合键已占用，先在助手或其他模组里解除冲突，再重启。可在助手里直接按「随从」阵营召唤一只普通「狂犬」验证。扩展不会自动清理其他模组。
- **核对战绩**　设置 `debug = true` 并重启。找有历史记录的 Boss，检查日志中的 `[Ink] record enter` 和 `[Ink] record exit`。例如 `0_2 attempts=10 kills=0 bestMs=nil` 表示第一周目、难度编号 2，已记录 10 次挑战、未击败。重试对比入场数字，打赢后确认击败数加 1。`no-id` 表示未匹配到类名，`no-row` 表示该条目为空，`scope-mismatch` 表示内存数据与当前周目或难度不符，`no-boss-record` 表示快照没有战绩区。排错只需提供相关的 `[Ink]` 行，无需发送存档。
- **有字幕没声音**　从已安装的 Voice 目录启动语音窗口，先按 T 试听，再回游戏按 Ctrl + F7。只播放启动后的新消息。未检测到合适的中文桌面语音、目录不可写或系统限制脚本时可以仅用字幕。
- **有犬没字幕**　确认没有静音。查看日志是否有「字幕控件与文本已读回」。原生控件不可用时仍可使用语音和日志。打开 `debug = true` 可记录探索、普通战斗和 Boss 战之间的切换。
- **第一次测试 Boss**　选择能重试的存档。先观察它是否进入战场、是否对同一目标出招，再看攻击能否正常扣血、Boss 能否正常转阶段或结算。遇到异常先解散随从。反馈时附上游戏 Build、助手版本、目标名和最近的 `[Ink]` 与 `[Companion]` 日志即可，可删去私人路径。

## 手动安装备选

如果系统策略限制脚本，可以手工装字幕与随从功能。保留系统安全设置。以下操作只针对 PhantomGladiator v0.40.30。手动安装和自动安装二选一。

关闭游戏与助手，在游戏的 `platform\steam\ue4ss\Mods\PhantomGladiator` 目录，将 `Scripts/main.lua` 原样备份到模组目录外。把本包 Scripts 中的 7 个 `ink_*.lua` 复制到该 Scripts 文件夹。遇到同名冲突先停下，另存原文件并确认版本。需要语音时把 Voice 文件夹放到与 Scripts 同级的位置。用 UTF-8 文本编辑器打开原 main.lua，确认含有 `local BUILD = "v0.40.30"`。找到下表各自唯一的一行，将对应文本片段完整插入紧接着的下一行，保留原行。找不到或有多处匹配时不要修改。

| 原行 | 插入的内容 |
| --- | --- |
| `if companionBars then step('companionBars',function()companionBars:sync(tickMembers)end) end` | [patch/tick.txt](patch/tick.txt) |
| `keyPoll:start()` | [patch/start.txt](patch/start.txt) |
| `stop('clockHUD',clockHUD)` | [patch/stop.txt](patch/stop.txt) |

手动卸载时先退出游戏和助手，确认上游版本未变化并且没有其他修改，再还原手工备份，移走此次添加的文件。自动卸载器仅管理它自己建立的安装清单。

## 开发与来源

在解压目录运行 `lua tests/run.lua` 可复现 Lua 模拟测试。它会载入三个实际接入片段、上游按键和对象辅助模块，在内存里模拟地图、角色、语音消息和 HUD。Windows 上可另运行 `Voice\InkVoice.ps1 -SelfTest` 检查消息解析。测试无需游戏数据。脚本没有写存档的接口，但正常游戏中的战斗和进度仍可能触发原生自动保存。

- 依据 [PhantomGladiator 源码 v0.40.30](https://github.com/LingYi-Liang/PhantomGladiator/tree/v0.40.30/Mods/PhantomGladiator/Scripts)。跟随与友方参战使用其中的 companion 模块，普通犬类路径依据 escorts 模块。字幕模块参考并改写 battle_clock_hud.lua。tests/upstream 仅用于离线测试。相关源码遵循 [上游 MIT 许可](LICENSE-PhantomGladiator.txt)，版权归 LingYi-Liang。
- 过场判据参考 [PBZ-SDK 的接口记录](https://github.com/Araykal/PBZ-SDK)和 [PhantomPact 的过场检测](https://github.com/yhsharaf/PhantomPact/blob/3841cfa9ea40efcfcb708985374777194aca013a/mod/PBZCoop/Scripts/playlog.lua#L429-L452)。不同游戏版本可能改变这些接口。
- 战绩读取参考 [UE4SS 中的内存 JSON 接口](https://github.com/shilover/PBZ_MP/blob/4f0db199c028368367ad4c63b92c4b8d5ab447ea/mod/PBZ_MP/mods/royale/pbz_royale_save.lua#L279-L282)、[SaveSmith 的难度键](https://github.com/gundamff/SaveSmith/blob/72c2b3649d71a60e73efb4cdfad3454f9f6eeafa/src/games/phantom-blade-zero/catalog/SOURCE.md#L155-L162)和[战绩算法](https://github.com/gundamff/SaveSmith/blob/72c2b3649d71a60e73efb4cdfad3454f9f6eeafa/src/games/phantom-blade-zero/model/bossRecords.ts#L202-L230)。目标游戏版本的快照内容与刷新时点仍需实机确认。
- 本扩展与游戏开发商、上游作者无隶属关系。所有模型与动画均由本地游戏提供。
