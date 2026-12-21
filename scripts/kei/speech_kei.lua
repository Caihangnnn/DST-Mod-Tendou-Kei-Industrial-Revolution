-- Kei's character-specific speech.
-- Keep the original speech table as a fallback so new DST contexts remain safe.

local function Copy(value, seen)
    if type(value) ~= "table" then
        return value
    end

    seen = seen or {}
    if seen[value] ~= nil then
        return seen[value]
    end

    local result = {}
    seen[value] = result
    for key, child in pairs(value) do
        result[Copy(key, seen)] = Copy(child, seen)
    end
    return result
end

local function Merge(target, source)
    for key, value in pairs(source) do
        if type(value) == "table" and type(target[key]) == "table" then
            Merge(target[key], value)
        else
            target[key] = Copy(value)
        end
    end
end

local speech = Copy(require("speech_wilson"))

Merge(speech, {
    ACTIONFAIL = {
        GENERIC = {
            ITEMMIMIC = "伪装得不错。但我已经记住你的反应模式了。",
        },
        KEI_RECALL_ROTOR_DRONE = {
            NOT_MINE = "这不是我的无人机",
        },
        ACTIVATE = {
            LOCKED_GATE = "权限不足。需要找到正确的解锁方式。",
            HOSTBUSY = "他现在没有空。先把自己的事情处理好吧。",
            EMPTY_CATCOONDEN = "没有数据。看来这里已经被调查过了。",
            KITCOON_HIDEANDSEEK_NOT_ENOUGH_HIDERS = "样本数量不足。这个游戏还不能开始。",
            KITCOON_HIDEANDSEEK_NOT_ENOUGH_HIDING_SPOTS = "可用的藏身点太少了。换个地方吧。",
        },
        BUILD = {
            MOUNTED = "先从坐骑上下来。否则无法保证部署精度。",
            HASPET = "一个宠物就够了。再增加一个会很麻烦。",
            TICOON = "已经有引导对象了。不要重复配置。",
            BUSY_STATION = "制作站正在使用中。等待就好。",
            TOOMANYBACKUPBODIES = "备份身体数量已达上限。不能再增加了。",
        },
        COOK = {
            GENERIC = "我不擅长烹饪。把时间用在更有价值的地方吧。",
            INUSE = "有人正在使用。不要打扰。",
            TOOFAR = "目标距离超出操作范围。",
        },
        CONSTRUCT = {
            INUSE = "有人先开始了。等他完成吧。",
            NOTALLOWED = "结构不匹配。这个位置不适合。",
            EMPTY = "缺少材料。没有输入就不会有结果。",
            MISMATCH = "建造方案错误。重新确认图纸。",
            NOTREADY = "环境还不稳定。现在部署风险太高。",
        },
        GIVE = {
            GENERIC = "这个不能放在那里。",
            DEAD = "目标已经失去反应。现在给予也没有意义。",
            SLEEPING = "目标正在休眠。等它醒来再说。",
            BUSY = "目标正在执行其他任务。",
            ABIGAILHEART = "这份数据无法让她回来。",
            GHOSTHEART = "不要随便改写生死。至少先做好准备。",
            NOTGEM = "材质不符合要求。",
            WRONGGEM = "能量频率不匹配。换一枚。",
            DUPLICATE = "这份数据已经记录过了。",
            NOTSCULPTABLE = "不能把所有东西都变成雕像。",
            TERRARIUM_REFUSE = "燃料选择错误。不要继续尝试。",
        },
        GIVETOPLAYER = {
            FULL = "他没有空余空间了。",
            DEAD = "他已经无法接收物品。",
            SLEEPING = "先让他休息。",
            BUSY = "等他完成手上的事情。",
        },
        GIVEALLTOPLAYER = {
            FULL = "这些东西太多了，他拿不下。",
            DEAD = "对已经失去意识的人没用。",
            SLEEPING = "不要在别人睡觉时塞东西给他。",
            BUSY = "等他空下来再交接。",
        },
        HARVEST = {
            DOER_ISNT_MODULE_OWNER = "这不是你的模块。不要擅自读取。",
        },
        LOOKAT = {
            ROSEGLASSES_INVALID = "这个设备无法解析目标。",
            ROSEGLASSES_COOLDOWN = "扫描器还在冷却。稍等。",
        },
        OPEN_CRAFTING = {
            PROFESSIONALCHEF = "我不是专业厨师。这个操作不在我的职责内。",
            SHADOWMAGIC = "无法解析的能量。先不要碰。",
        },
        PICKUP = {
            RESTRICTION = "当前权限不足，无法使用。",
            INUSE = "有人正在操作。不要重复输入。",
            FULL_OF_CURSES = "检测到危险数据。不要放进背包。",
        },
        READ = {
            GENERIC = "现在还有更优先的任务。",
            NOBIRDS = "附近没有可响应的目标。",
            NOWATERNEARBY = "没有水体。召唤协议无法执行。",
            TOOMANYBEES = "目标数量过多。继续操作会造成混乱。",
            ALREADYFULLMOON = "月相已经是满月。不需要重复调整。",
        },
        REPAIR = {
            WRONGPIECE = "零件型号不对。这样无法修复。",
        },
        RUMMAGE = {
            GENERIC = "现在不能打开。",
            INUSE = "别人在使用。等一下。",
        },
        STORE = {
            GENERIC = "空间已满。需要扩容。",
            NOTALLOWED = "容器拒绝了这个对象。",
            INUSE = "当前容器被占用。",
        },
        TEACH = {
            KNOWN = "这个已经写入我的数据库了。",
            CANTLEARN = "无法解析这份知识。",
            WRONGWORLD = "世界坐标不一致。地图不能在这里使用。",
        },
        USEITEMON = {
            BEEF_BELL_INVALID_TARGET = "目标不是可绑定单位。",
            BEEF_BELL_ALREADY_USED = "这个单位已经被绑定。",
            BEEF_BELL_HAS_BEEF_ALREADY = "不能重复建立绑定关系。",
            CANNOT_FIX_DRONE = "无人机损坏程度超过修复工具的能力。",
        },
        USEKLAUSSACKKEY = {
            WRONGKEY = "钥匙的结构不匹配。",
            KLAUS = "先处理那个目标。现在没有安全的操作窗口。",
        },
        WRAPBUNDLE = {
            EMPTY = "至少要有一个对象才能打包。",
        },
        WRITE = {
            GENERIC = "这里不适合记录。",
            INUSE = "记录区域已被占用。",
        },
    },

    ANNOUNCE_CANNOT_BUILD = {
        NO_INGREDIENTS = "材料不够啊。先把清单核对清楚再动手吧。",
        NO_TECH = "技术等级还差一点，得先去实验室把研究做完。",
        NO_STATION = "附近没有合适的制作站。这种事可不能凭空变出来。",
    },

    ACTIONFAIL_GENERIC = "真是的，现在可没办法这么做。",
    ANNOUNCE_BOAT_LEAK = "船体漏水了！快补上，可别让我跟着沉下去！",
    ANNOUNCE_BOAT_SINK = "船要沉了！快转移，别磨蹭！",
    ANNOUNCE_BEES = "蜜蜂太多了！快撤退，别逞强！",
    ANNOUNCE_BOOMERANG = "没接住……果然还是电磁炮和无人机更可靠。",
    ANNOUNCE_CHARLIE = "黑暗里有什么无法观测的东西……别离我太远。",
    ANNOUNCE_CHARLIE_ATTACK = "唔！？竟然从暗处偷袭——给我等着瞧！",
    ANNOUNCE_COLD = "温度降得太低了。拥有自己的身体，果然也有不方便的地方呢……",
    ANNOUNCE_HOT = "好热……再这样下去，这副身体可要过热抗议了。",
    ANNOUNCE_CRAFTING_FAIL = "材料表少了一项。真是的，做事要再细心一点。",
    ANNOUNCE_DEERCLOPS = "大型目标接近——紧急时期的总力战，准备迎击！",
    ANNOUNCE_CAVEIN = "头顶要塌了！快离开这里，千万别受伤！",
    ANNOUNCE_ANTLION_SINKHOLE = {
        "地表结构发生异常变化，注意脚下！",
        "站稳！这里正在塌陷！",
        "不是普通地震，是地底下的家伙在作怪。",
    },
    ANNOUNCE_ANTLION_TRIBUTE = {
        "收下这个，然后给我安分一点。",
        "这是给你的。可别再随便破坏地表了。",
        "总算安静下来了。真是让人操心。",
    },
    ANNOUNCE_SACREDCHEST_YES = "验证通过。哼，理所当然的结果。",
    ANNOUNCE_SACREDCHEST_NO = "验证失败了？……到底哪里出了问题。",
    ANNOUNCE_DUSK = "天色暗下来了。老师，可别忘了早睡早起和按时休息哦。",
    ANNOUNCE_EAT = {
        GENERIC = "嗯……那个，原来是这种味道啊。虽然补充效率一般，但不算讨厌。",
        PAINFUL = "唔……这东西完全不适合我吃。",
        SPOILED = "都坏掉了！请不要把这种东西塞给我！",
        STALE = "不太新鲜了呢……下次还是准备电池吧。",
        INVALID = "我可吃不下这个。",
        YUCKY = "别拿那种东西糊弄我！",
    },
    ANNOUNCE_ENCUMBERED = {
        "好重……为什么非要搬这么麻烦的东西不可啊！",
        "我、我才没有搬不动！只是移动效率下降了而已！",
        "这种力气活，交给无人机或搬运工具不是更合理吗？",
        "拥有实体果然有时挺不方便的……",
        "老师，下次请提前做好搬运规划好吗？真是的……",
    },
    ANNOUNCE_ATRIUM_DESTABILIZING = {
        "中庭结构正在崩坏！立刻撤离，别回头！",
        "这里太危险了！无论是爱丽丝还是大家，我都不会让你们受伤的！",
        "异常能量飙升——快走！",
    },
    ANNOUNCE_RUINS_RESET = "遗迹里的目标又重置了。看来又要忙起来了呢。",
    ANNOUNCE_SNARED = "被困住了！快想办法挣脱——别小看我！",
    ANNOUNCE_SNARED_IVY = "连植物都要来添乱……这一切都是你们的错！",
    ANNOUNCE_REPELLED = "被挡下来了？哼，真是麻烦的防御场。",
    ANNOUNCE_ENTER_DARK = "光线太暗了。请待在我的视线范围内，不要乱跑。",
    ANNOUNCE_ENTER_LIGHT = "视野恢复了。好了，继续前进吧。",
    ANNOUNCE_HOUNDS = "听到了吗？有敌对单位正在靠近，别掉以轻心。",
    ANNOUNCE_WORMS = "地下有动静！准备战斗，别被偷袭了！",
    ANNOUNCE_WORMS_BOSS = "这个震动规模不寻常——大型目标来了！",
    ANNOUNCE_ACIDBATS = "上方有异常生物群！小心酸液，注意隐蔽！",
    ANNOUNCE_HUNGRY = "能量快见底了……得赶紧找块电池补充一下。",
    ANNOUNCE_HUNT_BEAST_NEARBY = "信号越来越近了。目标就在附近。",
    ANNOUNCE_HUNT_LOST_TRAIL = "痕迹断掉了。真是狡猾的家伙。",
    ANNOUNCE_HUNT_LOST_TRAIL_SPRING = "雨水把痕迹都冲掉了。重新搜索吧。",
    ANNOUNCE_HUNT_START_FORK = "出现岔路了。先选风险更低的方向。",
    ANNOUNCE_HUNT_SUCCESSFUL_FORK = "判断无误。哼，我可是很可靠的。",
    ANNOUNCE_HUNT_WRONG_FORK = "不对，这是诱导痕迹。被摆了一道呢……",
    ANNOUNCE_HUNT_AVOID_FORK = "这条路线更稳妥，走吧。",
    ANNOUNCE_INV_FULL = "装不下了。幸好还有娇小爱丽丝可以帮忙整理。",
    ANNOUNCE_KNOCKEDOUT = "唔……意识回来了。刚才那下可真够呛的……",
    ANNOUNCE_NOWARDROBEONFIRE = "衣柜着火了！现在可不是讲究时尚装扮的时候！",
    ANNOUNCE_NODANGERGIFT = "附近还有敌人呢。礼物等安全了再拆，当然给我的话我会好好收下的。",
    ANNOUNCE_NOMOUNTEDGIFT = "先从坐骑上下来再说，别这么毛躁。",
    ANNOUNCE_NODANGERSLEEP = "危险还没解除呢，现在怎么可能安心休眠。",
    ANNOUNCE_NODAYSLEEP = "大白天的就想偷懒？工作要适度，休息也要适度才行。",
    ANNOUNCE_NOHUNGERSLEEP = "能量太低了，先充好电再进休眠舱。",
    ANNOUNCE_NOSLEEPONFIRE = "旁边都在着火呢，别在这种地方休息！",
    ANNOUNCE_NODANGERSIESTA = "周围还不安全，午休取消。",
    ANNOUNCE_NOHUNGERSIESTA = "得先补满能量，不然休眠舱可撑不住。",
    ANNOUNCE_QUAKE = "地面在震动！注意上方落石，快找掩护！",
    ANNOUNCE_SHELTER = "先在这里避避雨吧。休息也很重要，这话我现在有点明白了。",
    ANNOUNCE_THORNS = "嘶……被扎到了。真疼啊。",
    ANNOUNCE_BURNT = "好烫！这副身体可经不起这么烤！",
    ANNOUNCE_TORCH_OUT = "照明耗尽了，赶紧换新的光源。",
    ANNOUNCE_TRAP_WENT_OFF = "触发陷阱了。真是的，下次可不会再中招。",
    ANNOUNCE_UNIMPLEMENTED = "这个功能还没完工，别硬去碰它。",
    ANNOUNCE_WORMHOLE = "空间跳跃完成了……唔，稍微有点头晕。",
    ANNOUNCE_TOWNPORTALTELEPORT = "这种空间转移可不符合常规物理学……记录下来。",
    ANNOUNCE_CANFIX = "这里还能修好。交给我吧，我能帮上忙的。",
    ANNOUNCE_ACCOMPLISHMENT = "轻轻松松。还有其他要做的吗？不、只是怕待会儿更麻烦而已！",
    ANNOUNCE_GHOSTDRAIN = "别担心……我是不会消失的。无论用什么手段，我都会活下去。",
    ANNOUNCE_PETRIFED_TREES = "树木居然矿化了？这个世界的法则还真是让人摸不着头脑。",
    ANNOUNCE_KLAUS_ENRAGE = "目标进入暴走状态了！大家千万别大意！",
    ANNOUNCE_KLAUS_UNCHAINED = "限制解除了……接下来的攻击会很危险，准备隐蔽！",
    ANNOUNCE_KLAUS_CALLFORHELP = "它居然在叫增援？先解决掉这些麻烦家伙！",
    ANNOUNCE_MOONALTAR_MINE = {
        GLASS_MED = "里面有奇异的能量反应，继续挖掘吧。",
        GLASS_LOW = "马上就出来了，保持这个节奏。",
        GLASS_REVEAL = "提取完成。这份样本应该很有研究价值。",
        IDOL_MED = "雕像内部有异常信号。",
        IDOL_LOW = "再小心一点，别弄坏结构了。",
        IDOL_REVEAL = "月岩结构回收完毕。",
        SEED_MED = "检测到封存的球状能量。",
        SEED_LOW = "就差最后一步了。",
        SEED_REVEAL = "数据回收完成，带回去好好分析吧。",
    },
    ANNOUNCE_SPOOKED = "呀啊……！？刚才那边是不是有什么东西！？",
    ANNOUNCE_MOONPOTION_FAILED = "反应失败了。一定是配比或时机出了差错。",
    ANNOUNCE_EATING_NOT_FEASTING = "一个人吃独食可不行，得给爱丽丝和大家留一份。",
    ANNOUNCE_WINTERS_FEAST_BUFF = "我也已经是合格的「学生」了，偶尔享受一下节日氛围也不错呢。",
    ANNOUNCE_IS_FEASTING = "大家辛苦了，今天都好好吃一顿吧。",
    ANNOUNCE_WINTERS_FEAST_BUFF_OVER = "节日的余韵散去了呢……时间过得真快。",
    ANNOUNCE_REVIVING_CORPSE = "别担心，我绝不会丢下同伴不管的。马上带你回来！",
    ANNOUNCE_REVIVED_OTHER_CORPSE = "欢迎回来。下次请尽量不要做那么危险的事了。",
    ANNOUNCE_REVIVED_FROM_CORPSE = "我回来了……那个，我只说一次，非常感谢。",
    ANNOUNCE_FLARE_SEEN = "收到信号了，有人在请求支援。我们去帮忙吧。",
    ANNOUNCE_MEGA_FLARE_SEEN = "那种信号会把危险家伙全引过来的，做好战斗准备。",
    ANNOUNCE_OCEAN_SILHOUETTE_INCOMING = "海面底下有大家伙！准备迎击！",
    ANNOUNCE_ATTACH_BUFF_ELECTRICATTACK = "电击协议上线！哼，这下看谁敢靠近。",
    ANNOUNCE_ATTACH_BUFF_ATTACK = "火力强化完成！交给我来支援吧。",
    ANNOUNCE_ATTACH_BUFF_PLAYERABSORPTION = "防御参数上升，这下更稳妥了。",
    ANNOUNCE_ATTACH_BUFF_WORKEFFECTIVENESS = "效率提上来了！趁现在把待办事项都处理完吧。",
    ANNOUNCE_ATTACH_BUFF_MOISTUREIMMUNITY = "防水防护展开，下雨也不怕了。",
    ANNOUNCE_ATTACH_BUFF_SLEEPRESISTANCE = "精神提振完毕，不过可不能因此就熬夜哦。",
    ANNOUNCE_DETACH_BUFF_ELECTRICATTACK = "电击协议结束了。",
    ANNOUNCE_DETACH_BUFF_ATTACK = "攻击强化结束了……哼，别误会，我才没有失望呢。",
    ANNOUNCE_DETACH_BUFF_PLAYERABSORPTION = "防御强化失效了，注意保持距离。",
    ANNOUNCE_DETACH_BUFF_WORKEFFECTIVENESS = "工作强化结束。好了，适当休息一下吧。",
    ANNOUNCE_DETACH_BUFF_MOISTUREIMMUNITY = "防水防护关闭，小心别淋湿了。",
    ANNOUNCE_DETACH_BUFF_SLEEPRESISTANCE = "提神效果过去了……稍微有点犯困呢。",
    ANNOUNCE_OCEANFISHING_LINESNAP = "鱼线断了！真是的，下次可不会再失手。",
    ANNOUNCE_OCEANFISHING_LINETOOLOOSE = "收线太慢了，重新调整节奏！",
    ANNOUNCE_OCEANFISHING_GOTAWAY = "竟然让它跑掉了……给我记住！",
    ANNOUNCE_OCEANFISHING_BADCAST = "落点偏了，重新抛竿吧。",
    ANNOUNCE_WINCH_CLAW_MISS = "没抓到，角度再微调一下。",
    ANNOUNCE_WINCH_CLAW_NO_ITEM = "什么都没捞上来呢。",

    BATTLECRY = {
        GENERIC = "这一切，全都是你们的错！",
        PIG = "成功惹怒我了呢！别挡路！",
        PREY = "我的名字是柯伊——绝不会让你逃掉！",
        SPIDER = "退后，爱丽丝和大家由我来保护！",
        SPIDER_WARRIOR = "强化个体？那就先拿你开刀！",
        DEER = "我就在此处——准备接招吧！",
    },
    COMBAT_QUIT = {
        GENERIC = "真是无聊呢。既然退了，我也懒得追。",
        PIG = "哼，这次就先放过你。",
        PREY = "跑得真快……算了，没必要白费力气。",
        SPIDER = "威胁解除。理所当然的结果。",
        SPIDER_WARRIOR = "在这种家伙身上浪费能量可不划算。",
    },

    DESCRIBE = {
        MULTIPLAYER_PORTAL = "跨世界连接设备。理论上不应该存在。",
        MULTIPLAYER_PORTAL_MOONROCK = "月岩正在提供连接能量。",
        MOONROCKIDOL = "月岩构成的信仰对象。虽然我不理解，但数据很有趣。",
        CONSTRUCTION_PLANS = "建造数据。只要材料足够，一切都有可能。",
        ANTLION = {
            GENERIC = "地下的大型目标。它需要贡品来维持稳定。",
            VERYHAPPY = "反应温和。现在可以正常行动。",
            UNHAPPY = "它很生气。先别靠近。",
        },
        ANTLIONTRINKET = "它留下的异常样本。可以带回去分析。",
        ABIGAIL_FLOWER = {
            GENERIC = "灵魂相关的载体。请不要随便触碰。",
            LEVEL1 = "她还在观察我们。",
            LEVEL2 = "反应变得稳定了。",
            LEVEL3 = "她今天看起来很有精神。",
            HAUNTED_POCKET = "不应该把灵魂装在口袋里。",
            HAUNTED_GROUND = "地面上的反应很强。小心。",
        },
        BOOKSTATION = {
            GENERIC = "知识存储设备。比口头说明可靠。",
            BURNT = "数据全没了。很遗憾。",
        },
        PLAYER = {
            GENERIC = "你好，%s。我是柯伊，请多指教。",
            ATTACKER = "%s的行为模式很可疑……别想打什么歪主意。",
            MURDERER = "你彻底惹怒我了，%s。",
            REVIVER = "%s，非常感谢你的支援。",
            GHOST = "别担心，%s，我会想办法把你带回来的。",
            FIRESTARTER = "%s，请不要到处乱点火，很危险的！",
        },
        WILSON = {
            GENERIC = "你好，%s。千年科学学园可不缺科学家，但我很乐意交流数据。",
            ATTACKER = "请不要对同伴出手，%s！",
            MURDERER = "你的行为已经越界了，%s！",
            REVIVER = "%s，复活操作完成得很漂亮，谢谢。",
            GHOST = "别担心，%s，我会准备复活方案的。",
            FIRESTARTER = "%s，实验室安全守则第一条就是别乱玩火！",
        },
        WX78 = {
            GENERIC = "另一个机械生命……不过我可不一样，我是自己定义了自己的「学生」。",
            ATTACKER = "别把我跟你混为一谈，%s！",
            MURDERER = "毫无意义的破坏行为，立刻停下！",
            REVIVER = "%s居然也会主动救人……好吧，谢谢你。",
            GHOST = "虽然我不太理解，但你的电路现在需要重启了。",
            FIRESTARTER = "高温会烧坏你自己的外壳的，%s！",
        },
        WICKERBOTTOM = {
            GENERIC = "知识量很惊人的前辈呢。关于这个世界的资料，方便借阅吗？",
            ATTACKER = "%s看起来心情不太好呢……",
            MURDERER = "这不是学者该有的行事方式，%s。",
            REVIVER = "%s的判断总是那么稳妥，帮大忙了。",
            GHOST = "请安心等待，我会处理复活问题的。",
            FIRESTARTER = "图书管理员可不能自己放火啊，%s！",
        },
        WENDY = {
            GENERIC = "你好，%s。能一直陪伴在重要的人身边，真好呢。",
            ATTACKER = "%s，请你冷静一点。",
            MURDERER = "不要轻易夺走别人的生命。",
            REVIVER = "%s很温柔呢，谢谢你的帮助。",
            GHOST = "别怕，我会帮你们重新团聚的。",
            FIRESTARTER = "小心火焰，别伤到自己了。",
        },
        WINONA = {
            GENERIC = "你的工学技术很扎实呢，%s——让我想起千年的工程部了。",
            ATTACKER = "%s，立刻停止危险操作！",
            MURDERER = "你把整个现场都变成事故了！",
            REVIVER = "%s的动手能力真让人放心，谢谢。",
            GHOST = "再厉害的工程师也需要同伴支援，马上救你回来。",
            FIRESTARTER = "工厂安全条例可不允许这么胡来，%s！",
        },
        WORTOX = {
            GENERIC = "恶魔单位。请保持距离。",
            ATTACKER = "%s，不要测试我的容忍度。",
            MURDERER = "我不喜欢这种结局。",
            REVIVER = "%s，感谢支援。",
            GHOST = "灵魂不是可以随便拿走的东西。",
            FIRESTARTER = "火焰会让你的行动变得更麻烦。",
        },
        WORMWOOD = {
            GENERIC = "植物生命体。请不要靠近火。",
            ATTACKER = "%s今天的状态不太稳定。",
            MURDERER = "不要伤害我的同伴。",
            REVIVER = "%s从来没有放弃。",
            GHOST = "你需要帮助。马上就好。",
            FIRESTARTER = "把火灭掉。现在。",
        },
        WALTER = {
            GENERIC = "你好，%s。注意安全。",
            ATTACKER = "%s的行为不符合野外生存守则。",
            MURDERER = "这不是故事里可以重来的场景。",
            REVIVER = "%s，交给你了。",
            GHOST = "我会找到复活材料。",
            FIRESTARTER = "营火以外的火焰都要小心。",
        },
        WANDA = {
            GENERIC = "时间相关能力。很难解析。",
            ATTACKER = "%s，先冷静下来。",
            MURDERER = "不要把时间浪费在这种事情上。",
            REVIVER = "%s，你又救了一个人。",
            GHOST = "别担心。还有机会。",
            FIRESTARTER = "这不是改变过去的理由。",
        },
        CAMPFIRE = "临时热源。效率不错。",
        FIREPIT = "更稳定的热源。可以建立据点。",
        COLDFIREPIT = "低温火焰。适合夜间照明。",
        BEEFALO = "大型温顺单位。可以承担运输任务。",
        BERRYBUSH = "可再生食物来源。需要定期维护。",
        BIRDCAGE = "限制活动范围的设施。鸟似乎并不介意。",
        BLUEPRINT = "建造数据。保存好。",
        CHESTER_EYEBONE = "它在引导某个储存单位。",
        COOKPOT = "把材料转化成食物的设备。",
        DEERCLOPS = "大型敌对单位。眼睛是明显弱点。",
        DRAGONFLY = "高温大型目标。准备防火装备。",
        EYEOFTERROR = "巨大的视觉器官。它在监视我们。",
        HOUND = "敌对追踪单位。数量正在增加。",
        SPIDER = "群居单位。不要让它们包围。",
        WORMHOLE = "空间结构异常。不要随便跳进去。",
        TERRARIUM = {
            GENERIC = "小型空间异常。里面似乎有东西。",
            CRIMSON = "能量颜色变了。这个变化不正常。",
            ENABLED = "连接已建立。准备迎接未知目标。",
            WAITING_FOR_DARK = "它在等待夜间条件。",
            COOLDOWN = "异常设备正在冷却。",
            SPAWN_DISABLED = "暂时无法召唤目标。",
        },
        MOONSTONE = "月岩核心。和我体内的某些反应很像。",
        NIGHTLIGHT = "暗影能量照明。效率和安全性都很差。",
        WORM = "地下大型单位。不要靠近它的头部。",
        WAGSTAFF_NPC = "这位科学家似乎知道很多。也许能交换数据。",
    },
})

return speech
