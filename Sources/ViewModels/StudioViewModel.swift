import AppKit
import Foundation

@MainActor
final class StudioViewModel: ObservableObject {
    @Published var preferences: StudioPreferences {
        didSet {
            guard !isLoadingPreferences else { return }
            savePreferences()
            if errorMessage != nil {
                errorMessage = nil
            }
        }
    }
    @Published private(set) var models: [LocalModel] = []
    @Published private(set) var detectedModels: [DetectedModel] = []
    @Published private(set) var isRunning = false
    @Published private(set) var statusMessage = "Ready for a local generation."
    @Published private(set) var progress: Double?
    @Published private(set) var outputURL: URL?
    @Published private(set) var errorMessage: String?
    @Published private(set) var registryError: String?

    let paths: StudioPaths
    private let fileManager: FileManager
    private let runner = MFluxRunner()
    private var isLoadingPreferences = true

    init(paths: StudioPaths = StudioPaths(), fileManager: FileManager = .default) {
        self.paths = paths
        self.fileManager = fileManager
        self.preferences = StudioPreferences(outputFolder: paths.defaultOutputURL.path)
        loadRegistryAndPreferences()
        isLoadingPreferences = false
        runner.onOutput = { [weak self] output in
            self?.readProgress(from: output)
        }
    }

    var selectedModel: LocalModel? {
        models.first(where: { $0.id == preferences.selectedModelID }) ?? models.first
    }

    var selectedBackend: BackendCapabilities? {
        guard let model = selectedModel else { return nil }
        return BackendCapabilities(identifier: model.backend)
    }

    var selectedFeatures: ModelFeatureFlags {
        selectedModel?.effectiveFeatures(for: selectedBackend) ?? .unsupported
    }

    var selectedAvailability: ModelAvailability? {
        selectedModel?.availability(paths: paths, fileManager: fileManager)
    }

    var isReadyToGenerate: Bool {
        guard !isRunning,
              selectedAvailability?.isAvailable == true,
              selectedBackend != nil,
              errorMessage == nil else { return false }
        return true
    }

    func selectModel(_ id: String) {
        let previousBackend = selectedModel?.backend
        let nextModel = models.first(where: { $0.id == id })
        preferences.selectedModelID = id
        if previousBackend != nextModel?.backend,
           let backend = nextModel.flatMap({ BackendCapabilities(identifier: $0.backend) }) {
            preferences.steps = backend.defaultSteps
        }
        errorMessage = nil
    }

    func refreshRegistry() {
        loadRegistry()
        scanInstalledModels()
    }

    func openRegistry() {
        if !fileManager.fileExists(atPath: paths.registryURL.path) {
            loadRegistryAndPreferences()
        }
        NSWorkspace.shared.open(paths.registryURL)
    }

    func revealRegistry() {
        NSWorkspace.shared.activateFileViewerSelecting([paths.registryURL])
    }

    func openOutputFolder() {
        NSWorkspace.shared.open(URL(fileURLWithPath: preferences.outputFolder, isDirectory: true))
    }

    func revealOutput() {
        guard let outputURL else { return }
        NSWorkspace.shared.activateFileViewerSelecting([outputURL])
    }

    func openOutput() {
        guard let outputURL else { return }
        NSWorkspace.shared.open(outputURL)
    }

    func setOutputFolder(_ url: URL) {
        preferences.outputFolder = url.path
        errorMessage = nil
    }

    func setReferenceImage(_ url: URL) {
        preferences.referenceImagePath = url.path
        errorMessage = nil
    }

    func clearReferenceImage() {
        preferences.referenceImagePath = ""
    }

    func cancel() {
        guard isRunning else { return }
        statusMessage = "Stopping the local process…"
        runner.cancel()
    }

    func generate() {
        guard !isRunning else { return }
        errorMessage = nil
        progress = nil
        statusMessage = "Checking local model and runtime…"

        let model = selectedModel
        do {
            try GenerationValidator.validate(
                model: model,
                prompt: preferences.prompt,
                width: preferences.width,
                height: preferences.height,
                steps: preferences.steps,
                seed: preferences.seed,
                lowMemoryMode: preferences.lowMemoryMode,
                referenceImagePath: preferences.referenceImagePath,
                outputFolder: preferences.outputFolder,
                paths: paths,
                fileManager: fileManager
            )
        } catch {
            errorMessage = error.localizedDescription
            statusMessage = "Needs attention"
            return
        }
        guard let model, let backend = BackendCapabilities(identifier: model.backend) else {
            errorMessage = StudioError.unsupportedBackend(model?.backend ?? "missing").localizedDescription
            statusMessage = "Needs attention"
            return
        }

        let features = model.effectiveFeatures(for: backend)
        let outputFolder = URL(fileURLWithPath: preferences.outputFolder, isDirectory: true)
        let reservation: (image: URL, marker: URL)
        do {
            reservation = try OutputReservation.reserve(in: outputFolder, fileManager: fileManager)
        } catch {
            errorMessage = error.localizedDescription
            statusMessage = "Needs attention"
            return
        }

        let referencePath = preferences.referenceImagePath.isEmpty ? nil : preferences.referenceImagePath
        let arguments = MFluxCommandBuilder.arguments(
            for: model,
            features: features,
            prompt: preferences.prompt,
            negativePrompt: preferences.negativePrompt,
            width: preferences.width,
            height: preferences.height,
            steps: preferences.steps,
            seed: preferences.seed,
            lowMemoryMode: preferences.lowMemoryMode,
            referenceImagePath: referencePath,
            imageStrength: preferences.imageStrength,
            outputURL: reservation.image
        )
        var environment = ProcessInfo.processInfo.environment
        environment["HF_HOME"] = paths.huggingFaceHomeURL.path
        environment["HF_HUB_CACHE"] = paths.huggingFaceCacheURL.path
        environment["HF_HUB_OFFLINE"] = "1"
        environment["TRANSFORMERS_OFFLINE"] = "1"
        environment["HF_DATASETS_OFFLINE"] = "1"
        environment["HF_HUB_DISABLE_TELEMETRY"] = "1"
        environment["PYTHONUNBUFFERED"] = "1"

        isRunning = true
        statusMessage = "Starting MFLUX · \(backend.version)…"
        Task { [weak self] in
            guard let self else { return }
            defer {
                self.isRunning = false
                self.progress = nil
                try? self.fileManager.removeItem(at: reservation.marker)
            }
            do {
                let result = try await self.runner.run(
                    executableURL: self.paths.executableURL(for: backend),
                    arguments: arguments,
                    environment: environment
                )
                if result.wasCancelled {
                    try? self.fileManager.removeItem(at: reservation.image)
                    try? self.fileManager.removeItem(at: reservation.image.appendingPathExtension("json"))
                    self.statusMessage = "Generation cancelled."
                    return
                }
                guard result.exitCode == 0 else {
                    try? self.fileManager.removeItem(at: reservation.image)
                    try? self.fileManager.removeItem(at: reservation.image.appendingPathExtension("json"))
                    throw self.generationError(for: result)
                }
                guard self.fileManager.fileExists(atPath: reservation.image.path) else {
                    throw StudioError.outputMissing
                }

                let metadata = GenerationMetadata(
                    application: "Gombey Studio",
                    applicationVersion: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0",
                    generatedAt: Date(),
                    modelName: model.name,
                    modelLocation: model.location,
                    backend: model.backend,
                    backendVersion: backend.version,
                    loraPath: model.loraPath,
                    loraScale: model.loraScale,
                    prompt: self.preferences.prompt,
                    negativePrompt: features.negativePrompt
                        ? self.preferences.negativePrompt.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
                        : nil,
                    width: self.preferences.width,
                    height: self.preferences.height,
                    steps: self.preferences.steps,
                    seed: self.preferences.seed,
                    lowMemoryMode: self.preferences.lowMemoryMode,
                    referenceImagePath: referencePath,
                    imageStrength: referencePath == nil ? nil : self.preferences.imageStrength
                )
                let encoder = JSONEncoder()
                encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
                encoder.dateEncodingStrategy = .iso8601
                do {
                    try encoder.encode(metadata).write(
                        to: reservation.image.appendingPathExtension("json"),
                        options: .atomic
                    )
                } catch {
                    self.outputURL = reservation.image
                    throw StudioError.metadataWrite(reservation.image.appendingPathExtension("json").path)
                }
                self.outputURL = reservation.image
                self.statusMessage = "Saved to \(reservation.image.lastPathComponent)"
            } catch {
                self.errorMessage = error.localizedDescription
                self.statusMessage = "Generation stopped"
            }
        }
    }

    private func loadRegistryAndPreferences() {
        try? fileManager.createDirectory(at: paths.applicationSupportURL, withIntermediateDirectories: true)
        if let data = try? Data(contentsOf: paths.preferencesURL),
           let saved = try? JSONDecoder().decode(StudioPreferences.self, from: data) {
            preferences = saved
        }
        loadRegistry()
        scanInstalledModels()
    }

    private func loadRegistry() {
        do {
            try fileManager.createDirectory(at: paths.applicationSupportURL, withIntermediateDirectories: true)
            if !fileManager.fileExists(atPath: paths.registryURL.path) {
                guard let bundled = Bundle.main.url(forResource: "DefaultModelRegistry", withExtension: "json") else {
                    throw StudioError.generationFailed("The bundled default model registry is missing.")
                }
                try fileManager.copyItem(at: bundled, to: paths.registryURL)
            }
            let data = try Data(contentsOf: paths.registryURL)
            let document = try JSONDecoder().decode(ModelRegistryDocument.self, from: data)
            guard document.schemaVersion == 1 else {
                throw StudioError.generationFailed("Registry schema version \(document.schemaVersion) is not supported.")
            }
            models = document.models
            registryError = nil
            if !models.contains(where: { $0.id == preferences.selectedModelID }) {
                preferences.selectedModelID = models.first?.id ?? ""
            }
        } catch {
            models = []
            registryError = "Could not read the local model registry at \(paths.registryURL.path): \(error.localizedDescription)"
        }
    }

    private func scanInstalledModels() {
        guard fileManager.fileExists(atPath: paths.imageGenRootURL.path) else {
            detectedModels = []
            return
        }
        let registeredLocations = Set(models.map { $0.locationURL.standardizedFileURL.path })
        var results: [DetectedModel] = []
        let fileManager = self.fileManager
        let appendDetectedDirectory: (URL, String) -> Void = { location, name in
            let transformer = location.appendingPathComponent("transformer/0.safetensors")
            let textEncoder = location.appendingPathComponent("text_encoder/0.safetensors")
            let vae = location.appendingPathComponent("vae/0.safetensors")
            guard fileManager.fileExists(atPath: transformer.path),
                  fileManager.fileExists(atPath: textEncoder.path),
                  fileManager.fileExists(atPath: vae.path),
                  !results.contains(where: { $0.location == location.path }) else { return }
            results.append(DetectedModel(
                name: name,
                location: location.path,
                registered: registeredLocations.contains(location.standardizedFileURL.path)
            ))
        }

        if let localDirectories = try? fileManager.contentsOfDirectory(
            at: paths.localModelsURL,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) {
            for directory in localDirectories {
                appendDetectedDirectory(directory, directory.lastPathComponent)
            }
        }

        let hubURL = paths.huggingFaceCacheURL
        if let repositories = try? fileManager.contentsOfDirectory(
            at: hubURL,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) {
            for repository in repositories where repository.lastPathComponent.hasPrefix("models--") {
                let snapshotsURL = repository.appendingPathComponent("snapshots", isDirectory: true)
                guard let snapshots = try? fileManager.contentsOfDirectory(
                    at: snapshotsURL,
                    includingPropertiesForKeys: [.isDirectoryKey],
                    options: [.skipsHiddenFiles]
                ) else { continue }
                for snapshot in snapshots {
                    let repoName = repository.lastPathComponent
                        .replacingOccurrences(of: "models--", with: "")
                        .replacingOccurrences(of: "--", with: "/")
                    appendDetectedDirectory(snapshot, repoName)
                }
            }
        }
        detectedModels = results.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private func savePreferences() {
        do {
            try fileManager.createDirectory(at: paths.applicationSupportURL, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(preferences).write(to: paths.preferencesURL, options: .atomic)
        } catch {
            // Keep the generation flow available; settings remain in memory until this write succeeds.
        }
    }

    private func readProgress(from text: String) {
        let lower = text.lowercased()
        if let match = stepMatch(in: text) {
            let (current, total) = match
            progress = total > 0 ? Double(current) / Double(total) : nil
            statusMessage = "Generating · Step \(current) of \(total)"
        } else if lower.contains("load") || lower.contains("safetensor") || lower.contains("model") {
            statusMessage = "Loading the local model…"
        } else {
            statusMessage = "Running local MFLUX…"
        }
    }

    private func stepMatch(in text: String) -> (Int, Int)? {
        guard let regex = try? NSRegularExpression(pattern: #"(\d{1,2})\s*/\s*(\d{1,2})"#) else { return nil }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, range: range),
              let currentRange = Range(match.range(at: 1), in: text),
              let totalRange = Range(match.range(at: 2), in: text),
              let current = Int(text[currentRange]),
              let total = Int(text[totalRange]) else { return nil }
        return (current, total)
    }

    private func generationError(for result: MFluxProcessResult) -> StudioError {
        let lower = result.output.lowercased()
        let detail = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
        let shortDetail = String(detail.suffix(1200))
        if lower.contains("out of memory")
            || lower.contains("memoryerror")
            || lower.contains("failed to allocate")
            || lower.contains("allocation failed")
            || lower.contains("resource exhausted") {
            return .outOfMemory("MFLUX exited with code \(result.exitCode).")
        }
        return .generationFailed(
            shortDetail.isEmpty ? "MFLUX exited with code \(result.exitCode)." : shortDetail
        )
    }
}

private extension String {
    var nilIfEmpty: String? {
        isEmpty ? nil : self
    }
}
