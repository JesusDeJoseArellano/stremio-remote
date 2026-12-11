import SwiftUI

struct DetailView: View {
    let preview: MetaPreview
    @EnvironmentObject var tv: TVController
    @State private var meta: MetaDetail?
    @State private var season = 1
    @State private var failed = false

    private var seasons: [Int] {
        Array(Set(meta?.videos.map(\.season) ?? [])).sorted { a, b in
            // Specials (season 0) go last
            (a == 0 ? Int.max : a) < (b == 0 ? Int.max : b)
        }
    }

    private var episodes: [Episode] {
        (meta?.videos ?? []).filter { $0.season == season }.sorted { $0.episode < $1.episode }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header

                if preview.type == "movie" {
                    Button {
                        tv.play(type: "movie", id: preview.id, videoId: preview.id, title: preview.name)
                    } label: {
                        Label("Play on TV", systemImage: "play.tv.fill")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                }

                if let d = meta?.description {
                    Text(d).font(.callout).foregroundStyle(.secondary)
                }

                if preview.type == "series" {
                    seriesSection
                }

                if failed {
                    Text("Couldn't load details.").foregroundStyle(.secondary)
                }
            }
            .padding()
        }
        .navigationTitle(preview.name)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            guard meta == nil else { return }
            do {
                let m = try await Cinemeta.meta(type: preview.type, id: preview.id)
                meta = m
                season = seasons.first ?? 1
            } catch {
                failed = true
            }
        }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 14) {
            Poster(url: meta?.poster ?? preview.poster)
                .frame(width: 110, height: 165)
            VStack(alignment: .leading, spacing: 6) {
                Text(preview.name).font(.title3.weight(.bold))
                let facts = [meta?.releaseInfo ?? preview.releaseInfo, meta?.runtime,
                             meta?.imdbRating.map { "★ \($0)" }].compactMap { $0 }
                if !facts.isEmpty {
                    Text(facts.joined(separator: " · ")).font(.subheadline).foregroundStyle(.secondary)
                }
                if let genres = meta?.genres, !genres.isEmpty {
                    Text(genres.prefix(3).joined(separator: ", ")).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    @ViewBuilder
    private var seriesSection: some View {
        if meta == nil && !failed {
            ProgressView().frame(maxWidth: .infinity)
        } else if !seasons.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack {
                    ForEach(seasons, id: \.self) { s in
                        Button(s == 0 ? "Specials" : "Season \(s)") { season = s }
                            .buttonStyle(.bordered)
                            .tint(s == season ? Color.accentColor : Color.gray)
                    }
                }
            }

            LazyVStack(spacing: 10) {
                ForEach(episodes) { ep in
                    Button {
                        tv.play(type: "series", id: preview.id, videoId: ep.id,
                                title: "\(preview.name) S\(ep.season)E\(ep.episode)")
                    } label: {
                        EpisodeRow(episode: ep)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

struct EpisodeRow: View {
    let episode: Episode

    var body: some View {
        HStack(spacing: 12) {
            AsyncImage(url: episode.thumbnail.flatMap(URL.init(string:))) { phase in
                if let image = phase.image { image.resizable().scaledToFill() }
                else { Color.white.opacity(0.08) }
            }
            .frame(width: 112, height: 63)
            .clipShape(RoundedRectangle(cornerRadius: 8))

            VStack(alignment: .leading, spacing: 3) {
                Text("\(episode.episode). \(episode.title)")
                    .font(.subheadline.weight(.semibold)).lineLimit(2)
                if let o = episode.overview {
                    Text(o).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
            }
            Spacer(minLength: 0)
            Image(systemName: "play.circle.fill").font(.title2).foregroundStyle(.tint)
        }
        .contentShape(Rectangle())
    }
}
