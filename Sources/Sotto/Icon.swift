import AppKit
import SwiftUI

/// A Solar icon (Bold Duotone, the one style used everywhere), tinted by the
/// current foreground style like an SF Symbol. Files live in
/// Resources/Icons/bold-duotone; add more with scripts/import-icons.sh.
struct Icon: View {
    let name: String
    var size: CGFloat = 18

    init(_ name: String, size: CGFloat = 18) {
        self.name = name
        self.size = size
    }

    var body: some View {
        Group {
            if let image = IconCache.image(name) {
                Image(nsImage: image)
                    .resizable()
                    .renderingMode(.template) // duotone survives: it lives in the alpha
                    .interpolation(.high)
            } else {
                Color.clear
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

private enum IconCache {
    private static var cache: [String: NSImage] = [:]

    static func image(_ name: String) -> NSImage? {
        if let hit = cache[name] { return hit }
        guard let url = Bundle.main.url(forResource: name, withExtension: "svg",
                                        subdirectory: "Icons/bold-duotone"),
              let image = NSImage(contentsOf: url) else {
            assertionFailure("Missing icon \(name)")
            return nil
        }
        image.isTemplate = true
        cache[name] = image
        return image
    }
}
