import Darwin
import Foundation

struct MFluxProcessResult {
    var exitCode: Int32
    var output: String
    var wasCancelled: Bool
}

@MainActor
final class MFluxRunner {
    private var process: Process?
    private var pipe: Pipe?
    private var continuation: CheckedContinuation<MFluxProcessResult, Error>?
    private var accumulatedOutput = ""
    private var cancellationRequested = false

    var onOutput: ((String) -> Void)?

    func run(executableURL: URL, arguments: [String], environment: [String: String]) async throws -> MFluxProcessResult {
        guard process == nil else {
            throw StudioError.generationFailed("A generation is already running.")
        }

        let child = Process()
        let outputPipe = Pipe()
        child.executableURL = executableURL
        child.arguments = arguments
        child.environment = environment
        child.standardOutput = outputPipe
        child.standardError = outputPipe

        accumulatedOutput = ""
        cancellationRequested = false
        process = child
        pipe = outputPipe

        outputPipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty else {
                handle.readabilityHandler = nil
                return
            }
            let text = String(decoding: data, as: UTF8.self)
            Task { @MainActor [weak self] in
                self?.receive(text)
            }
        }

        return try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
            child.terminationHandler = { [weak self] terminatedProcess in
                Task { @MainActor [weak self] in
                    self?.finish(terminatedProcess)
                }
            }
            do {
                try child.run()
            } catch {
                outputPipe.fileHandleForReading.readabilityHandler = nil
                self.process = nil
                self.pipe = nil
                self.continuation = nil
                continuation.resume(throwing: StudioError.processLaunch(error.localizedDescription))
            }
        }
    }

    func cancel() {
        guard let child = process, child.isRunning else { return }
        cancellationRequested = true
        let processIdentifier = child.processIdentifier
        child.interrupt()
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(3))
            guard let self,
                  let current = self.process,
                  current.processIdentifier == processIdentifier,
                  current.isRunning else { return }
            current.terminate()
        }
    }

    private func receive(_ text: String) {
        accumulatedOutput.append(text)
        if accumulatedOutput.count > 80_000 {
            accumulatedOutput = String(accumulatedOutput.suffix(80_000))
        }
        onOutput?(text)
    }

    private func finish(_ child: Process) {
        guard process?.processIdentifier == child.processIdentifier else { return }
        pipe?.fileHandleForReading.readabilityHandler = nil
        if let tail = try? pipe?.fileHandleForReading.readToEnd(), !tail.isEmpty {
            let text = String(decoding: tail, as: UTF8.self)
            accumulatedOutput.append(text)
            onOutput?(text)
        }
        try? pipe?.fileHandleForReading.close()
        let result = MFluxProcessResult(
            exitCode: child.terminationStatus,
            output: accumulatedOutput,
            wasCancelled: cancellationRequested
        )
        process = nil
        pipe = nil
        cancellationRequested = false
        let continuation = self.continuation
        self.continuation = nil
        continuation?.resume(returning: result)
    }
}

enum MFluxCommandBuilder {
    static func arguments(
        for model: LocalModel,
        features: ModelFeatureFlags,
        prompt: String,
        negativePrompt: String,
        width: Int,
        height: Int,
        steps: Int,
        seed: Int,
        lowMemoryMode: Bool,
        referenceImagePath: String?,
        imageStrength: Double,
        outputURL: URL
    ) -> [String] {
        var arguments = [
            "--model", model.locationURL.path,
            "--base-model", model.baseModel,
            "--prompt", prompt,
            "--width", String(width),
            "--height", String(height),
            "--steps", String(steps),
            "--output", outputURL.path,
            "--no-exif"
        ]
        if let loraPath = model.loraPath?.trimmingCharacters(in: .whitespacesAndNewlines),
           !loraPath.isEmpty {
            arguments += ["--lora", NSString(string: loraPath).expandingTildeInPath, String(model.loraScale ?? 1.0)]
        }
        if features.seed {
            arguments += ["--seed", String(seed)]
        }
        if lowMemoryMode && features.lowMemoryMode {
            arguments.append("--low-ram")
        }
        if features.negativePrompt, !negativePrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            arguments += ["--negative-prompt", negativePrompt]
        }
        if let referenceImagePath, features.imageToImage {
            arguments += ["--image", referenceImagePath, String(imageStrength)]
        }
        return arguments
    }
}

enum GenerationValidator {
    static func validate(
        model: LocalModel?,
        prompt: String,
        width: Int,
        height: Int,
        steps: Int,
        seed: Int,
        lowMemoryMode: Bool,
        referenceImagePath: String,
        outputFolder: String,
        paths: StudioPaths,
        fileManager: FileManager = .default
    ) throws {
        guard fileManager.fileExists(atPath: paths.imageGenRootURL.path) else {
            throw StudioError.missingDataRoot
        }
        guard let model else {
            throw StudioError.missingModel("No model is selected in the local registry.")
        }
        guard let backend = BackendCapabilities(identifier: model.backend) else {
            throw StudioError.unsupportedBackend(model.backend)
        }
        guard model.availability(paths: paths, fileManager: fileManager).isAvailable else {
            throw StudioError.missingModel(model.location)
        }
        let executableURL = paths.executableURL(for: backend)
        guard fileManager.isExecutableFile(atPath: executableURL.path),
              fileManager.isExecutableFile(atPath: paths.pythonURL.path) else {
            throw StudioError.missingRuntime(executableURL.path)
        }
        guard !prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw StudioError.emptyPrompt
        }
        guard (256...1536).contains(width),
              (256...1536).contains(height),
              width.isMultiple(of: 16),
              height.isMultiple(of: 16) else {
            throw StudioError.invalidDimensions
        }
        guard (1...50).contains(steps) else {
            throw StudioError.invalidSteps
        }
        guard (0...999_999_999).contains(seed) else {
            throw StudioError.invalidSeed
        }
        if !referenceImagePath.isEmpty {
            guard model.effectiveFeatures(for: BackendCapabilities(identifier: model.backend)).imageToImage else {
                throw StudioError.referenceImageUnsupported
            }
            guard fileManager.fileExists(atPath: referenceImagePath) else {
                throw StudioError.missingReferenceImage
            }
        }
        guard fileManager.fileExists(atPath: outputFolder),
              fileManager.isWritableFile(atPath: outputFolder) else {
            throw StudioError.outputFolderUnavailable(outputFolder)
        }
        _ = lowMemoryMode
    }
}

enum OutputReservation {
    static func reserve(in folder: URL, fileManager: FileManager = .default) throws -> (image: URL, marker: URL) {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"

        for _ in 0..<20 {
            let name = "gombey-studio-\(formatter.string(from: Date()))-\(UUID().uuidString.prefix(8)).png"
            let imageURL = folder.appendingPathComponent(name)
            let markerURL = folder.appendingPathComponent(".\(name).reserve")
            if fileManager.fileExists(atPath: imageURL.path) { continue }
            let descriptor = open(markerURL.path, O_CREAT | O_EXCL | O_WRONLY, S_IRUSR | S_IWUSR)
            if descriptor >= 0 {
                close(descriptor)
                if !fileManager.fileExists(atPath: imageURL.path) {
                    return (imageURL, markerURL)
                }
                try? fileManager.removeItem(at: markerURL)
            }
        }
        throw StudioError.generationFailed("Could not reserve a unique output filename.")
    }
}
