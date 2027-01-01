import AppKit

let options = [
    ("start", "洛阳平魏后　48 级 · 体验训练所"),
    ("fan", "樊城出兵　58 级 · 关羽线"),
    ("xiangyang", "襄阳城外　58 级 · 夺城分兵"),
    ("retake", "樊城收复　60 级 · 进城议事"),
    ("gate", "建业城外　58 级 · 四郡全跳"),
    ("palace", "建业宫门　58 级 · 终战"),
    ("luoyang", "洛阳平魏后　58 级"),
    ("play", "游戏标题 · 读取实测存档或从头开始")
]
let fm = FileManager.default
let engine = fm.homeDirectoryForCurrentUser.appendingPathComponent(
    "Library/Application Support/TunShiTianDi2.Godot/Godot.app/Contents/MacOS/Godot")
let project = Bundle.main.resourceURL!.appendingPathComponent("source")
let checking = CommandLine.arguments.dropFirst().first == "--check"
let selection: String
if checking {
    guard CommandLine.arguments.count == 3, options.contains(where: { $0.0 == CommandLine.arguments[2] }) else { exit(2) }
    selection = CommandLine.arguments[2]
} else {
    let app = NSApplication.shared
    app.setActivationPolicy(.regular)
    app.activate(ignoringOtherApps: true)
    let alert = NSAlert()
    alert.messageText = "伐吴篇实测"
    alert.informativeText = "进度和设置单独保存。选关会建立临时队伍，继续上次进度请从游戏标题读取。"
    let menu = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 335, height: 28))
    menu.addItems(withTitles: options.map { $0.1 })
    alert.accessoryView = menu
    alert.addButton(withTitle: "进入游戏")
    alert.addButton(withTitle: "取消")
    guard alert.runModal() == .alertFirstButtonReturn else { exit(0) }
    selection = options[menu.indexOfSelectedItem].0
}
do {
    let settings = try String(contentsOf: project.appendingPathComponent("override.cfg"), encoding: .utf8)
    guard settings == "[application]\nconfig/use_custom_user_dir=true\nconfig/custom_user_dir_name=\"FC2-Wu-Playtest\"\n" else {
        throw NSError(domain: "Playtest", code: 1, userInfo: [NSLocalizedDescriptionKey: "实测存档目录配置有误，已停止启动。"])
    }
    let game = Process()
    game.executableURL = engine
    game.currentDirectoryURL = project
    var args = ["--path", project.path, checking ? "--headless" : "--windowed"]
    if selection != "play" {
        args += ["--script", "tests/east_demo.gd", "--", selection]
        if checking { args.append("--check") }
    } else if checking { args += ["--quit-after", "15"] }
    game.arguments = args
    try game.run()
    if checking {
        game.waitUntilExit()
        exit(game.terminationStatus)
    }
} catch {
    if checking { print(error); exit(1) }
    NSAlert(error: error).runModal()
    exit(1)
}
