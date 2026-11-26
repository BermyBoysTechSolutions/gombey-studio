import Foundation
import XCTest
@testable import GombeyStudioCore

final class GombeyStudioTests: XCTestCase {
    func testMissingModelDataRootStopsBeforeRuntimeOrGeneration() {
        let missingRoot = URL(fileURLWithPath: "/tmp/GombeyStudio-Missing-\(UUID().uuidString)", isDirectory: true)
        let paths = StudioPaths(imageGenRootURL: missingRoot, applicationSupportURL: missingRoot.appendingPathComponent("support"))

        XCTAssertThrowsError(try GenerationValidator.validate(
            model: nil,
            prompt: "",
            width: 768,
            height: 768,
            steps: 9,
            seed: 42,
            lowMemoryMode: true,
            referenceImagePath: "",
            outputFolder: missingRoot.appendingPathComponent("generated").path,
            paths: paths
        )) { error in
            XCTAssertEqual((error as? StudioError)?.errorDescription, StudioError.missingDataRoot.errorDescription)
        }
    }

    func testZImageTurboCapabilitiesOverrideIncorrectRegistryClaims() {
        let model = LocalModel(
            id: "custom-z-image",
            name: "Custom Z Image",
            location: "/tmp/model",
            backend: "mflux-z-image-turbo",
            baseModel: "z-image-turbo",
            quantization: "4-bit",
            features: ModelFeatureFlags(
                negativePrompt: true,
                imageToImage: true,
                seed: true,
                lowMemoryMode: true,
                steps: true,
                dimensions: true
            )
        )

        let effective = model.effectiveFeatures(for: BackendCapabilities(identifier: model.backend))
        XCTAssertFalse(effective.negativePrompt)
        XCTAssertTrue(effective.imageToImage)
    }

    func testCommandArgumentsKeepPromptAndPathsAsSeparateValues() {
        let prompt = "a studio portrait; do not interpret as a shell command: $(touch /tmp/not-created)"
        let reference = "/tmp/reference image.png"
        let output = URL(fileURLWithPath: "/tmp/output image.png")
        let model = LocalModel(
            id: "z-image",
            name: "Z Image",
            location: "/tmp/model with spaces",
            backend: "mflux-z-image-turbo",
            baseModel: "z-image-turbo",
            quantization: "4-bit",
            features: ModelFeatureFlags(
                negativePrompt: false,
                imageToImage: true,
                seed: true,
                lowMemoryMode: true,
                steps: true,
                dimensions: true
            )
        )
        let arguments = MFluxCommandBuilder.arguments(
            for: model,
            features: model.effectiveFeatures(for: BackendCapabilities(identifier: model.backend)),
            prompt: prompt,
            negativePrompt: "ignored",
            width: 768,
            height: 768,
            steps: 9,
            seed: 42,
            lowMemoryMode: true,
            referenceImagePath: reference,
            imageStrength: 0.35,
            outputURL: output
        )

        let promptIndex = try! XCTUnwrap(arguments.firstIndex(of: "--prompt"))
        let imageIndex = try! XCTUnwrap(arguments.firstIndex(of: "--image"))
        let modelIndex = try! XCTUnwrap(arguments.firstIndex(of: "--model"))
        XCTAssertEqual(arguments[promptIndex + 1], prompt)
        XCTAssertEqual(arguments[imageIndex + 1], reference)
        XCTAssertEqual(arguments[modelIndex + 1], model.location)
        XCTAssertEqual(arguments[imageIndex + 2], "0.35")
        XCTAssertTrue(arguments.contains("--low-ram"))
        XCTAssertFalse(arguments.contains("--negative-prompt"))
    }

    func testQwenTurboUsesItsOwnMFluxCommandAndUncensoredLora() {
        let backend = try! XCTUnwrap(BackendCapabilities(identifier: "mflux-qwen-image-2.1"))
        let lora = "/tmp/qwen uncensored lora.safetensors"
        let reference = "/tmp/reference image.png"
        let model = LocalModel(
            id: "qwen-turbo",
            name: "Qwen-Image 2.1 Turbo · Q4 · Uncensored LoRA",
            location: "/tmp/qwen model",
            backend: backend.identifier,
            baseModel: "qwen-image-2.1-turbo",
            quantization: "MFLUX Q4",
            features: backend.features,
            loraPath: lora,
            loraScale: 0.85
        )

        let arguments = MFluxCommandBuilder.arguments(
            for: model,
            features: model.effectiveFeatures(for: backend),
            prompt: "a local generation",
            negativePrompt: "ignored",
            width: 768,
            height: 768,
            steps: 8,
            seed: 42,
            lowMemoryMode: true,
            referenceImagePath: reference,
            imageStrength: 0.4,
            outputURL: URL(fileURLWithPath: "/tmp/output.png")
        )

        XCTAssertEqual(backend.defaultSteps, 8)
        XCTAssertEqual(StudioPaths().executableURL(for: backend).lastPathComponent, "mflux-generate-qwen-2.1")
        let loraIndex = try! XCTUnwrap(arguments.firstIndex(of: "--lora"))
        let imageIndex = try! XCTUnwrap(arguments.firstIndex(of: "--image"))
        XCTAssertEqual(arguments[loraIndex + 1], lora)
        XCTAssertEqual(arguments[loraIndex + 2], "0.85")
        XCTAssertEqual(arguments[imageIndex + 1], reference)
        XCTAssertTrue(arguments.contains("--low-ram"))
        XCTAssertFalse(arguments.contains("--negative-prompt"))
    }

    func testOutputReservationUsesDifferentNamesAndNeverReusesAnExistingOutput() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }

        let first = try OutputReservation.reserve(in: folder)
        try Data("existing".utf8).write(to: first.image)
        let second = try OutputReservation.reserve(in: folder)

        XCTAssertNotEqual(first.image, second.image)
        XCTAssertTrue(FileManager.default.fileExists(atPath: first.image.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: first.marker.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: second.marker.path))
    }

    func testInvalidDimensionsAreRejectedBeforeLaunchingMFlux() throws {
        let fixture = try makeRuntimeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }

        XCTAssertThrowsError(try GenerationValidator.validate(
            model: fixture.model,
            prompt: "a quiet landscape",
            width: 770,
            height: 768,
            steps: 9,
            seed: 42,
            lowMemoryMode: true,
            referenceImagePath: "",
            outputFolder: fixture.output.path,
            paths: fixture.paths
        )) { error in
            XCTAssertEqual((error as? StudioError)?.errorDescription, StudioError.invalidDimensions.errorDescription)
        }
    }

    func testUnsupportedImageToImageIsRejectedBeforeStartingRuntime() throws {
        let fixture = try makeRuntimeFixture(imageToImage: false)
        defer { try? FileManager.default.removeItem(at: fixture.root) }

        XCTAssertThrowsError(try GenerationValidator.validate(
            model: fixture.model,
            prompt: "a quiet landscape",
            width: 768,
            height: 768,
            steps: 9,
            seed: 42,
            lowMemoryMode: true,
            referenceImagePath: "/tmp/reference.png",
            outputFolder: fixture.output.path,
            paths: fixture.paths
        )) { error in
            XCTAssertEqual((error as? StudioError)?.errorDescription, StudioError.referenceImageUnsupported.errorDescription)
        }
    }

    private func makeRuntimeFixture(imageToImage: Bool = true) throws -> (root: URL, paths: StudioPaths, model: LocalModel, output: URL) {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("GombeyStudio-Fixture-\(UUID().uuidString)", isDirectory: true)
        let output = root.appendingPathComponent("generated", isDirectory: true)
        let modelURL = root.appendingPathComponent("weights", isDirectory: true)
        let executable = root.appendingPathComponent("mflux-env/bin/mflux-generate-z-image-turbo")
        let python = root.appendingPathComponent("mflux-env/bin/python")
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: modelURL.appendingPathComponent("transformer"), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: modelURL.appendingPathComponent("text_encoder"), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: modelURL.appendingPathComponent("vae"), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: executable.deletingLastPathComponent(), withIntermediateDirectories: true)
        for path in [
            modelURL.appendingPathComponent("transformer/0.safetensors"),
            modelURL.appendingPathComponent("text_encoder/0.safetensors"),
            modelURL.appendingPathComponent("vae/0.safetensors"),
            executable,
            python
        ] {
            FileManager.default.createFile(atPath: path.path, contents: Data())
        }
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: executable.path)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: python.path)

        let paths = StudioPaths(imageGenRootURL: root, applicationSupportURL: root.appendingPathComponent("support"))
        let model = LocalModel(
            id: "fixture",
            name: "Fixture",
            location: modelURL.path,
            backend: "mflux-z-image-turbo",
            baseModel: "z-image-turbo",
            quantization: "4-bit",
            features: ModelFeatureFlags(
                negativePrompt: false,
                imageToImage: imageToImage,
                seed: true,
                lowMemoryMode: true,
                steps: true,
                dimensions: true
            )
        )
        return (root, paths, model, output)
    }
}
