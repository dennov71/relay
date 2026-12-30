import SwiftUI
import MultipeerConnectivity
import Combine

@main struct RemoteDeckApp: App {
    @StateObject private var connection = Connection()
    var body: some Scene {
        WindowGroup { RemoteView().environmentObject(connection).preferredColorScheme(.dark) }
    }
}
final class RemoteState: ObservableObject {
    @Published var tab = 0
    @Published var showConnect = false
    @Published var input = ""
    @Published var drag = false
    @Published var live = false
}
struct RemoteView: View {
    @EnvironmentObject var connection: Connection
    @StateObject private var ui = RemoteState()
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("sensitivity") private var sensitivity = 1.6
    @FocusState private var keyboard: Bool
    private let ink = Color(red: 0.055, green: 0.075, blue: 0.105)
    private let panel = Color(red: 0.11, green: 0.15, blue: 0.20)
    private let mint = Color(red: 0.53, green: 0.89, blue: 0.76)
    var body: some View {
        VStack(spacing: 16) {
            header
            HStack(spacing: 4) {
                tabButton("Трекпад", "cursorarrow.motionlines", 0)
                tabButton("Пульт", "square.grid.2x2", 1)
                tabButton("Текст", "keyboard", 2)
            }.padding(4).background(panel, in: RoundedRectangle(cornerRadius: 18))
            Group {
                if ui.tab == 0 { pointer }
                else if ui.tab == 1 { deck }
                else { typing }
            }.frame(maxHeight: .infinity)
            if !connection.connected {
                Button { ui.showConnect = true } label: {
                    Label("Подключить Mac", systemImage: "link")
                        .font(.headline).frame(maxWidth: .infinity).padding(16)
                        .background(mint, in: RoundedRectangle(cornerRadius: 18)).foregroundStyle(ink)
                }.buttonStyle(.plain)
            }
        }
        .padding(20).background(ink.ignoresSafeArea())
        .sheet(isPresented: $ui.showConnect) { ConnectView().environmentObject(connection) }
        .onChange(of: connection.connected) { _, value in
            if value { ui.showConnect = false } else { ui.drag = false }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active && ui.drag { connection.send(Message(kind: .drag, flag: false)); ui.drag = false }
        }
        .onChange(of: ui.tab) { _,_ in
            if ui.drag { connection.send(Message(kind: .drag, flag: false)); ui.drag = false }
        }
    }
    var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 5) {
                Text("Relay").font(.system(size: 36, weight: .bold, design: .rounded)).tracking(-2)
                HStack(spacing: 6) {
                    Circle().fill(connection.connected ? mint : .orange).frame(width: 8,height: 8)
                    Text(connection.status).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer()
            Button { ui.showConnect = true } label: {
                Image(systemName: "macbook").font(.system(size: 22)).frame(width: 52,height: 52)
                    .background(panel, in: RoundedRectangle(cornerRadius: 16)).foregroundStyle(mint)
            }.accessibilityLabel("Подключение")
        }
    }
    func tabButton(_ title: String, _ icon: String, _ index: Int) -> some View {
        Button { withAnimation(.easeInOut(duration: 0.18)) { ui.tab = index } } label: {
            VStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 19, weight: .medium))
                Text(title).font(.caption.weight(.semibold))
            }.frame(maxWidth: .infinity).padding(.vertical, 10)
                .foregroundStyle(ui.tab == index ? ink : .secondary)
                .background(ui.tab == index ? mint : .clear, in: RoundedRectangle(cornerRadius: 14))
        }.buttonStyle(.plain)
    }
    var pointer: some View {
        VStack(spacing: 12) {
            HStack {
                Text("Указатель").font(.headline)
                Spacer()
                Button { ui.tab = 2; keyboard = true } label: { Label("Клавиатура", systemImage: "keyboard").font(.subheadline.weight(.medium)).foregroundStyle(mint) }
            }
            ZStack {
                RoundedRectangle(cornerRadius: 28).fill(panel)
                RoundedRectangle(cornerRadius: 28).strokeBorder(.white.opacity(0.09), lineWidth: 1)
                VStack(spacing: 14) {
                    Image(systemName: "cursorarrow").font(.system(size: 40, weight: .ultraLight)).foregroundStyle(mint.opacity(0.55))
                    Text("Один палец — курсор\nДва пальца — прокрутка").font(.footnote).multilineTextAlignment(.center).foregroundStyle(.secondary)
                }.allowsHitTesting(false)
                Trackpad(sensitivity: sensitivity, send: connection.send)
            }.frame(minHeight: 140, maxHeight: .infinity)
            HStack(spacing: 8) {
                action("Левый", "cursorarrow.click", Message(kind: .click, value: "left"))
                action("Правый", "cursorarrow.click.2", Message(kind: .click, value: "right"))
                Button {
                    ui.drag.toggle()
                    connection.send(Message(kind: .drag, flag: ui.drag))
                } label: {
                    VStack(spacing: 5) {
                        Image(systemName: "hand.draw").font(.title3)
                        Text("Drag").font(.caption.weight(.medium))
                    }.frame(maxWidth:.infinity).padding(.vertical, 13).foregroundStyle(ui.drag ? ink : .white)
                        .background(ui.drag ? mint : panel, in: RoundedRectangle(cornerRadius: 16))
                }.buttonStyle(.plain).disabled(!connection.connected)
            }
            HStack {
                Image(systemName: "tortoise").foregroundStyle(.secondary)
                Slider(value: $sensitivity, in: 0.5...3.5).tint(mint).accessibilityLabel("Чувствительность")
                Image(systemName: "hare").foregroundStyle(.secondary)
            }
        }
    }
    func action(_ title: String, _ icon: String, _ message: Message) -> some View {
        Button {
            connection.send(message)
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        } label: {
            VStack(spacing: 8) {
                Image(systemName: icon).font(.system(size: 23, weight: .medium)).foregroundStyle(mint)
                Text(title).font(.caption.weight(.medium)).foregroundStyle(.white)
            }.frame(maxWidth: .infinity, minHeight: 64)
                .background(panel, in: RoundedRectangle(cornerRadius: 16))
        }.buttonStyle(.plain).disabled(!connection.connected)
    }
    var deck: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Приложения").font(.headline)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                    action("Safari", "safari", Message(kind: .app, value: "com.apple.Safari"))
                    action("Finder", "folder", Message(kind: .app, value: "com.apple.finder"))
                    action("Заметки", "note.text", Message(kind: .app, value: "com.apple.Notes"))
                    action("Xcode", "hammer", Message(kind: .app, value: "com.apple.dt.Xcode"))
                    action("Музыка", "music.note", Message(kind: .app, value: "com.apple.Music"))
                    action("Календарь", "calendar", Message(kind: .app, value: "com.apple.iCal"))
                }
                Text("Быстрые команды").font(.headline).padding(.top, 8)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                    action("Копировать", "document.on.document", Message(kind: .key, value: "copy"))
                    action("Вставить", "clipboard", Message(kind: .key, value: "paste"))
                    action("Отменить", "arrow.uturn.backward", Message(kind: .key, value: "undo"))
                    action("Окна", "macwindow.on.rectangle", Message(kind: .key, value: "mission"))
                    action("Spotlight", "magnifyingglass", Message(kind: .key, value: "spotlight"))
                    action("Снимок", "camera.viewfinder", Message(kind: .key, value: "screenshot"))
                    action("Тише", "speaker.wave.1", Message(kind: .volume, value: "down"))
                    action("Громче", "speaker.wave.3", Message(kind: .volume, value: "up"))
                    action("Без звука", "speaker.slash", Message(kind: .volume, value: "mute"))
                }
            }
        }
    }
    var typing: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Ввод на Mac").font(.title2.bold())
            Toggle("Живой ввод", isOn: $ui.live).tint(mint)
            Text(ui.live ? "Символы сразу появляются на Mac. AutoCorrect отключён." : "Выбери поле на Mac, набери текст здесь и отправь.").font(.subheadline).foregroundStyle(.secondary)
            if ui.live { LiveKeyboard(send: connection.send).disabled(!connection.connected).id(connection.connected).frame(height: 54).background(panel, in: RoundedRectangle(cornerRadius: 14)) } else {
            ZStack(alignment: .topLeading) {
                if ui.input.isEmpty { Text("Введи текст…").foregroundStyle(.secondary).padding(12) }
                TextEditor(text: $ui.input).focused($keyboard).scrollContentBackground(.hidden).padding(6)
                    .accessibilityLabel("Текст для Mac")
            }.background(panel, in: RoundedRectangle(cornerRadius: 18)).frame(minHeight: 85)
            Button {
                connection.send(Message(kind: .text, value: ui.input)); ui.input = ""
            } label: {
                Label("Напечатать на Mac", systemImage: "arrow.up.circle.fill")
                    .frame(maxWidth: .infinity).padding(14).background(mint, in: RoundedRectangle(cornerRadius: 16)).foregroundStyle(ink)
            }.buttonStyle(.plain).disabled(!connection.connected || ui.input.isEmpty).opacity(!connection.connected || ui.input.isEmpty ? 0.5 : 1)
            }
            HStack(spacing: 8) {
                action("Esc", "escape", Message(kind: .key, value: "escape"))
                action("Tab", "arrow.right.to.line", Message(kind: .key, value: "tab"))
                action("Enter", "return", Message(kind: .key, value: "return"))
                action("Delete", "delete.left", Message(kind: .key, value: "delete"))
            }
            Button("Скрыть клавиатуру") { keyboard = false; UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil) }.font(.footnote).foregroundStyle(mint)
        }
    }
}
final class ConnectState: ObservableObject {
    @Published var selected: MCPeerID?
    @Published var code = ""
}
struct ConnectView: View {
    @EnvironmentObject var connection: Connection
    @Environment(\.dismiss) var dismiss
    @StateObject private var ui = ConnectState()
    var body: some View {
        NavigationStack {
            Form {
                Section("Подключение") {
                    Text("Открой Relay Host на Mac. На обоих устройствах включи Wi-Fi.")
                    if connection.connected {
                        Button("Отключиться", role: .destructive) { connection.disconnect() }
                    } else {
                        ForEach(connection.peers, id: \.self) { peer in
                            Button { ui.selected = peer } label: {
                                HStack { Label(peer.displayName, systemImage: "macbook"); Spacer(); if ui.selected == peer { Image(systemName: "checkmark.circle.fill") } }
                            }
                        }
                        if connection.peers.isEmpty { Text("Mac пока не найден").foregroundStyle(.secondary) }
                        Button("Обновить поиск") { connection.refresh() }
                        TextField("6-значный код с Mac", text: $ui.code).keyboardType(.numberPad)
                        Button("Подключиться") { if let selected = ui.selected { connection.connect(selected, code: ui.code) } }
                            .disabled(ui.selected == nil || ui.code.count != 6 || connection.busy)
                    }
                    Text(connection.status).font(.footnote).foregroundStyle(.secondary)
                }
            }.navigationTitle("Устройства").toolbar { ToolbarItem(placement: .confirmationAction) { Button("Готово") { dismiss() } } }
        }
    }
}
