import SwiftUI

struct CopyToIPhoneButton: View {
    let server: Server

    @Environment(AppModel.self) private var model
    @State private var result: Bool?

    var body: some View {
        Button {
            model.servers.copyToIPhone(server: server) { result = $0 }
        } label: {
            HStack(spacing: 4) {
                Label("copyToIPhone", systemImage: "doc.on.doc")
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 0)
                if model.servers.isCopyingToIPhone {
                    ProgressView()
                }
            }
        }
        .disabled(server.key.isEmpty || model.servers.isCopyingToIPhone)
        .alert(
            result == true ? "copyToIPhoneSent" : "syncFromIPhoneFailed",
            isPresented: Binding(
                get: { result != nil },
                set: { if !$0 { result = nil } }
            )
        ) {
            Button("confirm", role: .cancel) {}
        }
    }
}
