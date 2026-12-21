import SwiftUI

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
    }
}
