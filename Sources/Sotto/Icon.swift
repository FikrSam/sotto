import AppKit
import SwiftUI

/// A Mynaui solid icon, tinted by the current foreground style like an SF
/// Symbol. Files live in Resources/Icons/solid under Sotto's own names; add
/// or swap icons in scripts/import-icons.sh.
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
                    .renderingMode(.template)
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
                                        subdirectory: "Icons/solid"),
              let image = NSImage(contentsOf: url) else {
            assertionFailure("Missing icon \(name)")
            return nil
        }
        image.isTemplate = true
        cache[name] = image
        return image
    }
}
