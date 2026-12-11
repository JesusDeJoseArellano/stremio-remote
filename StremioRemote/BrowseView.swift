import SwiftUI

struct BrowseView: View {
    @State private var kind = "movie"
    @State private var query = ""
    @State private var results: [MetaPreview] = []
    @State private var loading = false
    @State private var errorText: String?

    private let columns = [GridItem(.adaptive(minimum: 104), spacing: 12)]

    var body: some View {
        NavigationStack {
            ScrollView {
                Picker("Type", selection: $kind) {
                    Text("Movies").tag("movie")
                    Text("Series").tag("series")
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)

                if let errorText {
                    Text(errorText).foregroundStyle(.secondary).padding(.top, 40)
                } else if loading && results.isEmpty {
                    ProgressView().padding(.top, 60)
                } else if results.isEmpty && !query.isEmpty {
                    Text("Nothing found").foregroundStyle(.secondary).padding(.top, 40)
                }

                LazyVGrid(columns: columns, spacing: 16) {
                    ForEach(results) { item in
                        NavigationLink(value: item) { PosterCell(item: item) }
                            .buttonStyle(.plain)
                    }
                }
                .padding()
            }
            .navigationTitle(query.isEmpty ? "Popular" : "Search")
            .navigationDestination(for: MetaPreview.self) { DetailView(preview: $0) }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always),
                        prompt: "Search movies and shows")
            .autocorrectionDisabled()
            .task(id: "\(kind)|\(query)") {
                if !query.isEmpty { try? await Task.sleep(nanoseconds: 350_000_000) }
                guard !Task.isCancelled else { return }
                await load()
            }
            .refreshable { await load() }
        }
    }

    private func load() async {
        loading = true
        defer { loading = false }
        do {
            let r = try await Cinemeta.catalog(type: kind, search: query)
            guard !Task.isCancelled else { return }
            results = r
            errorText = nil
        } catch is CancellationError {
        } catch let e as URLError where e.code == .cancelled {
        } catch {
            errorText = "Couldn't load titles. Check your internet connection."
        }
    }
}

struct PosterCell: View {
    let item: MetaPreview

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Poster(url: item.poster)
            Text(item.name).font(.caption.weight(.semibold)).lineLimit(2)
            if let year = item.releaseInfo {
                Text(year).font(.caption2).foregroundStyle(.secondary)
            }
        }
    }
}

struct Poster: View {
    let url: String?

    var body: some View {
        Color.white.opacity(0.08)
            .aspectRatio(2 / 3, contentMode: .fit)
            .overlay {
                AsyncImage(url: url.flatMap(URL.init(string:))) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFill()
                    } else {
                        Image(systemName: "film").foregroundStyle(.secondary)
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 10))
    }
}
