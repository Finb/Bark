@testable import Bark
import Testing
import UIKit

@MainActor
struct MessageContextMenuTest {
    @Test("Text-only messages do not offer image copying")
    func textOnlyMenu() throws {
        let message = Message()
        message.body = "Text to share"
        let view = MessageItemView()
        view.message = MessageItemModel(message: message)
        view.shareAction = { _, _ in }

        let menu = try #require(view.makeContextMenu())
        let actions = menu.children.compactMap { $0 as? UIAction }
        #expect(actions.map(\.identifier.rawValue) == ["copyMessageText", "shareMessage"])
        #expect(actions.allSatisfy { !$0.attributes.contains(.disabled) })
    }

    @Test("Image actions stay disabled until the selected image is available")
    func pendingImageMenu() throws {
        let message = Message()
        message.body = "Image caption"
        let model = MessageItemModel(message: message)
        let view = MessageItemView()
        view.message = model
        view.shareAction = { _, _ in }
        // Simulate a pending download without issuing a network request in the test.
        model.image = "https://example.invalid/image.png"

        let pending = try #require(view.makeContextMenu())
        let pendingActions = pending.children.compactMap { $0 as? UIAction }
        #expect(pendingActions.first { $0.identifier.rawValue == "copyMessageText" }?.attributes.contains(.disabled) == false)
        #expect(pendingActions.first { $0.identifier.rawValue == "copyMessageImage" }?.attributes.contains(.disabled) == true)
        #expect(pendingActions.first { $0.identifier.rawValue == "shareMessage" }?.attributes.contains(.disabled) == true)

        view.imageView.image = UIImage(systemName: "photo")
        let loaded = try #require(view.makeContextMenu())
        #expect(loaded.children.compactMap { $0 as? UIAction }.allSatisfy { !$0.attributes.contains(.disabled) })
    }

    @Test("Reusing a message view clears its previous attachment")
    func reusedViewClearsImage() throws {
        let view = MessageItemView()
        view.imageView.image = UIImage(systemName: "photo")
        let nextMessage = Message()
        nextMessage.body = "A different message"
        view.message = MessageItemModel(message: nextMessage)

        #expect(view.imageView.image == nil)
        #expect(view.imageView.isHidden)
        let menu = try #require(view.makeContextMenu())
        #expect(!menu.children.compactMap { $0 as? UIAction }.contains { $0.identifier.rawValue == "copyMessageImage" })
    }
}
