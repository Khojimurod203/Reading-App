import SwiftUI

enum LibraryFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case reading = "Reading"
    case books = "Books"
    case pdfs = "PDFs"
    case finished = "Finished"

    var id: Self { self }
}

enum LibrarySort: String, CaseIterable, Identifiable {
    case recent = "Recent"
    case title = "Title"
    case progress = "Progress"

    var id: Self { self }
}

enum LibraryLayout {
    case grid
    case list
}

enum LibraryPalette {
    static let background = AppTheme.background
    static let ink = AppTheme.primaryText
    static let green = Color(red: 0.18, green: 0.42, blue: 0.31)
    static let muted = AppTheme.secondaryText
    static let chip = AppTheme.subtleFill
}

struct LibraryHeader: View {
    let onAdd: () -> Void

    var body: some View {
        HStack {
            Text("Library")
                .font(.largeTitle.bold())
                .foregroundStyle(LibraryPalette.ink)

            Spacer()

            Button(action: onAdd) {
                Image(systemName: "plus")
                    .font(.headline.bold())
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(LibraryPalette.green, in: Circle())
            }
            .accessibilityLabel("Add to library")
        }
    }
}

struct LibrarySearchBar: View {
    @Binding var searchText: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(LibraryPalette.muted)

            TextField(
                "",
                text: $searchText,
                prompt: Text("Search your library…")
                    .foregroundStyle(LibraryPalette.muted)
            )
            .foregroundStyle(LibraryPalette.ink)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()

            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(LibraryPalette.muted)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 50)
        .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 14))
    }
}

private struct LibraryReadingProgressBar: View {
    let progress: Double

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(LibraryPalette.chip)

                Capsule()
                    .fill(LibraryPalette.green)
                    .frame(width: max(6, geometry.size.width * min(max(progress, 0), 1)))
            }
        }
        .frame(height: 5)
        .accessibilityHidden(true)
    }
}

struct LibraryContinueStrip: View {
    let book: Book
    let progress: Double
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: 16) {
                LibraryCoverView(book: book, showsFormatBadge: false)
                    .frame(width: 44, height: 62)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                VStack(alignment: .leading, spacing: 5) {
                    Text("CONTINUE")
                        .font(.system(size: 12, weight: .semibold))
                        .tracking(2)
                        .foregroundStyle(AppTheme.accentText)

                    Text(book.title)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(LibraryPalette.ink)
                        .lineLimit(1)
                        .truncationMode(.tail)

                    LibraryReadingProgressBar(progress: progress)

                    Text("\(Int((progress * 100).rounded()))% · \(book.format.displayName)")
                        .font(.system(size: 14))
                        .foregroundStyle(LibraryPalette.muted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Image(systemName: "play.fill")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 56, height: 56)
                    .background(LibraryPalette.green, in: Circle())
            }
            .padding(16)
            .frame(maxWidth: .infinity)
            .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .shadow(color: .black.opacity(0.05), radius: 1, y: 1)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Continue reading \(book.title), \(Int((progress * 100).rounded())) percent complete")
    }
}

struct LibraryFilterBar: View {
    @Binding var selection: LibraryFilter
    let counts: [LibraryFilter: Int]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(LibraryFilter.allCases) { filter in
                    Button {
                        selection = filter
                    } label: {
                        HStack(spacing: 6) {
                            Text(filter.rawValue)
                            Text("\(counts[filter, default: 0])")
                                .font(.caption2.bold())
                                .foregroundStyle(
                                    selection == filter
                                        ? Color.white.opacity(0.7)
                                        : LibraryPalette.muted
                                )
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(selection == filter ? .white : LibraryPalette.ink)
                        .padding(.horizontal, 16)
                        .frame(height: 38)
                        .background(
                            selection == filter ? LibraryPalette.green : AppTheme.surface,
                            in: Capsule()
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selection == filter ? .isSelected : [])
                }
            }
            .padding(.horizontal, 20)
        }
    }
}

struct LibraryToolbar: View {
    let itemCount: Int
    @Binding var sort: LibrarySort
    @Binding var layout: LibraryLayout

    var body: some View {
        HStack {
            Text("\(itemCount) \(itemCount == 1 ? "item" : "items")")
                .font(.subheadline)
                .foregroundStyle(LibraryPalette.muted)

            Spacer()

            Menu {
                Picker("Sort by", selection: $sort) {
                    ForEach(LibrarySort.allCases) { option in
                        Text(option.rawValue).tag(option)
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Text(sort.rawValue)
                    Image(systemName: "chevron.down")
                        .font(.caption2.bold())
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(LibraryPalette.ink)
            }

            HStack(spacing: 2) {
                LibraryLayoutButton(
                    systemImage: "square.grid.2x2",
                    isSelected: layout == .grid,
                    label: "Grid view",
                    action: { layout = .grid }
                )
                LibraryLayoutButton(
                    systemImage: "list.bullet",
                    isSelected: layout == .list,
                    label: "List view",
                    action: { layout = .list }
                )
            }
            .padding(3)
            .background(LibraryPalette.chip, in: RoundedRectangle(cornerRadius: 12))
        }
    }
}

private struct LibraryLayoutButton: View {
    let systemImage: String
    let isSelected: Bool
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .foregroundStyle(isSelected ? LibraryPalette.ink : LibraryPalette.muted)
                .frame(width: 38, height: 32)
                .background(isSelected ? AppTheme.surface : Color.clear, in: RoundedRectangle(cornerRadius: 9))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

struct LibraryGridItem: View {
    let book: Book
    let progress: Double
    let onOpen: () -> Void
    let onDelete: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack(alignment: .topTrailing) {
                Button(action: onOpen) {
                    LibraryCoverView(book: book, showsFormatBadge: true)
                        .aspectRatio(2 / 3, contentMode: .fit)
                }
                .buttonStyle(.plain)

                Menu {
                    Button("Open", systemImage: "book") { onOpen() }
                    Button("Remove from library", systemImage: "trash", role: .destructive) {
                        onDelete()
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.caption.bold())
                        .foregroundStyle(.white)
                        .frame(width: 28, height: 28)
                        .background(.black.opacity(0.58), in: Circle())
                }
                .padding(5)
                .accessibilityLabel("More actions for \(book.title)")
            }

            Button(action: onOpen) {
                VStack(alignment: .leading, spacing: 5) {
                    ZStack(alignment: .topLeading) {
                        Text(" \n ")
                            .font(.caption.weight(.semibold))
                            .hidden()

                        Text(book.title)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(LibraryPalette.ink)
                            .lineLimit(2)
                            .truncationMode(.tail)
                            .multilineTextAlignment(.leading)
                    }

                    ProgressView(value: progress)
                        .tint(LibraryPalette.green)
                        .opacity(showsProgress ? 1 : 0)
                        .accessibilityHidden(!showsProgress)

                    Text(statusText)
                        .font(.caption2)
                        .foregroundStyle(progress >= 0.999 ? AppTheme.accentText : LibraryPalette.muted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)
        }
        .accessibilityElement(children: .contain)
    }

    private var statusText: String {
        if progress >= 0.999 { return "Finished" }
        if progress > 0 { return "\(Int(progress * 100))% read" }
        return "Not started"
    }

    private var showsProgress: Bool {
        progress > 0 && progress < 0.999
    }
}

struct LibraryListRow: View {
    let book: Book
    let progress: Double
    let onOpen: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(spacing: 16) {
            Button(action: onOpen) {
                LibraryCoverView(book: book, showsFormatBadge: false)
                    .frame(width: 44, height: 62)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            .buttonStyle(.plain)

            Button(action: onOpen) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(book.title)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(LibraryPalette.ink)
                        .lineLimit(1)
                        .truncationMode(.tail)

                    Text(metadata)
                        .font(.system(size: 13))
                        .foregroundStyle(LibraryPalette.muted)
                        .lineLimit(1)
                        .truncationMode(.tail)

                    LibraryReadingProgressBar(progress: progress)

                    Text(statusText)
                        .font(.system(size: 13))
                        .foregroundStyle(progress >= 0.999 ? LibraryPalette.green : LibraryPalette.muted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)

            Menu {
                Button("Open", systemImage: "book") { onOpen() }
                Button("Remove from library", systemImage: "trash", role: .destructive) {
                    onDelete()
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(LibraryPalette.muted)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("More actions for \(book.title)")
        }
        .padding(.leading, 16)
        .padding(.trailing, 8)
        .padding(.vertical, 14)
        .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .shadow(color: .black.opacity(0.05), radius: 1, y: 1)
    }

    private var metadata: String {
        if book.format == .pdf {
            return "\(book.author) · PDF · \(book.totalPages) pages"
        }
        return "\(book.author) · \(book.format.displayName)"
    }

    private var statusText: String {
        if progress >= 0.999 { return "Finished" }
        if progress > 0 { return "\(Int(progress * 100))% read" }
        return "Not started"
    }
}

struct LibraryCoverView: View {
    let book: Book
    let showsFormatBadge: Bool

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            if let coverURL = book.coverURL {
                AsyncImage(url: coverURL) { phase in
                    if let image = phase.image {
                        image
                            .resizable()
                            .scaledToFill()
                    } else {
                        fallback
                    }
                }
            } else {
                fallback
            }

            if showsFormatBadge {
                Text(book.format.displayName.uppercased())
                    .font(.system(size: 9, weight: .heavy))
                    .kerning(0.4)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(
                        book.format == .pdf
                            ? Color(red: 0.79, green: 0.23, blue: 0.19)
                            : LibraryPalette.green,
                        in: RoundedRectangle(cornerRadius: 6)
                    )
                    .padding(6)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .clipShape(UnevenRoundedRectangle(
            topLeadingRadius: 4,
            bottomLeadingRadius: 4,
            bottomTrailingRadius: 9,
            topTrailingRadius: 9
        ))
        .shadow(color: .black.opacity(0.14), radius: 7, y: 4)
    }

    private var fallback: some View {
        ZStack {
            if book.format == .pdf {
                Color(red: 0.985, green: 0.98, blue: 0.96)
                VStack(alignment: .leading, spacing: 6) {
                    Text(book.title)
                        .font(.caption2.bold())
                        .foregroundStyle(Color(red: 0.16, green: 0.15, blue: 0.12))
                        .lineLimit(3)
                    ForEach(0..<6, id: \.self) { line in
                        Capsule()
                            .fill(Color(red: 0.72, green: 0.70, blue: 0.64))
                            .frame(maxWidth: line == 5 ? 46 : .infinity)
                            .frame(height: 3)
                    }
                    Spacer()
                }
                .padding(10)
            } else {
                let color = coverColor
                color
                VStack(alignment: .leading, spacing: 8) {
                    Rectangle()
                        .frame(height: 3)
                    Spacer()
                    Text(book.title)
                        .font(.caption.bold())
                        .lineLimit(4)
                    Text(book.author.uppercased())
                        .font(.system(size: 7, weight: .semibold))
                        .kerning(0.8)
                        .lineLimit(2)
                }
                .foregroundStyle(.white.opacity(0.9))
                .padding(10)
            }
        }
    }

    private var coverColor: Color {
        let colors = [
            Color(red: 0.25, green: 0.42, blue: 0.34),
            Color(red: 0.18, green: 0.22, blue: 0.33),
            Color(red: 0.45, green: 0.28, blue: 0.23),
            Color(red: 0.25, green: 0.38, blue: 0.48)
        ]
        return colors[abs(book.title.hashValue) % colors.count]
    }
}

struct LibraryEmptyState: View {
    let hasSearch: Bool

    var body: some View {
        VStack(spacing: 9) {
            Image(systemName: "books.vertical")
                .font(.largeTitle)
                .foregroundStyle(AppTheme.accentText)
            Text(hasSearch ? "No matching books" : "Nothing here yet")
                .font(.headline)
            Text(hasSearch ? "Try another title or author." : "Import a PDF or download a book from Discover.")
                .font(.subheadline)
                .foregroundStyle(LibraryPalette.muted)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 32)
    }
}
