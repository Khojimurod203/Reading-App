import SwiftUI

struct ReaderFontSizeView: View {
    @AppStorage("reader.textSize") private var textSize = ReaderTextSize.medium

    var body: some View {
        SettingsPage(title: "Font Size") {
            Section("Preview") {
                Text("Reading should feel effortless. Choose a size that is comfortable for longer sessions.")
                    .font(.system(.body).weight(.regular))
                    .scaleEffect(textSize.scale, anchor: .leading)
                    .padding(.vertical, 12)
            }

            Section("Text Size") {
                ForEach(ReaderTextSize.allCases) { size in
                    Button {
                        textSize = size
                    } label: {
                        HStack {
                            Text(size.title)
                            Spacer()
                            Text("Aa")
                                .font(.system(size: 17 * size.scale, weight: .semibold))
                            if textSize == size {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(Color.accentColor)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

#Preview {
    NavigationStack {
        ReaderFontSizeView()
    }
}
