import Foundation

public struct RoleplayDialogueTurn: Identifiable, Hashable, Sendable {
    public let id: String
    public let isUserTurn: Bool
    public let speakerZh: String
    public let speakerRu: String
    public let russianStressed: String
    public let chinese: String
    public let pronTipZh: String

    public init(
        id: String,
        isUserTurn: Bool,
        speakerZh: String,
        speakerRu: String,
        russianStressed: String,
        chinese: String,
        pronTipZh: String
    ) {
        self.id = id
        self.isUserTurn = isUserTurn
        self.speakerZh = speakerZh
        self.speakerRu = speakerRu
        self.russianStressed = russianStressed
        self.chinese = chinese
        self.pronTipZh = pronTipZh
    }
}

public struct SpeakingRoleplayScenario: Identifiable, Hashable, Sendable {
    public let id: String
    public let icon: String
    public let levelBadge: String
    public let titleZh: String
    public let titleRu: String
    public let summaryZh: String
    public let turns: [RoleplayDialogueTurn]

    public func title(ru: Bool) -> String { ru ? titleRu : titleZh }
}

/// 6 authentic, 100% offline real-life Russian speaking & shadowing scenarios
/// with stress marks, pronunciation tips, and interactive roleplay rehearsal.
public enum SpeakingRoleplayLibrary {
    public static let allScenarios: [SpeakingRoleplayScenario] = [
        .init(
            id: "rp-airport",
            icon: "airplane",
            levelBadge: "A1–A2",
            titleZh: "机场通关与行李提取",
            titleRu: "Аэропорт и паспортный контроль",
            summaryZh: "莫斯科谢列梅捷沃机场过关问答、停留天数与行李转盘问路。",
            turns: [
                .init(id: "t1", isUserTurn: false, speakerZh: "边检官", speakerRu: "Офицер", russianStressed: "До́брый день! Ваш па́спорт и миграцио́нную ка́рту, пожа́луйста.", chinese: "您好！请出示您的护照和入境卡。", pronTipZh: "пожа́луйста 中间的 й 常弱化，连读如 па-жа́-лу-ста。"),
                .init(id: "t2", isUserTurn: true, speakerZh: "你（跟读）", speakerRu: "Вы", russianStressed: "Здра́вствуйте! Вот мой па́спорт и биле́т.", chinese: "您好！这是我的护照和机票。", pronTipZh: "Здра́вствуйте 中第一个 в 不发音，重音在 дра́。"),
                .init(id: "t3", isUserTurn: false, speakerZh: "边检官", speakerRu: "Офицер", russianStressed: "Кака́я цель ва́шей пое́здки и на ско́лько дней вы прилете́ли?", chinese: "您此行的目的是什么？计划停留几天？", pronTipZh: "цель（目的）收尾软音 л' 舌尖贴紧上齿龈。"),
                .init(id: "t4", isUserTurn: true, speakerZh: "你（跟读）", speakerRu: "Вы", russianStressed: "Я прилете́л как тури́ст на де́сять дней.", chinese: "我来旅游，停留十天。", pronTipZh: "女生说 прилете́ла；де́сять 重音在第一音节。"),
                .init(id: "t5", isUserTurn: true, speakerZh: "你（跟读）", speakerRu: "Вы", russianStressed: "Подскажи́те, пожа́луйста, где выда́ча багажа́?", chinese: "请问行李提取处在哪里？", pronTipZh: "выда́ча багажа́ 重音分别在 да́ 和 жа́。")
            ]
        ),
        .init(
            id: "rp-metro",
            icon: "tram.fill",
            levelBadge: "A1",
            titleZh: "莫斯科地铁购票与换乘",
            titleRu: "Московское метро",
            summaryZh: "购买三套车卡（Тройка）、询问换乘线路与出站方向。",
            turns: [
                .init(id: "t1", isUserTurn: true, speakerZh: "你（跟读）", speakerRu: "Вы", russianStressed: "Здра́вствуйте! Мне нужна́ ка́рта «Тро́йка» и пополне́ние на пятьсо́т рубле́й.", chinese: "您好！我需要一张“三套车”交通卡，并充值 500 卢布。", pronTipZh: "Тро́йка 重音在 о́；пятьсо́т 重音在 со́т。"),
                .init(id: "t2", isUserTurn: false, speakerZh: "售票员", speakerRu: "Кассир", russianStressed: "Пожа́луйста. Опла́та ка́ртой и́ли нали́чными?", chinese: "给您。刷卡还是现金支付？", pronTipZh: "нали́чными（现金）重音在 ли́。"),
                .init(id: "t3", isUserTurn: true, speakerZh: "你（跟读）", speakerRu: "Вы", russianStressed: "Оплачу́ ка́ртой. Скажи́те, как дое́хать до Кра́сной пло́щади?", chinese: "我刷卡。请问去红场怎么坐车？", pronTipZh: "дое́хать 重音在 е́，不要读成 до-и-хать。"),
                .init(id: "t4", isUserTurn: false, speakerZh: "售票员", speakerRu: "Кассир", russianStressed: "Езжа́йте три остано́вки до ста́нции «Охо́тный ряд».", chinese: "坐三站到“猎人商行”站下车。", pronTipZh: "Охо́тный ряд 位于红场旁，是高频地标站名。"),
                .init(id: "t5", isUserTurn: true, speakerZh: "你（跟读）", speakerRu: "Вы", russianStressed: "Большо́е спаси́бо за по́мощь!", chinese: "非常感谢您的帮助！", pronTipZh: "Большо́е 读作 баль-шо́-е（非重读 о 弱化为 а）。")
            ]
        ),
        .init(
            id: "rp-cafe",
            icon: "cup.and.saucer.fill",
            levelBadge: "A1–A2",
            titleZh: "俄式餐厅与咖啡馆点餐",
            titleRu: "В кафе и ресторане",
            summaryZh: "点红菜汤、俄式煎饼、红茶，以及礼貌请服务员结账。",
            turns: [
                .init(id: "t1", isUserTurn: false, speakerZh: "服务员", speakerRu: "Официант", russianStressed: "До́брый ве́чер! Вы уже́ гото́вы сде́лать зака́з?", chinese: "晚上好！您准备好点餐了吗？", pronTipZh: "сде́лать 开头的 с 在浊辅音 д 前浊化为 з。"),
                .init(id: "t2", isUserTurn: true, speakerZh: "你（跟读）", speakerRu: "Вы", russianStressed: "Да, принеси́те, пожа́луйста, борщ со смета́ной и блины́.", chinese: "是的，请来一份配酸奶油的红菜汤和俄式煎饼。", pronTipZh: "борщ 尾音 щ 要发得长而软，重音在 о́。"),
                .init(id: "t3", isUserTurn: false, speakerZh: "服务员", speakerRu: "Официант", russianStressed: "А что бу́дете пить? Чай, ко́фе и́ли морс?", chinese: "喝点什么呢？茶、咖啡还是俄式浆果汁？", pronTipZh: "морс 是俄罗斯特色的红莓/蔓越莓果饮。"),
                .init(id: "t4", isUserTurn: true, speakerZh: "你（跟读）", speakerRu: "Вы", russianStressed: "Чёрный чай с лимо́ном, без са́хара, пожа́луйста.", chinese: "请来一杯加柠檬的红茶，不要糖。", pronTipZh: "без са́хара 连读，重音在 са́。"),
                .init(id: "t5", isUserTurn: true, speakerZh: "你（跟读）", speakerRu: "Вы", russianStressed: "Всё бы́ло о́чень вку́сно! Принеси́те, пожа́луйста, счёт.", chinese: "非常美味！请帮我结账。", pronTipZh: "счёт 读作 щёт（сч 连读为长软音 щ）。")
            ]
        ),
        .init(
            id: "rp-hotel",
            icon: "bed.double.fill",
            levelBadge: "A2",
            titleZh: "酒店前台办理入住",
            titleRu: "Заселение в отель",
            summaryZh: "核对预订信息、询问早餐时间、Wi-Fi 密码与退房时间。",
            turns: [
                .init(id: "t1", isUserTurn: true, speakerZh: "你（跟读）", speakerRu: "Вы", russianStressed: "Здра́вствуйте! У меня́ заброни́рован но́мер на три но́чи.", chinese: "您好！我预订了一间住三晚的房间。", pronTipZh: "заброни́рован 重音在 ни́。"),
                .init(id: "t2", isUserTurn: false, speakerZh: "前台", speakerRu: "Администратор", russianStressed: "Отли́чно! Ваш но́мер на пя́том этаже́. Вот электро́нный ключ.", chinese: "好的！您的房间在五楼，这是房卡。", pronTipZh: "этаже́ 重音在词尾 же́。"),
                .init(id: "t3", isUserTurn: true, speakerZh: "你（跟读）", speakerRu: "Вы", russianStressed: "Скажи́те, во ско́лько начина́ется за́втрак?", chinese: "请问早餐几点开始？", pronTipZh: "во ско́лько 是高频口语“几点”表达，重音在 ско́。"),
                .init(id: "t4", isUserTurn: false, speakerZh: "前台", speakerRu: "Администратор", russianStressed: "За́втрак прохо́дит с семи́ до десяти́ утра́ на пе́рвом этаже́.", chinese: "早餐每天早上七点到十点在一楼供应。", pronTipZh: "с семи́ до десяти́：从七点到十点（用第二格）。"),
                .init(id: "t5", isUserTurn: true, speakerZh: "你（跟读）", speakerRu: "Вы", russianStressed: "Подскажи́те, пожа́луйста, паро́ль от вай-фа́я.", chinese: "请问一下 Wi-Fi 密码是多少？", pronTipZh: "паро́ль（密码）重音在 ро́，尾音 л' 软化。")
            ]
        ),
        .init(
            id: "rp-university",
            icon: "graduationcap.fill",
            levelBadge: "B1",
            titleZh: "俄罗斯大学报到与选课",
            titleRu: "В университете",
            summaryZh: "留学生办公室报到、查询课表、找教室与礼貌向教授提问。",
            turns: [
                .init(id: "t1", isUserTurn: true, speakerZh: "你（跟读）", speakerRu: "Вы", russianStressed: "До́брый день! Я студе́нт по обме́ну, хочу́ оформи́ть студе́нческий биле́т.", chinese: "您好！我是交换生，想办理学生证。", pronTipZh: "по обме́ну（交换项目）；студе́нческий 重音在 де́。"),
                .init(id: "t2", isUserTurn: false, speakerZh: "教务老师", speakerRu: "Сотрудник", russianStressed: "Добро́ пожа́ловать! Переда́йте, пожа́луйста, фотогра́фию и ко́пию па́спорта.", chinese: "欢迎！请递一下照片和护照复印件。", pronTipZh: "Добро́ пожа́ловать（欢迎光临）是地道高频客套语。"),
                .init(id: "t3", isUserTurn: true, speakerZh: "你（跟读）", speakerRu: "Вы", russianStressed: "Где мо́жно посмотре́ть расписа́ние ле́кций на э́тот семе́стр?", chinese: "在哪里可以查看本学期的课程表？", pronTipZh: "расписа́ние 重音在 са́；семе́стр 重音在 ме́。"),
                .init(id: "t4", isUserTurn: false, speakerZh: "教务老师", speakerRu: "Сотрудник", russianStressed: "Расписа́ние виси́т на стенде́ возле декана́та и на са́йте факульте́та.", chinese: "课表贴在系办公室旁的公告栏上，也在学院官网上。", pronTipZh: "декана́т（系办公室/院长室）重音在 на́。"),
                .init(id: "t5", isUserTurn: true, speakerZh: "你（跟读）", speakerRu: "Вы", russianStressed: "Извини́те, вы не подска́жете, где нахо́дится аудито́рия три́ста пять?", chinese: "打扰一下，请问 305 教室在哪里？", pronTipZh: "вы не подска́жете 比 скажите 更委婉礼貌。")
            ]
        ),
        .init(
            id: "rp-shopping",
            icon: "bag.fill",
            levelBadge: "A2–B1",
            titleZh: "商场试穿与购物结账",
            titleRu: "Покупки в магазине",
            summaryZh: "询问尺码、试衣间位置、折扣信息与银联/银行卡付款。",
            turns: [
                .init(id: "t1", isUserTurn: false, speakerZh: "店员", speakerRu: "Продавец", russianStressed: "Здра́вствуйте! Могу́ я вам чем-нибу́дь помо́чь?", chinese: "您好！请问有什么可以帮您？", pronTipZh: "чем-нибу́дь（什么/任何事）重音在 бу́。"),
                .init(id: "t2", isUserTurn: true, speakerZh: "你（跟读）", speakerRu: "Вы", russianStressed: "Да, у вас есть э́та ку́ртка на разме́р бо́льше?", chinese: "有的，请问这件外套有大一码的吗？", pronTipZh: "на разме́р бо́льше：大一号；на разме́р ме́ньше：小一号。"),
                .init(id: "t3", isUserTurn: false, speakerZh: "店员", speakerRu: "Продавец", russianStressed: "Секу́ндочку, сейча́с принесу́. Приме́рочная прямо́ и напра́во.", chinese: "请稍等，我马上拿来。试衣间直走右转。", pronTipZh: "Приме́рочная（试衣间）重音在 ме́，чн 常读作 шн/чн。"),
                .init(id: "t4", isUserTurn: true, speakerZh: "你（跟读）", speakerRu: "Вы", russianStressed: "Мне о́чень подхо́дит! На неё сего́дня де́йствует ски́дка?", chinese: "非常合身！这件今天有折扣吗？", pronTipZh: "ски́дка（折扣）中 д 在 к 前清化为 т。"),
                .init(id: "t5", isUserTurn: true, speakerZh: "你（跟读）", speakerRu: "Вы", russianStressed: "Отли́чно, я беру́. Да́йте, пожа́луйста, паке́т и чек.", chinese: "太好了，我要了。请给我一个袋子和小票。", pronTipZh: "я беру́（我买了）是购物最地道的口语表达。")
            ]
        )
    ]
}
