import Foundation

struct Parameter: Codable, Identifiable, Equatable {
    var id: String
    var label: String
    var group: String
    var value: Double
    var min: Double
    var max: Double
    var step: Double
    var unit: String
}

struct StudioPreset: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var date = Date()
    var parameters: [Parameter]
}

struct CommandEntry: Codable, Identifiable {
    var name: String
    var china: String?
    var globalVersion: String?
    var id: String { name }
}

enum StudioDesign {
    static let groups = ["Mixer", "Equalizer", "Dynamics", "Space", "Monitoring", "Cue Mix", "Device"]
    // Values and ranges here are local planning values, not device limits.
    static var parameters: [Parameter] {
        var p = [Parameter]()
        func add(_ id: String, _ label: String, _ group: String, _ value: Double, _ lo: Double, _ hi: Double, _ step: Double, _ unit: String) {
            p.append(Parameter(id:id,label:label,group:group,value:value,min:lo,max:hi,step:step,unit:unit))
        }
        for name in ["Mic 1","Mic 2","Backing track","Instrument","Master"] {
            add("gain."+name,name,"Mixer",0,-60,12,0.5,"dB")
            add("mute."+name,name+" mute","Mixer",0,0,1,1,"")
        }
        for name in ["Mic 1","Mic 2","Backing track","Instrument"] {
            add("cue."+name,name+" cue level","Cue Mix",0,-60,12,0.5,"dB")
            add("cuemute."+name,name+" cue mute","Cue Mix",0,0,1,1,"")
        }
        add("cue.master","Cue output level","Cue Mix",35,0,100,1,"%")
        add("input.delay","Input delay","Mixer",0,0,100,0.5,"ms")
        add("hpf","High-pass","Equalizer",80,20,250,1,"Hz")
        for (i,freq) in [80.0,250,750,2500,8000].enumerated() {
            add("eq.\(i).freq","Band \(i+1) frequency","Equalizer",freq,20,20000,1,"Hz")
            add("eq.\(i).gain","Band \(i+1) gain","Equalizer",0,-18,18,0.5,"dB")
            add("eq.\(i).q","Band \(i+1) Q","Equalizer",1,0.2,10,0.1,"")
        }
        add("comp.on","Compressor","Dynamics",0,0,1,1,"")
        add("comp.threshold","Threshold","Dynamics",-18,-60,0,1,"dB")
        add("comp.ratio","Ratio","Dynamics",3,1,20,0.1,":1")
        add("comp.attack","Attack","Dynamics",15,1,200,1,"ms")
        add("comp.release","Release","Dynamics",120,10,1000,5,"ms")
        add("comp.makeup","Make-up","Dynamics",0,0,24,0.5,"dB")
        add("multiband.on","Multiband compressor","Dynamics",0,0,1,1,"")
        add("sidechain.on","Sidechain dynamics","Dynamics",0,0,1,1,"")
        add("agc.on","Loudness AGC","Dynamics",0,0,1,1,"")
        add("agc.target","AGC target","Dynamics",-18,-30,-8,1,"LUFS")
        add("dodge.on","Ducking","Dynamics",0,0,1,1,"")
        add("dodge.depth","Ducking depth","Dynamics",6,0,24,0.5,"dB")
        add("carving.on","Smart carving","Dynamics",0,0,1,1,"")
        add("gate.on","Noise gate","Dynamics",0,0,1,1,"")
        add("gate.threshold","Gate threshold","Dynamics",-45,-80,0,1,"dB")
        add("deesser.on","De-esser","Dynamics",0,0,1,1,"")
        add("deesser.freq","Frequency","Dynamics",6500,2000,12000,50,"Hz")
        add("deesser.threshold","De-esser threshold","Dynamics",-20,-60,0,1,"dB")
        add("distortion.mix","Distortion mix","Dynamics",0,0,100,1,"%")
        add("reverb.mix","Reverb mix","Space",15,0,100,1,"%")
        add("reverb.decay","Reverb decay","Space",1.6,0.1,10,0.1,"s")
        add("room.mix","Room effect mix","Space",0,0,100,1,"%")
        add("delay.mix","Delay mix","Space",0,0,100,1,"%")
        add("delay.time","Delay time","Space",200,1,1500,1,"ms")
        add("delay.feedback","Feedback","Space",20,0,95,1,"%")
        add("monitor.mic","Vocal monitor","Monitoring",50,0,100,1,"%")
        add("monitor.bgm","Backing monitor","Monitoring",50,0,100,1,"%")
        add("monitor.level","Headphone level","Monitoring",35,0,100,1,"%")
        add("monitor.mute","Monitor mute","Monitoring",0,0,1,1,"")
        return p
    }
}
