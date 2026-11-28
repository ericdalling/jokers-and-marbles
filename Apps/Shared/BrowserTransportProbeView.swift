import SwiftUI
import CoreImage.CIFilterBuiltins

struct BrowserTransportProbeView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var address = ""
    @State private var credential: UUID?
    @State private var status = ""
    private let port = 8765

    private var ipv4: Bool {
        let parts = address.split(separator: ".", omittingEmptySubsequences: false)
        return parts.count == 4 && parts.allSatisfy {
            guard let octet = UInt8($0) else { return false }
            return String(octet) == $0
        } && address != "0.0.0.0"
    }

    var body: some View {
        VStack(spacing: 16) {
            Text("Browser transport test").font(.headline)
            Text("Use a trusted test network. The connection uses plain HTTP.")
            TextField("Host IPv4 address", text: $address)
                .disabled(credential != nil)
            if let credential {
                let link = "http://\(address):\(port)/#probe=\(credential.uuidString)"
                if let image = qr(link) {
                    Image(decorative: image, scale: 1)
                        .interpolation(.none)
                        .resizable()
                        .frame(width: 180, height: 180)
                        .padding(12)
                        .background(.white)
                }
                Text("The code works once and expires after five minutes.")
                Button("Stop test") { self.credential = nil; status = "" }
            } else {
                Button("Start test") { credential = UUID() }.disabled(!ipv4)
            }
            Text(status)
            Button("Done") { dismiss() }
        }
        .padding(30)
        .task(id: credential) {
            guard let credential else { return }
            guard let bundle = Bundle.main.resourceURL?.appendingPathComponent("BrowserController") else {
                status = "Browser bundle missing"
                return
            }
            status = "Starting transport test"
            do {
                try await BrowserTransportProbe.run(address: address, port: port, credential: credential, bundle: bundle) {
                    await MainActor.run { status = "Scan the code on your phone" }
                }
            } catch {
                if !Task.isCancelled { status = "Unable to start the test. Check the host address and network." }
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { credential = nil }
        }
    }

    private func qr(_ value: String) -> CGImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(value.utf8)
        guard let image = filter.outputImage else { return nil }
        return CIContext().createCGImage(image, from: image.extent)
    }
}
