import Foundation

struct StudioPaths {
    static let defaultImageGenRootURL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("GombeyStudio/Image-Gen", isDirectory: true)
    static let defaultGeneratedURL = defaultImageGenRootURL.appendingPathComponent("generated", isDirectory: true)

    let imageGenRootURL: URL
    let huggingFaceHomeURL: URL
    let huggingFaceCacheURL: URL
    let mfluxEnvironmentURL: URL
    let mfluxExecutableURL: URL
    let pythonURL: URL
    let defaultOutputURL: URL
    let localModelsURL: URL
    let applicationSupportURL: URL
    let registryURL: URL
    let preferencesURL: URL

    init(
        imageGenRootURL: URL = Self.defaultImageGenRootURL,
        applicationSupportURL: URL? = nil
    ) {
        self.imageGenRootURL = imageGenRootURL
        self.huggingFaceHomeURL = imageGenRootURL.appendingPathComponent("huggingface", isDirectory: true)
        self.huggingFaceCacheURL = imageGenRootURL.appendingPathComponent("huggingface/hub", isDirectory: true)
        self.mfluxEnvironmentURL = imageGenRootURL.appendingPathComponent("mflux-env", isDirectory: true)
        self.mfluxExecutableURL = imageGenRootURL.appendingPathComponent("mflux-env/bin/mflux-generate-z-image-turbo")
        self.pythonURL = imageGenRootURL.appendingPathComponent("mflux-env/bin/python")
        self.defaultOutputURL = imageGenRootURL.appendingPathComponent("generated", isDirectory: true)
        self.localModelsURL = imageGenRootURL.appendingPathComponent("models", isDirectory: true)

        let support = applicationSupportURL
            ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
                .appendingPathComponent("com.gombeytech.GombeyStudio", isDirectory: true)
        self.applicationSupportURL = support
        self.registryURL = support.appendingPathComponent("models.json")
        self.preferencesURL = support.appendingPathComponent("settings.json")
    }

    var isDataRootAvailable: Bool {
        FileManager.default.fileExists(atPath: imageGenRootURL.path)
    }

    func executableURL(for backend: BackendCapabilities) -> URL {
        mfluxEnvironmentURL.appendingPathComponent("bin", isDirectory: true)
            .appendingPathComponent(backend.executableName)
    }
}
