import SwiftUI
import AVFoundation
import Speech
import UIKit

@MainActor final class MurmurStore: ObservableObject {
    @Published private(set) var journal = Journal()
    @Published private(set) var phase = "Ready"
    @Published private(set) var activeID: UUID?
    @Published private(set) var elapsed: Double = 0
    @Published private(set) var level: Float = 0
    @Published private(set) var progressText = ""
    @Published var message: String?
    @Published private(set) var storageReady = false
    @Published private(set) var selectedID: UUID?
    private var directory: URL?
    private var recorder: AVAudioRecorder?
    private var player: AVAudioPlayer?
    private let reader = AVSpeechSynthesizer()
    private var timer: Timer?
    private var recognizer: SFSpeechRecognizer?
    private var recognition: SFSpeechRecognitionTask?
    private var timeout: DispatchWorkItem?
    private var generation = UUID()
    private var pendingSegments: [URL] = []
    private var results: [String] = []
    private var segmentIndex = 0
    private var selectedPreferences = Preferences()
    private var selectedVocabulary: [Vocabulary] = []
    private var temporary: URL?
    var busy: Bool { activeID != nil || phase == "Requesting permissions" }
    var recording: Bool { recorder != nil }
    var processing: Bool { activeID != nil && recorder == nil && phase == "Transcribing" }
    var locales: [Locale] {
        SFSpeechRecognizer.supportedLocales().sorted { $0.identifier < $1.identifier }
    }
    var selected: Dictation? { journal.entries.first { $0.id == selectedID } }
    init() {
        do {
            let root = try FileManager.default.url(for: .applicationSupportDirectory, in:.userDomainMask, appropriateFor:nil, create:true)
            var folder = root.appendingPathComponent("Murmur",isDirectory:true)
            try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
            var flags = URLResourceValues(); flags.isExcludedFromBackup = true
            try folder.setResourceValues(flags)
            directory = folder
            let manifest = folder.appendingPathComponent("journal.json")
            if FileManager.default.fileExists(atPath:manifest.path) {
                journal = try JSONDecoder().decode(Journal.self,from:Data(contentsOf:manifest))
                journal.recover()
            }
            storageReady = true
            try persist()
        } catch { storageReady = false; message = "Private journal could not be opened. Nothing has been overwritten. " + error.localizedDescription }
    }
    func audioURL(_ item: Dictation) -> URL? {
        guard let url = directory?.appendingPathComponent(item.audioName), FileManager.default.fileExists(atPath:url.path) else { return nil }
        return url
    }
    private func persist() throws {
        guard let directory else { throw CocoaError(.fileNoSuchFile) }
        let data = try JSONEncoder().encode(journal)
        try data.write(to:directory.appendingPathComponent("journal.json"), options:[.atomic,.completeFileProtectionUntilFirstUserAuthentication])
    }
    private func save() {
        do { try persist() } catch { storageReady = false; message = "Journal could not be saved. Existing audio is retained. " + error.localizedDescription }
    }
    private func change(_ id: UUID, _ update: (inout Dictation)->Void) {
        guard let index = journal.entries.firstIndex(where: { $0.id == id }) else { return }
        update(&journal.entries[index]); save()
    }
    func setPreferences(_ value: Preferences) {
        guard storageReady, !busy else { return }
        journal.preferences = value; save()
    }
    func add(_ entry: Vocabulary) {
        guard storageReady, !busy, !entry.spoken.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty, !entry.replacement.isEmpty else { return }
        journal.vocabulary.removeAll { $0.spoken.caseInsensitiveCompare(entry.spoken) == .orderedSame }
        journal.vocabulary.append(entry); save()
    }
    func removeVocabulary(at offsets: IndexSet) {
        guard storageReady, !busy else { return }
        journal.vocabulary.remove(atOffsets:offsets); save()
    }
    func edit(_ id:UUID,text:String) { guard storageReady, activeID != id else { return }; change(id){$0.text=text} }
    func favourite(_ id:UUID) { guard storageReady else { return }; change(id){$0.favourite.toggle()} }
    func delete(_ id:UUID) {
        guard storageReady, activeID != id, let item = journal.entries.first(where:{$0.id==id}) else { return }
        player?.stop()
        if let url=audioURL(item) { do { try FileManager.default.removeItem(at:url) } catch { message=error.localizedDescription; return } }
        journal.entries.removeAll{$0.id==id}; if selectedID==id { selectedID=nil }; save()
    }
    func select(_ id: UUID) { selectedID=id }
    func begin() {
        guard storageReady, !busy, directory != nil else { return }
        phase = "Requesting permissions"
        let token=UUID(); generation=token
        Task {
            let mic = await AVAudioApplication.requestRecordPermission()
            guard generation == token else { return }
            guard mic else { phase="Ready"; message="Microphone permission is required. Enable it in Settings."; return }
            let speech = await speechPermission()
            guard generation == token else { return }
            guard speech else { phase="Ready"; message="Speech recognition permission is required. Enable it in Settings."; return }
            guard let r = SFSpeechRecognizer(locale:Locale(identifier:journal.preferences.locale)), r.supportsOnDeviceRecognition, r.isAvailable else {
                phase="Ready"; message="On-device recognition is not available for this language or device. Choose another language in Settings. No network fallback is used."; return
            }
            guard let directory else { phase="Ready"; return }
            player?.stop(); reader.stopSpeaking(at:.immediate)
            var item = Dictation(locale:journal.preferences.locale)
            item.note="Recording"
            let url=directory.appendingPathComponent(item.audioName)
            journal.entries.insert(item,at:0)
            do { try persist() } catch { journal.entries.removeAll{$0.id==item.id}; storageReady=false; phase="Ready"; message=error.localizedDescription; return }
            do {
                let session=AVAudioSession.sharedInstance()
                try session.setCategory(.record,mode:.measurement)
                try session.setActive(true)
                let settings:[String:Any] = [
                    AVFormatIDKey:kAudioFormatLinearPCM,AVSampleRateKey:16000.0,AVNumberOfChannelsKey:1,
                    AVLinearPCMBitDepthKey:16,AVLinearPCMIsFloatKey:false,AVLinearPCMIsBigEndianKey:false
                ]
                let value=try AVAudioRecorder(url:url,settings:settings)
                value.isMeteringEnabled=true
                guard value.prepareToRecord(),value.record() else { throw CocoaError(.fileWriteUnknown) }
                recorder=value; activeID=item.id; selectedID=item.id; phase="Listening"; elapsed=0; level=0
                UIApplication.shared.isIdleTimerDisabled=true
                timer=Timer.scheduledTimer(withTimeInterval:0.12,repeats:true){[weak self] _ in
                    Task { @MainActor in
                        guard let self,let rec=self.recorder else { return }
                        self.elapsed=rec.currentTime; rec.updateMeters()
                        self.level=max(0,min(1,(rec.averagePower(forChannel:0)+55)/55))
                        if !rec.isRecording { self.finish(transcribe:false, reason:"Recording interrupted. Retry from History.") }
                        else if self.elapsed>=1800 { self.finish(transcribe:true,reason:"30-minute recording limit reached.") }
                    }
                }
            } catch {
                try? AVAudioSession.sharedInstance().setActive(false,options:.notifyOthersOnDeactivation)
                phase="Ready"; change(item.id){$0.status = .saved;$0.note="Could not start audio capture."}; message=error.localizedDescription
            }
        }
    }
    private func speechPermission() async -> Bool {
        if SFSpeechRecognizer.authorizationStatus() == .authorized { return true }
        return await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning:$0 == .authorized) }
        }
    }
    func finish(transcribe:Bool=true, reason:String="Saved audio") {
        guard let id=activeID,let rec=recorder else { return }
        elapsed=max(elapsed,rec.currentTime); rec.stop(); recorder=nil
        timer?.invalidate();timer=nil;level=0
        try? AVAudioSession.sharedInstance().setActive(false,options:.notifyOthersOnDeactivation)
        change(id){$0.duration=elapsed;$0.status = .saved;$0.note=reason}
        activeID=nil;phase="Ready";UIApplication.shared.isIdleTimerDisabled=false
        if transcribe { retry(id) }
    }
    func retry(_ id:UUID) {
        guard storageReady,!busy,let item=journal.entries.first(where:{$0.id==id}),let url=audioURL(item) else { return }
        phase="Requesting permissions"; let token=UUID();generation=token
        Task {
            let allowed=await speechPermission()
            guard generation==token else { return }
            guard allowed,let r=SFSpeechRecognizer(locale:Locale(identifier:item.locale)),r.supportsOnDeviceRecognition,r.isAvailable else {
                phase="Ready";message="On-device speech recognition is unavailable for this recording's language. Audio has not been uploaded.";return
            }
            do {
                player?.stop();reader.stopSpeaking(at:.immediate)
                let folder=FileManager.default.temporaryDirectory.appendingPathComponent("murmur-"+UUID().uuidString,isDirectory:true)
                try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
                temporary=folder
                pendingSegments=try segment(url: url,folder:folder)
                guard !pendingSegments.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
                recognizer=r;activeID=id;selectedID=id;phase="Transcribing";results=[];segmentIndex=0
                selectedPreferences=journal.preferences;selectedPreferences.locale=item.locale;selectedVocabulary=journal.vocabulary
                change(id){$0.status = .processing;$0.note="Processing"}
                UIApplication.shared.isIdleTimerDisabled=true
                nextSegment(id:id,token:token)
            } catch { cleanup();phase="Ready"; message="Unable to process the saved audio: "+error.localizedDescription }
        }
    }
    // Keep each recognition request below Apple's legacy one-minute speech-task budget.
    // The original WAV is never changed. Consecutive chunks can split a word at a boundary.
    private func segment(url:URL,folder:URL)throws->[URL] {
        let source=try AVAudioFile(forReading:url)
        let format=source.processingFormat
        let frames=max(1,Int64(format.sampleRate*45))
        var urls:[URL]=[]
        while source.framePosition<source.length {
            guard let buffer=AVAudioPCMBuffer(pcmFormat:format,frameCapacity:AVAudioFrameCount(min(frames,source.length-source.framePosition))) else { throw CocoaError(.fileReadCorruptFile) }
            try source.read(into:buffer)
            guard buffer.frameLength>0 else { break }
            let target=folder.appendingPathComponent(String(urls.count)+".caf")
            let output=try AVAudioFile(forWriting:target,settings:format.settings,commonFormat:format.commonFormat,interleaved:format.isInterleaved)
            try output.write(from:buffer);urls.append(target)
        }
        return urls
    }
    private func nextSegment(id:UUID,token:UUID) {
        guard generation==token,activeID==id else { return }
        if segmentIndex==pendingSegments.count {
            let raw=results.joined(separator:" ").trimmingCharacters(in:.whitespacesAndNewlines)
            guard !raw.isEmpty else { fail(id,"No speech was recognised. Try again from History.");return }
            let formatted=Cleaner.format(raw,preferences:selectedPreferences,vocabulary:selectedVocabulary)
            change(id){$0.raw=raw;$0.text=formatted;$0.status = .complete;$0.note=""}
            cleanup();phase="Ready";return
        }
        guard let r=recognizer,r.supportsOnDeviceRecognition,r.isAvailable else { fail(id,"On-device recognition stopped. Audio retained.");return }
        let index=segmentIndex
        let request=SFSpeechURLRecognitionRequest(url:pendingSegments[index])
        request.requiresOnDeviceRecognition=true;request.shouldReportPartialResults=false
        request.contextualStrings=Array(selectedVocabulary.map(\.spoken).prefix(100));request.taskHint = .dictation
        progressText="Part \(index+1) of \(pendingSegments.count)"
        let timeoutWork=DispatchWorkItem{[weak self] in
            Task { @MainActor in guard let self,self.generation==token,self.segmentIndex==index else{return};self.fail(id,"Recognition timed out. Audio retained for retry.") }
        }
        timeout=timeoutWork;DispatchQueue.main.asyncAfter(deadline:.now()+100,execute:timeoutWork)
        recognition=r.recognitionTask(with:request){[weak self] result,error in
            Task { @MainActor in
                guard let self,self.generation==token,self.activeID==id,self.segmentIndex==index else { return }
                if let result,result.isFinal {
                    self.timeout?.cancel();self.timeout=nil;self.recognition=nil
                    self.results.append(result.bestTranscription.formattedString)
                    self.segmentIndex+=1;self.nextSegment(id:id,token:token)
                } else if let error { self.fail(id,"Recognition failed. Audio retained. "+error.localizedDescription) }
            }
        }
    }
    private func fail(_ id:UUID,_ reason:String) {
        change(id){$0.status = .saved;$0.note=reason};cleanup();phase="Ready";message=reason
    }
    private func cleanup() {
        generation=UUID();timeout?.cancel();timeout=nil
        recognition?.cancel();recognition=nil;recognizer=nil
        if let temporary { try? FileManager.default.removeItem(at:temporary) }
        temporary=nil;pendingSegments=[];results=[];progressText="";activeID=nil
        UIApplication.shared.isIdleTimerDisabled=false
    }
    func interrupt() {
        if recording { finish(transcribe:false,reason:"Recording stopped when Murmur became inactive. Retry from History.") }
        else if let id=activeID { change(id){$0.status = .saved;$0.note="Processing interrupted; retry from History."};cleanup();phase="Ready" }
        else if phase=="Requesting permissions" { generation=UUID();phase="Ready" }
        player?.stop();reader.stopSpeaking(at:.immediate)
    }
    func cancel() {
        if recording { finish(transcribe:false,reason:"Cancelled. Audio saved.") }
        else if let id=activeID { change(id){$0.status = .saved;$0.note="Cancelled. Audio saved."};cleanup();phase="Ready" }
        else { generation=UUID();phase="Ready" }
    }
    func togglePlayback(_ item:Dictation) {
        guard !busy,let url=audioURL(item) else { return }
        if let player,player.isPlaying,player.url==url { player.stop();return }
        do {
            player?.stop();reader.stopSpeaking(at:.immediate)
            let session=AVAudioSession.sharedInstance();try session.setCategory(.playback);try session.setActive(true)
            player=try AVAudioPlayer(contentsOf:url);player?.play()
        } catch { message=error.localizedDescription }
    }
    func read(_ item:Dictation) {
        guard !busy,!item.text.isEmpty else {return}
        if reader.isSpeaking {reader.stopSpeaking(at:.immediate);return}
        player?.stop()
        let utterance=AVSpeechUtterance(string:item.text)
        utterance.voice=AVSpeechSynthesisVoice(language:item.locale)
        reader.speak(utterance)
    }
    func copy(_ text:String) {
        UIPasteboard.general.setItems([[UTTypeTextKey:text]],options:[.localOnly:true])
        message="Copied to clipboard. Paste into your chosen app."
    }
    private var UTTypeTextKey:String { "public.utf8-plain-text" }
}
