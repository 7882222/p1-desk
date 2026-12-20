import Foundation
import Combine

struct HIDEvent: Codable, Identifiable {
    var id = UUID()
    var kind: String
    var status: UInt32?
    var reportID: UInt32?
    var time: Double?
    var length: Int?
    var hex: String?
    enum CodingKeys: String,CodingKey { case kind,status,reportID,time,length,hex }
}
final class HIDMonitor: ObservableObject {
    @Published private(set) var running = false
    @Published private(set) var state = "Stopped"
    @Published private(set) var connected = false
    private var attachedCount = 0
    
    private var process: Process?
    private var pipe: Pipe?
    private var pending = Data()
    func start() {
        guard !running, let helper = Bundle.main.resourceURL?.appendingPathComponent("hid-monitor") else {return}
        guard FileManager.default.isExecutableFile(atPath:helper.path) else {state="Helper missing — rebuild app";return}
        let p=Process(), output=Pipe()
        p.executableURL=helper
        p.standardOutput=output
        p.standardError=FileHandle.nullDevice
        pending.removeAll()
        output.fileHandleForReading.readabilityHandler = { [weak self] h in
            let data=h.availableData
            if data.isEmpty {h.readabilityHandler=nil;return}
            DispatchQueue.main.async { [weak self] in
                guard let self=self,self.process === p else{return}
                self.consume(data)
            }
        }
        p.terminationHandler = { [weak self] terminated in
            DispatchQueue.main.async {
                guard let self=self,self.process === terminated else{return}
                self.running=false;self.connected=false;self.attachedCount=0
                self.state="Stopped (exit \(terminated.terminationStatus))"
                self.pipe?.fileHandleForReading.readabilityHandler=nil
                self.process=nil; self.pipe=nil
            }
        }
        process=p;pipe=output
        do {try p.run();running=true;state="Starting HID monitor…"}
        catch {state=error.localizedDescription;output.fileHandleForReading.readabilityHandler=nil;process=nil;pipe=nil}
    }
    func stop(){
        pipe?.fileHandleForReading.readabilityHandler=nil
        if let p=process,p.isRunning {p.terminate()}
        process=nil;pipe=nil;running=false;connected=false;attachedCount=0;state="Stopped";pending.removeAll()
    }
    private func consume(_ data:Data){
        pending.append(data)
        while let end=pending.firstIndex(of:10) {
            let line=Data(pending[..<end]);pending.removeSubrange(...end)
            guard let e=try? JSONDecoder().decode(HIDEvent.self,from:line) else {continue}
            switch e.kind {
            case "ready": if !state.contains("MELO P1 detected") {state="Waiting for MELO P1"}
            case "attached": if e.status==0 {attachedCount += 1;connected=true;state="MELO P1 detected"}
            case "detached": attachedCount=max(0,attachedCount-1);connected=attachedCount>0;state=connected ? "MELO P1 detected" : "Device disconnected"
            case "error": state="HID error \(e.status ?? 0)"
            case "report": break
            default:break
            }
        }
        if pending.count>65536 {pending.removeAll()}
    }
    deinit { if let p=process,p.isRunning {p.terminate()} }
}
