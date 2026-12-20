import SwiftUI
import AppKit
import UniformTypeIdentifiers

@main struct P1DeskApp: App {
    @StateObject private var store = StudioStore()
    @StateObject private var monitor = HIDMonitor()
    var body: some Scene {
        WindowGroup {
            StudioView().environmentObject(store).environmentObject(monitor)
                .frame(minWidth: 900, minHeight: 650).preferredColorScheme(.dark)
        }.windowStyle(.titleBar)
    }
}

struct StudioView: View {
    @EnvironmentObject var store: StudioStore
    @EnvironmentObject var monitor: HIDMonitor
    @StateObject private var audio = AudioWorkspace()
    @AppStorage("P1Desk.studioMode") private var studioMode = false
    @State private var page = "Mix"
    @State private var showReset = false
    private let accent = Color(red: 246/255, green: 100/255, blue: 84/255)
    private let basic = [("Mix","slider.vertical.3"),("Sound","waveform"),("Headphones","headphones"),("Presets","folder")]
    private let advanced = [("Equalizer","waveform.path"),("Dynamics","waveform.path.ecg"),("Space","sparkles"),("Cue Mix","headphones"),("Audio tools","waveform.and.mic"),("Signal Flow","arrow.triangle.branch")]
    private var connected: Bool { monitor.connected }
    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Divider()
            VStack(alignment: .leading, spacing: 0) {
                header
                Divider()
                HStack(spacing: 10) {
                    Image(systemName: "info.circle")
                    Text("Preview mode — mixer settings are saved on this Mac only. Device control is not available in this build.")
                        .font(.caption)
                    Spacer(minLength: 0)
                }.padding(12).foregroundStyle(.orange).background(Color.orange.opacity(0.08))
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        switch page {
                        case "Mix": mixView
                        case "Sound": soundView
                        case "Headphones": headphonesView
                        case "Presets": presetsView
                        case "Audio tools": AudioToolsView(audio: audio)
                        case "Signal Flow": signalFlowView
                        default: advancedControls
                        }
                    }.padding(24).frame(maxWidth: .infinity, alignment: .leading)
                }
                Divider()
                HStack {
                    Text(store.notice.isEmpty ? "Your presets stay on this Mac." : store.notice).font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button {store.undo()} label: {Image(systemName:"arrow.uturn.backward")}.help("Undo").disabled(store.undoStack.isEmpty)
                    Button {store.redo()} label: {Image(systemName:"arrow.uturn.forward")}.help("Redo").disabled(store.redoStack.isEmpty)
                }.padding(12)
            }.background(Color(red:26/255,green:28/255,blue:31/255))
        }.tint(accent)
            .onAppear { monitor.start() }
            .onDisappear { monitor.stop(); audio.stop() }
            .onChange(of: page) { value in if value != "Audio tools" {audio.stop()} }
            .onChange(of: studioMode) { value in if !value && !basic.contains(where:{$0.0 == page}) {page="Mix"} }
            .confirmationDialog("Reset your local settings?",isPresented:$showReset) {
                Button("Reset",role:.destructive){store.restore(StudioDesign.parameters,message:"Defaults restored on this Mac")}
            }
    }
    private var sidebar: some View {
        VStack(alignment:.leading,spacing:16) {
            VStack(alignment:.leading,spacing:5) {
                Text("P1 Desk").font(.system(size:26,weight:.bold))
                Text("MELO P1").font(.subheadline).foregroundStyle(.secondary)
            }.padding(.horizontal,16).padding(.top,24)
            Picker("Controls", selection:$studioMode) {
                Text("Simple").tag(false); Text("Studio").tag(true)
            }.pickerStyle(.segmented).padding(.horizontal,12)
            ScrollView {
                VStack(spacing:5) {
                    ForEach((basic + (studioMode ? advanced : [])).indices,id:\.self) { i in
                        let item=(basic + (studioMode ? advanced : []))[i]
                        Button {page=item.0} label:{
                            HStack(spacing:10) {
                                Image(systemName:item.1).frame(width:22);Text(item.0);Spacer()
                            }.padding(11).foregroundStyle(page == item.0 ? accent : Color.primary)
                                .background(page == item.0 ? accent.opacity(0.14) : Color.clear,in:RoundedRectangle(cornerRadius:8))
                        }.buttonStyle(.plain)
                    }
                }.padding(.horizontal,8)
            }
            Spacer(minLength:0)
            VStack(alignment:.leading,spacing:8) {
                Label(connected ? "MELO P1 detected" : "Connect your MELO P1",systemImage:connected ? "checkmark.circle.fill" : "cable.connector")
                    .font(.subheadline).foregroundStyle(connected ? .green : .secondary)
                if !connected {
                    Text("Use the USB data cable.").font(.caption).foregroundStyle(.secondary)
                    if !monitor.running {Button("Try again"){monitor.start()}}
                }
            }.padding(16)
        }.frame(width:205).background(Color(red:20/255,green:20/255,blue:20/255))
    }
    private var header: some View {
        HStack {
            VStack(alignment:.leading,spacing:5) {
                Text(page).font(.system(size:29,weight:.semibold))
                Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer()
            if page != "Presets" && page != "Audio tools" {
                Button {page="Presets"} label:{Label("Save settings",systemImage:"bookmark")}
                    .buttonStyle(.bordered)
            }
        }.padding(24)
    }
    private var subtitle: String {
        switch page {
        case "Mix": return "Balance your voice, music and instruments."
        case "Sound": return "Shape your voice with a few simple controls."
        case "Headphones": return "Choose how much of yourself and the music you hear."
        case "Presets": return "Save settings for practice, recording or performance."
        case "Audio tools": return "Measure and record audio from your Mac’s selected input."
        default: return "Fine-tune your studio settings."
        }
    }
    private var mixView: some View {
        VStack(alignment:.leading,spacing:18) {
            HStack(spacing:12) {
                ForEach(["Mic 1","Mic 2","Backing track","Instrument","Master"],id:\.self) {name in
                    if let i=store.parameters.firstIndex(where:{$0.id=="gain."+name}) {channel(i)}
                }
            }
            if studioMode, let i=index("input.delay"){parameter(i)}
            if !studioMode {
                Button {page="Sound"} label:{Label("Adjust your sound",systemImage:"waveform")}
                    .buttonStyle(.borderedProminent)
            } else {comparison}
        }
    }
    private var soundView: some View {
        VStack(alignment:.leading,spacing:16) {
            Text("Tone").font(.title3.weight(.semibold))
            grid([("eq.0.gain","Bass"),("eq.2.gain","Mid"),("eq.4.gain","Treble")])
            Text("Voice effects").font(.title3.weight(.semibold))
            grid([("comp.on","Even out voice volume"),("gate.on","Reduce background noise"),("deesser.on","Soften harsh S sounds"),("reverb.mix","Reverb"),("delay.mix","Echo")])
            Button("Reset settings"){showReset=true}
        }
    }
    private var headphonesView: some View {
        VStack(alignment:.leading,spacing:16) {
            grid([("monitor.mic","My voice"),("monitor.bgm","Music"),("monitor.level","Headphone volume"),("monitor.mute","Mute headphones")])
            if studioMode {Button("Separate headphone mix"){page="Cue Mix"}.buttonStyle(.bordered)}
            Text("Headphone settings are local previews; they do not change your listening volume.").font(.caption).foregroundStyle(.secondary)
        }
    }
    private func index(_ id:String)->Int? {store.parameters.firstIndex(where:{$0.id==id})}
    private func grid(_ fields:[(String,String)])->some View {
        LazyVGrid(columns:[GridItem(.flexible()),GridItem(.flexible())],spacing:12) {
            ForEach(fields.indices,id:\.self){i in
                let field=fields[i]
                if let i=index(field.0){parameter(i,label:field.1)}
            }
        }
    }
    private var advancedControls: some View {
        VStack(alignment:.leading,spacing:16) {
            if page == "Equalizer" {EQCurve(parameters:store.parameters).frame(height:155)}
            if page == "Cue Mix" {
                Text("Plan a separate headphone mix. Independent hardware routing is not confirmed.").font(.caption).foregroundStyle(.secondary)
                Button("Copy main mix"){store.copyMixToCue()}
            }
            LazyVGrid(columns:[GridItem(.flexible()),GridItem(.flexible())],spacing:12) {
                ForEach(store.parameters.indices.filter{store.parameters[$0].group==page},id:\.self){i in parameter(i)}
            }
            comparison
        }
    }
    private var comparison: some View {
        HStack {
            Text("Compare settings").foregroundStyle(.secondary)
            Spacer()
            Button("Store A"){store.snapshotA=store.parameters;store.notice="A saved"}
            Button("Store B"){store.snapshotB=store.parameters;store.notice="B saved"}
            Button("Recall A"){if let a=store.snapshotA{store.restore(a,message:"A recalled")}}.disabled(store.snapshotA==nil)
            Button("Recall B"){if let b=store.snapshotB{store.restore(b,message:"B recalled")}}.disabled(store.snapshotB==nil)
        }.font(.caption)
    }
    private func channel(_ i:Int)->some View {
        let p=store.parameters[i]
        let muteIndex=index("mute."+String(p.id.dropFirst(5)))
        return VStack(spacing:16) {
            Text(p.label).font(.headline).lineLimit(1).minimumScaleFactor(0.75)
            Text(String(format:"%+.1f dB",p.value)).font(.system(.title3,design:.monospaced))
            Slider(value:$store.parameters[i].value,in:p.min...p.max,step:p.step,onEditingChanged:{if $0 {store.checkpoint()}})
                .frame(width:200).rotationEffect(.degrees(-90)).frame(width:40,height:205)
                .accessibilityLabel(p.label)
            if let m=muteIndex {
                Button(store.parameters[m].value==1 ? "Muted":"Mute"){store.checkpoint();store.parameters[m].value=1-store.parameters[m].value}
                    .tint(store.parameters[m].value==1 ? .orange : accent)
            }
        }.frame(maxWidth:.infinity).padding(15).background(Color.white.opacity(0.055),in:RoundedRectangle(cornerRadius:12))
    }
    private func parameter(_ i:Int,label:String?=nil)->some View {
        let p=store.parameters[i]
        let isToggle=p.min==0 && p.max==1 && p.step==1
        return VStack(alignment:.leading,spacing:14) {
            HStack {
                Text(label ?? p.label).font(.subheadline)
                Spacer()
                if isToggle {
                    Toggle("",isOn:Binding(get:{store.parameters[i].value==1},set:{store.checkpoint();store.parameters[i].value=$0 ? 1:0})).labelsHidden().accessibilityLabel(label ?? p.label)
                } else {
                    Text(String(format:p.step<1 ? "%.1f %@" : "%.0f %@",p.value,p.unit)).font(.caption.monospaced()).foregroundStyle(accent)
                }
            }
            if !isToggle {
                Slider(value:$store.parameters[i].value,in:p.min...p.max,step:p.step,onEditingChanged:{if $0 {store.checkpoint()}}).accessibilityLabel(label ?? p.label)
            }
        }.padding(16).background(Color.white.opacity(0.055),in:RoundedRectangle(cornerRadius:10))
    }
    private var presetsView: some View {
        VStack(alignment:.leading,spacing:16) {
            HStack {
                TextField("Name your preset",text:$store.presetName).textFieldStyle(.roundedBorder)
                Button("Save"){store.save()}.buttonStyle(.borderedProminent)
                Menu("More") {
                    Button("Import preset…"){importPreset()}
                    Button("Export current settings…"){exportPreset()}
                    Button("Reset settings"){showReset=true}
                }
            }
            if store.presets.isEmpty {Text("No saved presets yet.").foregroundStyle(.secondary)}
            ForEach(store.presets){p in
                HStack {
                    VStack(alignment:.leading){Text(p.name).font(.headline);Text(p.date.formatted()).font(.caption).foregroundStyle(.secondary)}
                    Spacer()
                    Button("Load"){store.load(p)}
                    Button(role:.destructive){store.remove(p.id)} label:{Image(systemName:"trash")}
                }.padding(14).background(Color.white.opacity(0.05),in:RoundedRectangle(cornerRadius:9))
            }
        }
    }
    private var signalFlowView: some View {
        VStack(alignment:.leading,spacing:14) {
            Text("Explore processing stages").font(.headline)
            Text("This is a navigation guide, not a verified hardware signal path.").foregroundStyle(.secondary).font(.caption)
            ForEach(["Mix","Equalizer","Dynamics","Space","Headphones"],id:\.self){stage in
                Button {page=stage} label:{Label(stage,systemImage:"arrow.right.circle")}
            }
        }
    }
    private func importPreset(){
        let panel=NSOpenPanel();panel.allowedContentTypes=[.json];panel.allowsMultipleSelection=false
        guard panel.runModal() == .OK,let url=panel.url else{return}
        do {
            let size=try url.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? 0
            guard size<=1_000_000 else {store.notice="Preset file is too large";return}
            store.importPreset(try JSONDecoder().decode(StudioPreset.self,from:Data(contentsOf:url)))
        } catch {store.notice="Could not open this preset."}
    }
    private func exportPreset(){
        let p=StudioPreset(name:store.presetName,parameters:store.parameters)
        let panel=NSSavePanel();panel.nameFieldStringValue="P1Desk-preset.json";panel.allowedContentTypes=[.json]
        guard panel.runModal() == .OK,let url=panel.url else{return}
        do {try JSONEncoder().encode(p).write(to:url,options:.atomic);store.notice="Preset exported"}
        catch {store.notice="Could not save preset."}
    }
}

struct EQCurve:View{
    var parameters:[Parameter]
    var body:some View{
        Canvas { ctx,size in
            let w=size.width,h=size.height
            for f in [20.0,100,1000,10000,20000]{
                let x=w*CGFloat(log(f/20)/log(1000))
                var grid=Path();grid.move(to:CGPoint(x:x,y:0));grid.addLine(to:CGPoint(x:x,y:h))
                ctx.stroke(grid,with:.color(.white.opacity(0.1)),lineWidth:1)
            }
            var mid=Path();mid.move(to:CGPoint(x:0,y:h/2));mid.addLine(to:CGPoint(x:w,y:h/2));ctx.stroke(mid,with:.color(.white.opacity(0.2)),lineWidth:1)
            var curve=Path()
            // Illustrative sum of log-Gaussian bands, not a measured hardware response.
            for j in 0...200{
                let x=Double(j)/200, f=20*pow(1000,x)
                var db=0.0
                for i in 0..<5{
                    let center=parameters.first{$0.id=="eq.\(i).freq"}?.value ?? 1000
                    let gain=parameters.first{$0.id=="eq.\(i).gain"}?.value ?? 0
                    let q=parameters.first{$0.id=="eq.\(i).q"}?.value ?? 1
                    db += gain*exp(-pow(log(f/center)*q,2))
                }
                let pt=CGPoint(x:CGFloat(x)*w,y:h/2-CGFloat(max(-24,min(24,db)))/24*h/2)
                if j==0{curve.move(to:pt)}else{curve.addLine(to:pt)}
            }
            ctx.stroke(curve,with:.color(Color(red:246.0/255,green:100.0/255,blue:84.0/255)),lineWidth:2.4)
        }.background(.black.opacity(0.3),in:RoundedRectangle(cornerRadius:8))
            .overlay(alignment:.topLeading){Text("Draft EQ illustration · not measured").font(.caption2).foregroundStyle(.secondary).padding(8)}
    }
}
