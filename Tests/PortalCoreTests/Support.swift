import CryptoKit
import Foundation
import QuantumStore

struct FakeError: Error, Equatable { var message: String }

/// In-memory transport (pattern of QuantumKit's InstallTests): serves registered URLs, honours Range, records calls.
final class MemoryTransport: BlobTransport, @unchecked Sendable {
    struct Call: Equatable { var url: String; var offset: Int64 }
    private let lock = NSLock()
    private var resources: [String: Data] = [:]
    private var _calls: [Call] = []
    private var failing: Set<String> = []

    func register(_ url: String, _ data: Data) { lock.lock(); resources[url] = data; lock.unlock() }
    func setFailing(_ url: String, _ on: Bool) { lock.lock(); if on { failing.insert(url) } else { failing.remove(url) }; lock.unlock() }
    var calls: [Call] { lock.lock(); defer { lock.unlock() }; return _calls }
    func resetCalls() { lock.lock(); _calls = []; lock.unlock() }

    private func record(_ key: String, _ offset: Int64) -> (Data?, Bool) {
        lock.lock(); defer { lock.unlock() }
        _calls.append(Call(url: key, offset: offset))
        return (resources[key], failing.contains(key))
    }

    func fetch(_ url: URL, from offset: Int64) async throws -> TransportResponse {
        let key = url.absoluteString
        let (data, fail) = record(key, offset)
        guard let data else { throw FakeError(message: "unknown URL \(key)") }
        if fail { throw FakeError(message: "network down") }
        let body = data.subdata(in: Int(offset)..<data.count)
        let stream = AsyncThrowingStream<Data, Error> { c in
            var i = 0
            while i < body.count { let e = min(i + 65_536, body.count); c.yield(body.subdata(in: i..<e)); i = e }
            c.finish()
        }
        return TransportResponse(startOffset: offset, totalLength: Int64(data.count), body: stream)
    }
}

let testRepo = "quantum-suite/Fake-Quantum-MLX"
let testRevision = String(repeating: "a", count: 40)

func fileURL(_ remote: String) -> String { "https://huggingface.co/\(testRepo)/resolve/\(testRevision)/\(remote)" }

func pattern(_ count: Int, seed: UInt8) -> Data {
    var d = Data(count: count)
    for i in 0..<count { d[i] = UInt8(truncatingIfNeeded: i &* 31 &+ Int(seed) &* 7 &+ (i >> 8)) }
    return d
}

struct FakeFile {
    var remote: String
    var logical: String
    var component: String?
    var data: Data
}

struct FakeVariant {
    var variant: Variant
    var files: [FakeFile]
    var acceptance: Acceptance = .none
}

/// A catalogue entry whose manifests and blobs are served by `transport`. `common/` files are identical across variants.
func buildEntry(modelId: String, variants: [FakeVariant], into transport: MemoryTransport) throws -> CatalogueEntry {
    var refs: [String: CatalogueVariant] = [:]
    for spec in variants {
        var components: [String: ComponentManifest] = [:]
        var aux: [String: AuxiliaryFile] = [:]
        var total: Int64 = 0
        for f in spec.files {
            let digest = CanonicalJSON.sha256Hex(f.data)
            transport.register(fileURL(f.remote), f.data)
            total += Int64(f.data.count)
            if let c = f.component {
                var comp = components[c] ?? ComponentManifest(precision: spec.variant == .native ? .fp16 : .q8, files: [])
                comp.files.append(FileEntry(path: f.logical, remote: f.remote, bytes: Int64(f.data.count), sha256: digest))
                components[c] = comp
            } else {
                aux[f.logical] = AuxiliaryFile(remote: f.remote, bytes: Int64(f.data.count), sha256: digest)
            }
        }
        let manifest = ModelManifest(
            modelId: modelId, displayName: "Fake \(modelId)", variant: spec.variant, release: 1, origin: .published,
            engine: Engine(family: "fake", formatVersion: 1, predicateVersion: 1),
            quantization: spec.variant == .native ? nil : Quantization(recipe: "r", bits: 6, groupSize: 64, componentPrecision: [:]),
            provenance: Provenance(sources: [ProvenanceSource(repo: "org/upstream", revision: testRevision)], createdAt: "2026-12-01T00:00:00Z"),
            license: License(id: "fake-license", name: "Fake Research License", acceptance: spec.acceptance,
                             restrictions: ["No commercial use"], label: "Research only", contentFilter: .none),
            source: SourcePin(repo: testRepo, revision: testRevision), requires: Requires(storeClient: 1),
            components: components, files: aux, totalBytes: total)
        try manifest.validate()
        let bytes = try manifest.canonicalData
        let path = "\(modelId)/\(spec.variant.rawValue)/quantum-model.json"
        transport.register(fileURL(path), bytes)
        refs[spec.variant.rawValue] = CatalogueVariant(
            manifest: ManifestReference(repo: testRepo, revision: testRevision, path: path,
                                        sha256: CanonicalJSON.sha256Hex(bytes), bytes: Int64(bytes.count)),
            totalBytes: total)
    }
    return CatalogueEntry(modelId: modelId, displayName: "Fake \(modelId)", origin: .published,
                          license: CatalogueLicense(id: "fake-license", name: "Fake Research License",
                                                    acceptance: variants[0].acceptance, restrictions: ["No commercial use"], label: "Research only"),
                          release: 1, variants: refs)
}

/// q6 and q4 share `common/` (same bytes) and own one exclusive weight file each.
func twoVariantModel(_ modelId: String, into transport: MemoryTransport, acceptance: Acceptance = .none,
                     exclusive: Int = 200_000, common: Int = 50_000) throws -> CatalogueEntry {
    func v(_ variant: Variant, _ seed: UInt8) -> FakeVariant {
        FakeVariant(variant: variant, files: [
            FakeFile(remote: "\(modelId)/common/tok.bin", logical: "tok.bin", component: nil, data: pattern(common, seed: 77)),
            FakeFile(remote: "\(modelId)/\(variant.rawValue)/w.bin", logical: "w.bin", component: "transformer",
                     data: pattern(exclusive, seed: seed)),
        ], acceptance: acceptance)
    }
    return try buildEntry(modelId: modelId, variants: [v(.q6, 1), v(.q4, 2)], into: transport)
}

func freshStore(_ name: String = #function) throws -> (ModelStore, StoreLayout) {
    let dir = FileManager.default.temporaryDirectory
        .appendingPathComponent("portal-tests-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let layout = StoreLayout(root: dir)
    return (ModelStore(layout: layout, bundleId: "com.test.portal"), layout)
}

let acceptAll: @Sendable (LicensePrompt) async -> Bool = { _ in true }

func files(under url: URL) -> [String] {
    guard let e = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.isRegularFileKey]) else { return [] }
    return e.compactMap { ($0 as? URL).flatMap { (try? $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true ? $0.lastPathComponent : nil } }
}
