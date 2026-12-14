import SwiftUI

struct RecentlyImportedView: View {
    @Environment(HomeViewModel.self) private var viewModel
    @Environment(AuthenticationGate.self) private var authenticationGate
    @EnvironmentObject private var authViewModel: AuthViewModel
    let onImport: () -> Void

    init(onImport: @escaping () -> Void = {}) {
        self.onImport = onImport
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Recently imported")
                    .font(.title3.bold())
                Spacer()
                if !viewModel.recentlyImportedBooks.isEmpty {
                    Button(action: onImport) {
                        Image(systemName: "plus")
                            .font(.headline)
                            .frame(width: 36, height: 36)
                            .background(Color(red: 0.91, green: 0.90, blue: 0.86), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Import file")
                }
            }
            .foregroundStyle(AppTheme.primaryText)
            .padding(.horizontal)

            if viewModel.recentlyImportedBooks.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "doc.badge.arrow.up")
                        .font(.title2)
                        .foregroundStyle(.red)
                        .frame(width: 52, height: 52)
                        .background(Color.red.opacity(0.10), in: RoundedRectangle(cornerRadius: 14))
                    Text("No imported documents yet")
                        .font(.headline)
                    Text("Add a PDF from Files, iCloud, or another app.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    Button("Import from Files", action: onImport)
                        .font(.subheadline.bold())
                        .foregroundStyle(AppTheme.primaryText)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 11)
                        .overlay(Capsule().stroke(.black, lineWidth: 1.5))
                }
                .frame(maxWidth: .infinity)
                .padding(24)
                .overlay {
                    RoundedRectangle(cornerRadius: 20)
                        .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [6]))
                        .foregroundStyle(Color.black.opacity(0.18))
                }
                .padding(.horizontal)
            } else {
                VStack(spacing: 0) {
                    ForEach(viewModel.recentlyImportedBooks) { book in
                        Button {
                            authenticationGate.perform(.read(book), isAuthenticated: authViewModel.isSignedIn)
                        } label: {
                            ImportedBookRow(
                                name: book.fileName ?? book.title,
                                pages: book.totalPages,
                                dateAdded: book.dateAdded,
                                format: book.format
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 20))
                .padding(.horizontal)
            }
        }
    }
}

private struct ImportedBookRow: View {
    let name: String
    let pages: Int
    let dateAdded: Date
    let format: Book.Format

    private var appearance: (icon: String, tint: Color, label: String) {
        switch format {
        case .book:
            ("book.closed.fill", .green, "BOOK")
        case .pdf:
            ("doc.fill", .red, "PDF")
        case .epub:
            ("books.vertical.fill", .purple, "EPUB")
        case .document:
            ("doc.text.fill", .blue, "DOC")
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 10)
                    .fill(appearance.tint.opacity(0.12))
                    .frame(width: 44, height: 44)

                VStack(spacing: 1) {
                    Image(systemName: appearance.icon)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(appearance.tint)

                    Text(appearance.label)
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(appearance.tint)
                }
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    .font(.subheadline)
                    .fontWeight(.medium)
                    .foregroundStyle(AppTheme.primaryText)
                    .lineLimit(1)

                HStack(spacing: 4) {
                    Text("\(pages) pages")
                    Text("·")
                    Text(dateAdded, style: .relative)
                }
                .font(.caption)
                .foregroundStyle(AppTheme.secondaryText)
            }

            Spacer()
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 14)
    }
}

#Preview {
    RecentlyImportedView()
        .environment(HomeViewModel())
        .environment(AuthenticationGate())
        .environmentObject(AuthViewModel())
}
