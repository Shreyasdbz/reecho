// Empty and no-results states for the main window library.

import ReechoCore
import SwiftUI

struct LibraryEmptyState<Actions: View>: View {
    let title: String
    let symbol: String
    var message: String? = nil
    @ViewBuilder var actions: Actions

    var body: some View {
        ContentUnavailableView {
            VStack(spacing: Spacing.lg) {
                Image(systemName: symbol)
                    .font(.system(size: 29, weight: .light))
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 64, height: 64)
                    .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 18))
                    .overlay {
                        RoundedRectangle(cornerRadius: 18).strokeBorder(Color.accentColor.opacity(0.16))
                    }
                    .accessibilityHidden(true)
                Text(title)
                    .font(.largeTitle.weight(.regular))
                    .foregroundStyle(.primary)
                    .accessibilityAddTraits(.isHeader)
            }
        } description: {
            if let message {
                Text(message).foregroundStyle(.secondary).frame(maxWidth: 300)
            }
        } actions: {
            actions
        }
    }
}

extension LibraryEmptyState where Actions == EmptyView {
    init(title: String, symbol: String, message: String? = nil) {
        self.init(title: title, symbol: symbol, message: message) { EmptyView() }
    }
}
