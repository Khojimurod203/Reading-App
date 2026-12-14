import SwiftUI

struct ContinueReadingCard: View {
    @Environment(HomeViewModel.self) private var viewModel
    @Environment(AuthenticationGate.self) private var authenticationGate
    @EnvironmentObject private var authViewModel: AuthViewModel

    @ViewBuilder
    var body: some View {
        if let current = viewModel.currentlyReading {
            Button {
                authenticationGate.perform(
                    .read(current.book),
                    isAuthenticated: authViewModel.isSignedIn
                )
            } label: {
                cardContent(
                    book: current.book,
                    currentPage: current.progress.currentPage,
                    totalPages: current.book.totalPages,
                    progress: current.progress.percentage(totalPages: current.book.totalPages)
                )
            }
            .buttonStyle(.plain)
        }
    }

    private func cardContent(
        book: Book,
        currentPage: Int,
        totalPages: Int,
        progress: Double
    ) -> some View {
        let percentage = Int(progress * 100)

        return VStack(alignment: .leading, spacing: 16) {
            Text("CONTINUE READING")
                .font(.caption2.bold())
                .foregroundStyle(HomePalette.green)
                .kerning(1.4)

            HStack(spacing: 16) {
                AsyncImage(url: book.coverURL) { image in
                    image.resizable().scaledToFill()
                } placeholder: {
                    Color(red: 0.16, green: 0.22, blue: 0.32)
                        .overlay {
                            Image(systemName: "book.closed")
                                .foregroundStyle(.white.opacity(0.8))
                        }
                }
                .frame(width: 76, height: 110)
                .clipShape(RoundedRectangle(cornerRadius: 8))

                VStack(alignment: .leading, spacing: 7) {
                    Text(book.title)
                        .font(.title3.bold())
                        .foregroundStyle(AppTheme.primaryText)
                        .lineLimit(2)

                    Text(progressDescription(book: book, currentPage: currentPage, totalPages: totalPages))
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    GeometryReader { geometry in
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(Color.secondary.opacity(0.18))
                            Capsule()
                                .fill(HomePalette.green)
                                .frame(width: geometry.size.width * progress)
                        }
                    }
                    .frame(height: 6)

                    Text(progressSummary(
                        book: book,
                        currentPage: currentPage,
                        totalPages: totalPages,
                        percentage: percentage
                    ))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }

            Label("Resume reading", systemImage: "play.fill")
                .font(.headline)
                // Inverted theme colors: dark button in light mode, light button in dark mode.
                .foregroundStyle(AppTheme.surface)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(AppTheme.primaryText, in: Capsule())
        }
        .padding(20)
        .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 22))
        .padding(.horizontal)
    }

    private func progressDescription(book: Book, currentPage: Int, totalPages: Int) -> String {
        if book.format == .epub {
            return "EPUB · Reading position saved"
        }
        return "PDF · Page \(currentPage) of \(totalPages)"
    }

    private func progressSummary(
        book: Book,
        currentPage: Int,
        totalPages: Int,
        percentage: Int
    ) -> String {
        guard book.format == .pdf, totalPages > 0 else {
            return "\(percentage)% complete"
        }

        let pagesRemaining = max(totalPages - currentPage, 0)
        let pageLabel = pagesRemaining == 1 ? "page" : "pages"
        return "\(percentage)% complete · \(pagesRemaining) \(pageLabel) left"
    }
}

#Preview {
    ContinueReadingCard()
        .environment(HomeViewModel())
        .environment(AuthenticationGate())
        .environmentObject(AuthViewModel())
}
