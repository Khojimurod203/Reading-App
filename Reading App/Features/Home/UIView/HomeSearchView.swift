import SwiftUI

struct HomeSearchBar: View {
    @Binding var searchText: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(AppTheme.secondaryText)

            TextField(
                "",
                text: $searchText,
                prompt: Text("Search books, authors...")
                    .foregroundStyle(AppTheme.secondaryText)
            )
            .foregroundStyle(AppTheme.primaryText)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()

            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(AppTheme.secondaryText)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(AppTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .padding(.horizontal)
    }
}

struct HomeSearchResultsView: View {
    let books: [Book]
    let onSelectBook: (Book) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Search results")
                .font(.headline)
                .foregroundStyle(AppTheme.primaryText)
                .padding(.horizontal)

            if books.isEmpty {
                ContentUnavailableView.search
            } else {
                VStack(spacing: 8) {
                    ForEach(books) { book in
                        Button {
                            onSelectBook(book)
                        } label: {
                            HomeSearchResultRow(
                                title: book.title,
                                author: book.author,
                                pages: book.totalPages,
                                formatName: book.format.displayName
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal)
            }
        }
    }
}

private struct HomeSearchResultRow: View {
    let title: String
    let author: String
    let pages: Int
    let formatName: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "book.closed.fill")
                .foregroundStyle(Color(red: 0.13, green: 0.52, blue: 0.36))
                .frame(width: 40, height: 40)
                .background(
                    Color(red: 0.13, green: 0.52, blue: 0.36).opacity(0.12),
                    in: RoundedRectangle(cornerRadius: 10)
                )

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AppTheme.primaryText)

                Text(author)
                    .font(.caption)
                    .foregroundStyle(AppTheme.secondaryText)

                Text("\(formatName) · \(pages) pages")
                    .font(.caption2)
                    .foregroundStyle(AppTheme.secondaryText)
            }

            Spacer()
        }
        .padding(12)
        .background(AppTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

#Preview {
    @Previewable @State var searchText = ""

    VStack {
        HomeSearchBar(searchText: $searchText)
        HomeSearchResultsView(books: [], onSelectBook: { _ in })
    }
}
