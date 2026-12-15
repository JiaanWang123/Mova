import SwiftUI
import AVFoundation
import UniformTypeIdentifiers

private final class PlayerCanvas: NSView {
    let video = AVPlayerLayer()
    override init(frame: NSRect) {
        super.init(frame:frame)
        wantsLayer = true
        layer = video
    }
    required init?(coder: NSCoder) { nil }
}
private struct CanvasView: NSViewRepresentable {
    let player: AVPlayer
    let fit: Bool
    func makeNSView(context: Context) -> PlayerCanvas { PlayerCanvas(frame:.zero) }
    func updateNSView(_ view: PlayerCanvas, context: Context) {
        view.video.videoGravity = fit ? .resizeAspect : .resizeAspectFill
        view.video.player = player
    }
    static func dismantleNSView(_ view: PlayerCanvas, coordinator: ()) { view.video.player = nil }
}

struct Studio: View {
    @StateObject private var model = Library()
    @Environment(\.scenePhase) private var phase

    var sidebar: some View {
        VStack(spacing:12) {
            HStack {
                Text("媒体库").font(.title3.bold())
                Text("\(model.items.count)").foregroundStyle(.secondary).monospacedDigit()
                Spacer()
                Menu {
                    Button("选择视频…") {
                        let panel = NSOpenPanel()
                        panel.allowedContentTypes = [.movie,.mpeg4Movie,.quickTimeMovie]
                        if panel.runModal() == .OK, let url = panel.url { model.add(url) }
                    }
                    Button("输入路径…") { model.entering = true }
                } label: { Image(systemName:"plus") }.menuStyle(.borderlessButton).fixedSize()
            }.padding(.horizontal,16)
            TextField("搜索视频",text:$model.query).textFieldStyle(.roundedBorder).padding(.horizontal,14)
            List(model.filtered,selection:$model.selected) { item in
                HStack(spacing:10) {
                    Group {
                        if let url = item.image, let image = NSImage(contentsOf:url) {
                            Image(nsImage:image).resizable().scaledToFill()
                        } else { Image(systemName:"film").foregroundStyle(.secondary) }
                    }.frame(width:56,height:36).background(.quaternary).clipShape(RoundedRectangle(cornerRadius:7))
                    Text(item.name).lineLimit(2)
                    Spacer(minLength:0)
                    if item.id == model.current?.file { Image(systemName:"checkmark.circle.fill").foregroundStyle(.mint) }
                }.padding(.vertical,4).tag(item.id)
                .contextMenu {
                    Button("在访达中显示") { NSWorkspace.shared.activateFileViewerSelecting([item.url]) }
                    if item.image == nil && item.id != model.savedFile {
                        Button("移出媒体库") { model.remove(item) }
                    }
                }
            }.listStyle(.sidebar)
        }.padding(.top,12).navigationSplitViewColumnWidth(min:180,ideal:234,max:290)
    }

    var stage: some View {
        Color.black.overlay {
            if let player = model.preview {
                CanvasView(player:player,fit:model.draft.fit).scaleEffect(model.draft.zoom)
            } else if let image = model.image {
                Image(nsImage:image).resizable().aspectRatio(contentMode:model.draft.fit ? .fit : .fill)
                    .scaleEffect(model.draft.zoom)
            } else if model.movie == nil {
                ContentUnavailableView("拖入本地视频",systemImage:"film.stack",
                    description:Text("也可以点媒体库旁的 + 选择文件或输入路径"))
                    .environment(\.colorScheme,.dark)
            } else { ProgressView() }
        }.frame(maxWidth:.infinity,maxHeight:.infinity)
        .overlay(alignment:.bottomLeading) {
            if model.movie != nil {
                Button { if model.preview == nil { model.play() } else { model.stop() } } label: {
                    Label(model.preview == nil ? "播放预览" : "结束预览",systemImage:model.preview == nil ? "play.fill":"stop.fill")
                        .font(.callout.weight(.medium)).padding(.horizontal,14).padding(.vertical,9)
                        .background(.ultraThinMaterial,in:Capsule())
                }.buttonStyle(.plain).disabled(model.image == nil).padding(16)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius:18))
    }
    var speed: some View {
        HStack {
            Label("速度",systemImage:"speedometer")
            Slider(value:$model.draft.speed,in:0.25...2,step:0.25)
                .onChange(of:model.draft.speed) { _, value in model.preview?.rate = value }
            Text(String(format:"%.2f×",model.draft.speed)).monospacedDigit()
        }
    }
    var zoom: some View {
        HStack {
            Label("缩放",systemImage:"viewfinder")
            Slider(value:$model.draft.zoom,in:1...2,step:0.05)
            Text("\(Int((model.draft.zoom*100).rounded()))%").monospacedDigit()
            Picker("画面",selection:$model.draft.fit) {
                Text("填充").tag(false)
                Text("适应").tag(true)
            }.labelsHidden().frame(width:78)
        }
    }
    var footer: some View {
        HStack {
            Text(model.draft.policy == .smart ? "接电播放，使用电池时保留当前帧" :
                 (model.draft.policy == .paused ? "保持当前帧" : "使用电池时也继续播放"))
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            Spacer(minLength:4)
            if model.busy { ProgressView().controlSize(.small) }
            Button(model.busy ? "正在应用…" : (model.applied ? "已应用" : "应用到桌面与锁屏")) { model.apply() }
                .buttonStyle(.borderedProminent).controlSize(.large).fixedSize().disabled(model.image == nil)
        }.padding(.horizontal,16).padding(.vertical,10)
    }
    var status: some View {
        Group {
            if model.current == nil {
                Text("正在使用系统或其他墙纸").foregroundStyle(.secondary)
            } else if model.current?.file == model.selected {
                Label("当前壁纸",systemImage:"checkmark.circle.fill").foregroundStyle(.mint)
            }
        }.font(.callout).fixedSize()
    }
    var body: some View {
        NavigationSplitView {
            sidebar
        } detail: {
            VStack(spacing:0) {
                GeometryReader { area in
                    let narrow = area.size.width < 620
                    let short = area.size.height < 350
                    let inset: CGFloat = short ? 10 : (narrow || area.size.height < 490 ? 14 : 22)
                    ScrollView {
                        VStack(alignment:.leading,spacing:short ? 7 : 12) {
                            HStack {
                                Text(model.movie?.name ?? "选择视频").font(.title2.bold()).lineLimit(1)
                                Spacer()
                                if !narrow { status }
                            }
                            HStack {
                                Text(model.detail).font(.caption).monospacedDigit().foregroundStyle(.secondary).lineLimit(1)
                                Spacer()
                                if narrow { status }
                            }
                            stage.frame(height:max(94,area.size.height - 2*inset - (narrow ? 164 : 132) + (short ? 20 : 0)))
                            HStack {
                                if area.size.width > 450 { Text("播放模式").fontWeight(.medium); Spacer() }
                                Picker("播放模式",selection:$model.draft.policy) {
                                    ForEach(Policy.allCases,id:\.self) { Text($0.rawValue).tag($0) }
                                }.labelsHidden().pickerStyle(.segmented).frame(maxWidth:320)
                            }
                            if narrow { speed; zoom }
                            else { HStack(spacing:14) { speed; Divider().frame(height:18); zoom } }
                        }.padding(inset)
                    }.scrollBounceBehavior(.basedOnSize)
                }
                Divider()
                footer
            }.frame(minWidth:346)
        }
        .frame(minWidth:580,minHeight:360)
        .background(WindowFit())
        .disabled(model.busy)
        .task(id:model.selected) { await model.show() }
        .onChange(of:phase) { _, value in if value != .active { model.stop() } else { model.reload() } }
        .onDisappear { model.stop() }
        .onReceive(NotificationCenter.default.publisher(for:.AVPlayerItemDidPlayToEndTime)) { note in
            if let item = note.object as? AVPlayerItem, item === model.preview?.currentItem { model.stop() }
        }
        .overlay { if model.dragging { RoundedRectangle(cornerRadius:20).stroke(.mint,lineWidth:4).padding(8).allowsHitTesting(false) } }
        .dropDestination(for:URL.self) { urls,_ in
            guard let url = urls.first, url.isFileURL else { return false }
            model.add(url)
            return true
        } isTargeted: { model.dragging = $0 }
        .alert("输入视频路径",isPresented:$model.entering) {
            TextField("~/Movies/…",text:$model.path)
            Button("取消",role:.cancel) {}
            Button("添加") { model.add(URL(fileURLWithPath:(model.path as NSString).expandingTildeInPath)); model.path = "" }
        }
        .alert("Mova",isPresented:Binding(get:{ model.error != nil },set:{ _ in model.error = nil })) {
            Button("好") { model.error = nil }
        } message: { Text(model.error ?? "") }
    }
}

private struct WindowFit: NSViewRepresentable {
    final class Anchor: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            NotificationCenter.default.removeObserver(self)
            guard let window else { return }
            NotificationCenter.default.addObserver(self, selector:#selector(fit), name:NSApplication.didChangeScreenParametersNotification, object:nil)
            NotificationCenter.default.addObserver(self, selector:#selector(fit), name:NSWindow.didEndLiveResizeNotification, object:window)
            NotificationCenter.default.addObserver(self, selector:#selector(fit), name:NSWindow.didChangeScreenNotification, object:window)
            fit()
        }
        @objc func fit() {
            DispatchQueue.main.async { [weak self] in
                guard let w = self?.window, !w.inLiveResize, NSEvent.pressedMouseButtons == 0, !w.styleMask.contains(.fullScreen),
                      let visible = (w.screen ?? NSScreen.main)?.visibleFrame else { return }
                var frame = w.frame
                frame.size.width = min(frame.width,visible.width)
                frame.size.height = min(frame.height,visible.height)
                frame.origin.x = min(max(frame.minX,visible.minX),visible.maxX-frame.width)
                frame.origin.y = min(max(frame.minY,visible.minY),visible.maxY-frame.height)
                if frame != w.frame { w.setFrame(frame,display:true) }
            }
        }
    }
    func makeNSView(context: Context) -> Anchor { Anchor() }
    func updateNSView(_ view: Anchor, context: Context) {}
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication) -> Bool { true }
}
@main
struct MovaApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    var body: some Scene {
        Window("Mova",id:"studio") { Studio() }.defaultSize(width:960,height:620)
    }
}
