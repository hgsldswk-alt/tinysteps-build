import Foundation

enum Catalog {
    static let all: [Plan] = plans(language: Bundle.main.preferredLocalizations.first ?? "zh-Hans")

    private typealias Translate = (String, String, String) -> String

    static func plans(language: String) -> [Plan] {
        let text: Translate
        if language.lowercased().hasPrefix("zh") {
            text = { zh, _, _ in zh }
        } else if language.lowercased().hasPrefix("ja") {
            text = { _, _, ja in ja }
        } else {
            text = { _, en, _ in en }
        }
        var result: [Plan] = []
        result.append(contentsOf: house(text))
        result.append(contentsOf: work(text))
        result.append(contentsOf: outside(text))
        result.append(contentsOf: errands(text))
        result.append(contentsOf: body(text))
        result.append(contentsOf: people(text))
        result.append(contentsOf: gentle(text))
        for i in result.indices {
            let key = Array(result[i].id.utf8) + Array(repeating: UInt8(0), count: 15)
            for j in result[i].steps.indices {
                result[i].steps[j].id = UUID(uuid: (key[0], key[1], key[2], key[3], key[4], key[5], key[6], key[7],
                                                    key[8], key[9], key[10], key[11], key[12], key[13], key[14], UInt8(j)))
            }
        }
        return result
    }

    private static func house(_ text: Translate) -> [Plan] {
        var result: [Plan] = []
        result.append(Plan(id: "desk", title: text("收拾书桌", "Tidy my desk", "机を片づける"),
                           category: .house, steps: [
            Step(title: text("拿走空杯子", "Take away any empty cups", "空のカップを下げる"), minutes: 1),
            Step(title: text("丢掉桌上的废纸", "Toss the scraps of paper", "いらない紙を捨てる"), minutes: 1),
            Step(title: text("把散落的笔放回笔筒", "Put loose pens back in the pen holder", "散らばったペンをペン立てに戻す"), minutes: 2),
            Step(title: text("把书本摞到一边", "Stack the books off to one side", "本を片側に重ねる"), minutes: 2),
            Step(title: text("擦一下桌面", "Wipe down the desk", "机の上をさっと拭く"), minutes: 1),
            Step(title: text("留下今天要用的东西", "Keep just what I need today", "今日使うものだけ残す"), minutes: 1),
        ]))
        result.append(Plan(id: "dishes", title: text("洗碗", "Wash the dishes", "食器を洗う"),
                           category: .house, steps: [
            Step(title: text("把碗碟收到水槽边", "Bring the dishes to the sink", "食器を流しに集める"), minutes: 1),
            Step(title: text("刮掉食物残渣", "Scrape off any food scraps", "食べ残しを取り除く"), minutes: 1),
            Step(title: text("给海绵挤点洗洁精", "Put a little dish soap on the sponge", "スポンジに洗剤を少しつける"), minutes: 1),
            Step(title: text("先洗杯子和餐具", "Wash the cups and cutlery first", "コップとお箸などを先に洗う"), minutes: 2),
            Step(title: text("再洗碗和盘子", "Wash the bowls and plates", "お茶碗とお皿を洗う"), minutes: 3),
            Step(title: text("冲干净，放到沥水架上", "Rinse and set everything on the rack", "すすいで水切りかごに並べる"), minutes: 2),
        ]))
        result.append(Plan(id: "laundry", title: text("洗衣服", "Start a load of laundry", "洗濯機を回す"),
                           category: .house, steps: [
            Step(title: text("把脏衣服装进篮子", "Gather dirty clothes in a basket", "洗う服をかごに集める"), minutes: 1),
            Step(title: text("挑出可以一起洗的衣服", "Pick one load that can go together", "一緒に洗える服を選ぶ"), minutes: 2),
            Step(title: text("掏空口袋", "Empty the pockets", "ポケットを空にする"), minutes: 1),
            Step(title: text("把衣服放进洗衣机", "Load the washer", "洗濯機に服を入れる"), minutes: 1),
            Step(title: text("按用量加洗衣液", "Measure out the detergent and add it", "分量を見て洗剤を入れる"), minutes: 1),
            Step(title: text("选好程序，按开始", "Pick a cycle and press start", "コースを選んでスタートを押す"), minutes: 1),
        ]))
        result.append(Plan(id: "trash", title: text("倒垃圾", "Take out the trash", "ごみを出す"),
                           category: .house, steps: [
            Step(title: text("拿一只新垃圾袋", "Grab a fresh trash bag", "新しいごみ袋を用意する"), minutes: 1),
            Step(title: text("把旧袋子扎好", "Tie up the full bag", "いっぱいになった袋の口を結ぶ"), minutes: 1),
            Step(title: text("给垃圾桶套上新袋子", "Line the bin with the new bag", "ごみ箱に新しい袋をかける"), minutes: 1),
            Step(title: text("带上钥匙，把垃圾拿下去", "Take my keys and carry the bag out", "鍵を持ってごみ置き場に出す"), minutes: 2),
            Step(title: text("回来洗手", "Wash my hands when I get back", "戻ったら手を洗う"), minutes: 1),
        ]))
        result.append(Plan(id: "bathroom", title: text("打扫浴室", "Freshen up the bathroom", "浴室を掃除する"),
                           category: .house, steps: [
            Step(title: text("把瓶瓶罐罐挪开", "Move the bottles out of the way", "ボトル類をよける"), minutes: 1),
            Step(title: text("清掉排水口的头发", "Clear the hair from the drain", "排水口の髪の毛を取る"), minutes: 1),
            Step(title: text("刷一刷墙角和地面", "Scrub the corners and floor", "隅と床をブラシでこする"), minutes: 2),
            Step(title: text("冲掉泡沫和污水", "Rinse away the suds and dirt", "泡と汚れを洗い流す"), minutes: 2),
            Step(title: text("擦干水龙头", "Dry the faucet", "蛇口の水気を拭き取る"), minutes: 1),
            Step(title: text("放回洗浴用品，通通风", "Put the bottles back and air the room", "ボトルを戻して換気する"), minutes: 1),
        ]))
        result.append(Plan(id: "bed", title: text("铺床", "Make the bed", "ベッドを整える"),
                           category: .house, steps: [
            Step(title: text("把床上的衣服拿走", "Move any clothes off the bed", "ベッドの上の服をよける"), minutes: 1),
            Step(title: text("拉平床单", "Smooth out the sheet", "シーツのしわを伸ばす"), minutes: 1),
            Step(title: text("把被子铺开", "Spread out the covers", "掛け布団を広げる"), minutes: 1),
            Step(title: text("拍拍枕头，摆回床头", "Fluff the pillows and put them back", "枕を軽くたたいて元に戻す"), minutes: 1),
        ]))
        result.append(Plan(id: "fold", title: text("叠好一篮衣服", "Fold a basket of laundry", "洗濯物をたたむ"),
                           category: .house, steps: [
            Step(title: text("在床上腾一小块地方", "Clear a small spot on the bed", "ベッドの上に少し場所を空ける"), minutes: 1),
            Step(title: text("先叠毛巾", "Fold the towels first", "タオルからたたむ"), minutes: 2),
            Step(title: text("把袜子配成对", "Pair up the socks", "靴下をそろえる"), minutes: 2),
            Step(title: text("把上衣和裤子分开叠", "Fold tops and pants into separate piles", "上着とズボンを分けてたたむ"), minutes: 3),
            Step(title: text("把每摞衣服放回抽屉", "Put each stack in its drawer", "たたんだものを引き出しにしまう"), minutes: 2),
        ]))
        result.append(Plan(id: "fridge", title: text("清理一层冰箱", "Clean one fridge shelf", "冷蔵庫を一段だけ片づける"),
                           category: .house, steps: [
            Step(title: text("挑一层，把东西拿出来", "Choose a shelf and take everything off", "一段選んで中身を出す"), minutes: 1),
            Step(title: text("挑出要丢掉的东西", "Set aside what needs to go", "処分するものをよける"), minutes: 2),
            Step(title: text("擦掉架子上的污渍", "Wipe up any spills", "棚の汚れを拭き取る"), minutes: 1),
            Step(title: text("把同类食物放一起", "Group similar foods together", "同じ種類の食品をまとめる"), minutes: 1),
            Step(title: text("先要吃的放在前排", "Put what I’ll use soon at the front", "早めに食べるものを手前に置く"), minutes: 1),
        ]))
        result.append(Plan(id: "plants", title: text("给绿植浇水", "Water the plants", "鉢植えに水をやる"),
                           category: .house, steps: [
            Step(title: text("拿起浇水壶", "Pick up the watering can", "じょうろを手に取る"), minutes: 1),
            Step(title: text("接半壶水", "Fill it halfway", "半分ほど水を入れる"), minutes: 1),
            Step(title: text("摸摸盆土，看看哪盆缺水", "Feel the soil to see which plants need water", "土に触れて乾き具合を確かめる"), minutes: 1),
            Step(title: text("给需要的那几盆慢慢浇水", "Slowly water the ones that need it", "水が必要な鉢にゆっくり注ぐ"), minutes: 2),
            Step(title: text("倒掉托盘里的积水", "Empty the saucers", "受け皿にたまった水を捨てる"), minutes: 1),
        ]))
        result.append(Plan(id: "floor", title: text("扫一间屋子", "Sweep one room", "一部屋だけ掃く"),
                           category: .house, steps: [
            Step(title: text("把地上的东西放进筐里", "Pick loose items up into a basket", "床のものをかごに集める"), minutes: 1),
            Step(title: text("拿来扫把和簸箕", "Get the broom and dustpan", "ほうきとちりとりを出す"), minutes: 1),
            Step(title: text("从最里面的角落往外扫", "Sweep from the far corner toward the door", "奥の隅から入口に向かって掃く"), minutes: 2),
            Step(title: text("把灰扫进簸箕", "Sweep the dust into the pan", "ごみをちりとりに集める"), minutes: 1),
            Step(title: text("倒掉灰，收好工具", "Empty the pan and put everything away", "ごみを捨てて道具をしまう"), minutes: 1),
        ]))
        result.append(Plan(id: "entry", title: text("整理玄关", "Clear the entryway", "玄関を整える"),
                           category: .house, steps: [
            Step(title: text("把鞋子配成双", "Match up the shoes", "靴を左右そろえる"), minutes: 1),
            Step(title: text("把不常穿的鞋收进柜子", "Put away shoes I rarely wear", "出番の少ない靴をしまう"), minutes: 2),
            Step(title: text("挂好包和外套", "Hang up bags and coats", "かばんと上着を掛ける"), minutes: 1),
            Step(title: text("把钥匙放到固定的位置", "Put my keys in their usual spot", "鍵を定位置に置く"), minutes: 1),
        ]))
        result.append(Plan(id: "sheets", title: text("换床单", "Change the sheets", "シーツを替える"),
                           category: .house, steps: [
            Step(title: text("找一套干净床品", "Get a clean set of sheets", "洗ってあるシーツと枕カバーを出す"), minutes: 1),
            Step(title: text("把枕头和被子挪到一边", "Set the pillows and covers aside", "枕と掛け布団をよける"), minutes: 1),
            Step(title: text("取下旧床单和枕套", "Strip the sheet and pillowcases", "古いシーツと枕カバーを外す"), minutes: 2),
            Step(title: text("先套住床垫两角，再拉平", "Fit two corners first, then smooth the sheet", "シーツの角を二つかけてから全体を伸ばす"), minutes: 2),
            Step(title: text("套好枕套，放回被子", "Change the pillowcases and replace the covers", "枕カバーをつけて布団を戻す"), minutes: 2),
            Step(title: text("旧床单和枕套放进洗衣篮", "Drop the used linens into the hamper", "使ったシーツとカバーを洗濯かごに入れる"), minutes: 1),
        ]))
        return result
    }

    private static func work(_ text: Translate) -> [Plan] {
        var result: [Plan] = []
        result.append(Plan(id: "report", title: text("写报告", "Start a report", "レポートを書き始める"),
                           category: .work, steps: [
            Step(title: text("打开一个空白文档", "Open a blank document", "新しい文書を開く"), minutes: 1),
            Step(title: text("先写个临时标题", "Give it a working title", "仮のタイトルをつける"), minutes: 1),
            Step(title: text("用一句话写下想说的事", "Sum up the main point in one sentence", "伝えたいことを一文で書く"), minutes: 2),
            Step(title: text("列出三个小标题", "List three section headings", "見出しを三つ並べる"), minutes: 3),
            Step(title: text("给第一个小标题补一个例子", "Add one example under the first heading", "最初の見出しに例を一つ添える"), minutes: 3),
            Step(title: text("标出下次从哪儿接着写", "Mark where to pick up next time", "次に書くところに印をつける"), minutes: 1),
        ]))
        result.append(Plan(id: "review", title: text("开始复习", "Start a study session", "復習に取りかかる"),
                           category: .work, steps: [
            Step(title: text("挑一门今天想看的课", "Choose one subject for today", "今日見る科目を一つ選ぶ"), minutes: 1),
            Step(title: text("把笔记翻到上次停下的地方", "Open my notes where I left off", "前回の続きのページを開く"), minutes: 1),
            Step(title: text("读一小段，圈一个关键词", "Read a paragraph and circle a key word", "一段落読んで大事な言葉を一つ囲む"), minutes: 2),
            Step(title: text("合上笔记，试着说一遍", "Close my notes and explain it out loud", "ノートを閉じて自分の言葉で説明する"), minutes: 2),
            Step(title: text("翻回去看漏了什么", "Check what I missed", "見落としたところを確認する"), minutes: 1),
        ]))
        result.append(Plan(id: "email", title: text("回邮件", "Reply to an email", "メールに返信する"),
                           category: .work, steps: [
            Step(title: text("打开要回的那封邮件", "Open the email I need to answer", "返事をするメールを開く"), minutes: 1),
            Step(title: text("找出对方最想知道的事", "Find the main question", "相手が知りたいことを確認する"), minutes: 1),
            Step(title: text("先写一句直接的答复", "Write a one-sentence answer", "まず答えを一文で書く"), minutes: 2),
            Step(title: text("补上称呼和结尾", "Add a greeting and a sign-off", "宛名と結びの言葉を添える"), minutes: 1),
            Step(title: text("核对收件人和附件，发送", "Check the recipients and attachments, then send", "宛先と添付ファイルを確認して送る"), minutes: 1),
        ]))
        result.append(Plan(id: "files", title: text("整理文件", "Organize my files", "ファイルを整理する"),
                           category: .work, steps: [
            Step(title: text("打开下载文件夹", "Open the Downloads folder", "ダウンロードフォルダを開く"), minutes: 1),
            Step(title: text("按修改时间排序", "Sort by date modified", "更新日順に並べ替える"), minutes: 1),
            Step(title: text("选出同一个项目的文件", "Select files from one project", "同じ案件のファイルを選ぶ"), minutes: 2),
            Step(title: text("建个文件夹，把它们移进去", "Move them into a new folder", "新しいフォルダを作って移す"), minutes: 1),
            Step(title: text("给最常用的文件起个好找的名字", "Give the file I use most a clear name", "よく使うファイルに探しやすい名前をつける"), minutes: 2),
        ]))
        result.append(Plan(id: "meeting", title: text("准备开会", "Get ready for a meeting", "会議の準備をする"),
                           category: .work, steps: [
            Step(title: text("打开会议邀请", "Open the meeting invite", "会議の案内を開く"), minutes: 1),
            Step(title: text("确认时间和地点或链接", "Check the time and location or link", "時間と場所か参加用リンクを確認する"), minutes: 1),
            Step(title: text("在议程里找出和我有关的部分", "Find my part of the agenda", "議題の中から自分に関わる部分を探す"), minutes: 2),
            Step(title: text("写下一个想问的问题", "Write down one question", "聞いておきたいことを一つ書く"), minutes: 2),
            Step(title: text("打开要用的资料", "Open the files I’ll need", "使う資料を開いておく"), minutes: 1),
        ]))
        result.append(Plan(id: "read", title: text("读几页书", "Read a few pages", "本を数ページ読む"),
                           category: .work, steps: [
            Step(title: text("把书拿到手边", "Bring the book within reach", "本を手元に置く"), minutes: 1),
            Step(title: text("翻到书签那一页", "Open to the bookmark", "しおりのページを開く"), minutes: 1),
            Step(title: text("先读完第一段", "Read just the first paragraph", "まず最初の段落を読む"), minutes: 1),
            Step(title: text("接着读到下一个小标题", "Read on to the next heading", "次の見出しまで読み進める"), minutes: 3),
            Step(title: text("夹好书签", "Mark my place", "しおりを挟む"), minutes: 1),
        ]))
        result.append(Plan(id: "homework", title: text("动手写作业", "Start my homework", "宿題に取りかかる"),
                           category: .work, steps: [
            Step(title: text("拿出作业和笔", "Get the assignment and a pen", "宿題とペンを出す"), minutes: 1),
            Step(title: text("读一遍第一题", "Read the first question", "最初の問題を読む"), minutes: 1),
            Step(title: text("划出题目问的是什么", "Underline what it’s asking", "何を聞かれているか線を引く"), minutes: 1),
            Step(title: text("写下已经知道的条件", "Write down what I know", "分かっていることを書き出す"), minutes: 2),
            Step(title: text("试着写出第一步解法", "Try the first step of a solution", "解き方の最初の一行を書いてみる"), minutes: 3),
        ]))
        result.append(Plan(id: "slides", title: text("做演示文稿", "Outline a slide deck", "発表スライドの骨組みを作る"),
                           category: .work, steps: [
            Step(title: text("打开一份空白演示文稿", "Start a blank presentation", "新しいスライドを開く"), minutes: 1),
            Step(title: text("写一句想让大家记住的话", "Write one takeaway for the audience", "覚えて帰ってほしいことを一文で書く"), minutes: 1),
            Step(title: text("把这句话放到结尾页", "Put that sentence on the final slide", "その一文を最後のページに置く"), minutes: 2),
            Step(title: text("在前面加一页，写出问题", "Add a slide before it with the question", "その前に問いかけのページを足す"), minutes: 2),
            Step(title: text("给中间一页配个例子", "Add an example on a slide in between", "間に一枚足して具体例を入れる"), minutes: 3),
        ]))
        result.append(Plan(id: "cv", title: text("更新简历", "Update my résumé", "職務経歴書を更新する"),
                           category: .work, steps: [
            Step(title: text("找到上次投递的版本", "Find the last version I sent", "前回送ったファイルを探す"), minutes: 1),
            Step(title: text("另存一份，标上今天的日期", "Save a copy with today’s date", "今日の日付をつけて別名で保存する"), minutes: 1),
            Step(title: text("补上最近做过的一个项目", "Add one recent project", "最近携わった仕事を一つ加える"), minutes: 2),
            Step(title: text("写清楚我具体做了什么", "Describe my part in it", "自分が担当した内容を書く"), minutes: 2),
            Step(title: text("检查联系方式是否还准确", "Check that my contact details are current", "連絡先が今も正しいか確認する"), minutes: 1),
        ]))
        result.append(Plan(id: "words", title: text("记几个新单词", "Learn a few words", "新しい単語を覚える"),
                           category: .work, steps: [
            Step(title: text("挑三个今天想记的词", "Pick three words for today", "今日覚えたい単語を三つ選ぶ"), minutes: 1),
            Step(title: text("把每个词读出声", "Say each word out loud", "一つずつ声に出す"), minutes: 1),
            Step(title: text("给每个词写个短例句", "Write a short sentence for each", "それぞれ短い例文を作る"), minutes: 2),
            Step(title: text("遮住释义，回想一下", "Cover the meanings and try to recall them", "意味を隠して思い出してみる"), minutes: 1),
            Step(title: text("标出明天想再看的词", "Mark any words to revisit tomorrow", "明日もう一度見る単語に印をつける"), minutes: 1),
        ]))
        result.append(Plan(id: "notes", title: text("整理课堂笔记", "Tidy up class notes", "授業のノートを整理する"),
                           category: .work, steps: [
            Step(title: text("翻到最近一堂课的笔记", "Find the notes from my last class", "直近の授業のページを開く"), minutes: 1),
            Step(title: text("补上日期和主题", "Add the date and topic", "日付とテーマを書き足す"), minutes: 1),
            Step(title: text("用横线把不同话题分开", "Draw lines between topics", "話題の区切りに線を引く"), minutes: 2),
            Step(title: text("在不懂的地方画个问号", "Put a question mark by anything unclear", "分からないところに疑問符をつける"), minutes: 2),
            Step(title: text("在页尾写一句小结", "Write a one-line summary at the bottom", "ページの下に一行でまとめる"), minutes: 1),
        ]))
        result.append(Plan(id: "wrap", title: text("下班前收尾", "Wrap up the workday", "仕事を切り上げる"),
                           category: .work, steps: [
            Step(title: text("保存手头的文件", "Save the files I’m working on", "作業中のファイルを保存する"), minutes: 1),
            Step(title: text("记下还没做完的事", "Jot down what’s unfinished", "途中の作業をメモする"), minutes: 2),
            Step(title: text("圈出明天的第一件事", "Circle tomorrow’s first task", "明日最初にすることを丸で囲む"), minutes: 1),
            Step(title: text("关掉不用的窗口", "Close windows I no longer need", "使い終わったウィンドウを閉じる"), minutes: 1),
            Step(title: text("把水杯带走", "Take my cup with me", "飲み終えたカップを下げる"), minutes: 1),
        ]))
        return result
    }

    private static func outside(_ text: Translate) -> [Plan] {
        var result: [Plan] = []
        result.append(Plan(id: "leave", title: text("出门准备", "Get out the door", "出かける準備をする"),
                           category: .outside, steps: [
            Step(title: text("看一眼窗外的天气", "Check the weather outside", "窓の外の天気を見る"), minutes: 1),
            Step(title: text("换好出门的衣服", "Get dressed to go out", "外出着に着替える"), minutes: 2),
            Step(title: text("摸摸手机、钥匙和钱包都在不在", "Check for my phone, keys and wallet", "スマホと鍵と財布を確認する"), minutes: 1),
            Step(title: text("把今天要带的东西放进包里", "Pack what I need today", "今日必要なものをかばんに入れる"), minutes: 1),
            Step(title: text("穿上鞋，带好包", "Put on my shoes and grab my bag", "靴を履いてかばんを持つ"), minutes: 1),
            Step(title: text("出门，锁好门", "Step out and lock the door", "外に出て鍵をかける"), minutes: 1),
        ]))
        result.append(Plan(id: "pack", title: text("旅行打包", "Pack for a trip", "旅行の荷造りをする"),
                           category: .outside, steps: [
            Step(title: text("把行李箱打开", "Open the suitcase", "スーツケースを開く"), minutes: 1),
            Step(title: text("数一数要住几个晚上", "Count the nights away", "何泊するか確認する"), minutes: 1),
            Step(title: text("按天配好换洗衣服", "Pick an outfit for each day", "日数に合わせて着替えをそろえる"), minutes: 3),
            Step(title: text("把洗漱用品装进小袋", "Pack toiletries in a small pouch", "洗面用具をポーチに入れる"), minutes: 2),
            Step(title: text("放入充电器和线", "Add chargers and cables", "充電器とケーブルを入れる"), minutes: 1),
            Step(title: text("把证件和车票放在随身包里", "Keep ID and tickets in my day bag", "身分証と切符は手荷物に入れる"), minutes: 1),
            Step(title: text("对照清单看一遍，拉上拉链", "Check the list and zip up the bag", "持ち物リストを見てファスナーを閉める"), minutes: 2),
        ]))
        result.append(Plan(id: "groceries", title: text("去买菜", "Go grocery shopping", "食料品を買いに行く"),
                           category: .outside, steps: [
            Step(title: text("看看冰箱里还剩什么", "See what’s left in the fridge", "冷蔵庫の中を見る"), minutes: 1),
            Step(title: text("写下最需要的三样东西", "List three things I need most", "まず必要なものを三つ書く"), minutes: 2),
            Step(title: text("带上购物袋和钱包", "Grab a shopping bag and my wallet", "買い物袋と財布を持つ"), minutes: 1),
            Step(title: text("到店里先找清单上的第一样", "At the store, find the first item", "店に着いたら最初の一品を探す"), minutes: 3),
            Step(title: text("拿齐剩下的东西，去结账", "Pick up the rest and check out", "残りのものを選んでレジに並ぶ"), minutes: 3),
        ]))
        result.append(Plan(id: "parcel", title: text("去取快递", "Pick up a package", "荷物を受け取りに行く"),
                           category: .outside, steps: [
            Step(title: text("找到取件通知", "Find the pickup notice", "受け取りのお知らせを開く"), minutes: 1),
            Step(title: text("确认取件点和开放时间", "Check the pickup point and hours", "受け取り場所と営業時間を確認する"), minutes: 1),
            Step(title: text("备好取件码或证件", "Get my code or ID ready", "受け取り番号か身分証を用意する"), minutes: 1),
            Step(title: text("带上装得下的袋子", "Take a bag big enough for the package", "荷物が入る袋を持つ"), minutes: 1),
            Step(title: text("到取件点核对姓名，领走包裹", "Check the name at pickup and collect the package", "受け取り場所で名前を確認して荷物を受け取る"), minutes: 3),
        ]))
        result.append(Plan(id: "train", title: text("准备坐火车", "Get ready for a train ride", "電車に乗る準備をする"),
                           category: .outside, steps: [
            Step(title: text("打开车票或乘车信息", "Pull up my ticket or route", "切符か乗り換え案内を開く"), minutes: 1),
            Step(title: text("核对出发车站和时间", "Check the departure station and time", "出発駅と時刻を確かめる"), minutes: 1),
            Step(title: text("看一眼要从哪个入口进站", "Find the right station entrance", "どの入口から入るか見る"), minutes: 1),
            Step(title: text("把车票或交通卡放在顺手处", "Keep my ticket or pass within reach", "切符か交通系カードを取り出しやすい所に入れる"), minutes: 1),
            Step(title: text("拿好行李，出发去车站", "Grab my bags and head to the station", "荷物を持って駅に向かう"), minutes: 1),
        ]))
        result.append(Plan(id: "rain", title: text("雨天出门", "Head out in the rain", "雨の日に出かける"),
                           category: .outside, steps: [
            Step(title: text("拿一把伞放在门边", "Set an umbrella by the door", "玄関に傘を一本出す"), minutes: 1),
            Step(title: text("把纸质文件装进防水袋", "Slip papers into a waterproof pouch", "書類を防水ケースに入れる"), minutes: 1),
            Step(title: text("带一条小毛巾", "Pack a small towel", "小さなタオルを入れる"), minutes: 1),
            Step(title: text("换双不怕湿的鞋", "Put on shoes that can get wet", "ぬれてもいい靴を履く"), minutes: 1),
            Step(title: text("拿上伞和包出门", "Take my umbrella and bag and head out", "傘とかばんを持って出る"), minutes: 1),
        ]))
        result.append(Plan(id: "library", title: text("去图书馆还书", "Return library books", "図書館に本を返す"),
                           category: .outside, steps: [
            Step(title: text("查一下借阅记录", "Check my list of borrowed books", "借りている本の一覧を見る"), minutes: 1),
            Step(title: text("把要还的书找齐", "Gather the books I’m returning", "返す本を集める"), minutes: 2),
            Step(title: text("取出自己的书签和便签", "Remove my bookmarks and notes", "自分のしおりや付箋を外す"), minutes: 1),
            Step(title: text("把书装进结实的袋子", "Put the books in a sturdy bag", "丈夫な袋に本を入れる"), minutes: 1),
            Step(title: text("到馆后先去还书处", "At the library, head to the returns desk", "着いたらまず返却口に向かう"), minutes: 2),
        ]))
        result.append(Plan(id: "schoolbag", title: text("整理明天的书包", "Pack tomorrow’s school bag", "明日の通学かばんを用意する"),
                           category: .outside, steps: [
            Step(title: text("把书包里的东西倒出来", "Empty my school bag", "かばんの中身を出す"), minutes: 1),
            Step(title: text("看一眼明天的课表", "Check tomorrow’s classes", "明日の時間割を見る"), minutes: 1),
            Step(title: text("放入要用的课本和笔记本", "Pack the right books and notebooks", "必要な教科書とノートを入れる"), minutes: 2),
            Step(title: text("带上作业和笔袋", "Add homework and my pencil case", "宿題と筆箱を入れる"), minutes: 1),
            Step(title: text("把书包放在门边", "Leave the bag by the door", "かばんを玄関に置く"), minutes: 1),
        ]))
        result.append(Plan(id: "gym", title: text("准备运动包", "Pack a gym bag", "運動用のかばんを用意する"),
                           category: .outside, steps: [
            Step(title: text("找出运动包", "Get my gym bag", "運動用のかばんを出す"), minutes: 1),
            Step(title: text("装入运动服和袜子", "Pack workout clothes and socks", "運動着と靴下を入れる"), minutes: 2),
            Step(title: text("把鞋装进单独的袋子", "Put shoes in a separate bag", "靴を別の袋に入れる"), minutes: 1),
            Step(title: text("放一条干净毛巾", "Add a clean towel", "清潔なタオルを入れる"), minutes: 1),
            Step(title: text("装满水壶，拧好盖子", "Fill my bottle and tighten the cap", "水筒に水を入れてふたを閉める"), minutes: 1),
        ]))
        result.append(Plan(id: "picnic", title: text("准备去野餐", "Pack for a picnic", "ピクニックの準備をする"),
                           category: .outside, steps: [
            Step(title: text("找出野餐垫", "Get the picnic blanket", "レジャーシートを出す"), minutes: 1),
            Step(title: text("把点心装进盒子", "Put snacks into a container", "おやつを容器に入れる"), minutes: 2),
            Step(title: text("装好饮用水", "Pack drinking water", "飲み水を用意する"), minutes: 1),
            Step(title: text("带上纸巾和垃圾袋", "Add napkins and a trash bag", "ティッシュとごみ袋を入れる"), minutes: 1),
            Step(title: text("把东西装进一个提袋", "Put everything in one tote", "一つのトートバッグにまとめる"), minutes: 1),
        ]))
        result.append(Plan(id: "dog", title: text("带狗狗出门", "Take the dog out", "犬の散歩に出かける"),
                           category: .outside, steps: [
            Step(title: text("拿好牵引绳", "Pick up the leash", "リードを手に取る"), minutes: 1),
            Step(title: text("口袋里放几个拾便袋", "Pocket a few waste bags", "処理用の袋をポケットに入れる"), minutes: 1),
            Step(title: text("带上水和钥匙", "Get water and my keys", "水と鍵を持つ"), minutes: 1),
            Step(title: text("给狗狗扣好牵引绳", "Clip on the leash", "リードをしっかりつける"), minutes: 1),
            Step(title: text("一起走到第一个路口", "Walk together to the first corner", "一緒に最初の角まで歩く"), minutes: 2),
        ]))
        result.append(Plan(id: "commute", title: text("准备去上班", "Get ready for my commute", "出勤の準備をする"),
                           category: .outside, steps: [
            Step(title: text("把工作包放到门口", "Put my work bag by the door", "仕事用のかばんを玄関に置く"), minutes: 1),
            Step(title: text("把工牌放进外袋", "Slip my work badge in the outer pocket", "社員証を外ポケットに入れる"), minutes: 1),
            Step(title: text("查看今天要带的文件", "Check which papers I need today", "今日持っていく書類を確認する"), minutes: 1),
            Step(title: text("装好午餐和水杯", "Pack lunch and my water bottle", "お弁当と水筒を入れる"), minutes: 1),
            Step(title: text("带上交通卡和钥匙出门", "Head out with my transit pass and keys", "定期券と鍵を持って家を出る"), minutes: 1),
        ]))
        return result
    }

    private static func errands(_ text: Translate) -> [Plan] {
        var result: [Plan] = []
        result.append(Plan(id: "ward", title: text("去区役所办事", "Visit the local ward office", "区役所で手続きをする"),
                           category: .errands, steps: [
            Step(title: text("写下这次要办的事", "Write down what I need to do", "今日の用件をメモする"), minutes: 1),
            Step(title: text("查好负责的窗口和受理时间", "Look up the right counter and opening hours", "担当窓口と受付時間を調べる"), minutes: 2),
            Step(title: text("对照官方清单准备材料", "Gather the documents on the official list", "公式の案内を見て必要書類をそろえる"), minutes: 2),
            Step(title: text("把证件和材料装进文件袋", "Put my ID and papers in a folder", "身分証と書類をファイルに入れる"), minutes: 1),
            Step(title: text("到大厅后先找咨询台", "Look for the information desk when I arrive", "着いたら総合案内を探す"), minutes: 2),
            Step(title: text("离开前收好回执和证件", "Collect my receipt and ID before leaving", "帰る前に控えと身分証をしまう"), minutes: 1),
        ]))
        result.append(Plan(id: "tax", title: text("报税准备", "Get tax paperwork together", "確定申告の準備をする"),
                           category: .errands, steps: [
            Step(title: text("确认要整理的是哪一年的资料", "Check which year I’m gathering records for", "何年分の資料を集めるか確認する"), minutes: 1),
            Step(title: text("用年份命名一个文件夹", "Make a folder with that year as its name", "年を名前にしたフォルダを作る"), minutes: 1),
            Step(title: text("找出一份收入记录放进去", "Put one income record in the folder", "収入が分かる書類を一つ入れる"), minutes: 2),
            Step(title: text("把手头的收据按月份分开", "Sort the receipts I have by month", "手元の領収書を月ごとに分ける"), minutes: 3),
            Step(title: text("照官方清单记下缺的材料", "Check the official list and note missing items", "公式の一覧と照らして足りないものを書き出す"), minutes: 2),
        ]))
        result.append(Plan(id: "dentist", title: text("预约看牙", "Book a dental appointment", "歯医者を予約する"),
                           category: .errands, steps: [
            Step(title: text("找出牙科诊所的联系方式", "Find the dentist’s contact details", "歯科医院の連絡先を探す"), minutes: 1),
            Step(title: text("挑两个方便的时间段", "Choose two time slots that work", "都合のいい時間を二つ選ぶ"), minutes: 1),
            Step(title: text("写下这次想预约的事项", "Note what the appointment is for", "予約の目的を一言メモする"), minutes: 1),
            Step(title: text("打电话或打开预约页选时间", "Call or use the booking page to pick a time", "電話か予約ページで日時を決める"), minutes: 3),
            Step(title: text("记下确认好的日期和地点", "Save the confirmed date and address", "決まった日時と場所を控える"), minutes: 1),
        ]))
        result.append(Plan(id: "return", title: text("办理退货", "Start a return", "返品の手続きをする"),
                           category: .errands, steps: [
            Step(title: text("打开对应的订单", "Open the order", "該当の注文を開く"), minutes: 1),
            Step(title: text("看一眼退货期限和条件", "Check the return window and conditions", "返品期限と条件を確認する"), minutes: 1),
            Step(title: text("选好原因，提交申请", "Select the reason and submit the request", "理由を選んで申し込む"), minutes: 2),
            Step(title: text("按提示装好商品和配件", "Pack the item and accessories as directed", "案内に沿って商品と付属品をまとめる"), minutes: 2),
            Step(title: text("把退货码或运单存好", "Save the return code or label", "返品用のコードか伝票を保存する"), minutes: 1),
        ]))
        result.append(Plan(id: "bill", title: text("缴一张账单", "Pay a bill", "請求書の支払いをする"),
                           category: .errands, steps: [
            Step(title: text("拿出要处理的账单", "Get the bill I want to pay", "支払う請求書を一枚出す"), minutes: 1),
            Step(title: text("核对收款方、金额和日期", "Check the payee, amount and date", "支払先と金額と期日を確認する"), minutes: 1),
            Step(title: text("看看是否已经扣过款", "Check whether it’s already been paid", "支払い済みかどうか確かめる"), minutes: 1),
            Step(title: text("还没付的话，按账单说明支付", "If unpaid, follow the payment instructions", "未払いなら案内に沿って支払う"), minutes: 2),
            Step(title: text("存好付款记录", "Keep the payment record", "支払いの記録を残す"), minutes: 1),
        ]))
        result.append(Plan(id: "address", title: text("更新收件地址", "Update a delivery address", "配送先を変更する"),
                           category: .errands, steps: [
            Step(title: text("复制一份完整的新地址", "Copy the full new address", "新しい住所を建物名までコピーする"), minutes: 1),
            Step(title: text("打开常用商店的地址管理页", "Open saved addresses at a store I use", "よく使うお店の住所録を開く"), minutes: 1),
            Step(title: text("选择新增地址，填好各栏", "Add an address and fill in the fields", "新規登録を選んで各欄を埋める"), minutes: 1),
            Step(title: text("核对邮编、门牌号和收件人", "Check the postal code, unit and name", "郵便番号と部屋番号と宛名を確認する"), minutes: 1),
            Step(title: text("保存后再看一眼默认地址", "Save and check the default address", "保存して標準の配送先を確かめる"), minutes: 1),
        ]))
        result.append(Plan(id: "send", title: text("寄一个包裹", "Mail a package", "荷物を発送する"),
                           category: .errands, steps: [
            Step(title: text("拿出要寄的东西", "Get the item I’m sending", "送りたいものを出す"), minutes: 1),
            Step(title: text("找一个大小合适的盒子", "Find a box that fits", "ちょうどいい箱を探す"), minutes: 2),
            Step(title: text("填好空隙，封住箱口", "Fill the gaps and tape the box shut", "隙間を埋めて箱を閉じる"), minutes: 2),
            Step(title: text("写好并核对收件地址", "Fill in and check the delivery address", "送り先を書いて確認する"), minutes: 2),
            Step(title: text("交寄后留好单号", "Keep the tracking number after drop-off", "発送したら追跡番号を控える"), minutes: 2),
        ]))
        result.append(Plan(id: "form", title: text("填一张表", "Fill in a form", "申込書に記入する"),
                           category: .errands, steps: [
            Step(title: text("把要填的表打开", "Open the form", "記入する用紙を開く"), minutes: 1),
            Step(title: text("先看哪些地方必填", "Find the required fields", "必須の欄を確認する"), minutes: 1),
            Step(title: text("从最熟悉的一栏开始填", "Fill in the easiest field first", "すぐ書ける欄から埋める"), minutes: 1),
            Step(title: text("填完其他栏，把拿不准的圈出来", "Fill in the rest and flag anything unclear", "ほかの欄を埋めて迷ったところに印をつける"), minutes: 3),
            Step(title: text("查清标记处，再检查一遍", "Resolve the flagged items and review the form", "印のところを調べて全体を見直す"), minutes: 2),
        ]))
        result.append(Plan(id: "scan", title: text("把证件扫成文件", "Scan a document", "書類をスキャンする"),
                           category: .errands, steps: [
            Step(title: text("把文件放在光线均匀的桌上", "Lay the document in even light", "明るさが均一な机に書類を置く"), minutes: 1),
            Step(title: text("打开手机的扫描功能", "Open the scanner on my phone", "スマホのスキャン機能を開く"), minutes: 1),
            Step(title: text("让四个角都入镜再拍", "Capture the page with all four corners in view", "四隅が入るように撮る"), minutes: 1),
            Step(title: text("放大确认文字看得清", "Zoom in to check that the text is clear", "拡大して文字が読めるか見る"), minutes: 1),
            Step(title: text("用好认的名字保存到本机", "Save it on this device with a clear name", "分かりやすい名前で端末に保存する"), minutes: 1),
        ]))
        result.append(Plan(id: "repair", title: text("报修家里的东西", "Request a home repair", "修理を依頼する"),
                           category: .errands, steps: [
            Step(title: text("写下哪里出了问题", "Note what isn’t working", "不具合がある場所をメモする"), minutes: 1),
            Step(title: text("拍一张能看清问题的照片", "Take a clear photo of the problem", "様子が分かる写真を一枚撮る"), minutes: 1),
            Step(title: text("确认可以上门的时间", "Note when I can be home", "立ち会える時間を確認する"), minutes: 1),
            Step(title: text("找到报修入口，填入情况", "Open the repair form and describe the issue", "修理の受付フォームに状況を入力する"), minutes: 2),
            Step(title: text("提交后留好受理编号", "Submit and save the reference number", "送信して受付番号を控える"), minutes: 1),
        ]))
        result.append(Plan(id: "booking", title: text("改预约时间", "Reschedule an appointment", "予約日時を変更する"),
                           category: .errands, steps: [
            Step(title: text("找出原来的预约确认信息", "Find the original confirmation", "元の予約確認を開く"), minutes: 1),
            Step(title: text("看清改期规则", "Read the rescheduling terms", "変更の条件を確認する"), minutes: 1),
            Step(title: text("挑两个可以替换的时段", "Pick two alternative times", "代わりの日時を二つ選ぶ"), minutes: 1),
            Step(title: text("联系对方确认新时间", "Contact them to confirm a new time", "先方に連絡して新しい日時を決める"), minutes: 2),
            Step(title: text("把旧记录换成新时间", "Replace the old time in my notes", "手元の予定を新しい日時に書き換える"), minutes: 1),
        ]))
        result.append(Plan(id: "claim", title: text("整理报销单", "Prepare an expense report", "経費精算の準備をする"),
                           category: .errands, steps: [
            Step(title: text("拿出这次的收据", "Gather receipts for this claim", "今回の領収書を集める"), minutes: 1),
            Step(title: text("按发生日期排好", "Sort them by date", "日付順に並べる"), minutes: 2),
            Step(title: text("给每张收据记一句用途", "Note the purpose of each expense", "何に使ったか一枚ずつメモする"), minutes: 2),
            Step(title: text("把日期和金额填进报销表", "Enter dates and amounts on the form", "日付と金額を精算書に入力する"), minutes: 3),
            Step(title: text("对照收据核对合计", "Check the total against the receipts", "領収書と合計を照らし合わせる"), minutes: 1),
        ]))
        return result
    }

    private static func body(_ text: Translate) -> [Plan] {
        var result: [Plan] = []
        result.append(Plan(id: "wake", title: text("起床", "Get out of bed", "ベッドから起きる"),
                           category: .body, steps: [
            Step(title: text("把被子掀开一点", "Fold the covers back a little", "掛け布団を少しめくる"), minutes: 1),
            Step(title: text("慢慢坐起来", "Sit up slowly", "ゆっくり体を起こす"), minutes: 1),
            Step(title: text("把双脚放到地上", "Put both feet on the floor", "両足を床につける"), minutes: 1),
            Step(title: text("穿上拖鞋，站起来", "Slip on my slippers and stand up", "スリッパを履いて立ち上がる"), minutes: 1),
            Step(title: text("拉开窗帘", "Open the curtains", "カーテンを開ける"), minutes: 1),
        ]))
        result.append(Plan(id: "shower", title: text("洗澡", "Take a shower", "シャワーを浴びる"),
                           category: .body, steps: [
            Step(title: text("拿好浴巾和换洗衣服", "Get a towel and a change of clothes", "バスタオルと着替えを用意する"), minutes: 1),
            Step(title: text("走进浴室，调好水温", "Go in and set the water temperature", "浴室に入ってお湯の温度を調整する"), minutes: 1),
            Step(title: text("先把身体冲湿", "Get wet under the shower", "体をお湯で流す"), minutes: 1),
            Step(title: text("打上泡沫，洗一洗", "Lather up and wash", "泡で体を洗う"), minutes: 3),
            Step(title: text("冲干净，关掉水", "Rinse off and turn off the water", "泡を流してお湯を止める"), minutes: 2),
            Step(title: text("擦干，换上干净衣服", "Dry off and put on clean clothes", "体を拭いて着替える"), minutes: 2),
        ]))
        result.append(Plan(id: "sleep", title: text("睡前准备", "Wind down for bed", "寝る支度をする"),
                           category: .body, steps: [
            Step(title: text("把手机接上充电线", "Plug in my phone", "スマホを充電器につなぐ"), minutes: 1),
            Step(title: text("换上睡衣", "Change into pajamas", "パジャマに着替える"), minutes: 2),
            Step(title: text("刷牙洗脸", "Brush my teeth and wash my face", "歯を磨いて顔を洗う"), minutes: 2),
            Step(title: text("关掉房间的大灯", "Turn off the overhead light", "部屋の照明を落とす"), minutes: 1),
            Step(title: text("钻进被窝，找个舒服的姿势", "Get under the covers and settle in", "布団に入って楽な姿勢になる"), minutes: 1),
        ]))
        result.append(Plan(id: "walk", title: text("出门散步", "Go for a short walk", "少し散歩する"),
                           category: .body, steps: [
            Step(title: text("换一双好走的鞋", "Put on comfortable shoes", "歩きやすい靴を履く"), minutes: 1),
            Step(title: text("拿上钥匙走出门", "Grab my keys and step outside", "鍵を持って外に出る"), minutes: 1),
            Step(title: text("选一个看得见的地方当终点", "Pick a landmark I can see", "見える範囲で目印を一つ決める"), minutes: 1),
            Step(title: text("慢慢走到那里", "Walk there at my own pace", "自分のペースでそこまで歩く"), minutes: 2),
            Step(title: text("换条路或原路走回来", "Take the same path back or try another", "同じ道か別の道で戻る"), minutes: 2),
        ]))
        result.append(Plan(id: "brush", title: text("刷牙", "Brush my teeth", "歯を磨く"),
                           category: .body, steps: [
            Step(title: text("走到洗手台前", "Go to the sink", "洗面台の前に立つ"), minutes: 1),
            Step(title: text("拿起牙刷，挤上牙膏", "Pick up my toothbrush and add toothpaste", "歯ブラシに歯磨き粉をつける"), minutes: 1),
            Step(title: text("刷过牙齿的里外两面", "Brush the inside and outside of my teeth", "歯の表と裏を磨く"), minutes: 2),
            Step(title: text("洗净牙刷，放回去", "Rinse my toothbrush and put it away", "歯ブラシを洗って戻す"), minutes: 1),
        ]))
        result.append(Plan(id: "breakfast", title: text("做份简单早餐", "Make a simple breakfast", "簡単な朝ごはんを用意する"),
                           category: .body, steps: [
            Step(title: text("拿出一只碗和勺子", "Get a bowl and spoon", "器とスプーンを出す"), minutes: 1),
            Step(title: text("往碗里倒些酸奶", "Spoon some yogurt into the bowl", "器にヨーグルトを入れる"), minutes: 1),
            Step(title: text("剥一根香蕉，掰成小块", "Peel a banana and break it into pieces", "バナナの皮をむいて一口大にちぎる"), minutes: 1),
            Step(title: text("铺在酸奶上，撒点麦片", "Top the yogurt with banana and cereal", "ヨーグルトにバナナとシリアルをのせる"), minutes: 1),
            Step(title: text("拿到桌边，坐下来吃", "Sit down at the table to eat", "テーブルに運んで座って食べる"), minutes: 1),
        ]))
        result.append(Plan(id: "dress", title: text("换身衣服", "Get dressed", "着替える"),
                           category: .body, steps: [
            Step(title: text("想想今天要去哪儿", "Think about where I’m going today", "今日はどこへ行くか思い浮かべる"), minutes: 1),
            Step(title: text("选一件舒服的上衣", "Choose a comfortable top", "着心地のいいトップスを選ぶ"), minutes: 1),
            Step(title: text("搭一条裤子或裙子", "Pick pants or a skirt to go with it", "合うパンツかスカートを選ぶ"), minutes: 1),
            Step(title: text("换上选好的衣服", "Put on the outfit", "選んだ服に着替える"), minutes: 2),
            Step(title: text("把换下来的衣服收好", "Put away what I took off", "脱いだ服を片づける"), minutes: 1),
        ]))
        result.append(Plan(id: "pause", title: text("离开屏幕歇一会儿", "Take a screen break", "画面から少し離れる"),
                           category: .body, steps: [
            Step(title: text("在停下的地方做个记号", "Mark where I’m stopping", "作業を止めるところに印をつける"), minutes: 1),
            Step(title: text("把手机扣在桌上", "Lay my phone face down", "スマホを伏せて置く"), minutes: 1),
            Step(title: text("把目光移到远处", "Look at something in the distance", "遠くに目を向ける"), minutes: 1),
            Step(title: text("站起来走几步", "Stand up and take a few steps", "立ち上がって少し歩く"), minutes: 1),
        ]))
        result.append(Plan(id: "hair", title: text("洗头发", "Wash my hair", "髪を洗う"),
                           category: .body, steps: [
            Step(title: text("把毛巾放在够得到的地方", "Put a towel within reach", "タオルを手の届くところに置く"), minutes: 1),
            Step(title: text("用温水打湿头发", "Wet my hair with warm water", "ぬるま湯で髪をぬらす"), minutes: 1),
            Step(title: text("揉出泡沫，轻轻洗头", "Lather up and wash gently", "シャンプーを泡立ててやさしく洗う"), minutes: 2),
            Step(title: text("把泡沫冲干净", "Rinse out the shampoo", "泡をしっかりすすぐ"), minutes: 2),
            Step(title: text("用毛巾轻轻按干头发", "Pat my hair dry with the towel", "タオルで髪を包んで水気を取る"), minutes: 2),
        ]))
        result.append(Plan(id: "hands", title: text("洗手", "Wash my hands", "手を洗う"),
                           category: .body, steps: [
            Step(title: text("卷好袖子，打湿双手", "Roll up my sleeves and wet my hands", "袖をまくって手をぬらす"), minutes: 1),
            Step(title: text("搓出泡沫，洗到指缝", "Lather up, including between my fingers", "せっけんを泡立てて指の間も洗う"), minutes: 1),
            Step(title: text("冲净泡沫，擦干手", "Rinse and dry my hands", "泡を流して手を拭く"), minutes: 1),
        ]))
        result.append(Plan(id: "lunch", title: text("停下来吃午饭", "Take a lunch break", "お昼ごはんの時間を取る"),
                           category: .body, steps: [
            Step(title: text("保存手头的工作", "Save my work", "今の作業を保存する"), minutes: 1),
            Step(title: text("离开办公桌", "Step away from my desk", "仕事の机を離れる"), minutes: 1),
            Step(title: text("把午饭和餐具摆好", "Set out lunch and utensils", "お昼ごはんとお箸などを並べる"), minutes: 2),
            Step(title: text("倒一杯水，坐下来", "Pour a glass of water and sit down", "水を一杯注いで座る"), minutes: 1),
            Step(title: text("先吃一口", "Take the first bite", "まず一口食べる"), minutes: 1),
        ]))
        result.append(Plan(id: "change", title: text("回家换掉外衣", "Settle in after getting home", "帰宅して部屋着に着替える"),
                           category: .body, steps: [
            Step(title: text("把包放到老地方", "Put my bag in its usual spot", "かばんをいつもの場所に置く"), minutes: 1),
            Step(title: text("脱下外套挂好", "Take off my coat and hang it up", "上着を脱いで掛ける"), minutes: 1),
            Step(title: text("洗干净手", "Wash my hands", "手を洗う"), minutes: 1),
            Step(title: text("换上宽松的家居服", "Change into something comfortable", "ゆったりした部屋着に着替える"), minutes: 2),
            Step(title: text("挑个舒服的位置坐一会儿", "Find a comfortable spot and sit a while", "好きな場所に座ってひと息つく"), minutes: 1),
        ]))
        return result
    }

    private static func people(_ text: Translate) -> [Plan] {
        var result: [Plan] = []
        result.append(Plan(id: "reply", title: text("回复拖着的消息", "Reply to a message I’ve put off", "返しそびれたメッセージに返事をする"),
                           category: .people, steps: [
            Step(title: text("打开那段聊天", "Open the conversation", "そのやり取りを開く"), minutes: 1),
            Step(title: text("只读对方最后一条消息", "Read just their last message", "相手の最後の一通だけ読む"), minutes: 1),
            Step(title: text("先打一句「现在有空回你啦」", "Start with “I have a moment to reply now”", "「今ならお返事できそうです」と打ってみる"), minutes: 1),
            Step(title: text("补上最想说的一句话", "Add the one thing I most want to say", "いちばん伝えたいことを一言足す"), minutes: 2),
            Step(title: text("读一遍，点发送", "Read it once and send", "一度読んで送信する"), minutes: 1),
        ]))
        result.append(Plan(id: "call", title: text("打一个怕打的电话", "Make a call I’ve been dreading", "気が重い電話をかける"),
                           category: .people, steps: [
            Step(title: text("找一个安静的地方坐下", "Sit somewhere quiet", "静かな場所に座る"), minutes: 1),
            Step(title: text("写下第一句怎么开口", "Write down my opening line", "最初の一言をメモする"), minutes: 1),
            Step(title: text("列出最想问的两个问题", "List my two main questions", "聞きたいことを二つ書く"), minutes: 2),
            Step(title: text("找到号码，按下拨号键", "Find the number and tap call", "番号を確認して発信する"), minutes: 1),
            Step(title: text("照着纸上的第一句说", "Read my opening line from the note", "メモを見ながら最初の一言を伝える"), minutes: 2),
            Step(title: text("挂断后记下结果", "Jot down what came of the call", "電話を切ったら結果をメモする"), minutes: 1),
        ]))
        result.append(Plan(id: "thanks", title: text("认真说声谢谢", "Send a thank-you note", "お礼を伝える"),
                           category: .people, steps: [
            Step(title: text("想起对方帮我的一件小事", "Think of one way they helped", "助けてもらったことを一つ思い出す"), minutes: 1),
            Step(title: text("写下那件事帮到了哪里", "Write how it made a difference", "どんなふうに助かったかを書く"), minutes: 1),
            Step(title: text("加上一句自己的感谢", "Say thank you in my own words", "自分の言葉でお礼を添える"), minutes: 1),
            Step(title: text("确认名字，发给对方", "Check their name and send the note", "名前を確認して送る"), minutes: 1),
        ]))
        result.append(Plan(id: "invite", title: text("约朋友见面", "Invite a friend out", "友だちを誘う"),
                           category: .people, steps: [
            Step(title: text("挑一个想见的朋友", "Choose a friend I’d like to see", "会いたい友だちを一人思い浮かべる"), minutes: 1),
            Step(title: text("想一个都喜欢的去处", "Think of a place we both like", "二人とも好きな場所を考える"), minutes: 1),
            Step(title: text("找两个方便的日子", "Pick two days that would work", "都合のいい日を二つ選ぶ"), minutes: 1),
            Step(title: text("把地点和日期发过去问问", "Send the place and dates and ask what works", "場所と候補日を送って都合を聞く"), minutes: 1),
        ]))
        result.append(Plan(id: "decline", title: text("婉拒一次邀请", "Turn down an invitation", "誘いを丁寧に断る"),
                           category: .people, steps: [
            Step(title: text("打开邀请，确认是哪一天", "Open the invite and check the date", "お誘いの内容と日付を確認する"), minutes: 1),
            Step(title: text("先谢谢对方想到我", "Thank them for thinking of me", "誘ってくれたことにお礼を言う"), minutes: 1),
            Step(title: text("写清楚这次没法参加", "Say I won’t be able to make it", "今回は参加できないと伝える"), minutes: 1),
            Step(title: text("加一句祝福，发出去", "Add a warm wish and send", "楽しんできてねと添えて送る"), minutes: 1),
        ]))
        result.append(Plan(id: "ask", title: text("开口请人帮忙", "Ask someone for a hand", "手を貸してもらう"),
                           category: .people, steps: [
            Step(title: text("挑出最需要帮助的一小件事", "Pick one small thing I need help with", "手伝ってほしいことを一つに絞る"), minutes: 1),
            Step(title: text("想想可以问谁", "Think of someone I could ask", "頼めそうな人を思い浮かべる"), minutes: 1),
            Step(title: text("写清楚希望对方做什么", "Describe exactly what would help", "お願いしたい作業を具体的に書く"), minutes: 1),
            Step(title: text("说明不方便也没关系，发过去", "Let them know it’s okay to say no and send", "難しければ大丈夫と添えて送る"), minutes: 1),
        ]))
        result.append(Plan(id: "apology", title: text("为一件事道歉", "Make an apology", "ひと言おわびをする"),
                           category: .people, steps: [
            Step(title: text("想清楚自己做了哪件事", "Name what I did", "自分がしたことを振り返る"), minutes: 1),
            Step(title: text("写下这给对方带来的不便", "Describe how it affected them", "相手にかけた負担を書き出す"), minutes: 1),
            Step(title: text("用自己的话说声对不起", "Say I’m sorry in my own words", "自分の言葉で謝る"), minutes: 1),
            Step(title: text("加上能做到的补救办法", "Add one thing I can do to make it right", "自分にできる対応を一つ添える"), minutes: 2),
            Step(title: text("选合适的方式传达给对方", "Choose how to share the apology and reach out", "相手に合う方法で伝える"), minutes: 1),
        ]))
        result.append(Plan(id: "family", title: text("给家里打电话", "Call home", "家族に電話する"),
                           category: .people, steps: [
            Step(title: text("看看现在方不方便打电话", "Check whether now is a good time to call", "今電話してもよさそうか考える"), minutes: 1),
            Step(title: text("想一件最近的小事", "Think of a small bit of news", "最近の出来事を一つ思い出す"), minutes: 1),
            Step(title: text("点开家人的号码，拨过去", "Find their number and call", "家族の連絡先を開いて電話する"), minutes: 1),
            Step(title: text("先问问最近过得怎么样", "Start by asking how they’ve been", "まず最近の様子を聞く"), minutes: 2),
            Step(title: text("说说自己的近况", "Share a little news of my own", "自分の近況も少し話す"), minutes: 2),
        ]))
        result.append(Plan(id: "birthday", title: text("送上生日祝福", "Send a birthday wish", "誕生日のお祝いを送る"),
                           category: .people, steps: [
            Step(title: text("核对寿星的名字和生日", "Double-check the name and birthday", "名前と誕生日を確かめる"), minutes: 1),
            Step(title: text("想一件一起开心过的事", "Recall a happy moment together", "一緒に過ごした楽しいことを思い出す"), minutes: 1),
            Step(title: text("写一句只属于对方的祝福", "Write a wish just for them", "その人にぴったりのお祝いの言葉を書く"), minutes: 1),
            Step(title: text("加上称呼，送出祝福", "Add their name and send", "相手の名前を入れて送る"), minutes: 1),
        ]))
        result.append(Plan(id: "catchup", title: text("联系好久没见的朋友", "Reconnect with an old friend", "久しぶりの友だちに連絡する"),
                           category: .people, steps: [
            Step(title: text("找到对方的联系方式", "Pull up their contact details", "友だちの連絡先を探す"), minutes: 1),
            Step(title: text("写一句想起对方的缘由", "Say what made me think of them", "思い出したきっかけを一言書く"), minutes: 1),
            Step(title: text("简单说说自己最近在做什么", "Share a short update about my life", "最近の自分のことを少し書く"), minutes: 1),
            Step(title: text("问一句近况，发出去", "Ask how they are and send", "元気かどうか聞いて送る"), minutes: 1),
        ]))
        result.append(Plan(id: "chores", title: text("和室友分家务", "Split chores with a roommate", "同居人と家事を分担する"),
                           category: .people, steps: [
            Step(title: text("写下这周要做的两件家务", "List two chores for this week", "今週の家事を二つ書き出す"), minutes: 1),
            Step(title: text("挑出自己愿意做的一件", "Pick one I’m happy to take on", "自分が引き受けたい方を選ぶ"), minutes: 1),
            Step(title: text("问问室友倾向做哪件", "Ask which one my roommate prefers", "相手はどちらがいいか聞く"), minutes: 1),
            Step(title: text("商量好分工，记在一起能看到的地方", "Agree on the split and leave a shared note", "分担を決めて二人が見えるところに書く"), minutes: 2),
        ]))
        result.append(Plan(id: "late", title: text("告诉对方会晚到", "Let someone know I’ll be late", "遅れることを伝える"),
                           category: .people, steps: [
            Step(title: text("看一眼预计几点能到", "Check when I’m likely to arrive", "到着できそうな時刻を確認する"), minutes: 1),
            Step(title: text("打开对方的聊天窗口", "Open the chat with the person waiting", "待っている人とのトークを開く"), minutes: 1),
            Step(title: text("说声抱歉，说明大概晚多久", "Apologize and say roughly how late I’ll be", "おわびと遅れそうな時間を書く"), minutes: 1),
            Step(title: text("确认收件人，马上发送", "Check who it’s going to and send it now", "宛先を確かめてすぐに送る"), minutes: 1),
        ]))
        return result
    }

    private static func gentle(_ text: Translate) -> [Plan] {
        var result: [Plan] = []
        result.append(Plan(id: "water", title: text("喝口水", "Take a sip of water", "水をひと口飲む"),
                           category: .gentle, steps: [
            Step(title: text("拿起手边的杯子", "Pick up a cup", "近くのコップを手に取る"), minutes: 1),
            Step(title: text("倒一点水", "Pour in a little water", "水を少し注ぐ"), minutes: 1),
            Step(title: text("慢慢喝一口", "Take one slow sip", "ゆっくりひと口飲む"), minutes: 1),
        ]))
        result.append(Plan(id: "window", title: text("开窗透透气", "Let in some fresh air", "窓を開けて風を入れる"),
                           category: .gentle, steps: [
            Step(title: text("走到窗边", "Walk over to the window", "窓のそばまで行く"), minutes: 1),
            Step(title: text("把窗户推开一条缝", "Crack the window open", "窓を少しだけ開ける"), minutes: 1),
            Step(title: text("停一会儿，感受一下风", "Pause and feel the air", "少し立ち止まって風を感じる"), minutes: 1),
        ]))
        result.append(Plan(id: "face", title: text("洗把脸", "Wash my face", "顔を洗う"),
                           category: .gentle, steps: [
            Step(title: text("到洗手台前，拿好毛巾", "Get a towel and stand by the sink", "タオルを持って洗面台に立つ"), minutes: 1),
            Step(title: text("用手捧点水洗洗脸", "Scoop up some water and rinse my face", "手に水をすくって顔を洗う"), minutes: 1),
            Step(title: text("用毛巾轻轻按干", "Pat my face dry with the towel", "タオルをそっと当てて水気を取る"), minutes: 1),
        ]))
        result.append(Plan(id: "light", title: text("让房间亮一点", "Let in a little light", "部屋を少し明るくする"),
                           category: .gentle, steps: [
            Step(title: text("找到窗帘的边", "Find the edge of the curtain", "カーテンの端を探す"), minutes: 1),
            Step(title: text("把窗帘拉开一掌宽", "Open it by the width of my hand", "手のひら一枚分だけ開ける"), minutes: 1),
            Step(title: text("看一眼光落在哪里", "Notice where the light falls", "光が当たるところを眺める"), minutes: 1),
        ]))
        result.append(Plan(id: "snack", title: text("吃一点东西", "Have a small snack", "少しだけ食べる"),
                           category: .gentle, steps: [
            Step(title: text("看看手边有什么现成的食物", "See what’s ready to eat", "すぐに食べられるものを探す"), minutes: 1),
            Step(title: text("挑一样想吃的，拿到手边", "Choose something that sounds good", "食べたいものを一つ手元に置く"), minutes: 1),
            Step(title: text("尝一小口就好", "Try just one bite", "ひと口だけ味わってみる"), minutes: 1),
        ]))
        result.append(Plan(id: "corner", title: text("只收拾一个角落", "Clear one tiny spot", "一か所だけ片づける"),
                           category: .gentle, steps: [
            Step(title: text("选手边巴掌大的一小块地方", "Choose a spot about the size of my hand", "手元で手のひらほどの場所を選ぶ"), minutes: 1),
            Step(title: text("捡起上面的一样东西", "Pick up one thing from that spot", "そこにあるものを一つ手に取る"), minutes: 1),
            Step(title: text("把它放回原处", "Put it back where it belongs", "それを元の場所に戻す"), minutes: 1),
        ]))
        result.append(Plan(id: "sound", title: text("听一听周围", "Listen to what’s around me", "周りの音を聞く"),
                           category: .gentle, steps: [
            Step(title: text("把手里的东西放下", "Put down what I’m holding", "手に持っているものを置く"), minutes: 1),
            Step(title: text("听听离我最近的声音", "Listen for the nearest sound", "いちばん近くの音を聞く"), minutes: 1),
            Step(title: text("再找一个远一点的声音", "Notice a sound farther away", "少し遠くの音も探してみる"), minutes: 1),
        ]))
        result.append(Plan(id: "soft", title: text("给自己找点暖意", "Get a little cozier", "少し暖かくする"),
                           category: .gentle, steps: [
            Step(title: text("找一条柔软的毯子", "Find a soft blanket", "柔らかいひざ掛けを探す"), minutes: 1),
            Step(title: text("找个有靠背的地方坐下", "Sit somewhere with back support", "背もたれのあるところに座る"), minutes: 1),
            Step(title: text("把毯子搭在膝盖上", "Drape the blanket over my lap", "ひざにふわっと掛ける"), minutes: 1),
        ]))
        result.append(Plan(id: "color", title: text("找一种喜欢的颜色", "Spot a favorite color", "好きな色を見つける"),
                           category: .gentle, steps: [
            Step(title: text("想一个喜欢的颜色", "Think of a color I like", "好きな色を一つ思い浮かべる"), minutes: 1),
            Step(title: text("抬头找找身边有没有", "Look up and see if it’s nearby", "顔を上げて周りを見渡す"), minutes: 1),
            Step(title: text("看看最接近它的那样东西", "Rest my eyes on the closest match", "いちばん近い色のものを眺める"), minutes: 1),
        ]))
        result.append(Plan(id: "line", title: text("只写一行日记", "Write a one-line journal entry", "日記を一行だけ書く"),
                           category: .gentle, steps: [
            Step(title: text("拿张纸，或打开备忘录", "Grab some paper or open a note", "紙を出すかメモを開く"), minutes: 1),
            Step(title: text("写下今天的日期", "Write today’s date", "今日の日付を書く"), minutes: 1),
            Step(title: text("写一件刚刚发生的小事", "Write one small thing that just happened", "今あった小さな出来事を一つ書く"), minutes: 1),
        ]))
        result.append(Plan(id: "pillow", title: text("换个舒服的姿势", "Get a little more comfortable", "楽な姿勢に変える"),
                           category: .gentle, steps: [
            Step(title: text("拿一个靠垫或枕头", "Reach for a cushion or pillow", "クッションか枕を手に取る"), minutes: 1),
            Step(title: text("垫在背后，轻轻靠上去", "Tuck it behind my back and lean into it", "背中に当ててそっと寄りかかる"), minutes: 1),
            Step(title: text("挪一挪，找到舒服的位置", "Shift a little until it feels right", "楽な位置まで少しずらす"), minutes: 1),
        ]))
        result.append(Plan(id: "sky", title: text("看一眼天空", "Look up at the sky", "空を眺める"),
                           category: .gentle, steps: [
            Step(title: text("找个看得到窗外的地方", "Find a spot with a view outside", "外が見える場所を探す"), minutes: 1),
            Step(title: text("抬头看看天是什么颜色", "Look up and notice the color of the sky", "顔を上げて空の色を見る"), minutes: 1),
            Step(title: text("用一个词形容此刻的天空", "Pick one word for the sky right now", "今の空をひと言で表してみる"), minutes: 1),
        ]))
        return result
    }
}
