import SwiftUI
import AVFoundation

private let leaf=Color(red:0.157,green:0.396,blue:0.341)
private let mist=Color(red:0.933,green:0.957,blue:0.914)
private let ink=Color(red:0.149,green:0.231,blue:0.204)
private let clay=Color(red:0.862,green:0.50,blue:0.341)

@main struct MurmurApp: App {
    @StateObject private var store=MurmurStore()
    @Environment(\.scenePhase) private var scenePhase
    var body: some Scene {
        WindowGroup {
            HomeView(store:store)
                .tint(leaf)
                .onChange(of:scenePhase) { _,phase in if phase == .background { store.interrupt() } }
                .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)) { notification in
                    if let type=notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt, type==AVAudioSession.InterruptionType.began.rawValue {store.interrupt()}
                }
        }
    }
}
struct HomeView:View {
    @ObservedObject var store:MurmurStore
    var body:some View {
        TabView {
            NavigationStack { DictateView(store:store) }.tabItem{Label("Dictate",systemImage:"waveform")}
            NavigationStack { HistoryView(store:store) }.tabItem{Label("History",systemImage:"clock")}
            NavigationStack { VocabularyView(store:store) }.tabItem{Label("Dictionary",systemImage:"book")}
            NavigationStack { SettingsView(store:store) }.tabItem{Label("Settings",systemImage:"gearshape")}
        }
        .alert("Murmur",isPresented:Binding(get:{store.message != nil},set:{if !$0 {store.message=nil}})) {
            Button("OK",role:.cancel){store.message=nil}
        } message:{Text(store.message ?? "")}
    }
}
struct DictateView:View {
    @ObservedObject var store:MurmurStore
    var body:some View {
        ScrollView {
            VStack(alignment:.leading,spacing:22) {
                HStack { Label("MURMUR",systemImage:"waveform.path").font(.caption.weight(.heavy)).foregroundStyle(leaf);Spacer();Label("On-device",systemImage:"lock.shield").font(.caption.weight(.semibold)).foregroundStyle(leaf) }
                Text("Less typing.\nMore you.").font(.system(size:40,weight:.bold,design:.rounded))
                Text("Speak naturally and keep your words on your phone.").font(.body).foregroundStyle(.secondary)
                VStack(spacing:16) {
                    HStack(spacing:4) {
                        ForEach(0..<19,id:\.self) {i in
                            Capsule().fill(leaf.opacity(store.recording ? 0.85:0.34)).frame(width:5,height: 10 + CGFloat(1 + (i*13)%21) * CGFloat(store.recording ? 0.4+store.level*1.5:0.6))
                        }
                    }.frame(height:64).accessibilityHidden(true)
                    Text(store.phase).font(.headline)
                    Text(store.recording ? String(format:"%02d:%02d",Int(store.elapsed)/60,Int(store.elapsed)%60) : (store.processing ? store.progressText:"Tap to record a thought")).font(.subheadline.monospacedDigit()).foregroundStyle(ink.opacity(0.85))
                    if store.recording {
                        Button {store.finish()} label:{Label("Finish dictation",systemImage:"stop.fill").font(.headline).foregroundStyle(.white).frame(maxWidth:.infinity).padding(12)}.buttonStyle(.borderedProminent)
                    } else if !store.busy {
                        Button {store.begin()} label:{Label("Start dictating",systemImage:"mic.fill").font(.headline).foregroundStyle(.white).frame(maxWidth:.infinity).padding(12)}.buttonStyle(.borderedProminent).disabled(!store.storageReady)
                    } else { ProgressView().accessibilityLabel("Processing") }
                    if store.busy {Button("Cancel and retain saved audio",role:.cancel){store.cancel()}.font(.subheadline)}
                }.frame(maxWidth:.infinity).padding(22).background(mist,in:RoundedRectangle(cornerRadius:28)).foregroundStyle(ink)
                if let item=store.selected {
                    TranscriptCard(store:store,item:item)
                } else {
                    VStack(alignment:.leading,spacing:10){
                        Label("Your words, ready to use",systemImage:"doc.text").font(.headline)
                        Text("After recording, edit or copy the transcript into Messages, Notes, or any app that accepts pasted text. iPhone does not use Murmur's Android floating control.").foregroundStyle(.secondary)
                    }.padding(18).frame(maxWidth:.infinity,alignment:.leading).background(.thinMaterial,in:RoundedRectangle(cornerRadius:20))
                }
                Label("No account or subscription. Local recognition requires a supported language and device.",systemImage:"lock").font(.footnote).foregroundStyle(.secondary)
            }.padding(24).frame(maxWidth:640)
        }.navigationTitle("Dictation").navigationBarTitleDisplayMode(.inline)
    }
}
struct TranscriptCard:View {
    @ObservedObject var store:MurmurStore
    let item:Dictation
    var body:some View {
        VStack(alignment:.leading,spacing:12) {
            HStack {
                Text("Your transcript").font(.headline)
                Spacer()
                Button {store.favourite(item.id)} label:{Image(systemName:item.favourite ? "star.fill":"star")}.accessibilityLabel(item.favourite ? "Remove favourite":"Favourite")
            }
            if item.text.isEmpty {Text(item.note.isEmpty ? "No text yet.":item.note).foregroundStyle(.secondary)}
            else {TextEditor(text:Binding(get:{store.journal.entries.first{$0.id==item.id}?.text ?? item.text},set:{store.edit(item.id,text:$0)})).frame(minHeight:118).disabled(store.activeID==item.id).accessibilityLabel("Transcript")}
            HStack {
                Button {store.copy(item.text)} label:{Label("Copy",systemImage:"doc.on.doc")}.disabled(item.text.isEmpty)
                ShareLink(item:item.text){Label("Share",systemImage:"square.and.arrow.up")}.disabled(item.text.isEmpty)
                Spacer()
                Button{store.read(item)}label:{Image(systemName:"speaker.wave.2")}.accessibilityLabel("Read aloud / Stop").disabled(item.text.isEmpty || store.busy)
            }.buttonStyle(.bordered)
            if let url=store.audioURL(item) {
                HStack {
                    Button {store.togglePlayback(item)} label:{Label("Play / Stop",systemImage:"play.circle")}.disabled(store.busy)
                    ShareLink(item:url){Label("WAV",systemImage:"square.and.arrow.up")}.disabled(store.activeID==item.id)
                    Spacer()
                }.buttonStyle(.bordered)
                Button {store.retry(item.id,prepareOfflineModel:true)} label:{Label("Reprocess saved audio",systemImage:"arrow.clockwise")}.disabled(store.busy)
                Text("Reprocessing uses your selected speech engine. Apple's offline language assets may be prepared on iOS 26 or later. Your recorded audio stays on this device.").font(.caption).foregroundStyle(.secondary)
            }
            if let engine=item.recognitionEngine {Text(engine).font(.caption).foregroundStyle(.secondary).accessibilityIdentifier("recognition-engine")}
            if !item.raw.isEmpty {DisclosureGroup("Raw recognition"){Text(item.raw).font(.callout).textSelection(.enabled)}}
        }.padding(18).background(.thinMaterial,in:RoundedRectangle(cornerRadius:20))
    }
}
struct HistoryView:View {
    @ObservedObject var store:MurmurStore
    @State private var query=""
    @State private var starred=false

    var filtered:[Dictation]{
        store.journal.entries.filter{ item in
            guard !starred || item.favourite else { return false }
            if query.isEmpty { return true }
            return item.text.localizedCaseInsensitiveContains(query)
                || item.raw.localizedCaseInsensitiveContains(query)
                || item.note.localizedCaseInsensitiveContains(query)
        }
    }

    var body:some View {
        List {
            Section {Toggle("Favourites only",isOn:$starred)}
            if filtered.isEmpty {
                ContentUnavailableView("Nothing here yet",systemImage:"waveform",description:Text("Record a dictation to begin."))
            }
            ForEach(filtered){ item in
                HistoryRow(store:store,item:item)
            }
        }.navigationTitle("History").searchable(text:$query)
    }
}
private struct HistoryRow:View {
    @ObservedObject var store:MurmurStore
    let item:Dictation

    private var metadata:String {
        let dateText:String = item.created.formatted(date:.abbreviated,time:.shortened)
        let durationText:String = String(Int(item.duration)) + "s"
        return [dateText,item.locale,durationText].joined(separator:" · ")
    }

    var body:some View {
        NavigationLink {
            DetailView(store:store,id:item.id)
        } label:{
            VStack(alignment:.leading,spacing:6) {
                Text(item.title).lineLimit(2).font(.headline)
                Text(metadata).font(.caption).foregroundStyle(.secondary)
                if item.status != .complete {
                    Text(item.note).font(.caption).foregroundStyle(clay)
                }
            }
        }
        .swipeActions(edge:.trailing,allowsFullSwipe:false) {
            Button(role:.destructive) {
                store.delete(item.id)
            } label:{
                Label("Delete",systemImage:"trash")
            }
            .disabled(store.activeID==item.id)
            Button {
                store.favourite(item.id)
            } label:{
                Label("Favourite",systemImage:"star")
            }
            .tint(leaf)
        }
    }
}
struct DetailView:View {
    @ObservedObject var store:MurmurStore
    let id:UUID
    var body:some View{
        ScrollView {
            if let item=store.journal.entries.first(where:{$0.id==id}){
                VStack(alignment:.leading,spacing:14){
                    Text(item.created.formatted(date:.long,time:.shortened)).font(.subheadline).foregroundStyle(.secondary)
                    TranscriptCard(store:store,item:item)
                }.padding()
            } else {ContentUnavailableView("Recording removed",systemImage:"trash")}
        }.navigationTitle("Dictation").navigationBarTitleDisplayMode(.inline)
    }
}
struct VocabularyView:View {
    @ObservedObject var store:MurmurStore
    @State private var spoken=""
    @State private var replacement=""
    @State private var snippet=false
    var body:some View{
        Form {
            Section("Add your words or phrases"){
                TextField("Spoken word or phrase",text:$spoken)
                TextField("Replacement text",text:$replacement,axis:.vertical)
                Toggle("Spoken snippet",isOn:$snippet)
                Button("Save entry"){store.add(Vocabulary(spoken:spoken,replacement:replacement,snippet:snippet));spoken="";replacement=""}
                    .disabled(spoken.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || replacement.isEmpty || store.busy || !store.storageReady)
            }
            Section("Personal vocabulary"){
                ForEach(store.journal.vocabulary){item in
                    VStack(alignment:.leading){Text(item.spoken).font(.headline);Text(item.replacement).foregroundStyle(.secondary);if item.snippet {Text("Snippet").font(.caption)}}
                }.onDelete(perform:store.removeVocabulary)
            }
            Text("Words guide Apple's on-device recogniser when supported. Replacements and snippets are applied locally after transcription.").font(.footnote).foregroundStyle(.secondary)
        }.navigationTitle("Dictionary")
    }
}
struct SettingsView:View{
    @ObservedObject var store:MurmurStore
    private func setting<T>(_ key:WritableKeyPath<Preferences,T>)->Binding<T>{
        Binding(get:{store.journal.preferences[keyPath:key]},set:{value in var p=store.journal.preferences;p[keyPath:key]=value;store.setPreferences(p)})
    }
    var body:some View{
        Form {
            Section("Speech"){
                Picker("Language",selection:setting(\.locale)){
                    ForEach(store.locales,id:\.identifier){locale in Text(locale.localizedString(forIdentifier:locale.identifier) ?? locale.identifier).tag(locale.identifier)}
                    if !store.locales.contains(where:{$0.identifier==store.journal.preferences.locale}){Text(store.journal.preferences.locale).tag(store.journal.preferences.locale)}
                }
                Toggle("Use local TinyASR for English",isOn:Binding(get:{store.tinyASREnabled},set:{value in var p=store.journal.preferences;p.englishTinyASR=value;store.setPreferences(p)})).accessibilityIdentifier("tinyasr-english-toggle").disabled(!TinyASRLocalSpeech.available)
                Text("Optional bundled English speech engine. It processes recordings entirely on this device without Apple's speech permission or a server. Turn off to return to Apple's on-device recognition. Other languages continue to use the Apple engine. No network transcription.").font(.footnote).foregroundStyle(.secondary)
            }.disabled(store.busy)
            Section("Writing"){
                Picker("Style",selection:setting(\.style)){ForEach(WritingStyle.allCases){Text($0.rawValue.capitalized).tag($0)}}
                Toggle("Remove filler words",isOn:setting(\.removeFillers))
                Toggle("Spoken English punctuation",isOn:setting(\.spokenPunctuation))
            }.disabled(store.busy)
            Section("Privacy and help"){
                Text("Audio and editable transcripts stay in this app. Copy, share or delete individual recordings in History. Exported copies are under your control. Murmur intentionally stops recording when you leave the app.")
                Text("Android's floating shortcut, downloadable Parakeet models, optional cloud writing and WebDAV sync are not included in this iPhone build.")
                NavigationLink("Local speech licences and attribution"){TinyASRLicencesView()}
                Link("Privacy policy",destination:URL(string:"https://github.com/cryptobredda/murmur/blob/release/ios-native-and-review/store/apple/privacy-policy.md")!)
                Link("Support",destination:URL(string:"https://github.com/cryptobredda/murmur/issues")!)
            }
            Section{Text("Murmur · Zyralabs · 1.0.0").foregroundStyle(.secondary)}
        }.navigationTitle("Settings")
    }
}

struct TinyASRLicencesView: View {
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:12) {
                Text("TinyASR English").font(.headline)
                Text("TinyASR runtime and TelegramMessenger/TinyASR model: Apache License 2.0. The model uses YODAS v3 (CC BY 3.0; per-source attribution in dataset card). Silero VAD: MIT. Bundled licence texts are available offline below.")
                Link("Runtime source",destination:URL(string:"https://github.com/dkaraush/tinyasr/tree/caecfc07cc1ebc5cc13337642ae7641c56455a6d")!)
                Link("Model and training attribution",destination:URL(string:"https://huggingface.co/TelegramMessenger/TinyASR/tree/e536ec4abc61625b162a37275b9bdb6b23c1cc5d")!)
                Link("YODAS v3 dataset attribution",destination:URL(string:"https://huggingface.co/datasets/espnet/yodas3")!)
                ForEach(["TinyASR-runtime-LICENSE","TinyASR-model-LICENSE","Silero-VAD-LICENSE"],id:\.self){name in
                    if let file=Bundle.main.url(forResource:name,withExtension:"txt"), let license=try? String(contentsOf:file,encoding:.utf8) {Text(name).font(.headline);Text(license).font(.caption).textSelection(.enabled)}
                }
            }.padding()
        }.navigationTitle("Local speech licences")
    }
}
