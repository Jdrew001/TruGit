import SwiftUI

struct RemoteTagReview: Identifiable {
    let id = UUID()
    let root: URL
    let remotes: [String]
    let preferredTag: String?
}

struct DeleteRemoteTagSheet: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.dismiss) private var dismiss
    let review: RemoteTagReview
    let canDelete: Bool
    let confirm: (RemoteTagDeletion) -> Void

    private struct Listing {
        let destination: RemoteTagDestination
        let tags: [RemoteTag]
    }

    @State private var remote: String
    @State private var destinations: [RemoteTagDestination] = []
    @State private var destination: RemoteTagDestination?
    @State private var listing: Listing?
    @State private var selectedTag: RemoteTag.ID?
    @State private var filter = ""
    @State private var destinationError: String?
    @State private var tagError: String?

    init(review: RemoteTagReview, canDelete: Bool, confirm: @escaping (RemoteTagDeletion) -> Void) {
        self.review = review
        self.canDelete = canDelete
        self.confirm = confirm
        _remote = State(initialValue: review.remotes.count == 1 ? review.remotes[0] : "")
    }

    private var activeDestination: RemoteTagDestination? { destination?.remote == remote ? destination : nil }

    private var deletion: RemoteTagDeletion? {
        guard let listing, listing.destination == activeDestination,
              let tag = listing.tags.first(where: { $0.id == selectedTag && matchesFilter($0) }) else { return nil }
        return RemoteTagDeletion(tag: tag, destination: listing.destination)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: zoom(14)) {
            Label("Delete Remote Tag", systemImage: "tag").font(zoom.font(.title2).weight(.semibold))
            Picker("Remote", selection: $remote) {
                if review.remotes.count > 1 { Text("Choose a remote").tag("") }
                ForEach(review.remotes, id: \.self) { Text(verbatim: $0).tag($0) }
            }
            destinationContent

            Divider()
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Delete Remote Tag", role: .destructive) {
                    guard canDelete, let deletion else { return }
                    dismiss()
                    confirm(deletion)
                }
                .disabled(!canDelete || deletion == nil)
            }
        }
        .padding(zoom(22)).frame(width: zoom(500))
        .task(id: remote) { [remote] in await loadDestinations(for: remote) }
        .task(id: activeDestination) { [activeDestination] in await loadTags(at: activeDestination) }
    }

    @ViewBuilder private var destinationContent: some View {
        if let destinationError {
            GitErrorDetails(title: "Couldn’t review the remote", message: destinationError)
        } else if !remote.isEmpty {
            if destinations.count > 1 {
                Picker("Push destination", selection: $destination) {
                    Text("Choose a destination").tag(nil as RemoteTagDestination?)
                    ForEach(destinations, id: \.self) { target in
                        Text(verbatim: target.displayAddress).tag(Optional(target))
                    }
                }
            } else if let activeDestination {
                Text(verbatim: activeDestination.displayAddress)
                    .font(zoom.font(.caption)).foregroundStyle(.secondary).textSelection(.enabled)
            }
            if let activeDestination {
                tagsContent(for: activeDestination)
            } else if destinations.isEmpty {
                ProgressView("Reading push destinations…").controlSize(.small)
            }
        }
    }

    @ViewBuilder private func tagsContent(for destination: RemoteTagDestination) -> some View {
        if let tagError {
            GitErrorDetails(title: "Couldn’t read remote tags", message: tagError)
        } else if let listing, listing.destination == destination {
            if listing.tags.isEmpty {
                Text("This remote has no tags.").foregroundStyle(.secondary)
            } else {
                TextField("Filter tags", text: $filter)
                List(listing.tags.filter(matchesFilter), selection: $selectedTag) { tag in
                    HStack {
                        Text(verbatim: tag.name)
                        Spacer()
                        Text(String(tag.objectID.prefix(10))).monospaced().foregroundStyle(.secondary)
                    }
                    .tag(tag.id)
                }
                .frame(height: zoom(185))
                .accessibilityLabel("Remote tags")
                if let deletion {
                    Text("Delete “\(deletion.tag.name)” from “\(destination.remote)”? Local tags are kept.")
                        .foregroundStyle(.secondary)
                }
            }
        } else {
            ProgressView("Reading remote tags…").controlSize(.small)
        }
    }

    private func matchesFilter(_ tag: RemoteTag) -> Bool {
        filter.isEmpty || tag.name.localizedCaseInsensitiveContains(filter)
    }

    private func loadDestinations(for requestedRemote: String) async {
        guard remote == requestedRemote, !Task.isCancelled else { return }
        destination = nil
        destinations = []
        listing = nil
        selectedTag = nil
        destinationError = nil
        guard !requestedRemote.isEmpty else { return }
        do {
            let loaded = try await RemoteTagDestination.configured(for: requestedRemote, in: review.root)
            guard remote == requestedRemote, !Task.isCancelled else { return }
            destinations = loaded
            destination = loaded.count == 1 ? loaded.first : nil
            if loaded.isEmpty { destinationError = "This remote has no push destinations." }
        } catch {
            guard remote == requestedRemote, !Task.isCancelled else { return }
            destinationError = error.localizedDescription
        }
    }

    private func loadTags(at requestedDestination: RemoteTagDestination?) async {
        guard activeDestination == requestedDestination, !Task.isCancelled else { return }
        listing = nil
        selectedTag = nil
        tagError = nil
        guard let requestedDestination else { return }
        do {
            let tags = try await requestedDestination.tags()
            guard activeDestination == requestedDestination, !Task.isCancelled else { return }
            listing = Listing(destination: requestedDestination, tags: tags)
            selectedTag = tags.first { $0.name == review.preferredTag }?.id
        } catch {
            guard activeDestination == requestedDestination, !Task.isCancelled else { return }
            tagError = error.localizedDescription
        }
    }
}
