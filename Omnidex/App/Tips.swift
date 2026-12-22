import SwiftUI
import TipKit

/// 捕捉頁：還沒拍過任何東西時出現
struct FirstCaptureTip: Tip {
    var title: Text { Text("拍下你的第一隻物靈") }
    var message: Text? { Text("拖鞋、馬克杯、路邊的盆栽都可以。深夜或第一次去的地方，更容易遇到稀有物靈！") }
    var image: Image? { Image(systemName: "camera.viewfinder") }
}

/// 卡片詳情：收入第一隻物靈之後，提示可以翻面
struct FlipCardTip: Tip {
    @Parameter
    static var hasCapturedMonster: Bool = false

    var title: Text { Text("翻面看原照片") }
    var message: Text? { Text("卡片背面記錄了它原本的樣子、捕獲時間、地點與天氣。") }
    var image: Image? { Image(systemName: "arrow.triangle.2.circlepath") }

    var rules: [Rule] {
        #Rule(Self.$hasCapturedMonster) { $0 == true }
    }
}

/// 圖鑑：有兩隻以上物靈時，提示長按可以送給好友
struct GiftTip: Tip {
    @Parameter
    static var monsterCount: Int = 0

    var title: Text { Text("長按卡片可以送給好友") }
    var message: Text? { Text("好友收到後會出現在他的圖鑑裡") }
    var image: Image? { Image(systemName: "lightbulb") }

    var rules: [Rule] {
        #Rule(Self.$monsterCount) { $0 >= 2 }
    }
}

/// 對戰：提示設定防守隊伍
struct DefenseTeamTip: Tip {
    @Parameter
    static var hasSetTeam: Bool = false

    var title: Text { Text("設定好防守隊伍") }
    var message: Text? { Text("你離線時好友也能來挑戰。") }
    var image: Image? { Image(systemName: "shield.lefthalf.filled") }

    var rules: [Rule] {
        #Rule(Self.$hasSetTeam) { $0 == false }
    }
}

/// 博士：提示可以問問題
struct AskDoctorTip: Tip {
    var title: Text { Text("問博士任何問題") }
    var message: Text? { Text("博士會真的去查你的圖鑑，例如「我還缺哪些屬性？」") }
    var image: Image? { Image(systemName: "bubble.left.and.text.bubble.right") }
}
