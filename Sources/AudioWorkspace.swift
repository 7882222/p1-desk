import AVFoundation
import CoreAudio
import SwiftUI
import AppKit
import UniformTypeIdentifiers

// The host analyzer never connects its input to a playback output.
struct AudioReading {
    var rms = -120.0
    var peak = -120.0
    var clipped = false
    var bands = Array(repeating: -100.0, count: 10)
    static let frequencies = [63.0,125,250,500,1000,2000,4000,6000,8000,12000]
    static func db(_ value:Double)->Double {20*log10(max(0.000001,value))}
    static func measure(_ buffer:AVAudioPCMBuffer)->AudioReading {
        guard let channels=buffer.floatChannelData else{return AudioReading()}
        let n=Int(buffer.frameLength), c=Int(buffer.format.channelCount)
        guard n>1,c>0 else{return AudioReading()}
        var sum=0.0, peak=0.0
        for ch in 0..<c {
            for i in 0..<n {
                let v=Double(channels[ch][i])
                guard v.isFinite else{continue}
                sum += v*v;peak=max(peak,abs(v))
            }
        }
        // Center-frequency probes (not calibrated octave-band SPL).
        let fs=buffer.format.sampleRate
        let count=min(n,2048)
        var bands=[Double]()
        for f in Self.frequencies {
            guard f < fs/2 else{bands.append(-120);continue}
            let coeff=2*cos(2*Double.pi*f/fs)
            var strongest=0.0
            for ch in 0..<c {
                var s1=0.0,s2=0.0
                for i in 0..<count {
                    let win=0.5-0.5*cos(2*Double.pi*Double(i)/Double(count-1))
                    let v=Double(channels[ch][i])
                    let s0=(v.isFinite ? v : 0)*win + coeff*s1-s2
                    s2=s1;s1=s0
                }
                strongest=max(strongest,sqrt(max(0,s1*s1+s2*s2-coeff*s1*s2))*4/Double(count))
            }
            bands.append(db(strongest))
        }
        return AudioReading(rms:db(sqrt(sum/Double(n*c))),peak:db(peak),clipped:peak>=0.999,bands:bands)
    }
}

final class AudioWorkspace: ObservableObject {
    @Published private(set) var running=false
    @Published private(set) var recording=false
    @Published private(set) var reading=AudioReading()
    @Published private(set) var inputName="Unknown input"
    @Published private(set) var message="Choose MELO P1 in macOS Sound → Input, then start listening."
    @Published private(set) var clipCount=0
    @Published private(set) var narrowTone=false
    @Published private(set) var referenceA:FileReading?
    @Published private(set) var referenceB:FileReading?
    @Published var leftProfile=0.0
    @Published var rightProfile=0.0
    private var engine:AVAudioEngine?
    private var tapInstalled=false
    private var generation=UUID()
    private var toneFrames=0
    private var selectedInput:AudioDeviceID=0
    private var configObserver:NSObjectProtocol?
    private let sink=RecordingSink()

    init(){
        leftProfile=max(-12,min(0,UserDefaults.standard.double(forKey:"P1Desk.profile.left")))
        rightProfile=max(-12,min(0,UserDefaults.standard.double(forKey:"P1Desk.profile.right")))
        refreshInput()
    }
    static func defaultInput()->(AudioDeviceID,String) {
        var addr=AudioObjectPropertyAddress(mSelector:kAudioHardwarePropertyDefaultInputDevice,mScope:kAudioObjectPropertyScopeGlobal,mElement:kAudioObjectPropertyElementMain)
        var device=AudioDeviceID(0),size=UInt32(MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject),&addr,0,nil,&size,&device)==noErr,device != 0 else{return (0,"No audio input")}
        addr.mSelector=kAudioObjectPropertyName
        var name:CFString="Unknown input" as CFString
        size=UInt32(MemoryLayout<CFString>.size)
        guard AudioObjectGetPropertyData(device,&addr,0,nil,&size,&name)==noErr else{return (device,"Unknown input")}
        return (device,name as String)
    }
    func refreshInput(){inputName=Self.defaultInput().1}
    func start(expectedName:String){
        guard !running else{return}
        let requested=Self.defaultInput()
        guard requested.1==expectedName else{message="Input changed. Please confirm again.";refreshInput();return}
        inputName=requested.1
        guard requested.0 != 0 else{message="No audio input is available.";return}
        // Do not silently open another microphone.
        let token=UUID();generation=token
        AVCaptureDevice.requestAccess(for:.audio){[weak self] allowed in
            DispatchQueue.main.async {
                guard let self=self,self.generation==token else{return}
                guard allowed else{self.message="Microphone access is off. Allow P1 Desk in Privacy & Security.";return}
                guard Self.defaultInput().0==requested.0 else{self.message="The audio input changed. Please try again.";self.refreshInput();return}
                self.begin(device:requested.0,token:token)
            }
        }
    }
    private func begin(device:AudioDeviceID,token:UUID){
        let e=AVAudioEngine(), input=e.inputNode
        let format=input.outputFormat(forBus:0)
        guard format.sampleRate>0,format.channelCount>0 else {message="This input is unavailable.";return}
        // Never add a connection to the main mixer or output node.
        let sink=self.sink
        input.installTap(onBus:0,bufferSize:2048,format:format){[weak self] buffer,_ in
            let r=AudioReading.measure(buffer)
            let failed=sink.append(buffer)
            DispatchQueue.main.async {
                guard let self=self,self.generation==token,self.running else{return}
                if failed {self.recording=false;self.message="Recording stopped: the file could not be written."}
                self.receive(r)
            }
        }
        tapInstalled=true;engine=e;selectedInput=device
        do {
            try e.start()
            running=true;clipCount=0;toneFrames=0;narrowTone=false
            message="Listening to "+inputName
            configObserver=NotificationCenter.default.addObserver(forName:.AVAudioEngineConfigurationChange,object:e,queue:.main){[weak self] _ in
                guard let self=self,self.generation==token else{return}
                self.stop();self.refreshInput();self.message="Audio connection changed. Start listening again."
            }
        } catch {stop();message="Could not start audio. Check input selection and permissions."}
    }
    private func receive(_ r:AudioReading){
        // Stop if macOS switches to a different microphone.
        guard Self.defaultInput().0==selectedInput else {stop();refreshInput();message="Input changed. Start listening again.";return}
        reading=r
        if r.clipped{clipCount += 1}
        let sorted=r.bands.sorted(by:>)
        if sorted.count>1 && sorted[0] > -35 && sorted[0]-sorted[1]>18 {toneFrames += 1}
        else {toneFrames=0}
        narrowTone=toneFrames>=12
    }
    func stop(){
        generation=UUID()
        if let o=configObserver {NotificationCenter.default.removeObserver(o);configObserver=nil}
        engine?.stop()
        if tapInstalled {engine?.inputNode.removeTap(onBus:0);tapInstalled=false}
        engine=nil;sink.close();recording=false;running=false;reading=AudioReading();narrowTone=false
        message="Listening stopped."
    }
    func toggleRecording(){
        if recording {sink.close();recording=false;message="Recording saved.";return}
        guard running,let engine=engine else{return}
        let panel=NSSavePanel();panel.allowedContentTypes=[.wav];panel.nameFieldStringValue="MELO-session.wav"
        guard panel.runModal() == .OK,let url=panel.url else{return}
        guard running,self.engine === engine else{message="Audio connection changed.";return}
        do{
            try sink.open(url,format:engine.inputNode.outputFormat(forBus:0))
            recording=true;message="Recording to "+url.lastPathComponent
        }catch{message="Could not create the recording."}
    }
    func saveProfile(){
        UserDefaults.standard.set(leftProfile,forKey:"P1Desk.profile.left")
        UserDefaults.standard.set(rightProfile,forKey:"P1Desk.profile.right")
        message="Balance preference saved. It does not change the sound."
    }
    func analyzeFile(_ slot:String){
        let panel=NSOpenPanel();panel.allowedContentTypes=[.audio];panel.allowsMultipleSelection=false
        guard panel.runModal() == .OK,let url=panel.url else{return}
        message="Analyzing "+url.lastPathComponent+"…"
        DispatchQueue.global(qos:.userInitiated).async {
            let result=try? FileReading.analyze(url)
            DispatchQueue.main.async{[weak self] in
                guard let self=self else{return}
                if let r=result {
                    if slot=="A"{self.referenceA=r}else{self.referenceB=r}
                    self.message="Analysis ready."
                }else{self.message="Could not analyze this audio file."}
            }
        }
    }
}

// Synchronize ownership of the audio file between the UI and capture callback.
private final class RecordingSink {
    private let lock=NSLock()
    private var file:AVAudioFile?
    func open(_ url:URL,format:AVAudioFormat)throws {
        lock.lock();defer{lock.unlock()}
        file=try AVAudioFile(forWriting:url,settings:format.settings,commonFormat:format.commonFormat,interleaved:format.isInterleaved)
    }
    func append(_ buffer:AVAudioPCMBuffer)->Bool {
        lock.lock();defer{lock.unlock()}
        guard let file=file else{return false}
        do{try file.write(from:buffer);return false}
        catch{self.file=nil;return true}
    }
    func close(){lock.lock();file=nil;lock.unlock()}
}
struct FileReading {
    let name:String
    let seconds:Double
    let rms:Double
    let peak:Double
    let clippedSamples:Int64
    static func analyze(_ url:URL)throws->FileReading {
        let file=try AVAudioFile(forReading:url,commonFormat:.pcmFormatFloat32,interleaved:false)
        let format=file.processingFormat
        guard let buffer=AVAudioPCMBuffer(pcmFormat:format,frameCapacity:8192) else{throw NSError(domain:"Audio",code:1)}
        var sum=0.0,peak=0.0,count:Int64=0,clips:Int64=0,frames:Int64=0
        // Limit work to 30 minutes, reject longer files rather than silently truncate.
        guard file.length <= AVAudioFramePosition(format.sampleRate*1800) else{throw NSError(domain:"Audio",code:2)}
        while file.framePosition<file.length {
            try file.read(into:buffer)
            guard buffer.frameLength>0,let ch=buffer.floatChannelData else{break}
            frames += Int64(buffer.frameLength)
            for c in 0..<Int(format.channelCount) {
                for i in 0..<Int(buffer.frameLength) {
                    let v=Double(ch[c][i]);let a=v.isFinite ? abs(v):0
                    count+=1;sum+=a*a;peak=max(peak,a)
                    if a>=0.999{clips+=1}
                }
            }
        }
        guard count>0 else{throw NSError(domain:"Audio",code:3)}
        return FileReading(name:url.lastPathComponent,seconds:Double(frames)/format.sampleRate,rms:AudioReading.db(sqrt(sum/Double(count))),peak:AudioReading.db(peak),clippedSamples:clips)
    }
}

struct AudioToolsView:View {
    @ObservedObject var audio:AudioWorkspace
    @State private var confirmInput=false
    @State private var confirmedInput=""
    var body:some View {
        VStack(alignment:.leading,spacing:18) {
            GroupBox("Live input") {
                VStack(alignment:.leading,spacing:12) {
                    HStack {
                        Text(audio.inputName).font(.headline)
                        Spacer()
                        Button("Refresh"){audio.refreshInput()}.disabled(audio.running)
                        Button(audio.running ? "Stop listening":"Start listening"){
                            if audio.running{audio.stop()}else{audio.refreshInput();confirmedInput=audio.inputName;confirmInput=true}
                        }.buttonStyle(.borderedProminent)
                    }
                    Text("Select the intended input in macOS System Settings → Sound. No microphone audio is played back.").font(.caption).foregroundStyle(.secondary)
                    meter("Peak",value:audio.reading.peak)
                    meter("Average level",value:audio.reading.rms)
                    if audio.running {
                        Text(audio.reading.peak > -3 ? "Level is close to clipping. Consider reducing input gain." : audio.reading.peak < -30 ? "Signal is quiet. Check mic distance and input settings." : "Input level detected.").font(.caption)
                        Text("Clipped buffers: \(audio.clipCount)").font(.caption).foregroundStyle(.secondary)
                        if audio.narrowTone {Label("Persistent narrow tone detected. Check for feedback; this is not a feedback suppressor.",systemImage:"exclamationmark.triangle").foregroundStyle(.orange).font(.caption)}
                    }
                    Button(audio.recording ? "Stop recording":"Record to file…"){audio.toggleRecording()}.disabled(!audio.running)
                }.padding(8)
            }
            GroupBox("Frequency overview") {
                HStack(alignment:.bottom,spacing:8) {
                    ForEach(AudioReading.frequencies.indices,id:\.self){i in
                        VStack{
                            GeometryReader {g in
                                VStack {Spacer(minLength:0);RoundedRectangle(cornerRadius:3).fill(Color(red:246/255,green:100/255,blue:84/255)).frame(height:g.size.height*CGFloat(max(0,min(1,(audio.reading.bands[i]+80)/80))))}
                            }.frame(height:100)
                            Text(String(format:"%.0f",AudioReading.frequencies[i])).font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                }.padding(8)
                Text("Frequency samples in Hz; not calibrated sound pressure.").font(.caption).foregroundStyle(.secondary)
            }
            GroupBox("Compare two recordings") {
                HStack(alignment:.top,spacing:10) {
                    fileCard("A",audio.referenceA)
                    fileCard("B",audio.referenceB)
                }.padding(8)
            }
            GroupBox("Personal headphone balance") {
                VStack(alignment:.leading,spacing:9) {
                    Text("Save your preferred left/right balance for future compatible monitoring. Not applied to your headphones in this build.").font(.caption).foregroundStyle(.secondary)
                    HStack {Text("Left");Slider(value:$audio.leftProfile,in:-12...0,step:1);Text("\(Int(audio.leftProfile)) dB")}
                    HStack {Text("Right");Slider(value:$audio.rightProfile,in:-12...0,step:1);Text("\(Int(audio.rightProfile)) dB")}
                    Button("Save balance preference"){audio.saveProfile()}
                }.padding(8)
            }
            Text(audio.message).font(.caption).foregroundStyle(.secondary)
        }.confirmationDialog("Listen to \(audio.inputName)?",isPresented:$confirmInput,titleVisibility:.visible) {
            Button("Start listening"){audio.start(expectedName:confirmedInput)}
        }
    }
    private func fileCard(_ slot:String,_ r:FileReading?)->some View {
        VStack(alignment:.leading,spacing:8) {
            Button("Choose recording "+slot+"…"){audio.analyzeFile(slot)}
            if let r=r {
                Text(r.name).lineLimit(1)
                Text(String(format:"%.1f s  •  Peak %.1f dBFS",r.seconds,r.peak))
                Text(String(format:"RMS %.1f dBFS  •  Crest %.1f dB",r.rms,r.peak-r.rms))
                Text("Clipped samples: \(r.clippedSamples)")
            }else {Text("No file selected").foregroundStyle(.secondary)}
        }.font(.caption).frame(maxWidth:.infinity,alignment:.leading)
    }
    private func meter(_ title:String,value:Double)->some View {
        HStack {
            Text(title).frame(width:100,alignment:.leading)
            ProgressView(value:max(0,min(1,(value+60)/60))).tint(value > -3 ? .orange : .green)
            Text(audio.running ? String(format:"%.1f dBFS",value) : "—").font(.caption.monospaced()).frame(width:86,alignment:.trailing)
        }
    }
}
