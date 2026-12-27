import AVFoundation
import CoreTransferable
import ImageIO
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// Movie picked from Photos. Copied as a file and never re-encoded, so HDR survives.
struct ImportedMovie: Transferable {
    var url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .movie) { received in
            ImportedMovie(url: try AppFolders.importFile(received.file, to: AppFolders.media))
        }
    }
}

enum MediaImporter {
    static let photoPrefix = "foto-"

    static func load(_ item: PhotosPickerItem) async throws -> MediaItem {
        if item.supportedContentTypes.contains(where: { $0.conforms(to: .movie) }) {
            guard let movie = try await item.loadTransferable(type: ImportedMovie.self) else { throw KadrError.noVideoTrack }
            return try await remembering(inspect(movie.url), movie.url)
        }
        guard let data = try await item.loadTransferable(type: Data.self) else { throw KadrError.cannotReadFrames }
        let type = item.supportedContentTypes.first { $0.conforms(to: .image) }?.preferredFilenameExtension ?? "jpg"
        let url = AppFolders.media.appendingPathComponent("\(photoPrefix)\(UUID().uuidString.prefix(8)).\(type)")
        try data.write(to: url)
        return try await remembering(inspect(url), url)
    }

    static func load(_ url: URL) async throws -> MediaItem {
        let copy = try AppFolders.importFile(url, to: AppFolders.media)
        return try await remembering(inspect(copy), copy)
    }

    /// A file that was in an earlier film brings its source along.
    private static func remembering(_ item: MediaItem, _ url: URL) -> MediaItem {
        let known = SourceMemory.all(SourceMemory.mediaKey)
        guard !known.isEmpty, let mark = SourceMemory.mark(of: url), let source = known[mark] else { return item }
        var item = item
        item.source = source
        return item
    }

    /// A small drawing of a pack. It is in the film at once, also while the previews of the filters keep every thread busy.
    static func loadPicture(_ url: URL) throws -> MediaItem {
        try inspectPicture(AppFolders.importFile(url, to: AppFolders.media))
    }

    /// Reads the size of a picture that stays where it is.
    static func inspectPicture(_ url: URL) throws -> MediaItem {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Double,
              let height = properties[kCGImagePropertyPixelHeight] as? Double else { throw KadrError.cannotReadFrames }
        let isRotated = (properties[kCGImagePropertyOrientation] as? UInt32 ?? 1) > 4
        return MediaItem(kind: .image, fileName: url.lastPathComponent, title: url.deletingPathExtension().lastPathComponent,
                         width: isRotated ? height : width, height: isRotated ? width : height)
    }

    /// Reads size, duration and colour format of a file inside Documents/Media.
    static func inspect(_ url: URL) async throws -> MediaItem {
        let title = url.deletingPathExtension().lastPathComponent
        if UTType(filenameExtension: url.pathExtension)?.conforms(to: .image) == true {
            return try inspectPicture(url)
        }

        let entry = try await MediaAssetCache.shared.entry(for: url)
        guard let track = entry.video else { throw KadrError.noVideoTrack }
        let (descriptions, average, shortest) = try await track.load(.formatDescriptions, .nominalFrameRate, .minFrameDuration)
        let rate = FrameRate.of(average: Double(average), shortestFrame: shortest.isValid ? shortest.seconds : 0)
        var format = SourceColorFormat.sdr
        var isLog = false
        if let description = descriptions.first {
            let transfer = CMFormatDescriptionGetExtension(description, extensionKey: kCMFormatDescriptionExtension_TransferFunction) as? String
            if transfer == String(kCMFormatDescriptionTransferFunction_ITU_R_2100_HLG) { format = .hlg }
            if transfer == String(kCMFormatDescriptionTransferFunction_SMPTE_ST_2084_PQ) { format = .pq }
            isLog = CMFormatDescriptionGetExtension(description, extensionKey: "LogTransferFunction" as CFString) != nil
        }
        let videoTracks = try await entry.asset.loadTracks(withMediaType: .video)
        let auxiliary = try await entry.asset.loadTracks(withMediaType: AVMediaType(rawValue: "auxv"))
        let size = entry.geometry.displayedSize
        return MediaItem(kind: .video, fileName: url.lastPathComponent, title: title, duration: entry.duration,
                         width: size.width, height: size.height, frameRate: rate, colorFormat: format,
                         isCinematic: videoTracks.count > 1 || !auxiliary.isEmpty, isLog: isLog ? true : nil, hasAudio: entry.audio != nil)
    }
}
