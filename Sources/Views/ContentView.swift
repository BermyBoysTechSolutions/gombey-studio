import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @StateObject private var viewModel = StudioViewModel()

    var body: some View {
        HStack(spacing: 0) {
            controlPanel
                .frame(width: 390)
            Rectangle()
                .fill(BrandStyle.border)
                .frame(width: 1)
            canvasPanel
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(BrandStyle.background)
        .foregroundStyle(BrandStyle.text)
        .preferredColorScheme(.dark)
        .frame(minWidth: 1080, minHeight: 700)
    }

    private var controlPanel: some View {
        VStack(spacing: 0) {
            brandHeader
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    modelSection
                    promptSection
                    referenceSection
                    settingsSection
                    if let errorMessage = viewModel.errorMessage {
                        errorCard(errorMessage)
                    } else if let registryError = viewModel.registryError {
                        errorCard(registryError)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 22)
            }
            .scrollIndicators(.hidden)
            bottomControls
        }
        .background(BrandStyle.elevated)
    }

    private var brandHeader: some View {
        HStack(spacing: 12) {
            Image("GombeyProductIcon")
                .resizable()
                .scaledToFill()
                .frame(width: 36, height: 36)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(BrandStyle.accent.opacity(0.22), lineWidth: 1)
                )
            VStack(alignment: .leading, spacing: 1) {
                Text("Gombey Studio")
                    .font(BrandStyle.display(19).weight(.semibold))
                Text("PRIVATE IMAGE WORKSPACE")
                    .font(BrandStyle.body(8).weight(.semibold))
                    .tracking(1.2)
                    .foregroundStyle(BrandStyle.secondary)
            }
            Spacer(minLength: 8)
            HStack(spacing: 6) {
                Circle()
                    .fill(viewModel.paths.isDataRootAvailable ? BrandStyle.accent : BrandStyle.danger)
                    .frame(width: 6, height: 6)
                Text(viewModel.paths.isDataRootAvailable ? "LOCAL" : "DATA FOLDER MISSING")
                    .font(BrandStyle.body(9).weight(.semibold))
                    .tracking(0.7)
                    .foregroundStyle(BrandStyle.secondary)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(BrandStyle.card, in: Capsule())
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 17)
        .overlay(alignment: .bottom) {
            Rectangle().fill(BrandStyle.border).frame(height: 1)
        }
    }

    private var modelSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeading("MODEL", trailing: "EDITABLE REGISTRY")
            if viewModel.models.isEmpty {
                Text("No model is registered. Open the local registry to add a compatible model.")
                    .font(BrandStyle.body(12))
                    .foregroundStyle(BrandStyle.secondary)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(BrandStyle.card, in: RoundedRectangle(cornerRadius: 10))
            } else {
                Picker("Model", selection: Binding(
                    get: { viewModel.selectedModel?.id ?? "" },
                    set: { viewModel.selectModel($0) }
                )) {
                    ForEach(viewModel.models) { model in
                        Text(model.name).tag(model.id)
                    }
                }
                .pickerStyle(.menu)
                .font(BrandStyle.body(13).weight(.medium))
                .disabled(viewModel.isRunning)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(BrandStyle.card, in: RoundedRectangle(cornerRadius: 10))

                if let model = viewModel.selectedModel {
                    HStack(spacing: 8) {
                        availabilityPill(viewModel.selectedAvailability)
                        Text(model.quantization)
                            .font(BrandStyle.body(10).weight(.medium))
                            .foregroundStyle(BrandStyle.accent)
                        Text(viewModel.selectedBackend?.displayName ?? model.backend)
                            .font(BrandStyle.body(10))
                            .foregroundStyle(BrandStyle.secondary)
                            .lineLimit(1)
                    }
                    Text(model.location)
                        .font(.system(size: 9, weight: .regular, design: .monospaced))
                        .foregroundStyle(BrandStyle.muted)
                        .textSelection(.enabled)
                        .lineLimit(2)
                        .truncationMode(.middle)
                    featureSummary
                }
            }
            HStack(spacing: 8) {
                Button("Edit registry") { viewModel.openRegistry() }
                    .buttonStyle(QuietButtonStyle())
                Button {
                    viewModel.refreshRegistry()
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(QuietIconButtonStyle())
                .help("Reload the local model registry after editing")
                Spacer()
                Text("\(viewModel.detectedModels.count) detected")
                    .font(BrandStyle.body(10))
                    .foregroundStyle(BrandStyle.muted)
            }
            if let unregistered = viewModel.detectedModels.first(where: { !$0.registered }) {
                Text("Unregistered weights found: \(unregistered.name). Review compatibility before adding them.")
                    .font(BrandStyle.body(10))
                    .foregroundStyle(BrandStyle.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var featureSummary: some View {
        let features = viewModel.selectedFeatures
        return HStack(spacing: 6) {
            featureTag("Seed", supported: features.seed)
            featureTag("Size", supported: features.dimensions)
            featureTag("Image-to-image", supported: features.imageToImage)
            featureTag("Negative prompt", supported: features.negativePrompt)
        }
    }

    private var promptSection: some View {
        VStack(alignment: .leading, spacing: 9) {
            sectionHeading("PROMPT")
            ZStack(alignment: .topLeading) {
                if viewModel.preferences.prompt.isEmpty {
                    Text("Describe the image you want to create…")
                        .font(BrandStyle.body(13))
                        .foregroundStyle(BrandStyle.muted)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 12)
                        .allowsHitTesting(false)
                }
                TextEditor(text: $viewModel.preferences.prompt)
                    .font(BrandStyle.body(13))
                    .foregroundStyle(BrandStyle.text)
                    .scrollContentBackground(.hidden)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 5)
                    .frame(height: 112)
                    .disabled(viewModel.isRunning)
            }
            .background(BrandStyle.card, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .stroke(BrandStyle.border, lineWidth: 1)
            )

            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    Text("NEGATIVE PROMPT")
                        .font(BrandStyle.body(9).weight(.semibold))
                        .tracking(0.8)
                        .foregroundStyle(BrandStyle.secondary)
                    Spacer()
                    Text(viewModel.selectedFeatures.negativePrompt ? "SUPPORTED" : "UNAVAILABLE")
                        .font(BrandStyle.body(8).weight(.semibold))
                        .tracking(0.6)
                        .foregroundStyle(BrandStyle.muted)
                }
                TextEditor(text: $viewModel.preferences.negativePrompt)
                    .font(BrandStyle.body(12))
                    .foregroundStyle(BrandStyle.secondary)
                    .scrollContentBackground(.hidden)
                    .disabled(!viewModel.selectedFeatures.negativePrompt || viewModel.isRunning)
                    .frame(height: 43)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(BrandStyle.card.opacity(0.7), in: RoundedRectangle(cornerRadius: 9))
                    .overlay(alignment: .leading) {
                        if !viewModel.selectedFeatures.negativePrompt {
                            Text(viewModel.selectedBackend?.negativePromptUnavailableReason ?? "Negative prompts are not supported by this model.")
                                .font(BrandStyle.body(10))
                                .foregroundStyle(BrandStyle.muted)
                                .padding(.leading, 12)
                                .allowsHitTesting(false)
                        }
                    }
            }
        }
    }

    private var referenceSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeading("IMAGE-TO-IMAGE", trailing: viewModel.selectedFeatures.imageToImage ? "SUPPORTED" : "UNAVAILABLE")
            HStack(spacing: 11) {
                if let referenceImage = selectedReferenceImage {
                    Image(nsImage: referenceImage)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 54, height: 48)
                        .clipShape(RoundedRectangle(cornerRadius: 7))
                } else {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(BrandStyle.surface)
                        .frame(width: 54, height: 48)
                        .overlay {
                            Image(systemName: "photo")
                                .font(.system(size: 16))
                                .foregroundStyle(BrandStyle.muted)
                        }
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(referenceTitle)
                        .font(BrandStyle.body(11).weight(.medium))
                        .foregroundStyle(BrandStyle.text)
                        .lineLimit(1)
                    Text("Optional starting image")
                        .font(BrandStyle.body(10))
                        .foregroundStyle(BrandStyle.secondary)
                }
                Spacer(minLength: 4)
                Button(viewModel.preferences.referenceImagePath.isEmpty ? "Choose" : "Change") {
                    chooseReferenceImage()
                }
                .buttonStyle(QuietButtonStyle())
                .disabled(!viewModel.selectedFeatures.imageToImage || viewModel.isRunning)
            }
            if !viewModel.preferences.referenceImagePath.isEmpty {
                HStack(spacing: 10) {
                    Text("Strength")
                        .font(BrandStyle.body(10))
                        .foregroundStyle(BrandStyle.secondary)
                    Slider(value: $viewModel.preferences.imageStrength, in: 0...1, step: 0.05)
                        .tint(BrandStyle.accent)
                        .disabled(!viewModel.selectedFeatures.imageToImage || viewModel.isRunning)
                    Text("\(Int(viewModel.preferences.imageStrength * 100))%")
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(BrandStyle.text)
                        .frame(width: 36, alignment: .trailing)
                    Button {
                        viewModel.clearReferenceImage()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                    }
                    .buttonStyle(QuietIconButtonStyle())
                    .help("Remove reference image")
                    .disabled(viewModel.isRunning)
                }
                Text("Changes the starting image; it does not guarantee identity preservation.")
                    .font(BrandStyle.body(9))
                    .foregroundStyle(BrandStyle.muted)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text(viewModel.selectedFeatures.imageToImage
                     ? "Use a local image as the starting point for generation."
                     : "The selected backend does not support an input image.")
                    .font(BrandStyle.body(10))
                    .foregroundStyle(BrandStyle.muted)
            }
        }
    }

    private var settingsSection: some View {
        VStack(alignment: .leading, spacing: 11) {
            sectionHeading("GENERATION SETTINGS")
            HStack(spacing: 10) {
                numberField("WIDTH", value: $viewModel.preferences.width)
                numberField("HEIGHT", value: $viewModel.preferences.height)
            }
            HStack(spacing: 10) {
                numberField("STEPS", value: $viewModel.preferences.steps)
                numberField("SEED", value: $viewModel.preferences.seed)
            }
            Text("Dimensions: 256–1536 px, in multiples of 16 · Turbo default: \(viewModel.selectedBackend?.defaultSteps ?? 9) steps")
                .font(BrandStyle.body(9))
                .foregroundStyle(BrandStyle.muted)
                .fixedSize(horizontal: false, vertical: true)
            Toggle(isOn: $viewModel.preferences.lowMemoryMode) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Low-memory mode")
                        .font(BrandStyle.body(11).weight(.medium))
                        .foregroundStyle(BrandStyle.text)
                    Text("Uses MFLUX low-RAM mode for 16 GB unified memory.")
                        .font(BrandStyle.body(9))
                        .foregroundStyle(BrandStyle.secondary)
                }
            }
            .toggleStyle(.switch)
            .tint(BrandStyle.accent)
            .disabled(!viewModel.selectedFeatures.lowMemoryMode || viewModel.isRunning)
        }
    }

    private var bottomControls: some View {
        VStack(spacing: 12) {
            Rectangle().fill(BrandStyle.border).frame(height: 1)
            HStack(spacing: 10) {
                if viewModel.isRunning {
                    Button(action: viewModel.cancel) {
                        Label("Cancel", systemImage: "stop.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(CancelButtonStyle())
                } else {
                    Button(action: viewModel.generate) {
                        Label("Generate image", systemImage: "sparkles")
                            .font(BrandStyle.body(13).weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 2)
                    }
                    .buttonStyle(GenerateButtonStyle())
                    .disabled(!viewModel.isReadyToGenerate)
                    .opacity(viewModel.isReadyToGenerate ? 1 : 0.4)
                }
            }
            HStack(spacing: 7) {
                statusIndicator
                Text(viewModel.statusMessage)
                    .font(BrandStyle.body(9))
                    .foregroundStyle(BrandStyle.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 2)
                if let progress = viewModel.progress {
                    ProgressView(value: progress)
                        .progressViewStyle(.linear)
                        .tint(BrandStyle.accent)
                        .frame(width: 56)
                } else if viewModel.isRunning {
                    ProgressView()
                        .controlSize(.small)
                        .tint(BrandStyle.accent)
                }
            }
        }
        .padding(.horizontal, 22)
        .padding(.top, 12)
        .padding(.bottom, 15)
        .background(BrandStyle.elevated)
    }

    private var canvasPanel: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Canvas")
                        .font(BrandStyle.display(20).weight(.semibold))
                    Text(viewModel.outputURL?.lastPathComponent ?? "Your generated image will appear here")
                        .font(BrandStyle.body(10))
                        .foregroundStyle(BrandStyle.secondary)
                        .lineLimit(1)
                }
                Spacer()
                HStack(spacing: 7) {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 9))
                    Text("ON DEVICE")
                        .font(BrandStyle.body(9).weight(.semibold))
                        .tracking(0.7)
                }
                .foregroundStyle(BrandStyle.accent)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(BrandStyle.accent.opacity(0.09), in: Capsule())
            }
            .padding(.horizontal, 26)
            .padding(.vertical, 19)

            Rectangle().fill(BrandStyle.border).frame(height: 1)

            ZStack {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color(hex: "#0D0D10"))
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .stroke(BrandStyle.border, lineWidth: 1)
                    )
                if let image = generatedImage {
                    Image(nsImage: image)
                        .resizable()
                        .scaledToFit()
                        .padding(12)
                        .transition(.opacity)
                } else {
                    emptyCanvas
                }
            }
            .padding(.horizontal, 26)
            .padding(.vertical, 22)
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Rectangle().fill(BrandStyle.border).frame(height: 1)

            canvasFooter
        }
        .background(BrandStyle.background)
    }

    private var emptyCanvas: some View {
        VStack(spacing: 14) {
            Image("GombeyProductIcon")
                .resizable()
                .scaledToFill()
                .frame(width: 78, height: 78)
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .opacity(0.78)
            VStack(spacing: 5) {
                Text(viewModel.isRunning ? "Creating your image" : "Ready when you are")
                    .font(BrandStyle.display(17).weight(.medium))
                    .foregroundStyle(BrandStyle.text)
                Text(viewModel.isRunning
                     ? "The model runs locally on this Mac."
                     : "Add a prompt, set your parameters, and generate locally.")
                    .font(BrandStyle.body(11))
                    .foregroundStyle(BrandStyle.secondary)
            }
            if viewModel.isRunning {
                if let progress = viewModel.progress {
                    ProgressView(value: progress)
                        .progressViewStyle(.linear)
                        .tint(BrandStyle.accent)
                        .frame(width: 210)
                } else {
                    ProgressView()
                        .controlSize(.regular)
                        .tint(BrandStyle.accent)
                }
            }
        }
        .multilineTextAlignment(.center)
    }

    private var canvasFooter: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text("SAVE LOCATION")
                    .font(BrandStyle.body(8).weight(.semibold))
                    .tracking(0.8)
                    .foregroundStyle(BrandStyle.secondary)
                Text(viewModel.preferences.outputFolder)
                    .font(.system(size: 9, weight: .regular, design: .monospaced))
                    .foregroundStyle(BrandStyle.muted)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
            }
            Spacer()
            Button {
                chooseOutputFolder()
            } label: {
                Label("Change folder", systemImage: "folder")
            }
            .buttonStyle(QuietButtonStyle())
            .disabled(viewModel.isRunning)
            Button {
                viewModel.openOutputFolder()
            } label: {
                Image(systemName: "arrow.up.right.square")
            }
            .buttonStyle(QuietIconButtonStyle())
            .help("Open output folder")
            Button {
                viewModel.openRegistry()
            } label: {
                Image(systemName: "slider.horizontal.3")
            }
            .buttonStyle(QuietIconButtonStyle())
            .help("Edit the local model registry")
            if viewModel.outputURL != nil {
                Button {
                    viewModel.revealOutput()
                } label: {
                    Label("Reveal", systemImage: "finder")
                }
                .buttonStyle(QuietButtonStyle())
                Button {
                    viewModel.openOutput()
                } label: {
                    Image(systemName: "arrow.up.forward")
                }
                .buttonStyle(QuietIconButtonStyle())
                .help("Open generated image")
            }
        }
        .padding(.horizontal, 26)
        .padding(.vertical, 15)
    }

    private var generatedImage: NSImage? {
        guard let url = viewModel.outputURL else { return nil }
        return NSImage(contentsOf: url)
    }

    private var selectedReferenceImage: NSImage? {
        guard !viewModel.preferences.referenceImagePath.isEmpty else { return nil }
        return NSImage(contentsOfFile: viewModel.preferences.referenceImagePath)
    }

    private var referenceTitle: String {
        let path = viewModel.preferences.referenceImagePath
        guard !path.isEmpty else { return "No image selected" }
        return URL(fileURLWithPath: path).lastPathComponent
    }

    private var statusIndicator: some View {
        Circle()
            .fill(viewModel.errorMessage == nil
                  ? (viewModel.isRunning ? BrandStyle.accent : BrandStyle.secondary)
                  : BrandStyle.danger)
            .frame(width: 6, height: 6)
    }

    private func sectionHeading(_ title: String, trailing: String? = nil) -> some View {
        HStack {
            Text(title)
                .font(BrandStyle.body(9).weight(.semibold))
                .tracking(0.9)
                .foregroundStyle(BrandStyle.secondary)
            Spacer()
            if let trailing {
                Text(trailing)
                    .font(BrandStyle.body(8).weight(.semibold))
                    .tracking(0.6)
                    .foregroundStyle(BrandStyle.muted)
            }
        }
    }

    @ViewBuilder
    private func availabilityPill(_ availability: ModelAvailability?) -> some View {
        let available = availability?.isAvailable ?? false
        HStack(spacing: 5) {
            Circle()
                .fill(available ? BrandStyle.accent : BrandStyle.danger)
                .frame(width: 5, height: 5)
            Text(availability?.title ?? "Unavailable")
                .font(BrandStyle.body(9).weight(.medium))
        }
        .foregroundStyle(available ? BrandStyle.accent : BrandStyle.danger)
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background((available ? BrandStyle.accent : BrandStyle.danger).opacity(0.09), in: Capsule())
    }

    private func featureTag(_ name: String, supported: Bool) -> some View {
        HStack(spacing: 4) {
            Image(systemName: supported ? "checkmark.circle.fill" : "minus.circle")
                .font(.system(size: 8))
            Text(name)
                .font(BrandStyle.body(8))
        }
        .foregroundStyle(supported ? BrandStyle.accent : BrandStyle.muted)
        .padding(.horizontal, 6)
        .padding(.vertical, 5)
        .background(BrandStyle.card, in: Capsule())
    }

    private func numberField(_ title: String, value: Binding<Int>) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .font(BrandStyle.body(8).weight(.semibold))
                .tracking(0.6)
                .foregroundStyle(BrandStyle.secondary)
            TextField(title, value: value, format: .number)
                .textFieldStyle(.plain)
                .font(.system(size: 12, weight: .medium, design: .monospaced))
                .foregroundStyle(BrandStyle.text)
                .padding(.horizontal, 9)
                .padding(.vertical, 8)
                .background(BrandStyle.card, in: RoundedRectangle(cornerRadius: 8))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(BrandStyle.border, lineWidth: 1)
                )
                .disabled(viewModel.isRunning)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func errorCard(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 9) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(BrandStyle.danger)
                .font(.system(size: 12))
                .padding(.top, 1)
            Text(message)
                .font(BrandStyle.body(10))
                .foregroundStyle(BrandStyle.text)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(BrandStyle.danger.opacity(0.08), in: RoundedRectangle(cornerRadius: 9))
        .overlay(
            RoundedRectangle(cornerRadius: 9)
                .stroke(BrandStyle.danger.opacity(0.23), lineWidth: 1)
        )
    }

    private func chooseReferenceImage() {
        let panel = NSOpenPanel()
        panel.title = "Choose a reference image"
        panel.prompt = "Use Image"
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        if panel.runModal() == .OK, let url = panel.url {
            viewModel.setReferenceImage(url)
        }
    }

    private func chooseOutputFolder() {
        let panel = NSOpenPanel()
        panel.title = "Choose an output folder"
        panel.prompt = "Save Here"
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            viewModel.setOutputFolder(url)
        }
    }
}

private struct QuietButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(BrandStyle.body(10).weight(.medium))
            .foregroundStyle(configuration.isPressed ? BrandStyle.accentHover : BrandStyle.secondary)
            .padding(.horizontal, 9)
            .padding(.vertical, 7)
            .background(configuration.isPressed ? BrandStyle.cardHover : BrandStyle.card, in: RoundedRectangle(cornerRadius: 7))
            .overlay(
                RoundedRectangle(cornerRadius: 7)
                    .stroke(BrandStyle.border, lineWidth: 1)
            )
            .buttonStyle(.plain)
    }
}

private struct QuietIconButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(configuration.isPressed ? BrandStyle.accentHover : BrandStyle.secondary)
            .frame(width: 29, height: 29)
            .background(configuration.isPressed ? BrandStyle.cardHover : BrandStyle.card, in: RoundedRectangle(cornerRadius: 7))
            .overlay(
                RoundedRectangle(cornerRadius: 7)
                    .stroke(BrandStyle.border, lineWidth: 1)
            )
            .buttonStyle(.plain)
    }
}

private struct GenerateButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(BrandStyle.background)
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .background(configuration.isPressed ? BrandStyle.accentHover : BrandStyle.accent, in: RoundedRectangle(cornerRadius: 10))
            .buttonStyle(.plain)
    }
}

private struct CancelButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(BrandStyle.body(12).weight(.semibold))
            .foregroundStyle(BrandStyle.text)
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .background(configuration.isPressed ? BrandStyle.danger.opacity(0.26) : BrandStyle.danger.opacity(0.15), in: RoundedRectangle(cornerRadius: 10))
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(BrandStyle.danger.opacity(0.35), lineWidth: 1)
            )
            .buttonStyle(.plain)
    }
}
