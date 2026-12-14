import SwiftUI

struct PageIndicator: View {
    let pageCount: Int
    let currentPage: Int

    private let activeColor = Color(red: 0.243, green: 0.608, blue: 0.557)
    private let inactiveColor = Color(.systemGray4)

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<pageCount, id: \.self) { index in
                if index == currentPage {
                    Capsule()
                        .fill(activeColor)
                        .frame(width: 24, height: 8)
                } else {
                    Circle()
                        .fill(inactiveColor)
                        .frame(width: 8, height: 8)
                }
            }
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: currentPage)
    }
}

#Preview {
    HStack(spacing: 20) {
        PageIndicator(pageCount: 3, currentPage: 0)
    }
    .padding()
}
