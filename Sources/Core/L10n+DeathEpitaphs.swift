import Foundation

// MARK: - City Cast and Water Death Epitaphs
//
// The game over card names what ended the run. These strings cover the two endless-run
// causes that used to show English catalog text or the generic gap line: a hit from one of
// the eighteen city characters, and a fall into set piece water. Every character line names
// the character and the attack, then says the dodge that was missed, so the card teaches
// the response instead of only reporting the loss.

extension L10n {
    /// Epitaph for a hit from `character`: a title naming the character and a line giving the dodge.
    public static func cityCastEpitaph(for character: CityCastCharacter) -> (title: String, flavor: String) {
        cityCastEpitaph(characterID: character.id, dodge: character.dodge)
    }

    /// Same as `cityCastEpitaph(for:)`, keyed by the catalog id. An unknown id falls back to the
    /// generic character line, which still gives the dodge.
    public static func cityCastEpitaph(characterID: String, dodge: CityDodge) -> (title: String, flavor: String) {
        switch characterID {
        case "newYork.liberty":
            return lines(
                zh: ("被自由女神的火炬撞倒", "火炬横在站立高度，应该下滑滑铲穿过去"),
                ja: ("自由の女神の松明に当たった", "松明が立った高さで塞いでいた。スライディングでくぐれた"),
                ko: ("자유의 여신의 햇불에 부딪혔다", "햇불이 선 높이에 걸려 있었다. 슬라이딩으로 지나갈 수 있었다"),
                en: ("Hit by Lady Liberty's Torch", "The torch was held at standing height. A slide would have passed under it"),
                fr: ("Percuté par le flambeau de la Liberté", "Le flambeau barrait le toit à hauteur d'homme. Une glissade passait dessous"),
                es: ("Golpeado por la antorcha de la Libertad", "La antorcha cruzaba a la altura de pie. Un deslizamiento pasaba por debajo")
            )
        case "newYork.harborApe":
            return lines(
                zh: ("被港口巨猿的手臂扫中", "手臂贴着屋顶横扫，应该跳起来躲开"),
                ja: ("港の大猿の腕に払われた", "腕が屋上を低く払った。ジャンプで跳び越えた"),
                ko: ("항구 거대 유인원의 팔에 쓸렸다", "팔이 옥상을 낮게 쓸었다. 점프로 넘어갈 수 있었다"),
                en: ("Swept Aside by the Harbor Ape", "The arm swept low across the roof. A jump would have cleared it"),
                fr: ("Balayé par le singe du port", "Le bras balayait le toit au ras du sol. Un saut passait par-dessus"),
                es: ("Barrido por el simio del puerto", "El brazo barrió la azotea a ras de suelo. Un salto lo superaba")
            )
        case "losAngeles.filmStar":
            return lines(
                zh: ("被电影首映明星的闪光灯照中", "闪光灯照亮了标记区域，应该走出去"),
                ja: ("映画プレミアのスターのフラッシュに捕まった", "フラッシュが屋上に印を付けた。印の付いた場所から退いていればよかった"),
                ko: ("영화 시사회 스타의 플래시에 잡혔다", "플래시가 옥상에 표시를 남겼다. 표시된 구역에서 비켜났어야 했다"),
                en: ("Caught in the Film Premiere Star's Flash", "The flash lit a marked patch of roof. Stepping off it was the way out"),
                fr: ("Pris dans le flash de la star de première", "Le flash a éclairé une zone marquée. Il fallait quitter la zone marquée"),
                es: ("Atrapado por el flash de la estrella del estreno", "El flash iluminó una zona marcada. Había que salir de la zona marcada")
            )
        case "losAngeles.coyote":
            return lines(
                zh: ("被好莱坞山郊狼扑中", "郊狼贴着屋顶扑过来，应该跳起来躲开"),
                ja: ("ハリウッドのコヨーテに襲われた", "コヨーテが屋上を低く飛んだ。ジャンプで跳び越えた"),
                ko: ("할리우드 언덕의 코요테에게 덮쳤다", "코요테가 옥상을 낮게 덮쳤다. 점프로 넘어갈 수 있었다"),
                en: ("Pounced On by the Hollywood Hills Coyote", "The coyote pounced low across the roof. A jump would have cleared it"),
                fr: ("Renversé par le coyote des collines", "Le coyote a bondi au ras du toit. Un saut passait par-dessus"),
                es: ("Derribado por el coyote de Hollywood", "El coyote saltó a ras de la azotea. Un salto lo superaba")
            )
        case "sanFrancisco.pierSeaLion":
            return lines(
                zh: ("撞上了码头海狮", "海狮挡住了屋顶，应该跳过去"),
                ja: ("波止場のアシカにぶつかった", "アシカが屋上を塞いでいた。ジャンプで跳び越えた"),
                ko: ("부두의 바다사자에 부딪혔다", "바다사자가 옥상을 막고 있었다. 점프로 넘어갈 수 있었다"),
                en: ("Bumped into the Pier 39 Sea Lion", "The sea lion reared up and blocked the roof. A jump would have cleared it"),
                fr: ("Percuté par l'otarie du Pier 39", "L'otarie s'est dressée et bloquait le toit. Un saut passait par-dessus"),
                es: ("Choque contra el león marino del Pier 39", "El león marino se irguió y bloqueó la azotea. Un salto lo superaba")
            )
        case "sanFrancisco.gripman":
            return lines(
                zh: ("撞上缆车司机甩出的握杆", "握杆横在站立高度，应该下滑滑铲穿过去"),
                ja: ("ケーブルカーのグリップマンのレバーに当たった", "レバーが立った高さで振られた。スライディングでくぐれた"),
                ko: ("케이블카 운전사의 그립 레버에 부딪혔다", "레버가 선 높이로 휘둘렸다. 슬라이딩으로 지나갈 수 있었다"),
                en: ("Hit by the Cable Car Gripman's Lever", "The grip lever swung out at standing height. A slide would have passed under it"),
                fr: ("Percuté par le levier du conducteur du cable car", "Le levier barrait le toit à hauteur d'homme. Une glissade passait dessous"),
                es: ("Golpeado por la palanca del conductor del tranvía", "La palanca cruzaba a la altura de pie. Un deslizamiento pasaba por debajo")
            )
        case "tokyo.panelHero":
            return lines(
                zh: ("撞上漫画英雄的速度线", "速度线横在站立高度，应该下滑滑铲穿过去"),
                ja: ("漫画ヒーローの集中線に当たった", "集中線が立った高さで引かれていた。スライディングでくぐれた"),
                ko: ("만화 영웅의 속도선에 부딪혔다", "속도선이 선 높이에 그어져 있었다. 슬라이딩으로 지나갈 수 있었다"),
                en: ("Hit by the Panel Hero's Speed Line", "The speed line was drawn at standing height. A slide would have passed under it"),
                fr: ("Percuté par la ligne de vitesse du héros", "La ligne de vitesse barrait le toit à hauteur d'homme. Une glissade passait dessous"),
                es: ("Golpeado por la línea de velocidad del héroe", "La línea cruzaba a la altura de pie. Un deslizamiento pasaba por debajo")
            )
        case "tokyo.panelRival":
            return lines(
                zh: ("被漫画对手的巨型对话框砸中", "对话框落向标记区域，应该走出去"),
                ja: ("漫画ライバルの巨大な吹き出しに潰された", "吹き出しが印の付いた場所に落ちた。そこから退いていればよかった"),
                ko: ("만화 라이벌의 거대한 말풍선에 깔렸다", "말풍선이 표시된 구역에 떨어졌다. 그곳에서 비켜났어야 했다"),
                en: ("Crushed by the Panel Rival's Speech Balloon", "The huge balloon landed on the marked patch. Stepping off it was the way out"),
                fr: ("Écrasé par la bulle du rival", "L'énorme bulle est tombée sur la zone marquée. Il fallait la quitter"),
                es: ("Aplastado por el globo del rival", "El enorme globo cayó sobre la zona marcada. Había que salir de ella")
            )
        case "london.royalGuard":
            return lines(
                zh: ("撞上皇家卫兵的长杖", "长杖横在站立高度，应该下滑滑铲穿过去"),
                ja: ("近衛兵の長い杖に当たった", "杖が立った高さで構えられていた。スライディングでくぐれた"),
                ko: ("왕실 근위병의 긴 지팡이에 부딪혔다", "지팡이가 선 높이에 걸려 있었다. 슬라이딩으로 지나갈 수 있었다"),
                en: ("Hit by the Royal Guard's Staff", "The long staff was held at standing height. A slide would have passed under it"),
                fr: ("Percuté par le bâton du garde royal", "Le long bâton barrait le toit à hauteur d'homme. Une glissade passait dessous"),
                es: ("Golpeado por el bastón del guardia real", "El largo bastón cruzaba a la altura de pie. Un deslizamiento pasaba por debajo")
            )
        case "london.ravenKeeper":
            return lines(
                zh: ("被塔楼养鸦人放出的渡鸦扫中", "渡鸦贴着屋顶低飞，应该跳起来躲开"),
                ja: ("塔のカラス番が放ったカラスに払われた", "カラスが屋上を低く飛んだ。ジャンプで跳び越えた"),
                ko: ("탑의 까마귀 사육사가 날린 까마귀에 쓸렸다", "까마귀가 옥상을 낮게 날았다. 점프로 넘어갈 수 있었다"),
                en: ("Swept by the Tower Raven Keeper's Raven", "The raven flew low across the roof. A jump would have cleared it"),
                fr: ("Balayé par le corbeau du gardien de la tour", "Le corbeau volait au ras du toit. Un saut passait par-dessus"),
                es: ("Barrido por el cuervo del guardián de la torre", "El cuervo voló a ras de la azotea. Un salto lo superaba")
            )
        case "barcelona.mosaicDragon":
            return lines(
                zh: ("被马赛克龙的尾巴扫中", "尾巴贴着屋顶横扫，应该跳起来躲开"),
                ja: ("モザイクの竜の尻尾に払われた", "尻尾が屋上を低く払った。ジャンプで跳び越えた"),
                ko: ("모자이크 용의 꼬리에 쓸렸다", "꼬리가 옥상을 낮게 쓸었다. 점프로 넘어갈 수 있었다"),
                en: ("Swept by the Mosaic Dragon's Tail", "The tail swept low across the roof. A jump would have cleared it"),
                fr: ("Balayé par la queue du dragon en mosaïque", "La queue balayait le toit au ras du sol. Un saut passait par-dessus"),
                es: ("Barrido por la cola del dragón de mosaico", "La cola barrió la azotea a ras de suelo. Un salto la superaba")
            )
        case "barcelona.casteller":
            return lines(
                zh: ("被叠人塔扔下的黑腰带砸中", "黑腰带落向标记区域，应该走出去"),
                ja: ("カステリェールの黒い帯に潰された", "帯が印の付いた場所に落ちた。そこから退いていればよかった"),
                ko: ("카스텔 탑에서 떨어진 검은 띠에 깔렸다", "띠가 표시된 구역에 떨어졌다. 그곳에서 비켜났어야 했다"),
                en: ("Crushed by the Casteller's Black Sash", "The sash landed on the marked patch. Stepping off it was the way out"),
                fr: ("Écrasé par l'écharpe du casteller", "L'écharpe est tombée sur la zone marquée. Il fallait la quitter"),
                es: ("Aplastado por la faja del casteller", "La faja cayó sobre la zona marcada. Había que salir de ella")
            )
        case "beijing.giantPanda":
            return lines(
                zh: ("撞上了坐下的大熊猫", "熊猫坐下挡住了屋顶，应该跳过去"),
                ja: ("座り込んだパンダにぶつかった", "パンダが屋上を塞いでいた。ジャンプで跳び越えた"),
                ko: ("주저앉은 판다에 부딪혔다", "판다가 옥상을 막고 있었다. 점프로 넘어갈 수 있었다"),
                en: ("Bumped into the Sitting Giant Panda", "The panda sat down and blocked the roof. A jump would have cleared it"),
                fr: ("Percuté par le panda géant assis", "Le panda s'est assis et bloquait le toit. Un saut passait par-dessus"),
                es: ("Choque contra el panda gigante sentado", "El panda se sentó y bloqueó la azotea. Un salto lo superaba")
            )
        case "beijing.hutongLocal":
            return lines(
                zh: ("撞上胡同居民甩出的扁担", "扁担横在站立高度，应该下滑滑铲穿过去"),
                ja: ("フートンの住人の天秤棒に当たった", "天秤棒が立った高さで振られた。スライディングでくぐれた"),
                ko: ("후퉁 주민의 멜대에 부딪혔다", "멜대가 선 높이로 휘둘렸다. 슬라이딩으로 지나갈 수 있었다"),
                en: ("Hit by the Hutong Local's Shoulder Pole", "The shoulder pole swung out at standing height. A slide would have passed under it"),
                fr: ("Percuté par la palanche de l'habitant du hutong", "La palanche barrait le toit à hauteur d'homme. Une glissade passait dessous"),
                es: ("Golpeado por el palo del vecino del hutong", "El palo cruzaba a la altura de pie. Un deslizamiento pasaba por debajo")
            )
        case "shanghai.bundQipao":
            return lines(
                zh: ("撞上外滩旗袍女士的折扇", "打开的折扇横在站立高度，应该下滑滑铲穿过去"),
                ja: ("バンドのチャイナドレスの女性の扇子に当たった", "開いた扇子が立った高さで構えられていた。スライディングでくぐれた"),
                ko: ("와이탄 치파오 여인의 부채에 부딪혔다", "펼친 부채가 선 높이에 걸려 있었다. 슬라이딩으로 지나갈 수 있었다"),
                en: ("Hit by the Bund Qipao Lady's Fan", "The open fan was held at standing height. A slide would have passed under it"),
                fr: ("Percuté par l'éventail de la dame en qipao", "L'éventail ouvert barrait le toit à hauteur d'homme. Une glissade passait dessous"),
                es: ("Golpeado por el abanico de la dama del qipao", "El abanico abierto cruzaba a la altura de pie. Un deslizamiento pasaba por debajo")
            )
        case "shanghai.dockWorker":
            return lines(
                zh: ("被黄浦江码头工人扔下的货箱砸中", "货箱落向标记区域，应该走出去"),
                ja: ("黄浦江の波止場の作業員の木箱に潰された", "木箱が印の付いた場所に落ちた。そこから退いていればよかった"),
                ko: ("황푸 부두 노동자의 화물 상자에 깔렸다", "상자가 표시된 구역에 떨어졌다. 그곳에서 비켜났어야 했다"),
                en: ("Crushed by the Huangpu Dock Worker's Crate", "The crate landed on the marked patch. Stepping off it was the way out"),
                fr: ("Écrasé par la caisse du docker du Huangpu", "La caisse est tombée sur la zone marquée. Il fallait la quitter"),
                es: ("Aplastado por la caja del estibador del Huangpu", "La caja cayó sobre la zona marcada. Había que salir de ella")
            )
        case "bangkok.elephant":
            return lines(
                zh: ("被曼谷大象的鼻子扫中", "象鼻贴着屋顶横扫，应该跳起来躲开"),
                ja: ("バンコクの象の鼻に払われた", "鼻が屋上を低く払った。ジャンプで跳び越えた"),
                ko: ("방콕 코끼리의 코에 쓸렸다", "코가 옥상을 낮게 쓸었다. 점프로 넘어갈 수 있었다"),
                en: ("Swept by the Bangkok Elephant's Trunk", "The trunk swept low across the roof. A jump would have cleared it"),
                fr: ("Balayé par la trompe de l'éléphant de Bangkok", "La trompe balayait le toit au ras du sol. Un saut passait par-dessus"),
                es: ("Barrido por la trompa del elefante de Bangkok", "La trompa barrió la azotea a ras de suelo. Un salto la superaba")
            )
        case "bangkok.tukTukDriver":
            return lines(
                zh: ("撞上嘟嘟车司机甩出的车棚框", "车棚框横在站立高度，应该下滑滑铲穿过去"),
                ja: ("トゥクトゥク運転手の幌の枠に当たった", "枠が立った高さで振られた。スライディングでくぐれた"),
                ko: ("툭툭 운전사의 차양 틀에 부딪혔다", "차양 틀이 선 높이로 휘둘렸다. 슬라이딩으로 지나갈 수 있었다"),
                en: ("Hit by the Tuk-Tuk Driver's Canopy Frame", "The canopy frame swung out at standing height. A slide would have passed under it"),
                fr: ("Percuté par l'armature du tuk-tuk", "L'armature barrait le toit à hauteur d'homme. Une glissade passait dessous"),
                es: ("Golpeado por el marco del tuk-tuk", "El marco cruzaba a la altura de pie. Un deslizamiento pasaba por debajo")
            )
        default:
            return genericCityCastEpitaph(dodge: dodge)
        }
    }

    /// Used when the character that struck is no longer on screen: the dodge is still named.
    public static func genericCityCastEpitaph(dodge: CityDodge) -> (title: String, flavor: String) {
        let title = pick(
            zh: "被城市人物击中", ja: "街のキャラクターに当たった", ko: "도시의 캐릭터에게 맞았다",
            en: "Hit by a City Character", fr: "Touché par un personnage de la ville", es: "Alcanzado por un personaje de la ciudad"
        )
        let flavor: String
        switch dodge {
        case .slide:
            flavor = pick(
                zh: "攻击横在站立高度，应该下滑滑铲穿过去", ja: "攻撃が立った高さで来た。スライディングでくぐれた",
                ko: "공격이 선 높이로 왔다. 슬라이딩으로 지나갈 수 있었다", en: "The attack came at standing height. A slide would have passed under it",
                fr: "L'attaque arrivait à hauteur d'homme. Une glissade passait dessous", es: "El ataque llegó a la altura de pie. Un deslizamiento pasaba por debajo"
            )
        case .jump:
            flavor = pick(
                zh: "攻击贴着屋顶横扫，应该跳起来躲开", ja: "攻撃が屋上を低く払った。ジャンプで跳び越えた",
                ko: "공격이 옥상을 낮게 쓸었다. 점프로 넘어갈 수 있었다", en: "The attack swept low across the roof. A jump would have cleared it",
                fr: "L'attaque balayait le toit au ras du sol. Un saut passait par-dessus", es: "El ataque barrió la azotea a ras de suelo. Un salto lo superaba"
            )
        case .leaveMark:
            flavor = pick(
                zh: "攻击落向标记区域，应该走出去", ja: "攻撃が印の付いた場所に落ちた。そこから退いていればよかった",
                ko: "공격이 표시된 구역에 떨어졌다. 그곳에서 비켜났어야 했다", en: "The attack landed on the marked patch. Stepping off it was the way out",
                fr: "L'attaque est tombée sur la zone marquée. Il fallait la quitter", es: "El ataque cayó sobre la zona marcada. Había que salir de ella"
            )
        }
        return (title, flavor)
    }

    // MARK: - Water

    /// A fall into the water of an endless set piece crossing.
    public static var epitaphWaterTitle: String {
        pick(zh: "掉进了水里", ja: "水に落ちた", ko: "물에 빠졌다", en: "Fell into the Water", fr: "Tombé dans l'eau", es: "Caíste al agua")
    }

    public static var epitaphWaterFlavor: String {
        pick(
            zh: "没跳上船或对岸，下次瞄准落脚点再起跳",
            ja: "船も対岸も外した。次は着地点を見て跳ぼう",
            ko: "배도 건너편도 놓쳤다. 다음엔 발을 디딜 곳을 보고 뛰자",
            en: "Missed the boat and the far roof. Aim the jump at the landing next time",
            fr: "Le bateau et le toit d'en face ont été manqués. Visez la réception la prochaine fois",
            es: "Fallaste el barco y el tejado de enfrente. La próxima vez apunta al aterrizaje"
        )
    }

    private static func lines(
        zh: (String, String), ja: (String, String), ko: (String, String),
        en: (String, String), fr: (String, String), es: (String, String)
    ) -> (title: String, flavor: String) {
        (
            pick(zh: zh.0, ja: ja.0, ko: ko.0, en: en.0, fr: fr.0, es: es.0),
            pick(zh: zh.1, ja: ja.1, ko: ko.1, en: en.1, fr: fr.1, es: es.1)
        )
    }
}
