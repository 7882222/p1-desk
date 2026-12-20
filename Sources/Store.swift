import Foundation
import Combine

final class StudioStore: ObservableObject {
    @Published var parameters = StudioDesign.parameters
    @Published var presets: [StudioPreset] = []
    @Published var presetName = "Studio Vocal"
    @Published var notice = ""
    @Published var snapshotA: [Parameter]?
    @Published var snapshotB: [Parameter]?
    @Published private(set) var undoStack: [[Parameter]] = []
    @Published private(set) var redoStack: [[Parameter]] = []
    private let key = "P1Desk.savedPreset.v1"
    init(){
        if let data=UserDefaults.standard.data(forKey:key),let p=try? JSONDecoder().decode([StudioPreset].self,from:data){presets=p}
    }
    func checkpoint(){
        if undoStack.last != parameters { undoStack.append(parameters) }
        if undoStack.count > 50 { undoStack.removeFirst() }
        redoStack.removeAll()
    }
    func undo(){
        guard let prev=undoStack.popLast() else{return}
        redoStack.append(parameters);parameters=prev;notice="Edit undone"
    }
    func redo(){
        guard let next=redoStack.popLast() else{return}
        undoStack.append(parameters);parameters=next;notice="Edit restored"
    }
    func restore(_ p:[Parameter], message:String){
        checkpoint();parameters=p;notice=message
    }
    func copyMixToCue(){
        checkpoint()
        for name in ["Mic 1","Mic 2","Backing track","Instrument"] {
            if let gain=parameters.first(where:{$0.id=="gain."+name})?.value,
               let i=parameters.firstIndex(where:{$0.id=="cue."+name}) {parameters[i].value=gain}
            if let mute=parameters.first(where:{$0.id=="mute."+name})?.value,
               let i=parameters.firstIndex(where:{$0.id=="cuemute."+name}) {parameters[i].value=mute}
        }
        notice="Main mix copied to headphone mix preview"
    }
    func importPreset(_ p:StudioPreset){
        guard !p.name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else {notice="Invalid preset name";return}
        load(p)
        presets.append(StudioPreset(name:presetName,parameters:parameters));persist()
        notice="Preset imported"
    }
    func save(){
        let n=presetName.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !n.isEmpty else {notice="Enter a preset name";return}
        presets.append(StudioPreset(name:n,parameters:parameters))
        persist();notice="Preset saved on this Mac"
    }
    func load(_ p:StudioPreset){
        // Match only known fields and constrain imported ranges to local schema.
        var next=StudioDesign.parameters
        for i in next.indices {
            if let old=p.parameters.first(where:{$0.id==next[i].id}),old.value.isFinite {
                next[i].value=min(next[i].max,max(next[i].min,old.value))
            }
        }
        checkpoint();parameters=next;presetName=p.name;notice="Preset loaded on this Mac"
    }
    func remove(_ id:UUID){presets.removeAll{$0.id==id};persist()}
    private func persist(){
        if let data=try? JSONEncoder().encode(presets){UserDefaults.standard.set(data,forKey:key)}
    }
}
