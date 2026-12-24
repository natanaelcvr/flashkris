import SwiftUI
import UIKit

/// Centralized visual tokens aligned to the Flashkris base-4/base-8 layout grid and icon palette.
enum FlashkrisTheme {
    enum Spacing {
        static let xs: CGFloat = 4
        static let sm: CGFloat = 8
        static let md: CGFloat = 12
        static let lg: CGFloat = 16
        static let xl: CGFloat = 20
        static let xxl: CGFloat = 24
        static let xxxl: CGFloat = 32
    }

    enum Radius {
        static let small: CGFloat = 10
        static let medium: CGFloat = 12
        static let large: CGFloat = 16
    }

    enum Stroke {
        static let hairline: CGFloat = 1
        static let selected: CGFloat = 2
        static let miniRing: CGFloat = 4
        static let heroRing: CGFloat = 8
    }

    enum Colors {
        static let streak = Color.orange
        static let explain = Color.orange
        static let correct = Color.green
        static let wrong = Color.red

        // Supplementary violet palette for live TTS word highlighting (contrasts against neutral, blue, orange, green, and red surfaces).
        static let speechHighlightBorder = Color(uiColor: UIColor { traits in
            if traits.userInterfaceStyle == .dark {
                UIColor(red: 0.753, green: 0.518, blue: 0.988, alpha: 1.0)
            } else {
                UIColor(red: 0.427, green: 0.157, blue: 0.851, alpha: 1.0)
            }
        })

        static let speechHighlightFill = Color(uiColor: UIColor { traits in
            if traits.userInterfaceStyle == .dark {
                UIColor(red: 0.659, green: 0.333, blue: 0.969, alpha: 0.24)
            } else {
                UIColor(red: 0.486, green: 0.227, blue: 0.929, alpha: 0.15)
            }
        })

        static let speechHighlightText = Color(uiColor: UIColor { traits in
            if traits.userInterfaceStyle == .dark {
                UIColor(red: 0.961, green: 0.953, blue: 1.0, alpha: 1.0)
            } else {
                UIColor(red: 0.298, green: 0.114, blue: 0.584, alpha: 1.0)
            }
        })
    }
}
