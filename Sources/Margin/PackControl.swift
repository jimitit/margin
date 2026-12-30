import Foundation

struct PackPlan {
  var selected = Set(VoiceLanguage.supported)
  var installed: Set<VoiceAsset>
  var current: VoiceAsset?
  var fraction = 0.0
  var message = ""

  init(_ store: ModelStore? = nil) {
    installed = Set(VoiceAsset.allCases.filter { store?.contains($0) == true })
  }
  var setupFiles: [VoiceAsset] {
    guard !selected.isEmpty else { return [] }
    return VoiceAsset.shared + VoiceLanguage.supported.filter(selected.contains).compactMap(\.asset)
  }
  var size: String {
    ByteCountFormatter.string(
      fromByteCount: setupFiles.reduce(0) { $0 + $1.bytes }, countStyle: .file)
  }
}

extension Controller {
  func startPackSetup() {
    packs = PackPlan(store)
    show(.packs)
    download(packs.setupFiles)
  }

  func finishPackSetup() {
    close()
    if !proof { finishStartup() }
  }

  func selectPack(_ language: VoiceLanguage, enabled: Bool) {
    if enabled { packs.selected.insert(language) } else { packs.selected.remove(language) }
    if packs.selected.isEmpty {
      stopDownloads()
      return
    }
    if let current = packs.current, !packs.setupFiles.contains(current) { stopDownloads() }
    if packTask == nil { download(packs.setupFiles) }
  }

  func manage(_ asset: VoiceAsset) {
    guard packTask == nil else { return }
    packs.message = ""
    if store.contains(asset) {
      do {
        try store.remove(asset)
        packs.installed.remove(asset)
      } catch { packs.message = "Couldn’t remove the language pack." }
      resize()
    } else {
      download(VoiceAsset.shared + [asset])
    }
  }

  func stopDownloads() {
    packTask?.cancel()
    packTask = nil
    packs.current = nil
    packs.message = ""
    if presented { resize() }
  }

  func download(_ files: [VoiceAsset]) {
    guard packTask == nil, voicePhase == .idle, !files.isEmpty else { return }
    packs.message = ""
    packTask = Task { @MainActor [weak self] in
      guard let self else { return }
      var completed = Set<VoiceAsset>()
      while !Task.isCancelled {
        // Re-read the selection after each file so toggling a later pack
        // doesn't restart a transfer that is already in progress.
        let requested = page == .packs ? packs.setupFiles : files
        guard let file = requested.first(where: { !completed.contains($0) }) else { break }
        packs.fraction = 0
        packs.current = file
        resize()
        do {
          try await store.install(file) { [weak self] value in
            Task { @MainActor in
              guard let self, self.packs.current == file, value > self.packs.fraction else {
                return
              }
              self.packs.fraction = value
            }
          }
          guard !Task.isCancelled else { return }
          completed.insert(file)
          packs.installed.insert(file)
        } catch {
          guard !Task.isCancelled else { return }
          stopDownloads()
          packs.installed.remove(file)
          let message = (error as? PackError ?? .download).rawValue
          if acceptingVoice { voiceMessage = message } else { packs.message = message }
          resize()
          return
        }
      }
      guard !Task.isCancelled else { return }
      stopDownloads()
      if page == .packs {
        finishPackSetup()
      } else if acceptingVoice {
        detectedPack = nil
        voiceMessage = "Voice files ready. Click or hold Space again."
        resize()
      }
    }
  }
}
