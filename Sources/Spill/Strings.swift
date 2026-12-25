import SpillCore

/// The English text as written in the code, in the user's language (see `Lang`).
func tr(_ english: String) -> String {
    Lang.chinese ? (chinese[english] ?? english) : english
}

private let chinese: [String: String] = [
    // Settings
    "Items": "图标",
    "General": "通用",
    "About": "关于",
    "Put the ones you rarely use in Spill. Hide the ones you never want to see. On an external display Spill stands aside and its items stay in the menu bar.":
        "不常用的放进 Spill，永远不想看到的设为隐藏。接外接显示器时 Spill 退到一边，放进它的图标会留在菜单栏里。",
    "Allow…": "允许…",
    "In the menu bar": "在菜单栏",
    "In Spill": "在 Spill 里",
    "Hidden": "隐藏",
    "Nothing yet. Choose Spill on an item above to tuck it away.": "还没有。在上面的图标上选 Spill，就能把它收起来。",
    "Behind the notch": "在刘海后面",
    "Out of sight": "看不见",
    "macOS keeps this one in the menu bar": "macOS 把它固定在菜单栏",
    "Menu bar": "菜单栏",
    "Spill opens from its icon, from the notch, or with ⌃⌥ Space.": "点 Spill 的图标、点刘海，或按 ⌃⌥ 空格，都能打开 Spill。",
    "Click the notch": "点刘海打开",
    "Clicking the camera housing opens Spill.": "点一下摄像头所在的刘海，就会打开 Spill。",
    "Open at login": "登录时打开",
    "Start Spill when you log in.": "登录 Mac 时自动启动 Spill。",
    "Accessibility": "辅助功能",
    "Allowed. Spill can move items and open their menus.": "已允许。Spill 可以移动图标、打开它们的菜单。",
    "Needed to move items and open their menus.": "移动图标、打开它们的菜单需要这项权限。",
    "Open System Settings…": "打开系统设置…",
    "Screen Recording": "录屏与系统录音",
    "Allowed. Spill shows the real icons.": "已允许。Spill 会显示图标本来的样子。",
    "Optional. Without it Spill shows app icons instead of the real ones.": "可选。没有它，Spill 用应用图标代替菜单栏图标本来的样子。",
    "Quit it before using Spill. Both move menu bar items, and they fight over positions.":
        "用 Spill 之前请先退出它。两者都会移动菜单栏图标，会互相抢位置。",
    "Could not change this. Move Spill to Applications first.": "改不了。请先把 Spill 移到“应用程序”文件夹。",
    "Every menu bar item on a notched Mac, one click away.": "带刘海的 Mac 上，每个菜单栏图标都只差一次点击。",
    "Spill follows the item-moving approach of Ice and Thaw, both GPL-3.0, and is GPL-3.0 too.":
        "Spill 沿用了 Ice 和 Thaw 移动图标的做法。它们都采用 GPL-3.0，Spill 也是。",
    "Report an issue": "反馈问题",
    // Panel and drop target
    "Settings…": "设置…",
    "⌃⌥ Space": "⌃⌥ 空格",
    "Drop it here": "放这里",
    "Spill needs Accessibility to open these.": "Spill 需要辅助功能权限才能打开它们。",
    "Allow Screen Recording to show the real icons.": "允许录屏，才能显示图标本来的样子。",
    // Menu
    "Show Tucked Items": "显示收起的图标",
    "Quit Spill": "退出 Spill",
    // Updates
    "Language": "语言",
    "For Spill alone. The Mac's own language stays as it is.": "只改 Spill 的语言，Mac 的系统语言不变。",
    "Same as the Mac": "跟随系统",
    "Update automatically": "自动更新",
    "The only thing Spill uses the network for. Nothing about you or your Mac is sent.": "Spill 只有这件事会联网，不会发送任何关于你或这台 Mac 的信息。",
    "Restart to Update": "重启以更新",
    "Check for Updates": "检查更新",
    "Download": "去下载",
    "Checking…": "正在检查…",
    "Up to date": "已是最新",
    "Updating…": "正在更新…",
    "Could not reach the update server": "连不上更新服务器",
    "The download did not arrive.": "没能下载下来。",
    "The download was damaged.": "下载的文件不完整。",
    "The new version is not signed the way this one is.": "新版本的签名和当前的不一致，已停止更新。",
    "What's New": "新功能",
    "All changes": "全部更新记录",
    "OK": "好",
    // Installer
    "Putting Spill in Applications…": "正在放进“应用程序”…",
    "Opening Spill…": "正在打开 Spill…",
    "Try Again": "再试一次",
    "There is not enough space on this Mac.": "这台 Mac 的空间不够了。",
    "This download is not complete. Download Spill again.": "这份下载不完整，请重新下载 Spill。",
    // Welcome guide
    "Welcome to Spill": "欢迎使用 Spill",
    "Welcome Guide": "新手引导",
    "Back": "上一步",
    "Skip": "跳过",
    "Continue": "继续",
    "Start Using Spill": "开始使用",
    "Hold ⌘ and drag an icon onto the notch": "按住 ⌘，把图标拖到刘海上",
    "That is how you tuck away the ones you rarely use. Try it with the glowing one.": "不常用的图标就这样收起来。用发光的那个试试。",
    "Now click the notch": "再点一下刘海",
    "What you tucked away is in there, with everything the notch was covering.": "收起来的都在里面，还有原来被刘海挡住的那些。",
    "Click an icon to open it": "点图标就能打开",
    "The panel lists only what is out of sight. ⌃⌥ Space opens it too.": "面板只列看不见的图标。按 ⌃⌥ 空格也能打开它。",
    "That is all there is to it": "就这么简单",
    "Its menu opens where it always does. When you close it, the icon goes back behind the notch.": "菜单在平时的位置打开。关掉之后，图标会自己回到刘海后面。",
    "Two permissions, both yours to give": "两项权限，给不给由你决定",
    "macOS asks for these before an app may move or picture other apps' icons. You can also do this later.":
        "移动别的应用的图标、拍下它们的样子，都要先经过你同意。也可以以后再给。",
    "Needed. Spill moves icons and opens their menus with it.": "必需。Spill 靠它移动图标、打开菜单。",
    "Optional. Spill pictures the icons themselves, nothing else, and keeps no pictures. Without it you see app icons.":
        "可选。Spill 只拍菜单栏图标，不拍别的，也不保存。不给的话，面板里显示的是应用图标。",
    "Allowed": "已允许",
    "Ready when you are": "可以开始了",
    "These suit most people. All of them are in Settings, General: right-click Spill's icon.": "这样设置适合大多数人。以后想改，右键点 Spill 图标，到设置 → 通用。",
    "The notch": "刘海",
    "Fan Control": "风扇",
    "Cloud Sync": "云同步",
    "Automatic": "自动",
    "Full speed": "全速",
]

func trRestartTo(_ v: String) -> String { Lang.chinese ? "重启以更新到 \(v)" : "Restart to Update to \(v)" }
func trDownloading(_ v: String) -> String { Lang.chinese ? "正在下载 \(v)" : "Downloading \(v)" }
func trReady(_ v: String) -> String { Lang.chinese ? "\(v) 已下载好" : "\(v) is ready" }
func trAvailable(_ v: String) -> String { Lang.chinese ? "有新版本 \(v)" : "\(v) is available" }
func trRolledBack(_ bad: String, _ now: String) -> String {
    Lang.chinese ? "\(bad) 没能正常打开，已退回 \(now)" : "\(bad) did not start, so \(now) is back"
}
func trWhatsNew(_ v: String) -> String { Lang.chinese ? "Spill \(v) 新功能" : "What's New in Spill \(v)" }
func trCouldNotCopy(_ why: String) -> String { Lang.chinese ? "没能放进“应用程序”：\(why)" : "Could not copy Spill to Applications: \(why)" }
func trStep(_ n: Int, _ of: Int) -> String { Lang.chinese ? "第 \(n) 步，共 \(of) 步" : "Step \(n) of \(of)" }

/// "\(app) is running"
func trRunning(_ app: String) -> String { Lang.chinese ? "\(app) 正在运行" : "\(app) is running" }
/// "Quit \(app) first: both move items."
func trQuitFirst(_ app: String) -> String { Lang.chinese ? "请先退出 \(app)：两者都会移动图标。" : "Quit \(app) first: both move items." }
/// "Version \(v)"
func trVersion(_ v: String) -> String { Lang.chinese ? "版本 \(v)" : "Version \(v)" }
